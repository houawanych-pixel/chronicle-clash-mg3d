extends Node3D
## The Wilds: a Breath of the Wild-style valley (owner, Nov 29 2026: "transfer that terrain of the new style to
## Chronicle Clash"; the smooth land was built for Homelancer first, too heavy for a phone at flying speed, right for
## walking). A SIZE x SIZE valley of rolling meadows and hills, ringed by mountains, with lakes in the low ground.
##
## It loads in sections round you (owner: "it should load in sections"):
##   - far: one light sheet of the whole valley (FAR_STEP m between points), always there;
##   - near: CHUNK m squares at NEAR_STEP m, NEAR_RING chunks each way round you, built a couple a frame, each with
##     its own collision (a height map at 1 m) so Lance walks, climbs and slides on the real ground; the far sheet is
##     cut out under them so the two never fight.
## The ground is painted (grass, forest floor, dirt, rock, snow on the peaks) from one texture array
## (assets/nature/ground), lit soft (wrapped light) like Breath of the Wild.

const SIZE := 1024.0          # m across the valley (it runs -SIZE/2 .. SIZE/2 both ways)
const CHUNK := 64.0           # m: a near section
const NEAR_STEP := 2.0        # m between the near ground's points (the collision is 1 m)
const NEAR_RING := 2          # near sections each way round the one you stand in (5 x 5)
const FAR_STEP := 8.0         # m between the far sheet's points
const SEA := 0.0              # the lakes' level
const SNOW_LINE := 125.0      # m: above this the peaks turn white

var noise_hills := FastNoiseLite.new()
var noise_detail := FastNoiseLite.new()
var noise_lakes := FastNoiseLite.new()
var noise_ridge := FastNoiseLite.new()
var chunks := {}              # Vector2i -> {"mesh": MeshInstance3D, "body": StaticBody3D}
var _queue: Array = []
var far: MeshInstance3D
var water: Node3D
var ground_mat: ShaderMaterial
var far_mat: ShaderMaterial
var focus: Node3D             # usually the player
var built := 0                # (tests)

func _ready() -> void:
	noise_hills.seed = 7
	noise_hills.frequency = 0.0042
	noise_hills.fractal_octaves = 4
	noise_detail.seed = 19
	noise_detail.frequency = 0.03
	noise_detail.fractal_octaves = 2
	noise_lakes.seed = 41
	noise_lakes.frequency = 0.0055
	noise_ridge.seed = 3
	noise_ridge.frequency = 0.008
	noise_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise_ridge.fractal_octaves = 3
	_pick_towns()
	ground_mat = make_material()
	far_mat = make_material()
	_build_far()
	_build_water()

# ---------------------------------------------------------------- towns

## The towns (owner, Nov 29 2026: "a map like New Terra ... instead of the city, regular types of cities with
## dungeons ... not futuristic"): {name, pos (the middle, on its levelled ground), yaw, layout}. Picked on wide, gentle
## meadows away from the lakes and the rim, far apart; the ground is levelled round each one (TOWN_R, easing out to
## TOWN_EASE), its square and the four roads out of it painted in as dirt.
const TOWN_NAMES := ["Brookhollow", "Thornwick", "Ashford"]
const TOWN_R := 38.0
const TOWN_EASE := 62.0
const TOWN_ROAD := 3.2       # m: half the width of the roads out of a town
var towns: Array = []

