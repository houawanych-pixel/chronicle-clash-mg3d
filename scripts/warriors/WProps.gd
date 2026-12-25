extends RefCounted
## Scenery for the Warriors stages: props you walk past, landmarks beyond the cliffs, castle walls and towers.
## Everything is swept, lofted or cut from an outline here in code. Built once, then shared.
## Vertex colour: rgb = paint, alpha below 1 = how much it moves in the wind.

const SOLID := """shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
uniform float rough = 0.9;
uniform float lift = 0.0;
void vertex() {
	float s = 1.0 - COLOR.a;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.x += sin(TIME * 1.9 + w.x * 0.6 + w.z * 0.4 + w.y * 0.8) * s * 0.45;
	VERTEX.z += cos(TIME * 1.5 + w.x * 0.5 + w.y * 0.7) * s * 0.3;
}
void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(1.6));
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	EMISSION = c * lift;
}"""
const GLOW := """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float power = 1.6;
void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(1.6));
	ALBEDO = c * power * (0.88 + 0.12 * sin(TIME * 2.3));
}"""
const STONE := """shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
uniform vec3 stone_a : source_color;
uniform vec3 stone_b : source_color;
uniform vec3 mortar : source_color;
uniform float ember = 0.0;
float h2(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }
float n2(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y); }
void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(1.6));
	if (UV2.x > 1.5) { ALBEDO = vec3(0.0); EMISSION = paint * 1.7; ROUGHNESS = 1.0; }
	else if (UV2.x > 0.5) { ALBEDO = paint; ROUGHNESS = 0.7; }
	else {
		vec2 g = UV / vec2(1.15, 0.55);
		float row = floor(g.y);
		g.x += mod(row, 2.0) * 0.5 + h2(vec2(row, 3.0)) * 0.3;
		vec2 id = vec2(floor(g.x), row);
		vec2 f = fract(g);
		vec2 aa = fwidth(UV / vec2(1.15, 0.55));
		float far = clamp(max(aa.x, aa.y) * 1.6, 0.0, 1.0);
		float e = min(min(f.x, 1.0 - f.x) * 1.15, min(f.y, 1.0 - f.y) * 0.55);
		float m = (1.0 - smoothstep(0.015, 0.05, e)) * (1.0 - far);
		float lit = smoothstep(0.02, 0.12, f.y * 0.55) * 0.12;
		vec3 c = mix(stone_a, stone_b, h2(id) * (1.0 - far) + 0.5 * far);
		c *= 0.86 + 0.22 * n2(UV * 1.3) + 0.1 * n2(UV * 7.0) - lit * (1.0 - far);
		c = mix(c, mortar, m * 0.8);
		c *= mix(0.62, 1.0, smoothstep(-0.5, 3.5, UV.y));
		ALBEDO = c * paint;
		ROUGHNESS = 0.92;
		float crack = smoothstep(0.045, 0.0, abs(n2(UV * vec2(0.55, 0.4)) - 0.5)) * smoothstep(0.45, 0.7, n2(UV * 0.21 + 7.0));
		EMISSION = vec3(1.0, 0.26, 0.05) * crack * ember * 1.6;
	}
	SPECULAR = 0.25;
}"""

static var _props := {}
static var _mats := {}
static var _marks := {}
static var _towers := {}

static func _shader(code: String, key: String, par := {}) -> ShaderMaterial:
	if _mats.has(key): return _mats[key]
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	for k in par: m.set_shader_parameter(k, par[k])
	_mats[key] = m
	return m

static func _stone(style: String) -> ShaderMaterial:
	var p: Dictionary = {
		"castle": {"stone_a": Color("a89c86"), "stone_b": Color("cbc0a9"), "mortar": Color("8b8070"), "ember": 0.0},
		"frost": {"stone_a": Color("71839c"), "stone_b": Color("a3b5ca"), "mortar": Color("52637c"), "ember": 0.0},
		"iron": {"stone_a": Color("464c52"), "stone_b": Color("75695c"), "mortar": Color("23272b"), "ember": 0.0},
		"basalt": {"stone_a": Color("2a2628"), "stone_b": Color("47403f"), "mortar": Color("171415"), "ember": 1.0}}[style]
	return _shader(STONE, "stone_" + style, p)

## ------------------------------------------------------------------ the shaping tools

class Shape:
	var st := {}                 # surface name -> SurfaceTool
	var on := "solid"
	var c := Color.WHITE
	var c2 := Color.WHITE        # painted toward this at the end of a sweep
	var smooth := false
	var speck := 0.05            # paint variation from face to face
	var rng := RandomNumberGenerator.new()
	var u2 := 0.0
	var tris := 0
	func _init(sd: int) -> void: rng.seed = sd
	func paint(a: Color, b = null) -> Shape:
		c = a
		c2 = a if b == null else b
		return self
	func to(s: String) -> Shape:
		on = s
		return self
	func _s() -> SurfaceTool:
		if not st.has(on):
			var t := SurfaceTool.new()
			t.begin(Mesh.PRIMITIVE_TRIANGLES)
			st[on] = t
		return st[on]
	## one face, turned so that it looks along `out`
	func tri(a: Vector3, b: Vector3, d: Vector3, out: Vector3, ca: Color, cb: Color, cd: Color, ua := Vector2.ZERO, ub := Vector2.ZERO, ud := Vector2.ZERO) -> void:
		var n := (a - d).cross(a - b)
		if n.length_squared() < 1e-9: return
		var s := _s()
		s.set_smooth_group(0 if smooth else -1)
		var k := 1.0 + rng.randf_range(-speck, speck)
		var v := [[a, ca, ua], [b, cb, ub], [d, cd, ud]] if n.dot(out) >= 0.0 else [[a, ca, ua], [d, cd, ud], [b, cb, ub]]
		for q in v:
			var col: Color = q[1]
			s.set_color(Color(clampf(col.r * k, 0, 1), clampf(col.g * k, 0, 1), clampf(col.b * k, 0, 1), col.a))
			s.set_uv(q[2])
			s.set_uv2(Vector2(u2, 0))
			s.add_vertex(q[0])
		tris += 1
	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, out: Vector3, ca = null, cb = null) -> void:
		var x: Color = c if ca == null else ca
		var y: Color = x if cb == null else cb
		tri(a, b, d, out, x, x, y)
		tri(a, d, e, out, x, y, y)
	## skin between rings of the same size; cols: one colour a ring
	func loft(rings: Array, cols: Array, cap0 := false, cap1 := false, uvs: Array = []) -> void:
		var mids: Array = []
		for r in rings:
			var m := Vector3.ZERO
			for p in r: m += p / r.size()
			mids.append(m)
		for i in rings.size() - 1:
			var a: Array = rings[i]
			var b: Array = rings[i + 1]
			var n := a.size()
			for j in n:
				var k := (j + 1) % n
				var o: Vector3 = (a[j] + a[k] + b[j] + b[k]) * 0.25 - (mids[i] + mids[i + 1]) * 0.5
				if o.length() < 0.001: o = Vector3.UP
				if uvs.is_empty():
					tri(a[j], a[k], b[k], o, cols[i], cols[i], cols[i + 1])
					tri(a[j], b[k], b[j], o, cols[i], cols[i + 1], cols[i + 1])
				else:
					var ua: Array = uvs[i]
					var ub: Array = uvs[i + 1]
					tri(a[j], a[k], b[k], o, cols[i], cols[i], cols[i + 1], ua[j], ua[j + 1], ub[j + 1])
					tri(a[j], b[k], b[j], o, cols[i], cols[i + 1], cols[i + 1], ua[j], ub[j + 1], ub[j])
		if cap0: fan(rings[0], (mids[0] - mids[1]).normalized() if rings.size() > 1 else Vector3.DOWN, cols[0])
		if cap1: fan(rings[-1], (mids[-1] - mids[-2]).normalized(), cols[-1])
	func fan(r: Array, out: Vector3, col: Color) -> void:
		var m := Vector3.ZERO
		for p in r: m += p / r.size()
		for j in r.size(): tri(m, r[j], r[(j + 1) % r.size()], out, col, col, col)
	func grade(n: int) -> Array:
		var o: Array = []
		for i in n: o.append(c.lerp(c2, float(i) / maxf(n - 1, 1)))
		return o
	## a limb swept along a line; ridge > 0 makes it fluted
	func tube(pts: Array, rad: Array, sides := 6, ridge := 0.0, twist := 0.0, cap := true) -> void:
		var rings: Array = []
		var x := Vector3.ZERO
		for i in pts.size():
			var d: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			if x == Vector3.ZERO: x = d.cross(Vector3.FORWARD if absf(d.z) < 0.8 else Vector3.RIGHT).normalized()
			x = (x - d * x.dot(d)).normalized()
			var y := d.cross(x)
			var r: Array = []
			for j in sides:
				var a := TAU * j / sides + twist * i
				var q: float = rad[i] * (1.0 - ridge * (j % 2))
				r.append(pts[i] + (x * cos(a) + y * sin(a)) * q)
			rings.append(r)
		loft(rings, grade(pts.size()), cap, cap)
	## turned on a lathe: prof = [[height, radius], ..] on the axis of `t`
	func lathe(prof: Array, sides: int, t := Transform3D.IDENTITY, square := 0.0, cols: Array = []) -> void:
		var rings: Array = []
		for p in prof:
			var r: Array = []
			for j in sides:
				var a := TAU * (j + 0.5) / sides
				var k := 1.0 / maxf(absf(cos(a)), absf(sin(a)))
				r.append(t * Vector3(cos(a) * p[1] * lerpf(1.0, k, square), p[0], sin(a) * p[1] * lerpf(1.0, k, square)))
			rings.append(r)
		loft(rings, grade(prof.size()) if cols.is_empty() else cols, prof[0][1] > 0.01, prof[-1][1] > 0.01)
	## a flat outline with thickness and a cut edge
	func plate(o: Array, t: Transform3D, th: float, bevel := 0.88, back := true) -> void:
		var pv := PackedVector2Array(o)
		var m := Vector2.ZERO
		for p in pv: m += p / pv.size()
		var idx := Geometry2D.triangulate_polygon(pv)
		for s in ([1.0, -1.0] if back else [1.0]):
			var out: Vector3 = t.basis.z * s
			for i in range(0, idx.size(), 3):
				var q: Array = []
				for k in 3:
					var p: Vector2 = m + (pv[idx[i + k]] - m) * bevel
					q.append(t * Vector3(p.x, p.y, th * 0.5 * s))
				tri(q[0], q[1], q[2], out, c, c, c)
			for i in pv.size():
				var a := pv[i]
				var b := pv[(i + 1) % pv.size()]
				var a2 := m + (a - m) * bevel
				var b2 := m + (b - m) * bevel
				var w: Vector2 = (a + b) * 0.5 - m
				quad(t * Vector3(a.x, a.y, 0), t * Vector3(b.x, b.y, 0), t * Vector3(b2.x, b2.y, th * 0.5 * s), t * Vector3(a2.x, a2.y, th * 0.5 * s), t.basis * Vector3(w.x, w.y, th * s).normalized(), c.lerp(c2, 0.5))
	## lump: rock, leaf cloud, fruit. rough = how craggy, flat = squash of the underside
	func lump(at: Vector3, r: Vector3, rows := 4, segs := 7, rough := 0.18, flat := 0.7) -> void:
		var rings: Array = []
		var cols: Array = []
		for i in rows + 1:
			var th := PI * i / rows
			var ring: Array = []
			for j in segs:
				var a := TAU * (j + 0.5 * (i % 2)) / segs
				var k := 1.0 + (rng.randf_range(-rough, rough) if i > 0 and i < rows else 0.0)
				var v := Vector3(sin(th) * cos(a) * r.x, -cos(th) * r.y, sin(th) * sin(a) * r.z) * k
				if v.y < 0.0: v.y *= flat
				ring.append(at + v)
			rings.append(ring)
			cols.append(c.lerp(c2, float(i) / rows))
		loft(rings, cols)
	## a crystal or blade of rock: base, direction, length, width
	func shard(at: Vector3, dir: Vector3, l: float, w: float, sides := 5, neck := 0.62) -> void:
		var d := dir.normalized()
		var x := d.cross(Vector3.RIGHT if absf(d.x) < 0.8 else Vector3.UP).normalized()
		var y := d.cross(x)
		var ph := rng.randf() * TAU
		var rings: Array = []
		var wob: Array = []
		for j in sides: wob.append(rng.randf_range(0.72, 1.15))
		var tip := x * rng.randf_range(-0.25, 0.25) * w
		for q in [[0.0, 0.8], [neck * 0.5, 1.0], [neck, 0.86], [1.0, 0.03]]:
			var ring: Array = []
			for j in sides:
				var a := ph + TAU * j / sides
				var u: float = q[0]
				if q[0] == neck: u += rng.randf_range(-0.12, 0.08)
				ring.append(at + d * l * u + (x * cos(a) + y * sin(a)) * w * q[1] * wob[j] + tip * float(q[0]))
			rings.append(ring)
		loft(rings, grade(4))
	## a long leaf folded along its rib; teeth cut its edge
	func leaf(at: Vector3, dir: Vector3, l: float, w: float, droop: float, segs := 5, teeth := 0.0, sway := 0.0, fold := 0.3) -> void:
		var side := dir.cross(Vector3.UP).normalized()
		if side.length() < 0.1: side = Vector3.RIGHT
		var last: Array = []
		for i in segs + 1:
			var u := float(i) / segs
			var p := at + dir.normalized() * l * u * (1.0 - 0.18 * droop * u) + Vector3.DOWN * droop * l * 0.62 * u * u
			var ww := w * sin(PI * clampf(0.12 + u * 0.88, 0.0, 1.0)) * (1.0 - teeth * (i % 2))
			if i == segs: ww = 0.0
			var col := c.lerp(c2, u)
			col.a = 1.0 - sway * u
			var row := [p - side * ww - Vector3.UP * ww * fold, p, p + side * ww - Vector3.UP * ww * fold, col]
			if i > 0:
				for k in 2:
					tri(last[k], last[k + 1], row[k + 1], Vector3.UP, last[3], last[3], col)
					tri(last[k], row[k + 1], row[k], Vector3.UP, last[3], col, col)
			last = row
	func done(mats: Dictionary) -> ArrayMesh:
		var am := ArrayMesh.new()
		for k in st:
			var t: SurfaceTool = st[k]
			t.generate_normals()
			t.index()
			t.set_material(mats[k])
			t.commit(am)
		return am

static func _finish(s: Shape, rough := 0.9, power := 1.6, lift := 0.0) -> ArrayMesh:
	return s.done({"solid": _shader(SOLID, "solid_%s_%s" % [rough, lift], {"rough": rough, "lift": lift}), "glow": _shader(GLOW, "glow_%s" % power, {"power": power})})

static func _v(x: float, y: float, z: float) -> Vector3: return Vector3(x, y, z)
static func _dir(a: float, up := 0.0) -> Vector3: return Vector3(cos(a), up, sin(a)).normalized()

