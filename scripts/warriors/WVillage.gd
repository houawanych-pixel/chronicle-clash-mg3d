extends Node3D
## Bramblehaven: calm first. Walk about, talk, buy things. Then raiders pour into the streets, everybody runs indoors
## and it is a battle; win and the calm comes back.
const Folk = preload("res://scripts/warriors/WFolk.gd")
var game: Node3D
var folk: Array = []
var raid := false
var calm_t := 0.0
var near: Node3D = null
var talk: Node3D = null
var walls: Array = []          # houses, for the camera: [Vector2, r, top]
var lamps: Array = []
var bell: Vector3
var warned := false

const WHO := [
	{"id": "elder", "name": "ELDER MAREN", "body": "eliza", "skin": "folk_moss", "at": Vector2(-3, 5), "yaw": 2.6, "clip": "ual_fold_arms",
		"lines": ["Welcome to Bramblehaven, travelers. It's quiet here. We like it that way.", "Scouts were seen past the mill this morning. I pray it's nothing.", "If the bell rings, get everyone indoors. Can we count on you?"],
		"after": ["You saved every one of us. Bramblehaven won't forget it.", "Ring the bell by the shrine if you ever want to drill the watch."]},
	{"id": "smith", "name": "BRAN THE SMITH", "body": "blonde_lance", "skin": "folk_brown", "shop": "smith", "at": Vector2(66, 0), "yaw": 3.3, "h": 1.85, "clip": "ual_chop", "rate": 0.8, "lines": ["Steel's hot. Let me put an edge on that."]},
	{"id": "apothecary", "name": "WILLA, APOTHECARY", "body": "eliza", "skin": "folk_rose", "shop": "potions", "at": Vector2(82, 2), "yaw": 2.9, "clip": "ual_interact", "rate": 0.6, "lines": ["Bitter, but it works. How many?"]},
	{"id": "keeper", "name": "SHRINE KEEPER", "body": "eliza", "skin": "folk_amber", "shop": "shrine", "at": Vector2(4, -66), "yaw": 3.6, "clip": "ual_fold_arms", "lines": ["The shrine listens. Offer, and it answers."]},
	{"id": "miller", "name": "OSK THE MILLER", "body": "blonde_lance", "skin": "folk_green", "at": Vector2(-78, -4), "yaw": 1.0, "clip": "ual_harvest", "rate": 0.7, "lines": ["Wind's good today. Bread by evening.", "My grandfather built this lane. Every stone.", "You swing that thing for a living? I'd rather swing a scythe."]},
	{"id": "gardener", "name": "PIPPA", "body": "eliza", "skin": "folk_rose", "at": Vector2(-15, 24), "h": 1.6, "clip": "ual_water", "rate": 0.7, "lines": ["The brambles only bloom when it's peaceful. Look at them now!", "Elyza is so pretty. Is she really a star mage?"]},
	{"id": "farmer", "name": "TOLLER", "body": "blonde_lance", "skin": "folk_brown", "at": Vector2(-66, 14), "clip": "ual_plant", "rate": 0.6, "lines": ["Turnips. Always turnips.", "Heard fighting up in Highmere. Glad it's over."]},
	{"id": "walker1", "name": "JESSA", "body": "eliza", "skin": "folk_amber", "at": Vector2(12, 20), "walk": [Vector2(12, 20), Vector2(40, 10), Vector2(64, 12), Vector2(30, 13), Vector2(4, 28)], "lines": ["Market day! Bran's prices are up again.", "Smell that? Fresh bread from Mill Lane."]},
	{"id": "walker2", "name": "HOB", "body": "blonde_lance", "skin": "folk_green", "at": Vector2(-20, 6), "walk": [Vector2(-20, 6), Vector2(-46, 6), Vector2(-70, 8), Vector2(-30, 12), Vector2(-6, -8), Vector2(0, -36)], "lines": ["Evening stroll. Mill to the shrine and back, every day.", "Quiet, isn't it? That's the best part."]},
	{"id": "chat1", "name": "NELL", "body": "eliza", "skin": "folk_moss", "at": Vector2(14, -4), "yaw": 1.2, "clip": "ual_talk", "lines": ["We were just talking about you!", "They say the north is all ice. Frostcrown, brrr."]},
	{"id": "chat2", "name": "DARO", "body": "lance", "at": Vector2(15.4, -4.6), "yaw": 4.3, "clip": "ual_nod", "lines": ["The Winter Warlord hasn't lost a battle yet. Yet.", "If you go north, bring potions."]},
]

