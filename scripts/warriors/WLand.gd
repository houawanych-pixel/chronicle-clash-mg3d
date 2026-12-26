extends Node3D
## One walled battle zone. Open areas joined by passes, cliffs all round (you see and fight one section at a time),
## painted with the Wilds' ground shader. Everything stands on height(x, z); keep() holds anyone inside the walls.
## Gives wild_grass.gd and wild_flora.gd the same calls as wild_land.gd, so both grow here unchanged.
const Wild = preload("res://scripts/cc/wilds/wild_land.gd")
const Biomes = preload("res://scripts/warriors/WBiomes.gd")
const SIZE := 380.0
const STEP := 2.0
const N := 191
const SEA := 0.0
const FAR := 1500.0
var stage: Dictionary
var biome := "meadow"
var hs := PackedFloat32Array()      # heights
var ds := PackedFloat32Array()      # how far outside the open ground (minus = inside)
var rs := PackedFloat32Array()      # dirt road 0..1
var warp := FastNoiseLite.new()
var bump := FastNoiseLite.new()
var crag := FastNoiseLite.new()
var chip := FastNoiseLite.new()
var way := AStarGrid2D.new()
var gates: Array = []               # {a, b, c (centre), d (direction), w, goal, open, node}
var solids: Array = []              # [Vector2, radius] houses and props you cannot walk through
var mat: ShaderMaterial
var map_tex: ImageTexture
var B: Dictionary                   # this land's look (WBiomes)
var water_y := -999.0             # wading level, if there is water
var far_h: Callable
var lite := false                 # phones: a ground that reads 6 pictures a pixel, not 15
var bins := {}                    # solids by 8 m square, so a walker only checks its neighbours
var binned := -1

func build(st: Dictionary) -> void:
	stage = st
	biome = st.biome
	B = Biomes.of(biome)
	if B.has("liquid") and B.liquid[0] != "lava": water_y = B.liquid[1]
	warp.seed = hash(st.name) % 9999
	warp.frequency = 0.022
	bump.seed = 5
	bump.frequency = 0.035
	crag.seed = 9
	crag.frequency = 0.018
	crag.fractal_octaves = 4
	chip.seed = 21
	chip.frequency = 0.075
	chip.fractal_octaves = 2
	hs.resize(N * N)
	ds.resize(N * N)
	rs.resize(N * N)
	for j in N:
		for i in N:
			var x := i * STEP - SIZE * 0.5
			var z := j * STEP - SIZE * 0.5
			var q := _shape(x, z)
			ds[j * N + i] = q.x
			hs[j * N + i] = _hill(x, z, q.x, q.y)
			rs[j * N + i] = q.z
	_paint()
	_mesh_near()
	_mesh_far()
	_liquids()
	for g in st.gates: _gate(g)
	_ways()

## x: distance outside the open ground, y: the floor level here, z: road
func _shape(x: float, z: float) -> Vector3:
	var p := Vector2(x, z)
	var wx := warp.get_noise_2d(x, z)
	p += Vector2(wx, warp.get_noise_2d(x + 300.0, z - 200.0)) * 9.0
	var best := 9999.0
	var ws := 0.0
	var hsum := 0.0
	var road := 0.0
	for k in stage.areas:
		var a: Dictionary = stage.areas[k]
		var d: float = p.distance_to(a.p) - a.r
		best = _smin(best, d, 9.0)
		var w := 1.0 / (1.0 + pow(maxf(d, 0.0) * 0.16, 3.0))
		ws += w
		hsum += w * float(a.y)
		if a.has("paved"): road = maxf(road, 1.0 - smoothstep(float(a.paved) - 2.0, float(a.paved) + 2.0, p.distance_to(a.p)))
		if a.has("outpost"): road = maxf(road, 1.0 - smoothstep(7.0, 10.0, p.distance_to(a.p)))
	for l in stage.paths:
		var a: Dictionary = stage.areas[l[0]]
		var b: Dictionary = stage.areas[l[1]]
		var ab: Vector2 = b.p - a.p
		var t := clampf((p - a.p).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var dd := p.distance_to(a.p + ab * t)
		best = _smin(best, dd - float(l[2]), 9.0)
		var w := 0.8 / (1.0 + pow(maxf(dd - float(l[2]), 0.0) * 0.16, 3.0))
		ws += w
		hsum += w * lerpf(a.y, b.y, smoothstep(0.1, 0.9, t))
		road = maxf(road, 1.0 - smoothstep(2.4, 4.4, dd + wx * 1.5))
	return Vector3(best, hsum / maxf(ws, 0.0001), road)

static func _smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)

func _hill(x: float, z: float, d: float, lvl: float) -> float:
	var h := lvl + bump.get_noise_2d(x, z) * 1.5
	for q in stage.get("pools", []):
		var pd := Vector2(x, z).distance_to(q[0]) / (float(q[1]) * 1.35)
		if pd < 1.0: h -= float(q[2]) * (1.0 - smoothstep(0.45, 1.0, pd))
	var s := _shore(x, z)
	if d > 0.0 and B.has("walls"):
		# a city wall, not a cliff: flat streets behind it, hills far off
		h += smoothstep(40.0, 130.0, d) * (crag.get_noise_2d(x, z) + 0.45) * 34.0
	elif d > 0.0 and s >= 1.0:
		h = lerpf(h, -9.0, smoothstep(0.0, 26.0, d))
	elif d > 0.0:
		var lv := h
		var c := crag.get_noise_2d(x, z)
		# two broken steps of rock with ledges, not one smooth bank
		var e := d + chip.get_noise_2d(x, z) * 4.5 * smoothstep(0.0, 3.0, d)
		# low enough to see the country beyond, high enough to hold you
		var cl: float = B.get("cliff", 0.62)
		h += smoothstep(0.0, 4.2, e) * (8.0 + c * 4.0) * maxf(cl, 0.62) + (smoothstep(6.0, 10.5, e) * (8.0 + c * 7.0) + maxf(0.0, d - 9.0) * 0.22 + (c + 0.1) * 26.0 * smoothstep(8.0, 70.0, d)) * cl
		h += absf(chip.get_noise_2d(x * 1.7, z * 1.7)) * 3.2 * smoothstep(0.5, 4.0, d)
		if s > 0.0: h = lerpf(h, lerpf(lv, -9.0, smoothstep(0.0, 26.0, d)), smoothstep(0.0, 1.0, s))
	return h