## A trunk that wanders from `at` along `dir` and splits: returns the tips.
static func _branch(s: Shape, at: Vector3, dir: Vector3, l: float, r: float, depth: int, wild: float, sides := 6) -> Array:
	var pts: Array = [at]
	var rad: Array = [r]
	var d := dir.normalized()
	var p := at
	var n := 4 if depth > 1 else 3
	for i in n:
		d = (d + Vector3(s.rng.randf_range(-wild, wild), s.rng.randf_range(-wild * 0.3, wild * 0.5), s.rng.randf_range(-wild, wild))).normalized()
		p += d * l / n
		pts.append(p)
		rad.append(r * lerpf(1.0, 0.5 if depth > 0 else 0.1, float(i + 1) / n))
	s.tube(pts, rad, maxi(sides, 4), 0.14 if depth > 1 else 0.0, 0.18, false)
	if depth <= 0: return [p]
	var tips: Array = []
	var a0 := s.rng.randf() * TAU
	var k := 2 if depth < 2 else 3
	for i in k:
		var out := _dir(a0 + TAU * i / k + s.rng.randf_range(-0.4, 0.4))
		tips += _branch(s, pts[-1 - (i % 2 if depth > 1 else 0)], d * 0.75 + out * s.rng.randf_range(0.7, 1.1), l * s.rng.randf_range(0.5, 0.72), r * 0.5, depth - 1, wild, sides - 1)
	return tips

static func _palm(s: Shape, h: float, lean: float, leaves: int, green: Color, tip: Color) -> void:
	s.paint(Color("7a5a3a"), Color("a88a5c"))
	var pts: Array = []
	var rad: Array = []
	for i in 9:
		var u := i / 8.0
		pts.append(_v(lean * u * u, h * u * (1.0 - 0.06 * absf(lean) * u), 0.25 * sin(u * 3.0)))
		rad.append((0.36 * pow(1.0 - u, 2.2) + 0.17) * (1.0 if i % 2 == 0 else 1.16))
	s.tube(pts, rad, 6)
	var top: Vector3 = pts[-1]
	for i in leaves:
		s.paint(green.darkened(0.12 * (i % 3)), tip)
		var a := TAU * i / leaves + s.rng.randf_range(-0.2, 0.2)
		s.leaf(top, _dir(a, 0.62 if i % 2 == 0 else 0.22), h * s.rng.randf_range(0.36, 0.44), 0.5, 0.85 if i % 2 == 0 else 1.0, 7, 0.42, 0.55, 0.55)
	s.paint(Color("6b4526"), Color("8a5d34"))
	for i in 3: s.lump(top + _dir(i * 2.1) * 0.24 + Vector3.DOWN * 0.2, Vector3.ONE * 0.17, 3, 5, 0.05, 1.0)

