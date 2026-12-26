extends Node3D
## Captains and warlords. They warn before they strike (red glow and a marked patch of ground); straight after a big
## swing, a perfect dodge or a rune, their guard opens: hit them then to empty the rune circle, then SMASH.
const RigScript = preload("res://scripts/citadel/Rig.gd")
var game: Node3D
var rig: Node3D
var boss := false
var title := "CAPTAIN"
var area := ""
var hp := 600.0
var max_hp := 600.0
var scale_k := 1.0
var yaw := PI
var vel := Vector3.ZERO
var state := "idle"
var t := 0.0
var atk := ""
var cd := 1.5
var pips := 4.0
var pip_max := 4.0
var open_t := 0.0
var flash := 0.0
var spot: Vector3
var decal: MeshInstance3D
var decal_mat: ShaderMaterial
var hip_h := 0.0
var foot_rest := 0.0
var lift := 0.0
var phase := 0.0
var anim_t := 0.0
var fired := false
var second := false             # past half health: faster, calls soldiers
var foe: Node3D
var swings := 0
var glow := Color("ff3346")
var style := ""                 # warlords: quake / storm / meteor / all, what they call down

func setup(g: Node3D, ar: String, is_boss: bool, nm: String, health: float) -> void:
	game = g
	area = ar
	boss = is_boss
	title = nm
	max_hp = health
	hp = health
	scale_k = 1.85 if boss else 1.35
	pip_max = 8.0 if boss else 5.0
	pips = pip_max
	rig = Node3D.new()
	rig.set_script(RigScript)
	add_child(rig)
	var h := 1.82 * scale_k
	var B: Dictionary = g.Biomes.of(g.stage.biome)
	glow = B.get("glow", glow)
	rig.setup("res://assets/characters/knight%s.glb" % ("" if boss and not g.phone else "_lite"), h, glow, 1.45 * scale_k * 0.8, 0.3)
	game.give_arm(rig, "great", glow, scale_k * 0.8)
	if B.skin != "": game.recolour(rig, B.skin)
	decal = MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(2, 2)
	q.subdivide_width = 14
	q.subdivide_depth = 14
	decal.mesh = q
	decal_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = DECAL
	decal_mat.shader = sh
	decal.material_override = decal_mat
	decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	decal.visible = false
	game.field.add_child(decal)
	var a: Dictionary = g.stage.areas[ar]
	global_position = g.land.ground(Vector3(a.p.x, 0, a.p.y - float(a.r) * 0.25))

func alive() -> bool: return state != "dead"
func forward() -> Vector3: return Vector3(-sin(yaw), 0, -cos(yaw))
func go(s: String) -> void:
	state = s
	t = 0.0
	fired = false

func open(secs: float) -> void:
	if state == "broken" or not alive(): return
	open_t = maxf(open_t, secs)

func tick(dt: float) -> void:
	t += dt
	anim_t += dt
	cd -= dt
	flash = maxf(0.0, flash - dt * 4.0)
	if state != "frozen": open_t = maxf(0.0, open_t - dt)
	if open_t <= 0.0 and state != "broken": pips = minf(pip_max, pips + dt * 0.8)
	foe = _foe()
	var to := Vector3.ZERO
	if foe: to = foe.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var awake: bool = game.mode == "play" and foe != null and dist < (34.0 if boss else 26.0)
	vel = vel.move_toward(Vector3.ZERO, 40.0 * dt)
	match state:
		"idle":
			if awake:
				_face(to, dt, 5.0)
				if dist > 4.2 * scale_k: vel = to.normalized() * (5.4 if dist > 9.0 else 3.4) * (1.25 if second else 1.0)
				if cd <= 0.0 and dist < 15.0: _choose(dist)
		"wind":
			_face((spot - global_position) if atk != "sweep" else to, dt, 4.0 if atk == "sweep" else 9.0)
			decal_mat.set_shader_parameter("fill", clampf(t / _wind(), 0.0, 1.0))
			if t >= _wind():
				decal.visible = false
				go("strike")
		"strike":
			if atk == "charge" and t < 0.45: vel = forward() * 26.0
			if atk == "slam" and t < 0.3: vel = (spot - global_position) * 5.0
			if not fired and t > (0.3 if atk == "slam" else 0.12):
				fired = true
				_land_blow()
			if atk == "charge" and t < 0.45 and foe and dist < 2.4 * scale_k: foe.hurt(14.0, global_position, 7.0)
			if t > 0.7:
				go("recover")
				open(3.4 if atk != "sweep" else 1.8)
		"recover":
			if t > (1.1 if second else 1.6):
				go("idle")
				cd = randf_range(0.8, 1.8) if second else randf_range(1.4, 2.6)
		"hurt":
			if t > 0.35: go("idle")
		"frozen":
			if t > 3.2:
				go("idle")
				open(1.2)
		"broken":
			if t > 5.0:
				pips = pip_max
				open_t = 0.0
				go("idle")
		"dead":
			if t > 2.4: rig.position.y -= dt * 0.9
			if t > 5.0:
				decal.queue_free()
				queue_free()
				return
	var from := global_position
	var p: Vector3 = game.land.keep(from + vel * dt, from, 0.9 * scale_k)
	p.y = game.land.height(p.x, p.z)
	if state == "strike" and atk == "slam" and t < 0.3: p.y += sin(t / 0.3 * PI) * 3.0
	global_position = p
	pose_dt += dt
	var gap: float = global_position.distance_squared_to(game.hero.global_position)
	if game.phone: visible = gap < 6400.0
	if not game.phone or (game.crowd.frame + get_index()) % (2 if gap < 900.0 else 8) == 0:
		_animate(minf(pose_dt, 0.15))
		pose_dt = 0.0

