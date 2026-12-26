extends Node
## Plays the game by itself: `-- --warriors-test=highmere --shots=/dir`. Walks to each goal, fights with every button,
## swaps fighters, and reports. Prints "WARRIORS RESULT n/m PASS".
var game: Node3D
var shots := ""
var ids: Array = []
var mv := Vector2.ZERO
var t := 0.0
var btn := 0.0
var ok := 0
var all := 0
var shot_t := 3.0
var n := 0
var limit := 420.0
var frames := 0
var worst := 0.0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.trim_prefix("--shots=")
		if a.begins_with("--warriors-test="): ids = Array(a.trim_prefix("--warriors-test=").split(","))
		if a.begins_with("--limit="): limit = float(a.trim_prefix("--limit="))
	if ids.is_empty(): ids = ["highmere", "bramblehaven", "icevein"]
	run.call_deferred()

func stick() -> Vector2: return mv
func check(s: String, v: bool, info := "") -> void:
	all += 1
	if v: ok += 1
	print("WARRIORS ", "PASS " if v else "FAIL ", s, "  ", info)

func shot(s: String) -> void:
	if shots == "": return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [shots, s])

func run() -> void:
	await get_tree().create_timer(1.0).timeout
	await shot("w_map")
	game.save.cleared = []
	check("later stages start locked", not game.unlocked("icevein") and not game.unlocked("bramblehaven"))
	if ids[0] == "maptap":
		game.start("redwold")
		await hold(3.0)
		await shot("maptap_1")
		var hit := ""
		for h in game.hud.hits: if (h[0] as Rect2).has_point(Vector2(game.hud.W - 104, 92)): hit = h[1]
		print("WARRIORS ", "PASS" if hit == "pause" else "FAIL", " tap on the little map gives: ", hit)
		game.hud.act(hit) if game.hud.has_method("act") else null
		await hold(0.5)
		await shot("maptap_2")
		print("WARRIORS mode ", game.mode)
		get_tree().quit()
		return
	if ids[0] == "clips":      # clips,<name>,<name>: six moments of each clip on Lance
		game.start("highmere")
		await hold(1.5)
		game.set_process(false)
		game.hud.visible = false
		var h: Node3D = game.hero
		for o in game.heroes: if o != h: o.visible = false
		game.camera.fov = 30.0
		game.camera.global_position = h.global_position + Vector3(2.6, 1.6, -6.4)
		game.camera.look_at(h.global_position + Vector3.UP * 1.0)
		for c in ids.slice(1):
			for i in 6:
				for r in 3: h.rig.apply(game.clips.sample(c, game.clips.length(c) * i / 6.0), 1.0, 100.0)
				h.rig.position.y = 0.0
				for q in 2: await get_tree().process_frame
				await shot("clip_%s_%d" % [c, i])
		get_tree().quit()
		return
	if ids[0] == "moves":      # jump, turn over, glide, slam, aim, throw, boom
		game.start(ids[1] if ids.size() > 1 else "highmere")
		await hold(2.0)
		for e in game.elites: e.set_process(false)
		var me: Node3D = game.hero
		me.press("jump")
		await hold(0.3)
		await shot("mv_1jump")
		me.press("jump")
		await hold(0.25)
		await shot("mv_2flip")
		hold_id = "jump"
		hold_for = 99.0
		await hold(0.9)
		await shot("mv_3glide")
		await hold(0.5)
		await shot("mv_4glide")
		hold_for = 0.0
		me.press("strong")
		await hold(0.12)
		await shot("mv_5plunge")
		await hold(0.35)
		await shot("mv_6slam")
		await hold(1.6)
		hold_id = "blast"
		hold_for = 99.0
		game.rune("blast")
		await hold(0.8)
		await shot("mv_7aim")
		hold_for = 0.0
		await hold(0.4)
		await shot("mv_8throw")
		for i in 14:
			await hold(0.12)
			await shot("mv_9b%02d" % i)
		game.hud.act("tomap")
		await hold(0.4)
		game.hud.act("go")
		await hold(0.5)
		await shot("mv_team0")
		get_tree().quit()
		return
	if ids[0] == "spikes":
		if ids.size() > 2: game.save.party = ids.slice(2)
		ids = ids.slice(0, 2)
		for q in ids.slice(1): await spikes(q)
		get_tree().quit()
		return
	if ids[0] == "bench":
		for q in ids.slice(1): await bench(q)
		get_tree().quit()
		return
	if ids[0] == "above":
		for q in ids.slice(1): await above(q)
		get_tree().quit()
		return
	if ids[0] == "front":      # one picture each: the opening view, no buttons
		for q in ids.slice(1):
			game.save["all_open"] = true
			game.start(q)
			await hold(1.6)
			var st: Dictionary = game.stage
			var to: Vector3 = game.land.area_pos(st.goals[0].at[0] if q != "hollowspire" else "saddle")
			if q == "hollowspire": game.hero.global_position = game.land.area_pos("turn")
			var d: Vector3 = (to - game.hero.global_position) * Vector3(1, 0, 1)
			game.hero.safe_t = 99.0
			game.hero.global_position = game.land.ground(game.hero.global_position + d * 0.35)
			game.cam_yaw = atan2(-d.x, -d.z)
			game.look_t = 9.0
			await hold(1.4)
			game.hud.visible = false
			await get_tree().process_frame
			await shot(q + "_1")
			game.hud.visible = true
		get_tree().quit()
		return
	if ids[0] == "vista":
		for q in ids.slice(1): await vista(q)
		get_tree().quit()
		return
	if ids[0] == "look":
		await looks()
		get_tree().quit()
		return
	check("every goal can be reached in turn", bad_order().is_empty(), str(bad_order()))
	for id in ids: await play(id)
	print("WARRIORS RESULT %d/%d PASS" % [ok, all])
	get_tree().quit()