static func prop(kind: String) -> ArrayMesh:
	if _props.has(kind): return _props[kind]
	var s := Shape.new(hash(kind) % 99991)
	var m: ArrayMesh
	match kind:
		"palm":
			_palm(s, 6.4, 0.7, 11, Color("6d8a34"), Color("b7b04e"))
			m = _finish(s)
		"coast_palm":
			_palm(s, 5.7, 2.5, 12, Color("3f8f42"), Color("9ccc55"))
			m = _finish(s)
		"cactus":
			s.speck = 0.03
			s.paint(Color("3f6b3c"), Color("7aa257"))
			s.tube([_v(0, -0.2, 0), _v(0, 0.6, 0), _v(0.03, 1.5, 0), _v(0, 2.4, 0.02), _v(0, 2.85, 0.02), _v(0, 3.02, 0.02)], [0.3, 0.36, 0.37, 0.34, 0.24, 0.06], 14, 0.24)
			s.tube([_v(0.2, 1.05, 0), _v(0.72, 1.08, 0.05), _v(0.92, 1.3, 0.06), _v(0.95, 1.9, 0.05), _v(0.95, 2.18, 0.05), _v(0.95, 2.28, 0.05)], [0.15, 0.19, 0.2, 0.19, 0.12, 0.03], 10, 0.24)
			s.tube([_v(-0.2, 1.5, 0), _v(-0.6, 1.52, -0.08), _v(-0.76, 1.72, -0.1), _v(-0.78, 2.35, -0.1), _v(-0.78, 2.56, -0.1), _v(-0.78, 2.64, -0.1)], [0.13, 0.16, 0.17, 0.16, 0.1, 0.03], 10, 0.24)
			s.paint(Color("ff6f9c"), Color("ffd27a"))
			for at in [_v(0, 3.0, 0), _v(0.95, 2.26, 0.05), _v(-0.78, 2.62, -0.1)]:
				for i in 6: s.leaf(at, _dir(TAU * i / 6.0, 0.8), 0.24, 0.075, 0.25, 2)
			m = _finish(s)
		"mesa_rock":
			s.speck = 0.05
			var bands := [[-0.6, 2.5, "7d3d28"], [0.25, 2.55, "8f4a2f"], [0.8, 2.0, "a85a38"], [1.3, 1.45, "8a4329"], [1.75, 1.3, "c07548"], [2.2, 1.65, "a4552f"], [2.6, 2.35, "c98154"], [3.0, 2.55, "a85a38"], [3.5, 2.5, "d9986a"], [3.95, 2.1, "b9683f"], [4.5, 1.95, "dca173"], [4.95, 1.3, "e4b184"]]
			var wob: Array = []
			for j in 13: wob.append(s.rng.randf_range(0.82, 1.16))
			var rings: Array = []
			var cols: Array = []
			for b in bands:
				var r: Array = []
				for j in 13:
					var a := TAU * j / 13.0
					r.append(_v(cos(a) * b[1] * wob[j] * 1.1 + b[0] * 0.13, b[0] + s.rng.randf_range(-0.07, 0.07), sin(a) * b[1] * wob[(j + 2) % 13] * 0.9))
				rings.append(r)
				cols.append(Color(b[2]))
			s.loft(rings, cols, false, true)
			s.paint(Color("8f4a2f"), Color("c98154"))
			for i in 4: s.lump(_dir(i * 1.7 + 0.5) * 2.9 + Vector3.UP * 0.1, Vector3(0.7, 0.45, 0.55) * s.rng.randf_range(0.6, 1.2), 3, 6, 0.25)
			m = _finish(s, 0.95)
		"ribs":
			s.paint(Color("b9a98b"), Color("efe5cd"))
			var sp: Array = []
			var sr: Array = []
			for i in 11:
				var u := i / 10.0
				sp.append(_v(0.3 * sin(u * 4.0), 2.9 * sin(PI * clampf(0.16 + u * 0.8, 0, 1)) + 0.25 * (i % 2), 4.6 - u * 9.2))
				sr.append(0.2 * (1.0 if i % 2 == 0 else 1.5) * (1.0 - 0.55 * u))
			s.tube(sp, sr, 5)
			for i in 7:
				var u := 0.14 + i * 0.1
				var c: Vector3 = (sp[int(u * 10)] as Vector3).lerp(sp[mini(int(u * 10) + 1, 10)], fposmod(u * 10, 1.0))
				var w := 1.9 * sin(PI * (0.2 + u * 0.75))
				for sd in [-1.0, 1.0]:
					if i == 4 and sd > 0.0: continue     # one has fallen
					var ln := 1.0 if (i + int(sd)) % 4 != 0 else 0.72
					var rp: Array = []
					for k in 6:
						var a := lerpf(0.15, 2.5 * ln, k / 5.0)
						rp.append(c + _v(sd * sin(a) * w, -(1.0 - cos(a)) * c.y * 0.6, 0.35 * sin(a) + 0.2 * k / 5.0))
					s.tube(rp, [0.15, 0.17, 0.15, 0.12, 0.09, 0.02], 4)
			# the skull: a long wedge with horns, half sunk
			var sk: Array = []
			for q in [[0.0, 0.42, 0.42, 1.0], [0.5, 0.62, 0.55, 0.95], [1.1, 0.55, 0.45, 0.8], [1.8, 0.34, 0.26, 0.55], [2.3, 0.2, 0.12, 0.42]]:
				var r: Array = []
				for j in 8:
					var a := TAU * j / 8.0
					r.append(_v(cos(a) * q[1], q[3] + sin(a) * q[2], 4.7 + q[0]))
				sk.append(r)
			s.loft(sk, s.grade(5), true, true)
			s.paint(Color("2a2018"))
			for sd in [-1.0, 1.0]: s.lump(_v(sd * 0.5, 1.12, 5.35), Vector3(0.12, 0.17, 0.2), 3, 6, 0.0, 1.0)
			s.paint(Color("8a7a60"), Color("e8dcc0"))
			for sd in [-1.0, 1.0]: s.tube([_v(sd * 0.45, 1.35, 5.0), _v(sd * 1.0, 1.7, 4.75), _v(sd * 1.35, 2.3, 4.85), _v(sd * 1.3, 2.9, 5.3)], [0.17, 0.14, 0.09, 0.01], 5)
			m = _finish(s, 0.8)
		"gnarl":
			s.speck = 0.04
			s.paint(Color("2c2730"), Color("5d5560"))
			for i in 7:
				var a := TAU * i / 7.0 + s.rng.randf_range(-0.2, 0.2)
				var l := s.rng.randf_range(1.9, 3.0)
				s.tube([_dir(a) * 0.25 + Vector3.UP * 1.5, _dir(a) * l * 0.42 + Vector3.UP * 0.62, _dir(a + 0.15) * l * 0.75 + Vector3.UP * 0.22, _dir(a + 0.3) * l + Vector3.DOWN * 0.25], [0.42, 0.3, 0.2, 0.06], 5, 0.0, 0.0, false)
			s.tube([_v(0, 0.2, 0), _v(0.12, 1.2, 0), _v(0.5, 2.5, 0.25), _v(0.35, 3.9, 0.6), _v(-0.25, 5.1, 0.45)], [0.95, 0.72, 0.56, 0.5, 0.42], 8, 0.22, 0.34, false)
			_branch(s, _v(-0.25, 5.0, 0.45), _v(-0.55, 1, -0.1), 3.2, 0.36, 2, 0.5)
			_branch(s, _v(0.4, 3.7, 0.55), _v(1, 0.55, 0.3), 2.7, 0.27, 1, 0.5)
			s.paint(Color("151118"))
			s.lump(_v(0.34, 2.45, 0.68), Vector3(0.18, 0.4, 0.12), 3, 7, 0.1, 1.0)
			m = _finish(s, 0.95)
		"glowcap":
			for q in [[0.0, 0.0, 2.0, 1.0], [0.85, 0.35, 1.25, 0.62], [-0.7, 0.5, 0.95, 0.5], [-0.3, -0.8, 1.45, 0.66], [0.6, -0.65, 0.6, 0.34]]:
				var b := _v(q[0], 0, q[1])
				var h: float = q[2]
				var w: float = q[3]
				var t := b + _v(q[0] * 0.25, h, q[1] * 0.25)
				s.to("solid").paint(Color("5f7f86"), Color("c8e6dd"))
				s.smooth = true
				s.tube([b + Vector3.DOWN * 0.1, b.lerp(t, 0.35) + _v(0.05, 0, 0.04), t], [w * 0.2, w * 0.12, w * 0.14], 6, 0.0, 0.0, false)
				s.paint(Color("1c5a66"), Color("39b3a8"))
				var tr := Transform3D(Basis(_v(q[1], 0, -q[0]).normalized() if b.length() > 0.1 else Vector3.RIGHT, 0.18), t)
				s.lathe([[-0.16 * w, w], [-0.05 * w, w * 1.04], [0.2 * w, w * 0.82], [0.42 * w, w * 0.45], [0.5 * w, 0.0]], 10, tr)
				s.smooth = false
				s.to("glow").paint(Color("57ffe0"), Color("1fae9e"))
				s.lathe([[-0.05 * w, w * 0.14], [-0.17 * w, w * 0.97]], 10, tr)
				s.paint(Color("b8fff0"))
				for i in 4:
					var a := i * 1.7 + h
					s.lump(tr * _v(cos(a) * w * 0.62, 0.32 * w, sin(a) * w * 0.62), Vector3(0.1, 0.05, 0.1) * w, 2, 5, 0.0, 1.0)
			m = _finish(s, 0.6, 1.3)
		"hanging_lantern":
			s.paint(Color("33261f"), Color("5c4635"))
			s.tube([_v(0, -0.2, 0), _v(0.05, 0.9, 0), _v(-0.04, 1.9, 0), _v(0.12, 2.6, 0), _v(0.5, 2.98, 0), _v(0.95, 2.95, 0), _v(1.12, 2.72, 0), _v(1.0, 2.58, 0)], [0.13, 0.1, 0.09, 0.08, 0.07, 0.055, 0.045, 0.02], 6)
			s.tube([_v(0.02, 2.0, 0), _v(0.3, 2.3, 0), _v(0.62, 2.95, 0)], [0.05, 0.04, 0.03], 5)
			for i in 3: s.tube([_dir(i * 2.1) * 0.05 + Vector3.UP * 0.3, _dir(i * 2.1) * 0.35, _dir(i * 2.1) * 0.5 + Vector3.DOWN * 0.15], [0.07, 0.06, 0.03], 5)
			var lt := Transform3D(Basis(), _v(0.98, 2.0, 0))
			s.paint(Color("8a6a35"), Color("d6ab58"))
			s.lathe([[0.56, 0.02], [0.5, 0.04], [0.42, 0.08], [0.36, 0.26], [0.32, 0.28], [0.31, 0.12]], 6, lt)
			s.lathe([[-0.1, 0.0], [-0.04, 0.05], [0.0, 0.2], [0.04, 0.22], [0.06, 0.1]], 6, lt)
			for i in 6:
				var a := TAU * (i + 0.5) / 6.0
				s.tube([lt * (_dir(a) * 0.19 + Vector3.UP * 0.03), lt * (_dir(a) * 0.24 + Vector3.UP * 0.18), lt * (_dir(a) * 0.22 + Vector3.UP * 0.34)], [0.018, 0.018, 0.018], 3, 0, 0, false)
			s.to("glow").paint(Color("ffb14a"), Color("ffe9a8"))
			s.lathe([[0.05, 0.05], [0.12, 0.15], [0.22, 0.14], [0.33, 0.03]], 6, lt)
			m = _finish(s, 0.7, 1.5)
		"boat":
			var wood := [Color("5b3b24"), Color("7a5231"), Color("9a6d42"), Color("b98a57")]
			for inner in [false, true]:
				var rings: Array = []
				for i in 10:
					var u := i / 9.0
					var z := lerpf(-3.0, 3.0, u)
					var b := sin(PI * clampf(0.1 + u * 0.86, 0, 1))
					var w := 1.12 * pow(b, 0.6) * (0.92 if inner else 1.0)
					var sheer := 0.95 + 0.75 * pow(absf(u * 2.0 - 0.95), 2.6)
					var keel := 0.05 + 0.75 * pow(absf(u * 2.0 - 0.95), 4.0) + (0.12 if inner else 0.0)
					var r: Array = []
					for j in 9:
						var a := lerpf(-1.0, 1.0, j / 8.0)
						r.append(_v(signf(a) * pow(absf(a), 0.62) * w, lerpf(keel, sheer, pow(absf(a), 2.1)), z))
					rings.append(r)
				for i in 9:
					for j in 8:
						var q: Vector3 = (rings[i][j] + rings[i + 1][j + 1]) * 0.5 - _v(0, 1.3, (rings[i][j] as Vector3).z * 0.6)
						s.quad(rings[i][j], rings[i][j + 1], rings[i + 1][j + 1], rings[i + 1][j], -q if inner else q, wood[(mini(j, 7 - j) + (1 if inner else 0)) % 4] if not inner else wood[1].darkened(0.15))
				if not inner:
					s.paint(Color("3f6f8f"), Color("4f86a6"))
					for sd in [0, 8]:
						var line: Array = []
						for r in rings: line.append(r[sd] + Vector3.UP * 0.03)
						s.tube(line, [0.05, 0.08, 0.08, 0.08, 0.08, 0.08, 0.08, 0.08, 0.08, 0.05], 4)
					s.paint(Color("3d2817"))
					s.tube([_v(0, 1.95, 3.12), _v(0, 1.2, 3.05), _v(0, 0.4, 2.5), _v(0, 0.02, 1.4), _v(0, 0.0, -1.4), _v(0, 0.5, -2.7), _v(0, 1.6, -3.05)], [0.05, 0.1, 0.1, 0.08, 0.08, 0.1, 0.05], 4)
			s.paint(Color("a67c4c"), Color("8a6238"))
			for z in [-1.5, 0.0, 1.5]: s.plate([Vector2(-0.98, -0.17), Vector2(0.98, -0.17), Vector2(1.0, 0.0), Vector2(0.98, 0.17), Vector2(-0.98, 0.17), Vector2(-1.0, 0.0)], Transform3D(Basis(Vector3.RIGHT, PI / 2), _v(0, 0.72, z)), 0.08)
			for sd in [-1.0, 1.0]:
				s.tube([_v(sd * 0.35, 0.95, -2.2), _v(sd * 0.55, 0.9, 1.6)], [0.045, 0.045], 5)
				s.plate([Vector2(-0.05, 0), Vector2(0.05, 0), Vector2(0.15, 0.3), Vector2(0.13, 0.85), Vector2(-0.13, 0.85), Vector2(-0.15, 0.3)], Transform3D(Basis(Vector3.RIGHT, PI / 2), _v(sd * 0.55, 0.9, 1.5)), 0.05)
			m = _tilt(_finish(s, 0.8), Basis(Vector3.BACK, 0.2), 0.02)
		"crates":
			for q in [[-0.6, 0.0, 0.1, 1.15, 0.15], [0.68, 0.0, -0.1, 1.0, -0.2], [-0.1, 1.13, 0.0, 0.92, 0.5]]:
				var t := Transform3D(Basis(Vector3.UP, q[4]), _v(q[0], q[1], q[2]))
				_crate(s, t, q[3])
			for q in [[1.75, 0.0, 0.5, 0.0], [0.45, 0.0, 1.15, 0.0], [-1.9, 0.38, 0.4, 1.0]]:
				var t := Transform3D(Basis(Vector3.RIGHT, PI / 2) if q[3] > 0.5 else Basis(Vector3.UP, q[0]), _v(q[0], q[1], q[2]))
				s.paint(Color("6e4a2b"), Color("8f6238"))
				s.lathe([[0.0, 0.3], [0.2, 0.36], [0.52, 0.4], [0.84, 0.36], [1.04, 0.3], [1.02, 0.25]], 8, t)
				s.paint(Color("454b54"), Color("5e6670"))
				for y in [0.22, 0.8]: s.lathe([[y - 0.05, 0.37], [y - 0.04, 0.395], [y + 0.04, 0.4], [y + 0.05, 0.37]], 8, t)
			m = _finish(s, 0.8)
		"dock_post":
			var tops: Array = []
			for q in [[-1.5, 1.35, 0.06], [0.0, 1.15, -0.05], [1.5, 1.4, 0.03]]:
				var b := _v(q[0], -0.4, 0.1 * q[0])
				var t := b + _v(q[2] * 2.0, q[1] + 0.4, q[2])
				s.paint(Color("4a3a2c"), Color("8a765c"))
				s.tube([b, b.lerp(t, 0.5) + _v(0.02, 0, 0.02), t, t + Vector3.UP * 0.1], [0.2, 0.17, 0.18, 0.09], 8, 0.08)
				s.paint(Color("c9ae7a"), Color("e0c998"))
				for i in 3: s.lathe([[-0.045, 0.16], [0.0, 0.225], [0.045, 0.16]], 8, Transform3D(Basis(Vector3.RIGHT, 0.1 * (i - 1)), t + Vector3.DOWN * (0.24 + i * 0.085)))
				tops.append(t + Vector3.DOWN * 0.3)
			for i in 2:
				var line: Array = []
				for k in 8:
					var u := k / 7.0
					line.append((tops[i] as Vector3).lerp(tops[i + 1], u) + Vector3.DOWN * sin(PI * u) * 0.42)
				s.tube(line, [0.045, 0.045, 0.045, 0.045, 0.045, 0.045, 0.045, 0.045], 4, 0, 0.6)
			m = _finish(s)
		"mangrove":
			s.speck = 0.04
			s.paint(Color("3b3327"), Color("6b5d47"))
			var hub := _v(0, 2.3, 0)
			for i in 9:
				var a := TAU * i / 9.0 + s.rng.randf_range(-0.2, 0.2)
				var l := s.rng.randf_range(1.5, 2.5)
				s.tube([hub + _dir(a) * 0.16 + Vector3.UP * 0.35 * (i % 3), _dir(a) * l * 0.5 + Vector3.UP * s.rng.randf_range(1.6, 2.1), _dir(a) * l * 0.88 + Vector3.UP * 0.8, _dir(a) * l + Vector3.DOWN * 0.4], [0.17, 0.12, 0.1, 0.08], 4, 0, 0, false)
			s.tube([_v(0, 1.8, 0), _v(0.1, 3.1, 0.05), _v(0.35, 4.3, 0.2), _v(0.3, 5.2, 0.4)], [0.38, 0.32, 0.27, 0.2], 6, 0.15, 0.2, false)
			var tips: Array = []
			for i in 4:
				var a := i * 1.65
				var t := _v(0.3, 4.6, 0.3) + _dir(a, 0.65) * s.rng.randf_range(1.6, 2.3)
				s.tube([_v(0.3, 4.4 + i * 0.15, 0.25), _v(0.3, 4.9, 0.3).lerp(t, 0.5), t], [0.17, 0.11, 0.05], 4, 0, 0, false)
				tips.append(t)
			tips.append(_v(0.3, 6.4, 0.4))
			for t in tips:
				s.paint(Color(0.17, 0.27, 0.13, 0.96), Color(0.45, 0.55, 0.24, 0.9))
				s.lump(t + Vector3.UP * 0.4, Vector3(1.7, 0.95, 1.6) * s.rng.randf_range(0.8, 1.1), 4, 8, 0.2, 0.55)
				for k in 4:
					s.paint(Color(0.47, 0.55, 0.36, 0.95), Color(0.62, 0.68, 0.46, 0.5))
					var o: Vector3 = t + _dir(k * 1.6 + t.x) * s.rng.randf_range(0.6, 1.4)
					s.leaf(o + Vector3.UP * 0.1, Vector3.DOWN + _dir(k) * 0.05, s.rng.randf_range(1.3, 2.4), 0.17, 0.0, 3, 0.25, 0.4, 0.0)
			m = _finish(s, 0.95)
		"reeds":
			for i in 30:
				var a := s.rng.randf() * TAU
				var o := _dir(a) * sqrt(s.rng.randf()) * 0.75
				s.paint(Color("3d4f23"), Color("a3ab58") if i % 3 else Color("c4b66a"))
				s.leaf(o, Vector3.UP + _dir(a) * s.rng.randf_range(0.1, 0.45), s.rng.randf_range(1.0, 1.8), 0.05, s.rng.randf_range(0.1, 0.35), 3, 0.0, 0.35, 0.4)
			for i in 6:
				var o := _dir(i * 1.1) * s.rng.randf_range(0.15, 0.6)
				var t := o * 1.25 + Vector3.UP * s.rng.randf_range(1.5, 1.95)
				s.paint(Color(0.35, 0.42, 0.2), Color(0.5, 0.5, 0.26, 0.85))
				s.tube([o, t], [0.02, 0.014], 3, 0, 0, false)
				s.paint(Color(0.32, 0.19, 0.1, 0.85), Color(0.45, 0.28, 0.15, 0.85))
				s.lathe([[-0.34, 0.012], [-0.3, 0.045], [-0.05, 0.045], [0.0, 0.012]], 5, Transform3D(Basis(), t))
			m = _finish(s)
		"lily":
			for q in [[0, 0, 0.62], [0.95, 0.25, 0.42], [-0.8, 0.5, 0.48], [0.15, -0.98, 0.45], [-0.75, -0.55, 0.3], [0.8, -0.65, 0.28], [0.35, 0.95, 0.33]]:
				var r: float = q[2]
				var a0 := s.rng.randf() * TAU
				var at := _v(q[0], 0.05 + s.rng.randf() * 0.03, q[1])
				var g := Color("3f7a3a").lerp(Color("6f9c45"), s.rng.randf())
				for i in 12:
					var a := a0 + 0.22 + (TAU - 0.44) * i / 12.0
					var b := a0 + 0.22 + (TAU - 0.44) * (i + 1) / 12.0
					var pa := at + _dir(a) * r * 0.9
					var pb := at + _dir(b) * r * 0.9
					s.tri(at, pa, pb, Vector3.UP, g.lightened(0.15), g, g)
					s.quad(pa, pb, pb + _dir(b) * r * 0.12 + Vector3.UP * r * 0.12, pa + _dir(a) * r * 0.12 + Vector3.UP * r * 0.12, Vector3.UP, g, Color("8a5a4a"))
			s.paint(Color("ff9ec4"), Color("fff0f6"))
			for ring in 2:
				for i in 7: s.leaf(_v(0.1, 0.08, 0.05), _dir(TAU * i / 7.0 + ring * 0.4, 0.5 + ring * 0.9), 0.34 - ring * 0.07, 0.085, 0.15, 2)
			s.paint(Color("ffd95a"))
			s.lump(_v(0.1, 0.16, 0.05), Vector3.ONE * 0.06, 2, 5, 0.0, 1.0)
			m = _finish(s, 0.5)
		"spire_rock":
			for q in [[0, 0, 12.0, 2.3, 0.05], [1.9, 0.7, 7.6, 1.6, 0.14], [-1.8, 0.9, 6.0, 1.5, -0.16], [0.5, -1.9, 8.6, 1.5, 0.03], [-1.1, -1.5, 4.2, 1.3, -0.1]]: _crag(s, _v(q[0], -0.8, q[1]), q[2] + 0.8, q[3], q[4], 8, 7, Color("4c505a"), Color("8b909a"), Color("e9f0f8"), 0.62)
			m = _finish(s, 0.95)
		"cairn":
			var y := -0.08
			for i in 7:
				var w := lerpf(0.78, 0.2, i / 6.0)
				var h := lerpf(0.23, 0.15, i / 6.0)
				var g := Color("6d717a").lerp(Color("a7a294"), s.rng.randf())
				s.paint(g.darkened(0.25), g.lightened(0.08))
				s.lump(_v(s.rng.randf_range(-0.07, 0.07), y + h, s.rng.randf_range(-0.07, 0.07)), Vector3(w, h, w * s.rng.randf_range(0.75, 0.95)), 4, 8, 0.1, 1.0)
				y += h * 1.72
			for i in 4: s.lump(_dir(i * 1.6 + 0.4) * 0.95, Vector3(0.28, 0.18, 0.24), 3, 6, 0.2, 1.0)
			s.paint(Color(0.72, 0.17, 0.16), Color(0.85, 0.3, 0.2))
			s.tube([_v(-0.5, 0.95, 0.28), _v(0, 0.88, 0.5), _v(0.5, 0.98, 0.25)], [0.035, 0.045, 0.035], 4)
			s.leaf(_v(0.05, 0.92, 0.52), _v(0.15, -1, 0.35), 0.5, 0.07, 0.0, 2, 0, 0.3, 0.0)
			m = _finish(s, 0.95)
		"prayer_flags":
			var cols := [Color("2f6fc4"), Color("f0ece0"), Color("c8352f"), Color("3f9a55"), Color("e8b93a")]
			var pole := [_v(-3.4, 0, 0), _v(3.4, 0, 0.6)]
			for p in pole:
				s.paint(Color("4a3626"), Color("7b6047"))
				s.tube([p + Vector3.DOWN * 0.3, p + _v(0.05, 3, 0), p + _v(0, 6, 0)], [0.13, 0.1, 0.07], 6)
				s.paint(Color("b98d3a"), Color("f0ce74"))
				s.lathe([[5.95, 0.05], [6.02, 0.14], [6.12, 0.07], [6.22, 0.12], [6.45, 0.0]], 6, Transform3D(Basis(), p))
				s.paint(Color("6d717a"), Color("9a9ca2"))
				for i in 5: s.lump(p + _dir(i * 1.26) * 0.28 + Vector3.UP * 0.05, Vector3(0.24, 0.2, 0.2), 3, 5, 0.15, 1.0)
			for row in 3:
				var a: Vector3 = pole[0] + Vector3.UP * (5.7 - row * 1.35)
				var b: Vector3 = pole[1] + Vector3.UP * (5.7 - row * 1.35)
				var at := func(u: float) -> Vector3: return a.lerp(b, u) + Vector3.DOWN * sin(PI * u) * 0.75
				s.paint(Color("8a7a5c"))
				var line: Array = []
				for i in 9: line.append(at.call(i / 8.0))
				s.tube(line, [0.02, 0.02, 0.02, 0.02, 0.02, 0.02, 0.02, 0.02, 0.02], 3)
				for i in 11:
					var u := (i + 0.75) / 12.0
					var p: Vector3 = at.call(u)
					var q: Vector3 = at.call(u + 0.062)
					var c: Color = cols[(i + row * 2) % 5]
					var lo := Color(c.darkened(0.08), 0.62)
					var o := _v(0, 0, 0.1 * (1.0 if i % 2 else -1.0))
					var md := (p + q) * 0.5 + Vector3.DOWN * 0.48 + o
					s.tri(p, q, q + Vector3.DOWN * 0.62 + o, Vector3.BACK, c, c, lo)
					s.tri(p, q + Vector3.DOWN * 0.62 + o, md, Vector3.BACK, c, lo, lo)
					s.tri(p, md, p + Vector3.DOWN * 0.62 + o, Vector3.BACK, c, lo, lo)
			m = _finish(s)
		"banner_pole":
			s.paint(Color("6b6f78"), Color("9aa0aa"))
			s.lathe([[-0.2, 0.5], [0.12, 0.46], [0.2, 0.34], [0.34, 0.3], [0.42, 0.14]], 8)
			s.paint(Color("4b382a"), Color("6e5440"))
			s.lathe([[0.4, 0.085], [2.5, 0.07], [4.75, 0.055]], 8)
			s.paint(Color("a97f35"), Color("f0cd78"))
			s.lathe([[4.7, 0.05], [4.74, 0.12], [4.8, 0.06], [4.9, 0.13], [5.25, 0.0]], 6)
			s.tube([_v(-0.82, 4.42, 0.08), _v(0, 4.5, 0.08), _v(0.82, 4.42, 0.08)], [0.03, 0.045, 0.03], 5)
			for sd in [-1.0, 1.0]: s.lump(_v(sd * 0.85, 4.42, 0.08), Vector3.ONE * 0.075, 3, 6, 0.0, 1.0)
			var row := func(v: float, side: float) -> Vector3: return _v(side * 0.68 * (1.0 - 0.06 * v), 4.4 - v * 2.7, 0.12 + 0.12 * sin(v * 4.5 + side))
			for part in 2:
				var k := 1.0 if part == 0 else 0.82
				var z := _v(0, -0.05, 0.02) if part == 1 else Vector3.ZERO
				for i in 6:
					var v0 := i / 6.0
					var v1 := (i + 1) / 6.0
					var col := Color("e0b757") if part == 0 else Color("234f9c")
					var ca := Color(col, 1.0 - v0 * 0.25)
					var cb := Color(col.darkened(0.1), 1.0 - v1 * 0.25)
					var l0: Vector3 = row.call(v0, -1.0)
					var r0: Vector3 = row.call(v0, 1.0)
					var l1: Vector3 = row.call(v1, -1.0)
					var r1: Vector3 = row.call(v1, 1.0)
					var c0 := (l0 + r0) * 0.5 + _v(0, 0, 0.07)
					var c1 := (l1 + r1) * 0.5 + _v(0, 0, 0.07) + (Vector3.UP * 0.42 if i == 5 else Vector3.ZERO)
					for pr in [[l0, l1], [r0, r1]]:
						var a: Vector3 = c0 + (pr[0] - c0) * k + z
						var b: Vector3 = c1 + (pr[1] - c1) * k + z
						s.tri(c0 + z, a, b, Vector3.BACK, ca, ca, cb)
						s.tri(c0 + z, b, c1 + z, Vector3.BACK, ca, cb, cb)
			s.paint(Color(0.95, 0.88, 0.68, 0.88))
			for i in 8:
				var a := TAU * i / 8.0
				var c := _v(0, 3.3, 0.36)
				s.tri(c, c + _v(cos(a - 0.2), sin(a - 0.2), 0) * 0.13, c + _v(cos(a), sin(a), 0) * (0.36 if i % 2 == 0 else 0.23), Vector3.BACK, s.c, s.c, s.c)
				s.tri(c, c + _v(cos(a + 0.2), sin(a + 0.2), 0) * 0.13, c + _v(cos(a), sin(a), 0) * (0.36 if i % 2 == 0 else 0.23), Vector3.BACK, s.c, s.c, s.c)
			m = _finish(s, 0.75)
		"barricade":
			s.paint(Color("4a3524"), Color("7d5d3f"))
			s.tube([_v(-2.1, 0.86, 0), _v(0, 0.92, 0.03), _v(2.1, 0.86, 0)], [0.13, 0.15, 0.13], 7)
			for i in 7:
				var x := -1.8 + i * 0.6
				var sd := 1.0 if i % 2 == 0 else -1.0
				var d := _v(s.rng.randf_range(-0.12, 0.12), 1.0, sd * 0.85).normalized()
				var b := _v(x, 0.88, 0) - d * 1.25
				s.paint(Color("5b4029"), Color("8f6c48"))
				s.tube([b, b + d * 2.15], [0.1, 0.09], 6)
				s.paint(Color("c9a878"), Color("ecd8b0"))
				s.tube([b + d * 2.14, b + d * 2.6], [0.092, 0.004], 6)
				s.paint(Color("c0a472"), Color("d9c294"))
				s.lathe([[-0.09, 0.13], [0.0, 0.2], [0.09, 0.13]], 6, Transform3D(Basis(Vector3.BACK, PI / 2), _v(x, 0.89, 0)))
			m = _finish(s, 0.85)
		"statue":
			s.speck = 0.03
			s.paint(Color("7d7a74"), Color("aaa59a"))
			s.lathe([[-0.2, 0.98], [0.18, 0.98], [0.26, 0.9], [0.32, 0.8], [0.95, 0.74], [1.02, 0.86], [1.14, 0.88], [1.2, 0.78]], 8, Transform3D.IDENTITY, 0.75)
			var body: Array = []
			var cols: Array = []
			for q in [[1.18, 0.66, 0.6, 1.0], [1.5, 0.58, 0.52, 1.0], [2.2, 0.46, 0.4, 0.8], [2.9, 0.37, 0.3, 0.45], [3.2, 0.4, 0.29, 0.2], [3.65, 0.52, 0.32, 0.1], [3.92, 0.5, 0.29, 0.05], [4.05, 0.2, 0.19, 0.0]]:
				var r: Array = []
				for j in 14:
					var a := TAU * j / 14.0
					var f: float = 1.0 + 0.13 * float(q[3]) * (1.0 if j % 2 == 0 else -1.0)
					r.append(_v(cos(a) * q[1] * f, q[0], sin(a) * q[2] * f))
				body.append(r)
				cols.append(Color("8a8780").lerp(Color("c9c4b8"), (q[0] - 1.18) / 2.9))
			s.loft(body, cols)
			s.paint(Color("a29d92"), Color("d2cdc0"))
			for sd in [-1.0, 1.0]:
				s.lump(_v(sd * 0.55, 3.82, 0), Vector3(0.27, 0.23, 0.27), 4, 7, 0.0, 0.6)
				s.tube([_v(sd * 0.56, 3.7, 0.02), _v(sd * 0.62, 3.2, 0.2), _v(sd * 0.35, 2.92, 0.46), _v(sd * 0.05, 2.95, 0.56)], [0.17, 0.14, 0.12, 0.1], 6)
			# hooded helm with a crest, face in shadow
			s.lathe([[4.0, 0.2], [4.12, 0.27], [4.35, 0.29], [4.6, 0.24], [4.78, 0.1], [4.84, 0.0]], 9)
			s.plate([Vector2(-0.24, 4.3), Vector2(-0.2, 4.7), Vector2(0.0, 4.98), Vector2(0.3, 5.05), Vector2(0.18, 4.78), Vector2(0.1, 4.6)], Transform3D(Basis(Vector3.UP, PI / 2), Vector3.ZERO), 0.09)
			s.paint(Color("2f2d2b"))
			s.plate([Vector2(-0.15, 4.46), Vector2(-0.03, 4.42), Vector2(-0.03, 4.12), Vector2(0.03, 4.12), Vector2(0.03, 4.42), Vector2(0.15, 4.46), Vector2(0.15, 4.54), Vector2(-0.15, 4.54)], Transform3D(Basis(), _v(0, 0, 0.29)), 0.04)
			# the sword it leans on
			s.paint(Color("9b978d"), Color("dad5c8"))
			s.plate([Vector2(0.0, 1.2), Vector2(0.1, 1.42), Vector2(0.1, 2.68), Vector2(-0.1, 2.68), Vector2(-0.1, 1.42)], Transform3D(Basis(), _v(0, 0, 0.62)), 0.08, 0.7)
			s.plate([Vector2(-0.36, 2.66), Vector2(0, 2.7), Vector2(0.36, 2.66), Vector2(0.32, 2.8), Vector2(0, 2.82), Vector2(-0.32, 2.8)], Transform3D(Basis(), _v(0, 0, 0.62)), 0.13)
			s.lathe([[2.78, 0.05], [3.1, 0.045], [3.14, 0.09], [3.24, 0.0]], 6, Transform3D(Basis(), _v(0, 0, 0.62)))
			m = _finish(s, 0.92)
		"ballista":
			s.paint(Color("5b4029"), Color("83603d"))
			for sd in [-1.0, 1.0]:
				s.plate([Vector2(-1.5, 0.42), Vector2(-1.2, 0.36), Vector2(1.1, 0.5), Vector2(1.45, 0.62), Vector2(1.4, 0.8), Vector2(0.4, 0.86), Vector2(0.25, 1.3), Vector2(-0.05, 1.3), Vector2(-0.25, 0.82), Vector2(-1.45, 0.62)], Transform3D(Basis(Vector3.UP, PI / 2), _v(sd * 0.42, 0, 0)), 0.14)
			var tr := Transform3D(Basis(Vector3.RIGHT, 0.2), _v(0, 1.35, 0))
			s.paint(Color("6e4d30"), Color("9a7349"))
			s.plate([Vector2(-0.16, -1.5), Vector2(0.16, -1.5), Vector2(0.2, -1.2), Vector2(0.17, 1.2), Vector2(0.26, 1.45), Vector2(-0.26, 1.45), Vector2(-0.17, 1.2), Vector2(-0.2, -1.2)], tr * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO), 0.2)
			s.paint(Color("454b54"), Color("7b838e"))
			for sd in [-1.0, 1.0]:
				s.tube([tr * _v(sd * 0.16, 0.05, -1.15), tr * _v(sd * 0.75, 0.08, -1.3), tr * _v(sd * 1.3, 0.08, -1.0), tr * _v(sd * 1.6, 0.08, -0.45), tr * _v(sd * 1.62, 0.08, -0.3)], [0.13, 0.11, 0.08, 0.05, 0.02], 5)
				s.paint(Color("d8cba6"))
				s.tube([tr * _v(sd * 1.58, 0.08, -0.42), tr * _v(0, 0.16, 0.55)], [0.018, 0.018], 3)
				s.paint(Color("5b4029"), Color("83603d"))
				_wheel(s, _v(sd * 0.72, 0.5, 0.75), 0.5)
			s.paint(Color("7a5a38"), Color("a07a4e"))
			s.tube([tr * _v(0, 0.2, 0.6), tr * _v(0, 0.2, -1.7)], [0.05, 0.05], 5)
			s.paint(Color("8d97a4"), Color("dfe7f0"))
			s.tube([tr * _v(0, 0.2, -1.65), tr * _v(0, 0.2, -1.78), tr * _v(0, 0.2, -2.15)], [0.04, 0.13, 0.0], 4)
			s.paint(Color("a83028"))
			for i in 3: s.plate([Vector2(0.04, 0.55), Vector2(0.2, 0.75), Vector2(0.2, 0.62), Vector2(0.04, 0.2)], tr * Transform3D(Basis(Vector3.BACK, i * TAU / 3.0) * Basis(Vector3.RIGHT, PI / 2), _v(0, 0.2, 0)), 0.02)
			m = _finish(s, 0.75)
		"obsidian":
			for q in [[0, 0, 0.05, 0.05, 4.0, 0.7], [0.75, 0.2, 0.35, 0.1, 2.9, 0.5], [-0.7, 0.3, -0.35, 0.15, 2.5, 0.52], [0.15, -0.75, 0.05, -0.4, 2.7, 0.48], [-0.5, -0.6, -0.4, -0.3, 1.6, 0.36], [0.5, 0.85, 0.25, 0.5, 1.5, 0.34]]:
				var at := _v(q[0], -0.25, q[1])
				var d := _v(q[2], 1, q[3]).normalized()
				s.to("solid").paint(Color("0e0c12"), Color("4a4458"))
				s.speck = 0.35
				s.shard(at, d, q[4], q[5], 6, 0.66)
				s.speck = 0.05
				# the crack: a hot zigzag climbing two faces
				for f in 2:
					var a := s.rng.randf() * TAU + f * PI
					var o := _dir(a)
					var sd := o.cross(Vector3.UP)
					s.to("glow").paint(Color("ffcf5a"), Color("ff3a10"))
					for i in 5:
						var y0: float = q[4] * (0.03 + i * 0.12)
						var y1: float = q[4] * (0.03 + (i + 1) * 0.12)
						var w0: float = q[5] * lerpf(1.05, 1.06, i / 5.0)
						var p0: Vector3 = at + d * y0 + o * w0 + sd * (0.1 if i % 2 else -0.1)
						var p1: Vector3 = at + d * y1 + o * w0 * 0.99 + sd * (-0.1 if i % 2 else 0.1)
						var th := 0.055 * (1.0 - i / 6.0)
						s.quad(p0 - sd * th, p0 + sd * th, p1 + sd * th * 0.7, p1 - sd * th * 0.7, o, s.c.lerp(s.c2, i / 4.0))
			s.to("glow").paint(Color("ff7a22"), Color("c21f08"))
			for i in 9:
				var a := TAU * i / 9.0
				s.tri(_v(0, 0.08, 0), _dir(a) * 0.5 + Vector3.UP * 0.07, _dir(a + 0.18) * s.rng.randf_range(1.3, 1.9) + Vector3.UP * 0.04, Vector3.UP, s.c, s.c, s.c2)
			m = _finish(s, 0.12, 1.5)
		"burnt_tree":
			s.speck = 0.1
			s.paint(Color("17130f"), Color("3a332e"))
			for i in 5:
				var a := TAU * i / 5.0
				s.tube([_dir(a) * 0.15 + Vector3.UP * 0.7, _dir(a) * 0.6 + Vector3.UP * 0.18, _dir(a + 0.2) * 1.1 + Vector3.DOWN * 0.2], [0.24, 0.16, 0.05], 5, 0, 0, false)
			s.tube([_v(0, 0, 0), _v(0.08, 1.3, 0), _v(-0.12, 2.6, 0.1), _v(0.1, 3.7, 0.1)], [0.46, 0.34, 0.27, 0.2], 7, 0.2, 0.25, false)
			_branch(s, _v(0.1, 3.6, 0.1), _v(0.3, 1, 0.1), 1.5, 0.18, 1, 0.45)
			for q in [[2.2, _v(-1, 0.7, 0.4), 1.5], [2.9, _v(1, 0.6, -0.5), 1.3], [1.7, _v(0.4, 0.55, 1), 0.9]]: _branch(s, _v(0, q[0], 0.05), q[1], q[2], 0.13, 0, 0.4, 5)
			s.to("glow").paint(Color("ffb03a"), Color("e02c08"))
			for i in 7:
				var a := i * 2.4
				var y := 0.25 + i * 0.34
				var o := _dir(a)
				var r := lerpf(0.44, 0.27, y / 2.8) * 0.98
				var t := o.cross(Vector3.UP)
				var p := _v(0.02, y, 0.03) + o * r
				s.tri(p - Vector3.UP * 0.26, p + t * 0.055, p + Vector3.UP * 0.3 + t * 0.05, o, s.c2, s.c, s.c2)
				s.tri(p - Vector3.UP * 0.26, p - t * 0.045, p + Vector3.UP * 0.3 + t * 0.05, o, s.c2, s.c, s.c2)
			m = _finish(s, 0.95, 1.4)
		"vent":
			var rings: Array = []
			var cols := [Color("241d1d"), Color("3b302d"), Color("4a3b36"), Color("5a4338"), Color("a33a14"), Color("ff6a1e")]
			var wob: Array = []
			for j in 11: wob.append(s.rng.randf_range(0.8, 1.2))
			for q in [[-0.3, 1.9], [0.35, 1.35], [0.95, 0.95], [1.3, 0.72], [1.22, 0.55], [0.75, 0.4]]:
				var r: Array = []
				for j in 11: r.append(_dir(TAU * j / 11.0) * q[1] * wob[j] + Vector3.UP * (q[0] + (wob[(j + 3) % 11] - 1.0) * 0.9 * (1.0 if q[0] > 0 else 0.0)))
				rings.append(r)
			for i in 5:      # inner faces look inwards
				if i < 3: s.loft([rings[i], rings[i + 1]], [cols[i], cols[i + 1]])
				else:
					for j in 11: s.quad(rings[i][j], rings[i][(j + 1) % 11], rings[i + 1][(j + 1) % 11], rings[i + 1][j], -(rings[i][j] as Vector3 * Vector3(1, 0, 1)) + Vector3.UP * 0.4, cols[i], cols[i + 1])
			s.paint(Color("2a2221"), Color("51413a"))
			for i in 6: s.lump(_dir(i * 1.05 + 0.3) * 1.75, Vector3(0.42, 0.34, 0.36) * s.rng.randf_range(0.7, 1.3), 3, 6, 0.25, 1.0)
			s.to("glow").paint(Color("ffd65a"))
			s.fan(rings[5], Vector3.UP, Color("ffcf4e"))
			for i in 5:
				var j := (i * 2 + 1) % 11
				var last: Vector3 = rings[3][j] + Vector3.UP * 0.02
				for k in [2, 1, 0]:
					var nx: Vector3 = (rings[k][j] as Vector3) * 1.02 + Vector3.UP * 0.05
					var t: Vector3 = _dir(TAU * j / 11.0).cross(Vector3.UP)
					var w: float = 0.05 + 0.03 * (3 - k)
					s.quad(last - t * 0.06, last + t * 0.06, nx + t * w, nx - t * w, _dir(TAU * j / 11.0, 0.8), Color("ff8a2a"), Color("d6300c"))
					last = nx
			m = _finish(s, 0.95, 1.5)
		"moon_tree":
			s.paint(Color("a9a3bd"), Color("efeafa"))
			for i in 5:
				var a := TAU * i / 5.0
				s.tube([_dir(a) * 0.12 + Vector3.UP * 0.7, _dir(a) * 0.55 + Vector3.UP * 0.2, _dir(a) * 1.05 + Vector3.DOWN * 0.2], [0.2, 0.14, 0.05], 5, 0, 0, false)
			s.smooth = true
			s.tube([_v(0, 0, 0), _v(0.35, 1.4, 0.1), _v(0.1, 2.9, 0.4), _v(-0.35, 4.3, 0.2), _v(0, 5.4, 0)], [0.4, 0.28, 0.23, 0.19, 0.12], 7, 0, 0.1, false)
			var tips := [[_v(0, 6.6, 0), 1.75], [_v(-1.75, 5.2, 0.7), 1.35], [_v(1.7, 5.5, -0.5), 1.4], [_v(0.7, 4.9, 1.7), 1.1], [_v(-0.6, 5.5, -1.6), 1.2]]
			for q in tips: s.tube([_v(-0.25, 3.9, 0.2), _v(-0.1, 4.6, 0.1).lerp(q[0], 0.45), q[0]], [0.13, 0.08, 0.03], 4, 0, 0, false)
			s.smooth = false
			s.speck = 0.07
			for q in tips:
				s.paint(Color(0.36, 0.24, 0.62, 0.96), Color(0.8, 0.62, 0.98, 0.9))
				s.lump(q[0], Vector3(q[1], q[1] * 0.68, q[1]), 5, 9, 0.17, 0.6)
			s.to("glow").paint(Color("e9d6ff"))
			for i in 9:
				var q: Array = tips[i % 5]
				s.shard((q[0] as Vector3) + _dir(i * 2.2) * float(q[1]) * 0.75 + Vector3.DOWN * 0.45, Vector3.DOWN, 0.34, 0.06, 3)
			m = _finish(s, 0.85, 1.1)
		"moon_crystal":
			for q in [[0, 0, 0.06, 0.02, 3.5, 0.5], [0.55, 0.15, 0.4, 0.1, 2.4, 0.36], [-0.5, 0.3, -0.35, 0.25, 2.1, 0.36], [0.1, -0.55, 0.05, -0.45, 1.8, 0.32], [-0.55, -0.4, -0.6, -0.35, 1.2, 0.24], [0.5, 0.65, 0.4, 0.55, 1.1, 0.22]]:
				s.to("glow").paint(Color("5a2fc4"), Color("d9b8ff"))
				s.speck = 0.24
				s.shard(_v(q[0], -0.2, q[1]), _v(q[2], 1, q[3]), q[4], q[5], 6, 0.76)
			s.speck = 0.05
			s.to("solid").paint(Color("4b4560"), Color("7d7596"))
			for i in 7: s.lump(_dir(i * 0.9) * s.rng.randf_range(0.7, 1.05) + Vector3.UP * 0.02, Vector3(0.4, 0.26, 0.34) * s.rng.randf_range(0.6, 1.1), 3, 6, 0.22, 1.0)
			m = _finish(s, 0.9, 1.05)
		"arch_ruin":
			s.speck = 0.07
			for sd in [-1.0, 1.0]:
				var x: float = sd * 2.6
				s.paint(Color("7f7b90"), Color("b9b5c6"))
				s.lathe([[-0.3, 0.86], [0.3, 0.86], [0.42, 0.72], [0.55, 0.62]], 8, Transform3D(Basis(), _v(x, 0, 0)), 0.85)
				for i in 3: s.lathe([[0.55 + i * 1.133, 0.57], [0.62 + i * 1.133, 0.62], [1.6 + i * 1.133, 0.62], [1.68 + i * 1.133, 0.57]], 8, Transform3D(Basis(Vector3.UP, s.rng.randf_range(-0.06, 0.06)), _v(x + s.rng.randf_range(-0.04, 0.04), 0, 0)), 0.85)
				s.lathe([[3.95, 0.6], [4.05, 0.78], [4.25, 0.8], [4.32, 0.64]], 8, Transform3D(Basis(), _v(x, 0, 0)), 0.85)
			for i in 11:                 # the arch stones; a bite is missing
				if i in [6, 7]: continue
				var a0 := PI * i / 11.0 + 0.012
				var a1 := PI * (i + 1) / 11.0 - 0.012
				var o: Array = []
				for q in [[a0, 2.05], [a1, 2.05], [a1, 3.05 + (0.18 if i % 2 else 0.0)], [a0, 3.05 + (0.18 if i % 2 else 0.0)]]: o.append(Vector2(cos(q[0]) * q[1], sin(q[0]) * q[1] * 0.92))
				s.paint(Color("a9a4b8").darkened(s.rng.randf() * 0.15), Color("d5d1e0"))
				s.plate(o, Transform3D(Basis(), _v(0, 4.3, 0)), 1.05, 0.94)
			s.paint(Color("7f7b90"), Color("c2bed0"))
			for q in [[-0.9, 0.9, 0.55], [-1.5, 1.7, 0.4], [0.6, -1.2, 0.35]]: s.lathe([[-0.1, q[2]], [0.0, q[2] * 1.05], [q[2] * 1.1, q[2]], [q[2] * 1.2, q[2] * 0.85]], 8, Transform3D(Basis(_v(1, 0.4, 0.3).normalized(), 0.35), _v(q[0], 0, q[1])), 0.8)
			s.paint(Color(0.3, 0.42, 0.34), Color(0.5, 0.62, 0.5, 0.8))
			for i in 9: s.leaf(_v(-2.7 + i * 0.16, 4.55 + i * 0.28 * (1.0 if i < 6 else 0.6), 0.56), _v(s.rng.randf_range(-0.2, 0.2), -1, 0.12), s.rng.randf_range(0.8, 1.9), 0.13, 0.0, 3, 0.3, 0.3, 0.0)
			m = _finish(s, 0.92)
		"pylon":
			s.paint(Color("3b4350"), Color("5f6b7c"))
			s.lathe([[-0.25, 1.25], [0.22, 1.2], [0.34, 1.0], [0.62, 0.92], [0.74, 0.62], [1.1, 0.5], [1.2, 0.56], [1.32, 0.4]], 6)
			for i in 3:
				var a := TAU * i / 3.0
				var t := Transform3D(Basis(Vector3.UP, -a), Vector3.ZERO)
				s.paint(Color("525d6e"), Color("9aa8ba"))
				s.plate([Vector2(0.5, 0.45), Vector2(1.25, 0.25), Vector2(1.05, 1.5), Vector2(1.18, 2.9), Vector2(1.0, 4.4), Vector2(0.42, 5.9), Vector2(0.5, 4.5), Vector2(0.82, 3.6), Vector2(0.86, 2.6), Vector2(0.6, 1.6)], t, 0.26, 0.9)
				s.paint(Color("b98d3a"), Color("ecc872"))
				s.plate([Vector2(0.92, 2.5), Vector2(1.3, 2.62), Vector2(1.3, 3.18), Vector2(0.92, 3.3)], t, 0.36)
				s.to("glow").paint(Color("5fe8ff"))
				for sd in [-1.0, 1.0]:
					var line := [Vector2(1.08, 0.6), Vector2(0.86, 1.5), Vector2(1.0, 2.45)]
					for k in 2:
						var p: Vector2 = line[k]
						var q: Vector2 = line[k + 1]
						s.quad(t * _v(p.x - 0.03, p.y, sd * 0.15), t * _v(p.x + 0.03, p.y, sd * 0.15), t * _v(q.x + 0.03, q.y, sd * 0.15), t * _v(q.x - 0.03, q.y, sd * 0.15), t.basis.z * sd)
				s.to("solid")
			s.paint(Color("8d6d30"), Color("ecc872"))
			for q in [[2.15, 0.55, 0.12], [3.75, 0.55, -0.12]]:
				var tr := Transform3D(Basis(Vector3.RIGHT, q[2]), _v(0, q[0], 0))
				var ring: Array = []
				for sec in [[-0.07, 0.0], [0.0, 0.07], [0.07, 0.0], [0.0, -0.07], [-0.07, 0.0]]:
					var r: Array = []
					for j in 12: r.append(tr * (_dir(TAU * j / 12.0) * (float(q[1]) + sec[1]) + Vector3.UP * float(sec[0])))
					ring.append(r)
				s.loft(ring, s.grade(5))
			s.to("glow").paint(Color("2fb8ff"), Color("d8fbff"))
			s.lathe([[2.2, 0.0], [2.75, 0.34], [3.0, 0.38], [3.25, 0.34], [3.8, 0.0]], 6)
			s.lathe([[1.33, 0.36], [1.36, 0.0]], 6)
			m = _finish(s, 0.4, 1.4)
		_:
			push_warning("WProps: no prop called " + kind)
			return prop("cairn")
	m.set_meta("tris", s.tris)
	_props[kind] = m
	return m

