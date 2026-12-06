extends "res://scripts/cc/world/world_slice.gd"
const CCPlayerFreeClimb = preload("res://scripts/cc/combat/cc_player.gd")
## THE WILDS (owner, Nov 29 2026: bring the Breath of the Wild terrain from Homelancer to Chronicle Clash): a 1 km
## valley of meadows and rolling hills ringed by snowy mountains, with lakes, wind grass, flowers, woods, rocks and
## campfires, played with Lance's full moves (run, climb, glide, swim, fight). It loads in sections round you.
## Open: /play/?wilds   Tests: -- --wilds-test

const Land = preload("res://scripts/cc/wilds/wild_land.gd")
const Grass = preload("res://scripts/cc/wilds/wild_grass.gd")
const Flora = preload("res://scripts/cc/wilds/wild_flora.gd")
const WildsHud = preload("res://scripts/cc/wilds/wilds_hud.gd")
const Towns = preload("res://scripts/cc/wilds/wild_towns.gd")

const HAZE := Color(0.70, 0.80, 0.90)

var land: Node3D
var grass: Node3D
var flora: Node3D
var towns: Node3D
var env_node: WorldEnvironment

func _ready() -> void:
	CCPlayerFreeClimb.FREE_CLIMB = true
	super._ready()
	var web_test := OS.has_feature("web") and str(JavaScriptBridge.eval("location.search", true)).contains("wildstest")
	if "--wilds-test" in OS.get_cmdline_user_args() or web_test:
		autopilot = true
		var t: Node = load("res://scripts/cc/wilds/wilds_test.gd").new()
		t.set("world", self)
		add_child(t)

func make_hud() -> Control:
	return WildsHud.new()

## The places on the radar and the map: {kind: town / dungeon / camp, name, pos}.
func sites() -> Array:
	var out: Array = []
	for t: Dictionary in land.towns:
		out.append({"kind": "town", "name": str(t.name), "pos": t.pos})
	for g: Dictionary in land.gates:
		out.append({"kind": "dungeon", "name": str(g.name), "pos": g.pos})
	for f in flora.campfires:
		if is_instance_valid(f): out.append({"kind": "camp", "name": "Camp", "pos": (f as Node3D).global_position})
	return out

func _unhandled_key_input(e: InputEvent) -> void:
	if e.is_pressed() and not e.is_echo() and (e as InputEventKey).physical_keycode == KEY_M:
		if hud.map_open: hud.map_open = false
		else: hud.open_map()

func build_env() -> void:
	env_node = WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("3f7cc9")
	sm.sky_horizon_color = Color("cfe0ee")
	sm.ground_horizon_color = Color("a9bccb")
	sm.ground_bottom_color = Color("6d7f6a")
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.45
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 0.82
	# the soft blue haze over the far hills (depth fog, linear: phones handle it)
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_light_color = HAZE
	e.fog_density = 1.0
	e.fog_depth_begin = 160.0
	e.fog_depth_end = 2600.0
	e.fog_depth_curve = 1.0
	e.fog_sky_affect = 0.25
	if not OS.has_feature("web"):
		e.glow_enabled = true
		e.glow_intensity = 0.3
		e.glow_bloom = 0.0
		e.glow_hdr_threshold = 1.2
		e.adjustment_enabled = true
		e.adjustment_saturation = 1.0
	env_node.environment = e
	add_child(env_node)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -35, 0)
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.light_energy = 1.15
	sun.shadow_enabled = OS.get_environment("CC_NOSHADOW") == ""
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	super_rain()

## The rain from the slice (it builds it at the end of build_env).
func super_rain() -> void:
	rain_fx = CPUParticles3D.new()
	rain_fx.amount = 400
	rain_fx.lifetime = 0.8
	rain_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain_fx.emission_box_extents = Vector3(14, 1, 14)
	rain_fx.direction = Vector3(0.1, -1, 0)
	rain_fx.spread = 4.0
	rain_fx.initial_velocity_min = 18.0
	rain_fx.initial_velocity_max = 22.0
	rain_fx.gravity = Vector3.ZERO
	var q := QuadMesh.new()
	q.size = Vector2(0.02, 0.5)
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(0.8, 0.9, 1.0, 0.45)
	rm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	q.material = rm
	rain_fx.mesh = q
	rain_fx.emitting = false
	add_child(rain_fx)

