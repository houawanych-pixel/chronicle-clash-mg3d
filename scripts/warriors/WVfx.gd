extends Node3D
## Big battle effects: shock rings, pillars, ice and rock bursts, flying shots, beams. Shapes are made once and reused;
## every effect cleans itself up.
const Arms = preload("res://scripts/warriors/WArms.gd")
var game: Node3D
var shots: Array = []
var ring_sh := Shader.new()
var beam_sh := Shader.new()
var shard: ArrayMesh
var bolt: ArrayMesh
var plane := PlaneMesh.new()
var tube: CylinderMesh

func setup(g: Node3D) -> void:
	game = g
	ring_sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform vec4 col : source_color = vec4(1.0);
uniform float t = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float e = t * 0.96;
	float w = 0.16 * (1.0 - t) + 0.02;
	float ring = smoothstep(e - w, e, r) * (1.0 - smoothstep(e, e + 0.03, r));
	float rays = pow(0.5 + 0.5 * sin(a * 17.0 + r * 6.0), 5.0) * (1.0 - smoothstep(0.0, max(e, 0.01), abs(r - e * 0.6))) * 0.5;
	float glow = (1.0 - smoothstep(0.0, max(e, 0.02), r)) * 0.35 * (1.0 - t);
	ALBEDO = mix(col.rgb, vec3(1.0), ring * 0.45) * (ring * 1.5 + rays + glow) * (1.0 - t * t);
}"""
	beam_sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform vec4 col : source_color = vec4(1.0);
uniform float t = 0.0;
void fragment() {
	float f = pow(clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.6);
	float flow = 0.7 + 0.3 * sin(UV.y * 26.0 - TIME * 30.0) * sin(UV.x * 20.0 + TIME * 9.0);
	float ends = smoothstep(0.0, 0.08, UV.y);
	ALBEDO = mix(col.rgb, vec3(1.0), f * 0.6) * f * flow * (1.0 - t) * 1.7 * ends;
}"""
	shard = Arms._lathe([[0.0, 0.26], [0.35, 0.3], [0.75, 0.16], [1.0, 0.0]], 5)
	bolt = Arms._lathe([[-0.8, 0.0], [-0.2, 0.05], [0.25, 0.1], [0.55, 0.0]], 6)
	plane.size = Vector2(2, 2)
	tube = CylinderMesh.new()
	tube.top_radius = 1.0
	tube.bottom_radius = 1.0
	tube.height = 1.0
	tube.cap_top = false
	tube.cap_bottom = false
	tube.radial_segments = 20
	tube.rings = 1

func _mi(m: Mesh, mat: Material, p: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = p
	return mi

func _shader(sh: Shader, col: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("t", 0.0)
	return m

func ring(p: Vector3, r: float, col: Color, life := 0.45) -> void:
	var m := _shader(ring_sh, col)
	var mi := _mi(plane, m, p + Vector3.UP * 0.25)
	mi.scale = Vector3(r, 1, r)
	var tw := mi.create_tween()
	tw.tween_property(m, "shader_parameter/t", 1.0, life).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(mi.queue_free)

func pillar(p: Vector3, r: float, h: float, col: Color, life := 0.5) -> void:
	var m := _shader(beam_sh, col)
	var mi := _mi(tube, m, p + Vector3.UP * h * 0.5)
	mi.scale = Vector3(r * 0.4, h, r * 0.4)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(r, h, r), life * 0.35).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/t", 1.0, life).set_delay(life * 0.25)
	tw.chain().tween_callback(mi.queue_free)

func beam(a: Vector3, b: Vector3, r: float, col: Color, life := 0.4) -> void:
	var m := _shader(beam_sh, col)
	var mi := _mi(tube, m, (a + b) * 0.5)
	var d := (b - a)
	var l := d.length()
	d /= maxf(l, 0.001)
	var x := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	mi.global_transform = Transform3D(Basis(x * r, d * l, x.cross(d) * r), (a + b) * 0.5)
	var tw := mi.create_tween()
	tw.tween_property(m, "shader_parameter/t", 1.0, life).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)

## spikes of ice or rock shooting up out of the ground
func spikes(p: Vector3, r: float, n: int, col: Color, ice: bool, h := 2.4) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = col.lerp(Color.WHITE, 0.3) if ice else Color(0.42, 0.36, 0.3)
	m.roughness = 0.15 if ice else 0.95
	if ice:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 0.55
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = shard
	mm.instance_count = n
	for i in n:
		var a := TAU * i / n + randf() * 0.5
		var d := r * sqrt(randf_range(0.08, 1.0))
		var o := Vector3(cos(a) * d, 0, sin(a) * d)
		var k := randf_range(0.55, 1.0) * h * (1.15 - 0.45 * d / maxf(r, 0.1))
		var b := Basis(Vector3(o.z, 0, -o.x).normalized() if o.length() > 0.1 else Vector3.RIGHT, 0.4 * d / maxf(r, 0.1)) * Basis(Vector3.UP, randf() * TAU)
		o.y = game.land.height(p.x + o.x, p.z + o.z) - p.y
		mm.set_instance_transform(i, Transform3D(b * Basis.from_scale(Vector3(k * 0.7, k, k * 0.7)), o - Vector3.UP * 0.1))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = p
	mi.scale = Vector3(1, 0.05, 1)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.35 if not ice else 0.7)
	tw.tween_property(mi, "scale", Vector3(1, 0.02, 1), 0.2)
	tw.tween_callback(mi.queue_free)