func setup(g: Node3D) -> void:
	game = g
	_build()
	var kit: Array = walls
	for d0 in WHO:
		var d: Dictionary = d0.duplicate()
		var best := Vector3.ZERO
		var bd := 1e9
		for w in kit:
			var l: float = (w[0] as Vector2).distance_to(d.at)
			if l < bd:
				bd = l
				best = Vector3(w[0].x, 0, w[0].y)
		d["safe"] = game.land.ground(best)
		var f := Folk.new()
		add_child(f)
		f.setup(game, d, Vector3(d.at.x, 0, d.at.y))
		folk.append(f)
	for h in game.heroes: h.calm = true
	game.hud.say("elyza", "It's so peaceful here. Let's look around, Lance.")

func _build() -> void:
	var kit: Node3D = (load("res://assets/village/village_kit.glb") as PackedScene).instantiate()
	var ms: Array = kit.find_children("*", "MeshInstance3D", true, false)
	ms.sort_custom(func(a, b): return String(a.name) < String(b.name))
	var st: Dictionary = game.stage
	var n := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for k in st.areas:
		var a: Dictionary = st.areas[k]
		if k == "gate": continue
		var ways: Array = []
		for p in st.paths:
			if p[0] == k: ways.append((st.areas[p[1]].p - a.p).angle())
			elif p[1] == k: ways.append((st.areas[p[0]].p - a.p).angle())
		var cnt := int(TAU * float(a.r) / 11.6)
		for i in cnt:
			var an := TAU * i / cnt + rng.randf_range(-0.06, 0.06)
			var clear := true
			for w in ways: if absf(wrapf(an - w, -PI, PI)) < 13.0 / float(a.r): clear = false
			if not clear: continue
			_house(ms[n % ms.size()], a.p + Vector2.from_angle(an) * (float(a.r) + 1.0), a.p, rng)
			n += 1
	# houses along the streets
	for p in st.paths:
		var a: Dictionary = st.areas[p[0]]
		var b: Dictionary = st.areas[p[1]]
		var ab: Vector2 = b.p - a.p
		var from := (float(a.r) + 6.0) / ab.length()
		var to := 1.0 - (float(b.r) + 6.0) / ab.length()
		if to < from: continue
		var runs := maxi(1, int((to - from) * ab.length() / 12.0) + 1)
		for q in runs * 2:
			var s := -1.0 if q % 2 == 0 else 1.0
			var c: Vector2 = a.p + ab * (from if runs == 1 else lerpf(from, to, float(q / 2) / (runs - 1)))
			_house(ms[n % ms.size()], c + ab.normalized().orthogonal() * s * (float(p[2]) + 3.0), c, rng)
			n += 1
	var fr: Node3D = (load("res://assets/frogtown/frog_props.glb") as PackedScene).instantiate()
	var prop := func(nm: String, at: Vector2, yaw: float, k: float, solid: float) -> Node3D:
		var m := fr.find_child(nm, true, false) as MeshInstance3D
		var mi := MeshInstance3D.new()
		mi.mesh = m.mesh
		for i in m.get_surface_override_material_count(): if m.get_surface_override_material(i): mi.set_surface_override_material(i, m.get_surface_override_material(i))
		add_child(mi)
		mi.position = game.land.ground(Vector3(at.x, 0, at.y))
		mi.rotation.y = yaw
		mi.scale = Vector3.ONE * k
		if solid > 0.0: game.land.solids.append([at, solid])
		return mi
	prop.call("market_stall", Vector2(66, -2.6), 0.15, 1.15, 1.7)
	prop.call("market_stall", Vector2(82, -0.6), -0.25, 1.15, 1.7)
	prop.call("market_stall", Vector2(76, 20), 3.0, 1.15, 1.7)
	prop.call("request_board", Vector2(-9, 30), 2.9, 1.0, 1.2)
	prop.call("exit_gate", Vector2(0, 74), 0.0, 1.15, 0.0)
	bell = game.land.ground(Vector3(-9, 0, -60))
	prop.call("council_drum", Vector2(-9, -60), 0.4, 1.2, 1.2)
	var i := 0
	for q in [Vector2(-13, 0), Vector2(13, 12), Vector2(-5, -14), Vector2(8, 36), Vector2(-38, 1), Vector2(-60, -8), Vector2(40, 17), Vector2(60, 20), Vector2(88, 14), Vector2(6, -44), Vector2(-7, -34), Vector2(-7, 58)]:
		prop.call("lantern_post", q, i * 1.7, 1.15, 0.25)
		i += 1
	# the well of light in the square
	var pad: Node3D = (load("res://assets/ruin3/crystal_pad.glb") as PackedScene).instantiate()
	add_child(pad)
	pad.position = game.land.ground(Vector3(0, 0, 14))
	pad.scale = Vector3.ONE * 1.2
	var pad2: Node3D = (load("res://assets/ruin3/crystal_pad.glb") as PackedScene).instantiate()
	add_child(pad2)
	pad2.position = game.land.ground(Vector3(0, 0, -70))
	pad2.scale = Vector3.ONE * 2.0
	fr.free()
	kit.free()

