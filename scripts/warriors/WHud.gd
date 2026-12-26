extends Control
## Everything drawn over the game: world map, team select, battle controls (touch, keys, pad), radar, shop, results.
const FONT = preload("res://assets/ui.ttf")
const BOLD = preload("res://assets/ui_bold.ttf")
const Stages = preload("res://scripts/warriors/WStages.gd")
const Roster = preload("res://scripts/warriors/WRoster.gd")
const INK := Color(0.035, 0.05, 0.09, 0.86)
const CREAM := Color("f6ecd2")
const GOLD := Color("d9b25f")
const SKY := Color("8fd8ff")
const RED := Color("ff5146")
const GREEN := Color("8be07a")
var game: Node3D
var W := 1280.0
var k := 1.0
var off := Vector2.ZERO
var fingers := {}               # id -> {kind, id, from, at}
var stick_at := Vector2.ZERO
var stick_v := Vector2.ZERO
var look := Vector2.ZERO
var hits: Array = []            # clickable this frame: [Rect2, action]
var clock := 0.0
var hurt := 0.0
var hit_t := 0.0
var lines: Array = []           # speech: [who, text, seconds]
var pops: Array = []
var ban := {}
var nums: Array = []
var ult := {}
var shop := ""
var talk_text := ""
var talk_name := ""
var pick := "highmere"
var art := {}
var view := Vector3(724, 543, 1.0)     # map x, y, zoom
var picks: Array = []
var ship := 0.0
var tip := 0.0
## battle buttons, measured from the right edge
const BTN := [["attack", Vector2(-118, 598), 72.0, "ATTACK"], ["strong", Vector2(-262, 640), 52.0, "STRONG"], ["dodge", Vector2(-248, 520), 46.0, "DODGE"], ["skill", Vector2(-142, 462), 48.0, "SKILL"], ["special", Vector2(-50, 398), 52.0, "SPECIAL"],
	["blast", Vector2(-374, 668), 33.0, "BOMB"], ["frost", Vector2(-450, 668), 33.0, "FROST"], ["time", Vector2(-526, 668), 33.0, "TIME"], ["potion", Vector2(-602, 668), 33.0, "POTION"], ["jump", Vector2(-362, 560), 50.0, "JUMP"]]

func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	for n in ["world", "highmere", "larkhollow", "icevein", "mistfen", "kestrel_bay", "stonewake", "dread_cay", "moonshoal", "sunreach", "asterreach", "goldmere", "aurelane", "seabreak", "windscar", "greyfen", "dawnrift", "ravenspire"]: art[n] = load("res://assets/warriors/map/%s.jpg" % n)
	for n in ["portrait_lance", "portrait_ally", "portrait_blonde_lance", "portrait_boss"]: art[n] = load("res://assets/citadel/%s.png" % n)

func on_stage() -> void:
	fingers.clear()
	stick_v = Vector2.ZERO
	lines.clear()
	pops.clear()
	nums.clear()
	ban = {}
	shop = ""
	tip = 14.0

# ---------------------------------------------------------------- input

func to_ui(p: Vector2) -> Vector2: return (p - off) / k
func stick() -> Vector2:
	var v := stick_v
	var key := Vector2(float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)),
		float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)))
	var pad := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if key != Vector2.ZERO: v = key.normalized()
	elif pad.length() > 0.22: v = pad
	return v.limit_length(1.0)

func take_look() -> Vector2:
	var v := look
	look = Vector2.ZERO
	var pad := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if pad.length() > 0.2: v += pad * 11.0
	return v

const KEYS := {KEY_J: "attack", KEY_K: "strong", KEY_L: "dodge", KEY_SPACE: "jump", KEY_SHIFT: "dodge", KEY_U: "skill", KEY_I: "special", KEY_1: "blast", KEY_2: "frost", KEY_3: "time", KEY_R: "potion", KEY_E: "use", KEY_ENTER: "use", KEY_Q: "swap", KEY_ESCAPE: "pause", KEY_P: "pause"}
const PAD := {JOY_BUTTON_X: "attack", JOY_BUTTON_Y: "strong", JOY_BUTTON_B: "dodge", JOY_BUTTON_A: "jump", JOY_BUTTON_RIGHT_STICK: "special", JOY_BUTTON_RIGHT_SHOULDER: "skill", JOY_BUTTON_LEFT_SHOULDER: "swap", JOY_BUTTON_DPAD_LEFT: "blast", JOY_BUTTON_DPAD_UP: "frost", JOY_BUTTON_DPAD_RIGHT: "time", JOY_BUTTON_DPAD_DOWN: "potion", JOY_BUTTON_START: "pause"}

## is that button still down? (jump: glide; bomb: aim)
func held(id: String) -> bool:
	if game.autotest: return game.autotest.holds(id)
	for f in fingers.values(): if f.kind == "btn" and f.id == id: return true
	for q in KEYS: if KEYS[q] == id and Input.is_physical_key_pressed(q): return true
	for q in PAD: if PAD[q] == id and Input.is_joy_button_pressed(0, q): return true
	return false

func _input(e: InputEvent) -> void:
	_fit()
	if e is InputEventScreenTouch:
		if e.pressed: down(e.index, to_ui(e.position))
		else: up(e.index)
	elif e is InputEventScreenDrag: move(e.index, to_ui(e.position))
	elif e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if e.pressed: down(1000 + e.button_index, to_ui(e.position))
		else: up(1000 + e.button_index)
	elif e is InputEventMouseMotion:
		for i in [1001, 1002]: if fingers.has(i): move(i, to_ui(e.position))
	elif e is InputEventKey and e.pressed and not e.echo and KEYS.has(e.physical_keycode): act(KEYS[e.physical_keycode])
	elif e is InputEventJoypadButton and e.pressed and PAD.has(e.button_index): act(PAD[e.button_index])

func down(id: int, p: Vector2) -> void:
	for i in range(hits.size() - 1, -1, -1):
		if (hits[i][0] as Rect2).has_point(p):
			fingers[id] = {"kind": "btn", "id": hits[i][1]}
			act(hits[i][1])
			return
	if game.mode != "play": return
	if p.x < W * 0.42 and not fingers.values().any(func(f): return f.kind == "stick"):
		fingers[id] = {"kind": "stick", "from": p}
		stick_at = p
	else: fingers[id] = {"kind": "look", "at": p}

func move(id: int, p: Vector2) -> void:
	if not fingers.has(id): return
	var f: Dictionary = fingers[id]
	if f.kind == "stick":
		var d: Vector2 = p - f.from
		if d.length() > 92.0:      # the base follows a long drag
			f.from = p - d.normalized() * 92.0
			stick_at = f.from
		stick_v = ((p - f.from) / 70.0).limit_length(1.0)
		if stick_v.length() < 0.16: stick_v = Vector2.ZERO
	elif f.kind == "look":
		look += p - (f.at as Vector2)
		f.at = p

func up(id: int) -> void:
	if fingers.has(id) and fingers[id].kind == "stick": stick_v = Vector2.ZERO
	fingers.erase(id)