func play(id: String) -> void:
	var t0 := Time.get_ticks_msec()
	game.start(id)
	print("WARRIORS load ", id, " ms=", Time.get_ticks_msec() - t0)
	# a shut gate must really shut the way
	var leaks: Array = []
	for g in game.stage.gates:
		var p: Vector3 = game.land.area_pos(g[1])
		if not game._reach(g[1]) and not game.land.route(game.hero.global_position, p).is_empty(): leaks.append(g[1])
	check(id + " gates hold", leaks.is_empty(), str(leaks))
	await get_tree().create_timer(1.6).timeout
	await shot(id + "_start")
	if game.village:
		check("village is calm: no soldiers", game.crowd.n_alive == 0, str(game.village.folk.size()) + " people")
		await shot(id + "_calm")
		var smith: Node3D = game.village.folk[1]
		game.hero.global_position = game.land.ground(smith.global_position + Vector3(0, 0, 2.4))
		await get_tree().create_timer(0.6).timeout
		game.save.coins = 900
		game.village.use()
		await get_tree().create_timer(0.5).timeout
		check("talking to the smith opens his shop", game.mode == "talk" and game.hud.shop != "")
		var before: int = game.save.up_atk
		game.hud.act("buy_atk")
		check("buying an upgrade works", game.save.up_atk == before + 1 and game.save.coins < 900)
		await shot(id + "_shop")
		game.hud.act("talk_close")
		for f in game.village.folk.size():      # nobody is standing in a wall
			var p: Vector3 = game.village.folk[f].global_position
			if game.land.keep(p, p, 0.3).distance_to(p) > 0.6: print("WARRIORS note stuck villager ", game.village.folk[f].def.name)
		game.hero.global_position = game.land.area_pos("square") + Vector3(5, 0, 4)
		game.village.start_raid()
		await get_tree().create_timer(1.0).timeout
		check("the raid fills the streets", game.crowd.n_alive > 20, str(game.crowd.n_alive))
	var g0 := -1
	var start_t: float = game.stage_t
	var seen := {}
	var last := Vector3.ZERO
	var stuck := 0.0
	var respawned := false
	while game.stage_t - start_t < limit and game.mode == "play" and not (game.village and not game.village.raid):
		await get_tree().process_frame
		var dt: float = minf(get_process_delta_time(), 0.05)
		frames += 1
		if game.goal != g0:
			g0 = game.goal
			print("WARRIORS goal ", g0, " at ", snappedf(game.stage_t, 0.1), "s kos=", game.total_kos)
		drive(dt)
		if game.hero.global_position.distance_to(last) < 0.02 and mv.length() > 0.5 and game.hero.state == "move":
			stuck += dt
			if stuck > 5.0 and stuck < 5.05: print("WARRIORS note stuck at ", h_pos(), " goal ", game.goal, " trail ", game.trail.size())
		last = game.hero.global_position
		shot_t -= dt
		if shot_t <= 0.0:
			shot_t = 9.0
			n += 1
			await shot("%s_%02d" % [id, n])
	check(id + " can be finished", game.mode == "win" or (game.village != null and not game.village.raid), "%.0fs, %d K.O., goal %d, mode %s" % [game.stage_t - start_t, game.total_kos, game.goal, game.mode])
	check(id + " never stuck for long", stuck < 8.0, str(snappedf(stuck, 0.1)))
	for h in game.heroes: print("WARRIORS   ", h.d.name, " kos=", h.kos, " hp=", int(h.hp))
	mv = Vector2.ZERO
	await get_tree().create_timer(1.5).timeout
	await shot(id + "_end")
	if game.village:
		check("calm comes back", game.hero.calm)
	else: check("the next stage opens", game.stage_id in game.save.cleared)