func _house(m: MeshInstance3D, at: Vector2, face: Vector2, rng: RandomNumberGenerator) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m.mesh
	add_child(mi)
	var bx := m.mesh.get_aabb()
	var k := rng.randf_range(62.0, 72.0)
	mi.scale = Vector3.ONE * k
	var d := face - at
	mi.rotation.y = atan2(d.x, d.y) + rng.randf_range(-0.12, 0.12)
	mi.position = game.land.ground(Vector3(at.x, 0, at.y)) - Vector3.UP * (bx.position.y * k + 0.25)
	var r := maxf(bx.size.x, bx.size.z) * k * 0.5
	game.land.solids.append([at, r * 0.92])
	walls.append([at, r, bx.size.y * k])

func clear_view(focus: Vector3, eye: Vector3) -> Vector3:
	for i in 8:
		var q := focus.lerp(eye, (i + 1) / 8.0)
		for w in walls:
			if q.y - game.land.height(q.x, q.z) < w[2] and Vector2(q.x, q.z).distance_to(w[0]) < w[1] * 0.95: return focus.lerp(eye, maxf(0.28, i / 8.0))
	return eye

func tick(dt: float) -> void:
	for f in folk: f.tick(dt, raid, talk == f)
	if raid: return
	near = null
	var bd := 3.4
	for f in folk:
		var d: float = f.global_position.distance_to(game.hero.global_position)
		if d < bd:
			bd = d
			near = f
	if game.mode != "play": return
	calm_t += dt
	# trouble comes by itself once, after the village has had time to breathe
	if game.stage_id not in game.save.cleared:
		if calm_t > 75.0 and not warned:
			warned = true
			game.hud.say("elder", "Do you hear that? Horns, past the mill...")
			game.sfx("mission_alert", -16.0)
		if calm_t > 84.0: start_raid()

func at_bell() -> bool: return not raid and bell.distance_to(game.hero.global_position) < 4.0
func at_exit() -> bool: return not raid and game.hero.global_position.z > 84.0

func use() -> void:
	if near:
		talk = near
		game.mode = "talk"
		game.hud.open_talk(near)
	elif at_bell(): start_raid()
	elif at_exit(): game.to_map()

func close() -> void:
	talk = null
	game.mode = "play"

func start_raid() -> void:
	if raid: return
	raid = true
	talk = null
	game.mode = "play"
	game.goal = -1
	game.taken.clear()
	for h in game.heroes: h.calm = false
	game.light("autumn", true)
	game.song("battle")
	for a in ["square", "mill", "market"]: game.crowd.fill(a, int(game.pop * 0.9))
	game.next_goal()

func calm_again() -> void:
	raid = false
	calm_t = 0.0
	for i in game.crowd.cap:
		if game.crowd.st[i] not in [0, 7]:
			game.crowd.hp[i] = 0.0
			game.crowd.set_state(i, 6)
			game.crowd.vel[i] = Vector3(randf() - 0.5, 1.6, randf() - 0.5) * 6.0
	game.crowd.waiting.clear()
	for h in game.heroes:
		h.calm = true
		h.hp = h.max_hp
	game.light("autumn")
	game.song("village")
	game.sfx("victory", -4.0)
	game.goal = -1
	game.hud.banner("THE VILLAGE IS SAFE", "CALM RETURNS")
	game.hud.say("elder", "It's over. You can come out, everyone. Thank you, all of you.")