static func _tilt(m: ArrayMesh, b: Basis, up: float) -> ArrayMesh:
	var o := ArrayMesh.new()
	for i in m.get_surface_count():
		var st := SurfaceTool.new()
		st.append_from(m, i, Transform3D(b, Vector3.UP * up))
		st.set_material(m.surface_get_material(i))
		st.commit(o)
	return o

static func _crate(s: Shape, t: Transform3D, w: float) -> void:
	var h := w * 0.5
	s.paint(Color("6a4a2c"), Color("8a6440"))
	s.lathe([[0.03, h * 0.9], [w * 0.97, h * 0.9]], 4, t * Transform3D(Basis(), Vector3.ZERO), 0.0)
	# the frame: boards along every edge, a brace across each side
	for f in 5:
		var ft: Transform3D
		if f < 4: ft = t * Transform3D(Basis(Vector3.UP, f * PI / 2), Vector3.ZERO) * Transform3D(Basis(), _v(0, h, h * 0.92))
		else: ft = t * Transform3D(Basis(Vector3.RIGHT, -PI / 2), _v(0, w * 0.96, 0))
		var g := h * 0.98
		var b := w * 0.13
		s.paint(Color("a37a4b") if f % 2 == 0 else Color("94693d"), Color("6e4c2b"))
		s.plate([Vector2(-g, -g), Vector2(g, -g), Vector2(g - b * 0.3, -g + b), Vector2(-g + b * 0.3, -g + b)], ft, 0.09, 0.97, false)
		s.plate([Vector2(-g, g), Vector2(g, g), Vector2(g - b * 0.3, g - b), Vector2(-g + b * 0.3, g - b)], ft, 0.09, 0.97, false)
		if f < 4: s.plate([Vector2(-g + b, -g + b), Vector2(-g + b * 2.1, -g + b), Vector2(g - b, g - b), Vector2(g - b * 2.1, g - b)], ft, 0.07, 0.95, false)

