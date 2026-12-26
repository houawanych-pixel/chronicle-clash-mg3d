extends RefCounted
## Weapon shapes for the Warriors battles, drawn as outlines and lofted (not boxes). STAND-INS until the owner's own
## weapon models arrive: put a GLB at assets/warriors/arms/<id>.glb (grip at the origin, blade up +Y) and it is used instead.

static func _loft(st: SurfaceTool, rings: Array) -> void:
	for r in rings.size() - 1:
		var a: Array = rings[r]
		var b: Array = rings[r + 1]
		var n := a.size()
		for i in n:
			var j := (i + 1) % n
			for v in [a[i], b[i], a[j], a[j], b[i], b[j]]: st.add_vertex(v)

static func _ring(y: float, w: float, t: float, fuller := 0.0, bend := 0.0) -> Array:
	## a blade's cross-section: two sharp edges, bevels, and a groove (fuller) down the middle
	var f := t * (1.0 - fuller)
	return [Vector3(-w + bend, y, 0), Vector3(-w * 0.42 + bend, y, t), Vector3(bend, y, f), Vector3(w * 0.42 + bend, y, t), Vector3(w + bend, y, 0),
		Vector3(w * 0.42 + bend, y, -t), Vector3(bend, y, -f), Vector3(-w * 0.42 + bend, y, -t)]

static func _round(y: float, r: float, n := 10, z := 1.0) -> Array:
	var o: Array = []
	for i in n: o.append(Vector3(cos(TAU * i / n) * r, y, sin(TAU * i / n) * r * z))
	return o

