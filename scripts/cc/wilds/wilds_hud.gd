extends "res://scripts/cc/world/world_hud.gd"
## The Wilds' controls, laid out like Homelancer's console (owner, Nov 29 2026: "the same control system as Homelancer,
## the analog stick with the buttons set up ... give it a radar map"), in a medieval look (bronze on dark wood, not
## the sci-fi cyan):
##   bottom left: the move stick (it sits at home; touch anywhere on the left and it follows your thumb)
##   bottom middle: the round RADAR (turns with the camera: forward is up; tap = the big map), between two blocks:
##     left block   SPRINT · CROUCH · AIM  /  THROW · POWER · WEAPON
##     right block  USE · LOCK · MAP      /  JUMP · DODGE · GUARD
##   bottom right: ATTACK, big, under the right thumb (tap = light, hold = charge)
## Drag anywhere else to turn the camera. Health, stamina, weapon and power stay as bars top left.

const BRONZE := Color(0.86, 0.68, 0.38)
const WOOD := Color(0.07, 0.05, 0.035, 0.8)
const PARCH := Color(0.96, 0.9, 0.74)
const BSZ := 74.0       # a block button
const GAP := 8.0
const RO := 98.0        # the radar's outer ring
const RADAR_M := 200.0  # metres from the middle of the radar to its edge
const STICK_R := 86.0
const ATTACK_R := 88.0

const LEFT := [["sprint", "SPRINT"], ["crouch", "CROUCH"], ["aim", "AIM"], ["throw", "THROW"], ["ability", "POWER"], ["weapon", "WEAPON"]]
const RIGHT := [["use", "USE"], ["lock", "LOCK"], ["map", "MAP"], ["jump", "JUMP"], ["dodge", "DODGE"], ["guard", "GUARD"]]

var map_open := false   # the big map is up (it covers the view; CLOSE or M shuts it)
var map_zoom := 1.0     # 1 = the whole valley fits the screen's height
var map_pan := Vector2.ZERO   # metres: the map's middle
var map_fingers := {}   # id -> position (one finger pans, two pinch)
var rects := {}         # id -> Rect2 (ui units)

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	buttons = []

func uw() -> float:
	return get_viewport_rect().size.x / scale_ui

func stick_home() -> Vector2:
	return Vector2(36.0 + STICK_R + 20.0, 720.0 - 36.0 - STICK_R - 10.0)

func radar_c() -> Vector2:
	return Vector2(uw() * 0.5, 720.0 - RO - 14.0)

func attack_c() -> Vector2:
	return Vector2(uw() - 36.0 - ATTACK_R - 10.0, 720.0 - 36.0 - ATTACK_R - 10.0)

func layout() -> void:
	rects.clear()
	var rc := radar_c()
	var y2 := 720.0 - 14.0 - BSZ
	var y1 := y2 - GAP - BSZ
	var lx0 := rc.x - RO - 16.0 - (BSZ * 3.0 + GAP * 2.0)
	var rx0 := rc.x + RO + 16.0
	for k in 6:
		var x := (k % 3) * (BSZ + GAP)
		var y := y1 if k < 3 else y2
		rects[LEFT[k][0]] = Rect2(lx0 + x, y, BSZ, BSZ)
		rects[RIGHT[k][0]] = Rect2(rx0 + x, y, BSZ, BSZ)

func down(id: int, p: Vector2) -> void:
	if arena.state != "play":
		arena.menu_tap(p)
		return
	if map_open:
		map_down(id, p)
		return
	if arena.swap_offer != "" and Rect2(arena_center_x() - 120, 250, 240, 60).has_point(p):
		arena.do_swap()
		return
	layout()
	if p.distance_to(attack_c()) < ATTACK_R + 10.0:
		_hit(id, "attack")
		return
	if p.distance_to(radar_c()) < RO:
		open_map()
		return
	for k in rects:
		if (rects[k] as Rect2).grow(4.0).has_point(p):
			_hit(id, str(k))
			return
	if p.x < uw() * 0.42 and p.y > 260.0 and stick_id == -99:
		stick_id = id
		stick_origin = p
		stick = Vector2.ZERO
		fingers[id] = "stick"
	else:
		fingers[id] = "look"

func _hit(id: int, b: String) -> void:
	fingers[id] = b
	held[b] = true
	match b:
		"attack", "dodge", "guard", "lock", "jump", "aim", "weapon":
			arena.player.press(b)
		"crouch":
			crouch_on = not crouch_on
			sprint_on = false
		"sprint":
			sprint_on = not sprint_on
			crouch_on = false
		"map":
			open_map()
		_:
			arena.hud_button(b)