static func _wheel(s: Shape, at: Vector3, r: float) -> void:
	var t := Transform3D(Basis(Vector3.BACK, PI / 2), at)
	var ring: Array = []
	for sec in [[-0.07, 0.8], [-0.07, 1.0], [0.07, 1.0], [0.07, 0.8], [-0.07, 0.8]]:
		var q: Array = []
		for j in 12: q.append(t * (_dir(TAU * j / 12.0) * r * float(sec[1]) + Vector3.UP * float(sec[0])))
		ring.append(q)
	s.loft(ring, s.grade(5))
	for j in 6: s.tube([t.origin, t * (_dir(TAU * j / 6.0) * r * 0.85)], [0.05, 0.04], 4, 0, 0, false)
	s.lathe([[-0.12, 0.03], [-0.1, 0.1], [0.1, 0.1], [0.12, 0.03]], 6, t)

## A leaning pinnacle of broken rock, pale above `snow` of its height on the faces that look up.
static func _crag(s: Shape, at: Vector3, h: float, w: float, lean: float, sides: int, rows: int, lo: Color, hi: Color, cap: Color, snow: float) -> void:
	var rings: Array = []
	var wob: Array = []
	for j in sides: wob.append(s.rng.randf_range(0.66, 1.2))
	for i in rows + 1:
		var u := float(i) / rows
		var r := w * pow(1.0 - u, 0.85) * (1.0 + 0.13 * (i % 2)) + 0.02 * w
		var ring: Array = []
		for j in sides:
			var a := TAU * j / sides + 0.13 * i
			var k: float = wob[j] * s.rng.randf_range(0.86, 1.12)
			ring.append(at + _v(cos(a) * r * k + lean * h * u, h * u + (s.rng.randf_range(-0.05, 0.05) * h if i > 0 and i < rows else 0.0), sin(a) * r * k + lean * 0.4 * h * u))
		rings.append(ring)
	for i in rows:
		for j in sides:
			var a: Vector3 = rings[i][j]
			var b: Vector3 = rings[i][(j + 1) % sides]
			var c: Vector3 = rings[i + 1][(j + 1) % sides]
			var d: Vector3 = rings[i + 1][j]
			var u := (i + 0.5) / rows
			var out := (a + b + c + d) * 0.25 - (at + _v(lean * h * u, h * u, lean * 0.4 * h * u))
			for f in [[a, b, c], [a, c, d]]:
				var n: Vector3 = (f[0] - f[2]).cross(f[0] - f[1]).normalized()
				if n.dot(out) < 0.0: n = -n
				var col := lo.lerp(hi, clampf(u * 0.8 + s.rng.randf_range(-0.12, 0.15), 0, 1))
				if u > snow and n.y > 0.05 or u > snow + 0.2: col = cap
				elif u > snow - 0.2 and n.y > 0.3: col = cap.darkened(0.06)
				s.tri(f[0], f[1], f[2], out, col, col, col)

