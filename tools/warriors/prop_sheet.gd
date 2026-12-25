extends SceneTree
## Contact sheets of the scenery: godot --path . -s res://tools/warriors/prop_sheet.gd -- --out=/dir
func _initialize() -> void: go.call_deferred()
func go() -> void:
	var P: GDScript = load("res://scripts/warriors/WProps2.gd")
	var out := "."
	for a in OS.get_cmdline_user_args(): if a.begins_with("--out="): out = a.trim_prefix("--out=")
	var w := Node3D.new()
	root.add_child(w)
	var e := WorldEnvironment.new()
	e.environment = Environment.new()
	e.environment.background_mode = Environment.BG_COLOR
	e.environment.background_color = Color("8fa3b5")
	e.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.environment.ambient_light_color = Color("aab8c8")
	e.environment.ambient_light_energy = 0.7
	w.add_child(e)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 1.2
	w.add_child(sun)
	var cam := Camera3D.new()
	cam.far = 6000
	cam.fov = 34
	w.add_child(cam)
	for part in [["props", P.KINDS, 8], ["marks", P.FAR, 4]]:
		var cols: int = part[2]
		var tiles: Array = []
		for k in part[1]:
			var n: Node3D
			if part[0] == "props":
				n = MeshInstance3D.new()
				n.mesh = P.prop(k)
				print(k, " tris ", n.mesh.get_meta("tris"))
			else: n = P.landmark(k)
			w.add_child(n)
			var bb: AABB = (n.mesh if n is MeshInstance3D else n.get_child(0).mesh).get_aabb()
			var c := bb.get_center()
			var r := bb.size.length() * 0.5
			cam.position = c + Vector3(0.35, 0.22, 1).normalized() * r * 3.1
			cam.look_at(c)
			for i in 3: await process_frame
			var im := root.get_texture().get_image()
			im.resize(480, 270)
			tiles.append(im)
			n.free()
		var sheet := Image.create(480 * cols, 270 * ceili(tiles.size() / float(cols)), false, tiles[0].get_format())
		for i in tiles.size(): sheet.blit_rect(tiles[i], Rect2i(0, 0, 480, 270), Vector2i(i % cols * 480, i / cols * 270))
		sheet.save_png("%s/new_%s.png" % [out, part[0]])
	quit()
