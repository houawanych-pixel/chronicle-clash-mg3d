extends SceneTree
## Step 1 of the soldier bake: writes the knight's triangles out for tools/warriors/simplify.py
func _initialize() -> void:
	var n: Node = (load("res://assets/characters/knight_lite.glb") as PackedScene).instantiate()
	var a: Array = (n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.surface_get_arrays(0)
	var f := FileAccess.open("user://grunt_src.bin", FileAccess.WRITE)
	f.store_32(a[0].size()); f.store_32(a[Mesh.ARRAY_INDEX].size())
	f.store_buffer((a[0] as PackedVector3Array).to_byte_array())
	f.store_buffer((a[Mesh.ARRAY_TEX_UV] as PackedVector2Array).to_byte_array())
	f.store_buffer((a[Mesh.ARRAY_INDEX] as PackedInt32Array).to_byte_array())
	f.close()
	print("DUMPED ", ProjectSettings.globalize_path("user://grunt_src.bin"))
	quit()
