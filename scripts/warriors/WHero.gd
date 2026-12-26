extends Node3D
## A Warriors fighter: quick to run, quick to turn, every button cancels into the next. Driven by you or, when you are
## somebody else, by itself. No physics body: the land holds it (WLand.keep).
const RigScript = preload("res://scripts/citadel/Rig.gd")
const Arms = preload("res://scripts/warriors/WArms.gd")
const Roster = preload("res://scripts/warriors/WRoster.gd")
const P = preload("res://scripts/citadel/Poses.gd")
var game: Node3D
var key := ""
var d: Dictionary
var rig: Node3D
var arm: Node3D
var height := 1.8
var hp := 100.0
var max_hp := 100.0
var gauge := 0.0                 # special, 0..100
var skill_cd := 0.0
var kos := 0
var yaw := 0.0
var vel := Vector3.ZERO
var state := "move"              # move attack dodge hurt down
var state_t := 0.0
var move: Dictionary
var fired := false
var combo := 0                   # how many lights so far in this string
var combo_t := 0.0
var queued := ""                 # the button pressed ahead of time
var queued_t := 0.0
var dodge_dir := Vector3.ZERO
var sprint := false
var safe_t := 0.0                # cannot be hurt
var rage_t := 0.0
var flurry_t := 0.0
var flash := 0.0
var down_t := 0.0
var air := 0.0                   # height above the ground
var up := false                  # off the ground
var vy := 0.0
var jumps := 0
var jump_t := 0.0
var land_t := 0.0
var hang := 0.0                  # how long blows have kept this fighter in the air
var gliding := false
var wings: Node3D
var chain: Array = []
var aim: Vector3                 # where the current attack goes
var ai_t := 0.0
var ai_goal := Vector3.INF
var phase := 0.0
var anim_t := 0.0
var bank := 0.0
var last_yaw := 0.0
var hip_h := 0.0
var foot_rest := -1.0
var lift := 0.0
var calm := false                # village manners: weapon away

func setup(g: Node3D, k: String) -> void:
	game = g
	key = k
	d = Roster.all()[k]
	height = d.h
	rig = Node3D.new()
	rig.set_script(RigScript)
	add_child(rig)
	rig.setup(g.model_path("res://assets/characters/%s.glb" % d.model), d.h, d.col, d.blade, 0.1)
	game.give_arm(rig, d.arm, d.col)
	arm = rig.sword
	if d.get("shield", false): rig.add_shield(d.col)
	if d.has("skin"): game.recolour(rig, d.skin)
	max_hp = d.hp * (1.0 + 0.12 * game.save.up_hp)
	hp = max_hp

func alive() -> bool: return state != "down"
func mine() -> bool: return game.hero == self
func forward() -> Vector3: return Vector3(-sin(yaw), 0, -cos(yaw))
func power() -> float: return float(d.atk) * (1.0 + 0.1 * game.save.up_atk) * (1.6 if rage_t > 0.0 else 1.0) * (1.0 if mine() else 0.45)

func press(b: String) -> void:
	queued = b
	queued_t = 0.28

func go(s: String) -> void:
	state = s
	state_t = 0.0
	fired = false