func build_world() -> void:
	land = Land.new()
	land.name = "WildLand"
	add_child(land)
	pond = land.water
	grass = Grass.new()
	grass.name = "WildGrass"
	grass.land = land
	add_child(grass)
	flora = Flora.new()
	flora.name = "WildFlora"
	add_child(flora)
	towns = Towns.new()
	towns.name = "Towns"
	add_child(towns)
	towns.build(land)
	brazier = Brazier.new()
	add_child(brazier)
	var bp: Vector3 = land.start_point().pos
	brazier.global_position = ground_at(bp + Vector3(5.5, 0, 0))

func ground_at(p: Vector3) -> Vector3:
	return Vector3(p.x, land.height(p.x, p.z), p.z)

func start() -> void:
	for c: Node in get_children():
		if c is RigidBody3D or c.is_in_group("cc_pillar") or c.is_in_group("cc_orb"):
			c.queue_free()
	if player != null:
		player.queue_free()
	if knight != null and is_instance_valid(knight):
		knight.queue_free()
	for e: Node in get_tree().get_nodes_in_group("cc_enemy"):
		e.remove_from_group("cc_enemy")
	for p: Node in get_tree().get_nodes_in_group("cc_player"):
		p.remove_from_group("cc_player")
	for pk: Dictionary in pickups:
		if is_instance_valid(pk.node):
			(pk.node as Node).queue_free()
	pickups.clear()
	ChemistryService.reset()
	AbilityService.reset()
	WeatherService.locked = true
	WeatherService.apply("clear", Vector3(3, 0, 0))
	WorldClock.force_omen = false
	InventoryService.weapons.clear()
	InventoryService.stacks.erase("arrow")
	InventoryService.stacks.erase("fire_arrow")
	InventoryService.add("arrow", 30)
	InventoryService.add("fire_arrow", 10)
	StaminaPool.refill()
	player = PlayerScript.new()
	add_child(player)
	var sp: Dictionary = land.start_point()
	var o: Vector3 = sp.pos
	player.global_position = o + Vector3(0, 0.3, 0)
	camera.set_player(player)
	var to_town: Vector3 = sp.look - o
	camera.cam_yaw = atan2(-to_town.x, -to_town.z)
	WeatherService.probe = player
	land.set_focus(player)
	grass.focus = player
	flora.begin(land, player)
	# the first sections round you before you can fall through
	for i in 12:
		land._process(0.0)
	metal_crate = crate(ground_at(o + Vector3(4, 0, -4)) + Vector3(0, 0.6, 0), true)
	wood_crate = crate(ground_at(o + Vector3(-4, 0, -4)) + Vector3(0, 0.6, 0), false)
	knight = EnemyScript.new()
	knight.profile = load("res://data/cc/combat/briar_knight.tres")
	add_child(knight)
	knight.global_position = ground_at(o + Vector3(10, 0, -12)) + Vector3(0, 0.2, 0)
	knight.dummy = true
	knight.route = []
	add_pickup("warden_greatblade", 100.0, ground_at(o + Vector3(-3, 0, 9)) + Vector3(0, 0.3, 0))
	hud.say("NEW TERRA. Follow the road to Port Meridian.")

func title_text() -> String:
	return "THE WILDS"

## USE at a dungeon gate takes you in; anywhere else it is the power's use as before.
var _gate_hint := ""
func hud_button(id: String) -> void:
	if id == "use":
		var g: Dictionary = towns.gate_at(player.global_position)
		if not g.is_empty():
			enter_dungeon(str(g.stage))
			return
	super.hud_button(id)

func enter_dungeon(stage: String) -> void:
	var C = load("res://scripts/citadel/Citadel.gd")
	C.enter_stage = stage
	get_tree().change_scene_to_file.call_deferred("res://scenes/citadel.tscn")

func _process(_dt: float) -> void:
	if player == null or not is_instance_valid(player): return
	var g: Dictionary = towns.gate_at(player.global_position)
	var hint := "" if g.is_empty() else "USE: ENTER " + str(g.name).replace(" Gate", "").to_upper()
	if hint != "" and hint != _gate_hint: hud.say(hint)
	if hint != "": hud.msg_t = maxf(hud.msg_t, 1.0)
	_gate_hint = hint


func _exit_tree() -> void:
	CCPlayerFreeClimb.FREE_CLIMB = false