func _pick_towns() -> void:
	towns.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1187
	var best: Array = []
	for i in 900:
		var x := rng.randf_range(-330.0, 330.0)
		var z := rng.randf_range(-330.0, 330.0)
		var dc := Vector2(x, z).length()
		if dc < 110.0 or dc > 400.0: continue
		var h0 := _raw(x, z)
		if h0 < 5.0 or h0 > 42.0: continue
		var lo := h0
		var hi := h0
		var wet := false
		for k in 16:
			var a := TAU * k / 16.0
			for rr in [20.0, 40.0, 58.0]:
				var hh := _raw(x + cos(a) * rr, z + sin(a) * rr)
				lo = minf(lo, hh)
				hi = maxf(hi, hh)
				if hh < SEA + 1.5: wet = true
		if wet: continue
		best.append([hi - lo, Vector2(x, z)])
	best.sort_custom(func(a, b): return a[0] < b[0])
	for b in best:
		if towns.size() >= TOWN_NAMES.size(): break
		var p: Vector2 = b[1]
		var ok := true
		for t in towns: if Vector2(t.pos.x, t.pos.z).distance_to(p) < 240.0: ok = false
		if not ok: continue
		var lv := 0.0
		for k in 12: lv += _raw(p.x + cos(TAU * k / 12.0) * 18.0, p.y + sin(TAU * k / 12.0) * 18.0)
		lv = lv / 12.0
		var i := towns.size()
		towns.append({"name": TOWN_NAMES[i], "pos": Vector3(p.x, lv, p.y), "yaw": rng.randf() * TAU, "layout": i % 2})
	_pick_gates()

## Dungeon gates: a crystal warp pad at the end of one of a town's roads (the road leads you to it), on a small
## levelled dais. {name, stage (the dungeon it opens), pos, town}.
const GATES := [["Sky Citadel Gate", "citadel", 0]]
const GATE_R := 7.0
const GATE_EASE := 15.0
var gates: Array = []

func _pick_gates() -> void:
	gates.clear()
	for g in GATES:
		var t: Dictionary = towns[int(g[2])] if int(g[2]) < towns.size() else {}
		if t.is_empty(): continue
		var best := Vector3.INF
		var bs := INF
		for k in 4:
			for dist in [95.0, 110.0, 80.0, 125.0]:
				var d := Vector2(0, dist).rotated(float(t.yaw) + PI * 0.5 * k)
				var x := float(t.pos.x) + d.x
				var z := float(t.pos.z) + d.y
				if absf(x) > 380.0 or absf(z) > 380.0: continue
				var h0 := _raw(x, z)
				if h0 < SEA + 2.0: continue
				var lo := h0
				var hi := h0
				for a in 8:
					var hh := _raw(x + cos(TAU * a / 8.0) * 12.0, z + sin(TAU * a / 8.0) * 12.0)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
					if hh < SEA + 1.0: hi = INF
				if hi - lo < bs:
					bs = hi - lo
					best = Vector3(x, h0, z)
		if best != Vector3.INF:
			gates.append({"name": g[0], "stage": g[1], "pos": best, "town": t.name})
## 0 out of town .. 1 on a town's square or the roads out of it (no grass or trees there; painted dirt).
func town_clear(x: float, z: float) -> float:
	var c := 0.0
	for t in towns:
		var d := Vector2(x - t.pos.x, z - t.pos.z)
		var dl := d.length()
		if dl > TOWN_EASE: continue
		c = maxf(c, 1.0 - smoothstep(9.0, 12.0, dl))
		var ax := d.rotated(-float(t.yaw))
		var road := 1.0 - smoothstep(TOWN_ROAD - 1.0, TOWN_ROAD + 0.8, minf(absf(ax.x), absf(ax.y)))
		c = maxf(c, road * (1.0 - smoothstep(TOWN_R, TOWN_EASE, dl)))
	return c

## How much a town keeps trees and big rocks away here (0 .. 1).
func in_town(x: float, z: float, pad := 0.0) -> bool:
	for t in towns:
		if Vector2(x - t.pos.x, z - t.pos.z).length() < TOWN_R + pad: return true
	for g in gates:
		if Vector2(x - g.pos.x, z - g.pos.z).length() < GATE_R + pad: return true
	return false

## The ground's height at a point (m): the wild land, levelled round the towns.
func height(x: float, z: float) -> float:
	var h := _raw(x, z)
	for t in towns:
		var d := Vector2(x - t.pos.x, z - t.pos.z).length()
		if d < TOWN_EASE: h = lerpf(h, float(t.pos.y), 1.0 - smoothstep(TOWN_R, TOWN_EASE, d))
	for g in gates:
		var d := Vector2(x - g.pos.x, z - g.pos.z).length()
		if d < GATE_EASE: h = lerpf(h, float(g.pos.y), 1.0 - smoothstep(GATE_R, GATE_EASE, d))
	return h

