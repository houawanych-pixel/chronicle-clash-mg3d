extends Node3D
## One walled battle zone. Open areas joined by passes, cliffs all round (you see and fight one section at a time),
## painted with the Wilds' ground shader. Everything stands on height(x, z); keep() holds anyone inside the walls.
## Gives wild_grass.gd and wild_flora.gd the same calls as wild_land.gd, so both grow here unchanged.
const Wild = preload("res://scripts/cc/wilds/wild_land.gd")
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

func build(st: Dictionary) -> void:
	stage = st
	biome = st.biome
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
	if d > 0.0:
		var c := crag.get_noise_2d(x, z)
		# two broken steps of rock with ledges, not one smooth bank
		var e := d + chip.get_noise_2d(x, z) * 4.5 * smoothstep(0.0, 3.0, d)
		h += smoothstep(0.0, 4.2, e) * (8.0 + c * 4.0) + smoothstep(6.0, 10.5, e) * (8.0 + c * 7.0) + maxf(0.0, d - 9.0) * 0.32 + (c + 0.25) * 26.0 * smoothstep(8.0, 70.0, d)
		h += absf(chip.get_noise_2d(x * 1.7, z * 1.7)) * 3.2 * smoothstep(0.5, 4.0, d)
	return h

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
func in_town(x: float, z: float, _pad := 0.0) -> bool: return absf(x) > SIZE * 0.5 - 4.0 or absf(z) > SIZE * 0.5 - 4.0 or outside(x, z) < 5.0
func grass_scale(x: float, z: float) -> float: return lerpf(0.5, 0.95, smoothstep(-6.0, 2.0, outside(x, z)))
func green(x: float, z: float) -> float:
	if biome == "snow": return 0.0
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
	for s in solids:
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

