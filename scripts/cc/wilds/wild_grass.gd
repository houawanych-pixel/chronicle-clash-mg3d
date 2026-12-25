extends Node3D
## The Wilds' grass: tall wind grass and wild flowers grown in cells round you (ported from Homelancer's
## Breath of the Wild grass, sized for walking). Thick on meadows, thin on slopes, none on rock, snow or water.

const CELL := 12.0             # m: grown and dropped in cells this wide
const R := 60.0                # m round you (web: R_WEB)
const R_WEB := 40.0
const PER_CELL := 230          # clumps in a full cell
const SIZE := Vector2(0.8, 1.05)   # a clump's size (m across and tall): knee to hip high on Lance
const FLOWER_R := 35.0
const FLOWERS_PER_PATCH := 22
const FLOWER_COLS := [Color(0.97, 0.97, 0.95), Color(1.0, 0.86, 0.25), Color(0.45, 0.62, 1.0), Color(1.0, 0.6, 0.75)]
const WIND := Vector2(0.8, 0.6)

const SHADER := """shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
uniform vec3 root_col = vec3(0.18, 0.42, 0.14);
uniform vec3 tip_col = vec3(0.78, 0.93, 0.42);
uniform vec2 wind = vec2(0.8, 0.6);
varying vec3 wcell;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	wcell = o;
	float k = UV.y * UV.y;
	// a gust: a wide band of stronger wind sweeping across the field, then the small flutter on top
	float gust = 0.35 + 0.65 * smoothstep(0.2, 1.0, sin(dot(o.xz, normalize(wind)) * 0.045 - TIME * 1.6) * 0.5 + 0.5);
	float t = TIME * 2.2 + o.x * 0.05 + o.z * 0.04;
	vec2 push = normalize(wind) * gust * 0.28 + vec2(sin(t), cos(t * 0.8)) * 0.05;
	VERTEX.x += push.x * k;
	VERTEX.z += push.y * k;
	VERTEX.y -= length(push) * 0.12 * k;
}
void fragment() {
	float patch = 0.5 + 0.3 * sin(wcell.x * 0.021 + 1.3) * sin(wcell.z * 0.017) + 0.2 * sin(wcell.x * 0.007 - wcell.z * 0.009);
	vec3 base = mix(root_col * 0.85, root_col * 1.2 + vec3(0.04, 0.05, 0.0), patch);
	vec3 tip = mix(tip_col * vec3(0.92, 1.0, 0.9), tip_col * vec3(1.08, 1.0, 0.7), patch);
	vec3 c = mix(base, tip, smoothstep(0.05, 1.0, UV.y)) * (0.85 + 0.25 * UV.x);
	ALBEDO = c;
	BACKLIGHT = c * 0.45;
	ROUGHNESS = 0.85;
	RIM = 0.3;      // the bright edge where light catches the blades
	RIM_TINT = 0.6;
}
"""

var land: Node3D               # wild_land.gd
var focus: Node3D
var cells := {}
var _mat: ShaderMaterial
var _fmat: ShaderMaterial
var built := 0
var lite := false              # phones: fewer, wider blades, closer in
var at_cell := Vector2i(99999, 99999)
var full := false
var flowers := 0

## v13.367: wild flowers in the grass (white, yellow, blue, pink, by patch), swaying with it.
const FLOWER_SHADER := """shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
uniform vec2 wind = vec2(0.8, 0.6);
uniform vec3 stem_col = vec3(0.25, 0.5, 0.18);
varying float petal;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	petal = UV.x;
	float k = UV.y * UV.y;
	float gust = 0.35 + 0.65 * smoothstep(0.2, 1.0, sin(dot(o.xz, normalize(wind)) * 0.045 - TIME * 1.6) * 0.5 + 0.5);
	vec2 push = normalize(wind) * gust * 0.2 + vec2(sin(TIME * 2.6 + o.x), cos(TIME * 2.1 + o.z)) * 0.04;
	VERTEX.x += push.x * k;
	VERTEX.z += push.y * k;
}
void fragment() {
	vec3 c = mix(stem_col, COLOR.rgb, petal);
	ALBEDO = c;
	BACKLIGHT = c * 0.4;
	ROUGHNESS = 0.8;
}
"""

func _ready() -> void:
	_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	_mat.shader = sh
	_mat.set_shader_parameter("wind", WIND)
	_fmat = ShaderMaterial.new()
	var fs := Shader.new()
	fs.code = FLOWER_SHADER
	_fmat.shader = fs
	_fmat.set_shader_parameter("wind", WIND)