func _wind() -> float: return {"sweep": 0.75, "slam": 1.05, "charge": 0.95, "ring": 1.25, "call": 1.3}[atk] * (0.82 if second else 1.0)

func _foe() -> Node3D:
	var best: Node3D = null
	var bd := 1e9
	for h in game.heroes:
		if not h.alive(): continue
		var dd: float = h.global_position.distance_to(global_position) * (1.0 if h == game.hero else 1.5)
		if dd < bd:
			bd = dd
			best = h
	return best

func _choose(dist: float) -> void:
	swings += 1
	var opts := ["sweep", "slam"] if dist < 6.0 * scale_k else ["slam", "charge"]
	if boss and swings % 4 == 0: opts = ["ring"]
	if style != "" and swings % 3 == 2: opts = ["call"]
	atk = opts[randi() % opts.size()]
	go("wind")
	spot = foe.global_position
	if second and boss and swings % 5 == 0: game.reinforce(area, 14)
	var r := 1.0
	var c := global_position
	match atk:
		"sweep": r = 3.6 * scale_k
		"slam":
			r = 2.9 * scale_k
			c = spot
		"ring": r = 11.0
		"call": r = 3.0
		"charge":
			r = 7.5
			c = global_position + (spot - global_position).normalized() * 6.5
	decal.visible = true
	decal.global_position = game.land.ground(c) + Vector3.UP * 0.35
	decal.scale = Vector3(r, 1, r) if atk != "charge" else Vector3(1.4 * scale_k, 1, 7.5)
	decal.rotation.y = atan2(-(spot - global_position).x, -(spot - global_position).z)
	decal_mat.set_shader_parameter("bar", 1.0 if atk == "charge" else 0.0)
	decal_mat.set_shader_parameter("fill", 0.0)
	if boss: game.sfx("boss_roar", -10.0, 1.1)

func _land_blow() -> void:
	var here := global_position
	match atk:
		"sweep":
			game.fx.slash(here + Vector3.UP * 1.2 * scale_k, forward(), glow, 3.4 * scale_k, 0.15)
			_hit(here, 3.8 * scale_k, 13.0, 5.0)
		"slam", "ring":
			var r := 3.0 * scale_k if atk == "slam" else 11.0
			game.vfx.quake(here, r, glow)
			game.sfx("special_blast", -9.0, 1.3)
			game.shake = maxf(game.shake, 0.7)
			_hit(here, r, 19.0, 8.0)
		"call":
			game.hazard.barrage(style if style != "all" else ["quake", "storm", "meteor"][randi() % 3], 7 if not second else 11, glow)
			game.vfx.pillar(here, 1.4, 20.0, glow, 0.8)
		"charge":
			game.fx.slash(here + Vector3.UP * 1.2 * scale_k, forward(), glow, 3.0 * scale_k, 1.3)

func _hit(c: Vector3, r: float, dmg: float, knock: float) -> void:
	for h in game.heroes:
		if h.alive() and Vector2(h.global_position.x - c.x, h.global_position.z - c.z).length() < r + 0.3: h.hurt(dmg * game.foe_dmg, c, knock)

## one blow from a hero. Returns true if it landed.
func hurt(dmg: float, from: Vector3, by: Node3D, freeze := 0.0, heavy := false) -> bool:
	if not alive() or state == "rise": return false
	if freeze > 0.0 and state != "broken":
		decal.visible = false
		go("frozen")
		open(4.0)
	var open_now := open_t > 0.0 or state == "broken"
	var real := dmg * (1.0 if not boss else 0.7) * (1.35 if open_now else 1.0)
	hp -= real
	flash = 1.0
	game.hud.number(global_position + Vector3.UP * 2.2 * scale_k, real, open_now)
	if open_t > 0.0 and state != "broken" and by == game.hero or freeze > 0.0:
		pips -= 1.6 if heavy else 1.0
		if pips <= 0.0:
			pips = 0.0
			open_t = 0.0
			decal.visible = false
			go("broken")
			game.sfx("guard_break", -4.0)
			game.vfx.ring(global_position + Vector3.UP * 1.2, 5.0, Color("ffe28a"))
			game.fx.hitstop(0.12)
			game.hud.popup("GUARD BROKEN  ·  STRONG TO SMASH", Color("ffe28a"))
	elif not boss and heavy and state in ["idle", "recover"]: go("hurt")
	if not second and hp < max_hp * 0.5:
		second = true
		if boss:
			game.hud.popup("%s IS ENRAGED" % title, Color("ff6a5a"))
			game.reinforce(area, 18)
	if hp <= 0.0:
		hp = 0.0
		decal.visible = false
		go("dead")
		game.on_elite_down(self, by)
	return true