## 0 = land side, 1 = open sea side
func _shore(x: float, z: float) -> float:
	if B.has("isle"): return 1.0
	if not stage.has("shore"): return 0.0
	return clampf((Vector2(x, z).dot(stage.shore[0]) - float(stage.shore[1])) / 16.0, 0.0, 1.0)

func wet(p: Vector3) -> float: return maxf(0.0, water_y - height(p.x, p.z)) if water_y > -900.0 else 0.0

func _at(g: PackedFloat32Array, x: float, z: float) -> float:
	var u := clampf((x + SIZE * 0.5) / STEP, 0.0, N - 1.001)
	var v := clampf((z + SIZE * 0.5) / STEP, 0.0, N - 1.001)
	var i := int(u)
	var j := int(v)
	var k := j * N + i
	u -= i
	v -= j
	return lerpf(lerpf(g[k], g[k + 1], u), lerpf(g[k + N], g[k + N + 1], u), v)

func height(x: float, z: float) -> float: return _at(hs, x, z)
func outside(x: float, z: float) -> float: return _at(ds, x, z)
func ground(p: Vector3) -> Vector3: return Vector3(p.x, height(p.x, p.z), p.z)

# --- what the grass and trees ask of a land
func slope(x: float, z: float) -> float:
	var h := height(x, z)
	return maxf(absf(height(x + 1.5, z) - h), absf(height(x, z + 1.5) - h)) / 1.5
func in_town(x: float, z: float, _pad := 0.0) -> bool: return B.has("walls") or absf(x) > SIZE * 0.5 - 4.0 or absf(z) > SIZE * 0.5 - 4.0 or outside(x, z) < 5.0
func grass_scale(x: float, z: float) -> float: return lerpf(0.5, 0.95, smoothstep(-6.0, 2.0, outside(x, z)))
func green(x: float, z: float) -> float:
	if not B.has("grass"): return 0.0
	if water_y > -900.0 and height(x, z) < water_y + 0.25: return 0.0
	if B.has("snow_y") and height(x, z) > float(B.snow_y) - 30.0: return 0.0
	return (1.0 - smoothstep(0.7, 1.3, slope(x, z))) * (1.0 - _at(rs, x, z)) * 1.0
func forest(x: float, z: float) -> float: return 0.9 if outside(x, z) > 8.0 else 0.2
func start_point() -> Dictionary: return {"pos": area_pos(stage.start)}

func area_pos(id: String) -> Vector3:
	var p: Vector2 = stage.areas[id].p
	return Vector3(p.x, height(p.x, p.y), p.y)

func area_at(p: Vector3) -> String:
	var best := ""
	var bd := 9999.0
	for k in stage.areas:
		var d: float = Vector2(p.x, p.z).distance_to(stage.areas[k].p) - float(stage.areas[k].r)
		if d < bd:
			bd = d
			best = k
	return best

## Hold a walker inside the open ground, out of houses, and behind shut gates. from: where it stood before.
func keep(p: Vector3, from: Vector3, rad := 0.5) -> Vector3:
	for i in 2:
		var d := outside(p.x, p.z) + rad
		if d <= 0.0: break
		var gx := outside(p.x + 1.0, p.z) - outside(p.x - 1.0, p.z)
		var gz := outside(p.x, p.z + 1.0) - outside(p.x, p.z - 1.0)
		var n := Vector2(gx, gz)
		if n.length() < 0.01: break
		n = n.normalized()
		p.x -= n.x * d
		p.z -= n.y * d
	if binned != solids.size(): _bin()
	for s in bins.get(Vector2i(floori(p.x / 8.0), floori(p.z / 8.0)), []):
		var o: Vector2 = Vector2(p.x, p.z) - s[0]
		var r: float = s[1] + rad
		var l := o.length()
		if l < r:
			o = o / l if l > 0.01 else Vector2.RIGHT
			p.x = s[0].x + o.x * r
			p.z = s[0].y + o.y * r
	for g in gates:
		if g.open: continue
		var o := Vector2(p.x, p.z) - (g.c as Vector2)
		if absf(o.dot((g.d as Vector2).orthogonal())) > float(g.w) + 8.0: continue
		var s := o.dot(g.d)
		if absf(s) > 6.0: continue
		var was := (Vector2(from.x, from.z) - (g.c as Vector2)).dot(g.d)
		var side := 1.0 if was >= 0.0 else -1.0
		if s * side < 1.0 + rad:
			var fix: float = (1.0 + rad) * side - s
			p.x += g.d.x * fix
			p.z += g.d.y * fix
	return p

