extends Node
## Looks at the hero up close (sword and shield on the back, idling, sword out) from behind, the side and the front.
## Run: godot --path . res://scenes/systems/cc_world_slice.tscn -- --look-test --shots=/dir --quit-after-test

var world: Node3D
var shots: String = ""

func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
	run.call_deferred()

func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func shot(name: String) -> void:
	if shots.is_empty():
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [shots, name])

func run() -> void:
	await ticks(10)
	world.start()
	await ticks(20)
	var p: CharacterBody3D = world.player
	p.velocity = Vector3.ZERO
	p.sheathed = true
	p.peace_t = 99.0
	var cam: Camera3D = Camera3D.new()
	world.add_child(cam)
	cam.fov = 40.0
	cam.current = true
	var hud_was: bool = world.hud.visible
	world.hud.visible = false
	var views: Array = [["back", Vector3(0.6, 1.5, 2.6)], ["side", Vector3(2.8, 1.3, 0.2)], ["back_high", Vector3(-0.8, 2.4, 2.2)], ["front", Vector3(0.4, 1.4, -2.8)]]
	for sheath in [true, false]:
		p.sheathed = sheath
		p.peace_t = 99.0 if sheath else 0.0
		for i in 3:   # idle frames a second apart: does he breathe and shift like a person?
			await ticks(40)
			for v in views:
				if i > 0 and v[0] != "side": continue
				var b: Basis = p.rig.global_transform.basis.orthonormalized()
				var c: Vector3 = p.global_position
				cam.global_position = c + b * (v[1] as Vector3)
				cam.look_at(c + Vector3(0, 1.05, 0), Vector3.UP)
				await shot("%s_%s_%d" % ["sheathed" if sheath else "drawn", v[0], i])
	world.hud.visible = hud_was
	print("LOOK DONE")
	if "--quit-after-test" in OS.get_cmdline_user_args():
		get_tree().quit(0)
