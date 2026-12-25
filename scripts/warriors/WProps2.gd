extends RefCounted
## More scenery, for the second set of lands: blossom gardens, jungle ruins, gold fields, ironworks, crystal caves,
## storm cliffs, the grave fen, the cloud heights and the black citadel. Same shaping tools as WProps.
const P := preload("res://scripts/warriors/WProps.gd")
const KINDS := ["sakura", "torii", "stone_lantern", "bamboo", "jungle_tree", "fern", "column", "idol", "wheat", "haystack", "fence", "windmill",
	"pipes", "tank", "gear", "crane", "lamp", "geode", "stalagmite", "stalactite", "bookstack", "hexcols", "rod", "tomb", "mausoleum", "grave_lamp",
	"gold_column", "cypress", "bell", "iron_spikes", "brazier", "beacon"]
const FAR := ["pagoda", "pyramid", "mill_hill", "stacks", "giant_steps", "cathedral", "sun_ring", "black_keep"]

static func _v(x: float, y: float, z: float) -> Vector3: return Vector3(x, y, z)
static func _dir(a: float, up := 0.0) -> Vector3: return Vector3(cos(a), up, sin(a)).normalized()
static var _made := {}
static var _marks := {}

## a square roof whose corners sweep up
static func _eave(s, y: float, r: float, h: float, lift: float, top := 0.18, t := Transform3D.IDENTITY) -> void:
	var rings: Array = []
	for q in [[0.0, 0.97, 0.9], [0.0, 1.0, 1.0], [0.07, 0.98, 1.0], [0.3, 0.68, 0.35], [0.65, 0.38, 0.08], [1.0, top, 0.0]]:
		var ring: Array = []
		for j in 24:
			var a := TAU * j / 24.0 + PI / 4.0
			var k := 1.0 / maxf(absf(cos(a)), absf(sin(a)))
			var corner := pow((k - 1.0) / 0.4142, 2.0)
			ring.append(t * _v(cos(a) * k * r * q[1], y + h * q[0] + lift * corner * q[2], sin(a) * k * r * q[1]))
		rings.append(ring)
	s.loft(rings, s.grade(6), true, true)

static func _hex(s, at: Vector3, r: float, h: float, turn := 0.0) -> void:
	s.lathe([[-1.0, r], [h - r * 0.12, r], [h, r * 0.86]], 6, Transform3D(Basis(Vector3.UP, turn), at))

