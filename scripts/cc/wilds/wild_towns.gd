extends Node3D
## The Wilds' towns: houses from the village kit (assets/village/village_kit.glb, the same buildings as the Village
## Square) in two rings round each town's square, all facing in, kept off the four roads out of town. Each house has
## a solid body. A campfire burns in every square.

const KIT := "res://assets/village/village_kit.glb"
const KIT_SCALE := 58.0          # kit buildings are ~0.15 units wide (as in Village.gd)
const INNER := 21.0              # m: the inner ring (on the diagonals between the roads)
const OUTER := 33.0              # the outer ring (two either side of each diagonal)
const OUTER_SPREAD := 20.0       # degrees off the diagonal
const HOUSES := ["b01", "b06", "b09", "b12", "b14", "b17", "b20", "b21", "b22", "b23", "b00"]
const LANDMARKS := ["b15", "b13"]   # a chapel in the inner ring, a windmill in the outer one

var land: Node3D
var kit := {}       # name -> Mesh
var houses := 0     # (tests)

func build(l: Node3D) -> void:
	land = l
	var inst: Node = (load(KIT) as PackedScene).instantiate()
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		kit[str(mi.name)] = mi.mesh
	inst.free()
	for t: Dictionary in land.towns:
		_town(t)

func _town(t: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Town_" + str(t.name)
	add_child(root)
	var c: Vector3 = t.pos
	var yaw: float = t.yaw
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(t.name))
	var spots: Array = []
	for q in 4:
		var diag := deg_to_rad(45.0 + 90.0 * q)
		spots.append(Vector2(sin(diag), cos(diag)) * INNER)
		for sgn: float in [-1.0, 1.0]:
			var a := diag + deg_to_rad(OUTER_SPREAD) * sgn
			spots.append(Vector2(sin(a), cos(a)) * OUTER)
	var pool: Array = HOUSES.duplicate()
	pool.shuffle()
	for i in spots.size():
		var nm: String
		if i == 0: nm = LANDMARKS[0]
		elif i == 5 and int(t.layout) == 0: nm = LANDMARKS[1]
		else: nm = pool[i % pool.size()]
		var lp: Vector2 = spots[i]
		var wp := lp.rotated(yaw)   # (the same turn as the roads in WildLand.town_clear)
		var p3 := Vector3(wp.x, 0, wp.y)
		_house(root, nm, c + p3, atan2(-p3.x, -p3.z))
	var fire: Node3D = load("res://scripts/cc/wilds/wild_flora.gd").campfire()
	root.add_child(fire)
	fire.global_position = c

func _house(root: Node3D, nm: String, at: Vector3, rot: float) -> void:
	var mesh: Mesh = kit.get(nm)
	if mesh == null: return
	var ab := mesh.get_aabb()
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.scale = Vector3.ONE * KIT_SCALE
	mi.rotation.y = rot
	root.add_child(mi)
	mi.global_position = at - Vector3(0, ab.position.y * KIT_SCALE + 0.25, 0)
	var size := ab.size * KIT_SCALE
	var cen := (ab.position + ab.size * 0.5) * KIT_SCALE
	var body := StaticBody3D.new()
	body.set_meta("surface", "wood")
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(size.x * 0.86, size.y, size.z * 0.86)
	cs.shape = sh
	body.add_child(cs)
	root.add_child(body)
	body.global_position = at + Vector3(cen.x, size.y * 0.5 - 0.25, cen.z).rotated(Vector3.UP, rot)
	body.rotation.y = rot
	houses += 1