func act(a: String) -> void:
	if game.mode in ["map", "team"] or a.begins_with("buy") or a in ["pause", "resume", "quit", "mute", "again", "tomap", "village", "talk_close", "next_line"]: game.sfx("ui_tap", -8.0)
	match a:
		"attack", "strong", "dodge", "skill", "special", "jump":
			if game.mode == "map" or game.mode == "team":
				if a == "attack": act("go")
				return
			if game.mode == "talk": act("next_line")
			elif game.mode == "play" and game.hero.alive() and (a in ["dodge", "jump"] or not game.hero.calm):
				if a == "special" and game.hero.gauge < 100.0: return
				game.hero.press(a)
			elif game.mode == "play" and a == "attack" and game.village: game.village.use()
		"blast", "frost", "time": if game.mode == "play" and game.hero and not game.hero.calm: game.rune(a)
		"potion": if game.mode == "play": game.potion()
		"use":
			if game.mode in ["map", "team"]: act("go")
			elif game.mode == "talk": act("next_line")
			elif game.mode == "win": act("tomap")
			elif game.village: game.village.use()
		"swap":
			if game.mode == "play" and game.heroes.size() > 1:
				var i: int = game.heroes.find(game.hero)
				for n in game.heroes.size():
					i = (i + 1) % game.heroes.size()
					if game.heroes[i].alive():
						game.swap(i)
						return
		"pause":
			if game.mode == "play": game.mode = "pause"
			elif game.mode == "pause": game.mode = "play"
			elif game.mode == "talk": act("talk_close")
			elif game.mode == "team": game.mode = "map"
		"resume": game.mode = "play"
		"mute": game.mute()
		"speed":
			game.save.show_speed = not game.save.get("show_speed", false)
			game.store()
		"quit", "tomap":
			game.store()
			game.to_map()
		"again": game.start(game.stage_id)
		"village": game.start("bramblehaven")
		"go":
			if game.mode == "map":
				if not game.unlocked(pick): return
				picks = game.save.party.filter(func(x): return x in Roster.ORDER).slice(0, 2)
				game.mode = "team"
			elif game.mode == "team" and picks.size() > 0:
				var rest: Array = Roster.ORDER.filter(func(x): return x not in picks)
				game.save.party = picks + rest.slice(0, 2 - picks.size())
				game.store()
				game.start(pick)
		"all_open":
			game.save["all_open"] = not game.save.get("all_open", false)
			game.store()
		"back": game.mode = "map"
		"old": get_tree().change_scene_to_file("res://scenes/citadel.tscn")
		"talk_close":
			shop = ""
			if game.village: game.village.close()
		"next_line": if shop == "" and game.village and game.village.talk: talk_text = game.village.talk.say()
		"buy_atk", "buy_hp", "buy_sp", "buy_potion": _buy(a)
		_:
			if a.begins_with("stage_"): pick = a.trim_prefix("stage_")
			elif a.begins_with("swap_"): game.swap(int(a.trim_prefix("swap_")))
			elif a.begins_with("pick_"):
				var h := a.trim_prefix("pick_")
				if h in picks:
					if picks[0] == h: picks.erase(h)
					else:                      # tap again to make them the leader
						picks.erase(h)
						picks.push_front(h)
				elif picks.size() < 2: picks.append(h)
				else: picks[1] = h      # the friend changes, you stay

func cost(a: String) -> int:
	var s: Dictionary = game.save
	return {"buy_atk": 150 * (int(s.up_atk) + 1), "buy_hp": 120 * (int(s.up_hp) + 1), "buy_sp": 140 * (int(s.up_sp) + 1), "buy_potion": 40}[a]

func _buy(a: String) -> void:
	var c := cost(a)
	var s: Dictionary = game.save
	if s.coins < c or (a == "buy_potion" and s.potions >= 6): return
	if a != "buy_potion" and int(s[{"buy_atk": "up_atk", "buy_hp": "up_hp", "buy_sp": "up_sp"}[a]]) >= 10: return
	s.coins -= c
	match a:
		"buy_atk": s.up_atk += 1
		"buy_hp":
			s.up_hp += 1
			for h in game.heroes:
				h.max_hp = h.d.hp * (1.0 + 0.12 * s.up_hp)
				h.hp = h.max_hp
		"buy_sp": s.up_sp += 1
		"buy_potion": s.potions += 1
	game.sfx("coin", -4.0)
	game.store()

# ---------------------------------------------------------------- messages

func say(who: String, s: String) -> void: lines.append([who, s, 3.2 + s.length() * 0.045])
func popup(s: String, c: Color) -> void:
	pops.append([s, c, 1.9])
	if pops.size() > 3: pops.pop_front()
func banner(s: String, small: String) -> void: ban = {"s": s, "small": small, "t": 0.0}
func number(p: Vector3, v: float, big: bool) -> void:
	if nums.size() > 14: nums.pop_front()
	nums.append([p + Vector3(randf() - 0.5, randf() * 0.4, randf() - 0.5), str(int(v)), 0.0, big])
func special(h: Node3D) -> void: ult = {"t": 0.0, "h": h}
func open_talk(f: Node3D) -> void:
	talk_name = f.def.name
	talk_text = f.say()
	shop = f.def.get("shop", "")

func _process(dt: float) -> void:
	clock += dt
	hurt = maxf(0.0, hurt - dt * 2.5)
	hit_t = maxf(0.0, hit_t - dt * 2.0)
	if game.mode in ["play", "talk"]:
		tip = maxf(0.0, tip - dt)
		if not lines.is_empty():
			lines[0][2] -= dt
			if lines[0][2] <= 0.0: lines.pop_front()
	for i in range(pops.size() - 1, -1, -1):
		pops[i][2] -= dt
		if pops[i][2] <= 0.0: pops.remove_at(i)
	for i in range(nums.size() - 1, -1, -1):
		nums[i][2] += dt
		if nums[i][2] > 0.8: nums.remove_at(i)
	if not ban.is_empty():
		ban.t += dt
		if ban.t > 3.2: ban = {}
	if not ult.is_empty():
		ult.t += dt
		if ult.t > 1.7: ult = {}
	if game.mode in ["map", "team"]:
		var s: Dictionary = Stages.STAGES[pick]
		var goal := Vector3(s.map.x + (150.0 if s.map.x < 724.0 else -150.0), s.map.y + 20.0, 1.9) if game.mode == "map" else Vector3(s.map.x, s.map.y, 2.6)
		if clock < 1.6: goal = Vector3(724, 543, 1.02)
		view = view.lerp(goal, 1.0 - exp(-2.6 * dt))
	paint_t -= dt
	if not game.phone or paint_t <= 0.0 or not fingers.is_empty() and paint_t <= 0.02 or game.mode in ["map", "team"]:
		paint_t = 0.045
		queue_redraw()

# ---------------------------------------------------------------- drawing

func _fit() -> void:
	var v := get_viewport_rect().size
	if v.x / v.y >= 16.0 / 9.0:
		k = v.y / 720.0
		off = Vector2.ZERO
	else:
		k = v.x / 1280.0
		off = Vector2(0, (v.y - 720.0 * k) * 0.5)
	W = v.x / k