func _bin() -> void:
	bins.clear()
	binned = solids.size()
	for s in solids:
		var r: float = float(s[1]) + 2.2
		for j in range(floori((s[0].y - r) / 8.0), floori((s[0].y + r) / 8.0) + 1):
			for i in range(floori((s[0].x - r) / 8.0), floori((s[0].x + r) / 8.0) + 1):
				var k := Vector2i(i, j)
				if not bins.has(k): bins[k] = []
				bins[k].append(s)

# --- the way there: a walkable grid, shut gates blocked
const WAY := 4.0
## The whole map is measured once as the stage opens. A gate only remembers the squares it shuts, so opening one is
## instant (measuring everything again froze a phone for a good half second).
var way_shut := PackedByteArray()
func _ways() -> void:
	if binned != solids.size(): _bin()
	way.clear()
	var n := int(SIZE / WAY)
	way.region = Rect2i(0, 0, n, n)
	way.cell_size = Vector2(WAY, WAY)
	way.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	way.update()
	way_shut.resize(n * n)
	for g in gates: g.cells = []
	for j in n:
		for i in n:
			var x := (i + 0.5) * WAY - SIZE * 0.5
			var z := (j + 0.5) * WAY - SIZE * 0.5
			var d := outside(x, z)
			var shut := d > -1.2
			if not shut: for s in bins.get(Vector2i(floori(x / 8.0), floori(z / 8.0)), []): if (s[0] as Vector2).distance_to(Vector2(x, z)) < s[1] + 1.0: shut = true
			way_shut[j * n + i] = 1 if shut else 0
			if shut:
				way.set_point_solid(Vector2i(i, j))
				continue
			if d > -4.0: way.set_point_weight_scale(Vector2i(i, j), 2.5)
			for g in gates:
				var o := Vector2(x, z) - (g.c as Vector2)
				if absf(o.dot(g.d)) < 3.2 and absf(o.dot((g.d as Vector2).orthogonal())) < float(g.w) + 8.0:
					g.cells.append(Vector2i(i, j))
					if not g.open: way.set_point_solid(Vector2i(i, j))

func _unshut(g: Dictionary) -> void:
	for c: Vector2i in g.cells:
		var held := false
		for o in gates: if not o.open and c in o.cells: held = true
		if not held: way.set_point_solid(c, false)

func _open_cell(p: Vector3) -> Vector2i:
	var n := int(SIZE / WAY)
	var c := Vector2i(clampi(int((p.x + SIZE * 0.5) / WAY), 0, n - 1), clampi(int((p.z + SIZE * 0.5) / WAY), 0, n - 1))
	if not way.is_point_solid(c): return c
	var best := c
	var bd := 1e9
	for dj in range(-4, 5):
		for di in range(-4, 5):
			var q := c + Vector2i(di, dj)
			if q.x < 0 or q.y < 0 or q.x >= n or q.y >= n or way.is_point_solid(q): continue
			var l := Vector2(di, dj).length()
			if l < bd:
				bd = l
				best = q
	return best

## the walk from a to b as points on the ground (empty: no way there yet)
func route(a: Vector3, b: Vector3) -> PackedVector2Array:
	var out := PackedVector2Array()
	for c in way.get_id_path(_open_cell(a), _open_cell(b)): out.append(Vector2((c.x + 0.5) * WAY - SIZE * 0.5, (c.y + 0.5) * WAY - SIZE * 0.5))
	return out

