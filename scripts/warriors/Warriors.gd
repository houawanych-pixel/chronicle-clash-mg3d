extends Node3D
## CHRONICLE CLASH: the one game. World map -> pick your fighters -> battle zones and the village between them.
## Plays like the Warriors games: one of you against an army, posts to take, captains, a warlord at the end.
const Stages = preload("res://scripts/warriors/WStages.gd")
const Roster = preload("res://scripts/warriors/WRoster.gd")
const Land = preload("res://scripts/warriors/WLand.gd")
const Flora = preload("res://scripts/warriors/WFlora.gd")
const Grass = preload("res://scripts/cc/wilds/wild_grass.gd")
const Crowd = preload("res://scripts/warriors/WCrowd.gd")
const Hero = preload("res://scripts/warriors/WHero.gd")
const Elite = preload("res://scripts/warriors/WElite.gd")
const Vfx = preload("res://scripts/warriors/WVfx.gd")
const Hud = preload("res://scripts/warriors/WHud.gd")
const Village = preload("res://scripts/warriors/WVillage.gd")
const Arms = preload("res://scripts/warriors/WArms.gd")
const Biomes = preload("res://scripts/warriors/WBiomes.gd")
const Hazard = preload("res://scripts/warriors/WHazard.gd")
const PROPS := "res://scripts/warriors/WProps.gd"
const FxScript = preload("res://scripts/citadel/Fx.gd")
const Clips = preload("res://scripts/citadel/ClipPlayer.gd")
const SAVE := "user://warriors.json"
var phone := false
var autotest: Node = null
var mode := "map"               # map team play talk pause win dead
var clock := 0.0
var save := {"cleared": [], "coins": 0, "up_hp": 0, "up_atk": 0, "up_sp": 0, "potions": 3, "party": ["lance", "elyza"], "best": {}}
var stage_id := ""
var stage: Dictionary
var clips: RefCounted
var fx: RefCounted
var vfx: Node3D
var land: Node3D
var grass: Node3D
var flora: Node3D
var crowd: Node3D
var village: Node3D
var field: Node3D                # everything of the running stage
var heroes: Array = []
var hero: Node3D
var elites: Array = []
var camera: Camera3D
var env: Environment
var sun: DirectionalLight3D
var hud: Control
var cam_yaw := 0.0
var cam_pitch := -0.24
var cam_at := Vector3.ZERO
var cam_dist := 6.4
var look_t := 0.0
var shake := 0.0
var cine := {}                   # a short camera move: {t, len, from}
var goal := -1
var goal_kos := 0
var goal_wait := 0.0
var taken: Array = []            # areas whose captain fell
var total_kos := 0
var stage_t := 0.0
var foe_hp := 1.0
var foe_dmg := 1.0
var max_swings := 4
var pop := 34.0
var flurry_foe: Node3D
var runes := {"blast": 0.0, "frost": 0.0, "time": 0.0}
const RUNE_CD := {"blast": 9.0, "frost": 13.0, "time": 18.0}
var delayed: Array = []          # [seconds, Callable]
var drones: Array = []
var beams: Array = []
var reward := 0
var music: AudioStreamPlayer
var music_name := ""
var voices: Array = []
var bank := {}
var spark: Texture2D
var smash_cd := 0.0
var hazard: Node3D
var goal_t := 0.0
var goal_call := 0.0
var unlock_all := false

func url(word: String) -> bool:
	if OS.has_feature("web"): return str(JavaScriptBridge.eval("location.search", true)).contains(word)
	return ("--" + word) in OS.get_cmdline_user_args()

func _ready() -> void:
	# the older stages keep their own links (?village, ?isles ..)
	for w in ["classic", "frogtown", "village", "forest", "trials", "wilds", "world", "arena", "isles", "citadel", "autotest", "foliage-test", "isles-test"]:
		if url(w):
			get_tree().change_scene_to_file.call_deferred("res://scenes/citadel.tscn")
			set_process(false)
			return
	phone = not url("full") and (url("lite") or OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("mobile") or DisplayServer.is_touchscreen_available())
	unlock_all = url("unlockall")
	prof_on = url("speedtest")
	pop = 22.0 if phone else 34.0
	if FileAccess.file_exists(SAVE):
		var o: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if o is Dictionary: save.merge(o, true)
	if phone:
		level = clampi(int(save.get("level", 2)), 0, 4)
		Engine.max_fps = 60                  # a 120 Hz screen would ask for twice the work
		Engine.physics_ticks_per_second = 10 # nothing here uses the physics engine
		get_viewport().size_changed.connect(fit_picture)
	fit_picture.call_deferred()
	clips = Clips.new()
	clips.load_file("res://assets/anim/clips.json")
	fx = FxScript.new(self)
	_world()
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.game = self
	layer.add_child(hud)
	music = AudioStreamPlayer.new()
	add_child(music)
	for i in 14:
		var a := AudioStreamPlayer.new()
		add_child(a)
		voices.append(a)
	song("map")
	for id in Stages.ORDER:      # ?stage=eclipse goes straight there
		if url("stage=" + id):
			unlock_all = true
			start.call_deferred(id)
	if url("warriors-test") or " ".join(OS.get_cmdline_user_args()).contains("--warriors-test"):
		autotest = load("res://scripts/warriors/WTest.gd").new()
		autotest.game = self
		add_child(autotest)

func _world() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_density = 1.0
	env.fog_depth_begin = 60.0
	env.fog_depth_end = 1500.0
	env.fog_sky_affect = 0.2
	if not phone and not OS.has_feature("web"):
		env.glow_enabled = true
		env.glow_intensity = 0.35
		env.glow_bloom = 0.02
		env.glow_hdr_threshold = 1.1
		env.adjustment_enabled = true
		env.adjustment_saturation = 1.08
		env.adjustment_contrast = 1.04
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = not phone
	sun.directional_shadow_max_distance = 55.0
	add_child(sun)
	camera = Camera3D.new()
	camera.fov = 60
	camera.far = 2400
	add_child(camera)
	camera.current = true

## sky, sun and air for each land; raid: the village under attack
func light(kind: String, raid := false) -> void:
	var s := env.sky.sky_material as ProceduralSkyMaterial
	var B: Dictionary = Biomes.of(kind)
	var L: Array = B.sky
	if raid: L = [Color("4a3355"), Color("e08a52"), Color("ff9a5c"), 1.15, Color(0.62, 0.40, 0.34), Vector3(-16, -60, 0), 0.42]
	s.sky_top_color = L[0]
	s.sky_horizon_color = L[1]
	s.ground_horizon_color = L[1].darkened(0.15)
	s.ground_bottom_color = L[1].darkened(0.4)
	sun.light_color = L[2]
	sun.light_energy = L[3]
	env.fog_light_color = L[4]
	sun.rotation_degrees = L[5]
	env.ambient_light_energy = L[6]
	env.fog_depth_begin = B.fog[0]
	env.fog_depth_end = B.fog[1]
	s.sky_cover = _stars() if B.get("stars", false) else null
	s.sun_angle_max = 20.0
	env.tonemap_exposure = 0.86 if not phone else 1.02

# ---------------------------------------------------------------- stages

func unlocked(id: String) -> bool:
	var n: String = Stages.STAGES[id].needs
	if n == "" or unlock_all or save.get("all_open", false): return true
	for q in n.split(" "): if q not in save.cleared: return false
	return true