func text(at: Vector2, s: String, px: int, c: Color, al := 0, bold := true, line := 6) -> float:
	var f: Font = BOLD if bold else FONT
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var x := at.x - (w * 0.5 if al == 0 else (w if al == 1 else 0.0))
	if line > 0: draw_string_outline(f, Vector2(x, at.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, line, Color(0.02, 0.03, 0.06, 0.8 * c.a))
	draw_string(f, Vector2(x, at.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, c)
	return w

func para(at: Vector2, s: String, px: int, c: Color, w: float, gap := 1.35) -> float:
	var y := at.y
	var l := ""
	for word in s.split(" "):
		var tr := (l + " " + word).strip_edges()
		if FONT.get_string_size(tr, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w and l != "":
			text(Vector2(at.x, y), l, px, c, -1, false, 4)
			y += px * gap
			l = word
		else: l = tr
	text(Vector2(at.x, y), l, px, c, -1, false, 4)
	return y + px * gap

func panel(r: Rect2, fill := INK, edge := GOLD, cut := 14.0) -> void:
	var p := PackedVector2Array([r.position + Vector2(cut, 0), Vector2(r.end.x - cut, r.position.y), Vector2(r.end.x, r.position.y + cut), Vector2(r.end.x, r.end.y - cut), r.end - Vector2(cut, 0), Vector2(r.position.x + cut, r.end.y), Vector2(r.position.x, r.end.y - cut), r.position + Vector2(0, cut)])
	draw_colored_polygon(p, fill)
	p.append(p[0])
	draw_polyline(p, edge, 2.0, true)

func button(r: Rect2, s: String, a: String, main := false, on := true) -> void:
	panel(r, (Color("c8892d") if main else Color(0.08, 0.12, 0.2, 0.92)) if on else Color(0.12, 0.12, 0.14, 0.85), CREAM if main and on else (GOLD if on else Color(0.4, 0.4, 0.42)), 10.0)
	text(r.get_center() + Vector2(0, 9 if main else 7), s, 26 if main else 20, CREAM if on else Color(0.6, 0.6, 0.62))
	if on: hits.append([r, a])

func diamond(c: Vector2, r: float, col: Color, edge := Color.WHITE) -> void:
	var p := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
	draw_colored_polygon(p, col)
	p.append(p[0])
	draw_polyline(p, edge, 2.0, true)

func bar(r: Rect2, u: float, c: Color, back := Color(0.05, 0.06, 0.1, 0.85)) -> void:
	var s := r.size.y * 0.5
	var shape := func(w: float) -> PackedVector2Array: return PackedVector2Array([r.position + Vector2(s, 0), r.position + Vector2(maxf(w, s), 0), r.position + Vector2(maxf(w - s, 0.0), r.size.y), r.position + Vector2(0, r.size.y)])
	draw_colored_polygon(shape.call(r.size.x), back)
	if u > 0.02: draw_colored_polygon(shape.call(r.size.x * clampf(u, 0.05, 1.0)), c)
	var o: PackedVector2Array = shape.call(r.size.x)
	o.append(o[0])
	draw_polyline(o, Color(1, 1, 1, 0.55), 1.5, true)

func face(key: String, r: Rect2, dim := false) -> void:
	var t: Texture2D = art.get(Roster.all()[key].face if Roster.all().has(key) else key)
	if t == null: t = art["portrait_boss"]
	var s := t.get_size()
	draw_texture_rect_region(t, r, Rect2((s.x - s.y) * 0.5, 0, s.y, s.y), Color(0.4, 0.4, 0.45) if dim else Color.WHITE)

func pie(c: Vector2, r: float, u: float, col: Color) -> void:
	if u <= 0.0: return
	var p := PackedVector2Array([c])
	for i in 25: p.append(c + Vector2.from_angle(-PI / 2 + TAU * u * i / 24.0) * r)
	draw_colored_polygon(p, col)

var paint_t := 0.0
## one picture holding a disc and a ring: every round button from the same picture goes out in one go
var round_tex: ImageTexture
func _round() -> Texture2D:
	if round_tex: return round_tex
	var im := Image.create(512, 256, false, Image.FORMAT_RGBA8)
	for y in 256: for x in 256:
		var d := Vector2(x - 127.5, y - 127.5).length()
		im.set_pixel(x, y, Color(1, 1, 1, clampf(126.0 - d, 0.0, 1.0)))
		im.set_pixel(x + 256, y, Color(1, 1, 1, clampf(126.0 - d, 0.0, 1.0) * clampf(d - 117.5, 0.0, 1.0)))
	round_tex = ImageTexture.create_from_image(im)
	return round_tex
func disc(c: Vector2, r: float, col: Color) -> void: draw_texture_rect_region(_round(), Rect2(c - Vector2(r, r) * 1.016, Vector2(r, r) * 2.032), Rect2(0, 0, 256, 256), col)
func hoop(c: Vector2, r: float, col: Color) -> void: draw_texture_rect_region(_round(), Rect2(c - Vector2(r, r) * 1.05, Vector2(r, r) * 2.1), Rect2(256, 0, 256, 256), col)

func _draw() -> void:
	game.lap("")
	_paint_all()
	game.lap("hud")

func _paint_all() -> void:
	_fit()
	hits.clear()
	draw_set_transform(off, 0.0, Vector2(k, k))
	match game.mode:
		"map": _map()
		"team": _team()
		"win": _win()
		"dead":
			_battle()
			draw_rect(Rect2(-50, -200, W + 100, 1200), Color(0.1, 0.0, 0.02, 0.6))
			text(Vector2(W * 0.5, 300), "YOUR PARTY HAS FALLEN", 52, CREAM)
			button(Rect2(W * 0.5 - 270, 380, 250, 70), "TRY AGAIN", "again", true)
			button(Rect2(W * 0.5 + 20, 380, 250, 70), "WORLD MAP", "tomap")
		"pause":
			_battle()
			hits.clear()
			draw_rect(Rect2(-50, -200, W + 100, 1200), Color(0.0, 0.01, 0.04, 0.72))
			_pause()
		"talk":
			_battle()
			hits.clear()
			_talk()
		_: if game.land: _battle()

# --- the world map

func at_map(p: Vector2) -> Vector2: return Vector2(W * 0.5, 360) + (p - Vector2(view.x, view.y)) * view.z * _mk()
func _mk() -> float: return maxf(W / 1448.0, 720.0 / 1086.0) * 1.03

func _map() -> void:
	var mk := _mk() * view.z
	draw_rect(Rect2(-50, -300, W + 100, 1400), Color("0d2f52"))
	# keep the painting's edge outside the screen
	view.x = clampf(view.x, W * 0.5 / mk, 1448.0 - W * 0.5 / mk)
	view.y = clampf(view.y, 360.0 / mk, 1086.0 - 360.0 / mk)
	draw_texture_rect(art["world"], Rect2(at_map(Vector2.ZERO), Vector2(1448, 1086) * mk), false)
	# routes between the places, travelled ones lit
	var o: Array = Stages.ORDER
	var legs: Array = []
	for id in o: for q in String(Stages.STAGES[id].needs).split(" ", false): legs.append([q, id])
	for lg in legs:
		var a: Vector2 = Stages.STAGES[lg[0]].map
		var b: Vector2 = Stages.STAGES[lg[1]].map
		var lit: bool = game.unlocked(lg[1])
		var mid := (a + b) * 0.5 + (b - a).orthogonal() * 0.16
		var n := clampi(int(a.distance_to(b) / 11.0), 4, 44)
		for j in n:
			var u := float(j) / n
			var p := a.lerp(mid, u).lerp(mid.lerp(b, u), u)
			var pulse := 0.5 + 0.5 * sin(clock * 4.0 - j * 0.5)
			draw_circle(at_map(p), (3.4 + (1.6 * pulse if lit else 0.0)) * sqrt(view.z), Color(1.0, 0.85, 0.45, 0.95) if lit else Color(1, 1, 1, 0.3))
	for id in o:
		var s: Dictionary = Stages.STAGES[id]
		var c := at_map(s.map)
		var open: bool = game.unlocked(id)
		var done: bool = id in game.save.cleared
		var on: bool = id == pick
		var r := 17.0 + (4.0 * sin(clock * 4.0) if on else 0.0)
		if on:
			for q in 3: draw_arc(c, r + 10.0 + fposmod(clock * 22.0 + q * 14.0, 42.0), 0, TAU, 40, Color(1, 0.9, 0.55, 0.7 - fposmod(clock * 22.0 + q * 14.0, 42.0) / 60.0), 3.0, true)
		diamond(c, r + 5.0, Color(0.05, 0.06, 0.1, 0.9), GOLD)
		diamond(c, r - 3.0, (Color("3f8f6a") if s.get("village", false) else Color("a8322c")) if open else Color(0.3, 0.32, 0.36), Color(1, 1, 1, 0.0))
		_mark(c, "house" if s.get("village", false) else "swords", open)
		if done: text(c + Vector2(r + 2, -r + 4), "✓" if BOLD.has_char(0x2713) else "OK", 22, GREEN)
		text(c + Vector2(0, r + 27), s.name, 17 if on else 14, CREAM if open else Color(0.75, 0.77, 0.8))
		hits.append([Rect2(c - Vector2(34, 34), Vector2(68, 78)), "stage_" + id])
	# title and the chosen place
	draw_rect(Rect2(-10, -200, W + 20, 300), Color(0.01, 0.03, 0.08, 0.55))
	text(Vector2(40, 66), "CHRONICLE CLASH", 46, CREAM, -1)
	var cw := text(Vector2(W - 40, 62), "%d" % int(game.save.coins), 28, Color("ffe08a"), 1)
	diamond(Vector2(W - 62 - cw, 52), 10, Color("ffc94a"), Color("fff2c0"))
	var s: Dictionary = Stages.STAGES[pick]
	var left: bool = s.map.x > 724.0
	var R := Rect2(30 if left else W - 420, 120, 390, 566)
	panel(R, Color(0.035, 0.05, 0.09, 0.93))
	var pic: Texture2D = art[s.art]
	var ps := pic.get_size()
	var pr := Rect2(R.position + Vector2(14, 14), Vector2(362, 168))
	var sw := minf(ps.x, 620.0)
	var src := Rect2(ps * (s.art_at as Vector2) - Vector2(sw, sw * 168.0 / 362.0) * 0.5, Vector2(sw, sw * 168.0 / 362.0))
	src.position = src.position.clamp(Vector2.ZERO, ps - src.size)
	draw_texture_rect_region(pic, pr, src)
	draw_rect(pr, GOLD, false, 2.0)
	# flip through the stages without hunting for them on the map
	var at: int = Stages.ORDER.find(pick)
	button(Rect2(pr.position + Vector2(8, 54), Vector2(52, 60)), "<", "stage_" + String(Stages.ORDER[posmod(at - 1, Stages.ORDER.size())]))
	button(Rect2(pr.position + Vector2(302, 54), Vector2(52, 60)), ">", "stage_" + String(Stages.ORDER[(at + 1) % Stages.ORDER.size()]))
	text(Vector2(R.end.x - 22, R.position.y + 216), "%d / %d" % [at + 1, Stages.ORDER.size()], 15, Color(0.75, 0.8, 0.88), 1)
	text(R.position + Vector2(22, 216), s.region, 15, SKY, -1)
	text(R.position + Vector2(22, 246), s.name, 26, CREAM, -1)
	para(R.position + Vector2(22, 278), s.blurb, 17, Color(0.86, 0.88, 0.92), 346)
	var y := R.position.y + 382
	text(Vector2(R.position.x + 22, y), "DIFFICULTY", 14, Color(0.65, 0.7, 0.78), -1)
	text(Vector2(R.end.x - 22, y), s.level if not s.has("village") else "PEACEFUL, FOR NOW", 17, {"EASY": Color("ffd34a"), "EVEN": Color("ff9a3a"), "TOUGH": Color("ff5a4a"), "INCREDIBLE": Color("b07aff"), "IMPOSSIBLE": Color("c8ccd6"), "INVINCIBLE": Color("ffffff"), "BEYOND": Color("ffe9a0")}.get(s.level, GREEN), 1)
	text(Vector2(R.position.x + 22, y + 28), "FIRST CLEAR", 14, Color(0.65, 0.7, 0.78), -1)
	text(Vector2(R.end.x - 22, y + 28), "+%d COINS" % s.coins, 17, Color("ffe08a"), 1)
	if game.save.best.has(pick):
		text(Vector2(R.position.x + 22, y + 56), "BEST TIME", 14, Color(0.65, 0.7, 0.78), -1)
		text(Vector2(R.end.x - 22, y + 56), _time(game.save.best[pick]), 17, CREAM, 1)
	var open: bool = game.unlocked(pick)
	button(Rect2(R.position + Vector2(22, 474), Vector2(346, 72)), ("ENTER VILLAGE" if s.has("village") else "TO BATTLE") if open else "CLEAR %s FIRST" % _first(s.needs), "go", true, open)
	var bx := W - 370 if left else 30.0
	button(Rect2(bx, 654, 190, 44), "OLDER STAGES", "old")
	button(Rect2(bx, 600, 342, 44), "TEST: ALL STAGES OPEN" if game.save.get("all_open", false) else "TEST: OPEN ALL STAGES", "all_open")
	button(Rect2(bx + 202, 654, 140, 44), "SOUND OFF" if not game.save.get("mute", false) else "SOUND ON", "mute")

func _first(needs: String) -> String:
	for q in needs.split(" "): if q not in game.save.cleared: return String(Stages.STAGES[q].name).split(" ")[0 if q != "capital" else 2]
	return ""

func _mark(c: Vector2, kind: String, on: bool) -> void:
	var col := CREAM if on else Color(0.65, 0.66, 0.7)
	if kind == "house":
		draw_colored_polygon(PackedVector2Array([c + Vector2(-10, 0), c + Vector2(0, -10), c + Vector2(10, 0)]), col)
		draw_rect(Rect2(c + Vector2(-7, 0), Vector2(14, 9)), col)
	else:
		draw_line(c + Vector2(-9, 9), c + Vector2(9, -9), col, 3.5, true)
		draw_line(c + Vector2(9, 9), c + Vector2(-9, -9), col, 3.5, true)
		draw_line(c + Vector2(-9, 3), c + Vector2(-3, 9), col, 2.5, true)
		draw_line(c + Vector2(9, 3), c + Vector2(3, 9), col, 2.5, true)

func _time(t: float) -> String: return "%d:%02d" % [int(t) / 60, int(t) % 60]

# --- who goes

func _team() -> void:
	_map()
	hits.clear()
	draw_rect(Rect2(-50, -300, W + 100, 1400), Color(0.01, 0.02, 0.06, 0.8))
	text(Vector2(W * 0.5, 74), "CHOOSE YOUR TWO", 42, CREAM)
	text(Vector2(W * 0.5, 108), "First one is you, the second fights beside you. Swap any time in battle. Tap again to make someone the leader.", 17, Color(0.8, 0.84, 0.9), 0, false)
	var cw := 226.0
	var x0 := W * 0.5 - cw * Roster.ORDER.size() * 0.5
	for i in Roster.ORDER.size():
		var id: String = Roster.ORDER[i]
		var h: Dictionary = Roster.all()[id]
		var on: bool = id in picks
		var r := Rect2(x0 + i * cw + 7, 134, cw - 14, 436)
		panel(r, Color(0.07, 0.1, 0.17, 0.96) if on else Color(0.04, 0.05, 0.08, 0.92), h.col if on else Color(0.4, 0.44, 0.5))
		face(id, Rect2(r.position + Vector2(14, 14), Vector2(184, 184)), not on)
		text(Vector2(r.position.x + 106, 362), h.name, 23, CREAM if on else Color(0.7, 0.72, 0.76))
		text(Vector2(r.position.x + 106, 384), h.style, 14, h.col)
		para(Vector2(r.position.x + 16, 412), h.tip, 15, Color(0.82, 0.85, 0.9), 182)
		text(Vector2(r.position.x + 16, 492), "SKILL", 12, Color(0.6, 0.65, 0.72), -1)
		text(Vector2(r.position.x + 196, 492), h.skill, 14, CREAM, 1)
		text(Vector2(r.position.x + 14, 516), "SPECIAL", 11, Color(0.6, 0.65, 0.72), -1)
		text(Vector2(r.position.x + 198, 516), h.special, 12, CREAM, 1)
		if h.get("stand_in", false): text(Vector2(r.position.x + 106, 550), "STAND-IN MODEL", 12, Color("ffb86a"))
		if on:
			var n := picks.find(id)
			diamond(r.position + Vector2(24, 24), 20, h.col.darkened(0.45), h.col)
			text(r.position + Vector2(24, 31), "1ST" if n == 0 else str(n + 1), 15 if n == 0 else 19, CREAM)
		hits.append([r, "pick_" + id])
	button(Rect2(W * 0.5 - 390, 600, 200, 72), "BACK", "back")
	button(Rect2(W * 0.5 - 170, 600, 560, 72), "START  ·  %s" % Stages.STAGES[pick].name, "go", true, picks.size() > 0)

# --- in battle

func _battle() -> void:
	var h: Node3D = game.hero
	if h == null: return
	var calm: bool = h.calm
	if hurt > 0.0:
		for i in 6: draw_rect(Rect2(-4 + i * 9, -off.y / k + i * 9, W + 8 - i * 18, 720 + off.y / k * 2 - i * 18), Color(1, 0.1, 0.05, hurt * 0.16), false, 10.0)
	_marks()
	# you
	panel(Rect2(18, 16, 388, 92), INK, h.d.col)
	face(h.key, Rect2(28, 24, 76, 76))
	text(Vector2(116, 45), h.d.name, 21, CREAM, -1)
	bar(Rect2(116, 54, 276, 18), h.hp / h.max_hp, Color("5fe08a") if h.hp > h.max_hp * 0.3 else RED)
	bar(Rect2(116, 79, 276, 13), h.gauge / 100.0, Color("ffd24a") if h.gauge < 100.0 else Color("fff2b0").lerp(h.d.col, 0.5 + 0.5 * sin(clock * 10.0)))
	# the others: tap to become them
	var y := 122.0
	for i in game.heroes.size():
		var o: Node3D = game.heroes[i]
		if o == h: continue
		var r := Rect2(18, y, 176, 52)
		panel(r, Color(INK, 0.72), o.d.col if o.alive() else Color(0.4, 0.4, 0.4), 8.0)
		face(o.key, Rect2(24, y + 5, 42, 42), not o.alive())
		text(Vector2(74, y + 22), o.d.name, 14, CREAM if o.alive() else Color(0.6, 0.6, 0.6), -1)
		bar(Rect2(74, y + 28, 110, 8), o.hp / o.max_hp, Color("5fe08a"))
		bar(Rect2(74, y + 39, 110, 6), o.gauge / 100.0, Color("ffd24a"))
		if o.alive(): hits.append([r, "swap_%d" % i])
		y += 58.0
	_radar()
	if game.save.get("show_speed", false): text(Vector2(W * 0.5, 708), "%d A SECOND   PICTURE %d" % [roundi(game.speed), game.level + 1], 15, CREAM)
	# the mission
	if game.goal >= 0 and game.goal < game.stage.goals.size() and not calm:
		var g: Dictionary = game.stage.goals[game.goal]
		var s: String = g.text + ("   " + game.goal_left() if game.goal_left() != "" else "")
		var w := BOLD.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x + 56
		var mx := (406.0 + W - 190.0) * 0.5
		panel(Rect2(mx - w * 0.5, 14, w, 38), INK, GOLD, 9.0)
		text(Vector2(mx, 40), s, 19, CREAM)
	elif calm:
		panel(Rect2(W * 0.5 - 150, 14, 300, 38), INK, GREEN, 9.0)
		text(Vector2(W * 0.5, 40), game.stage.name, 19, CREAM)
	_foe_bar()
	if not calm:
		var cx := W - 24
		text(Vector2(cx, 262), str(game.total_kos), 44, CREAM, 1)
		text(Vector2(cx, 284), "K.O.", 17, GOLD, 1)
		if game.fx.combo_hits > 4:
			var pop := 1.0 + hit_t * 0.12
			text(Vector2(W * 0.5 + 330, 210), str(game.fx.combo_hits), int(52 * pop), Color("ffe08a"), 1)
			text(Vector2(W * 0.5 + 336, 208), "HITS", 18, CREAM, -1)
	# stick
	var sc: Vector2 = stick_at if stick_v != Vector2.ZERO else Vector2(158, 572)
	draw_circle(sc, 84, Color(0.03, 0.05, 0.1, 0.28))
	draw_arc(sc, 84, 0, TAU, 48, Color(1, 1, 1, 0.38), 2.5, true)
	draw_circle(sc + stick_v * 56, 36, Color(1, 1, 1, 0.42))
	if calm: _calm_buttons()
	elif not game.cine.has("who"): _buttons(h)
	button(Rect2(W - 72, 178, 50, 40), "II", "pause")
	_talk_line()
	_banners()
	if not ult.is_empty(): _ultra()
	if tip > 0.0 and not calm and game.goal == 0 and game.stage_id == "highmere" and lines.is_empty():
		text(Vector2(maxf(502.0, W * 0.5 - 140.0), 600), "ATTACK builds the string, STRONG ends it: five finishers", 16, Color(1, 1, 1, minf(1.0, tip * 0.5)), 0, false)

func _buttons(h: Node3D) -> void:
	for b in BTN: disc(Vector2(W + b[1].x, b[1].y), b[2], Color(0.03, 0.05, 0.1, 0.62))
	var words: Array = []
	for b in BTN:
		var id: String = b[0]
		var c := Vector2(W + b[1].x, b[1].y)
		var r: float = b[2]
		var label: String = b[3]
		var ready := 1.0
		var col := Color(0.85, 0.89, 0.95)
		match id:
			"attack": col = h.d.col
			"strong": col = Color("ffb14a")
			"skill":
				ready = 1.0 - h.skill_cd / 9.0
				label = h.d.skill
				col = h.d.col
			"special":
				ready = h.gauge / 100.0
				col = Color("ffe27a")
			"blast", "frost", "time":
				ready = 1.0 - game.runes[id] / game.RUNE_CD[id]
				col = {"blast": Color("5fd8ff"), "frost": Color("b8f0ff"), "time": Color("ffe27a")}[id]
			"potion":
				ready = 1.0 if game.save.potions > 0 else 0.0
				col = Color("7dffb0")
			"jump": col = Color("bfe6ff")
		var hot: bool = id == "strong" and game.broken_near() or id == "special" and ready >= 1.0 or id == "attack" and h.flurry_t > 0.0
		if ready < 1.0: pie(c, r - 3, ready, Color(col, 0.22))
		else: disc(c, r - 4, Color(col, 0.17 if not hot else 0.35 + 0.2 * sin(clock * 12.0)))
		hoop(c, r, Color(col, 1.0 if ready >= 1.0 else 0.4))
		if hot: hoop(c, r + 7 + 3 * sin(clock * 12.0), Color(col, 0.8))
		_glyph(id, c - Vector2(0, r * 0.12), r * 0.46, Color(1, 1, 1, 0.95 if ready >= 1.0 else 0.45), h)
		words.append([c + Vector2(0, r * 0.74), "SMASH" if id == "strong" and hot else label, int(clampf(r * 0.27, 11, 17)), CREAM if ready >= 1.0 else Color(0.7, 0.72, 0.76)])
		if id == "potion": words.append([c + Vector2(r * 0.75, -r * 0.55), str(int(game.save.potions)), 18, CREAM])
		hits.append([Rect2(c - Vector2(r, r) * 1.06, Vector2(r, r) * 2.12), id])
	for w in words: text(w[0], w[1], w[2], w[3])

func _glyph(id: String, c: Vector2, r: float, col: Color, h: Node3D) -> void:
	match id:
		"attack", "strong":
			var kind: String = h.d.arm
			if kind == "bow":
				draw_arc(c - Vector2(r * 0.3, 0), r, -1.1, 1.1, 20, col, 3.5, true)
				draw_line(c + Vector2(-r * 0.8, 0), c + Vector2(r, 0), col, 3, true)
			elif kind == "gun":
				draw_colored_polygon(PackedVector2Array([c + Vector2(-r, -r * 0.4), c + Vector2(r, -r * 0.4), c + Vector2(r, 0), c + Vector2(-r * 0.2, 0), c + Vector2(-r * 0.4, r * 0.7), c + Vector2(-r, r * 0.7)]), col)
			elif kind == "staff": _star(c, r, col)
			else:
				var d := Vector2(0.72, -0.72)
				var n := d.orthogonal()
				var w := 0.13 if kind == "sword" else 0.24
				draw_colored_polygon(PackedVector2Array([c + d * r * 1.15, c + (d * 0.75 + n * w) * r, c + (-d * 0.35 + n * w) * r, c + (-d * 0.35 - n * w) * r, c + (d * 0.75 - n * w) * r]), col)
				draw_line(c + (-d * 0.4 + n * 0.45) * r, c + (-d * 0.4 - n * 0.45) * r, col, 4, true)
				draw_line(c - d * 0.4 * r, c - d * 0.95 * r, col, 4, true)
			if id == "strong": draw_arc(c, r * 1.25, -0.3, 1.6, 16, col, 3.5, true)
		"dodge": for i in 3: draw_polyline(PackedVector2Array([c + Vector2(-r + i * r * 0.65, -r * 0.6), c + Vector2(-r * 0.4 + i * r * 0.65, 0), c + Vector2(-r + i * r * 0.65, r * 0.6)]), Color(col, 0.4 + 0.3 * i), 4, true)
		"skill": draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.25, -r), c + Vector2(-r * 0.65, r * 0.15), c + Vector2(-r * 0.05, r * 0.15), c + Vector2(-r * 0.25, r), c + Vector2(r * 0.65, -r * 0.2), c + Vector2(r * 0.05, -r * 0.2)]), col)
		"special": _star(c, r * 1.1, col)
		"jump": for i in 2: draw_polyline(PackedVector2Array([c + Vector2(-r * 0.8, r * (0.15 + i * 0.65)), c + Vector2(0, r * (-0.75 + i * 0.65)), c + Vector2(r * 0.8, r * (0.15 + i * 0.65))]), Color(col, 1.0 - 0.45 * i), 5, true)
		"blast":
			draw_circle(c + Vector2(0, r * 0.15), r * 0.7, col)
			draw_line(c + Vector2(r * 0.4, -r * 0.45), c + Vector2(r * 0.8, -r * 0.95), col, 3, true)
		"frost": for i in 3: draw_line(c - Vector2.from_angle(PI * i / 3.0) * r, c + Vector2.from_angle(PI * i / 3.0) * r, col, 3, true)
		"time":
			draw_arc(c, r * 0.9, 0, TAU, 28, col, 3, true)
			draw_polyline(PackedVector2Array([c + Vector2(0, -r * 0.6), c, c + Vector2(r * 0.4, r * 0.2)]), col, 3, true)
		"potion":
			draw_circle(c + Vector2(0, r * 0.3), r * 0.7, col)
			draw_rect(Rect2(c + Vector2(-r * 0.22, -r), Vector2(r * 0.44, r * 0.8)), col)