# --- the look
func _paint() -> void:
	var im := Image.create(N, N, false, Image.FORMAT_RGB8)
	var rd := Image.create(N, N, false, Image.FORMAT_R8)
	var mp := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var low := B.low as Color
	var hi := B.hi as Color
	for j in N:
		for i in N:
			var k := j * N + i
			var x := i * STEP - SIZE * 0.5
			var z := j * STEP - SIZE * 0.5
			var c := low.lerp(hi, clampf(bump.get_noise_2d(x * 0.6, z * 0.6) + 0.5, 0.0, 1.0))
			if water_y > -900.0:     # beaches, mud
				var sandy := 1.0 - smoothstep(0.3, 2.0 if B.liquid[0] != "swamp" else 0.6, hs[k] - water_y)
				c = c.lerp({"water": B.get("sand", Color(0.80, 0.70, 0.48)), "swamp": Color(0.20, 0.17, 0.10), "moonwater": Color(0.52, 0.52, 0.72) if not B.has("ceiling") else Color(0.16, 0.26, 0.32)}.get(B.liquid[0], c), sandy)
			if ds[k] > 6.0: c = c.darkened(0.14)
			im.set_pixel(i, j, c)
			rd.set_pixel(i, j, Color(rs[k] * float(B.get("road", 1.0)), 0, 0))
			# the battle map: open ground bright, cliffs shaded away
			var hx := hs[j * N + mini(i + 1, N - 1)] - hs[j * N + maxi(i - 1, 0)]
			var hz := hs[mini(j + 1, N - 1) * N + i] - hs[maxi(j - 1, 0) * N + i]
			var lit := clampf(0.72 - (hx + hz) * 0.05, 0.35, 1.1)
			var m := c.lerp(Color(0.72, 0.58, 0.38), rs[k] * 0.85) * lit
			var inside := 1.0 - smoothstep(-1.0, 3.0, ds[k])
			m = (m * 0.35).lerp(m * 1.25, inside)
			var edge := 1.0 - smoothstep(0.0, 2.2, absf(ds[k]))
			m = m.lerp(Color(0.95, 0.82, 0.5), edge * 0.7)
			if hs[k] < water_y: m = m.lerp({"water": Color(0.2, 0.6, 0.8), "swamp": Color(0.25, 0.32, 0.16), "moonwater": Color(0.35, 0.4, 0.85), "darkwater": Color(0.16, 0.26, 0.34)}.get(B.liquid[0], Color(0.8, 0.86, 0.95)), 0.7)
			m.a = 0.95 - smoothstep(14.0, 40.0, ds[k]) * 0.95
			mp.set_pixel(i, j, m)
	map_tex = ImageTexture.create_from_image(mp)
	var sh := Shader.new()
	sh.code = Wild.GROUND_SHADER.replace("col = mix(col, tr * vec3(0.92, 0.88, 0.8), smoothstep(0.72, 0.97, slope));", """
	float band = 0.5 + 0.5 * sin(wpos.y * 1.25 + sin(wpos.x * 0.11) * 1.6 + sin(wpos.z * 0.13) * 1.4);
	vec3 r3 = mix(texture(layers, vec3(wpos.zy / 9.0, 3.0)).rgb, texture(layers, vec3(wpos.xy / 9.0, 3.0)).rgb, smoothstep(0.35, 0.65, abs(wnrm.z)));
	vec3 rocky = r3 * mix(rock_a, rock_b, 0.5 + (band - 0.5) * band_k * smoothstep(420.0, 140.0, distance(wpos, CAMERA_POSITION_WORLD))) * (0.8 + 0.4 * smoothstep(-0.2, 0.6, wnrm.y));
	col = mix(col, rocky, smoothstep(0.34, 0.62, slope + (r3.g - 0.4) * 0.25));""").replace("uniform float size = 15000.0;", "uniform float size = 15000.0;\nuniform vec3 rock_a = vec3(0.62, 0.60, 0.62);\nuniform vec3 rock_b = vec3(0.98, 0.93, 0.88);\nuniform float light = 0.7;\nuniform vec3 road_tint = vec3(1.0);\nuniform float paving = 0.0;\nuniform float band_k = 0.5;").replace("ALBEDO = col;", """float drift = 0.5 + 0.5 * sin(wpos.x * 0.21 + sin(wpos.z * 0.17) * 2.0) * sin(wpos.z * 0.24 + 1.0);
	vec3 ice = mix(vec3(0.50, 0.58, 0.70), vec3(0.66, 0.71, 0.78), drift) * (0.82 + 0.3 * tf.g / 0.5 * 0.5);
	ice = mix(ice, vec3(0.42, 0.47, 0.56) * (0.7 + 0.6 * td.g), dirt * 0.75);
	col *= mix(vec3(1.0), road_tint, dirt);
	if (paving > 0.5 && wnrm.y > 0.75) {
		// worn flagstones: offset rows, mortar, each stone its own shade
		vec2 fp = wpos.xz / vec2(1.5, 1.0); fp.x += 0.5 * mod(floor(fp.y), 2.0);
		vec2 fc = abs(fract(fp) - 0.5) * vec2(1.5, 1.0);
		float mortar = smoothstep(0.045, 0.0, min(0.75 - fc.x, 0.5 - fc.y));
		float shade = fract(sin(dot(floor(fp), vec2(12.98, 78.23))) * 43758.5);
		vec3 stone = base * (0.82 + 0.34 * shade) * (0.75 + 0.5 * r3.g);
		col = mix(stone, stone * 0.45, mortar);
	}
	ALBEDO = mix(col * light, ice, snow);""").replace("(1.0 - smoothstep(0.8, 0.98, slope))", "(1.0 - smoothstep(0.40, 1.15, slope + (r3.g - 0.4) * 0.9))").replace("col, 1.35) * vec3(1.04, 1.0, 0.86)", "col, 1.08) * vec3(1.0, 1.0, 0.92)")
	if lite: sh.code = GROUND_LITE
	mat = ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("layers", Wild.ground_layers())
	mat.set_shader_parameter("light", B.light)
	mat.set_shader_parameter("road_tint", B.get("road_tint", Vector3.ONE))
	mat.set_shader_parameter("paving", B.get("paving", 0.0))
	mat.set_shader_parameter("band_k", B.get("bands", 0.45))
	mat.set_shader_parameter("rock_a", B.rock[0])
	mat.set_shader_parameter("rock_b", B.rock[1])
	mat.set_shader_parameter("size", SIZE)
	mat.set_shader_parameter("snow_line", -900.0 if B.get("snow", false) else B.get("snow_y", 1150.0))
	mat.set_shader_parameter("cmap", ImageTexture.create_from_image(im))
	mat.set_shader_parameter("roads", ImageTexture.create_from_image(rd))
	var tv: Array = []
	for i in 8: tv.append(Vector4.ZERO)
	mat.set_shader_parameter("towns", tv)

func _sheet(n: int, step: float, o: float, h: Callable, skip: float) -> MeshInstance3D:
	var w := n + 1
	var v := PackedVector3Array()
	var nr := PackedVector3Array()
	var ix := PackedInt32Array()
	v.resize(w * w)
	nr.resize(w * w)
	for j in w:
		for i in w: v[j * w + i] = Vector3(o + i * step, h.call(i, j), o + j * step)
	for j in w:
		for i in w:
			nr[j * w + i] = Vector3(v[j * w + maxi(i - 1, 0)].y - v[j * w + mini(i + 1, n)].y, 2.0 * step, v[maxi(j - 1, 0) * w + i].y - v[mini(j + 1, n) * w + i].y).normalized()
	for j in n:
		for i in n:
			var a := j * w + i
			if skip > 0.0 and maxf(absf(v[a].x + step * 0.5), absf(v[a].z + step * 0.5)) < skip: continue
			ix.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nr
	arr[Mesh.ARRAY_INDEX] = ix
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