func _face(dir: Vector3, dt: float, rate: float) -> void:
	dir.y = 0.0
	if dir.length() > 0.05: yaw = lerp_angle(yaw, atan2(-dir.x, -dir.z), 1.0 - exp(-rate * dt))

var pose_dt := 0.0
func _animate(dt: float) -> void:
	var C: RefCounted = game.clips
	if hip_h <= 0.0:
		hip_h = (rig.model.transform * rig.sk.get_bone_global_rest(rig.sk.find_bone("Hip"))).origin.y
		foot_rest = minf((rig.model.transform * rig.sk.get_bone_global_rest(rig.idx["L_Foot"])).origin.y, (rig.model.transform * rig.sk.get_bone_global_rest(rig.idx["R_Foot"])).origin.y)
		rig.apply(C.sample("mx_idle", 0.0), 1.0, 100.0)
	var pose: Dictionary
	var hs := Vector2(vel.x, vel.z).length()
	var big: bool = atk in ["slam", "ring", "call"]
	match state:
		"wind": pose = C.sample("ual_heavy_combo", lerpf(2.05, 2.45, t / _wind())) if big else C.sample("ual_sword_attack", clampf(t / _wind(), 0.0, 1.0) * 0.36)
		"strike": pose = C.sample("ual_heavy_combo", 2.45 + minf(t, 0.5) * 0.9) if big else C.sample("ual_sword_attack", 0.36 + t * 0.7)
		"recover": pose = C.sample("ual_heavy_combo", minf(2.9 + t * 0.5, 4.2)) if big else C.sample("ual_sword_attack", minf(0.85 + t * 0.4, 1.5))
		"hurt": pose = C.sample("ual_hit_chest", t)
		"broken": pose = C.sample("ual_kneel_work", 0.1)
		"frozen": pose = C.sample("ual_sword_attack", 0.25)
		"dead": pose = C.sample("ual_death", minf(t, 2.3))
		_:
			phase = fposmod(phase + dt * minf(hs / 3.4, 2.0) / scale_k, 1.0)
			pose = C.mix(C.sample("ual_sword_idle", anim_t * 0.8), C.mix(C.sample("mx_walk", phase * C.length("mx_walk")), C.sample("mx_run", phase * C.length("mx_run")), clampf((hs - 3.0) / 2.5, 0.0, 1.0)), clampf(hs / 1.2, 0.0, 1.0))
	rig.rotation.y = yaw
	if state != "frozen" or t < 0.1: rig.apply(pose, dt, 26.0)
	if state != "dead" or t < 2.3:
		var low := INF
		for n in ["L_Foot", "R_Foot"]: low = minf(low, rig.position.y + (rig.to_rig * rig.sk.get_bone_global_pose(rig.idx[n]).origin).y)
		lift = lerpf(lift, clampf(lift + foot_rest - low, -hip_h, hip_h), 1.0 - exp(-24.0 * dt))
		rig.position.y = lift
	rig.trail_on = state == "strike"
	rig.update_trail()
	var c := Color.WHITE
	var f := flash * 0.45
	if state == "wind":
		f = 0.25 + 0.2 * sin(t * 26.0)
		c = Color(1, 0.12, 0.08)
	elif state == "frozen":
		f = 0.5
		c = Color(0.3, 0.8, 1.0)
	elif state == "broken":
		f = 0.18 + 0.12 * sin(t * 9.0)
		c = Color(1.0, 0.85, 0.35)
	rig.set_flash(f, c)

const DECAL := """shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, depth_test_disabled;
uniform float fill = 0.0;
uniform float bar = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = bar > 0.5 ? max(abs(p.x), abs(p.y)) : length(p);
	float f = bar > 0.5 ? 1.0 - UV.y : r;
	float edge = smoothstep(0.9, 0.95, r) * (1.0 - smoothstep(0.97, 1.0, r));
	float a = (0.16 + 0.30 * step(f, fill)) * (1.0 - step(1.0, r)) + edge * 0.85;
	ALBEDO = mix(vec3(1.0, 0.16, 0.08), vec3(1.0, 0.6, 0.3), edge);
	ALPHA = a;
}
"""