static func prop(kind: String) -> ArrayMesh:
	if _made.has(kind): return _made[kind]
	var s := P.Shape.new(hash(kind) % 99991)
	var m: ArrayMesh
	match kind:
		"sakura":
			s.paint(Color("4a3436"), Color("7b5a55"))
			for i in 5: s.tube([_dir(i * 1.26) * 0.16 + Vector3.UP * 0.7, _dir(i * 1.26) * 0.6 + Vector3.UP * 0.16, _dir(i * 1.26) * 1.1 + Vector3.DOWN * 0.2], [0.24, 0.16, 0.05], 5, 0, 0, false)
			s.tube([_v(0, 0, 0), _v(0.3, 1.0, 0.1), _v(0.05, 2.0, 0.3), _v(-0.3, 2.9, 0.1)], [0.42, 0.31, 0.27, 0.23], 8, 0.16, 0.2, false)
			var tips: Array = []
			for q in [[_v(-0.3, 2.8, 0.1), _v(-0.9, 0.9, 0.2)], [_v(0.0, 2.2, 0.28), _v(1.0, 0.75, 0.2)], [_v(-0.28, 2.85, 0.1), _v(0.2, 1, -0.9)], [_v(-0.1, 2.5, 0.2), _v(-0.2, 0.9, 1)]]: tips += P._branch(s, q[0], q[1], 2.1, 0.17, 1, 0.3, 5)
			s.speck = 0.09
			for i in tips.size():
				s.paint(Color(0.86, 0.42, 0.56, 0.95), Color(1.0, 0.82, 0.88, 0.88))
				var r: float = s.rng.randf_range(0.95, 1.35)
				s.lump(tips[i], Vector3(r, r * 0.6, r), 5, 9, 0.2, 0.55)
				s.lump((tips[i] as Vector3) + _dir(i * 2.4) * r * 0.8 + Vector3.DOWN * 0.2, Vector3(r, r * 0.55, r) * 0.6, 4, 7, 0.2, 0.55)
			s.paint(Color("ffc6d8"), Color("ffe6ee"))
			for i in 16: s.leaf(_dir(i * 2.4) * s.rng.randf_range(0.8, 3.2) + Vector3.UP * 0.05, _dir(i * 1.7, 0.1), 0.2, 0.06, 0.1, 2)
		"torii":
			s.paint(Color("8f2a20"), Color("d8452e"))
			for sd in [-1.0, 1.0]:
				s.tube([_v(sd * 2.35, -0.2, 0), _v(sd * 2.2, 2.5, 0), _v(sd * 2.08, 5.1, 0)], [0.29, 0.26, 0.23], 10)
				s.paint(Color("2a2628"), Color("4b4548"))
				s.lathe([[-0.2, 0.5], [0.35, 0.46], [0.5, 0.36]], 10, Transform3D(Basis(), _v(sd * 2.34, 0, 0)))
				s.paint(Color("8f2a20"), Color("d8452e"))
			s.plate([Vector2(-3.0, 3.86), Vector2(3.0, 3.86), Vector2(3.0, 4.24), Vector2(-3.0, 4.24)], Transform3D.IDENTITY, 0.24, 0.95)
			s.plate([Vector2(-3.5, 5.28), Vector2(-1.8, 5.02), Vector2(0, 4.95), Vector2(1.8, 5.02), Vector2(3.5, 5.28), Vector2(3.55, 5.6), Vector2(1.8, 5.34), Vector2(0, 5.27), Vector2(-1.8, 5.34), Vector2(-3.55, 5.6)], Transform3D.IDENTITY, 0.46, 0.96)
			s.paint(Color("26242a"), Color("4a4854"))
			s.plate([Vector2(-3.75, 5.62), Vector2(-1.9, 5.34), Vector2(0, 5.26), Vector2(1.9, 5.34), Vector2(3.75, 5.62), Vector2(3.85, 5.86), Vector2(1.9, 5.56), Vector2(0, 5.48), Vector2(-1.9, 5.56), Vector2(-3.85, 5.86)], Transform3D.IDENTITY, 0.72, 0.96)
			s.plate([Vector2(-0.42, 4.2), Vector2(0.42, 4.2), Vector2(0.46, 5.05), Vector2(-0.46, 5.05)], Transform3D(Basis(), _v(0, 0, 0.2)), 0.12)
			s.paint(Color("e4b64e"), Color("f7dd90"))
			s.plate([Vector2(0, 4.32), Vector2(0.2, 4.62), Vector2(0, 4.94), Vector2(-0.2, 4.62)], Transform3D(Basis(), _v(0, 0, 0.29)), 0.05)
			s.paint(Color("d9c08a"), Color("f0dcab"))
			s.tube([_v(-2.1, 3.7, 0.18), _v(-1.0, 3.35, 0.2), _v(0, 3.25, 0.2), _v(1.0, 3.35, 0.2), _v(2.1, 3.7, 0.18)], [0.06, 0.11, 0.14, 0.11, 0.06], 7, 0.2, 0.6)
			s.paint(Color(0.98, 0.96, 0.9, 0.85))
			for x in [-1.4, -0.5, 0.5, 1.4]: s.plate([Vector2(-0.1, 0), Vector2(0.1, 0), Vector2(0.18, -0.3), Vector2(0.02, -0.34), Vector2(0.12, -0.66), Vector2(-0.12, -0.6), Vector2(-0.02, -0.3), Vector2(-0.16, -0.26)], Transform3D(Basis(), _v(x, 3.28 + 0.08 * absf(x), 0.24)), 0.02)
		"stone_lantern":
			s.paint(Color("6d6f6a"), Color("a7a99f"))
			s.lathe([[-0.2, 0.62], [0.16, 0.6], [0.24, 0.42], [0.34, 0.2], [0.8, 0.16], [1.2, 0.18], [1.3, 0.4], [1.44, 0.5], [1.52, 0.46]], 6)
			for i in 6: s.tube([_dir(TAU * (i + 0.5) / 6.0) * 0.36 + Vector3.UP * 1.5, _dir(TAU * (i + 0.5) / 6.0) * 0.34 + Vector3.UP * 2.02], [0.055, 0.055], 4)
			s.lathe([[1.98, 0.44], [2.02, 0.78], [2.1, 0.74], [2.28, 0.42], [2.46, 0.16], [2.52, 0.1], [2.62, 0.15], [2.78, 0.0]], 6)
			s.paint(Color("5b7a45"), Color("86a55c"))
			for i in 4: s.lump(_dir(i * 1.9) * 0.5 + Vector3.UP * 0.16, Vector3(0.16, 0.06, 0.14), 2, 6, 0.2, 1.0)
			s.to("glow").paint(Color("ffcf7a"), Color("fff0c0"))
			s.lathe([[1.52, 0.2], [1.76, 0.26], [2.0, 0.18]], 6)
		"bamboo":
			for i in 11:
				var at := _dir(i * 2.4) * (0.2 + 0.12 * i)
				var h: float = s.rng.randf_range(4.6, 7.6)
				var lean := _dir(i * 2.4) * 0.09 * h
				s.paint(Color("4f7f35"), Color("9fc25a"))
				var pts: Array = []
				var rad: Array = []
				for k in 13:
					var u := k / 12.0
					pts.append(at + lean * u * u + Vector3.UP * h * u)
					rad.append(0.085 * (1.0 - 0.6 * u) * (1.25 if k % 2 else 1.0))
				s.tube(pts, rad, 5)
				s.paint(Color(0.32, 0.55, 0.22, 1), Color(0.68, 0.83, 0.38, 1))
				for k in 7: s.leaf(pts[6 + k % 7], _dir(k * 2.1 + i, 0.25), 0.95, 0.11, 0.7, 3, 0, 0.5)
		"jungle_tree":
			s.paint(Color("4b3d2c"), Color("8a7452"))
			for i in 7:
				var a := TAU * i / 7.0
				var t := Transform3D(Basis(Vector3.UP, -a), Vector3.ZERO)
				s.plate([Vector2(0.2, -0.2), Vector2(1.9, -0.2), Vector2(1.1, 0.35), Vector2(0.62, 1.1), Vector2(0.42, 2.4), Vector2(0.2, 2.6)], t, 0.2, 0.92)
			s.tube([_v(0, -0.2, 0), _v(0.1, 2.0, 0), _v(-0.1, 4.6, 0.15), _v(0.12, 7.0, 0)], [0.6, 0.46, 0.4, 0.34], 10, 0.14, 0.1, false)
			var tips: Array = []
			for q in [_v(-1, 0.6, 0.2), _v(1, 0.55, 0.4), _v(0.1, 0.7, -1), _v(0.2, 1.2, 0.8)]: tips += P._branch(s, _v(0.1, 6.7, 0), q, 2.6, 0.2, 1, 0.3, 5)
			for i in tips.size():
				s.paint(Color(0.10, 0.30, 0.13, 0.97), Color(0.38, 0.62, 0.22, 0.93))
				s.lump(tips[i], Vector3(1.8, 0.8, 1.8) * s.rng.randf_range(0.8, 1.15), 5, 9, 0.22, 0.5)
				s.paint(Color("3d6a2e"), Color("7ba344"))
				if i % 2 == 0: s.leaf((tips[i] as Vector3) + Vector3.DOWN * 0.3, Vector3.DOWN + _dir(i) * 0.05, s.rng.randf_range(2.4, 4.6), 0.11, 0, 5, 0.4, 0.6, 0)
		"fern":
			for i in 13:
				s.paint(Color("2b5a26"), Color("86b545"))
				s.leaf(Vector3.UP * 0.05, _dir(i * 2.4, 0.9 if i % 2 else 0.4), s.rng.randf_range(1.0, 1.7), 0.24, 0.95, 7, 0.55, 0.35)
			for i in 3:
				s.paint(Color("7a2448"), Color("ff8a5c"))
				for k in 5: s.leaf(_dir(i * 2.1) * 0.3 + Vector3.UP * 0.9, _dir(k * 1.26, 0.7), 0.32, 0.1, 0.4, 3)
				s.paint(Color("3d6a2e"))
				s.tube([Vector3.ZERO, _dir(i * 2.1) * 0.3 + Vector3.UP * 0.9], [0.03, 0.02], 4)
		"column", "gold_column":
			var gold := kind == "gold_column"
			s.paint(Color("d9cdb0") if gold else Color("6f7565"), Color("fff6dd") if gold else Color("b3b49c"))
			s.lathe([[-0.3, 0.95], [0.2, 0.95], [0.3, 0.82], [0.46, 0.8], [0.56, 0.66]], 8, Transform3D.IDENTITY, 0.8)
			var h := 5.4 if gold else 3.9
			var rings: Array = []
			for i in 8:
				var ring: Array = []
				for j in 24:
					var a := TAU * j / 24.0
					var up := 0.5 + (h - 0.5) * i / 7.0
					if i == 7 and not gold: up += sin(a + 0.6) * 0.55 + s.rng.randf_range(-0.12, 0.12)
					var r := (0.6 - 0.09 * i / 7.0) * (1.0 if j % 2 else 0.9)
					ring.append(_v(cos(a) * r, up, sin(a) * r))
				rings.append(ring)
			s.loft(rings, s.grade(8), false, true)
			if gold:
				s.paint(Color("b5832e"), Color("ffdf8a"))
				s.lathe([[0.54, 0.7], [0.66, 0.74], [0.78, 0.66]], 14)
				s.lathe([[5.2, 0.56], [5.35, 0.68], [5.6, 0.84], [5.72, 0.96], [5.95, 0.96], [6.02, 0.86]], 8, Transform3D.IDENTITY, 0.75)
				for i in 8: s.leaf(_dir(TAU * i / 8.0) * 0.52 + Vector3.UP * 5.0, _dir(TAU * i / 8.0, 1.6), 0.7, 0.17, 0.6, 4)
			else:
				for i in 2: s.lathe([[0, 0.55], [0.5, 0.57], [1.1, 0.54]], 16, Transform3D(Basis(Vector3.BACK, 1.5) * Basis(Vector3.UP, 0.4), _v(1.6 + i * 1.3, 0.42, 0.7 - i * 0.5)))
				s.paint(Color("3f6a34"), Color("7aa04c"))
				for i in 8: s.leaf(_dir(i * 1.2) * 0.58 + Vector3.UP * s.rng.randf_range(2.6, 3.9), Vector3.DOWN + _dir(i * 1.2) * 0.12, s.rng.randf_range(0.9, 2.3), 0.13, 0, 4, 0.35, 0.3, 0)
				for i in 5: s.lump(_dir(i * 1.4) * 0.8 + Vector3.UP * 0.1, Vector3(0.3, 0.12, 0.26), 2, 6, 0.25, 1)
		"idol":
			s.paint(Color("5e6a58"), Color("a5ab8d"))
			s.lathe([[-0.3, 1.5], [0.35, 1.45], [0.45, 1.25], [0.95, 1.15], [1.05, 1.0]], 8, Transform3D.IDENTITY, 0.9)
			s.lathe([[1.0, 0.92], [1.6, 1.12], [2.6, 1.08], [3.4, 0.98], [3.6, 1.12], [3.9, 1.14], [4.0, 0.9], [4.35, 0.82], [4.6, 0.5]], 10, Transform3D.IDENTITY, 0.72)
			var t := Transform3D(Basis(), _v(0, 0, 0.98))
			s.plate([Vector2(-0.95, 3.0), Vector2(0, 2.84), Vector2(0.95, 3.0), Vector2(0.9, 3.36), Vector2(0, 3.2), Vector2(-0.9, 3.36)], t, 0.5)
			s.plate([Vector2(-0.22, 2.05), Vector2(0.22, 2.05), Vector2(0.14, 2.95), Vector2(-0.14, 2.95)], t, 0.62)
			s.plate([Vector2(-0.6, 1.42), Vector2(0.6, 1.42), Vector2(0.68, 1.74), Vector2(-0.68, 1.74)], t, 0.42)
			for sd in [-1.0, 1.0]: s.plate([Vector2(-0.35, 1.7), Vector2(0.35, 1.7), Vector2(0.3, 3.1), Vector2(-0.3, 3.1)], Transform3D(Basis(Vector3.UP, PI / 2), _v(sd * 1.12, 0, 0)), 0.36)
			s.paint(Color("3f6a34"), Color("7aa04c"))
			for i in 9: s.leaf(_dir(i * 0.7) * 0.95 + Vector3.UP * 4.1, Vector3.DOWN + _dir(i * 0.7) * 0.3, s.rng.randf_range(0.8, 2.2), 0.14, 0, 4, 0.35, 0.3, 0)
			s.to("glow").paint(Color("7dffc0"))
			for sd in [-1.0, 1.0]: s.plate([Vector2(-0.22, 2.56), Vector2(0.2, 2.5), Vector2(0.24, 2.72), Vector2(-0.2, 2.82)], Transform3D(Basis(), _v(sd * 0.48, 0, 1.06)), 0.1)
		"wheat":
			for i in 22:
				var at := _dir(i * 2.4) * 0.17 * sqrt(i)
				var h: float = s.rng.randf_range(0.8, 1.15)
				var d := _dir(i * 2.4) * 0.16
				s.paint(Color(0.55, 0.42, 0.14, 1), Color(0.92, 0.75, 0.34, 1))
				s.leaf(at, d + Vector3.UP, h, 0.03, 0.02, 2, 0, 0.35, 0)
				s.paint(Color(0.80, 0.58, 0.20, 0.7), Color(1.0, 0.86, 0.48, 0.65))
				s.lump(at + (d + Vector3.UP).normalized() * h, Vector3(0.05, 0.15, 0.05), 3, 4, 0.1, 1)
		"haystack":
			s.paint(Color("a07a30"), Color("f0cf74"))
			s.lathe([[-0.1, 1.25], [0.5, 1.38], [1.2, 1.2], [1.8, 0.8], [2.25, 0.3], [2.4, 0.0]], 14)
			for i in 60:
				var u: float = s.rng.randf()
				s.paint(Color("b98f3c").darkened(s.rng.randf() * 0.2), Color("ffe49a"))
				s.leaf(_dir(i * 2.4) * lerpf(1.3, 0.35, u) + Vector3.UP * lerpf(0.5, 2.1, u), _dir(i * 2.4) * 0.5 + Vector3.DOWN, 0.55, 0.05, 0, 2, 0, 0.1, 0)
			s.paint(Color("6a4b2e"), Color("8d6843"))
			s.tube([_v(0, 1.9, 0), _v(0.02, 2.95, 0)], [0.05, 0.04], 5)
		"fence":
			s.paint(Color("5c4730"), Color("9a7e58"))
			for i in 3:
				var x := -1.9 + i * 1.9
				s.tube([_v(x, -0.3, 0), _v(x + s.rng.randf_range(-0.06, 0.06), 1.22, 0)], [0.11, 0.09], 6)
			for y in [0.45, 0.92]: s.tube([_v(-2.3, y + 0.05, 0.1), _v(-0.8, y - 0.03, 0.12), _v(0.9, y + 0.03, 0.1), _v(2.3, y - 0.04, 0.12)], [0.06, 0.07, 0.065, 0.055], 5)
		"windmill":
			s.paint(Color("b7ab95"), Color("f0e8d6"))
			s.lathe([[-0.8, 3.3], [0.4, 3.2], [0.6, 3.0], [8.4, 2.05], [8.6, 2.4], [8.9, 2.4]], 10)
			s.paint(Color("7a3a28"), Color("b8603c"))
			s.lathe([[8.8, 2.75], [9.4, 2.3], [10.6, 1.2], [11.5, 0.0]], 10)
			s.paint(Color("4b3626"), Color("6f523a"))
			s.plate([Vector2(-0.6, 0.3), Vector2(0.6, 0.3), Vector2(0.6, 1.9), Vector2(0, 2.4), Vector2(-0.6, 1.9)], Transform3D(Basis(), _v(0, 0, 3.02)), 0.2)
			s.tube([_v(0, 9.3, 0), _v(0, 9.4, 3.3)], [0.26, 0.2], 7)
			for i in 4:
				var t := Transform3D(Basis(Vector3.BACK, i * PI / 2 + 0.35), _v(0, 9.4, 3.2))
				s.paint(Color("4b3626"), Color("7d5f42"))
				s.tube([t * _v(0, 0, 0), t * _v(0, 6.6, 0)], [0.13, 0.07], 5)
				for k in 5: s.tube([t * _v(0, 1.6 + k * 1.15, 0), t * _v(1.35, 1.6 + k * 1.15, 0)], [0.05, 0.04], 4)
				s.paint(Color("d8cbb0"), Color("fff6e2"))
				s.plate([Vector2(0.12, 1.4), Vector2(1.4, 1.5), Vector2(1.32, 6.4), Vector2(0.1, 6.4)], t * Transform3D(Basis(Vector3.UP, 0.18), Vector3.ZERO), 0.05, 0.96)
			s.to("glow").paint(Color("ffd890"))
			for q in [[0.6, 4.4], [-0.5, 6.4]]: s.plate([Vector2(-0.24, 0), Vector2(0.24, 0), Vector2(0.24, 0.6), Vector2(0, 0.8), Vector2(-0.24, 0.6)], Transform3D(Basis(Vector3.RIGHT, -0.12), _v(q[0], q[1], 2.62 - (q[1] - 4.4) * 0.13)), 0.1)
		"pipes":
			for q in [[0.0, 0.42, Color("5f4a3c"), Color("b07a4e")], [0.95, 0.28, Color("3f4a52"), Color("7d8c96")], [-0.8, 0.22, Color("4a5a3e"), Color("8aa06a")]]:
				var x: float = q[0]
				var r: float = q[1]
				s.paint(q[2], q[3])
				var h := 1.9 + r * 2.2
				s.tube([_v(x, -0.3, 1.8), _v(x, h - 0.5, 1.8), _v(x, h - 0.12, 1.62), _v(x, h, 1.2), _v(x, h, -1.2), _v(x, h - 0.12, -1.62), _v(x, h - 0.5, -1.8), _v(x, -0.3, -1.8)], [r, r, r, r, r, r, r, r], 10)
				s.paint((q[2] as Color).darkened(0.2), q[3])
				for z in [-0.8, 0.0, 0.8]: s.lathe([[-0.09, r * 1.0], [-0.08, r * 1.32], [0.08, r * 1.32], [0.09, r * 1.0]], 10, Transform3D(Basis(Vector3.RIGHT, PI / 2), _v(x, h, z)))
				for z in [-1.8, 1.8]: s.lathe([[0.05, r * 1.4], [0.2, r * 1.4], [0.22, r]], 10, Transform3D(Basis(), _v(x, 0, z)))
			s.paint(Color("8a2f22"), Color("d85a3a"))
			var w := Transform3D(Basis(Vector3.RIGHT, PI / 2), _v(0, 1.5, 2.36))
			var ring: Array = []
			for i in 13: ring.append(w * (_dir(TAU * i / 12.0) * 0.4))
			s.tube(ring, ring.map(func(_x): return 0.05), 5)
			for i in 3: s.tube([w * (_dir(i * PI / 3) * 0.38), w * (_dir(i * PI / 3 + PI) * 0.38)], [0.035, 0.035], 4)
			s.tube([_v(0, 1.5, 2.1), _v(0, 1.5, 2.4)], [0.08, 0.08], 6)
		"tank":
			s.paint(Color("454f57"), Color("8d9aa3"))
			s.lathe([[-0.3, 1.75], [0.3, 1.75], [0.32, 1.6], [0.7, 1.55], [0.72, 1.64], [0.86, 1.64], [0.88, 1.55], [2.2, 1.55], [2.22, 1.64], [2.36, 1.64], [2.38, 1.55], [3.7, 1.55], [3.72, 1.64], [3.86, 1.64], [3.88, 1.52], [4.4, 1.2], [4.7, 0.6], [4.8, 0.5], [5.3, 0.46], [5.32, 0.6], [5.44, 0.6], [5.46, 0.0]], 16)
			s.paint(Color("b8892e"), Color("f0c052"))
			for i in 2: s.plate([Vector2(-0.8, 1.25 + i * 0.32), Vector2(-0.5, 1.25 + i * 0.32), Vector2(-0.2, 1.5 + i * 0.32), Vector2(-0.5, 1.5 + i * 0.32)], Transform3D(Basis(Vector3.UP, 0.1), _v(0, 0, 1.52)), 0.1)
			s.paint(Color("2e363c"), Color("56626a"))
			for i in 9: s.tube([_v(-0.3, 0.4 + i * 0.42, -1.72), _v(0.3, 0.4 + i * 0.42, -1.72)], [0.03, 0.03], 4)
			for sd in [-0.32, 0.32]: s.tube([_v(sd, 0, -1.74), _v(sd, 4.1, -1.7)], [0.04, 0.04], 4)
			s.to("glow").paint(Color("6dff9a"), Color("d8ffb0"))
			s.plate([Vector2(0.32, 1.1), Vector2(0.62, 1.1), Vector2(0.62, 3.4), Vector2(0.32, 3.4)], Transform3D(Basis(Vector3.UP, 0.28), _v(0, 0, 1.56)), 0.12)
		"gear":
			s.paint(Color("5a4632"), Color("b48a55"))
			var o: Array = []
			for i in 56:
				var a := TAU * i / 56.0
				var r := 2.1 if (i % 4) in [0, 1] else 1.72
				o.append(Vector2(cos(a) * r, sin(a) * r))
			var t := Transform3D(Basis(Vector3.RIGHT, -0.28) * Basis(Vector3.BACK, 0.05), _v(0, 1.1, 0))
			s.plate(o, t, 0.42, 0.95)
			s.paint(Color("3d4348"), Color("7e8a92"))
			s.lathe([[-0.42, 0.62], [-0.3, 0.72], [0.3, 0.72], [0.42, 0.62]], 12, t * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO))
			for i in 6: s.lathe([[-0.28, 0.12], [0.28, 0.12], [0.32, 0.06]], 6, t * Transform3D(Basis(Vector3.RIGHT, PI / 2), _v(cos(i * TAU / 6) * 1.25, sin(i * TAU / 6) * 1.25, 0)))
		"crane":
			s.paint(Color("8a5a1e"), Color("e8a83a"))
			for x in [-0.8, 0.8]: for z in [-0.8, 0.8]: s.tube([_v(x, -0.5, z), _v(x * 0.8, 12, z * 0.8)], [0.16, 0.13], 5)
			for i in 8:
				var y := i * 1.5
				for q in [[-0.8, -0.8, 0.8, -0.8], [0.8, -0.8, 0.8, 0.8], [0.8, 0.8, -0.8, 0.8], [-0.8, 0.8, -0.8, -0.8]]: s.tube([_v(q[0], y, q[1]) * _v(0.95, 1, 0.95), _v(q[2], y + 1.5, q[3]) * _v(0.93, 1, 0.93)], [0.07, 0.07], 4)
			for z in [-0.5, 0.5]:
				s.tube([_v(-4, 12.2, z), _v(10, 12.4, z)], [0.13, 0.1], 5)
				s.tube([_v(-3.4, 12.2, z), _v(0, 14.6, z * 0.4), _v(9.6, 12.4, z)], [0.07, 0.1, 0.06], 4)
			for i in 10: s.tube([_v(-3 + i * 1.3, 12.25, -0.5), _v(-2.35 + i * 1.3, 12.3, 0.5)], [0.05, 0.05], 4)
			s.paint(Color("3b444b"), Color("6e7a84"))
			s.lathe([[-1.0, 1.1], [0.6, 1.2], [0.8, 0.9]], 6, Transform3D(Basis(), _v(-3.4, 12.2, 0)), 0.8)
			s.tube([_v(7.6, 12.3, 0), _v(7.6, 7.4, 0)], [0.05, 0.05], 4)
			s.tube([_v(7.6, 7.4, 0), _v(7.9, 7.0, 0), _v(7.7, 6.6, 0), _v(7.35, 6.8, 0)], [0.1, 0.12, 0.1, 0.03], 5)
			s.to("glow").paint(Color("ff4a3a"))
			s.lump(_v(0, 14.9, 0), Vector3.ONE * 0.22, 3, 6, 0, 1)
		"lamp":
			s.paint(Color("33393f"), Color("6b757e"))
			s.lathe([[-0.2, 0.4], [0.25, 0.36], [0.4, 0.16], [4.2, 0.09], [4.3, 0.14]], 8)
			s.tube([_v(0, 4.2, 0), _v(0.1, 4.75, 0), _v(0.6, 4.95, 0), _v(1.15, 4.85, 0)], [0.09, 0.08, 0.07, 0.06], 6)
			s.lathe([[-0.12, 0.42], [0.06, 0.36], [0.22, 0.12], [0.3, 0.0]], 8, Transform3D(Basis(), _v(1.15, 4.7, 0)))
			s.to("glow").paint(Color("8dffc8"), Color("e6fff0"))
			s.lathe([[-0.32, 0.0], [-0.26, 0.2], [-0.12, 0.32]], 8, Transform3D(Basis(), _v(1.15, 4.7, 0)))
		"geode":
			for q in [[0, 0, 0.1, 0.02, 3.9, 0.52], [0.7, 0.2, 0.6, 0.15, 2.7, 0.36], [-0.6, 0.35, -0.5, 0.3, 2.3, 0.36], [0.1, -0.65, 0.05, -0.6, 2.0, 0.3], [-0.6, -0.5, -0.8, -0.4, 1.3, 0.24], [0.55, 0.75, 0.5, 0.7, 1.2, 0.22], [0.9, -0.5, 0.9, -0.4, 1.0, 0.2]]:
				s.to("glow").paint(Color("0b5f9c"), Color("a6fbff"))
				s.speck = 0.26
				s.shard(_v(q[0], -0.2, q[1]), _v(q[2], 1, q[3]), q[4], q[5], 6, 0.78)
			s.speck = 0.05
			s.to("solid").paint(Color("2c3542"), Color("5d6b7e"))
			for i in 8: s.lump(_dir(i * 0.8) * s.rng.randf_range(0.85, 1.3), Vector3(0.5, 0.34, 0.42) * s.rng.randf_range(0.7, 1.2), 3, 7, 0.22, 1.0)
		"stalagmite", "stalactite":
			var up := 1.0 if kind == "stalagmite" else -1.0
			for q in [[0, 0, 5.4, 1.1], [1.2, 0.4, 3.0, 0.7], [-0.9, 0.8, 2.3, 0.6], [0.2, -1.2, 3.6, 0.65]]:
				var pts: Array = []
				var rad: Array = []
				for i in 9:
					var u := i / 8.0
					pts.append(_v(q[0] + sin(u * 4.0 + q[0]) * 0.12, (-0.5 + (q[2] + 0.5) * u) * up, q[1]))
					rad.append(q[3] * pow(1.0 - u * 0.97, 1.5) * (1.12 if i % 2 else 0.95))
				s.paint(Color("39424f"), Color("8b98a8"))
				s.tube(pts, rad, 9, 0.1, 0.1)
		"bookstack":           # the archive's shelves, tipped and drowned
			var t := Transform3D(Basis(Vector3.BACK, 0.14) * Basis(Vector3.RIGHT, -0.06), Vector3.ZERO)
			s.paint(Color("3a2c26"), Color("6b5242"))
			for x in [-1.7, 1.7]: s.plate([Vector2(-0.45, -0.3), Vector2(0.45, -0.3), Vector2(0.45, 4.6), Vector2(0, 5.0), Vector2(-0.45, 4.6)], t * Transform3D(Basis(Vector3.UP, PI / 2), _v(x, 0, 0)), 0.16)
			for i in 5: s.plate([Vector2(-1.7, 0), Vector2(1.7, 0), Vector2(1.7, 0.12), Vector2(-1.7, 0.12)], t * Transform3D(Basis(), _v(0, 0.2 + i * 1.05, 0)), 0.84, 0.99)
			s.plate([Vector2(-1.65, 0.1), Vector2(1.65, 0.1), Vector2(1.65, 4.4), Vector2(-1.65, 4.4)], t * Transform3D(Basis(), _v(0, 0, -0.34)), 0.08, 0.99)
			for i in 4:
				var x := -1.5
				while x < 1.4:
					var w: float = s.rng.randf_range(0.1, 0.24)
					if s.rng.randf() < 0.8:
						s.paint([Color("7d2f2a"), Color("2f4f6e"), Color("5a6b3a"), Color("8a6a2e"), Color("5b3a66")][s.rng.randi() % 5])
						var h: float = s.rng.randf_range(0.55, 0.85)
						s.plate([Vector2(0, 0), Vector2(w * 0.92, 0), Vector2(w * 0.92, h), Vector2(0, h)], t * Transform3D(Basis(Vector3.BACK, s.rng.randf_range(-0.08, 0.02)), _v(x, 0.32 + i * 1.05, 0.05)), 0.56, 0.95)
					x += w
			s.to("glow").paint(Color("0b5f9c"), Color("a6fbff"))
			for i in 4: s.shard(t * _v(-1.6 + i * 1.1, 4.4 - (i % 2) * 4.3, 0.35), _v(-0.4 + i * 0.3, 1, 0.6), 0.9, 0.16, 5)
		"hexcols":
			s.speck = 0.05
			for i in 19:
				var ring := 0 if i == 0 else (1 if i < 7 else 2)
				var a := (i - 1) * TAU / 6.0 if ring == 1 else (i - 7) * TAU / 12.0
				var at := Vector3.ZERO if ring == 0 else _dir(a) * (0.98 * ring * (1.0 if ring == 1 or i % 2 else 0.88))
				var k: float = s.rng.randf_range(0.0, 0.14)
				s.paint(Color("2c3038").lightened(k * 0.5), Color("6c7480").lightened(k))
				_hex(s, at, 0.55, s.rng.randf_range(3.2, 4.8) - ring * s.rng.randf_range(0.8, 1.6), PI / 6)
		"rod":
			s.paint(Color("3b4148"), Color("78838d"))
			s.lathe([[-0.3, 1.1], [0.2, 1.05], [0.35, 0.7], [0.9, 0.6], [1.0, 0.3], [1.2, 0.2], [6.4, 0.09]], 6)
			s.paint(Color("7a4a26"), Color("e09a5a"))
			for i in 7: s.lathe([[-0.06, 0.12], [-0.05, 0.42 - i * 0.03], [0.05, 0.42 - i * 0.03], [0.06, 0.12]], 12, Transform3D(Basis(), _v(0, 1.7 + i * 0.34, 0)))
			for i in 3: s.tube([_dir(i * TAU / 3) * 0.8 + Vector3.UP * 0.4, _dir(i * TAU / 3) * 0.6 + Vector3.UP * 2.2, _v(0, 4.3, 0)], [0.07, 0.05, 0.04], 5)
			s.to("glow").paint(Color("7fb4ff"), Color("f0f8ff"))
			s.lump(_v(0, 6.55, 0), Vector3.ONE * 0.24, 4, 8, 0, 1)
			for i in 3: s.shard(_v(0, 6.6, 0), _dir(i * 2.1, 0.9), 0.8, 0.04, 3)
		"tomb":
			for q in [[0, 0, 0.06, 0], [2.0, 0.5, -0.12, 1], [-1.9, 0.3, 0.16, 2]]:
				var t := Transform3D(Basis(Vector3.BACK, q[2]) * Basis(Vector3.RIGHT, -0.05), _v(q[0], 0, q[1]))
				s.paint(Color("5b6068"), Color("a2a8ae"))
				s.lathe([[-0.25, 0.62], [0.14, 0.6], [0.2, 0.5]], 8, Transform3D(Basis().scaled(_v(1.1, 1, 0.6)), _v(q[0], 0, q[1])), 0.9)
				var o: Array
				match q[3]:
					0:
						o = [Vector2(-0.52, 0)]
						for i in 9: o.append(Vector2(-cos(PI * i / 8.0) * 0.52, 1.25 + sin(PI * i / 8.0) * 0.48))
						o.append(Vector2(0.52, 0))
					1: o = [Vector2(-0.14, 0), Vector2(-0.12, 1.15), Vector2(-0.6, 1.12), Vector2(-0.6, 1.42), Vector2(-0.12, 1.4), Vector2(-0.14, 2.05), Vector2(0.14, 2.05), Vector2(0.12, 1.4), Vector2(0.6, 1.42), Vector2(0.6, 1.12), Vector2(0.12, 1.15), Vector2(0.14, 0)]
					2: o = [Vector2(-0.45, 0), Vector2(-0.45, 1.1), Vector2(0.0, 1.5), Vector2(0.25, 1.28), Vector2(0.18, 1.05), Vector2(0.45, 0.9), Vector2(0.45, 0)]
				s.plate(o, t, 0.26, 0.93)
				if q[3] != 1:
					s.paint(Color("3b3f46"))
					for i in 3: s.plate([Vector2(-0.3, 1.0 - i * 0.2), Vector2(0.3 - i * 0.08, 1.0 - i * 0.2), Vector2(0.3 - i * 0.08, 1.05 - i * 0.2), Vector2(-0.3, 1.05 - i * 0.2)], t * Transform3D(Basis(), _v(0, 0, 0.13)), 0.03)
				s.paint(Color("3a3a34"), Color("66645a"))
				s.lump(_v(q[0], -0.05, q[1] + 1.0), Vector3(0.55, 0.26, 0.95), 4, 9, 0.12, 1)
		"mausoleum":
			s.paint(Color("4c525b"), Color("9da3aa"))
			s.lathe([[-0.4, 2.9], [0.2, 2.9], [0.22, 2.65], [0.45, 2.65], [0.47, 2.4], [0.7, 2.4]], 4, Transform3D(Basis(Vector3.UP, 0), Vector3.ZERO), 0)
			for x in [-1.35, -0.6, 0.6, 1.35]: s.tube([_v(x, 0.6, 1.55), _v(x, 2.0, 1.55), _v(x, 3.35, 1.55)], [0.17, 0.15, 0.14], 10, 0.12)
			s.plate([Vector2(-1.5, 0.6), Vector2(1.5, 0.6), Vector2(1.5, 3.4), Vector2(-1.5, 3.4)], Transform3D(Basis(), _v(0, 0, -0.1)), 2.6, 0.99)
			s.plate([Vector2(-1.9, 3.35), Vector2(1.9, 3.35), Vector2(1.9, 3.65), Vector2(0, 4.75), Vector2(-1.9, 3.65)], Transform3D(Basis(), _v(0, 0, 0.1)), 3.6, 0.96)
			s.paint(Color("22262c"))
			s.plate([Vector2(-0.4, 0.6), Vector2(0.4, 0.6), Vector2(0.4, 2.3), Vector2(0, 2.75), Vector2(-0.4, 2.3)], Transform3D(Basis(), _v(0, 0, 1.2)), 0.1)
			s.to("glow").paint(Color("7dffb0"))
			s.plate([Vector2(0, 3.75), Vector2(0.24, 4.0), Vector2(0, 4.3), Vector2(-0.24, 4.0)], Transform3D(Basis(), _v(0, 0, 1.95)), 0.08)
			s.plate([Vector2(-0.03, 0.62), Vector2(0.03, 0.62), Vector2(0.03, 2.6), Vector2(-0.03, 2.6)], Transform3D(Basis(), _v(0, 0, 1.27)), 0.05)
		"grave_lamp":
			s.paint(Color("26292e"), Color("565c64"))
			s.tube([_v(0, -0.2, 0), _v(0.05, 1.4, 0), _v(-0.05, 2.6, 0), _v(0.2, 3.1, 0), _v(0.62, 3.15, 0), _v(0.8, 2.9, 0)], [0.1, 0.075, 0.07, 0.06, 0.05, 0.03], 6, 0.15, 0.3)
			for i in 4: s.leaf(_v(0, 0.02, 0), _dir(i * 1.57, 0.5), 0.5, 0.07, 0.5, 3)
			s.lathe([[-0.05, 0.05], [0.0, 0.2], [0.12, 0.12], [0.2, 0.0]], 6, Transform3D(Basis(), _v(0.8, 2.72, 0)))
			s.lathe([[-0.06, 0.12], [0.0, 0.17], [0.06, 0.15]], 6, Transform3D(Basis(), _v(0.8, 2.22, 0)))
			for i in 6: s.tube([_v(0.8, 2.25, 0) + _dir(i * TAU / 6) * 0.15, _v(0.8, 2.72, 0) + _dir(i * TAU / 6) * 0.17], [0.014, 0.014], 3)
			s.to("glow").paint(Color("3fff9a"), Color("d8ffe8"))
			s.shard(_v(0.8, 2.27, 0), Vector3.UP, 0.42, 0.1, 6)
		"cypress":
			s.paint(Color("5b4634"), Color("7d6349"))
			s.tube([_v(0, -0.2, 0), _v(0.02, 0.9, 0)], [0.16, 0.12], 6)
			for i in 9:
				var u := i / 8.0
				s.paint(Color(0.10, 0.27, 0.17, 0.98), Color(0.34, 0.52, 0.28, 0.95))
				var r := 0.92 * sin(PI * clampf(0.18 + u * 0.82, 0, 1)) + 0.1
				s.lump(_v(sin(i * 2.0) * 0.08, 0.9 + u * 5.2, cos(i * 2.0) * 0.08), Vector3(r, 0.85, r), 4, 9, 0.16, 0.8)
		"bell":
			s.paint(Color("cfc2a2"), Color("fff4d8"))
			s.lathe([[-0.3, 2.2], [0.25, 2.2], [0.27, 1.95], [0.5, 1.95]], 8, Transform3D.IDENTITY, 0.9)
			for x in [-1.4, 1.4]: for z in [-1.4, 1.4]: s.tube([_v(x, 0.5, z), _v(x * 0.92, 2.2, z * 0.92), _v(x * 0.88, 3.9, z * 0.88)], [0.19, 0.16, 0.15], 8, 0.1)
			s.paint(Color("2f5f9a"), Color("6fa6e0"))
			_eave(s, 3.85, 2.1, 1.7, 0.42)
			s.paint(Color("a8772a"), Color("ffe08c"))
			s.lathe([[1.75, 0.72], [1.85, 0.7], [2.1, 0.58], [2.7, 0.5], [3.05, 0.36], [3.2, 0.12], [3.45, 0.08]], 14)
			s.lathe([[5.5, 0.34], [5.7, 0.4], [5.9, 0.16], [6.3, 0.0]], 8)
		"iron_spikes":
			s.paint(Color("24262b"), Color("5b616b"))
			for i in 7:
				var x := -1.8 + i * 0.6
				s.shard(_v(x, -0.2, s.rng.randf_range(-0.1, 0.1)), _v(s.rng.randf_range(-0.15, 0.15), 1, 0.35), s.rng.randf_range(1.9, 2.9), 0.15, 4, 0.5)
			s.tube([_v(-2.1, 0.7, 0.2), _v(0, 0.78, 0.24), _v(2.1, 0.7, 0.2)], [0.1, 0.12, 0.1], 6)
			s.paint(Color("6a1c1c"), Color("b03a30"))
			for x in [-1.2, 0.3, 1.5]: s.leaf(_v(x, 0.8, 0.3), _v(0.1, -1, 0.2), 0.8, 0.14, 0, 4, 0.3, 0.5, 0)
		"brazier":
			s.paint(Color("26282d"), Color("60656e"))
			for i in 4:
				var a := TAU * i / 4.0 + 0.4
				s.tube([_dir(a) * 0.75 + Vector3.DOWN * 0.1, _dir(a) * 0.32 + Vector3.UP * 0.9, _dir(a) * 0.5 + Vector3.UP * 1.6, _dir(a) * 0.9 + Vector3.UP * 2.25], [0.09, 0.08, 0.07, 0.02], 5)
			s.lathe([[1.2, 0.12], [1.3, 0.42], [1.62, 0.78], [1.75, 0.86], [1.78, 0.74], [1.6, 0.55]], 12)
			s.to("glow").paint(Color("ff4a12"), Color("ffe07a"))
			for i in 9: s.shard(_dir(i * 2.4) * 0.07 * i + Vector3.UP * 1.5, _dir(i * 2.4) * 0.12 + Vector3.UP, 1.5 - i * 0.1, 0.22, 5, 0.35)
		"beacon":               # a lamp you wake by standing at it
			s.paint(Color("4b505a"), Color("a6adb8"))
			s.lathe([[-0.3, 1.5], [0.15, 1.5], [0.17, 1.25], [0.34, 1.25], [0.4, 0.5], [0.7, 0.36], [1.5, 0.3], [1.65, 0.62], [1.8, 0.66]], 8)
			s.paint(Color("8a642a"), Color("f2cd7c"))
			for i in 4:
				var t := Transform3D(Basis(Vector3.UP, i * PI / 2 + PI / 4), Vector3.ZERO)
				s.plate([Vector2(0.42, 1.65), Vector2(0.72, 1.85), Vector2(0.86, 2.6), Vector2(0.5, 3.35), Vector2(0.62, 2.6), Vector2(0.5, 2.0)], t, 0.12)
		_: return P.prop(kind)
	m = P._finish(s, 0.55 if kind in ["pipes", "tank", "gear", "lamp", "crane", "gold_column", "bell"] else 0.92, 1.25)
	m.set_meta("tris", s.tris)
	_made[kind] = m
	return m

