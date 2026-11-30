extends Node3D
## The Wilds' lakes as water for Lance (group cc_water): you are in it where the ground is under the lake level.

var land: Node3D

func _ready() -> void:
	add_to_group("cc_water")

func contains(p: Vector3) -> bool:
	if land == null: return false
	return p.y <= land.SEA + 0.3 and land.height(p.x, p.z) < land.SEA - 0.2 and p.y >= land.height(p.x, p.z) - 0.5

func surface_y() -> float:
	return land.SEA if land != null else 0.0