## The wild land (m). Meadows and rolling hills in the middle, mountains rising toward the rim, lakes sunk into the
## low ground (under SEA).
func _raw(x: float, z: float) -> float:
	var h := 14.0 + noise_hills.get_noise_2d(x, z) * 26.0 + noise_detail.get_noise_2d(x, z) * 2.2
	# the rim: mountains ring the valley so it reads as one place (and holds you in)
	var e := maxf(absf(x), absf(z)) / (SIZE * 0.5)
	var rim := smoothstep(0.62, 0.98, e)
	h += rim * (90.0 + 80.0 * (0.5 + 0.5 * noise_ridge.get_noise_2d(x, z)))
	# a few hills grow into ridges inside the valley too
	h += smoothstep(0.35, 0.8, noise_hills.get_noise_2d(x * 0.6 + 400.0, z * 0.6)) * 40.0 * (0.5 + 0.5 * noise_ridge.get_noise_2d(x, z))
	# lakes: where the lake pattern peaks in the low ground, the land sinks under the water
	var lk := smoothstep(0.28, 0.48, noise_lakes.get_noise_2d(x, z)) * (1.0 - smoothstep(18.0, 40.0, h)) * (1.0 - rim)
	if lk > 0.0: h = lerpf(h, minf(h, SEA - 6.0), lk)
	# the start (the middle) is a flat-ish meadow
	var c := clampf(1.0 - Vector2(x, z).length() / 60.0, 0.0, 1.0)
	h = lerpf(h, 16.0, c * c * 0.85)
	return h

func is_water(x: float, z: float) -> bool: return height(x, z) < SEA + 0.3
func slope(x: float, z: float) -> float:
	var h := height(x, z)
	return maxf(absf(height(x + 1.5, z) - h), absf(height(x, z + 1.5) - h)) / 1.5
## How green the ground is here (0 bare rock / snow / water .. 1 meadow): grass and flowers use it.
func green(x: float, z: float) -> float:
	var h := height(x, z)
	if h < SEA + 0.6: return 0.0
	return (1.0 - smoothstep(0.55, 1.0, slope(x, z))) * (1.0 - smoothstep(SNOW_LINE - 30.0, SNOW_LINE, h)) * (1.0 - town_clear(x, z))

## The valley as a picture for the radar and the map: n x n pixels over the whole valley (row 0 = north, -z),
## painted like the ground (meadow, forest floor, rock, snow, lakes by depth) with soft hill shading from the sun.
var _map_tex: ImageTexture
func map_texture(n := 256) -> ImageTexture:
	if _map_tex != null: return _map_tex
	var im := Image.create(n, n, false, Image.FORMAT_RGB8)
	var step := SIZE / n
	var h0 := -SIZE * 0.5
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	for j in n:
		for i in n:
			hs[j * n + i] = height(h0 + (i + 0.5) * step, h0 + (j + 0.5) * step)
	var light := Vector3(-0.6, 1.0, -0.5).normalized()
	for j in n:
		for i in n:
			var h := hs[j * n + i]
			var hx := hs[j * n + mini(i + 1, n - 1)] - hs[j * n + maxi(i - 1, 0)]
			var hz := hs[mini(j + 1, n - 1) * n + i] - hs[maxi(j - 1, 0) * n + i]
			var nrm := Vector3(-hx, 4.0 * step, -hz).normalized()
			var sl := (1.0 - nrm.y) * 2.2
			var c: Color
			if h < SEA:
				c = Color(0.28, 0.66, 0.72).lerp(Color(0.06, 0.28, 0.42), clampf((SEA - h) / 6.0, 0.0, 1.0))
			else:
				var x := h0 + (i + 0.5) * step
				var z := h0 + (j + 0.5) * step
				var pa := sin(x * 0.004 + sin(z * 0.003) * 2.0) * 0.5 + 0.5
				c = Color(0.36, 0.55, 0.24).lerp(Color(0.52, 0.62, 0.3), pa * 0.7)
				c = c.lerp(Color(0.55, 0.52, 0.46), smoothstep(0.55, 0.95, sl))
				c = c.lerp(Color(0.93, 0.95, 0.98), smoothstep(SNOW_LINE - 12.0, SNOW_LINE + 8.0, h) * (1.0 - smoothstep(0.8, 0.98, sl)))
				c = c.lerp(Color(0.78, 0.72, 0.55), 1.0 - smoothstep(0.2, 1.6, h))
				c = c.lerp(Color(0.66, 0.55, 0.38), town_clear(x, z))
				var sh := clampf(nrm.dot(light), 0.0, 1.0)
				c = c * (0.62 + 0.5 * sh)
			im.set_pixel(i, j, c)
	_map_tex = ImageTexture.create_from_image(im)
	return _map_tex