func start(id: String) -> void:
	leave()
	stage_id = id
	stage = Stages.STAGES[id]
	field = Node3D.new()
	add_child(field)
	light(stage.biome)
	land = Land.new()
	field.add_child(land)
	land.lite = phone
	land.build(stage)
	foe_hp = {"EASY": 1.0, "VILLAGE": 1.15, "EVEN": 1.25, "TOUGH": 1.45, "INCREDIBLE": 1.7, "IMPOSSIBLE": 1.95, "INVINCIBLE": 2.08, "BEYOND": 2.2}[stage.level]
	foe_dmg = {"EASY": 0.8, "VILLAGE": 0.85, "EVEN": 0.9, "TOUGH": 1.0, "INCREDIBLE": 1.1, "IMPOSSIBLE": 1.2, "INVINCIBLE": 1.25, "BEYOND": 1.3}[stage.level]
	max_swings = 4 if stage.level in ["EASY", "VILLAGE", "EVEN"] else 6
	flora = Flora.new()
	flora.biome = stage.biome
	flora.lite = phone
	field.add_child(flora)
	flora.dress()
	var B: Dictionary = Biomes.of(stage.biome)
	if B.has("grass"):
		grass = Grass.new()
		grass.land = land
		grass.lite = phone
		field.add_child(grass)
		grass._mat.set_shader_parameter("root_col", B.grass[0])
		grass._mat.set_shader_parameter("tip_col", B.grass[1])
	hazard = Hazard.new()
	field.add_child(hazard)
	vfx = Vfx.new()
	field.add_child(vfx)
	vfx.setup(self)
	crowd = Crowd.new()
	field.add_child(crowd)
	crowd.setup(self, 72 if phone else 150, stage.tint)
	heroes.clear()
	elites.clear()
	taken.clear()
	delayed.clear()
	drones.clear()
	beams.clear()
	for k in runes: runes[k] = 0.0
	total_kos = 0
	stage_t = 0.0
	reward = 0
	var at: Vector3 = land.area_pos(stage.start)
	var party: Array = save.party.filter(func(k): return k in Hero.Roster.ORDER).slice(0, 2)      # you and one friend
	for k in Hero.Roster.ORDER: if party.size() < 2 and k not in party: party.append(k)
	for i in party.size():
		var h := Hero.new()
		field.add_child(h)
		h.setup(self, party[i])
		h.global_position = land.ground(at + Vector3((i % 2) * 2.6 - 1.3, 0, i * 1.5))
		heroes.append(h)
	hero = heroes[0]
	hero.gauge = 40.0 + 10.0 * save.up_sp
	save.potions = maxi(2, int(save.potions))
	if flora: flora.begin(land, hero)
	if grass: grass.focus = hero
	cam_yaw = 0.0
	cam_at = hero.global_position
	hazard.setup(self, stage.get("hazard", {}), stage.biome)
	_muster()
	_scenery()
	fit_picture()
	gov_t = -3.0
	if phone: vfx.warm(hero.global_position)
	mode = "play"
	hud.on_stage()
	goal = -1
	if stage.get("village", false):
		village = Village.new()
		field.add_child(village)
		village.setup(self)
		song("village")
	else:
		song("battle")
		for a in stage.areas:
			if stage.areas[a].has("pop") and _reach(a): crowd.fill(a, int(pop * float(stage.areas[a].pop)))
		next_goal()

func leave() -> void:
	Engine.time_scale = 1.0
	if field: field.queue_free()
	field = null
	land = null
	grass = null
	flora = null
	crowd = null
	village = null
	vfx = null
	hazard = null
	hero = null
	heroes.clear()
	elites.clear()
	cine = {}

func to_map() -> void:
	leave()
	mode = "map"
	song("map")

func store() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(save))

## banners on the posts, ruins behind the warlord's gate, boulders and brush broken off along the cliffs
func _scenery() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(stage_id)
	var kit: bool = not OS.has_feature("web") and not phone
	_props(rng)
	if Biomes.of(stage.biome).has("walls"): _city(rng)
	var names: Array = ["rock_1", "rock_2", "rock_3", "rock_4", "rock_5"] if kit else ["rock"]
	var by := {}
	for i in 5200:
		var x := rng.randf_range(-170, 170)
		var z := rng.randf_range(-170, 170)
		var d: float = land.outside(x, z)
		if d < 0.6 or d > 5.0 or rng.randf() > 0.42 or land.B.has("walls") or not land.B.get("rocks", true) or land._shore(x, z) > 0.3: continue
		var nm: String = names[rng.randi() % names.size()]
		var sc := rng.randf_range(1.0, 2.6) * (1.5 if rng.randf() < 0.12 else 1.0)
		if not by.has(nm): by[nm] = []
		by[nm].append(Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))).scaled(Vector3(sc * rng.randf_range(0.9, 1.4), sc * rng.randf_range(0.8, 1.5), sc)), Vector3(x, land.height(x, z) - sc * 0.35, z)))
	for nm in by:
		if nm == "rock": flora._mm(field, "Edge", by[nm], Flora.rock_mesh(), 0.0, 0.0)
		else: for pt in Flora.asset(nm).get("parts", []):
			var px: Transform3D = pt[1]
			flora._mm(field, "Edge_" + nm, (by[nm] as Array).map(func(q: Transform3D): return q * px), pt[0], 0.0, 0.0, false)
	for k in stage.areas:
		var a: Dictionary = stage.areas[k]
		if a.has("outpost"): _post(k, a)
		if not phone and a.has("boss") and stage.biome in ["meadow", "snow"]:
			var c: Node3D = (load("res://assets/ruin3/skycitadel.glb") as PackedScene).instantiate()
			field.add_child(c)
			c.scale = Vector3.ONE * 0.8
			c.position = Vector3(a.p.x, float(a.y) + 4.0, a.p.y - 118.0)
			for m: MeshInstance3D in c.find_children("*", "MeshInstance3D", true, false): m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## each land's own scenery (WProps): on the open ground, along the cliffs, up on them, and giants on the horizon
func _props(rng: RandomNumberGenerator) -> void:
	if not ResourceLoader.exists(PROPS): return
	var P: GDScript = load("res://scripts/warriors/WProps2.gd")      # knows both kits
	var B: Dictionary = Biomes.of(stage.biome)
	for q in B.props:
		var want: int = int(q[1] * (0.55 if phone else 1.0))
		var xs: Array = []
		var used: Array = []
		for tr in want * 40:
			if xs.size() >= want: break
			var x := rng.randf_range(-168, 168)
			var z := rng.randf_range(-168, 168)
			var d: float = land.outside(x, z)
			var h: float = land.height(x, z)
			var on_road: float = land._at(land.rs, x, z)
			var fit := false
			match q[2]:
				"in": fit = d < -1.6 and d > -9.0 and (on_road < 0.25 or B.has("walls"))
				"edge": fit = d > -1.8 and d < 1.0
				"out": fit = d > 7.0 and d < 60.0 and land.slope(x, z) < 1.1 and (land._shore(x, z) < 0.1)
				"low": fit = d < 6.0 and d > -5.0 and h < land.water_y + 1.6 and h > land.water_y - 0.5
			if not fit: continue
			if q[0] in ["reeds", "lily"] and absf(h - land.water_y) > (0.7 if q[0] == "reeds" else 0.45): continue
			if q[0] == "lily" and h > land.water_y - 0.08: continue
			var at := Vector2(x, z)
			var near := false
			for u in used: if at.distance_to(u) < 2.0 + float(q[4]) * 3.0: near = true
			for g in land.gates: if at.distance_to(g.c) < 11.0: near = true
			if at.distance_to(stage.areas[stage.start].p) < 8.0: near = true
			if float(q[4]) > 0.0 and d < 1.5 and _road_gap(at) < 3.6 + float(q[4]): near = true
			if near: continue
			used.append(at)
			var sc: float = q[3] * rng.randf_range(0.82, 1.22)
			var yaw := rng.randf() * TAU
			if q[2] == "edge" and q[0] in ["banner_pole", "statue"]:      # face the street
				yaw = atan2(land.outside(x - 1, z) - land.outside(x + 1, z), land.outside(x, z - 1) - land.outside(x, z + 1))
			xs.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(x, (land.water_y + 0.03) if q[0] == "lily" else h - 0.06, z)))
			if float(q[4]) > 0.0 and d < 1.5: land.solids.append([at, float(q[4]) * sc])
		if xs.is_empty(): continue
		# on phones each kind is split by 96 m square, so only what is near and in view is drawn
		var by := {}
		for x: Transform3D in xs:
			var c := Vector2i(floori(x.origin.x / 96.0), floori(x.origin.z / 96.0)) if phone else Vector2i.ZERO
			if not by.has(c): by[c] = []
			by[c].append(x)
		for c in by:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = P.prop(q[0])
			mm.instance_count = by[c].size()
			for i in by[c].size(): mm.set_instance_transform(i, by[c][i])
			var mi := MultiMeshInstance3D.new()
			mi.name = "Prop_%s_%d_%d" % [q[0], c.x, c.y]
			mi.multimesh = mm
			if phone: mi.visibility_range_end = 135.0 if q[2] != "out" else 200.0
			if phone or q[2] == "out": mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			field.add_child(mi)
	land._ways()
	if B.has("ceiling"): _cave(rng, P, float(B.ceiling))
	for f in B.far:
		var a := deg_to_rad(float(f[1]))
		var x := sin(a) * float(f[2])
		var z := -cos(a) * float(f[2])
		var n: Node3D = P.landmark(f[0])
		field.add_child(n)
		n.position = Vector3(x, (maxf(land.water_y, 0.0) + (float(f[3]) if f[0] == "broken_moon" else 0.0)) if f[0] in ["fleet", "broken_moon", "drowned_towers", "sun_ring"] else ( land.far_h.call(x, z) + float(f[3]) - 6.0), z)
		n.rotation.y = -a
		n.scale = Vector3.ONE * float(f[4])

