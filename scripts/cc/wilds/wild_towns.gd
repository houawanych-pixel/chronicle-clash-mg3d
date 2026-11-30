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
	for g: Dictionary in land.gates:
		_gate(g)

func _town(t: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Town_" + str(t.name)
	add_child(root)
	var c: Vector3 = t.pos
	var yaw: float = t.yaw
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(t.name))
	var spots: Array = []
	var big := bool(t.get("big", false))
	var r_in := INNER + (6.0 if big else 0.0)
	var r_out := OUTER + (7.0 if big else 0.0)
	for q in 4:
		var diag := deg_to_rad(45.0 + 90.0 * q)
		spots.append(Vector2(sin(diag), cos(diag)) * r_in)
		for sgn: float in [-1.0, 1.0]:
			var a := diag + deg_to_rad(OUTER_SPREAD) * sgn
			spots.append(Vector2(sin(a), cos(a)) * r_out)
	if big:   # the capital: a third ring, two more either side of each diagonal
		for q in 4:
			var diag := deg_to_rad(45.0 + 90.0 * q)
			for sgn: float in [-1.0, 1.0]:
				spots.append(Vector2(sin(diag + deg_to_rad(11.0) * sgn), cos(diag + deg_to_rad(11.0) * sgn)) * 51.0)
	var pool: Array = HOUSES.duplicate()
	for i in range(pool.size() - 1, 0, -1):   # (the same shuffle every time)
		var j := rng.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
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

# ---------------------------------------------------------------- dungeon gates

const PAD := "res://assets/ruin3/crystal_pad.glb"
const FRAGS := "res://assets/ruin3/fragments.glb"
const BEAM_SHADER := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec3 col : source_color = vec3(0.35, 0.8, 1.0);
void fragment() {
	float edge = pow(1.0 - abs(dot(NORMAL, vec3(0.0, 0.0, 1.0))), 1.5);
	float up = 1.0 - UV.y;
	float flow = 0.75 + 0.25 * sin(UV.y * 30.0 + TIME * 3.0);
	ALBEDO = col * (1.0 - edge) * flow;
	ALPHA = (1.0 - edge) * smoothstep(0.0, 0.15, up) * (0.35 + 0.65 * (1.0 - up)) * 0.55;
}
"""
var gate_nodes: Array = []   # {node, data}

## A dungeon gate: the Sky Citadel's crystal pad on a ring of its broken stone slabs, a pale beam rising from it
## you can see from far off, and a soft light. Stand on it and press USE.
func _gate(g: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Gate_" + str(g.stage)
	add_child(root)
	root.global_position = g.pos
	var fr: Node = (load(FRAGS) as PackedScene).instantiate()
	var slabs: Array = []
	for mi: MeshInstance3D in fr.find_children("*", "MeshInstance3D", true, false): slabs.append(mi.mesh)
	fr.free()
	for k in 6:
		var a := TAU * k / 6.0 + 0.3
		var mi := MeshInstance3D.new()
		mi.mesh = slabs[k % slabs.size()]
		root.add_child(mi)
		mi.position = Vector3(cos(a) * 4.6, -0.25 + 0.12 * (k % 2), sin(a) * 4.6)
		mi.rotation = Vector3(0.06 * (k % 3 - 1), -a, 0.05 * ((k + 1) % 3 - 1))
	var pad: Node3D = (load(PAD) as PackedScene).instantiate()
	root.add_child(pad)
	pad.scale = Vector3.ONE * 1.6
	pad.position = Vector3(0, 0.02, 0)
	var body := StaticBody3D.new()
	body.set_meta("surface", "rock")
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 2.6
	sh.height = 0.5
	cs.shape = sh
	body.add_child(cs)
	root.add_child(body)
	body.position = Vector3(0, 0.0, 0)
	var beam := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 1.1
	cy.bottom_radius = 1.6
	cy.height = 60.0
	cy.cap_top = false
	cy.cap_bottom = false
	beam.mesh = cy
	var bm := ShaderMaterial.new()
	var bs := Shader.new()
	bs.code = BEAM_SHADER
	bm.shader = bs
	beam.material_override = bm
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	beam.position = Vector3(0, 30.0, 0)
	var l := OmniLight3D.new()
	l.light_color = Color(0.45, 0.85, 1.0)
	l.light_energy = 2.2
	l.omni_range = 12.0
	root.add_child(l)
	l.position = Vector3(0, 1.5, 0)
	gate_nodes.append({"node": root, "data": g})

## The gate you are standing at (within 4 m), or {}.
func gate_at(p: Vector3) -> Dictionary:
	for gn in gate_nodes:
		if Vector2(p.x - gn.data.pos.x, p.z - gn.data.pos.z).length() < 4.0 and absf(p.y - gn.data.pos.y) < 3.0: return gn.data
	return {}