## ------------------------------------------------------------------ far scenery

static func _node(m: ArrayMesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func _roof(s: Shape, at: Vector3, r: float, h: float, body: float, stone: Color, roof: Color, lit := true, sides := 9) -> void:
	## a far castle tower: shaft, flared head, bright cone, lit windows
	s.to("solid").paint(stone.darkened(0.14), stone)
	var t := Transform3D(Basis(), at)
	s.lathe([[-3.0, r * 1.15], [body * 0.1, r], [body * 0.82, r * 0.92], [body * 0.88, r * 1.22], [body, r * 1.24]], sides, t)
	s.paint(roof.darkened(0.2), roof.lightened(0.12))
	s.lathe([[body - 0.02 * h, r * 1.42], [body + h * 0.35, r * 0.78], [body + h, 0.0]], sides, t)
	if not lit: return
	s.to("glow").paint(Color("ffd27a"))
	for i in 4:
		var o := _dir(i * TAU / 4.0 + at.x)
		var sd := o.cross(Vector3.UP)
		var p := at + o * r * 1.03 + Vector3.UP * body * (0.55 if i % 2 else 0.7)
		s.quad(p - sd * r * 0.13, p + sd * r * 0.13, p + sd * r * 0.13 + Vector3.UP * r * 0.55, p - sd * r * 0.13 + Vector3.UP * r * 0.55, o)
	s.to("solid")

static func landmark(kind: String) -> Node3D:
	if not _marks.has(kind): _marks[kind] = _landmark(kind)
	var root := Node3D.new()
	root.name = "Landmark_" + kind
	root.add_child(_node(_marks[kind]))
	if kind == "volcano":            # the smoke: a few soft cards leaning on the wind
		var im := _puff()
		for i in 9:
			var u := i / 8.0
			var mi := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2.ONE * lerpf(75.0, 235.0, u)
			mi.mesh = q
			var mt := StandardMaterial3D.new()
			mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mt.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			mt.albedo_texture = im
			mt.albedo_color = Color("ff7a3c").lerp(Color(0.17, 0.14, 0.16), smoothstep(0.0, 0.22, u))
			mt.albedo_color.a = lerpf(0.95, 0.5, u)
			mi.material_override = mt
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = _v(u * u * 170.0 + sin(i * 2.1) * 16.0, 235.0 + u * 330.0, cos(i * 1.7) * 14.0)
			root.add_child(mi)
	return root

static var _puff_tex: ImageTexture
static func _puff() -> ImageTexture:
	if _puff_tex: return _puff_tex
	var n := FastNoiseLite.new()
	n.frequency = 0.045
	var im := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 31.5
			var k := n.get_noise_2d(x, y)
			im.set_pixel(x, y, Color(1, 1, 1, 1) * (0.78 + 0.35 * k - 0.004 * y) * Color(1, 1, 1, 0) + Color(0, 0, 0, clampf((0.95 - d + k * 0.6) * 1.9, 0, 1) * (1.0 - smoothstep(0.8, 1.0, d))))
	_puff_tex = ImageTexture.create_from_image(im)
	return _puff_tex

static func _landmark(kind: String) -> ArrayMesh:
	var s := Shape.new(hash(kind) % 9973)
	var far := 0.22             # a little of its own light, so haze reads right from any side
	match kind:
		"mesas":
			for q in [[-140, 20, 42, 92, 1.2], [-55, -40, 55, 122, 1.0], [35, 15, 30, 74, 0.8], [98, -30, 46, 108, 1.3], [165, 30, 24, 58, 1.0]]:
				var n := 17
				var wob: Array = []
				for j in n: wob.append(s.rng.randf_range(0.74, 1.2))
				var rings: Array = []
				var cols: Array = []
				for b in [[-0.1, 1.75, "8a4a30"], [0.16, 1.4, "9a5434"], [0.36, 1.1, "b0643d"], [0.4, 1.0, "7e3f28"], [0.52, 0.97, "c47a4c"], [0.55, 1.03, "a85a36"], [0.7, 0.95, "d08c5c"], [0.73, 1.0, "9a5030"], [0.92, 0.94, "c9804f"], [0.95, 1.02, "e0a878"], [1.0, 0.9, "dca271"]]:
					var r: Array = []
					for j in n:
						var a := TAU * j / n
						var k: float = lerpf(1.0, wob[j], 0.9) * (1.0 - 0.05 * (j % 2))
						r.append(_v(q[0] + cos(a) * q[2] * b[1] * k * q[4], b[0] * q[3], q[1] + sin(a) * q[2] * b[1] * k))
					rings.append(r)
					cols.append(Color(b[2]))
				s.loft(rings, cols, false, true)
			for i in 5: _crag(s, _v(-190 + i * 95, -8, 60 - i * 8), s.rng.randf_range(35, 60), 8.0, 0.02, 7, 6, Color("8a4a30"), Color("d08c5c"), Color("e0a878"), 0.85)
		"world_tree":
			s.speck = 0.05
			s.paint(Color("3b3844"), Color("77717f"))
			for i in 10:
				var a := TAU * i / 10.0 + s.rng.randf_range(-0.15, 0.15)
				var l := s.rng.randf_range(55, 95)
				s.tube([_dir(a) * 8 + Vector3.UP * 42, _dir(a) * l * 0.36 + Vector3.UP * 20, _dir(a + 0.12) * l * 0.7 + Vector3.UP * 7, _dir(a + 0.25) * l + Vector3.DOWN * 9], [13, 9, 6, 2], 6, 0, 0, false)
			s.tube([_v(0, -8, 0), _v(3, 25, 0), _v(9, 55, 4), _v(4, 88, 9), _v(-6, 112, 5)], [30, 22, 17, 15, 13], 13, 0.2, 0.22, false)
			for q in [[_v(-6, 108, 5), _v(-0.8, 1, 0.1), 62, 10], [_v(-3, 104, 6), _v(0.9, 0.9, 0.4), 66, 9], [_v(4, 88, 8), _v(1, 0.45, -0.6), 58, 8], [_v(2, 78, 6), _v(-1, 0.5, -0.4), 54, 7], [_v(-6, 111, 5), _v(0.1, 1, -0.5), 60, 8]]: _branch(s, q[0], q[1], q[2], q[3], 2, 0.42, 7)
			s.paint(Color(0.4, 0.5, 0.46), Color(0.62, 0.72, 0.64))
			for i in 16: s.leaf(_dir(i * 0.9) * s.rng.randf_range(20, 60) + Vector3.UP * s.rng.randf_range(105, 150), Vector3.DOWN + _dir(i) * 0.05, s.rng.randf_range(25, 55), 1.8, 0.0, 3, 0.3, 0, 0)
			s.to("glow").paint(Color("7af0dc"))
			for i in 14:
				var a := i * 2.4
				s.shard(_dir(a) * lerpf(22, 14, i / 14.0) + Vector3.UP * (12 + i * 6), Vector3.UP, 6, 1.0, 4)
		"fleet":
			for q in [[-60, 0, 1.0, 0.5], [15, -40, 1.25, 0.2], [70, 20, 0.85, 0.8]]:
				_ship(s, Transform3D(Basis(Vector3.UP, q[3]).scaled(Vector3.ONE * q[2]), _v(q[0], 0, q[1])))
			# the light on its rock
			for i in 4: _crag(s.paint(Color.WHITE), _v(118 + i * 7 - 10, -4, -30 + (i % 2) * 12), 14 + i * 3, 10, 0.0, 8, 4, Color("4f5560"), Color("8d929b"), Color("9aa0a8"), 2.0)
			var t := Transform3D(Basis(), _v(120, 12, -26))
			s.lathe([[0, 6.5], [8, 5.6], [8, 5.6], [16, 5.0], [16, 5.0], [24, 4.4], [24, 4.4], [32, 3.9], [34, 5.2], [35, 5.2]], 12, t, 0, [Color("e8e2d6"), Color("e8e2d6"), Color("b8443a"), Color("b8443a"), Color("e8e2d6"), Color("e8e2d6"), Color("b8443a"), Color("b8443a"), Color("d8d2c6"), Color("d8d2c6")])
			s.paint(Color("8a3a32"), Color("c45a4c"))
			s.lathe([[41, 4.6], [42, 4.4], [47, 0.0]], 10, t)
			s.to("glow").paint(Color("ffe08a"))
			s.lathe([[35, 3.0], [41, 3.0]], 10, t)
		"drowned_towers":
			for q in [[0, 0, 0.12, 0.05, 9.0, 80, 1], [34, -22, -0.24, 0.1, 7.0, 56, 0], [-36, 12, 0.3, -0.12, 7.5, 50, 0], [62, 24, 0.16, 0.2, 5.5, 38, 1], [-68, -20, -0.14, 0.1, 6.0, 42, 0], [18, 34, 0.45, 0.2, 5.0, 26, 0]]:
				var b := Basis(Vector3.BACK, q[2]) * Basis(Vector3.RIGHT, q[3])
				var t := Transform3D(b, _v(q[0], 0, q[1]))
				var r: float = q[4]
				var h: float = q[5]
				var n := 10
				var rings: Array = []
				var cols: Array = []
				for i in 9:
					var u := i / 8.0
					var ring: Array = []
					for j in n:
						var a := TAU * j / n
						var top := (s.rng.randf_range(-0.16, 0.05) * h if i == 8 and q[6] == 0 else 0.0)
						ring.append(t * _v(cos(a) * r * (1.12 - 0.2 * u) * (1.1 if i in [3, 6] else 1.0), -14.0 + (h * 0.8 + 14.0) * u + top, sin(a) * r * (1.12 - 0.2 * u) * (1.1 if i in [3, 6] else 1.0)))
					rings.append(ring)
					cols.append(Color("3d4f45").lerp(Color("8d948a"), clampf((u - 0.12) * 2.2, 0, 1)))
				s.loft(rings, cols, false, q[6] == 0)
				if q[6] == 1:
					s.paint(Color("3f5a5a"), Color("6d8a84"))
					s.lathe([[h * 0.79, r * 1.25], [h * 0.9, r * 0.6], [h * 1.05, 0.0]], n, t)
				s.paint(Color("1d2624"))
				for i in 5:
					var o := _dir(i * 1.7)
					var sd := o.cross(Vector3.UP)
					var p := o * r * 1.04 + Vector3.UP * h * (0.2 + 0.11 * i)
					s.quad(t * (p - sd * r * 0.16), t * (p + sd * r * 0.16), t * (p + sd * r * 0.16 + Vector3.UP * r * 0.7), t * (p - sd * r * 0.16 + Vector3.UP * r * 0.7), t.basis * o)
				s.paint(Color("4f6b3f"), Color("7f9a5a"))
				for i in 5: s.leaf(t * (_dir(i * 1.3) * r * 1.05 + Vector3.UP * h * s.rng.randf_range(0.5, 0.78)), Vector3.DOWN + _dir(i) * 0.04, h * 0.26, r * 0.16, 0.0, 3, 0.3, 0, 0)
			# a broken bridge between two of them
			s.paint(Color("6b736c"), Color("949a90"))
			s.plate([Vector2(0, 0), Vector2(0, 7), Vector2(24, 5), Vector2(27, 1), Vector2(19, 0.5), Vector2(12, -1.5), Vector2(5, -6)], Transform3D(Basis(Vector3.UP, 0.55), _v(6, 32, -4)), 5.0)
		"peaks":
			for i in 13:
				var a := lerpf(-0.95, 0.95, i / 12.0)
				var big := 1.0 - 0.35 * absf(a) + (0.12 if i % 3 == 0 else -0.12)
				_crag(s, _v(sin(a) * 430, -25, 90 - cos(a) * 130 + (i % 2) * 40), 325.0 * big, 92.0 * (0.9 + 0.3 * (i % 2)), s.rng.randf_range(-0.06, 0.06), 9, 7, Color("4c5668"), Color("7e8aa0"), Color("f2f7fd"), 0.45)
			for i in 14:
				var a := lerpf(-1.05, 1.05, i / 13.0)
				_crag(s, _v(sin(a) * 400, -20, 150 - cos(a) * 100), s.rng.randf_range(80, 150), 60, 0.0, 8, 5, Color("3f4858"), Color("6b7689"), Color("dfe8f2"), 0.66)
		"great_castle":
			var white := Color("e9e6dd")
			var blue := Color("2f62b4")
			# the hill, terraced by three ring walls
			s.paint(Color("4f6b3a"), Color("7d8f55"))
			s.lathe([[-8, 118], [6, 100], [18, 84], [30, 66], [42, 47], [50, 36]], 18)
			for q in [[8.0, 93.0, 13.0], [30.0, 61.0, 12.0], [48.0, 35.0, 11.0]]:
				var rings: Array = []
				for sec in [[-6.0, 1.03], [q[2], 1.0], [q[2] + 0.6, 1.035], [q[2] + 2.4, 1.035], [q[2] + 2.4, 0.97], [q[2] - 2.0, 0.97]]:
					var r: Array = []
					for j in 22: r.append(_dir(TAU * j / 22.0) * float(q[1]) * float(sec[1]) + Vector3.UP * (float(q[0]) + float(sec[0])))
					rings.append(r)
				s.loft(rings, [white.darkened(0.25), white, white, white, white, white.darkened(0.3)])
				var n := int(q[1] / 8.5)
				for i in n:
					var a := TAU * i / n + 0.2
					_roof(s, _dir(a) * float(q[1]) + Vector3.UP * float(q[0]), 4.0, 10.0, q[2] + 9.0, white, blue, i % 2 == 0, 7)
			# houses under the walls
			for i in 34:
				var a := i * 2.399
				var ring := i % 2
				var r := 76.0 if ring == 0 else 47.0
				var y := 22.0 if ring == 0 else 41.0
				var t := Transform3D(Basis(Vector3.UP, a), _dir(a) * r + Vector3.UP * y)
				s.paint(Color("d9d0bd"), Color("e9e2d2"))
				s.lathe([[-5, 3.4], [6, 3.4]], 4, t)
				s.paint(Color("3b66a8") if i % 3 else Color("a8583c"), Color("5580c0") if i % 3 else Color("c4704c"))
				s.lathe([[5.6, 4.6], [11, 0.0]], 4, t)
			# the keep: stacked halls and the great spires
			s.paint(white.darkened(0.12), white)
			s.lathe([[48, 24], [74, 22], [75, 24], [78, 24], [78, 17], [98, 15.5], [99, 17.5], [102, 17.5]], 8, Transform3D.IDENTITY, 0.5)
			for q in [[0, 0, 7.5, 62, 34, 96], [19, 8, 5.0, 40, 26, 74], [-18, 10, 5.4, 46, 27, 74], [8, -19, 4.6, 36, 24, 74], [-11, -17, 5.0, 34, 24, 74], [14, 20, 3.6, 22, 17, 74], [-22, -6, 3.4, 20, 16, 74], [0, 23, 4.4, 30, 20, 66]]: _roof(s, _v(q[0], q[5] - 20, q[1]), q[2], q[4], q[3] * 0.62 + 14, white, blue)
			s.to("glow").paint(Color("ffd890"))
			for i in 16:
				var o := _dir(TAU * i / 16.0 + 0.1)
				var sd := o.cross(Vector3.UP)
				var p := o * 25.4 + Vector3.UP * (58 + (i % 2) * 8)
				s.quad(p - sd, p + sd, p + sd + Vector3.UP * 4, p - sd + Vector3.UP * 4, o)
			s.to("solid").paint(Color("e0b757"))
			s.shard(_v(0, 160 - 36, 0), Vector3.UP, 14, 0.8, 4)
		"volcano":
			var n := 26
			var wob: Array = []
			for j in n: wob.append(s.rng.randf_range(0.86, 1.12) * (0.93 if j % 2 else 1.05))
			var rings: Array = []
			var cols: Array = []
			for q in [[-0.08, 1.12], [0.0, 1.0], [0.1, 0.8], [0.24, 0.6], [0.42, 0.42], [0.62, 0.3], [0.82, 0.22], [0.96, 0.175], [1.0, 0.16], [0.95, 0.13], [0.86, 0.1]]:
				var r: Array = []
				for j in n:
					var a := TAU * j / n
					var k: float = lerpf(wob[j], 1.0, clampf(q[0], 0, 0.8))
					var y: float = q[0] * 230.0 + (s.rng.randf_range(-9, 9) if q[0] > 0.9 else 0.0) - (26.0 if q[0] > 0.9 and j in [5, 6, 7] else 0.0)
					r.append(_v(cos(a) * 210 * q[1] * k, y, sin(a) * 210 * q[1] * k))
				rings.append(r)
				cols.append(Color("3a2f30").lerp(Color("5c4742"), clampf(q[0], 0, 1)) if q[1] > 0.14 else Color("ff5a1e"))
			s.loft(rings.slice(0, 9), cols.slice(0, 9))
			for i in [8, 9]:
				for j in n: s.quad(rings[i][j], rings[i][(j + 1) % n], rings[i + 1][(j + 1) % n], rings[i + 1][j], -(rings[i][j] as Vector3 * Vector3(1, 0, 1)) + Vector3.UP, Color("7a3a28") if i == 8 else Color("c4481c"), Color("c4481c"))
			s.to("glow").paint(Color("ffcf5a"))
			s.fan(rings[10], Vector3.UP, Color("ffc24a"))
			for st in [[6, 9], [7, 6], [13, 7], [17, 8], [1, 6], [22, 7]]:        # lava streams down the gullies
				var jj: int = st[0]
				var last: Vector3 = rings[8][jj]
				var lw := 6.0
				for i in range(7, 7 - int(st[1]), -1):
					if i < 0: break
					var nx: Vector3 = (rings[i][jj] as Vector3) * 1.012 + Vector3.UP * 2.0
					var o := (nx * Vector3(1, 0, 1)).normalized()
					var sd := o.cross(Vector3.UP)
					var nw := 3.5 + 1.1 * (8 - i) * (0.8 if i % 2 else 1.2)
					s.quad(last - sd * lw, last + sd * lw, nx + sd * nw, nx - sd * nw, o + Vector3.UP * 0.5, Color("ffb23a").lerp(Color("d42c0a"), (7 - i) / 7.0), Color("ffb23a").lerp(Color("c4240a"), (8 - i) / 7.0))
					last = nx
					lw = nw
			s.to("solid")
			for i in 9: _crag(s, _dir(i * 0.7) * s.rng.randf_range(190, 235) + Vector3.DOWN * 12, s.rng.randf_range(35, 70), 26, 0.03, 7, 4, Color("2c2425"), Color("574541"), Color("6b5650"), 2.0)
		"broken_moon":
			far = 0.75
			s.speck = 0.025
			var bite := _v(0.72, 0.42, 0.55).normalized()
			var rows := 15
			var segs := 26
			var at := func(i: int, j: int) -> Array:
				var th := PI * i / rows
				var a := TAU * j / segs
				var v := Vector3(sin(th) * cos(a), cos(th), sin(th) * sin(a))
				var cut := v.dot(bite)
				var depth := smoothstep(0.62, 0.7, cut)
				var jag := 0.09 * sin(j * 5.3 + i * 3.1) + 0.06 * sin(j * 2.1 - i * 4.7)
				var col := Color("d9d6ea").lerp(Color("a7a2c4"), 0.5 + 0.5 * sin(v.x * 7 + 1.5 * sin(v.y * 6)) * cos(v.z * 5))
				if v.distance_to(_v(-0.4, 0.3, 0.86).normalized()) < 0.27 or v.distance_to(_v(0.15, -0.5, 0.85).normalized()) < 0.2 or v.distance_to(_v(-0.7, -0.3, 0.6).normalized()) < 0.16: col = Color("8f8ab0")
				return [v * 90.0 * (1.0 - depth * (0.42 + jag)), col.lerp(Color("6a5aa8"), depth)]
			for i in rows:
				for j in segs:
					var a: Array = at.call(i, j)
					var b: Array = at.call(i, (j + 1) % segs)
					var c: Array = at.call(i + 1, (j + 1) % segs)
					var d: Array = at.call(i + 1, j)
					s.tri(a[0], b[0], c[0], a[0] + c[0], a[1], b[1], c[1])
					s.tri(a[0], c[0], d[0], a[0] + c[0], a[1], c[1], d[1])
			for i in 17:
				var d := (bite + Vector3(s.rng.randf_range(-0.5, 0.5), s.rng.randf_range(-0.5, 0.5), s.rng.randf_range(-0.5, 0.5))).normalized()
				var r := s.rng.randf_range(76, 135)
				var w := s.rng.randf_range(3, 13) * (1.3 - (r - 76) / 80.0)
				s.paint(Color("8f86c0"), Color("dcd8ee"))
				s.lump(d * r, Vector3(w, w * s.rng.randf_range(0.6, 1.2), w * s.rng.randf_range(0.5, 1.0)), 4, 6, 0.35, 1.0)
			s.to("glow").paint(Color("a98cff"))
			for i in 9:
				var d := (bite + Vector3(s.rng.randf_range(-0.4, 0.4), s.rng.randf_range(-0.4, 0.4), s.rng.randf_range(-0.4, 0.4))).normalized()
				s.shard(d * 48, d, s.rng.randf_range(10, 22), 3.0, 5)
		"sky_islands":
			for q in [[0, 60, 0, 48, 1], [-92, 95, -30, 27, 0], [84, 36, 26, 32, 2], [40, 118, -48, 19, 0]]:
				var c := _v(q[0], q[1], q[2])
				var w: float = q[3]
				var n := 15
				var wob: Array = []
				for j in n: wob.append(s.rng.randf_range(0.78, 1.18))
				var rings: Array = []
				var cols := [Color("4a4252"), Color("5a5060"), Color("6e6270"), Color("7d7078"), Color("6a5a48"), Color("5f8a3e"), Color("83ad50")]
				for b in [[-1.35, 0.03], [-0.95, 0.24], [-0.55, 0.52], [-0.2, 0.86], [-0.04, 1.0], [0.04, 1.0], [0.1, 0.72]]:
					var r: Array = []
					for j in n:
						var a := TAU * j / n
						var k: float = wob[j] * (s.rng.randf_range(0.8, 1.2) if b[0] < -0.3 else 1.0)
						r.append(c + _v(cos(a) * w * b[1] * k + (0.12 * w * b[0]), b[0] * w * (s.rng.randf_range(0.85, 1.15) if b[0] < -0.3 else 1.0), sin(a) * w * b[1] * k * 0.85))
					rings.append(r)
				s.loft(rings, cols, false, true)
				for i in 3: _hang(s, c + _dir(i * 2.2) * w * 0.45 + Vector3.DOWN * w * 0.45, w * s.rng.randf_range(0.35, 0.6), w * 0.13)
				s.paint(Color("3f6b34"), Color("8bb457"))
				for i in 5: s.lump(c + _dir(i * 1.3 + 0.4) * w * 0.55 + Vector3.UP * w * 0.13, Vector3(0.16, 0.14, 0.16) * w, 3, 7, 0.2, 0.6)
				if q[4] == 1:
					for i in 7:
						var a := TAU * i / 7.0
						s.paint(Color("c9c3b4"), Color("efe9da"))
						var h := 17.0 if i % 3 else 9.0
						s.lathe([[0, 2.1], [1.2, 1.5], [h - 1.5, 1.3], [h - 0.8, 2.0], [h, 2.0]], 7, Transform3D(Basis(), c + _dir(a) * 14 + Vector3.UP * w * 0.09))
					s.paint(Color("d8d2c2"), Color("f4efe2"))
					s.lathe([[0, 17], [1.2, 16.5], [1.2, 14.5], [2.4, 14]], 14, Transform3D(Basis(), c + Vector3.UP * w * 0.085))
					_roof(s, c + Vector3.UP * w * 0.09, 4.6, 13, 20, Color("e4decf"), Color("3f8a94"), true, 8)
				elif q[4] == 2:
					s.paint(Color("b9b3a4"), Color("e4decf"))
					for sd in [-1.0, 1.0]: s.lathe([[0, 2.4], [1.5, 1.8], [15, 1.6], [16, 2.3]], 6, Transform3D(Basis(), c + _v(sd * 8, w * 0.09, 0)))
					s.plate([Vector2(-10, 0), Vector2(3, 0), Vector2(4.5, 1.6), Vector2(2, 3), Vector2(-10, 3.4)], Transform3D(Basis(), c + _v(0, w * 0.09 + 16, 0)), 3.4)
				if q[4] > 0:          # the waterfall, thinning into mist
					var o := _dir(1.1)
					var sd := o.cross(Vector3.UP)
					var p := c + o * w * 1.0 * Vector3(1, 0, 0.85) + Vector3.UP * w * 0.05
					s.to("glow")
					var last := [p - o * 5, 3.6, Color("bfe6f2")]
					for i in 7:
						var u := (i + 1) / 7.0
						var np := p + o * (2.5 + 2.0 * u) + Vector3.DOWN * u * u * w * 2.1
						var nw := 3.6 + 3.5 * u
						var nc := Color("d8f4fb").lerp(Color("9fc4d8"), u)
						s.quad(last[0] - sd * last[1], last[0] + sd * last[1], np + sd * nw, np - sd * nw, o, last[2], nc)
						last = [np, nw, nc]
					s.to("solid")
		_:
			push_warning("WProps: no landmark called " + kind)
			return prop("cairn")
	var m := _finish(s, 1.0, 1.35 if kind != "sky_islands" else 0.85, far)
	m.set_meta("tris", s.tris)
	return m

static func _hang(s: Shape, at: Vector3, l: float, w: float) -> void:
	s.paint(Color("6e6270"), Color("3f3846"))
	s.shard(at, Vector3.DOWN, l, w, 5, 0.4)

static func _ship(s: Shape, t: Transform3D) -> void:
	var rings: Array = []
	var cols: Array = []
	for i in 9:
		var u := i / 8.0
		var b := sin(PI * clampf(0.16 + u * 0.8, 0, 1))
		var sheer := 5.0 + 5.5 * pow(absf(u * 2 - 0.9), 2.4)
		var r: Array = []
		for j in 9:
			var a := lerpf(-1.0, 1.0, j / 8.0)
			r.append(t * _v(signf(a) * pow(absf(a), 0.6) * 5.4 * pow(b, 0.55), lerpf(-3.0, sheer, pow(absf(a), 1.8)), lerpf(-19, 21, u)))
		rings.append(r)
	for i in 8:
		for j in 9:
			var k := (j + 1) % 9
			var mid := t * _v(0, 3, lerpf(-19, 21, (i + 0.5) / 8.0))
			var out: Vector3 = (rings[i][j] + rings[i + 1][k]) * 0.5 - mid
			if j == 8: out = Vector3.UP
			s.quad(rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j], out, Color("8a6a48") if j == 8 else (Color("d2a24c") if j in [0, 7] else Color("5a3a26")))
	s.paint(Color("6b4a30"), Color("7d5a3c"))
	s.lathe([[5, 4.0], [10.5, 4.3], [11, 3.6]], 6, t * Transform3D(Basis(), _v(0, 0, -15)), 0.6)
	s.tube([t * _v(0, 8, 19), t * _v(0, 14, 31)], [0.6, 0.25], 5)
	for m in [[-10.0, 32.0, 0.8], [1.0, 40.0, 1.0], [12.0, 31.0, 0.78]]:
		s.paint(Color("5a4130"), Color("7a5a40"))
		s.tube([t * _v(0, 3, m[0]), t * _v(0, m[1], m[0])], [0.7, 0.3], 5)
		for k in 3:
			var w: float = lerpf(9.5, 5.5, k / 2.0) * float(m[2])
			var y0: float = 9.0 + k * 9.6 * float(m[2])
			var h: float = 8.4 * float(m[2])
			var last: Array = []
			for i in 4:              # bellied sail
				var u := i / 3.0
				var row: Array = []
				for j in 6:
					var x := lerpf(-1.0, 1.0, j / 5.0)
					row.append(t * _v(x * w * (1.0 + 0.12 * (1.0 - u)), y0 + h * u - 0.8 * (1.0 - x * x) * (1.0 - u) * -1.0, float(m[0]) + 0.8 + 3.0 * sin(PI * clampf(u * 0.8 + 0.12, 0, 1)) * (1.0 - 0.7 * x * x)))
				if i > 0:
					for j in 5: s.quad(last[j], last[j + 1], row[j + 1], row[j], t.basis.z, Color("efe6d0") if (j + k) % 5 != 2 else Color("3f78b0"))
				last = row
		s.paint(Color("c23a34"))
		s.leaf(t * _v(0, m[1], m[0]), t.basis * _v(0.2, 0, 1), 7, 0.9, 0.1, 3, 0, 0.0, 0)