func _star(c: Vector2, r: float, col: Color) -> void:
	var p := PackedVector2Array()
	for i in 8: p.append(c + Vector2.from_angle(-PI / 2 + TAU * i / 8.0) * r * (1.0 if i % 2 == 0 else 0.34))
	draw_colored_polygon(p, col)

func _calm_buttons() -> void:
	var v: Node3D = game.village
	if v == null: return
	var s := ""
	if v.near: s = "TALK" if not v.near.def.has("shop") else "SHOP"
	elif v.at_bell(): s = "RING THE BELL"
	elif v.at_exit(): s = "WORLD MAP"
	if s != "":
		button(Rect2(W - 330, 566, 290, 84), s, "use", true)
		if v.near: text(Vector2(W - 185, 552), v.near.def.name, 18, CREAM)
	elif lines.is_empty(): text(Vector2(W - 40, 676), "Walk up to people, stalls or the shrine. South gate leads to the world map.", 16, Color(1, 1, 1, 0.85), 1, false)
	var cw := text(Vector2(W - 250, 60), str(int(game.save.coins)), 26, Color("ffe08a"), 1)
	diamond(Vector2(W - 268 - cw, 51), 9, Color("ffc94a"), Color("fff2c0"))

func _radar() -> void:
	if game.land == null: return
	var c := Vector2(W - 104, 92)
	var R := 80.0
	var span := 105.0      # metres across half the radar
	var h: Node3D = game.hero
	var p := Vector2(h.global_position.x, h.global_position.z)
	draw_circle(c, R + 5, INK)
	var S: float = game.land.SIZE
	var pts := PackedVector2Array()
	var uv := PackedVector2Array()
	for i in 40:
		var d := Vector2.from_angle(TAU * i / 40.0)
		pts.append(c + d * R)
		uv.append((p + d.rotated(-game.cam_yaw) * span) / S + Vector2(0.5, 0.5))
	draw_colored_polygon(pts, Color.WHITE, uv, game.land.map_tex)
	var put := func(q: Vector3) -> Vector2: return ((Vector2(q.x, q.z) - p).rotated(game.cam_yaw) / span * R)
	for g in game.land.gates:
		if g.open: continue
		var a: Vector2 = put.call(Vector3(g.c.x, 0, g.c.y))
		if a.length() < R - 4:
			var o: Vector2 = (g.d as Vector2).orthogonal().rotated(game.cam_yaw) * 8.0
			draw_line(c + a - o, c + a + o, SKY, 3.5)
	for i in range(1, game.trail.size(), 2):
		if h.calm: break
		var a: Vector2 = put.call(Vector3(game.trail[i].x, 0, game.trail[i].y))
		if a.length() < R - 3: draw_rect(Rect2(c + a - Vector2(1.6, 1.6), Vector2(3.2, 3.2)), Color(1, 0.86, 0.35, 0.9))
	for i in game.crowd.cap:
		if game.crowd.st[i] in [0, 7]: continue
		var a: Vector2 = put.call(game.crowd.pos[i])
		if a.length() < R - 2: draw_rect(Rect2(c + a - Vector2(1.3, 1.3), Vector2(2.6, 2.6)), RED)
	if game.village: for f in game.village.folk:
		var a: Vector2 = put.call(f.global_position)
		if a.length() < R - 3 and f.visible: draw_circle(c + a, 3.0, Color("ffd86a") if f.def.has("shop") else GREEN)
	for o in game.heroes:
		if o == h: continue
		var a: Vector2 = put.call(o.global_position)
		if a.length() < R - 3: draw_circle(c + a, 4.0, o.d.col)
	if not h.calm: for s in game.goal_spots():
		var a: Vector2 = (put.call(s) as Vector2).limit_length(R - 6)
		diamond(c + a, 7 + sin(clock * 5.0), Color("ffcf3a"), Color(0.2, 0.1, 0.0))
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -9).rotated(-h.yaw + game.cam_yaw), c + Vector2(6, 7).rotated(-h.yaw + game.cam_yaw), c + Vector2(-6, 7).rotated(-h.yaw + game.cam_yaw)]), CREAM)
	hoop(c, R + 5, GOLD)
	hits.append([Rect2(c - Vector2(R, R), Vector2(R, R) * 2.0), "pause"])      # tap the little map: the whole map
	var a: String = game.land.area_at(h.global_position)
	text(Vector2(W - 80, c.y + R + 24), String(game.stage.areas[a].name), 14, CREAM, 1)

