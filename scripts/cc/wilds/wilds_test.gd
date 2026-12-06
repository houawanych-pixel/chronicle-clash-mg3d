extends Node
## -- --wilds-test : The Wilds loads, Lance stands on the ground, grass / trees / lakes are there, sections stream.
## CC_SHOT_DIR=<dir> saves pictures.

var world: Node3D
var fails: Array = []

func _ready() -> void:
	_run.call_deferred()

func shot(nm: String) -> void:
	var d := OS.get_environment("CC_SHOT_DIR")
	var web := OS.has_feature("web")
	if d == "" and not web: return
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	if web:   # (the browser test reads window.__shots)
		var b64 := Marshalls.raw_to_base64(im.save_png_to_buffer())
		JavaScriptBridge.eval("window.__shots = window.__shots || {}; window.__shots['%s'] = '%s';" % [nm, b64], true)
	else:
		im.save_png(d.path_join(nm + ".png"))

func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails.append(what)

func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _run() -> void:
	var land: Node3D = world.land
	var p: CharacterBody3D = world.player
	await wait(4.0)
	var gp := p.global_position
	var h: float = land.height(gp.x, gp.z)
	check(absf(gp.y - h) < 0.6, "Lance stands on the ground (y %.2f, ground %.2f)" % [gp.y, h])
	check(land.chunks.size() >= 9, "sections round you: %d" % land.chunks.size())
	check(world.grass.blades() > 2000, "grass clumps: %d, flowers %d" % [world.grass.blades(), world.grass.flowers])
	check(world.flora.trees > 50, "trees %d, rocks %d, campfires %d, kit %s" % [world.flora.trees, world.flora.rocks, world.flora.campfires.size(), world.flora.kit_on()])
	check(world.flora.trunks > 0, "trunks with collision: %d" % world.flora.trunks)
	# a lake: find low ground and check it counts as water
	var lake := Vector3.INF
	for i in 4000:
		var x := randf_range(-7000, 7000)
		var z := randf_range(-7000, 7000)
		if land.height(x, z) < land.SEA - 2.0:
			lake = Vector3(x, land.SEA - 0.5, z)
			break
	check(lake != Vector3.INF and land.water.contains(lake), "a lake to swim in at %s" % str(lake))
	check(land.towns.size() == 8 and world.towns.houses >= 100, "villages: %s, houses %d, roads %d" % [str(land.towns.map(func(t): return t.name)), world.towns.houses, land.roads.size()])
	check(land.roads.size() >= 7, "dirt roads between the villages: %d" % land.roads.size())
	check(land.height(-5000, -5000) < land.SEA and land.height(-5000, 0) > 150.0, "New Terra: sea in the ocean tile (%.0f m), the western range high (%.0f m)" % [land.height(-5000, -5000), land.height(-5000, 0)])
	if OS.get_environment("CC_HIDE") != "":
		for f in world.flora.campfires: f.get_node(OS.get_environment("CC_HIDE")).visible = false
	await wait(0.5)
	await shot("wilds_start")
	if OS.get_environment("CC_QUICK") != "":
		var cam := Camera3D.new()
		world.add_child(cam)
		cam.global_position = gp + Vector3(0, 400, 300)
		cam.look_at(gp)
		cam.far = 3000.0
		cam.current = true
		await wait(0.3)
		await shot("wilds_top")
		get_tree().quit()
		return
	world.hud.open_map()
	await wait(0.4)
	check(world.hud.map_open, "the map opens (tap the radar)")
	await shot("wilds_map")
	world.hud.map_down(0, world.hud.close_rect().get_center())
	check(not world.hud.map_open, "CLOSE shuts the map")
	world.camera.cam_yaw = PI
	await wait(1.0)
	await shot("wilds_back")
	# walk-in: put Lance 200 m away; the sections follow
	var far: Vector3 = gp + Vector3(180, 0, 140)
	p.global_position = Vector3(far.x, land.height(far.x, far.z) + 0.5, far.z)
	await wait(5.0)
	gp = p.global_position
	check(absf(gp.y - land.height(gp.x, gp.z)) < 0.8 and land.ready_round(gp), "sections follow you (y %.2f, ground %.2f)" % [gp.y, land.height(gp.x, gp.z)])
	await shot("wilds_far")
	# a town: stand on its road looking at the square
	var tw: Dictionary = land.towns[0]
	var tp: Vector3 = tw.pos + Vector3(Vector2(0, 52).rotated(tw.yaw).x, 0, Vector2(0, 52).rotated(tw.yaw).y)
	p.global_position = Vector3(tp.x, land.height(tp.x, tp.z) + 0.5, tp.z)
	var to_c: Vector3 = tw.pos - tp
	world.camera.cam_yaw = atan2(-to_c.x, -to_c.z)
	await wait(5.0)
	gp = p.global_position
	check(absf(gp.y - land.height(gp.x, gp.z)) < 0.8, "walking into %s (y %.2f, ground %.2f)" % [tw.name, gp.y, land.height(gp.x, gp.z)])
	await shot("wilds_town")
	# the dungeon gate: walk onto it, the prompt shows, USE would take you in
	check(land.gates.size() >= 1, "dungeon gates: %s" % str(land.gates.map(func(g): return "%s by %s" % [g.name, g.town])))
	if land.gates.size() >= 1:
		var gt: Dictionary = land.gates[0]
		var ap: Vector3 = gt.pos + Vector3(0, 0, 14)
		p.global_position = Vector3(ap.x, land.height(ap.x, ap.z) + 0.5, ap.z)
		world.camera.cam_yaw = 0.0
		await wait(3.0)
		await shot("wilds_gate")
		p.global_position = gt.pos + Vector3(0.5, 1.0, 0.5)
		await wait(1.0)
		check(not world.towns.gate_at(p.global_position).is_empty() and world.hud.msg.begins_with("USE: ENTER"), "standing on the gate: '%s'" % world.hud.msg)
	# climbing everywhere in the open world (owner, Dec 6): walk into a village house wall and Lance climbs it
	var house: StaticBody3D = null
	for b in world.find_children("*", "StaticBody3D", true, false):
		if b.get_meta("surface", "") == "wood" and b.get_child_count() > 0 and (b.get_child(0) as CollisionShape3D).shape is BoxShape3D:
			house = b
			break
	if house:
		var hs: Vector3 = (house.get_child(0) as CollisionShape3D).shape.size
		var bz: Vector3 = house.global_transform.basis.z.normalized()
		var spot: Vector3 = house.global_position + bz * (hs.z * 0.5 + 0.7)
		spot.y = land.height(spot.x, spot.z) + 0.3
		# earlier steps drop Lance from height (fall damage): start this one alive and standing
		p.hp = 100.0
		p.velocity = Vector3.ZERO
		p.vy = 0.0
		p.go("locomote")
		p.global_position = spot
		world.camera.cam_yaw = atan2(bz.x, bz.z)
		await wait(0.5)
		p.inp.move = Vector2(0, -1)
		var climbed := false
		for i in 40:
			await wait(0.1)
			if p.state == "climb":
				climbed = true
				break
		await wait(0.8)
		await shot("wilds_climb_house")
		p.inp.move = Vector2.ZERO
		check(climbed, "climbing a village house wall (state %s)" % p.state)
	else:
		check(false, "a house to climb")
	# high view: on a hill top looking over the valley
	var st: Vector3 = land.start_point().pos
	var best := st
	var bh := -INF
	for i in 400:
		var x := st.x + randf_range(-600, 600)
		var z := st.z + randf_range(-600, 600)
		var hh: float = land.height(x, z)
		if hh > bh:
			bh = hh
			best = Vector3(x, hh, z)
	p.global_position = best + Vector3(0, 0.5, 0)
	var tc: Vector3 = st - best
	world.camera.cam_yaw = atan2(-tc.x, -tc.z)
	await wait(5.0)
	await shot("wilds_hill")
	print("WILDS TEST: %s" % ("ALL PASS" if fails.is_empty() else "FAILED " + str(fails)))
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__done = true;", true)
		return
	get_tree().quit(0 if fails.is_empty() else 1)