var hold_id := ""
var hold_for := 0.0
func holds(id: String) -> bool: return id == hold_id and hold_for > 0.0
func drive(dt: float) -> void:
	hold_for -= dt
	if randf() < dt * 0.25 and game.hero:      # now and then: up, up again, glide
		game.hero.press("jump")
		game.later(0.35, func() -> void: if game.hero: game.hero.press("jump"))
		hold_id = "jump"
		hold_for = 2.2
	t += dt
	btn -= dt
	var h: Node3D = game.hero
	if h == null: return
	var foe: Vector3 = game.pick_target(h.global_position, h.forward(), 5.0 if float(h.d.range) < 5.0 else 9.0, false)
	mv = Vector2.ZERO
	var racing: bool = game.goal >= 0 and game.goal < game.stage.goals.size() and game.stage.goals[game.goal].type == "race"
	if racing: foe = Vector3.INF
	if foe == Vector3.INF or game.goal_wait > 0.0:
		if game.trail.size() > 1:
			var on: Vector2 = game.trail[mini(3, game.trail.size() - 1)]
			var w := Vector3(on.x, 0, on.y) - h.global_position
			w.y = 0.0
			w = w.normalized().rotated(Vector3.UP, -game.cam_yaw)
			mv = Vector2(w.x, w.z)
	if btn > 0.0: return
	btn = 0.12
	for e in game.elites:
		if e.alive() and e.state == "wind" and e.t > 0.55 and e.global_position.distance_to(h.global_position) < 8.0 and randf() < 0.5:
			h.press("dodge")
			return
	if foe == Vector3.INF:
		if game.pick_target(h.global_position, h.forward(), 11.0, false) != Vector3.INF and game.runes.blast <= 0.0: game.rune("blast")
		return
	if h.hp < h.max_hp * 0.35: game.potion()
	var r := randf()
	if h.gauge >= 100.0: h.press("special")
	elif game.broken_near(): h.press("strong")
	elif r < 0.04: h.press("skill")
	elif r < 0.05: game.rune(["blast", "frost", "time"][randi() % 3])
	elif r < 0.0515: game.swap(randi() % game.heroes.size())
	elif h.combo > 1 and r < 0.25: h.press("strong")
	else: h.press("attack")

func h_pos() -> Vector3: return game.hero.global_position

func hold(sec: float) -> void:
	var e: float = game.clock + sec
	while game.clock < e: await get_tree().process_frame

