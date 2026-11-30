extends Node
## Bakes Homelancer's New Terra (Surface.sample) into maps for Chronicle Clash's Wilds. Run INSIDE the Homelancer
## project (copy this file and a scene holding it there): writes to OUT (env NT_OUT):
##   nt_height.res   Image RF, N x N, the ground height (m) every STEP m over the 15 km planet
##   nt_color.png    the ground colour every CSTEP m (Homelancer's biome colours)
##   nt.json         size, steps, tile kinds, the five places (map metres, x east / z south, 0,0 = the middle)
## Map metres: x = gx - 5000 (tile 0's centre is Homelancer's gx 0, the planet runs gx -2500 .. 12500).
const STEP := 8.0
const CSTEP := 15.0
const SIZE := 15000.0

func _ready() -> void:
	var out := OS.get_environment("NT_OUT")
	var t0 := Time.get_ticks_msec()
	var n := int(SIZE / STEP) + 1
	var hd := PackedFloat32Array()
	hd.resize(n * n)
	for j in n:
		for i in n:
			hd[j * n + i] = float(Surface.sample("new_terra", -2500.0 + i * STEP, -2500.0 + j * STEP)[0])
	var him := Image.create_from_data(n, n, false, Image.FORMAT_RF, hd.to_byte_array())
	ResourceSaver.save(him, out.path_join("nt_height.res"), ResourceSaver.FLAG_COMPRESS)
	var cn := int(SIZE / CSTEP)
	var cim := Image.create(cn, cn, false, Image.FORMAT_RGB8)
	for j in cn:
		for i in cn:
			var s: Array = Surface.sample("new_terra", -2500.0 + (i + 0.5) * CSTEP, -2500.0 + (j + 0.5) * CSTEP)
			var c: Color = s[1]
			cim.set_pixel(i, j, Color(c.r, c.g, c.b))
	cim.save_png(out.path_join("nt_color.png"))
	var pl: Dictionary = Surface.PLANETS["new_terra"]
	var locs: Array = []
	for l in pl["locations"]:
		var t := int(l["tile"])
		var p: Vector2 = l["pos"]
		locs.append({"id": l["id"], "name": l["name"], "role": l["role"], "x": (t % 3) * 5000.0 + p.x - 5000.0, "z": (t / 3) * 5000.0 + p.y - 5000.0})
	var meta := {"size": SIZE, "step": STEP, "cstep": CSTEP, "n": n, "tiles": pl["tiles"], "places": locs}
	var f := FileAccess.open(out.path_join("nt.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(meta, " "))
	f.close()
	print("NT BAKE done in ", Time.get_ticks_msec() - t0, " ms")
	get_tree().quit()