## cut into 25 squares, so the ground behind you is not drawn
func _mesh_near() -> void:
	const C := 38
	# phones: cliffs nobody walks on use squares twice as wide, with the seam between the two sizes closed
	var vh := hs.duplicate() if lite else hs
	var wide := {}
	if lite:
		for j in range(0, N - 1, 2): for i in range(0, N - 1, 2):
			var k := j * N + i
			if minf(minf(ds[k], ds[k + 2]), minf(ds[k + 2 * N], ds[k + 2 * N + 2])) > 9.0: wide[Vector2i(i, j)] = true
		for q in wide:
			var k: int = q.y * N + q.x
			vh[k + 1] = (hs[k] + hs[k + 2]) * 0.5
			vh[k + N] = (hs[k] + hs[k + 2 * N]) * 0.5
			vh[k + 2 * N + 1] = (hs[k + 2 * N] + hs[k + 2 * N + 2]) * 0.5
			vh[k + N + 2] = (hs[k + 2] + hs[k + 2 * N + 2]) * 0.5
	for cj in 5: for ci in 5:
		var v := PackedVector3Array()
		var nr := PackedVector3Array()
		var ix := PackedInt32Array()
		for j in C + 1: for i in C + 1:
			var a := ci * C + i
			var b := cj * C + j
			v.append(Vector3(a * STEP - SIZE * 0.5, vh[b * N + a], b * STEP - SIZE * 0.5))
			nr.append(Vector3(hs[b * N + maxi(a - 1, 0)] - hs[b * N + mini(a + 1, N - 1)], 2.0 * STEP, hs[maxi(b - 1, 0) * N + a] - hs[mini(b + 1, N - 1) * N + a]).normalized())
		for j in C: for i in C:
			var a := j * (C + 1) + i
			var q := Vector2i((ci * C + i) & ~1, (cj * C + j) & ~1)
			if wide.has(q):
				if i % 2 == 0 and j % 2 == 0: ix.append_array([a, a + 2, a + 2 * C + 2, a + 2, a + 2 * C + 4, a + 2 * C + 2])
				continue
			ix.append_array([a, a + 1, a + C + 1, a + 1, a + C + 2, a + C + 1])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nr
		arr[Mesh.ARRAY_INDEX] = ix
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

## Mountains to the horizon, joined to the edge of the zone.
func _mesh_far() -> void:
	var st := 38.0
	var n := int(FAR * 2.0 / st / 2.0) * 2
	var o := -n * st * 0.5
	far_h = func(x: float, z: float) -> float:
		var e := maxf(absf(x), absf(z)) - SIZE * 0.5
		var h := height(x, z)
		if e <= 0.0: return h - (0.0 if e > -st * 0.5 else 12.0)
		var c := crag.get_noise_2d(x * 0.32, z * 0.32)
		var land_h := h + (c + 0.12) * 330.0 * smoothstep(20.0, 520.0, e) * (0.35 if B.has("walls") else 1.0) + e * 0.05
		return lerpf(land_h, -14.0, smoothstep(0.0, 1.0, _shore(x, z) if absf(z) < 900.0 else 0.0))
	_sheet(n, st, o, func(i: int, j: int) -> float: return far_h.call(o + i * st, o + j * st), SIZE * 0.5 - st * 0.4)

## sea and marsh lie flat over everything; lava sits in its own bowls (and nobody walks into those)
func _liquids() -> void:
	if B.has("liquid") and B.liquid[0] != "lava":
		var pm := PlaneMesh.new()
		pm.size = Vector2(FAR * 2.0, FAR * 2.0) if stage.has("shore") or B.has("isle") else Vector2(SIZE, SIZE)
		if B.liquid[0] == "cloud":
			pm.subdivide_width = 110
			pm.subdivide_depth = 110
		_sea = _liquid(pm, Vector3(0, B.liquid[1], 0), B.liquid[0])
	for q in stage.get("pools", []):
		var c: Vector2 = q[0]
		var lvl: float = 0.0
		for i in 8: lvl += height(c.x + cos(i * 0.785) * float(q[1]) * 1.25, c.y + sin(i * 0.785) * float(q[1]) * 1.25) / 8.0
		var pm := PlaneMesh.new()
		pm.size = Vector2.ONE * float(q[1]) * 2.7
		_liquid(pm, Vector3(c.x, lvl - float(q[2]) * 0.42, c.y), q[3])
		if q[3] == "lava": solids.append([c, float(q[1]) * 1.02])

## the sea comes in and goes out: [low, high, seconds for the whole turn]
var _sea: MeshInstance3D
var tide_t := 0.0
var tide_up := false
func tide(dt: float, game: Node3D) -> void:
	if not stage.has("tide") or _sea == null: return
	var q: Array = stage.tide
	tide_t += dt
	var s := sin(TAU * tide_t / float(q[2]) - PI * 0.5)
	var up := cos(TAU * tide_t / float(q[2]) - PI * 0.5) > 0.0
	if up != tide_up:
		tide_up = up
		if game.goal >= 0 and game.mode == "play": game.hud.popup("THE TIDE IS COMING IN" if up else "THE TIDE IS GOING OUT", Color("8fe9ff"))
	water_y = lerpf(q[0], q[1], smoothstep(-0.85, 0.85, s))
	_sea.position.y = water_y
	(_sea.material_override as ShaderMaterial).set_shader_parameter("level", water_y)