func set_focus(n: Node3D) -> void:
	focus = n

func _process(_dt: float) -> void:
	if focus == null or not is_instance_valid(focus): return
	var p := focus.global_position
	var c0 := Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))
	var want := {}
	for dz in range(-NEAR_RING, NEAR_RING + 1):
		for dx in range(-NEAR_RING, NEAR_RING + 1):
			var k := c0 + Vector2i(dx, dz)
			if absf((k.x + 0.5) * CHUNK) > SIZE * 0.5 or absf((k.y + 0.5) * CHUNK) > SIZE * 0.5: continue
			want[k] = true
	for k in chunks.keys():
		if not want.has(k):
			for n in chunks[k].values(): if is_instance_valid(n): (n as Node).queue_free()
			chunks.erase(k)
	_queue = want.keys().filter(func(k): return not chunks.has(k))
	_queue.sort_custom(func(a, b): return Vector2(a - c0).length_squared() < Vector2(b - c0).length_squared())
	var made := 0
	for k in _queue:
		if made >= (3 if chunks.size() < 9 else 1): break
		chunks[k] = _build_chunk(k)
		made += 1
	# the far sheet is cut out under the near sections that are built (a square, the ring round you)
	var lo := c0 - Vector2i(NEAR_RING, NEAR_RING)
	var hi := c0 + Vector2i(NEAR_RING + 1, NEAR_RING + 1)
	var all_in := true
	for k in want: if not chunks.has(k): all_in = false
	far_mat.set_shader_parameter("hole", Vector4(lo.x * CHUNK, lo.y * CHUNK, hi.x * CHUNK, hi.y * CHUNK) if all_in else Vector4(0, 0, 0, 0))

## Everything round you is built (tests and the start screen wait for this).
func ready_round(p: Vector3) -> bool:
	var c0 := Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var k := c0 + Vector2i(dx, dz)
			if absf((k.x + 0.5) * CHUNK) > SIZE * 0.5 or absf((k.y + 0.5) * CHUNK) > SIZE * 0.5: continue
			if not chunks.has(k): return false
	return true

func _build_chunk(k: Vector2i) -> Dictionary:
	var x0 := k.x * CHUNK
	var z0 := k.y * CHUNK
	# heights at 1 m (the collision), the mesh uses every NEAR_STEP-th point
	var n1 := int(CHUNK) + 1
	var hs := PackedFloat32Array()
	hs.resize(n1 * n1)
	for j in n1:
		for i in n1:
			hs[j * n1 + i] = height(x0 + i, z0 + j)
	var body := StaticBody3D.new()
	body.name = "Ground_%d_%d" % [k.x, k.y]
	body.set_meta("surface", "grass")
	body.add_to_group("cc_climbable")
	var cs := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = n1
	hm.map_depth = n1
	hm.map_data = hs
	cs.shape = hm
	body.add_child(cs)
	add_child(body)
	body.position = Vector3(x0 + CHUNK * 0.5, 0.0, z0 + CHUNK * 0.5)   # (a height map shape is centred on its node)
	var mi := MeshInstance3D.new()
	mi.name = "GroundMesh_%d_%d" % [k.x, k.y]
	var s := int(NEAR_STEP)
	var n := int(CHUNK / NEAR_STEP)
	mi.mesh = _sheet(n, NEAR_STEP, func(i: int, j: int) -> float: return hs[(j * s) * n1 + i * s])
	mi.material_override = ground_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = Vector3(x0, 0.0, z0)
	built += 1
	return {"mesh": mi, "body": body}