func quake(p: Vector3, r: float, col: Color) -> void:
	ring(p, r * 1.15, col, 0.5)
	spikes(p, r * 0.85, int(8 + r * 1.6), col, false, 1.0 + r * 0.13)
	game.fx.sparks(p + Vector3.UP * 0.4, Color(0.75, 0.62, 0.45), 26, 9.0, Vector3.UP)

func blast(p: Vector3, r: float, col: Color, fx: String) -> void:
	match fx:
		"quake", "rock": quake(p, r, col)
		"ice":
			ring(p, r, col)
			spikes(p, r * 0.9, int(6 + r * 2.5), col, true, 1.6 + r * 0.12)
		"pillar", "star":
			pillar(p, r * 0.55, 11.0, col)
			ring(p, r, col)
		"comet":
			beam(p + Vector3(-5, 24, 4), p, r * 0.24, col, 0.45)
			pillar(p, r * 0.6, 16.0, col, 0.7)
			ring(p, r * 1.2, col, 0.6)
			spikes(p, r * 0.7, 16, col, true, 3.4)
		"fire":
			ring(p, r, Color("ff9a3c"))
			for i in 3: game.fx.impact(p + Vector3(randf() - 0.5, randf() * 0.8 + 0.4, randf() - 0.5) * r * 0.6, Color("ff8a2c"), r * 0.75, i == 0)
			game.fx.sparks(p + Vector3.UP * 0.5, Color("ffb04a"), 30, 13.0, Vector3.UP)
		_:
			ring(p, r, col)
			ring(p, r * 0.7, col.lerp(Color.WHITE, 0.4), 0.3)

## Phones stop for a moment the first time each kind of effect is drawn. So every kind is drawn once as the stage
## opens, just under the ground where nobody sees it, and its materials are kept so they are never made again.
static var kept: Array = []
func warm(at: Vector3) -> void:
	var p := at + Vector3(0, -3.0, -5.0)
	for k in ["ice", "pillar", "comet", "fire", "quake", "nova"]: blast(p, 0.4, Color(0.5, 0.7, 1.0), k)
	shoot(p, Vector3.FORWARD, {"kind": "arrow", "speed": 1.0, "reach": 0.2, "dmg": 0.0, "w": 0.01, "boom": 0.0, "pierce": 9}, Color.WHITE, game.hero)
	kept.clear()
	for n in game.find_children("*", "GeometryInstance3D", true, false):
		if n.material_override: kept.append(n.material_override)
		if n is CPUParticles3D and n.mesh: kept.append(n.mesh)

func shoot(from: Vector3, dir: Vector3, o: Dictionary, col: Color, by: Node3D) -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col.lerp(Color.WHITE, 0.35)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := _mi(bolt, m, from)
	var s := {"arrow": Vector3(0.5, 1.9, 0.5), "bolt": Vector3(1.5, 3.4, 1.5), "star": Vector3(1.9, 1.1, 1.9), "shot": Vector3(0.55, 2.2, 0.55)}.get(o.kind, Vector3.ONE) as Vector3
	var x := dir.cross(Vector3.UP).normalized()
	mi.basis = Basis(x, dir, x.cross(dir)) * Basis.from_scale(s)
	shots.append({"n": mi, "d": dir, "o": o, "gone": 0.0, "hits": 0, "by": by, "col": col, "seen": {}})

func tick(dt: float) -> void:
	for i in range(shots.size() - 1, -1, -1):
		var s: Dictionary = shots[i]
		var o: Dictionary = s.o
		var step: float = float(o.speed) * dt
		var a: Vector3 = s.n.global_position
		var b: Vector3 = a + s.d * step
		s.gone += step
		b.y = lerpf(b.y, game.land.height(b.x, b.z) + 1.15, minf(1.0, dt * 9.0))
		s.n.global_position = b
		var n: int = game.damage_line(a - s.d * 0.4, b, float(o.w), float(o.dmg), 4.0, 2.0, s.by, s.seen)
		s.hits += n
		var wall: bool = game.land.outside(b.x, b.z) > 1.5
		if s.gone > float(o.reach) or s.hits >= int(o.pierce) or wall:
			if float(o.boom) > 0.0:
				blast(game.land.ground(b), float(o.boom), s.col, "fire" if o.kind == "arrow" else "nova")
				game.damage_circle(b, float(o.boom), float(o.dmg) * 1.2, 8.0, 9.0, s.by)
			s.n.queue_free()
			shots.remove_at(i)

func clear() -> void:
	for s in shots: s.n.queue_free()
	shots.clear()