func _liquid(m: Mesh, at: Vector3, kind: String) -> MeshInstance3D:
	var sh := Shader.new()
	sh.code = {"lava": LAVA, "cloud": CLOUD}.get(kind, WATER)
	var mt := ShaderMaterial.new()
	mt.shader = sh
	if kind == "cloud":
		mt.set_shader_parameter("depth_map", _depth_map())
		mt.set_shader_parameter("size", SIZE)
		mt.set_shader_parameter("level", at.y)
	elif kind != "lava":
		var c: Array = {"darkwater": [Vector3(0.02, 0.06, 0.09), Vector3(0.15, 0.24, 0.29), 0.9], "water": [Vector3(0.02, 0.30, 0.42), Vector3(0.16, 0.66, 0.70), 0.78], "swamp": [Vector3(0.07, 0.10, 0.05), Vector3(0.24, 0.30, 0.15), 0.72], "moonwater": [Vector3(0.05, 0.07, 0.28), Vector3(0.40, 0.46, 0.95), 0.80]}[kind]
		mt.set_shader_parameter("deep", c[0])
		mt.set_shader_parameter("shine", c[1])
		mt.set_shader_parameter("body", c[2])
		mt.set_shader_parameter("depth_map", _depth_map())
		mt.set_shader_parameter("size", SIZE)
		mt.set_shader_parameter("level", at.y)
		mt.set_shader_parameter("foamy", {"swamp": 0.08, "moonwater": 0.6}.get(kind, 1.0))
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mt
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

var _dm: ImageTexture
func _depth_map() -> ImageTexture:
	if _dm: return _dm
	var im := Image.create(N, N, false, Image.FORMAT_RF)
	for j in N: for i in N: im.set_pixel(i, j, Color(hs[j * N + i], 0, 0))
	im.convert(Image.FORMAT_RH)
	_dm = ImageTexture.create_from_image(im)
	return _dm