## ------------------------------------------------------------------ castle walls

const TRIM := {"castle": Color("2f62b4"), "frost": Color("5fb4e0"), "basalt": Color("8a2a18"), "iron": Color("c98a2a")}
const ROOF := {"castle": [Color("264f94"), Color("4f86cc")], "frost": [Color("3c4a60"), Color("7088a6")], "basalt": [Color("5a1a12"), Color("b03a20")], "iron": [Color("4a3426"), Color("9a6a44")]}
const LAMP := {"castle": Color("ffcf7a"), "frost": Color("a8ecff"), "basalt": Color("ff7a2a"), "iron": Color("8dffb8")}

## cross-section, once round: [across, up, kind] (kind 0 = stone, 1 = painted trim)
const PROFILE := [[1.95, -3.0, 0], [1.95, 0.0, 0], [1.3, 2.4, 0], [1.1, 6.3, 0], [1.4, 6.55, 1], [1.4, 6.85, 1], [1.12, 7.0, 0], [1.12, 8.05, 0], [0.72, 8.05, 0], [0.72, 7.05, 0], [-0.72, 7.05, 0], [-0.72, 8.05, 0], [-1.12, 8.05, 0], [-1.12, 7.0, 0], [-1.4, 6.85, 0], [-1.4, 6.55, 1], [-1.1, 6.3, 1], [-1.3, 2.4, 0], [-1.95, 0.0, 0], [-1.95, -3.0, 0]]