func radius() -> float:
	if lite: return 27.0
	return R_WEB if OS.has_feature("web") else R

func _process(_dt: float) -> void:
	if land == null or focus == null or not is_instance_valid(focus): return
	var p := focus.global_position
	var rr := radius()
	var c0 := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	if c0 == at_cell and full: return      # nothing new to grow
	at_cell = c0
	var n := int(ceil(rr / CELL))
	for k in cells.keys():
		var kc: Vector2i = k
		if Vector2(kc - c0).length() * CELL > rr + CELL * 1.5:
			if is_instance_valid(cells[k]): (cells[k] as Node).queue_free()
			cells.erase(k)
	var want: Array = []
	for dz in range(-n, n + 1):
		for dx in range(-n, n + 1):
			var k := c0 + Vector2i(dx, dz)
			if cells.has(k) or Vector2(dx, dz).length() * CELL > rr: continue
			want.append(k)
	want.sort_custom(func(a, b): return Vector2(a - c0).length_squared() < Vector2(b - c0).length_squared())
	var made := 0
	full = want.is_empty()
	for k in want:
		if made >= (1 if lite else 3): break
		cells[k] = _grow(k)
		made += 1

func _grow(k: Vector2i) -> MultiMeshInstance3D:
	var mi := MultiMeshInstance3D.new()
	mi.name = "Grass_%d_%d" % [k.x, k.y]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = _mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = lite_clump() if lite else clump_mesh()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(k.x * 7 + 3, k.y * 13 + 1))
	var p0 := focus.global_position
	var dc := Vector2((k.x + 0.5) * CELL - p0.x, (k.y + 0.5) * CELL - p0.z).length()
	var thin := lerpf(1.0, 0.4, clampf(dc / radius(), 0.0, 1.0))
	var xf: Array = []
	for i in int(PER_CELL * thin * (0.34 if lite else 1.0)):
		var x := (k.x + rng.randf()) * CELL
		var z := (k.y + rng.randf()) * CELL
		var g: float = land.green(x, z)
		if g <= 0.05 or rng.randf() > g: continue
		var patch := sin(x * 0.043 + 0.7) * sin(z * 0.037) * 0.5 + 0.5
		if rng.randf() > 0.55 + 0.45 * patch: continue
		var h: float = land.height(x, z)
		var w := rng.randf_range(SIZE.x * 0.7, SIZE.x * 1.2) * (1.45 if lite else 1.0)
		var ht: float = rng.randf_range(SIZE.y * 0.6, SIZE.y) * (0.75 + 0.5 * patch) * land.grass_scale(x, z)   # (short in the villages)
		xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(w, ht, w)), Vector3(x, h - 0.06, z)))
	mm.instance_count = xf.size()
	for i in xf.size(): mm.set_instance_transform(i, xf[i])
	mi.multimesh = mm
	add_child(mi)
	var fl: Array = []
	var fc: Array = []
	if dc < FLOWER_R and xf.size() > 20:
		for pch in rng.randi_range(0, 1 if lite else 3):
			var o: Transform3D = xf[rng.randi() % xf.size()]
			var col: Color = FLOWER_COLS[rng.randi() % FLOWER_COLS.size()]
			for i in rng.randi_range(6, FLOWERS_PER_PATCH):
				var x := o.origin.x + rng.randf_range(-2.5, 2.5)
				var z := o.origin.z + rng.randf_range(-2.5, 2.5)
				if land.green(x, z) < 0.3: continue
				var s := rng.randf_range(0.7, 1.1)
				fl.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s)), Vector3(x, land.height(x, z) - 0.03, z)))
				fc.append(col.lerp(Color.WHITE, rng.randf() * 0.2))
	if not fl.is_empty():
		var fi := MultiMeshInstance3D.new()
		fi.name = "Flowers"
		fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fi.material_override = _fmat
		var fm := MultiMesh.new()
		fm.transform_format = MultiMesh.TRANSFORM_3D
		fm.use_colors = true
		fm.mesh = flower_mesh()
		fm.instance_count = fl.size()
		for i in fl.size():
			fm.set_instance_transform(i, fl[i])
			fm.set_instance_color(i, fc[i])
		fi.multimesh = fm
		mi.add_child(fi)
		flowers += fl.size()
	built += 1
	return mi

