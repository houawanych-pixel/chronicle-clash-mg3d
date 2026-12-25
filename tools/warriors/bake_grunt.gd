extends SceneTree
## Bakes the crowd soldier for the Warriors battles: the owner's knight model cut down to ~1.3k triangles (dump_mesh.gd, simplify.py), posed with
## the real animation clips (assets/anim/clips.json), every vertex of every frame written into two textures. The game
## then draws hundreds of soldiers in ONE draw call (scripts/warriors/WCrowd.gd).
## Run: godot --headless --path . -s res://tools/warriors/bake_grunt.gd
const Rig = preload("res://scripts/citadel/Rig.gd")
const Clip = preload("res://scripts/citadel/ClipPlayer.gd")
const Arms = preload("res://scripts/warriors/WArms.gd")
const FPS := 15.0
const H := 1.8
## [name, clip, from, to, loop]
const SET := [["idle", "ual_sword_idle", 0.0, -1.0, true], ["run", "mx_run", 0.0, -1.0, true], ["attack", "ual_sword_attack", 0.0, 1.05, false],
	["hit", "ual_hit_chest", 0.0, -1.0, false], ["fly", "ual_knockback", 0.0, -1.0, false], ["die", "ual_death", 0.0, 1.6, false]]

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var rig: Node3D = Node3D.new()
	rig.set_script(Rig)
	root.add_child(rig)
	rig.setup("res://assets/characters/knight_lite.glb", H, Color.WHITE, 0.95, 0.1)
	var clips = Clip.new()
	clips.load_file("res://assets/anim/clips.json")
	var mi: MeshInstance3D = rig.mats[0]
	var arr: Array = mi.mesh.surface_get_arrays(0)
	# the light model from tools/warriors/simplify.py: positions, UVs, and the original vertex each takes its bones from
	var L: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/warriors/grunt_lite.json"))
	var B: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var W: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var per := B.size() / (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var LV := PackedVector3Array()
	var LU := PackedVector2Array()
	for i in L.p.size():
		LV.append(Vector3(L.p[i][0], L.p[i][1], L.p[i][2]))
		LU.append(Vector2(L.uv[i][0], L.uv[i][1]))
	var out_i := PackedInt32Array()
	for i in L.idx: out_i.append(int(i))
	# the sword: the same blade mesh the heroes use, in its light form
	var sw: Array = Arms.blade_arrays(0.95, 0.075, true)
	var sv: PackedVector3Array = sw[Mesh.ARRAY_VERTEX]
	var sn: PackedVector3Array = sw[Mesh.ARRAY_NORMAL]
	var base := LV.size()
	for i: int in sw[Mesh.ARRAY_INDEX]: out_i.append(base + i)
	var vn := base + sv.size()
	var frames: Array = []
	var meta := {}
	var hip_i: int = rig.sk.find_bone("Hip")
	var hip_h: float = (rig.model.transform * rig.sk.get_bone_global_rest(hip_i)).origin.y
	var skin: Skin = mi.skin
	for s in SET:
		var len: float = clips.length(s[1]) if s[3] < 0.0 else s[3]
		var n := int(round((len - s[2]) * FPS))
		if not s[4]: n += 1
		meta[s[0]] = {"start": frames.size(), "n": n, "len": n / FPS if s[4] else (n - 1) / FPS, "loop": s[4]}
		for f in n:
			var pose: Dictionary = clips.sample(s[1], s[2] + minf(f / FPS, len - 0.01))
			if s[0] == "run": pose["blade"] = Vector3(-0.8, -0.25, 0.45).normalized()
			rig.apply(pose, 10.0, 100.0)
			rig.ready_xform = false
			rig.place_sword(pose.get("blade", Vector3(1, 0.4, 0).normalized()))
			var bones: Array = []
			for b in skin.get_bind_count():
				var bi := skin.get_bind_bone(b)
				if bi < 0: bi = rig.sk.find_bone(skin.get_bind_name(b))
				bones.append(rig.sk.get_bone_global_pose(bi) * skin.get_bind_pose(b))
			var mx: Transform3D = rig.sk.global_transform
			var pv := PackedVector3Array()
			var pn := PackedVector3Array()
			var low := 9.0
			for i in base:
				var p := Vector3.ZERO
				var s0 := int(L.src[i]) * per
				for k in per:
					var w := W[s0 + k]
					if w > 0.0: p += ((bones[B[s0 + k]] as Transform3D) * LV[i]) * w
				p = mx * p
				low = minf(low, p.y)
				pv.append(p)
			# smooth normals of this frame's own shape (corners that share a point share a normal)
			var acc := {}
			for t in range(0, L.idx.size(), 3):
				var a := out_i[t]
				var b2 := out_i[t + 1]
				var c := out_i[t + 2]
				var fnm := (pv[c] - pv[a]).cross(pv[b2] - pv[a])
				for q in [a, b2, c]: acc[int(L.pid[q])] = (acc.get(int(L.pid[q]), Vector3.ZERO) as Vector3) + fnm
			for i in base: pn.append((acc.get(int(L.pid[i]), Vector3.UP) as Vector3).normalized())
			var st: Transform3D = rig.sword.global_transform
			for i in sv.size():
				pv.append(st * sv[i])
				pn.append((st.basis * sn[i]).normalized())
			# feet on the ground
			for i in pv.size(): pv[i].y -= low
			frames.append([pv, pn])
	print("verts ", vn, " frames ", frames.size())
	var pos := Image.create(vn, frames.size(), false, Image.FORMAT_RGBAH)
	var nor := Image.create(vn, frames.size(), false, Image.FORMAT_RGBA8)
	for f in frames.size():
		for i in vn:
			var p: Vector3 = frames[f][0][i]
			var q: Vector3 = frames[f][1][i] * 0.5 + Vector3.ONE * 0.5
			pos.set_pixel(i, f, Color(p.x, p.y, p.z, 1.0))
			nor.set_pixel(i, f, Color(q.x, q.y, q.z, 1.0))
	ResourceSaver.save(pos, "res://assets/warriors/grunt_pos.res", ResourceSaver.FLAG_COMPRESS)
	ResourceSaver.save(nor, "res://assets/warriors/grunt_nor.res", ResourceSaver.FLAG_COMPRESS)
	var ov := PackedVector3Array()
	var on := PackedVector3Array()
	var ou := PackedVector2Array()
	var ou2 := PackedVector2Array()
	for i in vn:
		ov.append(frames[0][0][i])
		on.append(frames[0][1][i])
		ou.append(LU[i] if i < base else Vector2.ZERO)
		ou2.append(Vector2((i + 0.5) / vn, 0.0 if i < base else 1.0))   # x: which vertex, y: 1 = steel
	var oa := []
	oa.resize(Mesh.ARRAY_MAX)
	oa[Mesh.ARRAY_VERTEX] = ov
	oa[Mesh.ARRAY_NORMAL] = on
	oa[Mesh.ARRAY_TEX_UV] = ou
	oa[Mesh.ARRAY_TEX_UV2] = ou2
	oa[Mesh.ARRAY_INDEX] = out_i
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, oa)
	am.custom_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 4, 4))
	ResourceSaver.save(am, "res://assets/warriors/grunt.res", ResourceSaver.FLAG_COMPRESS)
	var fa := FileAccess.open("res://assets/warriors/grunt.json", FileAccess.WRITE)
	fa.store_string(JSON.stringify({"fps": FPS, "frames": frames.size(), "clips": meta}))
	fa.close()
	print("BAKED ", meta)
	quit()