func _build_far() -> void:
	var n := int(SIZE / FAR_STEP)
	var h0 := -SIZE * 0.5
	far = MeshInstance3D.new()
	far.name = "FarGround"
	far.mesh = _sheet(n, FAR_STEP, func(i: int, j: int) -> float: return height(h0 + i * FAR_STEP, h0 + j * FAR_STEP) - 0.25)
	far.material_override = far_mat
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(far)
	far.position = Vector3(h0, 0.0, h0)

## A grid of (n+1)^2 points `step` apart from its corner, heights from h(i, j), with smooth normals.
func _sheet(n: int, step: float, h: Callable) -> ArrayMesh:
	var w := n + 1
	var hs := PackedFloat32Array()
	hs.resize(w * w)
	for j in w:
		for i in w:
			hs[j * w + i] = h.call(i, j)
	var verts := PackedVector3Array()
	var nrm := PackedVector3Array()
	verts.resize(w * w)
	nrm.resize(w * w)
	for j in w:
		for i in w:
			var k := j * w + i
			verts[k] = Vector3(i * step, hs[k], j * step)
			var hl := hs[j * w + maxi(i - 1, 0)]
			var hr := hs[j * w + mini(i + 1, n)]
			var hu := hs[maxi(j - 1, 0) * w + i]
			var hd := hs[mini(j + 1, n) * w + i]
			nrm[k] = Vector3(hl - hr, 2.0 * step, hu - hd).normalized()
	var idx := PackedInt32Array()
	for j in n:
		for i in n:
			var a := j * w + i
			idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])   # (clockwise seen from above: Godot's front)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

# ---------------------------------------------------------------- the painted ground