## pictures of the moments worth checking
func looks() -> void:
	game.unlock_all = true
	game.save.party = ["lance", "elyza", "blonde"]
	game.save.potions = 3
	game.hud.pick = "icevein"
	await hold(2.5)
	await shot("a_map")
	game.hud.act("go")
	await hold(0.3)
	await shot("a_team")
	if ids.size() == 1: await fight_looks()
	if "snow" in ids: await snow_looks()
	if "snow" in ids: return
	game.start("bramblehaven")
	await hold(3.5)
	await shot("d_gate")
	for k in [["square", Vector3(0, 0, 14), 0.0], ["market", Vector3(-6, 0, 8), -0.7], ["shrine", Vector3(0, 0, 16), 0.0], ["mill", Vector3(10, 0, 6), 1.2]]:
		game.hero.global_position = game.land.ground(game.land.area_pos(k[0]) + k[1])
		game.cam_yaw = k[2]
		await hold(1.6)
		await shot("d_" + k[0])
	game.hero.global_position = game.land.area_pos("square") + Vector3(0, 0, 12)
	game.cam_yaw = 0.0
	game.village.start_raid()
	await hold(3.6)
	await shot("d_raid")
	await snow_looks()
	print("WARRIORS looks done")

## the fighters, one by one, and the warlord
func fight_looks() -> void:
	game.start("highmere")
	await hold(3.0)
	var at: Vector3 = game.land.area_pos("meadow")
	for i in game.heroes.size(): game.heroes[i].global_position = game.land.ground(at + Vector3(i * 9 - 12, 0, 6))
	game.hero.global_position = at
	await hold(1.0)
	for i in 4:
		game.swap(i)
		game.crowd.clear()
		var h: Node3D = game.hero
		h.global_position = at
		h.max_hp = 9999.0
		h.hp = 9999.0
		game.cam_yaw = h.yaw + 0.5
		for j in 26:
			var q: int = game.crowd.spawn(at + h.forward() * randf_range(2, 9) + Vector3(randf_range(-6, 6), 0, randf_range(-3, 3)), "meadow")
			if q >= 0: game.crowd.set_state(q, 1)
		await hold(0.6)
		h.combo = 3
		h.press("strong")
		await hold(0.34 if h.key != "blonde" else 0.5)
		await shot("b_%s_strong" % h.key)
		await hold(0.8)
		h.gauge = 100.0
		h.press("special")
		await hold(0.6)
		await shot("b_%s_cine" % h.key)
		await hold(0.95)
		await shot("b_%s_ultra" % h.key)
		await hold(1.6)
	game.goal = 2
	game.land.open_gates(1)
	game.land.open_gates(2)
	game.next_goal()
	game.hero.global_position = game.land.area_pos("keep") + Vector3(0, 0, 12)
	game.cam_yaw = 0.0
	await hold(3.0)
	await shot("c_boss")
	for e in game.elites: e.open(3.0)
	await hold(0.4)
	await shot("c_boss_open")
	game.mode = "pause"
	await hold(0.2)
	await shot("c_pause")

func snow_looks() -> void:
	game.start("icevein")
	await hold(3.5)
	await shot("e_start")
	game.hero.global_position = game.land.area_pos("lake") + Vector3(0, 0, 14)
	game.cam_yaw = 0.6
	await hold(2.5)
	await shot("e_lake")