# --- the way there: a walkable grid, shut gates blocked
const WAY := 4.0
func _ways() -> void:
	way.clear()
	var n := int(SIZE / WAY)
	way.region = Rect2i(0, 0, n, n)
	way.cell_size = Vector2(WAY, WAY)
	way.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	way.update()
	for j in n:
		for i in n:
			var x := (i + 0.5) * WAY - SIZE * 0.5
			var z := (j + 0.5) * WAY - SIZE * 0.5
			var d := outside(x, z)
			var shut := d > -1.2
			if not shut: for g in gates:
				if g.open: continue
				var o := Vector2(x, z) - (g.c as Vector2)
				if absf(o.dot(g.d)) < 3.2 and absf(o.dot((g.d as Vector2).orthogonal())) < float(g.w) + 8.0: shut = true
			if not shut: for s in solids: if (s[0] as Vector2).distance_to(Vector2(x, z)) < s[1] + 1.0: shut = true
			if shut: way.set_point_solid(Vector2i(i, j))
			elif d > -4.0: way.set_point_weight_scale(Vector2i(i, j), 2.5)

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
	var low := {"meadow": Color(0.27, 0.40, 0.12), "autumn": Color(0.38, 0.36, 0.13), "snow": Color(0.80, 0.86, 0.93)}[biome] as Color
	var hi := {"meadow": Color(0.38, 0.47, 0.16), "autumn": Color(0.48, 0.38, 0.15), "snow": Color(0.90, 0.94, 0.98)}[biome] as Color
	for j in N:
		for i in N:
			var k := j * N + i
			var x := i * STEP - SIZE * 0.5
			var z := j * STEP - SIZE * 0.5
			var c := low.lerp(hi, clampf(bump.get_noise_2d(x * 0.6, z * 0.6) + 0.5, 0.0, 1.0))
			if ds[k] > 6.0: c = c.darkened(0.14)
			im.set_pixel(i, j, c)
			rd.set_pixel(i, j, Color(rs[k] * (0.55 if biome == "snow" else 1.0), 0, 0))
			# the battle map: open ground bright, cliffs shaded away
			var hx := hs[j * N + mini(i + 1, N - 1)] - hs[j * N + maxi(i - 1, 0)]
			var hz := hs[mini(j + 1, N - 1) * N + i] - hs[maxi(j - 1, 0) * N + i]
			var lit := clampf(0.72 - (hx + hz) * 0.05, 0.35, 1.1)
			var m := c.lerp(Color(0.72, 0.58, 0.38), rs[k] * 0.85) * lit
			var inside := 1.0 - smoothstep(-1.0, 3.0, ds[k])
			m = (m * 0.35).lerp(m * 1.25, inside)
			var edge := 1.0 - smoothstep(0.0, 2.2, absf(ds[k]))
			m = m.lerp(Color(0.95, 0.82, 0.5), edge * 0.7)
			m.a = 0.95 - smoothstep(14.0, 40.0, ds[k]) * 0.95
			mp.set_pixel(i, j, m)
	map_tex = ImageTexture.create_from_image(mp)
	var sh := Shader.new()
	sh.code = Wild.GROUND_SHADER.replace("col = mix(col, tr * vec3(0.92, 0.88, 0.8), smoothstep(0.72, 0.97, slope));", """
	float band = 0.5 + 0.5 * sin(wpos.y * 1.25 + sin(wpos.x * 0.11) * 1.6 + sin(wpos.z * 0.13) * 1.4);
	vec3 r3 = mix(texture(layers, vec3(wpos.zy / 9.0, 3.0)).rgb, texture(layers, vec3(wpos.xy / 9.0, 3.0)).rgb, smoothstep(0.35, 0.65, abs(wnrm.z)));
	vec3 rocky = r3 * mix(rock_a, rock_b, band) * (0.8 + 0.4 * smoothstep(-0.2, 0.6, wnrm.y));
	col = mix(col, rocky, smoothstep(0.34, 0.62, slope + (r3.g - 0.4) * 0.25));""").replace("uniform float size = 15000.0;", "uniform float size = 15000.0;\nuniform vec3 rock_a = vec3(0.62, 0.60, 0.62);\nuniform vec3 rock_b = vec3(0.98, 0.93, 0.88);\nuniform float light = 0.7;").replace("ALBEDO = col;", """float drift = 0.5 + 0.5 * sin(wpos.x * 0.21 + sin(wpos.z * 0.17) * 2.0) * sin(wpos.z * 0.24 + 1.0);
	vec3 ice = mix(vec3(0.50, 0.58, 0.70), vec3(0.66, 0.71, 0.78), drift) * (0.82 + 0.3 * tf.g / 0.5 * 0.5);
	ice = mix(ice, vec3(0.42, 0.47, 0.56) * (0.7 + 0.6 * td.g), dirt * 0.75);
	ALBEDO = mix(col * light, ice, snow);""").replace("col, 1.35) * vec3(1.04, 1.0, 0.86)", "col, 1.08) * vec3(1.0, 1.0, 0.92)")
	mat = ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("layers", Wild.ground_layers())
	if biome == "autumn": mat.set_shader_parameter("light", 0.92)
	if biome == "snow":
		mat.set_shader_parameter("rock_a", Vector3(0.50, 0.58, 0.72))
		mat.set_shader_parameter("rock_b", Vector3(0.78, 0.88, 1.02))
	mat.set_shader_parameter("size", SIZE)
	mat.set_shader_parameter("snow_line", -900.0 if biome == "snow" else 1150.0)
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

func _mesh_near() -> void:
	_sheet(N - 1, STEP, -SIZE * 0.5, func(i: int, j: int) -> float: return hs[j * N + i], 0.0)

## Mountains to the horizon, joined to the edge of the zone.
func _mesh_far() -> void:
	var st := 38.0
	var n := int(FAR * 2.0 / st / 2.0) * 2
	var o := -n * st * 0.5
	_sheet(n, st, o, func(i: int, j: int) -> float:
		var x := o + i * st
		var z := o + j * st
		var e := maxf(absf(x), absf(z)) - SIZE * 0.5
		var h := height(x, z)
		if e <= 0.0: return h - (0.0 if e > -st * 0.5 else 12.0)
		var c := crag.get_noise_2d(x * 0.32, z * 0.32)
		return h + (c + 0.12) * 330.0 * smoothstep(20.0, 520.0, e) + e * 0.05, SIZE * 0.5 - st * 0.4)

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
	if any: _ways()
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