const WATER := """shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;
uniform vec3 deep; uniform vec3 shine; uniform float body = 0.8; uniform float size = 380.0; uniform float level = 2.0; uniform float foamy = 1.0;
uniform sampler2D depth_map : filter_linear, repeat_disable;
varying vec3 wp;
float n2(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(i, vec2(127.1, 311.7)), dot(i + vec2(1, 0), vec2(127.1, 311.7)), dot(i + vec2(0, 1), vec2(127.1, 311.7)), dot(i + vec2(1, 1), vec2(127.1, 311.7)))) * 43758.5);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz;
	float t = TIME;
	float a = n2(p * 0.35 + vec2(t * 0.35, t * 0.2)) + n2(p * 0.8 - vec2(t * 0.3, -t * 0.42)) * 0.5;
	float b = n2(p * 0.35 + vec2(t * 0.35 + 0.35, t * 0.2)) + n2(p * 0.8 - vec2(t * 0.3 - 0.35, -t * 0.42)) * 0.5;
	float near = smoothstep(260.0, 30.0, length(p - CAMERA_POSITION_WORLD.xz));
	vec3 wn = normalize(vec3((a - b) * 0.9 * near, 1.0, (n2(p * 0.35 + vec2(t * 0.35, t * 0.2 + 0.35)) - n2(p * 0.35 + vec2(t * 0.35, t * 0.2))) * 0.9 * near));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	vec2 uv = p / size + 0.5;
	float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
	float d = mix(9.0, level - texture(depth_map, uv).r, inside);
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float foam = smoothstep(0.55, 0.0, d + sin(t * 1.4 + n2(p * 0.2) * 7.0) * 0.16) * smoothstep(0.42, 0.72, n2(p * 1.9 + t * 0.25) + 0.25 * (1.0 - d));
	float glint = smoothstep(1.18, 1.3, a) * near;
	ALBEDO = mix(mix(shine, deep, smoothstep(0.1, 3.5, d)), shine * 1.25, fr * 0.65) + (foam * 0.65 + glint * 0.22) * foamy;
	ROUGHNESS = 0.42; SPECULAR = 0.22 * foamy;
	ALPHA = clamp(mix(0.30, body, smoothstep(0.0, 1.6, d)) + foam * 0.5 * foamy + fr * 0.25, 0.0, 0.97);
}
"""
const GROUND_LITE := """shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
uniform sampler2DArray layers : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cmap : source_color, filter_linear;
uniform sampler2D roads : filter_linear;
uniform float size = 380.0;
uniform vec3 grass_avg = vec3(0.36, 0.36, 0.063);
uniform float snow_line = 1150.0;
uniform vec4 towns[8];
uniform vec3 rock_a = vec3(0.62);
uniform vec3 rock_b = vec3(0.95);
uniform float light = 0.7;
uniform vec3 road_tint = vec3(1.0);
uniform float paving = 0.0;
uniform float band_k = 0.5;
varying highp vec3 wpos;
varying vec3 wnrm;
varying vec3 slow;     // the wide soft patches, worked out per corner
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	slow = vec3(0.92 + 0.16 * (sin(wpos.x * 0.03 + sin(wpos.z * 0.02) * 2.0) * 0.5 + 0.5), sin(wpos.x * 0.05) * 12.0, smoothstep(420.0, 140.0, distance(wpos, CAMERA_POSITION_WORLD)));
}
void fragment() {
	vec3 n = normalize(wnrm);
	float slope = clamp((1.0 - n.y) * 2.2, 0.0, 1.0);
	vec2 gu = wpos.xz / 11.0;
	vec2 muv = (wpos.xz + size * 0.5) / size;
	vec3 base = texture(cmap, muv).rgb;
	float greenish = clamp((base.g - max(base.r, base.b)) * 7.0 + 0.15, 0.0, 1.0);
	vec3 tg = texture(layers, vec3(gu, 0.0)).rgb / grass_avg;
	vec3 td = texture(layers, vec3(gu * 0.9, 2.0)).rgb;
	vec3 r3 = texture(layers, vec3((abs(n.z) > 0.5 ? wpos.xy : wpos.zy) / 9.0, 3.0)).rgb;
	vec3 col = base * slow.x * mix(vec3(1.0), mix(vec3(dot(tg, vec3(0.33))), tg, greenish), 0.6);
	float dirt = smoothstep(0.25, 0.75, texture(roads, muv).r + (sin(wpos.x * 0.7) + sin(wpos.z * 0.9)) * 0.045);
	col = mix(col, td * vec3(1.02, 0.97, 0.88), dirt * 0.92);
	float band = 0.5 + 0.5 * sin(wpos.y * 1.25 + sin(wpos.x * 0.11) * 1.6 + sin(wpos.z * 0.13) * 1.4);
	vec3 rocky = r3 * mix(rock_a, rock_b, 0.5 + (band - 0.5) * band_k * slow.z) * (0.8 + 0.4 * smoothstep(-0.2, 0.6, n.y));
	col = mix(col, rocky, smoothstep(0.34, 0.62, slope + (r3.g - 0.4) * 0.25));
	float snow = smoothstep(snow_line - 60.0, snow_line + 30.0, wpos.y + slow.y) * (1.0 - smoothstep(0.40, 1.15, slope + (r3.g - 0.4) * 0.9));
	col = mix(vec3(dot(col, vec3(0.333))), col, 1.08) * vec3(1.0, 1.0, 0.92);
	vec3 ice = mix(vec3(0.50, 0.58, 0.70), vec3(0.66, 0.71, 0.78), slow.x * 5.0 - 4.5) * (0.86 + 0.3 * td.g);
	ice = mix(ice, vec3(0.42, 0.47, 0.56) * (0.7 + 0.6 * td.g), dirt * 0.75);
	col *= mix(vec3(1.0), road_tint, dirt);
	if (paving > 0.5 && n.y > 0.75) {
		vec2 fp = wpos.xz / vec2(1.5, 1.0); fp.x += 0.5 * mod(floor(fp.y), 2.0);
		vec2 fc = abs(fract(fp) - 0.5) * vec2(1.5, 1.0);
		float mortar = smoothstep(0.045, 0.0, min(0.75 - fc.x, 0.5 - fc.y));
		vec3 stone = base * (0.82 + 0.34 * fract(sin(dot(floor(fp), vec2(12.98, 78.23))) * 437.58)) * (0.75 + 0.5 * r3.g);
		col = mix(stone, stone * 0.45, mortar);
	}
	ALBEDO = mix(col * light, ice, snow);
	ROUGHNESS = 0.95;
}
"""
const CLOUD := """shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
uniform float size = 380.0; uniform float level = 11.0;
uniform sampler2D depth_map : filter_linear, repeat_disable;
varying vec3 wp;
float n2(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(i, vec2(127.1, 311.7)), dot(i + vec2(1, 0), vec2(127.1, 311.7)), dot(i + vec2(0, 1), vec2(127.1, 311.7)), dot(i + vec2(1, 1), vec2(127.1, 311.7)))) * 43758.5);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y); }
float puff(vec2 p) { return n2(p * 0.010 + TIME * 0.006) * 0.55 + n2(p * 0.027 - TIME * 0.009) * 0.28 + n2(p * 0.075 + TIME * 0.012) * 0.17; }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; VERTEX.y += (puff(wp.xz) - 0.5) * 26.0; }
void fragment() {
	vec2 p = wp.xz;
	float a = puff(p);
	vec3 wn = normalize(vec3((a - puff(p + vec2(6.0, 0.0))) * 5.0, 1.0, (a - puff(p + vec2(0.0, 6.0))) * 5.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	vec3 c = mix(vec3(0.60, 0.68, 0.86), vec3(1.0, 0.98, 0.95), smoothstep(0.28, 0.66, a));
	ALBEDO = c * 0.92;
	EMISSION = c * 0.16;
	vec2 uv = p / size + 0.5;
	float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
	float d = mix(20.0, level + (a - 0.5) * 26.0 - texture(depth_map, uv).r, inside);
	ALPHA = clamp(smoothstep(0.0, 9.0, d), 0.0, 1.0);
	ROUGHNESS = 1.0;
}
"""
const LAVA := """shader_type spatial;
render_mode unshaded, cull_disabled;
varying vec3 wp;
float n2(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(i, vec2(127.1, 311.7)), dot(i + vec2(1, 0), vec2(127.1, 311.7)), dot(i + vec2(0, 1), vec2(127.1, 311.7)), dot(i + vec2(1, 1), vec2(127.1, 311.7)))) * 43758.5);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz * 0.55;
	float w = n2(p * 0.7 + TIME * 0.06) * 2.2;
	float r = abs(n2(p + w + vec2(TIME * 0.08, 0.0)) - 0.5) * 2.0;
	r = min(r, abs(n2(p * 2.1 - w + 9.0) - 0.5) * 2.4 + 0.12);
	float hot = 1.0 - smoothstep(0.0, 0.42, r);
	float pulse = 0.85 + 0.15 * sin(TIME * 1.7 + wp.x * 0.3);
	vec3 c = mix(vec3(0.20, 0.03, 0.01), vec3(1.0, 0.28, 0.03), smoothstep(0.0, 0.6, hot));
	ALBEDO = mix(c, vec3(1.0, 0.86, 0.35), smoothstep(0.6, 1.0, hot)) * pulse * 1.15;
}
"""