func _spot(p: Vector3) -> Vector2: return to_ui(game.camera.unproject_position(p))

func _marks() -> void:
	var cam: Camera3D = game.camera
	if not game.hero.calm and game.goal_wait <= 0.0:
		for s in game.goal_spots():
			var d: float = s.distance_to(game.hero.global_position)
			if d < 16.0: continue
			var p: Vector3 = s + Vector3.UP * 5.0
			var q := _spot(p)
			if cam.is_position_behind(p): q = Vector2(W * 0.5 - (q.x - W * 0.5) * 9.0, 600)
			q = q.clamp(Vector2(430, 120), Vector2(W - 430, 500))
			diamond(q, 12, Color("ffcf3a"), Color(0.25, 0.13, 0.0))
			text(q + Vector2(0, 32), "%dm" % int(d), 15, CREAM)
	if game.village and not game.village.raid:
		for f in game.village.folk:
			var p: Vector3 = f.global_position + Vector3.UP * (f.h + 0.35)
			var d: float = p.distance_to(cam.global_position)
			if d < 16.0 and not cam.is_position_behind(p):
				var a := clampf((16.0 - d) / 5.0, 0.0, 1.0)
				text(_spot(p), f.def.name, 15, Color(Color("ffe08a") if f.def.has("shop") else CREAM, a))
	for e in game.elites:
		if not is_instance_valid(e) or not e.alive() or (e.open_t <= 0.0 and e.state != "broken"): continue
		var p: Vector3 = e.global_position + Vector3.UP * 1.25 * e.scale_k
		if cam.is_position_behind(p) or p.distance_to(cam.global_position) > 40.0: continue
		var q := _spot(p)
		var n: int = int(e.pip_max)
		for i in n:
			var a0 := -PI / 2 + TAU * i / n + 0.06
			draw_arc(q, 46, a0, a0 + TAU / n - 0.12, 8, Color("ffe28a") if i < ceili(e.pips) else Color(0, 0, 0, 0.45), 9.0, true)
		if e.state == "broken": _star(q, 26 + 6 * sin(clock * 12.0), Color("fff2b0"))
	for x in nums:
		if cam.is_position_behind(x[0]): continue
		var u: float = x[2] / 0.8
		text(_spot(x[0]) - Vector2(0, 46 * u), x[1], 30 if x[3] else 22, Color(Color("ffd24a") if x[3] else Color.WHITE, 1.0 - u * u))

