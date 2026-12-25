extends "res://scripts/cc/wilds/wild_flora.gd"
## The Wilds' trees and rocks, on the cliffs round a battle zone: no campfires, thicker woods, and per-land colours
## (gold in the bramble wood, frosted firs in Frostcrown).
var biome := "meadow"
func _campfires() -> void: pass

func _process(dt: float) -> void:
	super(dt)

func _wood(x: float, z: float) -> float:
	var d: float = land.outside(x, z)
	return (62.0 if d > 5.0 else 20.0) * clampf(1.25 - land.slope(x, z), 0.0, 1.0)

func _grow(k: Vector2i) -> Node3D:
	if maxf(absf((k.x + 0.5) * BOTW_TREE_CELL), absf((k.y + 0.5) * BOTW_TREE_CELL)) > land.SIZE * 0.5 + 20.0:
		var e := Node3D.new()
		add_child(e)
		return e
	return super(k)

## the kit's models are shared, so each stage sets their colours as it starts
func dress() -> void:
	var leaf: Vector3 = {"meadow": Vector3(0.42, 0.56, 0.4), "autumn": Vector3(1.05, 0.46, 0.24), "snow": Vector3(0.42, 0.46, 1.5)}[biome]
	for nm in ["normal_tree_2", "normal_tree_3", "normal_tree_4", "maple_tree_1", "maple_tree_2", "maple_tree_3", "pine_tree_1", "pine_tree_2", "pine_tree_4", "bush", "bush_large", "bush_small", "bush_flowers", "bush_large_flowers"]:
		if not kit_on(): return
		for pt in asset(nm).get("parts", []):
			for i in (pt[0] as Mesh).get_surface_count():
				var m := (pt[0] as Mesh).surface_get_material(i) as ShaderMaterial
				if m: m.set_shader_parameter("leaf_mul", leaf * (Vector3(0.7, 0.85, 0.9) if nm.begins_with("pine") and biome != "snow" else Vector3.ONE))