const GROUND_SHADER := """shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
uniform sampler2DArray layers : source_color, filter_linear_mipmap, repeat_enable;   // grass, forest floor, dirt, rock
uniform vec3 meadow_a = vec3(0.25, 0.40, 0.15);
uniform vec3 meadow_b = vec3(0.47, 0.56, 0.22);
uniform vec3 grass_avg = vec3(0.36, 0.36, 0.063);
uniform float snow_line = 125.0;
uniform vec4 hole = vec4(0.0);   // (far sheet) x0 z0 x1 z1: not drawn there (the near sections are)
uniform vec4 towns[3];           // x, z, yaw, 1 = there: the square and roads are dirt
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	if (hole.z > hole.x && wpos.x > hole.x && wpos.x < hole.z && wpos.z > hole.y && wpos.z < hole.w) discard;
	float slope = clamp((1.0 - wnrm.y) * 2.2, 0.0, 1.0);
	vec2 gu = wpos.xz / 11.0;
	float pa = sin(wpos.x * 0.004 + sin(wpos.z * 0.003) * 2.0) * 0.5 + 0.5;
	float pb = sin(wpos.z * 0.011 - wpos.x * 0.007) * 0.5 + 0.5;
	vec3 meadow = mix(meadow_a, meadow_b, pa * 0.7 + pb * 0.3);
	float near_g = clamp(1.0 - length(VERTEX) / 900.0, 0.0, 1.0);
	vec3 tg = mix(texture(layers, vec3(gu, 0.0)).rgb, texture(layers, vec3(gu * 0.19 + 0.31, 0.0)).rgb, 0.4) / grass_avg;
	vec3 tf = mix(texture(layers, vec3(gu * 0.8, 1.0)).rgb, texture(layers, vec3(gu * 0.17 + 0.57, 1.0)).rgb, 0.35);
	vec3 td = mix(texture(layers, vec3(gu * 0.9, 2.0)).rgb, texture(layers, vec3(gu * 0.21 + 0.13, 2.0)).rgb, 0.35);
	vec2 ru = vec2(wpos.x + wpos.z, wpos.y * 1.3) / 16.0;
	vec3 tr = mix(texture(layers, vec3(ru, 3.0)).rgb, texture(layers, vec3(wpos.xz / 16.0, 3.0)).rgb, 1.0 - slope);
	vec3 grass = meadow * mix(vec3(1.0), tg, 0.75 * near_g);
	float fpatch = smoothstep(0.55, 0.8, sin(wpos.x * 0.006 + 1.7) * sin(wpos.z * 0.0052 - 0.6) * 0.5 + 0.5 + 0.25 * sin(wpos.x * 0.021 + wpos.z * 0.017));
	float dpatch = smoothstep(0.62, 0.86, sin(wpos.x * 0.009 - 0.4) * sin(wpos.z * 0.0077 + 1.2) * 0.5 + 0.5 + 0.2 * sin(wpos.x * 0.033 - wpos.z * 0.027)) + smoothstep(0.55, 0.75, slope) * 0.45;
	vec3 col = mix(grass, tf * 0.85, fpatch * 0.55);
	col = mix(col, td, clamp(dpatch, 0.0, 1.0) * 0.8);
	for (int i = 0; i < 3; i++) {
		if (towns[i].w < 0.5) continue;
		vec2 d = wpos.xz - towns[i].xy;
		float dl = length(d);
		if (dl > 62.0) continue;
		float cy = cos(towns[i].z), sy = sin(towns[i].z);
		vec2 ax = vec2(d.x * cy + d.y * sy, -d.x * sy + d.y * cy);
		float wob = sin(wpos.x * 0.7) * 0.3 + sin(wpos.z * 0.9) * 0.3;
		float road = (1.0 - smoothstep(2.2 + wob, 4.0 + wob, min(abs(ax.x), abs(ax.y)))) * (1.0 - smoothstep(38.0, 62.0, dl));
		float sq = 1.0 - smoothstep(9.0 + wob, 12.5 + wob, dl);
		float dirt = max(road, sq);
		vec3 path = mix(td * vec3(1.05, 1.0, 0.9), tf * 0.9, 0.25 + 0.2 * sin(wpos.x * 1.3 + wpos.z * 0.8));
		col = mix(col, path, dirt * 0.92);
	}
	col = mix(col, tr * vec3(0.92, 0.88, 0.8), smoothstep(0.72, 0.97, slope));
	// wet sand and pebbles at the lake shores, snow on the peaks (not on the steepest faces)
	col = mix(col, td * vec3(0.8, 0.78, 0.72), 1.0 - smoothstep(0.2, 2.2, wpos.y));
	float snow = smoothstep(snow_line - 12.0, snow_line + 8.0, wpos.y + sin(wpos.x * 0.05) * 6.0) * (1.0 - smoothstep(0.8, 0.98, slope));
	col = mix(col, vec3(0.93, 0.95, 0.98), snow);
	ALBEDO = col;
	ROUGHNESS = 0.95;
}
"""
static var _layers: Texture2DArray
static func ground_layers() -> Texture2DArray:
	if _layers != null: return _layers
	var imgs: Array[Image] = []
	for k in ["grass", "forest", "dirt", "rock"]:
		var tp := "res://assets/nature/ground/%s.jpg" % k
		if not ResourceLoader.exists(tp): return null
		var im: Image = (load(tp) as Texture2D).get_image()
		if im.is_compressed(): im.decompress()
		im.clear_mipmaps()
		im.convert(Image.FORMAT_RGBA8)
		if im.get_width() != 512 or im.get_height() != 512: im.resize(512, 512)
		im.generate_mipmaps()
		imgs.append(im)
	_layers = Texture2DArray.new()
	_layers.create_from_images(imgs)
	return _layers

static var _ground_shader: Shader
func make_material() -> ShaderMaterial:
	if _ground_shader == null:
		_ground_shader = Shader.new()
		_ground_shader.code = GROUND_SHADER
	var m := ShaderMaterial.new()
	m.shader = _ground_shader
	var gl := ground_layers()
	if gl != null: m.set_shader_parameter("layers", gl)
	m.set_shader_parameter("snow_line", SNOW_LINE)
	var tv: Array = []
	for i in 3:
		if i < towns.size(): tv.append(Vector4(towns[i].pos.x, towns[i].pos.z, float(towns[i].yaw), 1.0))
		else: tv.append(Vector4.ZERO)
	m.set_shader_parameter("towns", tv)
	return m