func _foe_bar() -> void:
	var e: Node3D = game._near_elite()
	if e == null: return
	var w := 460.0 if e.boss else 320.0
	var x := W * 0.5 - w * 0.5
	var cx := (406.0 + W - 190.0) * 0.5
	x = cx - w * 0.5
	text(Vector2(cx, 80), e.title, 18, Color("ffc3b8"))
	bar(Rect2(x, 88, w, 14 if e.boss else 11), e.hp / e.max_hp, RED if not e.second else Color("ff7a2a"))

func _talk_line() -> void:
	if lines.is_empty() or game.mode == "talk": return
	var l: Array = lines[0]
	var nm: String = l[0]
	var w := 446.0
	var x := maxf(200.0, W * 0.5 - 380.0)
	var r := Rect2(minf(x, W - 645.0 - w), 632 if W > 1330.0 else 540, w, 78)
	panel(r, Color(INK, 0.9), GOLD, 10.0)
	var key: String = nm if Roster.all().has(nm) else "elyza"
	var title: String = Roster.all()[nm].name if Roster.all().has(nm) else "ELDER MAREN"
	face(key, Rect2(r.position + Vector2(8, 8), Vector2(60, 60)))
	text(r.position + Vector2(80, 24), title, 15, SKY, -1)
	para(r.position + Vector2(80, 45), l[1], 16, CREAM, w - 92, 1.2)