func tick(dt: float) -> void:
	anim_t += dt
	state_t += dt
	flash = maxf(0.0, flash - dt * 4.0)
	safe_t = maxf(0.0, safe_t - dt)
	rage_t = maxf(0.0, rage_t - dt)
	flurry_t = maxf(0.0, flurry_t - dt)
	skill_cd = maxf(0.0, skill_cd - dt)
	queued_t -= dt
	if queued_t <= 0.0: queued = ""
	if state != "attack": combo_t -= dt
	if combo_t <= 0.0 and state != "attack": combo = 0
	var stick := Vector3.ZERO
	if alive():
		if mine(): stick = game.stick_world()
		else: stick = _think(dt)
	match state:
		"move": _move(dt, stick)
		"attack": _attack(dt, stick)
		"dodge": _dodge(dt, stick)
		"plunge": vel = vel.move_toward(Vector3.ZERO, 60.0 * dt)
		"hurt":
			vel = vel.move_toward(Vector3.ZERO, 30.0 * dt)
			if state_t > 0.3: go("move")
		"down":
			vel = vel.move_toward(Vector3.ZERO, 14.0 * dt)
			down_t -= dt
			if down_t <= 0.0 and not mine():
				hp = max_hp * 0.6
				safe_t = 2.0
				go("move")
	var from := global_position
	var p: Vector3 = from + vel * dt
	p = game.land.keep(p, from, 0.55)
	var gy: float = game.land.height(p.x, p.z)
	if up:
		_fly(dt)
		p.y = from.y + vy * dt
		if p.y <= gy:
			p.y = gy
			_touch_down()
	else: p.y = gy
	air = p.y - gy
	land_t = maxf(0.0, land_t - dt)
	global_position = p
	if not mine() and alive(): hp = minf(max_hp, hp + dt * 1.5)
	pose_dt += dt
	if not game.phone or mine() or (game.crowd.frame + get_index()) % (2 if global_position.distance_squared_to(game.hero.global_position) < 400.0 else 4) == 0:
		_animate(minf(pose_dt, 0.1))
		pose_dt = 0.0

## JUMP, JUMP again, and keep holding to glide on wings of light.
func _leap() -> void:
	jumps += 1
	jump_t = 0.0
	up = true
	vy = 10.2 if jumps == 1 else 9.6
	hang = 0.0
	combo = 0
	go("move")
	if mine():
		game.sfx("dodge", -10.0, 1.25 if jumps == 1 else 1.5)
		if jumps == 2: game.vfx.ring(global_position, 2.2, d.col, 0.3)

func _fly(dt: float) -> void:
	jump_t += dt
	gliding = mine() and state == "move" and vy < 1.5 and jump_t > 0.12 and game.hud.held("jump")
	if state == "plunge": vy = -34.0 if state_t > 0.16 else 2.0
	elif gliding: vy = lerpf(vy, -1.55, 1.0 - exp(-9.0 * dt))
	elif state == "dodge": vy = maxf(vy - 6.0 * dt, -0.6)
	elif state == "attack" and hang < 1.8:
		hang += dt
		vy = maxf(vy - 26.0 * dt, -0.8)
	else: vy = maxf(vy - 25.0 * dt, -26.0)

func _touch_down() -> void:
	up = false
	gliding = false
	jumps = 0
	vy = 0.0
	if state == "plunge":
		game.op(self, Roster.burst(0.8, 5.4, 42, 10, 12, {"great": "quake", "staff": "ice"}.get(d.arm, "nova")))
		_start(Roster.mv("ual_heavy_combo", 2.52, 2.56, 3.2, 0.42, 0.02, []), Vector3.ZERO)
		if mine(): game.shake = maxf(game.shake, 0.6)
	else:
		land_t = 0.2
		if mine() and jump_t > 0.5: game.sfx("hit_light", -20.0, 0.7)

func _show_wings() -> void:
	if gliding and wings == null:
		wings = Arms.wings(d.col)
		rig.add_child(wings)
		wings.scale = Vector3(0.05, 0.05, 0.05)
	if wings == null: return
	var k := lerpf(wings.scale.x, height / 1.8 if gliding else 0.02, 0.28)
	wings.visible = k > 0.06
	if not wings.visible and not gliding: return
	var f: Array = rig.back_frame()
	# level, whatever the shoulders are doing: only the lean of the glide
	wings.transform = Transform3D(Basis(Vector3.RIGHT, -0.35).scaled(Vector3.ONE * k), f[0] + f[3] * 0.12)
	for i in 2: wings.get_child(i).rotation.z = (0.10 + 0.06 * sin(anim_t * 5.0)) * (1.0 if i == 0 else -1.0)

var pose_dt := 0.0
func _face(dir: Vector3, dt: float, rate: float) -> void:
	if dir.length() > 0.05: yaw = lerp_angle(yaw, atan2(-dir.x, -dir.z), 1.0 - exp(-rate * dt))