func move(id: int, p: Vector2, rel: Vector2) -> void:
	if map_open:
		map_move(id, p, rel)
		return
	super.move(id, p, rel)

func up(id: int) -> void:
	map_fingers.erase(id)
	super.up(id)
	if stick_id == -99:
		stick_origin = stick_home()

## The cut-corner frame of Homelancer's console, in bronze.
func frame(r: Rect2, col: Color, on := false) -> void:
	var c := minf(12.0, r.size.y * 0.25)
	var pts := PackedVector2Array([r.position + Vector2(c, 0), Vector2(r.end.x - c, r.position.y), Vector2(r.end.x, r.position.y + c),
		Vector2(r.end.x, r.end.y - c), Vector2(r.end.x - c, r.end.y), Vector2(r.position.x + c, r.end.y), Vector2(r.position.x, r.end.y - c), Vector2(r.position.x, r.position.y + c)])
	draw_colored_polygon(pts, Color(0.3, 0.2, 0.08, 0.9) if on else WOOD)
	draw_polyline(pts + PackedVector2Array([pts[0]]), col, 2.5, true)

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * scale_ui)
	var w := uw()
	var pl: Node3D = arena.player
	if pl != null:
		bar(Vector2(24, 34), 300, pl.hp / pl.max_hp, Color("ff3b4f"), "HEALTH")
		bar(Vector2(24, 74), 300, StaminaPool.value / StaminaPool.max_value, Color("ffe14a"), "STAMINA")
		var frac: float = pl.weapon_life_frac()
		var wc := Color("e9d9b0")
		if durability_flash() and int(Time.get_ticks_msec() / 180) % 2 == 0: wc = Color("ff4040")
		bar(Vector2(340, 34), 200, frac, wc, str(pl.weapon.display_name).to_upper())
		var ab: String = AbilityService.active
		bar(Vector2(340, 74), 200, AbilityService.ready_frac(ab), Color("8fd0ff"), AbilityService.display_name(ab).to_upper())
	txt(Vector2(w * 0.5, 42), arena.title_text(), 28, Color("f4e3b0"))
	if msg_t > 0.0:
		txt(Vector2(w * 0.5, 170), msg, 34, Color(1, 1, 1, clampf(msg_t, 0.0, 1.0)))
	if arena.warn_t > 0.0:
		txt(Vector2(w * 0.5, 220), "LIGHTNING!  DROP YOUR METAL", 34, Color("ffe14a"))
	if arena.swap_offer != "":
		var r2 := Rect2(arena_center_x() - 120, 250, 240, 60)
		frame(r2, BRONZE)
		txt(r2.get_center() + Vector2(0, 9), "BAG FULL: SWAP", 22, Color.WHITE)
	if arena.state != "play" or pl == null:
		return
	if map_open:
		_map(pl)
		return
	layout()
	# the stick
	var home := stick_home() if stick_id == -99 else stick_origin
	draw_circle(home, STICK_R, Color(0.07, 0.05, 0.035, 0.35))
	draw_arc(home, STICK_R, 0, TAU, 56, Color(BRONZE, 0.8), 3.0, true)
	draw_circle(home + stick * STICK_R, 34, Color(PARCH, 0.45))
	draw_arc(home + stick * STICK_R, 34, 0, TAU, 32, BRONZE, 2.0, true)
	# the blocks
	for k in rects:
		var id: String = k
		var on: bool = held.get(id, false) or (id == "crouch" and crouch_on) or (id == "sprint" and sprint_on) or (id == "lock" and pl.lock_target != null) or (id == "aim" and pl.aiming)
		var r: Rect2 = rects[k]
		frame(r, Color("ffe08a") if on else BRONZE, on)
		txt(r.get_center() + Vector2(0, 7), _label(id, pl), 17, Color.WHITE)
	# ATTACK
	var ac := attack_c()
	var aon: bool = held.get("attack", false)
	draw_circle(ac, ATTACK_R, Color(0.3, 0.2, 0.08, 0.9) if aon else WOOD)
	draw_arc(ac, ATTACK_R, 0, TAU, 64, Color("ffcf6a"), 4.0, true)
	draw_arc(ac, ATTACK_R - 9.0, 0, TAU, 64, Color(BRONZE, 0.5), 1.5, true)
	var al := "ATTACK"
	if pl.state == "heavy_charge" or pl.charging_loop: al = "RELEASE"
	if pl.aiming: al = "SHOOT"
	txt(ac + Vector2(0, 10), al, 28, Color.WHITE)
	_radar(pl)