static func beacon_flame() -> ArrayMesh:
	if _made.has("_flame"): return _made["_flame"]
	var s := P.Shape.new(3)
	s.to("glow").paint(Color("ffb84a"), Color("fff6cf"))
	for i in 7: s.shard(_dir(i * 2.4) * 0.045 * i + Vector3.UP * 1.75, _dir(i * 2.4) * 0.1 + Vector3.UP, 1.6 - i * 0.13, 0.2, 6, 0.4)
	_made["_flame"] = P._finish(s, 0.9, 1.7)
	return _made["_flame"]

## the roof of a cave, hung with stone
static func ceiling(size: float, height: Callable) -> MeshInstance3D:
	var s := P.Shape.new(77)
	s.speck = 0.1
	var n := 46
	var st := size / n
	var g: Array = []
	for j in n + 1:
		var row: Array = []
		for i in n + 1:
			var x := -size * 0.5 + i * st + s.rng.randf_range(-0.3, 0.3) * st
			var z := -size * 0.5 + j * st + s.rng.randf_range(-0.3, 0.3) * st
			row.append(_v(x, float(height.call(x, z)) - pow(s.rng.randf(), 5.0) * 9.0, z))
		g.append(row)
	for j in n: for i in n:
		var k: float = clampf(((g[j][i] as Vector3).y - 40.0) / 40.0, 0.0, 1.0)
		var col := Color("2a323e").lerp(Color("566274"), 1.0 - k)
		s.quad(g[j][i], g[j][i + 1], g[j + 1][i + 1], g[j + 1][i], Vector3.DOWN, col, col)
	return P._node(P._finish(s, 0.95, 1.2, 0.12))