## metres to the middle of the nearest path: nothing solid may stand there
func _road_gap(at: Vector2) -> float:
	var best := 999.0
	for l in stage.paths:
		var a: Vector2 = stage.areas[l[0]].p
		best = minf(best, at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, stage.areas[l[1]].p)))
	return best

## a roof of rock overhead, hung with stone and lit crystal
func _cave(rng: RandomNumberGenerator, P: GDScript, y: float) -> void:
	var hh := func(x: float, z: float) -> float: return maxf(y + land.crag.get_noise_2d(x * 1.3, z * 1.3) * 26.0, land.height(x, z) + 6.0 if land.outside(x, z) < 20.0 else 0.0)
	field.add_child(P.ceiling(420.0, hh))
	for q in [["stalactite", 90, 2.6], ["geode", 34, 1.6]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = P.prop(q[0])
		mm.instance_count = q[1]
		for i in int(q[1]):
			var x := rng.randf_range(-165, 165)
			var z := rng.randf_range(-165, 165)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * float(q[2]) * rng.randf_range(0.7, 1.5))
			if q[0] == "geode": b = Basis(Vector3.RIGHT, PI) * b
			mm.set_instance_transform(i, Transform3D(b, Vector3(x, hh.call(x, z) + 1.0, z)))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		field.add_child(mi)