func _move(dt: float, stick: Vector3) -> void:
	var top: float = float(d.speed) * (1.55 if sprint else 1.0) * (1.15 if rage_t > 0.0 else 1.0) * (0.62 if calm and not sprint else 1.0) * (0.8 if game.land.wet(global_position) > 0.3 else 1.0)
	if stick.length() < 0.1: sprint = false
	if gliding:
		top = float(d.speed) * 1.35
		if stick.length() < 0.1: stick = forward() * 0.55
		elif mine() and game.crowd.frame % 5 == 0 and not game.phone: game.fx.sparks(global_position + Vector3.UP * 1.2, d.col, 4, 2.0, -forward())
	# snappy: full speed in a tenth of a second, stops as fast, turns on the spot
	vel = vel.move_toward(stick * top, (95.0 if stick.length() > 0.1 else 80.0) * dt)
	_face(stick, dt, 18.0)
	if queued != "" and not calm: _use(queued, stick)
	elif queued in ["dodge", "jump"]: _use(queued, stick)

func _use(b: String, stick: Vector3) -> bool:
	queued = ""
	match b:
		"jump":
			if jumps >= 2: return false
			_leap()
			return true
		"attack":
			if flurry_t > 0.0 and game.flurry_foe != null and is_instance_valid(game.flurry_foe) and game.flurry_foe.alive():
				return _flurry()
			var list: Array = d.light
			_start(list[mini(combo, list.size() - 1)], stick)
			combo += 1
			if combo >= list.size() + 1: combo = 0
		"strong":
			if mine() and not up and game.try_smash(self): return true
			if up:      # out of the air, straight down
				combo = 0
				go("plunge")
				return true
			_start(d.strong[mini(combo, 4)], stick)
			combo = 0
		"skill":
			if skill_cd > 0.0: return false
			skill_cd = 9.0
			_start(d.unique, stick)
			combo = 0
			if move.get("act", "") == "chain":
				chain = game.chain_targets(global_position, 13.0, int(move.n))
				safe_t = 1.6
			elif move.get("act", "") == "rage": rage_t = move.secs
			elif move.get("act", "") == "drone": game.drone(self, move.secs)
		"special":
			if gauge < 100.0: return false
			gauge = 0.0
			_start(d.ultra, stick)
			safe_t = 3.2
			combo = 0
			game.special_start(self)
		"dodge":
			dodge_dir = stick.normalized() if stick.length() > 0.2 else -forward()
			go("dodge")
			combo_t = 0.5
			safe_t = maxf(safe_t, 0.32)
			if mine():
				game.sfx("dodge", -8.0)
				game.check_perfect(self)
	return true

func _flurry() -> bool:
	var e: Node3D = game.flurry_foe
	_start(d.light[combo % (d.light as Array).size()], (e.global_position - global_position))
	combo += 1
	move = move.duplicate()
	move.dur *= 0.6
	move.hit *= 0.6
	safe_t = 0.5
	return true

func _start(m: Dictionary, stick: Vector3) -> void:
	move = m
	go("attack")
	var want := stick if stick.length() > 0.2 else forward()
	var ranged: bool = float(d.range) > 5.0
	aim = game.pick_target(global_position, want.normalized(), 22.0 if ranged else 7.5, stick.length() > 0.2)
	var dir := aim - global_position if aim != Vector3.INF else want
	dir.y = 0.0
	if dir.length() > 0.05: yaw = atan2(-dir.x, -dir.z)
	if mine() and float(d.range) < 5.0: game.sfx("swing", -9.0, 0.92 + 0.05 * combo)