func _label(id: String, pl: Node3D) -> String:
	match id:
		"jump":
			return {"glide": "CLOSE", "climb": "LEAP"}.get(pl.state, "JUMP" if pl.is_on_floor() else "GLIDE")
		"guard":
			return "SURF" if pl.state == "surf" else "GUARD"
		"weapon":
			if pl.aiming:
				return "EMBER %d" % InventoryService.count("fire_arrow") if pl.arrow_type == "fire_arrow" else "ARROW %d" % InventoryService.count("arrow")
			return {"one_hand": "SWORD", "two_hand": "GREAT", "spear": "SPEAR"}.get(pl.weapon_class, "WEAPON")
	for e in LEFT + RIGHT:
		if e[0] == id: return str(e[1])
	return id.to_upper()

## The radar: the valley's picture round you, turned so the way the camera looks is up; you in the middle, the
## places (wilds_sites) as icons, foes as red dots, N on the ring.
func _radar(pl: Node3D) -> void:
	var rc := radar_c()
	var rad := RO - 14.0
	var land: Node3D = arena.land
	var yaw: float = arena.camera.cam_yaw
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	var r := Vector3(cos(yaw), 0, -sin(yaw))
	var pp: Vector3 = pl.global_position
	draw_circle(rc, RO, Color(0.07, 0.05, 0.035, 0.85))
	# the map: a round polygon whose corners pick the valley picture round you
	var tex: Texture2D = land.radar_texture(pp)   # (a close-up picture round you, made again as you go)
	var ra: Vector2 = land.radar_at
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	for i in 48:
		var a := TAU * i / 48.0
		var sp := Vector2(cos(a), sin(a))
		pts.append(rc + sp * rad)
		var wpos: Vector3 = pp + r * (sp.x * RADAR_M) + f * (-sp.y * RADAR_M)
		uvs.append(Vector2((wpos.x - ra.x) / land.RADAR_W + 0.5, (wpos.z - ra.y) / land.RADAR_W + 0.5))
		cols.append(Color.WHITE)
	draw_polygon(pts, cols, uvs, tex)
	var to_screen := func(wp: Vector3) -> Vector2:
		var d := wp - pp
		return Vector2(d.dot(r), -d.dot(f)) / RADAR_M * rad
	# places
	for s: Dictionary in arena.sites():
		var v: Vector2 = to_screen.call(s.pos)
		if v.length() > rad - 6.0: v = v.normalized() * (rad - 6.0)   # (far ones sit on the rim, pointing the way)
		_icon(rc + v, str(s.kind), 1.0)
	for e: Node in get_tree().get_nodes_in_group("cc_enemy"):
		if not (e is Node3D): continue
		var v: Vector2 = to_screen.call((e as Node3D).global_position)
		if v.length() < rad - 4.0: draw_circle(rc + v, 4.5, Color("ff4a3a"))
	# you: an arrow pointing the way you face
	var fy: float = pl.yaw
	var face := Vector3(-sin(fy), 0, -cos(fy))
	var fd := Vector2(face.dot(r), -face.dot(f)).normalized()
	var side := Vector2(-fd.y, fd.x)
	draw_colored_polygon(PackedVector2Array([rc + fd * 11.0, rc - fd * 7.0 + side * 7.0, rc - fd * 3.0, rc - fd * 7.0 - side * 7.0]), Color("fff3c4"))
	draw_arc(rc, rad, 0, TAU, 64, Color(0, 0, 0, 0.5), 3.0, true)
	# the ring: bronze with a compass mark for north
	draw_arc(rc, RO - 6.0, 0, TAU, 72, BRONZE, 4.0, true)
	draw_arc(rc, RO, 0, TAU, 72, Color(BRONZE, 0.5), 1.5, true)
	var n: Vector2 = to_screen.call(pp + Vector3(0, 0, -1)).normalized()
	txt(rc + n * (RO - 6.0) + Vector2(0, 6), "N", 16, Color("ffe08a"))
	txt(rc + Vector2(0, RO + 4.0), "MAP", 12, Color(PARCH, 0.7))

## A place's icon (radar and map): town = a little house, dungeon = a dark gate, camp = a flame.
func _icon(c: Vector2, kind: String, s: float) -> void:
	match kind:
		"town":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-7, 2) * s, c + Vector2(0, -6) * s, c + Vector2(7, 2) * s, c + Vector2(5, 2) * s, c + Vector2(5, 7) * s, c + Vector2(-5, 7) * s, c + Vector2(-5, 2) * s]), Color("f6e2a8"))
			draw_polyline(PackedVector2Array([c + Vector2(-7, 2) * s, c + Vector2(0, -6) * s, c + Vector2(7, 2) * s]), Color("5a3b16"), 1.5 * s)
		"dungeon":
			draw_circle(c, 7.0 * s, Color("2b1e2e"))
			draw_arc(c, 7.0 * s, 0, TAU, 20, Color("c58cff"), 2.0 * s)
			draw_rect(Rect2(c + Vector2(-2.5, -3) * s, Vector2(5, 7) * s), Color("c58cff"))
		"camp":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6) * s, c + Vector2(4, 3) * s, c + Vector2(-4, 3) * s]), Color("ff9a3c"))
		_:
			draw_circle(c, 3.5 * s, PARCH)