static func landmark(kind: String) -> Node3D:
	if kind not in FAR: return P.landmark(kind)
	if not _marks.has(kind): _marks[kind] = _landmark(kind)
	var root := Node3D.new()
	root.name = "Landmark_" + kind
	root.add_child(P._node(_marks[kind]))
	if kind == "stacks":          # chimney smoke, leaning on the wind
		for c in [[-52.0, 118.0], [-6.0, 150.0], [44.0, 104.0]]:
			for i in 6:
				var u := i / 5.0
				var mi := MeshInstance3D.new()
				var q := QuadMesh.new()
				q.size = Vector2.ONE * lerpf(26.0, 95.0, u)
				mi.mesh = q
				var mt := StandardMaterial3D.new()
				mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mt.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
				mt.albedo_texture = P._puff()
				mt.albedo_color = Color(0.62, 0.6, 0.58, lerpf(0.75, 0.25, u))
				mi.material_override = mt
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.position = _v(c[0] + u * u * 90.0, c[1] + u * 110.0, 0)
				root.add_child(mi)
	return root

static func _landmark(kind: String) -> ArrayMesh:
	var s := P.Shape.new(hash(kind) % 9973)
	match kind:
		"pagoda":
			s.paint(Color("6f8a4a"), Color("a7b870"))
			s.lathe([[-20, 90], [0, 64], [14, 40], [18, 30]], 16)
			s.paint(Color("8d8a84"), Color("cfcabd"))
			s.lathe([[14, 27], [22, 25], [22, 22], [26, 22]], 8, Transform3D.IDENTITY, 0.9)
			for i in 6:
				var r := 15.0 - i * 1.9
				var y := 26.0 + i * 15.0
				s.paint(Color("e2d8c4"), Color("fbf4e4"))
				s.lathe([[y - 2.0, r], [y + 10.0, r * 0.97]], 8, Transform3D.IDENTITY, 1.0)
				s.paint(Color("8f2a20"), Color("d04a32"))
				for k in 8: s.tube([_dir(k * TAU / 8 + PI / 8) * r * 1.09 + Vector3.UP * (y - 2), _dir(k * TAU / 8 + PI / 8) * r * 1.06 + Vector3.UP * (y + 10)], [0.55, 0.55], 5)
				s.to("glow").paint(Color("ffd48a"))
				for k in 4:
					var o := _dir(k * PI / 2)
					var sd := o.cross(Vector3.UP)
					s.quad(o * r * 1.02 - sd * r * 0.25 + Vector3.UP * (y + 2), o * r * 1.02 + sd * r * 0.25 + Vector3.UP * (y + 2), o * r * 1.02 + sd * r * 0.25 + Vector3.UP * (y + 7), o * r * 1.02 - sd * r * 0.25 + Vector3.UP * (y + 7), o)
				s.to("solid").paint(Color("2b4a4c"), Color("4f8a86"))
				_eave(s, y + 9.0, r * 1.62, 7.5, 3.2, 0.5)
			s.paint(Color("a8772a"), Color("ffe08c"))
			s.lathe([[112, 3], [118, 1.2], [122, 2.2], [126, 1.0], [130, 1.8], [134, 0.8], [146, 0.0]], 8)
			s.speck = 0.1
			for i in 40:
				s.paint(Color("d56f90"), Color("ffd0de"))
				var a := i * 2.4
				var r := 34.0 + (i % 9) * 6.0
				s.lump(_dir(a) * r + Vector3.UP * lerpf(20, 0, (r - 34) / 50.0), Vector3(8, 6, 8) * s.rng.randf_range(0.7, 1.3), 4, 8, 0.2, 0.7)
		"pyramid":
			for i in 7:
				s.paint(Color("5d6652"), Color("a3a585"))
				var r := 74.0 - i * 9.5
				var y := -8.0 + i * 13.0
				s.lathe([[y, r], [y + 11.5, r * 0.96], [y + 11.6, r * 1.0], [y + 13.0, r * 0.99]], 8, Transform3D.IDENTITY, 1.0)
				s.paint(Color("2f5a2c"), Color("6f9a44"))
				for k in 9: s.lump(_dir(k * 0.7 + i) * r * 1.1 + Vector3.UP * (y + 13), Vector3(5, 3.5, 5) * s.rng.randf_range(0.6, 1.4), 3, 7, 0.25, 0.8)
			s.paint(Color("757c66"), Color("c3c4a2"))
			s.plate([Vector2(-20, -8), Vector2(-20, -7), Vector2(0, 0), Vector2(75, 84), Vector2(75, -8)].map(func(q: Vector2): return Vector2(q.x - 75, q.y)), Transform3D(Basis(Vector3.UP, -PI / 2), _v(0, 0, 14)), 17.0, 0.99)
			s.lathe([[83, 11], [98, 10.5], [98.5, 13], [101, 13], [101.5, 10], [108, 8], [112, 3]], 8, Transform3D.IDENTITY, 0.95)
			s.to("glow").paint(Color("7dffc0"))
			for k in 4:
				var o := _dir(k * PI / 2)
				var sd := o.cross(Vector3.UP)
				s.quad(o * 11.2 - sd * 2.6 + Vector3.UP * 84, o * 11.2 + sd * 2.6 + Vector3.UP * 84, o * 11.2 + sd * 2.6 + Vector3.UP * 93, o * 11.2 - sd * 2.6 + Vector3.UP * 93, o)
			s.to("solid")
			for i in 46:
				s.paint(Color("23491f"), Color("6a9a3c"))
				var a := i * 2.4
				s.lump(_dir(a) * (80 + (i % 5) * 6) + Vector3.UP * 1, Vector3(12, 11, 12) * s.rng.randf_range(0.7, 1.4), 4, 8, 0.2, 0.7)
		"mill_hill":
			s.paint(Color("9a7d2e"), Color("e2c25e"))
			s.lathe([[-24, 210], [-4, 160], [10, 100], [18, 50], [20, 0]], 24)
			for q in [[0, 18, 0, 3.4], [-62, 9, 24, 2.6], [58, 10, 14, 2.8], [104, 1, 40, 2.2]]:
				var t := Transform3D(Basis().scaled(Vector3.ONE * q[3]), _v(q[0], q[1], q[2]))
				s.paint(Color("b7ab95"), Color("f4ecda"))
				s.lathe([[-2, 3.3], [8.4, 2.05], [8.6, 2.4], [8.9, 2.4]], 9, t)
				s.paint(Color("7a3a28"), Color("c06a42"))
				s.lathe([[8.8, 2.75], [10.4, 1.4], [11.5, 0.0]], 9, t)
				for i in 4:
					var w := t * Transform3D(Basis(Vector3.BACK, i * PI / 2 + q[0] * 0.02), _v(0, 9.4, 3.2))
					s.paint(Color("d8cbb0"), Color("fff6e2"))
					s.plate([Vector2(-0.1, 0), Vector2(0.15, 1.2), Vector2(1.3, 1.4), Vector2(1.25, 6.4), Vector2(-0.1, 6.4)], w, 0.12, 0.96)
			for i in 26:
				s.paint(Color("5d6b2c"), Color("a5a048"))
				s.lump(_dir(i * 2.4) * (52 + (i % 6) * 9) + Vector3.UP * (15.0 - (i % 6) * 1.6), Vector3(9, 8, 9) * s.rng.randf_range(0.5, 1.2), 4, 7, 0.2, 0.7)
		"stacks":
			for q in [[-70, 0, 42, 34, 40], [-20, -14, 40, 46, 52], [34, 0, 46, 30, 36], [82, 10, 30, 40, 26]]:
				s.paint(Color("3a3f45"), Color("6d757c"))
				var t := Transform3D(Basis(), _v(q[0], 0, q[1]))
				var w: float = q[2] * 0.5
				var h: float = q[3]
				s.plate([Vector2(-w, -14), Vector2(w, -14), Vector2(w, h), Vector2(w * 0.5, h + 9), Vector2(w * 0.5, h), Vector2(0, h + 9), Vector2(0, h), Vector2(-w * 0.5, h + 9), Vector2(-w * 0.5, h), Vector2(-w, h + 9)], t, q[4], 0.985)
				s.to("glow").paint(Color("ffb860"))
				for i in 5: for k in 2:
					var x: float = -w * 0.8 + i * w * 0.4
					for sd in [-1.0, 1.0]: s.quad(t * _v(x - 1.6, 6 + k * 11, sd * (q[4] * 0.5 + 0.2)), t * _v(x + 1.6, 6 + k * 11, sd * (q[4] * 0.5 + 0.2)), t * _v(x + 1.6, 12 + k * 11, sd * (q[4] * 0.5 + 0.2)), t * _v(x - 1.6, 12 + k * 11, sd * (q[4] * 0.5 + 0.2)), _v(0, 0, sd))
				s.to("solid")
			for q in [[-52, 118, 6.5], [-6, 150, 8.0], [44, 104, 6.0], [100, 88, 5.0], [-92, 80, 5.0]]:
				s.paint(Color("55402f"), Color("9c7454"))
				var r: float = q[2]
				var h: float = q[1]
				s.lathe([[-10, r * 1.5], [h * 0.4, r * 1.15], [h * 0.41, r * 1.3], [h * 0.44, r * 1.3], [h * 0.45, r * 1.12], [h * 0.93, r], [h * 0.94, r * 1.28], [h, r * 1.28], [h, r * 0.9]], 12, Transform3D(Basis(), _v(q[0], 0, 4)))
				s.to("glow").paint(Color("ff5a3a"))
				s.lathe([[h * 0.97, r * 1.32], [h * 0.985, r * 1.32]], 12, Transform3D(Basis(), _v(q[0], 0, 4)))
				s.to("solid")
			s.paint(Color("454f57"), Color("8d9aa3"))
			for q in [[8, 60, 34, 14], [66, 34, 40, 10]]: s.lump(_v(q[0], q[2], q[1]), Vector3.ONE * q[3], 8, 14, 0.0, 1.0)
			s.tube([_v(-80, 44, 26), _v(-20, 58, 30), _v(40, 44, 26), _v(100, 40, 22)], [3, 3, 3, 3], 8)
		"giant_steps":
			s.speck = 0.06
			for i in 130:
				var a := i * 2.399
				var r := 7.5 * sqrt(i)
				var h := 128.0 * pow(maxf(0.0, 1.0 - r / 92.0), 1.3) + s.rng.randf_range(0, 16)
				var k: float = s.rng.randf_range(0.0, 0.12)
				s.paint(Color("262b34").lightened(k), Color("6a7482").lightened(k))
				s.lathe([[-20, 7.2], [h - 1, 7.2], [h, 6.2]], 6, Transform3D(Basis(Vector3.UP, 0.5), _dir(a) * r))
			s.paint(Color("3b4148"), Color("8a96a2"))
			s.lathe([[120, 7], [150, 4], [154, 8], [158, 8], [160, 3], [190, 0.6]], 8)
			s.to("glow").paint(Color("9cc8ff"), Color("ffffff"))
			s.lump(_v(0, 192, 0), Vector3.ONE * 5, 5, 9, 0, 1)
		"cathedral":
			var st := Color("565d68")
			var rf := Color("262b36")
			s.paint(Color("3a4038"), Color("5b6354"))
			s.lathe([[-20, 120], [0, 84], [10, 60], [12, 0]], 18)
			s.paint(st.darkened(0.2), st)
			s.plate([Vector2(-17, 6), Vector2(17, 6), Vector2(17, 52), Vector2(0, 82), Vector2(-17, 52)], Transform3D.IDENTITY, 96, 0.985)
			for q in [[-22, 48, 8, 118, 46], [22, 48, 8, 96, 0], [0, -30, 6.5, 104, 60], [-26, -10, 3.4, 58, 22], [26, -10, 3.4, 58, 22], [-26, 18, 3.4, 58, 22], [26, 18, 3.4, 58, 22]]:
				if q[4] > 0: P._roof(s, _v(q[0], 8, q[1]), q[2], q[4], q[3] * 0.7, st, rf, false, 8)
				else: s.lathe([[-3, 9], [60, 8], [62, 9.5], [70, 6], [66, 3]], 8, Transform3D(Basis(Vector3.BACK, 0.04), _v(q[0], 8, q[1])))
			s.to("glow").paint(Color("5dffa8"))
			var rose := Transform3D(Basis(), _v(0, 52, 48.6))
			for i in 8:
				var a := TAU * i / 8.0
				s.plate([Vector2(cos(a) * 2, sin(a) * 2), Vector2(cos(a - 0.28) * 8.4, sin(a - 0.28) * 8.4), Vector2(cos(a) * 9.4, sin(a) * 9.4), Vector2(cos(a + 0.28) * 8.4, sin(a + 0.28) * 8.4)], rose, 0.6)
			for k in 6: for sd in [-1.0, 1.0]: s.plate([Vector2(-2, 18), Vector2(2, 18), Vector2(2, 36), Vector2(0, 41), Vector2(-2, 36)], Transform3D(Basis(Vector3.UP, PI / 2), _v(sd * 17.3, 0, -38 + k * 14)), 0.5)
			for x in [-8, 8]: s.plate([Vector2(-2.6, 12), Vector2(2.6, 12), Vector2(2.6, 30), Vector2(0, 36), Vector2(-2.6, 30)], Transform3D(Basis(), _v(x, 0, 48.6)), 0.5)
		"sun_ring":
			for q in [[88.0, 5.0, 0.0], [70.0, 2.6, 0.5]]:
				var t := Transform3D(Basis(Vector3.RIGHT, q[2]), _v(0, 120, 0))
				s.paint(Color("b5832e"), Color("ffe6a0"))
				var n := 44
				for i in n:
					if i in [30, 31, 32] and q[2] == 0.0: continue
					var a0 := TAU * i / n
					var a1 := TAU * (i + 0.94) / n
					var r: float = q[0]
					var w: float = q[1] * (1.35 if i % 4 == 0 else 1.0)
					s.plate([Vector2(cos(a0) * (r - w), sin(a0) * (r - w)), Vector2(cos(a1) * (r - w), sin(a1) * (r - w)), Vector2(cos(a1) * (r + w), sin(a1) * (r + w)), Vector2(cos(a0) * (r + w), sin(a0) * (r + w))], t, w * 1.6, 0.94)
				s.to("glow").paint(Color("fff0b0"))
				for i in 11:
					var a := TAU * i / 11.0
					s.shard(t * _v(cos(a) * q[0], sin(a) * q[0], 0), t.basis * _v(cos(a), sin(a), 0), q[1] * 3.4, q[1] * 0.5, 4)
				s.to("solid")
			s.speck = 0.08
			for i in 5: P._crag(s, _v(-46 + i * 23, -40, (i % 2) * 14), 92 - absf(i - 2) * 14, 30, 0.0, 9, 6, Color("8f8674"), Color("d8ccb0"), Color("7f9a5a"), 0.8)
			s.paint(Color("efe6d0"), Color("ffffff"))
			for i in 6: s.lathe([[46, 2.6], [70, 2.2], [71, 3.2], [73, 3.2]], 8, Transform3D(Basis(), _v(-25 + i * 10, -14, 10)))
			s.plate([Vector2(-32, 59), Vector2(32, 59), Vector2(32, 64), Vector2(0, 76), Vector2(-32, 64)], Transform3D(Basis(), _v(0, 0, 10)), 12, 0.97)
		"black_keep":
			var st := Color("2d2b33")
			var rf := Color("5a1720")
			for i in 9: P._crag(s, _dir(i * TAU / 9.0) * 52 + Vector3.DOWN * 26, 66 + (i % 3) * 16, 34, 0.0, 8, 5, Color("191a1f"), Color("40414b"), Color("55565f"), 2.0)
			s.paint(st.darkened(0.3), st)
			s.lathe([[0, 46], [44, 40], [46, 44], [52, 44], [52, 34], [84, 30], [86, 34], [92, 34], [92, 22], [130, 17]], 10, Transform3D.IDENTITY, 0.35)
			for q in [[0, 0, 13, 168, 52], [32, 16, 7, 108, 34], [-34, 12, 7.5, 116, 38], [12, -34, 6.5, 100, 30], [-18, -30, 6.0, 92, 30], [44, -14, 5, 78, 26], [-46, -14, 5, 82, 26], [0, 42, 6, 84, 30]]: P._roof(s, _v(q[0], 4, q[1]), q[2], q[4], q[3], st, rf, true, 7)
			s.paint(Color("1c1b21"), Color("4b4954"))
			for i in 12:
				var a := TAU * i / 12.0
				s.shard(_dir(a) * 42 + Vector3.UP * 48, _dir(a) * 0.6 + Vector3.UP, 30, 3.0, 4, 0.4)
			s.to("glow").paint(Color("ff3a24"), Color("ffb070"))
			s.lump(_v(0, 236, 0), _v(5, 7, 5), 6, 9, 0, 1)
			for i in 10:
				var o := _dir(TAU * i / 10.0 + 0.1)
				var sd := o.cross(Vector3.UP)
				s.quad(o * 34.8 - sd * 1.6 + Vector3.UP * 60, o * 34.8 + sd * 1.6 + Vector3.UP * 60, o * 34 + sd * 1.6 + Vector3.UP * 72, o * 34 - sd * 1.6 + Vector3.UP * 72, o)
	return P._finish(s, 0.9, 1.5, 0.2)

static func wall(points: PackedVector2Array, height: Callable, style: String) -> MeshInstance3D: return P.wall(points, height, style)
static func tower(h: float, r: float, style: String) -> ArrayMesh: return P.tower(h, r, style)