# ---------------------------------------------------------------- the lakes

const WATER_SHADER := """shader_type spatial;
render_mode blend_mix, cull_disabled, specular_schlick_ggx;
uniform vec3 deep_col : source_color = vec3(0.04, 0.27, 0.36);
uniform vec3 shallow_col : source_color = vec3(0.28, 0.78, 0.72);
uniform vec3 sky_col : source_color = vec3(0.7, 0.8, 0.9);
varying float depth;
varying vec3 wpos;
float waves(vec2 p, float t) {
	return sin(dot(p, vec2(0.96, 0.29)) * 0.021 + t * 1.1) * 0.5 + sin(dot(p, vec2(-0.37, 0.93)) * 0.034 + t * 1.5) * 0.3
		+ sin(dot(p, vec2(0.66, -0.75)) * 0.061 + t * 2.2) * 0.15;
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	depth = COLOR.r * 64.0;
	VERTEX.y += waves(wpos.xz, TIME) * 0.35 * clamp(depth / 3.0, 0.1, 1.0);
}
void fragment() {
	if (depth < 0.02) discard;
	float t = TIME;
	vec2 p = wpos.xz;
	float e = 1.5;
	float hx = waves(p + vec2(e, 0.0), t) - waves(p - vec2(e, 0.0), t);
	float hz = waves(p + vec2(0.0, e), t) - waves(p - vec2(0.0, e), t);
	float r1 = sin(p.x * 0.37 + p.y * 0.21 + t * 4.0) + sin(p.x * -0.29 + p.y * 0.41 + t * 3.3);
	vec3 n = normalize(vec3(-hx * 0.25 - r1 * 0.03, 2.0 * e, -hz * 0.25 - r1 * 0.03));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float sh = 1.0 - smoothstep(0.0, 5.0, depth);
	vec3 col = mix(deep_col, shallow_col, sh * sh);
	float fres = pow(1.0 - clamp(dot(NORMAL, normalize(-VERTEX)), 0.0, 1.0), 4.0);
	col = mix(col, sky_col, fres * 0.7);
	float fb = 1.0 - smoothstep(0.0, 0.6, depth + sin(t * 1.3 + p.x * 0.05 + p.y * 0.04) * 0.2);
	ALBEDO = mix(col, vec3(0.95, 0.97, 1.0), fb * 0.8);
	ROUGHNESS = 0.08;
	ALPHA = clamp(mix(0.7, 0.95, clamp(depth / 5.0, 0.0, 1.0)) + fb * 0.2, 0.0, 1.0);
}
"""
## The lakes: one water sheet at SEA over the valley, drawn only where the ground is below it (its depth is in the
## mesh colour); also the swim / dive volume for Lance (group cc_water: contains(), surface_y()).
func _build_water() -> void:
	water = Node3D.new()
	water.name = "Lakes"
	water.set_script(load("res://scripts/cc/wilds/wild_water.gd"))
	water.set("land", self)
	add_child(water)
	var n := int(SIZE / 4.0)
	var step := 4.0
	var h0 := -SIZE * 0.5
	var w := n + 1
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(w * w)
	cols.resize(w * w)
	for j in w:
		for i in w:
			var x := h0 + i * step
			var z := h0 + j * step
			verts[j * w + i] = Vector3(x, SEA, z)
			cols[j * w + i] = Color(clampf((SEA - height(x, z)) / 64.0, 0.0, 1.0), 0, 0, 1)
	var idx := PackedInt32Array()
	for j in n:
		for i in n:
			var a := j * w + i
			idx.append_array([a, a + w, a + 1, a + 1, a + w, a + w + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = "LakeSurface"
	mi.mesh = am
	var sh := Shader.new()
	sh.code = WATER_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.add_child(mi)
