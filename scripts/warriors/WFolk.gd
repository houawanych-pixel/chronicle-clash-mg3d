extends Node3D
## One villager: does their work, strolls, chats, turns to you when you talk, runs indoors when raiders come.
## Bodies are STAND-INS (the light hero models in village colours) until the owner's villagers are ready.
const RigScript = preload("res://scripts/citadel/Rig.gd")
var game: Node3D
var rig: Node3D
var def: Dictionary
var home: Vector3
var walk: Array = []
var wi := 0
var yaw := 0.0
var t := 0.0
var pause := 0.0
var phase := 0.0
var hip_h := 0.0
var rest := 0.0
var lift := 0.0
var hidden := false
var line := 0
var h := 1.7

func setup(g: Node3D, d: Dictionary, at: Vector3) -> void:
	game = g
	def = d
	h = d.get("h", 1.7)
	rig = Node3D.new()
	rig.set_script(RigScript)
	add_child(rig)
	rig.setup("res://assets/characters/%s_lite.glb" % d.body, h, Color.WHITE, 0.5, 0.0)
	if d.has("skin"): game.recolour(rig, d.skin)
	rig.blade.mesh = null
	for c in rig.sword.get_children(): if c != rig.blade: c.queue_free()
	home = at
	global_position = game.land.ground(at)
	yaw = d.get("yaw", randf() * TAU)
	t = randf() * 5.0
	for w in d.get("walk", []): walk.append(game.land.ground(Vector3(w.x, 0, w.y)))

func tick(dt: float, raid: bool, talking: bool) -> void:
	t += dt
	var C: RefCounted = game.clips
	if hip_h <= 0.0:
		hip_h = (rig.model.transform * rig.sk.get_bone_global_rest(rig.sk.find_bone("Hip"))).origin.y
		rest = minf((rig.model.transform * rig.sk.get_bone_global_rest(rig.idx["L_Foot"])).origin.y, (rig.model.transform * rig.sk.get_bone_global_rest(rig.idx["R_Foot"])).origin.y)
	var go := Vector3.INF
	var sp := 1.35
	if raid:
		if hidden: return
		go = def.safe
		sp = 6.2
		if global_position.distance_to(go) < 1.6:
			hidden = true
			visible = false
			return
	elif hidden:
		hidden = false
		visible = true
	elif talking:
		var d: Vector3 = game.hero.global_position - global_position
		yaw = lerp_angle(yaw, atan2(-d.x, -d.z), 1.0 - exp(-8.0 * dt))
	elif not walk.is_empty():
		pause -= dt
		if pause <= 0.0:
			go = walk[wi]
			if Vector2(global_position.x - go.x, global_position.z - go.z).length() < 0.6:
				wi = (wi + 1) % walk.size()
				pause = randf_range(1.5, 6.0)
				go = Vector3.INF
	elif global_position.distance_to(home) > 1.0: go = home
	var hs := 0.0
	if go != Vector3.INF:
		var d := go - global_position
		d.y = 0.0
		hs = sp
		yaw = lerp_angle(yaw, atan2(-d.x, -d.z), 1.0 - exp(-7.0 * dt))
		var p: Vector3 = global_position + d.normalized() * sp * dt
		if not raid: p = game.land.keep(p, global_position, 0.35)
		global_position = game.land.ground(p)
	if game.camera.global_position.distance_to(global_position) > 75.0: return
	var pose: Dictionary
	var plant := true
	if hs > 0.1:
		var n := "mx_run" if hs > 3.0 else "ual_walk"
		if not C.has(n): n = "mx_walk"
		phase = fposmod(phase + dt * hs / (2.3 if hs > 3.0 else 1.35), 1.0)
		pose = C.sample(n, phase * C.length(n))
		plant = false
	else:
		var c: String = "ual_talk" if talking else def.get("clip", "mx_idle")
		pose = C.sample(c, fposmod(t * float(def.get("rate", 1.0)), C.length(c) - 0.02))
		if not C.clips[c].loop:      # one-shot clips play there and back so they never snap
			var l: float = C.length(c) - 0.03
			pose = C.sample(c, pingpong(t * float(def.get("rate", 1.0)), l))
	rig.rotation.y = yaw
	rig.apply(pose, dt, 9.0)
	if plant:
		var low := INF
		for n in ["L_Foot", "R_Foot"]: low = minf(low, rig.position.y + (rig.to_rig * rig.sk.get_bone_global_pose(rig.idx[n]).origin).y)
		lift = lerpf(lift, clampf(lift + rest - low, -hip_h, hip_h), 1.0 - exp(-14.0 * dt))
	else: lift = lerpf(lift, float(pose.get("lift", 0.0)) * hip_h, 1.0 - exp(-14.0 * dt))
	rig.position.y = lift

func say() -> String:
	var L: Array = def.get("after", def.lines) if game.stage_id in game.save.cleared else def.lines
	line += 1
	return L[(line - 1) % L.size()]