func _banners() -> void:
	var y := 158.0
	for p in pops:
		text(Vector2(W * 0.5, y), p[0], 27, Color(p[1], minf(1.0, p[2] * 2.0)))
		y += 34.0
	if not ban.is_empty():
		var u: float = minf(1.0, ban.t * 4.0) * minf(1.0, (3.2 - ban.t) * 3.0)
		var h := 86.0 * u
		draw_rect(Rect2(-10, 262 - h * 0.5, W + 20, h), Color(0.02, 0.03, 0.07, 0.72 * u))
		draw_rect(Rect2(-10, 262 - h * 0.5, W + 20, 2), Color(GOLD, u))
		draw_rect(Rect2(-10, 262 + h * 0.5, W + 20, 2), Color(GOLD, u))
		text(Vector2(W * 0.5 - (1.0 - u) * 200.0, 246), ban.small, 16, Color(SKY, u))
		text(Vector2(W * 0.5 + (1.0 - u) * 200.0, 284), ban.s, 36, Color(CREAM, u))

func _ultra() -> void:
	var u: float = ult.t
	var h: Node3D = ult.h
	if not is_instance_valid(h): return
	var a := minf(1.0, u * 6.0) * minf(1.0, (1.7 - u) * 4.0)
	var x := lerpf(-W, 0.0, minf(1.0, u * 5.0))
	draw_colored_polygon(PackedVector2Array([Vector2(x, 474), Vector2(x + W + 20, 438), Vector2(x + W + 20, 560), Vector2(x, 596)]), Color(h.d.col.darkened(0.72), 0.8 * a))
	draw_line(Vector2(x, 474), Vector2(x + W + 20, 438), Color(h.d.col, a), 4, true)
	draw_line(Vector2(x, 596), Vector2(x + W + 20, 560), Color(h.d.col, a), 4, true)
	text(Vector2(W * 0.5 - x * 0.5, 540), h.d.special, 58, Color(CREAM, a), 0, true, 12)