# ---------------------------------------------------------------- the big map

func open_map() -> void:
	map_open = true
	map_zoom = 1.0
	map_pan = Vector2.ZERO
	stick = Vector2.ZERO
	stick_id = -99
	held.clear()
	fingers.clear()
	map_fingers.clear()

func close_rect() -> Rect2:
	return Rect2(uw() - 36.0 - 150.0, 24.0, 150.0, 54.0)

## Metres per ui unit, and where the map's middle sits on screen.
func map_scale() -> float:
	return arena.land.SIZE / (640.0 * map_zoom)

func map_to_screen(x: float, z: float) -> Vector2:
	return Vector2(uw() * 0.5, 380.0) + (Vector2(x, z) - map_pan) / map_scale()

func map_down(id: int, p: Vector2) -> void:
	if close_rect().has_point(p):
		map_open = false
		return
	map_fingers[id] = p

func map_move(id: int, p: Vector2, rel: Vector2) -> void:
	if not map_fingers.has(id): return
	if map_fingers.size() >= 2:   # two fingers: pinch zooms (and the pair moves the map)
		var ids := map_fingers.keys()
		var other: Vector2 = map_fingers[ids[0] if ids[1] == id else ids[1]]
		var before: float = (map_fingers[id] as Vector2).distance_to(other)
		var after: float = p.distance_to(other)
		if before > 8.0: map_zoom = clampf(map_zoom * after / before, 1.0, 40.0)
		map_pan -= rel * 0.5 * map_scale()
	else:
		map_pan -= rel * map_scale()
	map_fingers[id] = p
	var lim: float = arena.land.SIZE * 0.5
	map_pan = map_pan.clamp(Vector2(-lim, -lim), Vector2(lim, lim))

func _unhandled_input(e: InputEvent) -> void:
	if not map_open: return
	if e is InputEventMouseButton and e.pressed:   # (PC: the wheel zooms)
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: map_zoom = clampf(map_zoom * 1.15, 1.0, 40.0)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: map_zoom = clampf(map_zoom / 1.15, 1.0, 8.0)

func _map(pl: Node3D) -> void:
	var w := uw()
	var land: Node3D = arena.land
	draw_rect(Rect2(0, 0, w, 720), Color(0.04, 0.03, 0.02, 0.92))
	var half: float = land.SIZE * 0.5
	var a := map_to_screen(-half, -half)
	var b := map_to_screen(half, half)
	frame(Rect2(a - Vector2(6, 6), b - a + Vector2(12, 12)), BRONZE)
	draw_texture_rect(land.map_texture(), Rect2(a, b - a), false)
	var si := clampf(0.9 + map_zoom * 0.35, 1.2, 2.4)
	for s: Dictionary in arena.sites():
		var c := map_to_screen(s.pos.x, s.pos.z)
		_icon(c, str(s.kind), si)
		if str(s.get("name", "")) != "" and (map_zoom > 1.6 or str(s.kind) != "camp"):
			txt(c + Vector2(0, 14.0 * si + 12.0), str(s.name), 16, PARCH)
	var pc := map_to_screen(pl.global_position.x, pl.global_position.z)
	var fy: float = pl.yaw
	var fd := Vector2(-sin(fy), -cos(fy))
	var sd := Vector2(-fd.y, fd.x)
	draw_colored_polygon(PackedVector2Array([pc + fd * 14.0, pc - fd * 9.0 + sd * 9.0, pc - fd * 4.0, pc - fd * 9.0 - sd * 9.0]), Color("fff3c4"))
	draw_arc(pc, 16.0, 0, TAU, 24, Color(1, 0.95, 0.75, 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.006)), 2.0)
	txt(Vector2(w * 0.5, 50), "THE WILDS", 30, Color("f4e3b0"))
	var cr := close_rect()
	frame(cr, BRONZE)
	txt(cr.get_center() + Vector2(0, 8), "CLOSE", 22, Color.WHITE)
	txt(Vector2(w * 0.5, 712), "drag to move  ·  pinch to zoom", 15, Color(PARCH, 0.6))