## a walled city: curtain walls and towers follow the edge of the streets, rooftops behind them
func _city(rng: RandomNumberGenerator) -> void:
	if ResourceLoader.exists(PROPS):
		var P: GDScript = load(PROPS)
		var hh := func(x: float, z: float) -> float: return land.height(x, z)
		var tw: ArrayMesh = P.tower(15.0, 3.0, land.B.walls)
		var spots: Array = []
		for l in land.rim(1.4):
			field.add_child(P.wall(l, hh, land.B.walls))
			for i in range(0, l.size() - 1, 13): spots.append(Transform3D(Basis(Vector3.UP, i), Vector3(l[i].x, land.height(l[i].x, l[i].y) - 1.0, l[i].y)))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = tw
		mm.instance_count = spots.size()
		for i in spots.size(): mm.set_instance_transform(i, spots[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		field.add_child(mi)
	if land.B.walls != "castle": return
	var kit: Node3D = (load("res://assets/village/village_kit.glb") as PackedScene).instantiate()
	var ms: Array = kit.find_children("*", "MeshInstance3D", true, false)
	var by: Array = []
	for m in ms: by.append([])
	var used: Array = []
	for tr in 3000:
		if used.size() >= (70 if phone else 150): break
		var at := Vector2(rng.randf_range(-175, 175), rng.randf_range(-175, 175))
		var d: float = land.outside(at.x, at.y)
		if d < 9.0 or d > 46.0: continue
		var near := false
		for u in used: if at.distance_to(u) < 11.0: near = true
		if near: continue
		used.append(at)
		var i := rng.randi() % ms.size()
		var k := rng.randf_range(66.0, 92.0)
		by[i].append(Transform3D(Basis(Vector3.UP, rng.randi() % 4 * PI * 0.5 + rng.randf_range(-0.2, 0.2)).scaled(Vector3.ONE * k), Vector3(at.x, land.height(at.x, at.y) - (ms[i].mesh as Mesh).get_aabb().position.y * k - 0.4, at.y)))
	for i in ms.size():
		if by[i].is_empty(): continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = ms[i].mesh
		mm.instance_count = by[i].size()
		for j in by[i].size(): mm.set_instance_transform(j, by[i][j])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		field.add_child(mi)
	kit.free()

func _stars() -> Texture2D:
	var im := Image.create(2048, 1024, false, Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = 4
	for i in 2600:
		var v := pow(r.randf(), 3.0)
		im.set_pixel(r.randi() % 2048, r.randi() % 620, Color(0.75, 0.82, 1.0) * (0.25 + 0.75 * v))
	return ImageTexture.create_from_image(im)

func _post(k: String, a: Dictionary) -> void:
	var n := Node3D.new()
	n.name = "Post_" + k
	field.add_child(n)
	n.position = land.area_pos(k)
	var pad: Node3D = (load("res://assets/ruin3/crystal_pad.glb") as PackedScene).instantiate()
	n.add_child(pad)
	pad.scale = Vector3.ONE * 1.5
	for i in 4:
		var an := TAU * i / 4.0 + 0.6
		var o := Vector3(cos(an), 0, sin(an)) * float(a.r) * 0.62
		var q: Vector3 = land.ground(n.position + o)
		var b := MeshInstance3D.new()
		b.mesh = _flag_mesh()
		b.material_override = _flag_mat(Biomes.of(stage.biome).flag)
		b.name = "Flag"
		n.add_child(b)
		b.position = q - n.position
		b.rotation.y = -an
		var pole := MeshInstance3D.new()
		pole.mesh = Arms._lathe([[0.0, 0.0], [0.0, 0.11], [0.4, 0.075], [5.2, 0.05], [5.25, 0.12], [5.5, 0.0]], 8)
		pole.material_override = Arms._metal(Color("4b3a2c"), 0.8, 0.1)
		n.add_child(pole)
		pole.position = q - n.position
		land.solids.append([Vector2(q.x, q.z), 0.25])

static var _flag: ArrayMesh
func _flag_mesh() -> ArrayMesh:
	if _flag: return _flag
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 10:
		for i in 6:
			for v in [[0, 0], [1, 0], [0, 1], [0, 1], [1, 0], [1, 1]]:
				var u: float = (i + v[0]) / 6.0
				var w: float = (j + v[1]) / 10.0
				st.set_uv(Vector2(u, w))
				st.set_normal(Vector3(0, 0, 1))
				st.add_vertex(Vector3(u * 1.35, 5.0 - w * 3.2 + (absf(u - 0.5) * 0.7 * w * w), 0))
	_flag = st.commit()
	return _flag

func _flag_mat(c: Color) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
uniform vec3 col : source_color;
void vertex() { VERTEX.z += sin(UV.y * 5.0 - TIME * 4.0 + UV.x * 3.0) * 0.16 * UV.x; }
void fragment() {
	vec2 p = UV - vec2(0.5, 0.42);
	float d = abs(p.x) * 1.5 + abs(p.y) * 1.0;
	float mark = step(d, 0.24) - step(d, 0.17) + step(d, 0.09);
	float hem = step(0.06, UV.x) * step(UV.x, 0.94);
	ALBEDO = mix(vec3(0.85, 0.66, 0.28), col, hem * (1.0 - mark));
	BACKLIGHT = ALBEDO * 0.3;
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("col", c)
	return m

# ---------------------------------------------------------------- goals

func _reach(ar: String) -> bool:
	## not behind a shut gate (flood from the start)
	var seen := {stage.start: true}
	var grow := true
	while grow:
		grow = false
		for p in stage.paths:
			if seen.has(p[0]) == seen.has(p[1]): continue
			var shut := false
			for g in land.gates: if not g.open and ((g.a == p[0] and g.b == p[1]) or (g.a == p[1] and g.b == p[0])): shut = true
			if shut: continue
			seen[p[0]] = true
			seen[p[1]] = true
			grow = true
	return seen.has(ar)

func next_goal() -> void:
	goal += 1
	goal_kos = 0
	goal_t = 0.0
	goal_call = 0.0
	lit.clear()
	if goal >= stage.goals.size():
		win()
		return
	var g: Dictionary = stage.goals[goal]
	hud.banner(g.text, "MISSION")
	sfx("mission_alert", -10.0)
	if g.has("say"): hud.say(g.say[0], g.say[1])
	if g.type in ["captains", "boss"]:
		for ar in g.at:
			if g.at.find(ar) > 0: await get_tree().create_timer(0.4, false).timeout      # one at a time: no hitch
			if land == null or goal >= stage.goals.size() or stage.goals[goal] != g: return
			var e: Node3D = waiting.get([goal, ar])
			if e == null: e = _captain(goal, ar)
			waiting.erase([goal, ar])
			e.visible = true
			e.process_mode = Node.PROCESS_MODE_INHERIT
			elites.append(e)
	if g.type == "boss": song("boss")
	if g.type == "light": for ar in g.at: _beacon(ar)

## Every captain and boss of the stage is made while it loads and waits out of sight: making one mid-battle froze phones.
var waiting: Dictionary = {}
func _captain(i: int, ar: String) -> Node3D:
	var g: Dictionary = stage.goals[i]
	var e := Elite.new()
	field.add_child(e)
	var bs: bool = g.type == "boss"
	var nm: Variant = g.get("boss", "CAPTAIN OF " + String(stage.areas[ar].name).to_upper())
	e.setup(self, ar, bs, nm[g.at.find(ar)] if nm is Array else nm, float(g.hp) if bs else 620.0 * foe_hp)
	e.style = g.get("style", "")
	return e

func _muster() -> void:
	waiting.clear()
	for i in stage.goals.size():
		if stage.goals[i].type not in ["captains", "boss"]: continue
		for ar in stage.goals[i].at:
			var e := _captain(i, ar)
			e.visible = false
			e.process_mode = Node.PROCESS_MODE_DISABLED
			waiting[[i, ar]] = e

func goal_left() -> String:
	if goal < 0 or goal >= stage.goals.size(): return ""
	var g: Dictionary = stage.goals[goal]
	if g.type == "ko": return "%d / %d" % [mini(goal_kos, g.n), g.n]
	if g.type == "hold": return "%d%%" % int(100.0 * goal_t / float(g.secs))
	if g.type == "race": return "%ds" % ceili(maxf(0.0, float(g.secs) - goal_t))
	if g.type == "light": return "%d / %d" % [lit.size(), g.at.size()]
	var n := 0
	for ar in g.at: if ar in taken: n += 1
	return "%d / %d" % [n, g.at.size()] if g.type == "captains" else ""

## where to go now (for the map, the arrow and the test player)
func goal_spots() -> Array:
	var out: Array = []
	if goal < 0 or goal >= stage.goals.size() or stage.is_empty(): return out
	for ar in stage.goals[goal].at:
		if ar in taken and stage.goals[goal].type not in ["ko", "light", "hold", "race"]: continue
		if stage.goals[goal].type == "light" and ar in lit: continue
		var p: Vector3 = land.area_pos(ar)
		for e in elites: if is_instance_valid(e) and e.area == ar and e.alive(): p = e.global_position
		out.append(p)
	return out

## the walk to the nearest goal, refreshed now and then: [points, metres]
var trail := PackedVector2Array()
var trail_t := 0.0
func _trail(dt: float) -> void:
	trail_t -= dt
	if trail_t > 0.0: return
	trail_t = 0.5
	trail = PackedVector2Array()
	if goal_wait > 0.0: return
	for s in goal_spots():
		var r: PackedVector2Array = land.route(hero.global_position, s)
		if not r.is_empty() and (trail.is_empty() or r.size() < trail.size()): trail = r

func _check_goal(dt: float) -> void:
	if goal < 0 or goal >= stage.goals.size(): return
	if goal_wait > 0.0:
		goal_wait -= dt
		if goal_wait <= 0.0: next_goal()
		return
	var g: Dictionary = stage.goals[goal]
	var done := false
	if g.type == "ko":
		done = goal_kos >= int(g.n)
		# nobody left to fight where the mission sends you: more come
		var here: bool = land.area_at(hero.global_position) in g.at
		if goal_kos != quiet_kos: goal_call = 0.0
		quiet_kos = goal_kos
		if here: goal_call += dt * (3.0 if crowd.nearest(hero.global_position, 24.0) == Vector3.INF else 1.0)
		if goal_call > 8.0:
			goal_call = 0.0
			reinforce(land.area_at(hero.global_position), 18)
	elif g.type == "hold":
		# stand inside while they keep coming
		var a: Dictionary = stage.areas[g.at[0]]
		var p := Vector2(hero.global_position.x, hero.global_position.z)
		if p.distance_to(a.p) < float(a.r) + 2.0:
			if goal_t == 0.0: hud.popup("HOLD THIS GROUND", Color("ffe28a"))
			goal_t += dt
			goal_call -= dt
			if goal_call <= 0.0:
				goal_call = 5.0
				reinforce(g.at[0], 14)
		done = goal_t >= float(g.secs)
	elif g.type == "light":
		# stand at a beacon and it wakes; they come running
		var near := ""
		for ar in g.at:
			if ar not in lit and Vector2(hero.global_position.x, hero.global_position.z).distance_to(stage.areas[ar].p) < 5.0: near = ar
		goal_t = goal_t + dt if near != "" else 0.0
		if near != "" and goal_t >= 1.6:
			goal_t = 0.0
			lit.append(near)
			_wake(near)
			hud.popup("BEACON LIT  %d / %d" % [lit.size(), g.at.size()], Color("ffe28a"))
			reinforce(near, 12)
		done = lit.size() >= g.at.size()
	elif g.type == "race":
		goal_t += dt
		var a: Dictionary = stage.areas[g.at[0]]
		done = Vector2(hero.global_position.x, hero.global_position.z).distance_to(a.p) < float(a.r) * 0.6
		if not done and goal_t >= float(g.secs):
			goal_t = float(g.secs) * 0.5
			hud.popup("TOO SLOW! KEEP MOVING!", Color("ff8a7a"))
			hero.hurt(18.0, hero.global_position - hero.forward(), 6.0)
	else:
		done = true
		for ar in g.at: if ar not in taken: done = false
	if not done: return
	goal_wait = 2.4
	earn(40)
	if land.open_gates(goal):
		sfx("gate_open", -4.0)
		hud.popup("THE GATES ARE OPEN", Color("8fe9ff"))
		for a in stage.areas: if stage.areas[a].has("pop") and _reach(a) and crowd.count_in(a) < 5 and a not in taken: crowd.fill(a, int(pop * float(stage.areas[a].pop) * 0.8))
	else: hud.popup("MISSION COMPLETE", Color("ffe28a"))

## a beacon you wake by standing at it
var lit: Array = []
func _beacon(ar: String) -> void:
	var n: Node3D = Node3D.new()
	n.name = "Beacon_" + ar
	field.add_child(n)
	n.position = land.area_pos(ar)
	var mi := MeshInstance3D.new()
	mi.mesh = load("res://scripts/warriors/WProps2.gd").prop("beacon")
	n.add_child(mi)
	land.solids.append([stage.areas[ar].p, 1.3])
	vfx.pillar(n.position, 1.2, 26.0, Color("ffe28a"), 2.0)

func _wake(ar: String) -> void:
	var n := field.get_node_or_null("Beacon_" + ar)
	if n == null: return
	var mi := MeshInstance3D.new()
	mi.mesh = load("res://scripts/warriors/WProps2.gd").beacon_flame()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	vfx.pillar(n.position, 3.0, 44.0, Color("ffd27a"), 1.6)
	vfx.ring(n.position, 14.0, Color("ffd27a"), 0.9)
	sfx("outpost_captured", -7.0)
	crowd.strike(func(p: Vector3) -> bool: return p.distance_to(n.position) < 11.0, 90.0, n.position, 11.0, 9.0, hero)

func respawn_area(from: String) -> String:
	if mode != "play" or (village and not village.raid): return ""
	if stage.get("rise", false) and from not in taken and from not in lit and stage.areas[from].has("pop") and randf() < 0.55: return from      # the dead get up where they fell
	var opts: Array = []
	for a in stage.areas:
		if a == from or a in taken or not stage.areas[a].has("pop") or not _reach(a): continue
		if crowd.count_in(a) < int(pop * float(stage.areas[a].pop)): opts.append(a)
	# most of them head for where the fighting is; the rest turn up elsewhere in the zone
	if goal >= 0 and goal < stage.goals.size() and randf() < 0.7:
		for a in stage.goals[goal].at:
			if a not in taken and stage.areas[a].has("pop") and _reach(a) and crowd.count_in(a) < int(pop * float(stage.areas[a].pop)): return a
	if opts.is_empty(): return "" if from in taken or not stage.areas[from].has("pop") else from
	return opts[randi() % opts.size()]

var quiet_kos := 0
func reinforce(ar: String, n: int) -> void:
	if phone: n = n * 2 / 3
	crowd.make_room(n)
	crowd.fill(ar, n)

func on_ko(n: int, by: Node3D) -> void:
	total_kos += n
	goal_kos += n
	earn(n)
	if by:
		by.kos += n
		gain(by, n * 0.75)
	if n >= 8 and by == hero:
		hud.popup("%d K.O.!" % n, Color("ffd27a"))
		if n >= 14: sfx("ko_cheer", -10.0)
	if total_kos % 100 < n and total_kos >= 100: hud.banner("%d K.O. COUNT!" % (total_kos / 100 * 100), "WELL FOUGHT")

func gain(h: Node3D, v: float) -> void: h.gauge = minf(100.0, h.gauge + v * (1.0 + 0.12 * save.up_sp))
func earn(n: int) -> void:
	reward += n
	save.coins += n

func on_elite_down(e: Node3D, by: Node3D) -> void:
	elites.erase(e)
	earn(120 if e.boss else 40)
	if by: gain(by, 25.0)
	fx.hitstop(0.18)
	shake = 1.0
	vfx.pillar(e.global_position, 4.0, 22.0, Color("ffe28a"), 1.0)
	vfx.ring(e.global_position, 12.0, Color("ffe28a"), 0.8)
	crowd.strike(func(p: Vector3) -> bool: return p.distance_to(e.global_position) < 12.0, 999.0, e.global_position, 13.0, 11.0, by)
	if e.area not in taken: taken.append(e.area)
	if stage.areas[e.area].has("outpost"):
		hud.banner("%s CAPTURED" % String(stage.areas[e.area].name).to_upper(), "OUTPOST")
		sfx("outpost_captured", -5.0)
		_raise_flags(e.area)
		for h in heroes: h.hp = minf(h.max_hp, h.hp + h.max_hp * 0.35)
	else: hud.popup("%s DEFEATED" % e.title, Color("ffe28a"))

func _raise_flags(ar: String) -> void:
	var n := field.get_node_or_null("Post_" + ar)
	if n == null: return
	for c in n.get_children(): if c.name.begins_with("Flag") or c is MeshInstance3D and c.mesh == _flag: c.material_override = _flag_mat(Color("2f6fd0") if stage.biome not in ["snow", "moon"] else Color("e0a832"))
	vfx.pillar(n.position, 2.6, 40.0, Color("8fd8ff"), 1.6)

func win() -> void:
	if village:
		village.calm_again()
		if stage_id not in save.cleared:
			save.cleared.append(stage_id)
			earn(int(stage.coins))
		store()
		return
	mode = "win"
	reward += int(stage.coins)
	save.coins += int(stage.coins)
	if stage_id not in save.cleared: save.cleared.append(stage_id)
	if not save.best.has(stage_id) or stage_t < float(save.best[stage_id]): save.best[stage_id] = stage_t
	store()
	song("")
	sfx("victory", -3.0)
	Engine.time_scale = 1.0

func hero_down(h: Node3D) -> void:
	if h != hero: 
		hud.popup("%s IS DOWN" % h.d.name, Color("ff8a7a"))
		return
	for o in heroes:
		if o.alive():
			swap(heroes.find(o))
			hud.popup("%s FELL  ·  YOU ARE NOW %s" % [h.d.name, o.d.name], Color("ff8a7a"))
			return
	mode = "dead"
	song("")
	store()

func swap(i: int) -> void:
	if i < 0 or i >= heroes.size() or not heroes[i].alive() or heroes[i] == hero: return
	hero = heroes[i]
	hero.queued = ""
	if grass: grass.focus = hero
	if flora: flora.focus = hero
	vfx.ring(hero.global_position, 3.0, hero.d.col)
	vfx.pillar(hero.global_position, 0.9, 7.0, hero.d.col, 0.4)
	sfx("ui_tap", -8.0)

# ---------------------------------------------------------------- hitting things

func damage_line(a: Vector3, b: Vector3, w: float, dmg: float, out: float, up: float, by: Node3D, seen := {}, freeze := 0.0) -> int:
	var p0 := Vector2(a.x, a.z)
	var ab := Vector2(b.x, b.z) - p0
	var l2 := maxf(ab.length_squared(), 0.0001)
	var near := func(p: Vector3, r: float) -> bool:
		var q := Vector2(p.x, p.z) - p0
		return (q - ab * clampf(q.dot(ab) / l2, 0.0, 1.0)).length() < w + r
	return _damage(near, dmg, a - (b - a).normalized() * 2.0, out, up, by, seen, freeze)

func damage_circle(c: Vector3, r: float, dmg: float, out: float, up: float, by: Node3D, freeze := 0.0) -> int:
	var near := func(p: Vector3, e: float) -> bool: return Vector2(p.x - c.x, p.z - c.z).length() < r + e
	return _damage(near, dmg, c, out, up, by, {}, freeze)

func damage_arc(h: Node3D, reach: float, deg: float, dmg: float, out: float, up: float) -> int:
	var c := h.global_position
	var f: Vector3 = h.forward()
	var cs := cos(deg_to_rad(deg * 0.5))
	var near := func(p: Vector3, e: float) -> bool:
		var d := p - c
		d.y = 0.0
		var l := d.length()
		return l < reach + e and (l < 0.9 + e or d.dot(f) / l >= cs)
	return _damage(near, dmg, c, out, up, h, {}, 0.0)

func _damage(near: Callable, dmg: float, from: Vector3, out: float, up: float, by: Node3D, seen: Dictionary, freeze: float) -> int:
	var k: float = by.power() if by else 1.0
	var test := func(p: Vector3) -> bool: return near.call(p, 0.35)
	var n: int = crowd.strike(test, dmg * k, from, out, up, by, freeze)
	for e in elites.duplicate():
		if not is_instance_valid(e) or not e.alive() or seen.has(e): continue
		if near.call(e.global_position, 0.5 * e.scale_k):
			seen[e] = true
			if e.hurt(dmg * k, from, by, freeze, up > 6.0 or dmg >= 28.0): n += 2
	if n > 0 and by:
		gain(by, minf(n, 12) * 0.22)
		if by == hero:
			fx.count_hit()
			fx.combo_hits += n - 1
			hud.hit_t = 1.0
			sfx("hit_heavy" if dmg >= 26.0 or n > 9 else "hit_light", -9.0 if n < 6 else -6.0, randf_range(0.92, 1.1))
			shake = maxf(shake, minf(0.12 + n * 0.02 + dmg * 0.004, 0.55))
			if dmg >= 18.0: fx.hitstop(0.035 if dmg < 30.0 else 0.06)
	return n

func op(h: Node3D, o: Dictionary) -> void:
	var c: Vector3 = h.global_position
	var f: Vector3 = h.forward()
	var col: Color = h.d.col
	match o.k:
		"arc":
			var n := damage_arc(h, o.reach, o.deg, o.dmg, o.out, o.up)
			var ranged: bool = h.d.arm == "gun"
			if ranged and o.reach > 5.0:
				fx.impact(c + f * 1.2 + Vector3.UP * 1.3, Color("ffc27a"), 2.2)
				fx.sparks(c + f * 1.4 + Vector3.UP * 1.2, Color("ffb04a"), 34, 22.0, f)
				if h == hero: sfx("gun_shot", -6.0, 0.8)
			else:
				fx.slash(c + Vector3.UP * (1.15 if h.d.arm != "great" else 1.3) + f * o.reach * 0.42, f, col, o.reach * 0.62, o.tilt, o.flip)
				if o.deg > 300.0: vfx.ring(c, o.reach * 1.1, col, 0.3)
			if n > 0:
				var hitp: Vector3 = c + f * minf(o.reach * 0.6, 2.4) + Vector3.UP * 1.1
				fx.sparks(hitp, Color("ffd27a"), 10 + mini(n, 8), 8.0, f + Vector3.UP * 0.5)
				if o.dmg > 18.0: fx.impact(hitp, col, 1.2, h == hero)
		"line":
			var b: Vector3 = c + f * float(o.len)
			damage_line(c, b, o.w, o.dmg, o.out, o.up, h)
			match o.fx:
				"laser":
					vfx.beam(c + Vector3.UP * 1.35 + f * 0.8, b + Vector3.UP * 1.2, float(o.w) * 0.42, col)
					if h == hero: sfx("special_blast", -9.0, 1.5)
				"ice", "rock":
					for i in int(float(o.len) / 2.6):
						var at: Vector3 = land.ground(c + f * (2.0 + i * 2.6))
						later(i * 0.045, func() -> void: vfx.spikes(at, o.w * 0.85, 5, col, o.fx == "ice", 2.0 + i * 0.14))
					if h == hero: sfx("freeze" if o.fx == "ice" else "hit_heavy", -7.0)
				_:
					vfx.shoot(c + Vector3.UP * 1.1, f, {"kind": "bolt", "speed": 48.0, "reach": o.len, "w": 0.0, "dmg": 0.0, "boom": 0.0, "pierce": 999}, col, h)
					fx.slash(c + f * 2.6 + Vector3.UP, f, col, 2.4, 1.4)
		"burst":
			var at := c + f * float(o.at)
			if float(o.at) > 4.0:          # thrown at a foe rather than at the air
				var tg := pick_target(c, f, float(o.at) + 5.0, false)
				if tg != Vector3.INF: at = c + (tg - c).limit_length(float(o.at) + 4.0)
			at = land.ground(at)
			var hit := func() -> void:
				if not is_instance_valid(h) or land == null: return
				vfx.blast(at, o.r, col, o.fx)
				damage_circle(at, o.r, o.dmg, o.out, o.up, h, o.freeze)
				if h == hero:
					shake = maxf(shake, 0.3)
					sfx("freeze" if o.fx == "ice" else ("magic_cast" if o.fx in ["star", "pillar"] else "special_blast"), -10.0, 1.2)
			if float(o.delay) > 0.0: later(o.delay, hit)
			else: hit.call()
		"proj":
			for i in int(o.n):
				var a := 0.0 if int(o.n) == 1 else (float(o.spread) * (float(i) / (int(o.n) - (0 if float(o.spread) >= 359.0 else 1)) - 0.5))
				vfx.shoot(c + Vector3.UP * 1.25 + f * 0.7, f.rotated(Vector3.UP, deg_to_rad(a)), o, col, h)
			if h.d.arm == "gun": fx.impact(c + f * 1.1 + Vector3.UP * 1.35, Color("ffc27a"), 0.9, false)
			if h == hero: sfx({"arrow": "bow_shot", "bolt": "bow_shot", "shot": "gun_shot", "star": "magic_cast"}[o.kind], -11.0, randf_range(0.95, 1.1))
		"rain":
			var at := c + f * float(o.at)
			var tg := pick_target(c, f, 20.0, false)
			if tg != Vector3.INF: at = tg
			vfx.ring(land.ground(at), o.r, col, 0.8)
			for i in int(o.n):
				later(float(o.over) * i / int(o.n), func() -> void:
					if vfx == null or not is_instance_valid(h): return
					var q := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * float(o.r)
					var p: Vector3 = land.ground(at + Vector3(q.x, 0, q.y))
					vfx.beam(p + Vector3(-1.5, 13, 1), p, 0.09 if o.kind == "arrow" else 0.2, col, 0.22)
					if o.kind == "star": vfx.ring(p, o.each, col, 0.3)
					damage_circle(p, o.each, o.dmg, 3.0, 4.0, h))
			if h == hero: sfx("bow_shot" if o.kind == "arrow" else "magic_cast", -8.0, 0.8)
		"bomb": vfx.throw_bomb(c + Vector3.UP * 1.7 + f * 0.6, bomb_to, h)
		"ultra": ultra(h, o.fx)

func later(s: float, c: Callable) -> void: delayed.append([s, c])

## The special: the camera swings to the fighter's face, then the screen clears.
func special_start(h: Node3D) -> void:
	if h != hero: return
	cine = {"t": 0.0, "len": float(h.move.hit), "who": h}
	hud.special(h)
	sfx("special_charge", -3.0)

func ultra(h: Node3D, kind: String) -> void:
	var c: Vector3 = h.global_position
	var f: Vector3 = h.forward()
	var col: Color = h.d.col
	cine = {}
	shake = 1.0
	sfx("special_blast", -2.0)
	vfx.ring(c, 20.0 if not phone else 13.0, col, 0.8)
	var R := 17.0
	var lean: bool = phone      # phones: fewer, further apart; it hits just as hard
	match kind:
		"crescent":
			for i in range(0, 9, 2 if lean else 1):
				later(i * 0.07, func() -> void:
					var d := f.rotated(Vector3.UP, TAU * i / 9.0 * 2.0)
					fx.slash(c + d * (3.0 + i) + Vector3.UP * 1.3, d, col, 4.5 + i * 0.6, randf_range(-1.2, 1.2))
					vfx.pillar(land.ground(c + d * (5.0 + i)), 1.4, 13.0, col))
		"stars":
			for i in range(0, 14, 3 if lean else 1):
				later(i * 0.06, func() -> void:
					var q := Vector2.from_angle(i * 2.4) * (2.0 + i)
					vfx.blast(land.ground(c + Vector3(q.x, 0, q.y)), 4.0, col, "comet"))
		"split":
			for i in range(0, 8, 2 if lean else 1):
				later(i * 0.05, func() -> void: vfx.quake(land.ground(c + f * (2.0 + i * 3.0)), 4.0 + i * 0.4, col))
			vfx.pillar(c + f * 7.0, 5.0, 26.0, col, 0.9)
		"arrows":
			for i in 42:
				later(i * 0.022, func() -> void:
					var q := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * R
					var p: Vector3 = land.ground(c + Vector3(q.x, 0, q.y))
					vfx.beam(p + Vector3(-2, 18, 1), p, 0.13, col, 0.25))
		"laser":
			for i in 12:
				later(i * 0.055, func() -> void:
					var p: Vector3 = land.ground(c + f.rotated(Vector3.UP, TAU * i / 12.0) * 8.5)
					vfx.beam(p + Vector3.UP * 40.0, p, 1.7, col, 0.4)
					vfx.blast(p, 5.0, col, "fire"))
	for i in 3:
		later(0.12 + i * 0.22, func() -> void:
			if is_instance_valid(h) and land: damage_circle(c, R, 95.0, 12.0, 13.0, h)
			shake = 1.0)

## Runes: three powers everyone shares.
func rune(k: String) -> void:
	if runes[k] > 0.0 or not hero.alive() or mode != "play": return
	if k == "blast":      # tap: thrown at the nearest foes. Hold: choose how far
		if aim_t < 0.0: aim_t = 0.0
		return
	runes[k] = RUNE_CD[k]
	var c := hero.global_position
	var f: Vector3 = hero.forward()
	match k:
		"frost":
			for i in 5:
				var p: Vector3 = land.ground(c + f * (2.5 + i * 2.6))
				later(i * 0.06, func() -> void:
					vfx.blast(p, 3.4, Color("9fe8ff"), "ice")
					damage_circle(p, 3.6, 16.0, 0.0, 0.0, hero, 4.0))
			sfx("freeze", -4.0)
		"time":
			vfx.ring(c, 15.0, Color("ffe27a"), 0.9)
			vfx.pillar(c, 1.5, 18.0, Color("ffe27a"), 0.8)
			damage_circle(c, 14.0, 4.0, 0.0, 0.0, hero, 5.0)
			sfx("magic_cast", -3.0, 0.7)

var aim_t := -1.0
var bomb_to: Vector3
const THROW := {"clip": "ual_throw", "a": 0.12, "h": 0.36, "b": 1.0, "dur": 0.46, "hit": 0.17, "ops": [{"k": "bomb"}], "step": 0.0}
func _aiming(dt: float) -> void:
	if aim_t < 0.0: return
	if not hero.alive() or mode != "play":
		aim_t = -1.0
		vfx.aim_bomb(Vector3.ZERO, Vector3.ZERO, false)
		return
	aim_t += dt
	var c := hero.global_position
	var f: Vector3 = hero.forward()
	var held: bool = hud.held("blast")
	var far := lerpf(6.0, 20.0, clampf((aim_t - 0.2) / 0.9, 0.0, 1.0))
	bomb_to = c + f * far
	if aim_t < 0.24 and not held:
		var tg := pick_target(c, f, 16.0, false)
		bomb_to = tg if tg != Vector3.INF else c + f * 9.0
	else:      # not through walls
		var i := far
		while i > 3.0 and land.outside(c.x + f.x * i, c.z + f.z * i) > 1.0: i -= 1.0
		bomb_to = c + f * i
	bomb_to = land.ground(bomb_to)
	var show: bool = held and aim_t > 0.2
	vfx.aim_bomb(c + Vector3.UP * 1.7, bomb_to, show)
	if held: return
	aim_t = -1.0
	runes.blast = RUNE_CD.blast
	var to := bomb_to
	hero._start(THROW, to - c)
	hero.yaw = atan2(-(to.x - c.x), -(to.z - c.z))
	hero.combo = 0
	sfx("swing", -8.0, 0.8)

func bomb_goes(p: Vector3, by: Node3D, small: bool) -> void:
	if not is_instance_valid(by) or land == null: return
	var r := 3.4 if small else 6.4
	vfx.explosion(p, r, not small)
	damage_circle(p, r, 20.0 if small else 58.0, 7.0 if small else 13.0, 7.0 if small else 14.0, by)
	sfx("explosion", -9.0 if small else -1.0, 1.35 if small else 0.95)
	if small: return
	shake = 1.0
	fx.hitstop(0.05)
	for i in 3:      # it breaks into three more
		var a := TAU * i / 3.0 + randf()
		vfx.throw_bomb(p + Vector3.UP * 0.6, land.ground(p + Vector3(cos(a), 0, sin(a)) * 5.4), by, true)

func potion() -> void:
	if save.potions <= 0 or not hero.alive() or hero.hp >= hero.max_hp: return
	save.potions -= 1
	hero.hp = minf(hero.max_hp, hero.hp + hero.max_hp * 0.5)
	vfx.pillar(hero.global_position, 1.0, 6.0, Color("7dffb0"), 0.6)
	sfx("coin", -5.0, 0.8)

func drone(h: Node3D, secs: float) -> void:
	var n := Node3D.new()
	field.add_child(n)
	var body := MeshInstance3D.new()
	body.mesh = Arms._lathe([[-0.16, 0.0], [-0.1, 0.16], [0.0, 0.3], [0.05, 0.3], [0.12, 0.14], [0.2, 0.0]], 8)
	body.material_override = Arms._metal(Color("4a5564"), 0.3, 0.8, h.d.col, 0.4)
	n.add_child(body)
	n.global_position = h.global_position + Vector3.UP * 2.6
	drones.append({"n": n, "t": secs, "h": h, "cd": 0.3})
	sfx("special_charge", -9.0, 1.5)

func _drones(dt: float) -> void:
	for i in range(drones.size() - 1, -1, -1):
		var d: Dictionary = drones[i]
		d.t -= dt
		d.cd -= dt
		var want: Vector3 = d.h.global_position + Vector3(sin(clock * 1.7) * 1.8, 2.7 + sin(clock * 3.0) * 0.15, cos(clock * 1.7) * 1.8)
		d.n.global_position = d.n.global_position.lerp(want, 1.0 - exp(-5.0 * dt))
		if d.cd <= 0.0:
			var tg := pick_target(d.h.global_position, d.h.forward(), 16.0, false)
			if tg != Vector3.INF:
				d.cd = 0.32
				vfx.beam(d.n.global_position, tg + Vector3.UP, 0.1, d.h.d.col, 0.18)
				damage_circle(tg, 1.6, 13.0, 4.0, 3.0, d.h)
		if d.t <= 0.0:
			d.n.queue_free()
			drones.remove_at(i)

func pick_target(p: Vector3, dir: Vector3, r: float, strict: bool) -> Vector3:
	## best foe ahead: near, and roughly the way you push
	var best := Vector3.INF
	var bs := -1e9
	var cs := 0.35 if strict else -0.4
	for e in elites:
		if not is_instance_valid(e) or not e.alive(): continue
		var d: Vector3 = e.global_position - p
		d.y = 0.0
		var l := d.length()
		if l > r + 1.0: continue
		var a := d.dot(dir) / maxf(l, 0.01)
		if a < cs and l > 2.5: continue
		var s := a * 3.0 - l * 0.45 + 2.2
		if s > bs:
			bs = s
			best = e.global_position
	for i in crowd.cap:
		if crowd.st[i] in [0, 7] or crowd.hp[i] <= 0.0: continue
		var d: Vector3 = crowd.pos[i] - p
		d.y = 0.0
		var l := d.length()
		if l > r: continue
		var a := d.dot(dir) / maxf(l, 0.01)
		if a < cs and l > 2.0: continue
		var s := a * 3.0 - l * 0.45
		if s > bs:
			bs = s
			best = crowd.pos[i]
	return best

func chain_targets(p: Vector3, r: float, n: int) -> Array:
	var out: Array = []
	var at := p
	for k in n:
		var best := Vector3.INF
		var bd := r
		for i in crowd.cap:
			if crowd.st[i] in [0, 7] or crowd.hp[i] <= 0.0: continue
			var q: Vector3 = crowd.pos[i]
			var l := at.distance_to(q)
			if l < 2.4 or l > bd: continue
			var near := false
			for o in out: if o.distance_to(q) < 2.6: near = true
			if near: continue
			bd = l
			best = q
		if best == Vector3.INF: break
		out.append(best)
		at = best
	for e in elites: if e.alive() and e.global_position.distance_to(p) < r: out.append(e.global_position)
	if out.is_empty(): out.append(p + hero.forward() * 9.0)
	return out

func grunt_hit(_i: int, p: Vector3, f: Vector3) -> void:
	for h in heroes:
		var d: Vector3 = h.global_position - p
		d.y = 0.0
		if h.air > 1.3: continue
		if d.length() < 2.1 and (d.length() < 0.6 or d.normalized().dot(f) > 0.3): h.hurt(4.0 * foe_dmg, p)

## Dodge at the last moment and time slows: that foe is yours.
func check_perfect(h: Node3D) -> void:
	for e in elites:
		if e.alive() and e.state == "wind" and e.t > e._wind() - 0.34 or e.alive() and e.state == "strike" and not e.fired:
			if e.global_position.distance_to(h.global_position) < 7.0 * e.scale_k:
				flurry_foe = e
				h.flurry_t = 2.2
				h.safe_t = 1.0
				e.open(3.5)
				Engine.time_scale = 0.35
				get_tree().create_timer(0.55, true, false, true).timeout.connect(func() -> void: Engine.time_scale = 1.0)
				hud.popup("PERFECT DODGE  ·  ATTACK!", Color("8fe9ff"))
				gain(h, 8.0)
				return

func try_smash(h: Node3D) -> bool:
	if smash_cd > 0.0: return false
	for e in elites:
		if e.alive() and e.state == "broken" and e.global_position.distance_to(h.global_position) < 8.0:
			smash_cd = 1.0
			h.safe_t = 1.2
			h._start(h.d.strong[4], e.global_position - h.global_position)
			h.fired = true
			h.kos += 0
			later(0.25, func() -> void:
				if not is_instance_valid(e) or not e.alive(): return
				var p: Vector3 = e.global_position
				var dm: float = e.max_hp * (0.2 if e.boss else 0.55)
				e.go("recover")
				e.pips = e.pip_max
				vfx.pillar(p, 3.0 * e.scale_k, 24.0, h.d.col, 0.8)
				vfx.quake(p, 7.0, h.d.col)
				fx.impact(p + Vector3.UP * 1.5, h.d.col, 5.0)
				fx.hitstop(0.2)
				sfx("guard_break", -1.0, 0.8)
				shake = 1.0
				hud.popup("WEAK POINT SMASH!", Color("ffe28a"))
				e.hp -= dm
				e.hurt(1.0, h.global_position, h)
				damage_circle(p, 9.0, 80.0, 14.0, 12.0, h)
				gain(h, 20.0))
			return true
	return false

func broken_near() -> bool:
	for e in elites: if e.alive() and e.state == "broken" and hero and e.global_position.distance_to(hero.global_position) < 8.0: return true
	return false

func seen(p: Vector3) -> bool:
	return camera.is_position_in_frustum(p + Vector3.UP) and camera.global_position.distance_to(p) < 60.0

# ---------------------------------------------------------------- every frame

func stick_world() -> Vector3:
	var s: Vector2 = hud.stick() if autotest == null else autotest.stick()
	if mode != "play" or cine.has("who"): return Vector3.ZERO
	return (Vector3(s.x, 0, s.y)).rotated(Vector3.UP, cam_yaw).limit_length(1.0)

## Phones: the 3D picture is drawn smaller than the screen and stretched (buttons and words stay sharp). It starts
## at a size most phones hold and moves by itself: slower than 40 a second = smaller, plenty to spare = bigger.
const TALL := [324.0, 396.0, 486.0, 576.0, 684.0]      # lines of 3D picture at each level
var level := 2
var see_far := 90.0
var gov_t := -3.0
var gov_n := 0
var gov_good := 0
var gov_top := 4
var speed := 0.0
func fit_picture() -> void:
	var v := get_viewport()
	if not phone:
		v.scaling_3d_scale = 1.0
		return
	v.scaling_3d_scale = clampf(TALL[level] / maxf(v.get_visible_rect().size.y * v.get_screen_transform().get_scale().y, 1.0), 0.2, 1.0)
	see_far = [55.0, 70.0, 90.0, 100.0, 110.0][level]


func _govern(real: float) -> void:
	if real > 0.6 or mode != "play":      # a tab coming back, a menu: not a slow phone
		gov_t = -1.5
		gov_n = 0
		return
	gov_t += real
	if gov_t < 0.0: return
	gov_n += 1
	if gov_t < 1.5: return
	speed = gov_n / gov_t
	if prof_on and not autotest:
		var s := ""
		var sum := 0
		for k in prof:
			sum += prof[k]
			s += "%s %d  " % [k, prof[k] / gov_n]
		print("SPEED %.1f a second, picture %d, script %d us: %s| engine %.1f ms, draws %d, triangles %d" % [speed, level + 1, sum / gov_n, s, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		prof = {}
	gov_t = 0.0
	gov_n = 0
	if not phone or autotest: return
	if speed < 40.0 and level > 0:
		gov_top = level - 1      # never climb back to a size this phone could not hold
		level -= 2 if speed < 22.0 and level > 1 else 1
		gov_good = 0
		save.level = level
		fit_picture()
	elif speed > 56.0 and level < gov_top:
		gov_good += 1
		if gov_good >= 5:
			gov_good = 0
			level += 1
			save.level = level
			fit_picture()
	else: gov_good = 0

func _exit_tree() -> void:
	Engine.physics_ticks_per_second = 60
	Engine.max_fps = 0
	get_viewport().scaling_3d_scale = 1.0

## where a frame's time goes (?fps on the address shows it; the bench test prints it)
var prof := {}
var prof_on := false
var prof_at := 0
func lap(k: String) -> void:
	if not prof_on: return
	var n := Time.get_ticks_usec()
	if k != "": prof[k] = prof.get(k, 0) + n - prof_at
	prof_at = n

func _process(delta: float) -> void:
	lap("")
	_govern(delta)
	var dt := minf(delta, 0.05)
	clock += dt
	for k in voices: pass
	if land == null: return
	if mode in ["play", "talk"]:
		if mode == "play": stage_t += dt
		smash_cd -= dt
		for k in runes: runes[k] = maxf(0.0, runes[k] - dt)
		for i in range(delayed.size() - 1, -1, -1):
			delayed[i][0] -= dt
			if delayed[i][0] <= 0.0:
				var c: Callable = delayed[i][1]
				delayed.remove_at(i)
				c.call()
				if land == null: return
		fx.tick(dt)
		lap("misc")
		for h in heroes: h.tick(dt)
		_aiming(dt)
		lap("heroes")
		for e in elites.duplicate(): if is_instance_valid(e): e.tick(dt)
		for e in field.get_children(): if e is Node3D and e.get_script() == Elite and e not in elites and e.visible: e.tick(dt)
		lap("captains")
		crowd.tick(dt)
		lap("crowd")
		hazard.tick(dt)
		if land: land.tide(dt, self)
		if land == null: return
		vfx.tick(dt)
		_drones(dt)
		if village: village.tick(dt)
		if mode == "play" and (not village or village.raid):
			_check_goal(dt)
			if land and hero: _trail(dt)
	lap("rules")
	_camera(delta)
	lap("camera")

func _camera(dt: float) -> void:
	if hero == null: return
	var look: Vector2 = hud.take_look()
	look_t = 1.6 if look.length() > 0.1 else maxf(0.0, look_t - dt)
	cam_yaw -= look.x * 0.0052
	cam_pitch = clampf(cam_pitch - look.y * 0.004, -0.95, 0.12)
	if look_t <= 0.0 and mode == "play":      # drifts round behind the way you run, and towards a captain you fight
		var v := Vector2(hero.vel.x, hero.vel.z)
		var e := _near_elite()
		if e:
			var d: Vector3 = e.global_position - hero.global_position
			cam_yaw = lerp_angle(cam_yaw, atan2(-d.x, -d.z), 1.0 - exp(-1.6 * dt))
		elif v.length() > 3.0:
			var w := atan2(-v.x, -v.y)
			var off := wrapf(w - cam_yaw, -PI, PI)
			if absf(off) < 2.5: cam_yaw += off * (1.0 - exp(-1.1 * dt))
	cam_at = cam_at.lerp(hero.global_position, 1.0 - exp(-14.0 * dt)) if cam_at.distance_to(hero.global_position) < 25.0 else hero.global_position
	var far := 6.9 if hero.state == "attack" or hero.sprint else 6.2
	if _near_elite(): far += 1.6
	if hero.calm: far = 5.2
	if hero.up: far += 1.0 + (1.2 if hero.gliding else 0.0)
	cam_dist = lerpf(cam_dist, far, 1.0 - exp(-3.0 * dt))
	var focus := cam_at + Vector3.UP * 1.55
	var back := Vector3(0, 0, 1).rotated(Vector3.RIGHT, cam_pitch).rotated(Vector3.UP, cam_yaw)
	var eye := focus + back * cam_dist + Vector3.RIGHT.rotated(Vector3.UP, cam_yaw) * 0.35
	if cine.has("who") and is_instance_valid(cine.who):
		cine.t += dt
		var u: float = clampf(cine.t / cine.len, 0.0, 1.0)
		var w: Node3D = cine.who
		var ang: float = w.yaw + lerpf(PI * 0.78, PI * 1.12, smoothstep(0.0, 1.0, u))
		focus = w.global_position + Vector3.UP * 1.35
		eye = focus + Vector3(sin(ang), lerpf(-0.05, 0.12, u), cos(ang)) * lerpf(3.4, 2.5, u)
		if cine.t > cine.len + 0.3: cine = {}
	# never under the hill, never inside a wall
	for i in 5:
		var q := focus.lerp(eye, (i + 1) / 5.0)
		if q.y < land.height(q.x, q.z) + 0.5:
			eye = focus.lerp(eye, maxf(0.24, i / 5.0))
			eye.y = maxf(eye.y, land.height(eye.x, eye.z) + 0.6)
			break
	if village: eye = village.clear_view(focus, eye)
	shake = maxf(0.0, shake - dt * 2.6)
	var j := Vector3(sin(clock * 71.0), cos(clock * 83.0), sin(clock * 59.0)) * shake * shake * 0.22
	camera.global_position = eye + j
	camera.look_at(focus + j * 0.5)
	camera.fov = lerpf(camera.fov, (68.0 if hero.sprint else 60.0) if cine.is_empty() else 44.0, 1.0 - exp(-5.0 * dt))

func _near_elite() -> Node3D:
	for e in elites: if is_instance_valid(e) and e.alive() and e.global_position.distance_to(hero.global_position) < 17.0: return e
	return null

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED: if hud: store()

# ---------------------------------------------------------------- bits

func model_path(p: String) -> String:
	if not phone: return p
	var l := p.replace(".glb", "_lite.glb")
	return l if ResourceLoader.exists(l) else p

func recolour(rig: Node3D, skin: String) -> void:
	var tex: Texture2D = load("res://assets/warriors/skins/%s.jpg" % skin)
	for m: MeshInstance3D in rig.mats:
		var b: Material = m.get_active_material(0)
		if b is BaseMaterial3D:
			var c := b.duplicate() as BaseMaterial3D
			c.albedo_texture = tex
			m.material_override = c

func give_arm(rig: Node3D, kind: String, col: Color, k := 1.0) -> void:
	rig.blade.mesh = null
	for c in rig.sword.get_children(): if c != rig.blade: c.queue_free()
	var a := Arms.make(kind, col)
	a.scale = Vector3.ONE * k
	rig.sword.add_child(a)

## bows sit in the left hand, guns point the way the forearm does
func hold_arm(rig: Node3D, kind: String, _pose: Dictionary, _busy: bool) -> void:
	if kind not in ["bow", "gun"]: return
	var s := "L" if kind == "bow" else "R"
	var hand: Vector3 = rig.to_rig * rig.sk.get_bone_global_pose(rig.idx[s + "_Hand"]).origin
	var fore: Vector3 = (hand - rig.to_rig * rig.sk.get_bone_global_pose(rig.idx[s + "_Forearm"]).origin).normalized()
	if kind == "gun":
		var x := fore.cross(Vector3.UP if absf(fore.y) < 0.8 else Vector3.FORWARD).normalized()
		rig.sword.transform = Transform3D(Basis(x, fore, x.cross(fore)), hand + fore * 0.06)
	else:
		var up := Vector3.UP if absf(fore.y) < 0.75 else Vector3.FORWARD
		var x := up.cross(-fore).normalized()
		rig.sword.transform = Transform3D(Basis(x, (-fore).cross(x), -fore), hand + fore * 0.08)

func spark_texture() -> Texture2D:
	if spark: return spark
	var g := GradientTexture2D.new()
	var r := Gradient.new()
	r.set_color(0, Color(1, 1, 1, 1))
	r.set_color(1, Color(1, 1, 1, 0))
	g.gradient = r
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	g.width = 64
	g.height = 64
	spark = g
	return g

const OLD := {"hurt_old": "hurt", "victory": "win", "outpost_captured": "win", "explosion": "explosion", "ko_cheer": ""}
func sfx(n: String, db := -6.0, pitch := 1.0) -> void:
	if save.get("mute", false): return
	if not bank.has(n):
		var p := "res://audio/warriors/%s.mp3" % n
		if not ResourceLoader.exists(p): p = "res://audio/%s.wav" % OLD.get(n, "")
		bank[n] = load(p) if ResourceLoader.exists(p) else null
	if bank[n] == null: return
	for v in voices:
		if not v.playing:
			v.stream = bank[n]
			v.volume_db = db
			v.pitch_scale = pitch
			v.play()
			return

func song(n: String) -> void:
	if n == music_name: return
	music_name = n
	music.stop()
	if n == "" or save.get("mute", false): return
	var p := "res://audio/warriors/music_%s.mp3" % n
	var quiet := -9.0
	if not ResourceLoader.exists(p):      # until that track is in: the wind
		p = "res://audio/warriors/amb_field.mp3"
		quiet = -22.0
		if not ResourceLoader.exists(p): return
	var s: AudioStreamMP3 = load(p)
	s.loop = true
	music.stream = s
	music.volume_db = quiet
	music.play()

func mute() -> void:
	save.mute = not save.get("mute", false)
	var n := music_name
	music_name = "-"
	if save.mute: music.stop()
	else: song(n)
	store()
