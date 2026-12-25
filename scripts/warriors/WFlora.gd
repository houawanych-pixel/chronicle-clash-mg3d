extends "res://scripts/cc/wilds/wild_flora.gd"
## The Wilds' trees and rocks, on the cliffs round a battle zone: no campfires, thicker woods, and per-land colours
## (gold in the bramble wood, frosted firs in Frostcrown).
var biome := "meadow"
var done := {}
var dress_t := 0.0
var lite := false       # phones: light card trees only, and only as far as the fog needs them
var at_cell := Vector2i(99999, 99999)
var settled := 0
func kit_on() -> bool: return super() and not lite
func reach_r() -> float: return 200.0 if lite else super()
func near_r() -> float: return 34.0 if lite else super()
## the land itself holds everyone (WLand.keep): no trunk bodies
func _trunks(_root: Node3D) -> void: pass
func _campfires() -> void: pass

func _process(dt: float) -> void:
	if focus and is_instance_valid(focus):
		var c := Vector2i(floori(focus.global_position.x / BOTW_TREE_CELL), floori(focus.global_position.z / BOTW_TREE_CELL))
		var was := cells.size()
		if c != at_cell or settled < 30: super(dt)
		settled = settled + 1 if c == at_cell and cells.size() == was else 0
		at_cell = c
	dress_t -= dt      # models load as you walk: colour each new one for this land
	if dress_t <= 0.0:
		dress_t = 0.25
		dress()

func _wood(x: float, z: float) -> float:
	var d: float = land.outside(x, z)
	return (62.0 if d > 5.0 else 20.0) * (0.55 if lite else 1.0) * float(land.B.wood) * (1.0 - land._shore(x, z)) * clampf(1.25 - land.slope(x, z), 0.0, 1.0)

func _grow(k: Vector2i) -> Node3D:
	if float(land.B.wood) <= 0.0 or maxf(absf((k.x + 0.5) * BOTW_TREE_CELL), absf((k.y + 0.5) * BOTW_TREE_CELL)) > land.SIZE * 0.5 + 20.0:
		var e := Node3D.new()
		add_child(e)
		return e
	return super(k)

## the kit's models are shared, so each stage sets their colours as it starts
func dress() -> void:
	var leaf: Vector3 = preload("res://scripts/warriors/WBiomes.gd").of(biome).leaf
	var gray: float = {"meadow": 0.55, "autumn": 0.0, "coast": 0.7, "peaks": 0.8, "swamp": 0.85, "gold": 0.6, "jungle": 0.75}.get(biome, 1.0)
	if _mat is ShaderMaterial:
		_mat.set_shader_parameter("land_leaf", leaf * (1.9 if biome != "snow" else 2.6))
		_mat.set_shader_parameter("land_gray", 0.0 if biome == "meadow" else maxf(gray, 0.85))
	for nm in _assets:
		if done.has(nm): continue
		done[nm] = true
		for pt in _assets[nm].get("parts", []):
			for i in (pt[0] as Mesh).get_surface_count():
				var m := (pt[0] as Mesh).surface_get_material(i) as ShaderMaterial
				if m: m.set_shader_parameter("leaf_gray", gray)
				if m: m.set_shader_parameter("leaf_mul", leaf * (Vector3(0.7, 0.85, 0.9) if nm.begins_with("pine") and biome != "snow" else Vector3.ONE))