static func wall(points: PackedVector2Array, height: Callable, style: String) -> MeshInstance3D:
	var s := Shape.new(7)
	s.speck = 0.0
	s.smooth = false
	var closed := points.size() > 2 and points[0].distance_to(points[-1]) < 0.05
	# even steps along the line, corners kept
	var p: Array = []
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var n := maxi(1, int(round(a.distance_to(b) / 3.4)))
		for k in n: p.append(a.lerp(b, float(k) / n))
	if not closed: p.append(points[-1])
	var cnt := p.size()
	var y: Array = []
	for q in p: y.append(float(height.call(q.x, q.y)))
	for pass_i in 2:               # the walkway eases over bumps
		var y2 := y.duplicate()
		for i in cnt:
			var l: int = (i - 1 + cnt) % cnt if closed else maxi(i - 1, 0)
			var r: int = (i + 1) % cnt if closed else mini(i + 1, cnt - 1)
			y2[i] = (y[l] + y[i] * 2.0 + y[r]) * 0.25
		y = y2
	var nr: Array = []
	for i in cnt:
		var l: Vector2 = p[(i - 1 + cnt) % cnt] if closed or i > 0 else p[0]
		var r: Vector2 = p[(i + 1) % cnt] if closed or i < cnt - 1 else p[cnt - 1]
		var d0: Vector2 = (p[i] - l).normalized() if p[i].distance_to(l) > 0.01 else (r - p[i]).normalized()
		var d1: Vector2 = (r - p[i]).normalized() if p[i].distance_to(r) > 0.01 else d0
		var o := (d0.orthogonal() + d1.orthogonal()).normalized()
		nr.append(o / maxf(0.55, o.dot(d1.orthogonal())))
	var at := func(i: int, k: Array) -> Vector3: return _v(p[i].x + nr[i].x * float(k[0]), y[i] + float(k[1]), p[i].y + nr[i].y * float(k[0]))
	var seg := cnt if closed else cnt - 1
	var u := 0.0
	var trim: Color = TRIM[style]
	var mer := 0.0
	for i in seg:
		var j := (i + 1) % cnt
		var l: float = p[i].distance_to(p[j])
		var mid := _v((p[i].x + p[j].x) * 0.5, (y[i] + y[j]) * 0.5, (p[i].y + p[j].y) * 0.5)
		var side3 := _v(nr[i].x, 0, nr[i].y)
		for k in PROFILE.size() - 1:
			var a: Array = PROFILE[k]
			var b: Array = PROFILE[k + 1]
			var pa: Vector3 = at.call(i, a)
			var pb: Vector3 = at.call(i, b)
			var pc: Vector3 = at.call(j, b)
			var pd: Vector3 = at.call(j, a)
			var e := Vector2(b[0] - a[0], b[1] - a[1])
			var out := side3 * e.y + Vector3.UP * -e.x       # outward of this strip
			s.u2 = 1.0 if (a[2] == 1 and b[2] == 1) else 0.0
			var c := trim if s.u2 > 0.5 else Color.WHITE
			var va := float(a[1]) if absf(e.y) > 0.3 else float(a[0]) + 7.0
			var vb := float(b[1]) if absf(e.y) > 0.3 else float(b[0]) + 7.0
			s.tri(pa, pb, pc, out, c, c, c, Vector2(u, va), Vector2(u, vb), Vector2(u + l, vb))
			s.tri(pa, pc, pd, out, c, c, c, Vector2(u, va), Vector2(u + l, vb), Vector2(u + l, va))
		# merlons, slits
		var dir := _v(p[j].x - p[i].x, y[j] - y[i], p[j].y - p[i].y) / maxf(l, 0.01)
		var nn := _v(dir.z, 0, -dir.x).normalized()
		if nn.dot(side3) < 0.0: nn = -nn
		while mer < l:
			var f := mer / l
			var b := _v(lerpf(p[i].x, p[j].x, f), lerpf(y[i], y[j], f), lerpf(p[i].y, p[j].y, f))
			for sd in [-1.0, 1.0]:
				var c: Vector3 = b + nn * 0.92 * sd + Vector3.UP * 8.0
				s.u2 = 0.0
				_merlon(s, c, dir, nn, u + mer)
			mer += 2.25
		mer -= l
		if i % 2 == 0:
			s.u2 = 1.0
			for sd in [-1.0, 1.0]:
				var c: Vector3 = mid + nn * sd * 1.235 + Vector3.UP * 4.1
				var ink := Color("15120f") if style != "basalt" else Color("ff6a22")
				if style == "basalt": s.u2 = 2.0
				var o: Vector3 = nn * sd
				var lean: Vector3 = nn * sd * -0.05
				s.quad(c - dir * 0.1 - Vector3.UP * 0.8 - lean, c + dir * 0.1 - Vector3.UP * 0.8 - lean, c + dir * 0.1 + Vector3.UP * 0.7 + lean, c - dir * 0.1 + Vector3.UP * 0.7 + lean, o, ink)
				s.quad(c - dir * 0.34 - Vector3.UP * 0.12, c + dir * 0.34 - Vector3.UP * 0.12, c + dir * 0.34 + Vector3.UP * 0.08, c - dir * 0.34 + Vector3.UP * 0.08, o, ink)
				s.u2 = 1.0
		u += l
	s.u2 = 0.0
	if not closed:
		for e in [0, cnt - 1]:
			var o2: Vector2 = (p[0] - p[1]).normalized() if e == 0 else (p[cnt - 1] - p[cnt - 2]).normalized()
			var ps := PackedVector2Array()
			for k in PROFILE: ps.append(Vector2(k[0], k[1]))
			var idx := Geometry2D.triangulate_polygon(ps)
			for t in range(0, idx.size(), 3): s.tri(at.call(e, PROFILE[idx[t]]), at.call(e, PROFILE[idx[t + 1]]), at.call(e, PROFILE[idx[t + 2]]), _v(o2.x, 0, o2.y), Color.WHITE, Color.WHITE, Color.WHITE, ps[idx[t]], ps[idx[t + 1]], ps[idx[t + 2]])
	var mi := MeshInstance3D.new()
	mi.mesh = s.done({"solid": _stone(style)})
	mi.mesh.set_meta("tris", s.tris)
	mi.name = "CastleWall"
	return mi

static func _merlon(s: Shape, at: Vector3, d: Vector3, n: Vector3, u: float) -> void:
	var rings: Array = []
	for q in [[0.0, 0.62, 0.21], [0.85, 0.62, 0.21], [0.95, 0.7, 0.28], [1.22, 0.42, 0.05]]:
		var r: Array = []
		for c in [[-1, -1], [1, -1], [1, 1], [-1, 1]]: r.append(at + Vector3.UP * float(q[0]) + d * float(q[1]) * float(c[0]) + n * float(q[2]) * float(c[1]))
		rings.append(r)
	var uv: Array = []
	for q in [8.0, 8.85, 8.95, 9.22]: uv.append([Vector2(u, q), Vector2(u + 1.24, q), Vector2(u + 1.6, q), Vector2(u + 2.84, q), Vector2(u + 3.2, q)])
	s.loft(rings, [Color.WHITE, Color.WHITE, Color(0.94, 0.94, 0.94), Color.WHITE], false, true, uv)

static func tower(h: float, r: float, style: String) -> ArrayMesh:
	var key := "%s_%s_%s" % [h, r, style]
	if _towers.has(key): return _towers[key]
	var s := Shape.new(11)
	s.speck = 0.0
	var n := 16
	var ring := func(q: Array) -> Array:
		var o: Array = []
		for j in n: o.append(_dir(TAU * j / n) * float(q[1]) * r + Vector3.UP * float(q[0]))
		return o
	var uvr := func(v: float) -> Array:
		var o: Array = []
		for j in n + 1: o.append(Vector2(TAU * r * j / n, v))
		return o
	var strip := func(prof: Array, col: Color, kind: float) -> void:
		var rs: Array = []
		var us: Array = []
		var cs: Array = []
		for q in prof:
			rs.append(ring.call(q))
			us.append(uvr.call(q[0]))
			cs.append(col)
		s.u2 = kind
		s.loft(rs, cs, false, false, us)
	s.smooth = true
	strip.call([[-3.0, 1.32], [0.0, 1.3], [2.6, 1.06], [h * 0.5, 1.0]], Color.WHITE, 0.0)
	strip.call([[h * 0.5, 1.0], [h * 0.5, 1.1], [h * 0.5 + 0.35, 1.1], [h * 0.5 + 0.35, 0.99]], TRIM[style], 1.0)
	strip.call([[h * 0.5 + 0.35, 0.99], [h * 0.84, 0.96], [h * 0.93, 1.26], [h, 1.27]], Color.WHITE, 0.0)
	strip.call([[h * 0.925, 1.262], [h * 0.93, 1.34], [h * 0.95, 1.34], [h * 0.955, 1.27]], TRIM[style], 1.0)
	s.smooth = false
	s.u2 = 0.0
	s.fan(ring.call([h, 1.27]), Vector3.UP, Color(0.7, 0.7, 0.7))
	var m := int(TAU * r * 1.2 / 1.9)
	for i in m:
		var a := TAU * i / m
		var o := _dir(a)
		_merlon(s, o * r * 1.17 + Vector3.UP * h, o.cross(Vector3.UP) * minf(1.0, 0.52 * TAU * r * 1.17 / m / 0.62 * 0.62), o, a * r)
	# corbels under the flare
	for i in m:
		var a := TAU * (i + 0.5) / m
		var o := _dir(a)
		var sd := o.cross(Vector3.UP) * 0.16
		var b := o * r * 0.97 + Vector3.UP * h * 0.82
		var t := o * r * 1.3 + Vector3.UP * h * 0.928
		for f in [-1.0, 1.0]: s.tri(b + sd * f, t + sd * f, o * r * 0.98 + Vector3.UP * h * 0.928 + sd * f, sd * f, Color(0.85, 0.85, 0.85), Color(0.85, 0.85, 0.85), Color(0.85, 0.85, 0.85))
		s.quad(b - sd, b + sd, t + sd, t - sd, o - Vector3.UP * 0.4, Color(0.8, 0.8, 0.8))
	# lantern room and the roof, tiled in overlapping rows
	strip.call([[h, 0.86], [h + r * 0.75, 0.84]], Color.WHITE, 0.0)
	s.u2 = 1.0
	var lo: Color = ROOF[style][0]
	var hi: Color = ROOF[style][1]
	var rows := 8
	var rh := r * 2.7
	for i in rows:
		var u0 := float(i) / rows
		var u1 := float(i + 1) / rows
		var w0 := 1.18 * pow(1.0 - u0, 1.16)
		var w1 := 1.18 * pow(1.0 - u1, 1.16)
		var y := h + r * 0.68
		for j in n:
			var a0 := TAU * (j + 0.5 * (i % 2)) / n
			var a1 := a0 + TAU / n
			var am := (a0 + a1) * 0.5
			var c := lo.lerp(hi, fposmod(j * 0.37 + i * 0.23, 1.0) * 0.6 + u0 * 0.3)
			var p0 := _dir(a0) * r * (w0 + 0.05) + Vector3.UP * (y + rh * u0)
			var p1 := _dir(a1) * r * (w0 + 0.05) + Vector3.UP * (y + rh * u0)
			var pm := _dir(am) * r * (w0 + 0.075) + Vector3.UP * (y + rh * (u0 - 0.035))
			var q0 := _dir(a0) * r * w1 + Vector3.UP * (y + rh * u1)
			var q1 := _dir(a1) * r * w1 + Vector3.UP * (y + rh * u1)
			var o := _dir(am, 0.5)
			s.tri(p0, pm, q0, o, c, c.lightened(0.1), c.darkened(0.12))
			s.tri(pm, p1, q1, o, c.lightened(0.1), c, c.darkened(0.12))
			s.tri(pm, q1, q0, o, c.lightened(0.1), c.darkened(0.12), c.darkened(0.12))
	s.paint(Color("b98d3a"), Color("f2d27c"))
	s.lathe([[h + r * 0.66 + rh, r * 0.03], [h + r * 0.72 + rh, r * 0.08], [h + r * 0.8 + rh, r * 0.03], [h + r * 1.15 + rh, 0.0]], 6)
	# windows: tall lights with pointed heads, framed
	for q in [[h * 0.3, 3, 0.0, 1.03], [h * 0.68, 4, 0.5, 0.99], [h + r * 0.14, 6, 0.0, 0.87]]:
		for i in int(q[1]):
			var a := TAU * i / float(q[1]) + float(q[2])
			var o := _dir(a)
			var sd := o.cross(Vector3.UP)
			var wh := 1.7 if q[0] < h else r * 0.42
			var ww := 0.36 if q[0] < h else r * 0.13
			for k in 2:
				var g := 1.35 if k == 0 else 1.0
				var c := o * (r * float(q[3]) + 0.03 + 0.03 * k) + Vector3.UP * (float(q[0]) + wh * 0.4)
				var col: Color = Color(0.32, 0.29, 0.26) if k == 0 else LAMP[style]
				s.u2 = 1.0 if k == 0 else 2.0
				var b := c - Vector3.UP * wh * 0.45 * (1.1 if k == 0 else 1.0)
				s.quad(b - sd * ww * g, b + sd * ww * g, c + sd * ww * g + Vector3.UP * wh * 0.2, c - sd * ww * g + Vector3.UP * wh * 0.2, o, col)
				s.tri(c - sd * ww * g + Vector3.UP * wh * 0.2, c + sd * ww * g + Vector3.UP * wh * 0.2, c + Vector3.UP * wh * 0.55 * (1.12 if k == 0 else 1.0), o, col, col, col)
	var am := s.done({"solid": _stone(style)})
	am.set_meta("tris", s.tris)
	_towers[key] = am
	return am