func _pause() -> void:
	text(Vector2(W * 0.5, 66), "PAUSED  ·  " + String(game.stage.name), 32, CREAM)
	# the whole zone
	var R := Rect2(W * 0.5 - 500, 96, 590, 590)
	panel(R.grow(8), Color(0.03, 0.05, 0.09, 0.95))
	draw_texture_rect(game.land.map_tex, R, false)
	var S: float = game.land.SIZE
	var put := func(q: Vector2) -> Vector2: return R.position + (q / S + Vector2(0.5, 0.5)) * R.size
	for g in game.land.gates: if not g.open:
		var o: Vector2 = (g.d as Vector2).orthogonal() * 15.0
		draw_line(put.call(g.c - o), put.call(g.c + o), SKY, 5)
	for n in game.stage.areas:
		var a: Dictionary = game.stage.areas[n]
		var c: Vector2 = put.call(a.p)
		if a.has("outpost") or a.has("boss"): diamond(c, 13, Color("2f6fd0") if n in game.taken else Color("a8322c"), CREAM)
		text(c + Vector2(0, 32), a.name, 15, CREAM)
	for s in game.goal_spots(): draw_arc(put.call(Vector2(s.x, s.z)), 20 + 3 * sin(clock * 5.0), 0, TAU, 30, Color("ffcf3a"), 4, true)
	for o in game.heroes: draw_circle(put.call(Vector2(o.global_position.x, o.global_position.z)), 8 if o == game.hero else 5, o.d.col)
	var x := W * 0.5 + 130
	button(Rect2(x, 110, 360, 72), "RESUME", "resume", true)
	button(Rect2(x, 196, 360, 54), "RESTART", "again")
	button(Rect2(x, 262, 360, 54), "WORLD MAP", "quit")
	button(Rect2(x, 328, 360, 54), "SOUND ON" if game.save.get("mute", false) else "SOUND OFF", "mute")
	button(Rect2(x, 394, 360, 54), "HIDE SPEED" if game.save.get("show_speed", false) else "SHOW SPEED", "speed")
	var y := 486.0
	for l in ["ATTACK x1 to x5, then STRONG: five finishers", "DODGE late: time slows, then ATTACK", "Rune circle: empty it, then STRONG to smash", "JUMP twice, keep holding to glide. STRONG in the air: slam", "BOMB: tap to throw, hold to aim further", "Hold the stick out of a dodge to sprint", "Keys: Space jump, J K L, U skill, I special, 1 2 3, Q swap"]:
		text(Vector2(x, y), l, 16, Color(0.85, 0.88, 0.93), -1, false)
		y += 27.0

func _talk() -> void:
	var r := Rect2(W * 0.5 - 430, 520, 860, 170)
	panel(r, Color(0.035, 0.05, 0.09, 0.95))
	text(r.position + Vector2(28, 38), talk_name, 22, SKY, -1)
	para(r.position + Vector2(28, 72), talk_text, 21, CREAM, 560)
	if shop == "": button(Rect2(r.end - Vector2(240, 146), Vector2(214, 54)), "ASK MORE", "next_line")
	button(Rect2(r.end - Vector2(240, 76), Vector2(214, 54)), "GOODBYE", "talk_close", shop == "")
	if shop == "": return
	var s: Dictionary = game.save
	var items: Array = {"smith": [["buy_atk", "SHARPEN THE BLADES", "Everyone hits 10% harder", s.up_atk]], "potions": [["buy_potion", "HEALING POTION", "Restores half your health (carry 6)", s.potions], ["buy_hp", "HEARTROOT TONIC", "Everyone gains 12% health", s.up_hp]], "shrine": [["buy_sp", "SHRINE BLESSING", "Special gauge fills 12% faster", s.up_sp]]}[shop]
	var y := 494.0 - items.size() * 96.0
	for it in items:
		var q := Rect2(W * 0.5 - 330, y, 660, 84)
		panel(q, Color(0.05, 0.07, 0.12, 0.96))
		text(q.position + Vector2(24, 36), it[1], 22, CREAM, -1)
		text(q.position + Vector2(24, 62), it[2], 16, Color(0.8, 0.84, 0.9), -1, false)
		text(q.position + Vector2(440, 50), ("LV %d" if it[0] != "buy_potion" else "HAVE %d") % int(it[3]), 16, SKY)
		button(Rect2(q.end - Vector2(166, 70), Vector2(150, 56)), str(cost(it[0])), it[0], true, s.coins >= cost(it[0]))
		y += 96.0
	var cw := text(Vector2(W * 0.5 + 330, 494.0 - items.size() * 96.0 - 16), str(int(s.coins)), 26, Color("ffe08a"), 1)
	diamond(Vector2(W * 0.5 + 312 - cw, 485.0 - items.size() * 96.0 - 16), 9, Color("ffc94a"), Color("fff2c0"))

func _win() -> void:
	draw_rect(Rect2(-50, -300, W + 100, 1400), Color(0.02, 0.04, 0.1, 0.62))
	text(Vector2(W * 0.5, 120), "VICTORY", 84, Color("ffe08a"), 0, true, 14)
	text(Vector2(W * 0.5, 158), game.stage.name, 24, CREAM)
	var r := Rect2(W * 0.5 - 330, 190, 660, 330)
	panel(r)
	var y := 240.0
	for l in [["TIME", _time(game.stage_t)], ["K.O. COUNT", str(game.total_kos)], ["COINS EARNED", str(game.reward)]]:
		text(Vector2(r.position.x + 40, y), l[0], 20, Color(0.75, 0.8, 0.88), -1)
		text(Vector2(r.end.x - 40, y), l[1], 28, CREAM, 1)
		y += 42.0
	var x := r.position.x + 40
	for h in game.heroes:
		face(h.key, Rect2(x, 374, 88, 88))
		draw_rect(Rect2(x, 374, 88, 88), h.d.col, false, 2.0)
		text(Vector2(x + 44, 486), "%d K.O." % h.kos, 16, CREAM)
		x += 150.0
	var next := ""
	for id in Stages.ORDER: if game.stage_id in String(Stages.STAGES[id].needs).split(" ") and id not in game.save.cleared and game.unlocked(id): next = id
	if next != "": text(Vector2(W * 0.5, 556), "%s IS NOW OPEN" % Stages.STAGES[next].name, 22, SKY)
	var v: bool = game.stage_id == "highmere"
	button(Rect2(W * 0.5 - 330, 580, 320, 74), "WORLD MAP", "tomap", not v)
	button(Rect2(W * 0.5 + 10, 580, 320, 74), "REST IN BRAMBLEHAVEN", "village", v)