static func blade_mesh(length: float, w: float, lite := false, broad := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	_blade(st, length, w, lite, broad)
	st.generate_normals()
	return st.commit()

static func _blade(st: SurfaceTool, length: float, w: float, lite: bool, broad: bool) -> void:
	var t := w * 0.2
	var y0 := 0.13
	var prof: Array   # [u along the blade, width, fuller]
	if lite: prof = [[0.0, 1.0, 0.0], [0.8, 0.8, 0.0], [1.0, 0.02, 0.0]]
	elif broad: prof = [[0.0, 0.55, 0.0], [0.05, 0.7, 0.5], [0.12, 1.25, 0.5], [0.17, 0.95, 0.55], [0.4, 0.98, 0.55], [0.7, 1.12, 0.5], [0.82, 1.08, 0.2], [0.93, 0.62, 0.0], [1.0, 0.02, 0.0]]
	else: prof = [[0.0, 0.7, 0.0], [0.04, 1.15, 0.4], [0.1, 0.86, 0.6], [0.35, 0.78, 0.6], [0.62, 0.86, 0.5], [0.8, 0.74, 0.1], [0.92, 0.42, 0.0], [1.0, 0.02, 0.0]]
	var rings: Array = []
	for p in prof: rings.append(_ring(y0 + length * p[0], w * p[1], t * (1.0 - 0.55 * p[0]), p[2]))
	_loft(st, rings)

static func blade_arrays(length: float, w: float, lite := false) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	_blade(st, length, w, lite, false)
	# guard and grip, light
	for bar in [[0.11, 0.17, 0.03, 0.03], [-0.12, 0.022, 0.24, 0.022]]:
		var y: float = bar[0]
		var hw: float = bar[1]
		var a := [Vector3(-hw, y, -bar[3]), Vector3(hw, y, -bar[3]), Vector3(hw, y, bar[3]), Vector3(-hw, y, bar[3])]
		var b := a.map(func(v: Vector3): return v + Vector3(0, bar[2], 0))
		_loft(st, [a, b])
	st.generate_normals()
	st.index()
	return st.commit_to_arrays()

static func _metal(c: Color, rough := 0.28, metallic := 0.85, glow := Color.BLACK, e := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metallic
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if e > 0.0:
		m.emission_enabled = true
		m.emission = glow
		m.emission_energy_multiplier = e
	return m

static func _part(root: Node3D, mesh: Mesh, m: Material, at := Transform3D.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.transform = at
	root.add_child(mi)
	return mi

static func _lathe(prof: Array, n := 12, z := 1.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var rings: Array = []
	for p in prof: rings.append(_round(p[0], p[1], n, z))
	_loft(st, rings)
	st.index()
	st.generate_normals()
	return st.commit()

## A flat outline (x, y) given depth with a bevelled edge.
static func _plate(pts: PackedVector2Array, d: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var c := Vector2.ZERO
	for p in pts: c += p / pts.size()
	var tri := Geometry2D.triangulate_polygon(pts)
	var inner := func(p: Vector2) -> Vector2: return c + (p - c) * 0.9
	for s in [1.0, -1.0]:
		for i in range(0, tri.size(), 3):
			for k in ([0, 1, 2] if s > 0.0 else [0, 2, 1]):
				var q: Vector2 = inner.call(pts[tri[i + k]])
				st.add_vertex(Vector3(q.x, q.y, d * s))
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var ai: Vector2 = inner.call(a)
		var bi: Vector2 = inner.call(b)
		for s in [1.0, -1.0]:
			for v in [Vector3(ai.x, ai.y, d * s), Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0), Vector3(ai.x, ai.y, d * s), Vector3(b.x, b.y, 0), Vector3(bi.x, bi.y, d * s)]: st.add_vertex(v)
	st.generate_normals()
	return st.commit()

## The whole weapon, grip at the origin, pointing up +Y. kind: sword, great, staff, bow, gun
static func make(kind: String, color: Color) -> Node3D:
	var root := Node3D.new()
	var own := "res://assets/warriors/arms/%s.glb" % kind
	if ResourceLoader.exists(own):
		root.add_child((load(own) as PackedScene).instantiate())
		return root
	var steel := _metal(Color(0.80, 0.85, 0.92), 0.2, 0.75, color, 0.12)
	var gold := _metal(Color("c9a24c"), 0.32, 0.85)
	var dark := _metal(Color("2b2430"), 0.75, 0.1)
	var gem := _metal(color.lerp(Color.WHITE, 0.25), 0.1, 0.2, color, 2.2)
	match kind:
		"sword", "great":
			var big := kind == "great"
			var L := 1.55 if big else 1.02
			var w := 0.15 if big else 0.062
			_part(root, blade_mesh(L, w, false, big), steel)
			var k := 1.6 if big else 1.0
			# swept crossguard: wings that rise toward the tips
			var g := PackedVector2Array([Vector2(-0.17, 0.165), Vector2(-0.09, 0.115), Vector2(0, 0.14), Vector2(0.09, 0.115), Vector2(0.17, 0.165), Vector2(0.135, 0.085), Vector2(0.05, 0.065), Vector2(0, 0.05), Vector2(-0.05, 0.065), Vector2(-0.135, 0.085)])
			for i in g.size(): g[i] = Vector2(g[i].x * k, 0.1 + (g[i].y - 0.1) * k)
			_part(root, _plate(g, 0.026 * k), gold)
			_part(root, _lathe([[0.075, 0.0], [0.085, 0.018], [0.1, 0.026], [0.115, 0.018], [0.125, 0.0]], 8), gem, Transform3D(Basis(Vector3.RIGHT, PI / 2).scaled(Vector3.ONE * k), Vector3(0, 0.1, 0.13 * k)))
			var gl := 0.2 if big else 0.1
			_part(root, _lathe([[-gl, 0.016], [-gl * 0.6, 0.021], [0.0, 0.018], [0.05, 0.021], [0.08, 0.02]], 10), dark)
			_part(root, _lathe([[-gl - 0.05, 0.0], [-gl - 0.045, 0.02], [-gl - 0.02, 0.032], [-gl, 0.022], [-gl + 0.01, 0.0]], 10), gold)
		"staff":
			_part(root, _lathe([[-0.85, 0.0], [-0.83, 0.02], [-0.7, 0.013], [0.0, 0.017], [0.55, 0.015], [0.62, 0.03], [0.66, 0.018], [0.7, 0.0]], 10), _metal(Color("e9eef6"), 0.35, 0.5))
			# a crescent holding a crystal
			var cr := PackedVector2Array()
			for i in 15:
				var a := lerpf(-2.35, 2.35, i / 14.0) + PI * 1.5
				cr.append(Vector2(cos(a) * 0.17, 0.88 + sin(a) * 0.2))
			for i in range(14, -1, -1):
				var a := lerpf(-2.35, 2.35, i / 14.0) + PI * 1.5
				cr.append(Vector2(cos(a) * 0.125, 0.905 + sin(a) * 0.16))
			_part(root, _plate(cr, 0.014), gold)
			_part(root, _lathe([[0.78, 0.0], [0.88, 0.055], [0.93, 0.05], [1.05, 0.0]], 6), gem)
		"bow":
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_smooth_group(0)
			var rings: Array = []
			for i in 25:
				var u := i / 12.0 - 1.0
				var y := u * 0.72
				var z := -0.02 + 0.24 * u * u - 0.11 * pow(absf(u), 6.0)   # recurve limbs
				var r := lerpf(0.026, 0.008, absf(u))
				rings.append(_round(y, r, 8, 0.6).map(func(v: Vector3): return v + Vector3(0, 0, z)))
			_loft(st, rings)
			st.index()
			st.generate_normals()
			_part(root, st.commit(), _metal(Color("5b3a22"), 0.5, 0.15))
			_part(root, _lathe([[-0.1, 0.02], [-0.09, 0.032], [0.09, 0.032], [0.1, 0.02]], 10), gold)
			_part(root, _lathe([[-0.71, 0.003], [0.71, 0.003]], 5), gem, Transform3D(Basis(), Vector3(0, 0, 0.11)))
		"gun":
			# a long-barrelled hand cannon: barrel up +Y (the way it points), grip behind
			_part(root, _lathe([[0.02, 0.0], [0.02, 0.04], [0.2, 0.042], [0.24, 0.03], [0.56, 0.026], [0.57, 0.036], [0.63, 0.036], [0.63, 0.016], [0.5, 0.014]], 12), _metal(Color("3a4350"), 0.3, 0.85))
			var gr := PackedVector2Array([Vector2(-0.035, 0.18), Vector2(0.05, 0.2), Vector2(0.055, 0.05), Vector2(0.17, -0.02), Vector2(0.15, -0.08), Vector2(0.03, -0.02), Vector2(-0.035, 0.02)])
			_part(root, _plate(gr, 0.02), dark, Transform3D(Basis(Vector3.UP, -PI / 2), Vector3.ZERO))
			_part(root, _lathe([[0.07, 0.0], [0.08, 0.052], [0.16, 0.052], [0.17, 0.0]], 6), gem)
	return root

## Wings of light for gliding: a swept leading edge and nine long feathers each side, glowing from the root.
static func wings(col: Color) -> Node3D:
	var root := Node3D.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	for sd in [1.0, -1.0]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var edge := func(u: float) -> Vector3: return Vector3(sd * (0.12 + 1.75 * u), 0.10 + 0.42 * sin(u * 2.4) - 0.25 * u * u, 0.05 + 0.1 * u + 0.35 * u * u)
		var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color) -> void:
			for q in [[a, ca], [b, ca], [c, cb], [a, ca], [c, cb], [d, cb]]:
				st.set_color(q[1])
				st.add_vertex(q[0])
		var hot := col.lerp(Color.WHITE, 0.75)
		for i in 14:      # the leading edge, thick at the root
			var u0 := i / 14.0
			var u1 := (i + 1) / 14.0
			var t0 := 0.075 * (1.0 - u0 * 0.8)
			var t1 := 0.075 * (1.0 - u1 * 0.8)
			quad.call(edge.call(u0) + Vector3(0, t0, 0), edge.call(u1) + Vector3(0, t1, 0), edge.call(u1) - Vector3(0, t1, -0.05), edge.call(u0) - Vector3(0, t0, -0.05), Color(hot, 0.98), Color(col.lerp(Color.WHITE, 0.35), 0.95))
		for i in 9:
			var u := 0.1 + i * 0.112
			var at: Vector3 = edge.call(u)
			var dir := Vector3(sd * (0.10 + 0.75 * u), -0.34 - 0.25 * (1.0 - u), 1.0 - 0.35 * u).normalized()
			var l := 0.62 + 0.62 * sin(u * 2.5)
			var side := Vector3(sd, 0.12, -0.2 - 0.5 * u).normalized() * 0.105
			var prof := [[0.0, 0.75], [0.3, 1.0], [0.65, 0.85], [0.88, 0.45], [1.0, 0.0]]
			for k in 4:
				var a: Vector3 = at + dir * l * prof[k][0]
				var b: Vector3 = at + dir * l * prof[k + 1][0]
				var ca := Color(hot.lerp(col, prof[k][0]), lerpf(0.92, 0.3, prof[k][0]))
				var cb := Color(hot.lerp(col, prof[k + 1][0]), lerpf(0.92, 0.3, prof[k + 1][0]))
				quad.call(a - side * prof[k][1], a + side * prof[k][1], b + side * prof[k + 1][1], b - side * prof[k + 1][1], ca, cb)
		var mi := _part(root, st.commit(), m)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root

## The bomb: a banded iron shell with a glowing rune core showing through its waist and a crown on top.
static func bomb() -> Node3D:
	var root := Node3D.new()
	var iron := _metal(Color("38414f"), 0.35, 0.8)
	var gold := _metal(Color("d0a64a"), 0.3, 0.85)
	var core := _metal(Color("bdf2ff"), 0.2, 0.0, Color("39c8ff"), 3.0)
	_part(root, _lathe([[-0.33, 0.0], [-0.32, 0.1], [-0.27, 0.2], [-0.17, 0.29], [-0.075, 0.325], [-0.06, 0.28]], 12), iron)
	_part(root, _lathe([[0.06, 0.28], [0.075, 0.325], [0.17, 0.29], [0.27, 0.2], [0.31, 0.12], [0.32, 0.0]], 12), iron)
	_part(root, _lathe([[-0.08, 0.27], [0.0, 0.292], [0.08, 0.27]], 12), core)
	for y in [-0.085, 0.085]: _part(root, _lathe([[y - 0.022, 0.315], [y - 0.018, 0.345], [y + 0.018, 0.345], [y + 0.022, 0.315]], 12), gold)
	for i in 6:
		var a := TAU * i / 6.0
		_part(root, _plate(PackedVector2Array([Vector2(-0.03, -0.2), Vector2(0.03, -0.2), Vector2(0.045, 0.0), Vector2(0.03, 0.2), Vector2(-0.03, 0.2), Vector2(-0.045, 0.0)]), 0.02), gold, Transform3D(Basis(Vector3.UP, -a + PI / 2), Vector3(cos(a) * 0.318, 0, sin(a) * 0.318)))
	_part(root, _lathe([[0.29, 0.13], [0.33, 0.15], [0.37, 0.09], [0.43, 0.075], [0.47, 0.11], [0.5, 0.0]], 8), gold)
	_part(root, _lathe([[0.46, 0.05], [0.53, 0.06], [0.6, 0.0]], 6), core)
	return root