func _attack(dt: float, stick: Vector3) -> void:
	if not chain.is_empty() or move.get("act", "") == "chain" and state_t < 0.05:
		_chain(dt)
		return
	var hit: float = move.hit
	var dur: float = move.dur
	var sp := 0.0
	if state_t < hit + 0.06 and float(move.step) != 0.0:
		sp = float(move.step) / (hit + 0.06)
		if sp > 0.0 and aim != Vector3.INF:      # stop at arm's length, do not slide through
			var gap := Vector2(aim.x - global_position.x, aim.z - global_position.z).length() - 1.3
			sp = clampf(gap / maxf(dt, 0.001), 0.0, sp)
	vel = forward() * sp
	if not fired and state_t >= hit:
		fired = true
		for o in move.ops: game.op(self, o)
	# the next press takes over right after the strike: that is what makes it feel fast
	if fired and state_t > hit + 0.09:
		if queued == "dodge" or (queued != "" and state_t > minf(dur, hit + (0.11 if combo < 5 else 0.2))):
			combo_t = 0.55
			if _use(queued, stick): return
	if state_t >= dur:
		combo_t = 0.45
		go("move")

## Lance's dash: one foe to the next, a cut through each.
func _chain(dt: float) -> void:
	if chain.is_empty():
		go("move")
		vel = forward() * 4.0
		return
	var to: Vector3 = chain[0] - global_position
	to.y = 0.0
	yaw = atan2(-to.x, -to.z)
	var step := 46.0
	vel = to.normalized() * minf(step, to.length() / maxf(dt, 0.001))
	if to.length() < 1.6 or state_t > 0.4:
		game.op(self, Roster.arc(3.6, 360, 24, 5, 7, randf_range(-1.0, 1.0)))
		game.sfx("swing", -8.0, 1.2)
		chain.pop_front()
		state_t = 0.06

func _dodge(dt: float, stick: Vector3) -> void:
	var u := state_t / 0.34
	vel = dodge_dir * lerpf(19.0, 7.0, clampf(u, 0.0, 1.0))
	_face(dodge_dir if dodge_dir.dot(forward()) > -0.3 else -dodge_dir, dt, 30.0)
	if state_t > 0.2 and queued != "" and queued != "dodge":
		combo = mini(combo, 4)
		_use(queued, stick)
		return
	if state_t > 0.34:
		sprint = stick.length() > 0.2     # keep holding the stick out of a dodge and you sprint
		go("move")

func hurt(dmg: float, from: Vector3, knock := 4.0) -> void:
	if not alive() or safe_t > 0.0 or game.mode != "play" or air > 1.5 or state == "plunge": return      # blows pass under you
	hp -= dmg * (0.6 if rage_t > 0.0 else 1.0)
	flash = 1.0
	if mine():
		game.sfx("hurt_old", -8.0)
		game.shake = maxf(game.shake, 0.4)
		game.hud.hurt = 1.0
	if hp <= 0.0:
		hp = 0.0
		go("down")
		down_t = 9.0
		game.hero_down(self)
		return
	if dmg >= 9.0 and rage_t <= 0.0 and state != "attack" or dmg >= 20.0:
		var a := global_position - from
		a.y = 0.0
		vel = a.normalized() * knock * 2.0
		chain.clear()
		go("hurt")
		safe_t = 0.7

## Fighting on its own: stay near you, pick fights, use what it has. Weaker than you on purpose.
func _think(dt: float) -> Vector3:
	ai_t -= dt
	var lead: Node3D = game.hero
	var off: Vector3 = lead.global_position - global_position
	off.y = 0.0
	if calm or game.mode != "play":
		var slot: Vector3 = lead.global_position + Vector3(cos(float(game.heroes.find(self)) * 1.9), 0, sin(float(game.heroes.find(self)) * 1.9)) * 3.4
		var ts := slot - global_position
		ts.y = 0.0
		return ts.normalized() * clampf((ts.length() - 0.8) * 0.5, 0.0, 1.0)
	if off.length() > 55.0 and not game.seen(global_position):
		global_position = game.land.ground(lead.global_position - lead.forward() * 6.0 + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)))
		return Vector3.ZERO
	var tgt: Vector3 = game.pick_target(global_position, forward(), 20.0, false)
	if off.length() > 26.0 or tgt == Vector3.INF:
		if off.length() > 5.0: return off.normalized()
		return Vector3.ZERO
	var to := tgt - global_position
	to.y = 0.0
	if to.length() > float(d.range) * 0.85: return to.normalized()
	if ai_t <= 0.0 and state == "move":
		ai_t = randf_range(0.18, 0.5) if combo > 0 else randf_range(0.5, 1.3)
		if gauge >= 100.0 and randf() < 0.0: press("special")
		elif skill_cd <= 0.0 and randf() < 0.25: press("skill")
		elif combo > 1 and randf() < 0.35: press("strong")
		else: press("attack")
	return Vector3.ZERO

