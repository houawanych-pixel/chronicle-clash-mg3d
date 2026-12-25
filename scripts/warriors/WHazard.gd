extends Node3D
## What the land itself throws at you: falling fire, ship cannons, rockslides, bursting spores, sandstorms; plus the
## weather in the air (snow, ash, sand, fireflies, spray). A red circle always warns first. Warlords call these too.
var game: Node3D
var h := {}
var kind := ""
var t := 6.0
var live: Array = []         # [seconds left, position, radius, damage, look, decal]
var flash := 0.0
var lit_base := 1.0
var storm := 0.0
var storm_in := 0.0
var air: CPUParticles3D
var dust: CPUParticles3D
var base_fog := Vector2(60, 1500)
var base_col := Color.WHITE
var disc := PlaneMesh.new()
var sh := Shader.new()

func setup(g: Node3D, d: Dictionary, biome: String) -> void:
	game = g
	h = d
	kind = d.get("kind", "")
	storm_in = float(d.get("every", 30.0)) * 0.8
	base_fog = Vector2(g.env.fog_depth_begin, g.env.fog_depth_end)
	base_col = g.env.fog_light_color
	lit_base = g.sun.light_energy
	disc.size = Vector2(2, 2)
	disc.subdivide_width = 8
	disc.subdivide_depth = 8
	sh.code = preload("res://scripts/warriors/WElite.gd").DECAL
	match biome:
		"snow": air = _weather(420, Color(1, 1, 1, 0.9), 0.09, Vector3(0.4, -1, 0.1), 2.6)
		"volcano": air = _weather(260, Color(1.0, 0.45, 0.12, 0.95), 0.08, Vector3(0.3, 0.6, 0.2), 1.6)
		"gloam": air = _weather(110, Color(0.45, 1.0, 0.8, 0.85), 0.10, Vector3(0.2, 0.25, 0.3), 0.5)
		"swamp": air = _weather(110, Color(0.85, 1.0, 0.45, 0.7), 0.09, Vector3(0.3, 0.1, 0.1), 0.6)
		"moon": air = _weather(170, Color(0.78, 0.72, 1.0, 0.85), 0.10, Vector3(0.1, 0.5, 0.2), 0.7)
		"peaks": air = _weather(170, Color(1, 1, 1, 0.7), 0.07, Vector3(1, -0.4, 0.2), 5.0)
		"blossom": air = _weather(260, Color(1.0, 0.72, 0.82, 0.95), 0.13, Vector3(1.0, -0.5, 0.3), 2.4)
		"gold": air = _weather(120, Color(1.0, 0.86, 0.5, 0.8), 0.07, Vector3(1.0, 0.1, 0.2), 1.6)
		"jungle": air = _weather(110, Color(0.95, 1.0, 0.6, 0.8), 0.08, Vector3(0.2, 0.2, 0.2), 0.5)
		"works": air = _weather(140, Color(1.0, 0.62, 0.3, 0.85), 0.06, Vector3(0.5, 0.7, 0.1), 1.5)
		"cave": air = _weather(150, Color(0.5, 0.95, 1.0, 0.8), 0.08, Vector3(0.1, 0.3, 0.1), 0.4)
		"grave": air = _weather(120, Color(0.45, 1.0, 0.7, 0.8), 0.12, Vector3(0.2, 0.5, 0.1), 0.6)
		"heights": air = _weather(120, Color(1.0, 0.95, 0.75, 0.9), 0.08, Vector3(1.0, 0.2, 0.2), 2.0)
		"citadel": air = _weather(200, Color(1.0, 0.4, 0.2, 0.9), 0.07, Vector3(0.4, 0.6, 0.1), 1.6)
		"storm":
			air = _weather(620, Color(0.72, 0.82, 0.95, 0.5), 0.03, Vector3(0.22, -1, 0.05), 24.0)
			(air.mesh as QuadMesh).size = Vector2(0.022, 1.0)
			air.lifetime = 0.8
			(( air.mesh as QuadMesh).material as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		"castle": air = _weather(120, Color(1.0, 0.6, 0.25, 0.85), 0.07, Vector3(0.5, 0.5, 0.1), 1.4)
	if kind in ["sand", "fog"]:
		dust = _weather(420, Color(0.96, 0.80, 0.55, 0.5) if kind == "sand" else Color(0.7, 0.9, 0.8, 0.25), 0.5, Vector3(1, -0.05, 0.25), 17.0 if kind == "sand" else 4.0)
		dust.emitting = false

func _weather(n: int, c: Color, sz: float, dir: Vector3, sp: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = n if not game.phone else n * 2 / 5
	p.lifetime = 5.0 if sp < 8.0 else 2.4
	p.preprocess = 5.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(20, 7, 20)
	p.direction = dir.normalized()
	p.spread = 14.0
	p.initial_velocity_min = sp * 0.75
	p.initial_velocity_max = sp * 1.25
	p.gravity = Vector3.ZERO
	var q := QuadMesh.new()
	q.size = Vector2(sz, sz)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = game.spark_texture()
	m.albedo_color = c
	q.material = m
	p.mesh = q
	add_child(p)
	return p

func tick(dt: float) -> void:
	for a in [air, dust]: if a: a.global_position = game.camera.global_position + Vector3(0, 2, 0)
	if flash > 0.0:
		flash = maxf(0.0, flash - dt * 3.2)
		game.sun.light_energy = lit_base + flash * 3.0
	if kind in ["sand", "fog"]: _sand(dt)
	elif kind != "" and game.mode == "play" and game.goal >= 0:
		t -= dt
		if t <= 0.0:
			t = float(h.every) * randf_range(0.7, 1.3)
			var p: Vector3 = game.hero.global_position + game.hero.vel * 0.9
			var o := Vector2.from_angle(randf() * TAU) * randf_range(1.0, 11.0)
			drop(p + Vector3(o.x, 0, o.y), float(h.r), float(h.dmg), kind)
	for i in range(live.size() - 1, -1, -1):
		var q: Array = live[i]
		q[0] -= dt
		(q[5].material_override as ShaderMaterial).set_shader_parameter("fill", clampf(1.0 - q[0] / q[6], 0.0, 1.0))
		if q[0] < 0.32 and not q[7]:
			q[7] = true
			_fall(q[1], q[4])
		if q[0] <= 0.0:
			_land(q)
			q[5].queue_free()
			live.remove_at(i)

func drop(p: Vector3, r: float, dmg: float, look: String, wait := 1.35) -> void:
	if game.land.outside(p.x, p.z) > 1.0 or live.size() > 16: return
	p = game.land.ground(p)
	p.y = maxf(p.y, game.land.water_y)
	var mi := MeshInstance3D.new()
	mi.mesh = disc
	var m := ShaderMaterial.new()
	m.shader = sh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = p + Vector3.UP * 0.3
	mi.scale = Vector3(r, 1, r)
	live.append([wait, p, r, dmg, look, mi, wait, false])

const COL := {"meteor": Color("ff7a2a"), "cannon": Color("ffc27a"), "rock": Color("c9b89a"), "spore": Color("a8ff6a"), "star": Color("b79bff"), "quake": Color("e0b070"), "storm": Color("9fd0ff"), "steam": Color("b8ffd0")}

func _fall(p: Vector3, look: String) -> void:
	var c: Color = COL.get(look, Color.WHITE)
	match look:
		"meteor", "star": game.vfx.beam(p + Vector3(-9, 34, 7), p, 0.75, c, 0.45)
		"cannon": game.vfx.beam(p + Vector3(-26, 26, 4), p, 0.28, c, 0.35)
		"rock": game.vfx.beam(p + Vector3(5, 20, -9), p, 0.6, c, 0.35)
		"storm": for i in 2: game.vfx.beam(p + Vector3(randf_range(-3, 3), 36, randf_range(-3, 3)), p, 0.32, c, 0.3)

func _land(q: Array) -> void:
	var p: Vector3 = q[1]
	var r: float = q[2]
	var c: Color = COL.get(q[4], Color.WHITE)
	match q[4]:
		"meteor", "cannon": game.vfx.blast(p, r, c, "fire")
		"star": game.vfx.blast(p, r, c, "ice")
		"spore": game.vfx.blast(p, r, c, "pillar")
		"storm":
			game.vfx.blast(p, r, c, "nova")
			if game.stage.biome == "storm": flash = 1.0
		"steam": game.vfx.blast(p, r, c, "pillar")
		_: game.vfx.quake(p, r, c)
	var d: float = p.distance_to(game.hero.global_position)
	if d < 26.0:
		game.shake = maxf(game.shake, 0.5 * (1.0 - d / 26.0))
		game.sfx("special_blast", -14.0 - d * 0.4, randf_range(0.9, 1.3))
	for x in game.heroes:
		if x.alive() and Vector2(x.global_position.x - p.x, x.global_position.z - p.z).length() < r: x.hurt(float(q[3]) * (1.0 if x == game.hero else 0.4), p, 5.0)
	# it does not care whose side you are on
	game.crowd.strike(func(e: Vector3) -> bool: return Vector2(e.x - p.x, e.z - p.z).length() < r, 60.0, p, 9.0, 9.0, null)

## a warlord calls it down all round you
func barrage(style: String, n: int, _c: Color) -> void:
	var look: String = {"quake": "rock", "storm": "storm", "meteor": "meteor"}.get(style, "meteor")
	for i in n:
		var a := TAU * i / n * 2.4
		var d := 0.0 if i == 0 else 2.0 + i * 1.3
		drop(game.hero.global_position + Vector3(cos(a) * d, 0, sin(a) * d), 3.0, 14.0 * game.foe_dmg, look, 1.1 + i * 0.12)

func _sand(dt: float) -> void:
	storm_in -= dt
	if storm_in <= 0.0:
		if storm < 0.5 and not dust.emitting:
			dust.emitting = true
			storm_in = 14.0
			game.hud.popup("SANDSTORM" if kind == "sand" else "THE FOG ROLLS IN", Color("ffd9a0") if kind == "sand" else Color("a8ffd0"))
		else:
			dust.emitting = false
			storm_in = float(h.every)
	storm = move_toward(storm, 1.0 if dust.emitting else 0.0, dt * 0.45)
	game.env.fog_depth_begin = lerpf(base_fog.x, 5.0 if kind == "sand" else 3.0, storm)
	game.env.fog_depth_end = lerpf(base_fog.y, 62.0 if kind == "sand" else 48.0, pow(storm, 0.35))
	game.env.fog_light_color = base_col.lerp(Color(0.86, 0.62, 0.38) if kind == "sand" else Color(0.40, 0.52, 0.48), storm)
	game.env.fog_sky_affect = lerpf(0.2, 0.95, storm)

func _exit_tree() -> void:
	if game: game.env.fog_sky_affect = 0.2