## four pictures of a stage: the start, the middle of the fight, the warlord's court, and from above
func vista(id: String) -> void:
	game.save["all_open"] = true
	game.start(id)
	await hold(3.0)
	await shot(id + "_1")
	var ks: Array = game.stage.areas.keys()
	var mid: String = game.stage.goals[mini(2, game.stage.goals.size() - 1)].at[0]
	var boss: String = ks[ks.size() - 1]
	for q in [[mid, 2], [boss, 3]]:
		var a: Vector3 = game.land.area_pos(q[0])
		game.hero.global_position = game.land.ground(a + Vector3(0, 0, float(game.stage.areas[q[0]].r) * 0.45))
		game.hero.safe_t = 99.0
		game.crowd.fill(q[0], 16)
		game.cam_yaw = 0.0
		game.cam_pitch = -0.1
		game.look_t = 9.0
		await hold(2.2)
		await shot("%s_%d" % [id, q[1]])
	game.set_process(false)
	game.hud.visible = false
	game.camera.global_position = Vector3(20, 150, 215)
	game.camera.look_at(Vector3(0, 10, -10))
	await get_tree().process_frame
	await get_tree().process_frame
	await shot(id + "_4")
	game.set_process(true)
	game.hud.visible = true
	print("WARRIORS vista ", id, " prims ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))

## one overhead picture of a whole stage
func above(id: String) -> void:
	game.save["all_open"] = true
	game.start(id)
	await hold(1.5)
	var lo := Vector2(9999, 9999)
	var hi := -lo
	for k in game.stage.areas:
		var a: Dictionary = game.stage.areas[k]
		lo = lo.min(a.p - Vector2.ONE * float(a.r))
		hi = hi.max(a.p + Vector2.ONE * float(a.r))
	var c := (lo + hi) * 0.5
	var need := maxf((hi.y - lo.y) * 1.05, (hi.x - lo.x) * 0.62) + 30.0
	game.set_process(false)
	game.hud.visible = false
	game.env.fog_enabled = false
	game.camera.fov = 50.0
	game.camera.far = 3000.0
	game.camera.global_position = Vector3(c.x, need * 1.02 + 20.0, c.y + need * 0.52)
	game.camera.look_at(Vector3(c.x, 10, c.y + need * 0.04))
	for i in 3: await get_tree().process_frame
	await shot(id + "_above")
	game.env.fog_enabled = true
	game.set_process(true)
	game.hud.visible = true

## each goal's areas must be open once the goals before it are done, and the warlord shut in until then
func bad_order() -> Array:
	var bad: Array = []
	for id in game.Stages.ORDER:
		var st: Dictionary = game.Stages.STAGES[id]
		for q in st.needs.split(" ", false): if game.Stages.ORDER.find(q) >= game.Stages.ORDER.find(id) or game.Stages.ORDER.find(q) < 0: bad.append(id + " needs " + q)
		for i in st.goals.size():
			var seen := {st.start: true}
			for r in st.areas.size():
				for p in st.paths:
					if not seen.has(p[0]) and not seen.has(p[1]): continue
					var shut := false
					for g in st.gates: if int(g[2]) >= i and (g[0] == p[0] and g[1] == p[1] or g[0] == p[1] and g[1] == p[0]): shut = true
					if not shut:
						seen[p[0]] = true
						seen[p[1]] = true
			for a in st.goals[i].at: if not seen.has(a): bad.append("%s goal %d: %s" % [id, i, a])
			if not st.get("village", false) and i < st.goals.size() - 1 and seen.has(st.goals[-1].at[0]): bad.append("%s: warlord open at goal %d" % [id, i])
	return bad

## what one frame costs: a big fight in the first area, everything timed, then what each part puts on the screen
func bench(id: String) -> void:
	game.save["all_open"] = true
	game.start(id)
	await hold(2.0)
	var ar: String = game.stage.goals[0].at[0]
	game.hero.global_position = game.land.area_pos(ar)
	for i in 3: game.crowd.fill(ar, 30)
	for i in 90: await get_tree().process_frame
	game.prof = {}
	game.prof_on = true
	var fl := {"flora": 0, "grass": 0}
	var n := 0
	var t0: float = game.stage_t
	while game.stage_t - t0 < 14.0 and game.mode == "play":
		await get_tree().process_frame
		game.hero.safe_t = 9.0
		drive(get_process_delta_time())
		n += 1
	game.prof_on = false
	var s := ""
	var tot := 0.0
	for k in game.prof:
		tot += game.prof[k] / float(n)
		s += "%s %d  " % [k, game.prof[k] / n]
	print("WARRIORS bench ", id, " script us/frame: total ", int(tot), " | ", s, "| soldiers ", game.crowd.n_alive, " solids ", game.land.solids.size())
	if DisplayServer.get_name() == "headless": return
	game.set_process(false)
	var count := func() -> Array:
		for i in 3: await get_tree().process_frame
		return [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
	var full: Array = await count.call()
	print("WARRIORS bench ", id, " triangles ", full[0], " draws ", full[1])
	var parts := {"crowd": [game.crowd], "flora": [game.flora], "grass": [game.grass], "land": [game.land], "hud": [game.hud], "heroes": game.heroes, "captains": game.elites, "vfx": [game.vfx]}
	for m in game.field.get_children(): if m not in parts.crowd + parts.flora + parts.grass + parts.land + parts.heroes + parts.captains + parts.vfx and m is Node3D: parts[String(m.name)] = [m]
	for k in parts: parts[k] = parts[k].filter(func(o): return o != null)
	var rows: Array = []
	for k in parts:
		var was: Array = []
		for o in parts[k]:
			was.append(o.visible)
			o.visible = false
		var c: Array = await count.call()
		for i in was.size(): parts[k][i].visible = was[i]
		if full[0] - c[0] > 1500 or full[1] - c[1] > 3: rows.append([full[0] - c[0], full[1] - c[1], k])
	# and what each costs in time (hide it, draw 12 frames, compare)
	var ms := func() -> float:
		for i in 3: await get_tree().process_frame
		var a := Time.get_ticks_usec()
		for i in 12: await get_tree().process_frame
		return (Time.get_ticks_usec() - a) / 12000.0
	game.level = 0
	game.fit_picture()
	var base: float = await ms.call()
	print("WARRIORS bench ", id, " smallest picture: ", snappedf(base, 0.1), " ms a frame")
	parts["props"] = []
	for k in parts.keys(): if k.begins_with("Prop_") or k.begins_with("Landmark"): parts["props"] += parts[k]
	parts["edge"] = parts.get("Edge", [])
	for k in ["crowd", "flora", "grass", "land", "hud", "heroes", "captains", "vfx", "props", "edge"]:
		var was: Array = []
		for o in parts[k]:
			was.append(o.visible)
			o.visible = false
		print("WARRIORS bench ", id, "   without ", k, ": ", snappedf(base - await ms.call(), 0.1), " ms saved")
		for i in was.size(): parts[k][i].visible = was[i]
	game.env.background_mode = Environment.BG_COLOR
	print("WARRIORS bench ", id, "   without sky: ", snappedf(base - await ms.call(), 0.1), " ms saved")
	game.env.background_mode = Environment.BG_SKY
	rows.sort_custom(func(a, b): return a[0] > b[0])
	for r in rows.slice(0, 5): print("WARRIORS bench ", id, "   ", r[2], ": ", r[0], " triangles, ", r[1], " draws")
	game.set_process(true)
	await shot("bench_" + id)

## the slowest single frame (whole script time, ms) around the moments a phone chokes on
var seen_ms: Array = []
func _slow(label: String, secs: float) -> void:
	var worst: Array = []
	var a := Time.get_ticks_usec()
	var t0 := 0.0
	var peak := 0
	while t0 < secs:
		await get_tree().process_frame
		var b := Time.get_ticks_usec()
		worst.append((b - a) / 1000.0)
		a = b
		t0 += get_process_delta_time()
		peak = maxi(peak, game.vfx.get_child_count())
	worst.sort()
	var sum := 0.0
	for w in worst: sum += w
	print("WARRIORS spike %-28s slowest frame %.1f ms, then %.1f %.1f, average %.2f, effects at once %d" % [label, worst[-1], worst[-2], worst[-3], sum / worst.size(), peak])

func spikes(id: String) -> void:
	game.save["all_open"] = true
	game.start(id)
	await hold(3.0)
	await _slow("nothing much", 2.0)
	for h in game.heroes:
		game.hero = h
		var ar: String = game.stage.goals[0].at[0]
		h.global_position = game.land.area_pos(ar)
		for i in 3: game.crowd.fill(ar, 30)
		await hold(1.0)
		h.gauge = 100.0
		h.safe_t = 9.0
		h.press("special")
		await _slow("special " + h.key, 4.0)
	game.hero.safe_t = 99.0
	game.rune("blast")
	await _slow("bomb", 2.0)
	game.goal_kos = 9999
	await _slow("first mission done", 5.0)
	for e in game.elites.duplicate():
		game.hero.global_position = e.global_position + Vector3(2, 0, 0)
		game.crowd.fill(e.area, 20)
		await hold(0.5)
		e.hp = 1.0
		e.hurt(50.0, game.hero.global_position, game.hero)
		await _slow("captain falls, area taken", 5.0)