## One clump: nine tall tapered blades leaning out from a small patch, curved, two shades (UV.x) and up (UV.y). 54 faces.
static var _clump: ArrayMesh
static func clump_mesh() -> ArrayMesh:
	if _clump != null: return _clump
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 991
	for b in 9:
		var ang := rng.randf() * TAU
		var base := Vector3(cos(ang), 0, sin(ang)) * sqrt(rng.randf()) * 0.32
		var dir := Vector3(cos(ang + rng.randf_range(-0.6, 0.6)), 0, sin(ang + rng.randf_range(-0.6, 0.6)))
		var side := Vector3(-dir.z, 0, dir.x)
		var tall := rng.randf_range(0.55, 1.0)
		var lean := rng.randf_range(0.15, 0.4)
		var w := rng.randf_range(0.06, 0.1)
		var shade := rng.randf()
		var pl := base - side * w * 0.5
		var pr := base + side * w * 0.5
		for i in 3:
			var t := float(i + 1) / 3.0
			var mid := base + dir * lean * t * t + Vector3(0, tall * t, 0)
			var ww := w * (1.0 - t) * 0.5
			var l := mid - side * ww
			var r := mid + side * ww
			var v0 := float(i) / 3.0
			for v in [[pl, v0], [pr, v0], [r, t], [pl, v0], [r, t], [l, t]]:
				st.set_normal((Vector3.UP + dir * 0.5).normalized())
				st.set_uv(Vector2(shade, v[1]))
				st.add_vertex(v[0])
			pl = l
			pr = r
	_clump = st.commit()
	return _clump

## The phone's clump: five broader blades, three faces each.
static var _lite: ArrayMesh
static func lite_clump() -> ArrayMesh:
	if _lite != null: return _lite
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 991
	for b in 5:
		var ang := TAU * b / 5.0 + rng.randf()
		var base := Vector3(cos(ang), 0, sin(ang)) * sqrt(rng.randf()) * 0.34
		var dir := Vector3(cos(ang), 0, sin(ang))
		var side := Vector3(-dir.z, 0, dir.x) * rng.randf_range(0.05, 0.075)
		var tall := rng.randf_range(0.6, 1.0)
		var lean := rng.randf_range(0.15, 0.4)
		var shade := rng.randf()
		var mid := base + dir * lean * 0.3 + Vector3(0, tall * 0.55, 0)
		var tip := base + dir * lean + Vector3(0, tall, 0)
		for v in [[base - side, 0.0], [base + side, 0.0], [mid + side * 0.7, 0.55], [base - side, 0.0], [mid + side * 0.7, 0.55], [mid - side * 0.7, 0.55], [mid - side * 0.7, 0.55], [mid + side * 0.7, 0.55], [tip, 1.0]]:
			st.set_normal((Vector3.UP + dir * 0.5).normalized())
			st.set_uv(Vector2(shade, v[1]))
			st.add_vertex(v[0])
	_lite = st.commit()
	return _lite

## One flower: a thin stem and a five-petal star facing up with a raised middle (UV.x 1 = petal, coloured per
## flower; 0 = the green stem).
static var _flower: ArrayMesh
static func flower_mesh() -> ArrayMesh:
	if _flower != null: return _flower
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := 0.55
	for e in [[Vector3(-0.02, 0, 0), 0.0], [Vector3(0.02, 0, 0), 0.0], [Vector3(0.015, top, 0.01), 1.0], [Vector3(-0.02, 0, 0), 0.0], [Vector3(0.015, top, 0.01), 1.0], [Vector3(-0.015, top, 0.0), 1.0]]:
		st.set_normal(Vector3.UP)
		st.set_color(Color.WHITE)
		st.set_uv(Vector2(0.0, e[1]))
		st.add_vertex(e[0])
	var mid := Vector3(0, top + 0.04, 0)
	for k in 5:
		var a0 := TAU * k / 5.0
		var a1 := a0 + TAU / 10.0
		var a2 := a0 + TAU / 5.0
		var p0 := Vector3(cos(a0) * 0.06, top, sin(a0) * 0.06)
		var p1 := Vector3(cos(a1) * 0.13, top + 0.02, sin(a1) * 0.13)
		var p2 := Vector3(cos(a2) * 0.06, top, sin(a2) * 0.06)
		for q in [mid, p0, p1, mid, p1, p2]:
			st.set_normal(Vector3.UP)
			st.set_color(Color.WHITE)
			st.set_uv(Vector2(1.0, 1.0))
			st.add_vertex(q)
	_flower = st.commit()
	return _flower

func blades() -> int:
	var n := 0
	for k in cells: if is_instance_valid(cells[k]): n += (cells[k] as MultiMeshInstance3D).multimesh.instance_count
	return n