# ---------------------------------------------------------------- animation: real clips only (bow draw excepted)

func _animate(dt: float) -> void:
	var C: RefCounted = game.clips
	if hip_h <= 0.0:
		rig.apply(C.sample("mx_idle", 0.0), 1.0, 100.0)
		hip_h = (rig.model.transform * rig.sk.get_bone_global_rest(rig.sk.find_bone("Hip"))).origin.y
		foot_rest = _low_foot_rest()
	var pose: Dictionary
	var rate := 30.0
	var plant := false
	var hs := Vector2(vel.x, vel.z).length()
	match state:
		"attack":
			var u := state_t
			if move.clip == "bow": pose = _bow_pose(clampf(u / float(move.hit), 0.0, 1.0), u > float(move.hit))
			else:
				var ct: float
				if u < move.hit: ct = lerpf(move.a, move.h, pow(u / float(move.hit), 1.25))
				else: ct = lerpf(move.h, move.b, 1.0 - pow(1.0 - clampf((u - move.hit) / maxf(move.dur - move.hit, 0.01), 0.0, 1.0), 1.6))
				if not chain.is_empty(): ct = lerpf(0.05, 0.32, clampf(u * 5.0, 0.0, 1.0))
				pose = C.sample(move.clip, ct)
			rate = 45.0
			plant = true
		"plunge":
			pose = C.sample("ual_heavy_combo", lerpf(2.0, 2.5, clampf(state_t * 5.0, 0.0, 1.0)))
			rate = 40.0
		"dodge":
			pose = C.sample("ual_roll", 0.05 + state_t * 2.1)
			rate = 40.0
		"hurt":
			pose = C.sample("ual_hit_chest", state_t)
			plant = true
		"down":
			pose = C.sample("ual_death", minf(state_t, 2.3))
			plant = true
		_ when up:
			if gliding:
				pose = C.sample("mx_fall", anim_t)
				pose["Hip"] = P.lean(0.42) * (pose.get("Hip", Quaternion()) as Quaternion)
				rate = 14.0
			elif jumps == 2 and jump_t < 0.42:      # the second jump turns over
				pose = C.sample("ual_roll", 0.1 + jump_t * 2.0)
				rate = 40.0
			elif vy > -3.0:
				pose = C.sample("ual_jump_start", 0.3 + jump_t * 1.2)
				rate = 26.0
			else:
				pose = C.sample("ual_jump_air", anim_t)
				rate = 14.0
		_ when land_t > 0.0 and hs < 3.0:
			pose = C.sample("ual_jump_land", 0.22 + (0.2 - land_t) * 1.6)
			plant = true
		_:
			var w := clampf((hs - 1.6) / 2.6, 0.0, 1.0)
			var stride := lerpf(C.move_rate("mx_walk") * C.length("mx_walk"), C.move_rate("mx_run") * C.length("mx_run"), w) * hip_h
			phase = fposmod(phase + dt * minf(hs / maxf(stride, 0.1), 2.5), 1.0)
			var run: Dictionary = C.sample("mx_run", phase * C.length("mx_run"))
			if hs > 10.0: run = C.mix(run, C.sample("ual_sprint", phase * C.length("ual_sprint")), clampf((hs - 10.0) / 2.0, 0.0, 1.0))
			var stand: Dictionary = C.sample("mx_idle", anim_t) if calm or d.arm in ["bow", "gun", "staff"] else C.sample("ual_sword_idle", anim_t)
			pose = C.mix(stand, C.mix(C.sample("mx_walk", phase * C.length("mx_walk")), run, w), clampf(hs / 1.2, 0.0, 1.0))
			var yr := wrapf(yaw - last_yaw, -PI, PI) / maxf(dt, 0.001)
			bank = lerpf(bank, clampf(-yr * 0.05, -0.32, 0.32) * clampf(hs / 6.0, 0.0, 1.0), 1.0 - exp(-9.0 * dt))
			pose["Hip"] = Quaternion(Vector3(1, 0, 0), bank) * P.lean(0.12 * clampf(hs / 8.0, 0.0, 1.0)) * (pose.get("Hip", Quaternion()) as Quaternion)
			if hs > 0.5: pose["blade"] = (P.d(-0.85, -0.2, 0.45) if d.arm != "staff" else P.d(0.35, 0.9, 0.2))
			elif d.arm == "staff": pose["blade"] = P.d(0.12, 1.0, 0.08)
			plant = hs < 1.0
	last_yaw = yaw
	rig.rotation.y = yaw
	rig.apply(pose, dt, rate)
	game.hold_arm(rig, d.arm, pose, state == "attack")
	if up: lift = lerpf(lift, 0.0, 1.0 - exp(-20.0 * dt))
	elif plant: lift = lerpf(lift, clampf(lift + foot_rest - _low_foot(), -hip_h, hip_h), 1.0 - exp(-30.0 * dt))
	else: lift = lerpf(lift, float(pose.get("lift", 0.0)) * hip_h, 1.0 - exp(-30.0 * dt))
	rig.position.y = lift
	arm.visible = not calm and not gliding
	if gliding or wings and wings.visible: _show_wings()
	if rig.shield:
		rig.shield_mode = "back" if calm or gliding else "arm"
	rig.trail_on = state == "attack" and float(d.range) < 5.0
	rig.update_trail()
	var c := Color(1, 0.3, 0.3)
	var f := flash
	if rage_t > 0.0:
		f = maxf(f, 0.22 + 0.1 * sin(anim_t * 14.0))
		if flash < 0.2: c = Color(1.0, 0.6, 0.15)
	rig.set_flash(f * 0.5, c)
	if not mine(): rig.visible = game.camera.global_position.distance_to(global_position + Vector3.UP) > 4.2 and not (game.cine.has("who") and global_position.distance_to(game.hero.global_position) < 5.0)
	else: rig.visible = true