## The line where the open ground ends, as walkable loops: city walls follow it.
func rim(level: float) -> Array:
	var next := {}
	var pts := {}
	var key := func(i: int, j: int, v: bool) -> int: return (j * N + i) * 2 + int(v)
	for j in N - 1:
		for i in N - 1:
			var a := ds[j * N + i] - level
			var b := ds[j * N + i + 1] - level
			var c := ds[(j + 1) * N + i + 1] - level
			var d := ds[(j + 1) * N + i] - level
			var e: Array = []     # crossings: [edge key, inside-first?]
			var put := func(k: int, x0: float, y0: float, x1: float, y1: float, f0: float, f1: float) -> void:
				var t := f0 / (f0 - f1)
				pts[k] = Vector2(lerpf(x0, x1, t), lerpf(y0, y1, t)) * STEP - Vector2.ONE * SIZE * 0.5
				e.append([k, f0 < 0.0])
			if (a < 0.0) != (b < 0.0): put.call(key.call(i, j, false), i, j, i + 1, j, a, b)
			if (b < 0.0) != (c < 0.0): put.call(key.call(i + 1, j, true), i + 1, j, i + 1, j + 1, b, c)
			if (c < 0.0) != (d < 0.0): put.call(key.call(i, j + 1, false), i + 1, j + 1, i, j + 1, c, d)
			if (d < 0.0) != (a < 0.0): put.call(key.call(i, j, true), i, j + 1, i, j, d, a)
			if e.size() == 2:
				if e[0][1]: next[e[0][0]] = e[1][0]
				else: next[e[1][0]] = e[0][0]
	var loops: Array = []
	while not next.is_empty():
		var k0: int = next.keys()[0]
		var l := PackedVector2Array()
		var k := k0
		while next.has(k):
			l.append(pts[k])
			var q: int = next[k]
			next.erase(k)
			k = q
		if pts.has(k): l.append(pts[k])
		# even spacing, about 3 m
		var o := PackedVector2Array([l[0]])
		for q in l: if q.distance_to(o[o.size() - 1]) >= 3.0: o.append(q)
		if o.size() > 6:
			o.append(o[0])
			loops.append(o)
	return loops

func _gate(g: Array) -> void:
	var a: Dictionary = stage.areas[g[0]]
	var b: Dictionary = stage.areas[g[1]]
	var ab: Vector2 = b.p - a.p
	var l := ab.length()
	var t := (float(a.r) + (l - float(a.r) - float(b.r)) * 0.5) / l
	var w := 8.0
	for p in stage.paths: if p[0] == g[0] and p[1] == g[1]: w = p[2]
	var c: Vector2 = a.p + ab * t
	var node := Node3D.new()
	add_child(node)
	node.position = Vector3(c.x, height(c.x, c.y), c.y)
	node.rotation.y = atan2(-ab.x, -ab.y)
	# a wall of rune light between two crystal pylons (the world's old technology)
	var q := QuadMesh.new()
	q.size = Vector2(w * 2.0 + 12.0, 11.0)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.position.y = 4.6
	var sh := Shader.new()
	sh.code = GATE_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("w", q.size.x)
	m.set_shader_parameter("fade", 0.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	for s in [-1.0, 1.0]:
		var pad: Node3D = (load("res://assets/ruin3/crystal_pad.glb") as PackedScene).instantiate()
		node.add_child(pad)
		pad.scale = Vector3.ONE * 1.3
		var o := Vector2(ab.normalized().orthogonal() * s * (w + 0.5)) + c
		pad.position = node.to_local(Vector3(o.x, height(o.x, o.y) - 0.1, o.y)) if node.is_inside_tree() else Vector3(s * (w + 0.5), 0, 0)
	gates.append({"a": g[0], "b": g[1], "goal": g[2], "c": c, "d": ab.normalized(), "w": w, "open": false, "node": node, "mat": m, "wall": mi})

func open_gates(goal: int) -> bool:
	var any := false
	for g in gates:
		if g.goal == goal and not g.open:
			g.open = true
			any = true
			var tw := create_tween()
			tw.tween_property(g.mat, "shader_parameter/fade", 1.0, 1.2)
			tw.tween_callback((g.wall as Node).queue_free)
	for g in gates: if g.goal == goal: _unshut(g)
	return any

const GATE_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform float w = 20.0;
uniform float fade = 0.0;
void fragment() {
	vec2 p = vec2(UV.x * w, (1.0 - UV.y) * 11.0);
	vec2 g = p * 0.8; g.x += floor(mod(g.y, 2.0)) * 0.5;
	vec2 c = abs(fract(g) - 0.5);
	float line = smoothstep(0.4, 0.5, max(c.x, c.y));
	float sweep = pow(0.5 + 0.5 * sin(p.y * 1.4 - TIME * 3.0 + sin(p.x * 0.6)), 6.0);
	float v = (0.10 + line * 0.45 + sweep * 0.35) * smoothstep(1.0, 0.25, 1.0 - UV.y) + smoothstep(0.93, 1.0, UV.y) * 1.2;
	float side = smoothstep(0.0, 0.08, UV.x) * smoothstep(1.0, 0.92, UV.x);
	ALBEDO = vec3(0.25, 0.85, 1.0) * v * side * step(fade, 0.999) * (1.0 - fade) * (1.0 + 3.0 * fade);
}
"""