func _low_foot() -> float:
	var y := INF
	for n in ["L_Foot", "R_Foot"]: y = minf(y, rig.position.y + (rig.to_rig * rig.sk.get_bone_global_pose(rig.idx[n]).origin).y)
	return y
func _low_foot_rest() -> float:
	var y := INF
	for n in ["L_Foot", "R_Foot"]: y = minf(y, (rig.model.transform * rig.sk.get_bone_global_rest(rig.idx[n])).origin.y)
	return y

## No bow clip in the library yet (Mixamo "Standing Draw Arrow" is on the wanted list), so the arms are posed over the
## real standing clip.
func _bow_pose(u: float, loosed: bool) -> Dictionary:
	var p: Dictionary = game.clips.sample("ual_pistol_aim_up" if move.get("aim_up", false) else "ual_pistol_aim", 0.05)
	var up := 0.75 if move.get("aim_up", false) else 0.04
	p["L_Upperarm"] = P.d(1.0, up, -0.25)
	p["L_Forearm"] = P.d(1.0, up + 0.03, -0.05)
	var k := 1.0 if loosed else u
	p["R_Upperarm"] = P.d(0.75, up * 0.6, 0.35).slerp(P.d(-0.25, 0.1 + up * 0.3, 1.0), k)
	p["R_Forearm"] = (P.d(-0.5, 0.35, 0.8) if loosed else P.d(0.9, up, -0.4).slerp(P.d(0.75, 0.2 + up * 0.4, -0.62), k))
	p["blade"] = P.d(0.0, 1.0, 0.0)
	return p
