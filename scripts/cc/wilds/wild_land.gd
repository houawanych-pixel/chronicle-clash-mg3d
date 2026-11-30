extends Node3D
## The Wilds on New Terra (owner, Nov 29 2026: "Why can't we give Chronicle Clash the same map terrain as New Terra
## that's already built ... instead of the Minecraft blocks, it lays in that good terrain ... water, land, snow ...
## lay the villages on top ... clear up the land a little, make it dirt, and low grass ... dirt roads that lead into
## it"). Homelancer's New Terra (3 x 3 tiles of 5 km: ocean, coast, desert, mountains, the capital, forest, ice, the
## old foundries, canyon) baked into assets/newterra (tools/newterra/newterra_bake.gd): its ground every 8 m and its
## colours every 15 m, smoothed and given walking-scale detail here. Map metres: x east, z south, 0,0 the middle,
## the land runs -SIZE/2 .. SIZE/2 (walls at the edge).
##
## It loads in sections round you:
##   - near: CHUNK m squares at NEAR_STEP m, NEAR_RING each way, each with its own height-map collision (1 m);
##   - mid: MID_CHUNK m squares at MID_STEP m, MID_RING each way (out to ~1.3 km), cut out under the near ones;
##   - far: one light sheet of the whole land at FAR_STEP m, cut out under the mid ones.
## Sea and lakes: water wherever the ground is under SEA (the sea level), in 2 km pieces that have any.
## Villages: one in each land tile (Port Meridian, the capital, bigger), the ground levelled, dirt squares, short
## grass, and dirt roads between them (painted from a road map made at load).

const SIZE := 15000.0
const CHUNK := 64.0
const NEAR_STEP := 2.0
const NEAR_RING := 2
const MID_CHUNK := 512.0
const MID_STEP := 16.0
const MID_RING := 2
const FAR_STEP := 60.0
const SEA := 0.0
const SNOW_LINE := 1150.0     # m: peaks above this are white (the ice tile is white all over)
const DATA := "res://assets/newterra/"

var noise_detail := FastNoiseLite.new()
var noise_mid := FastNoiseLite.new()
var hd := PackedFloat32Array()    # the baked heights
var hn := 0                       # points a side
var hstep := 8.0
var cimg: Image                   # the baked colours
var cstep := 15.0
var meta := {}
var chunks := {}                  # near: Vector2i -> {"mesh", "body"}
var mids := {}                    # mid: Vector2i -> MeshInstance3D
var far: MeshInstance3D
var water: Node3D
var ground_mat: ShaderMaterial
var mid_mat: ShaderMaterial
var far_mat: ShaderMaterial
var focus: Node3D
var built := 0                    # (tests)

func _ready() -> void:
	noise_detail.seed = 19
	noise_detail.frequency = 0.03
	noise_detail.fractal_octaves = 2
	noise_mid.seed = 23
	noise_mid.frequency = 0.004
	noise_mid.fractal_octaves = 3
	_load_data()
	_pick_towns()
	_make_roads()
	ground_mat = make_material()
	mid_mat = make_material()
	far_mat = make_material()
	_build_far()
	_build_water()
	_build_walls()

func _load_data() -> void:
	var f := FileAccess.open(DATA + "nt.json", FileAccess.READ)
	meta = JSON.parse_string(f.get_as_text())
	hn = int(meta.n)
	hstep = float(meta.step)
	cstep = float(meta.cstep)
	var him: Image = load(DATA + "nt_height.res")
	hd = him.get_data().to_float32_array()
	cimg = (load(DATA + "nt_color.png") as Texture2D).get_image()
	if cimg.is_compressed(): cimg.decompress()

## New Terra's own ground (baked), smooth between the 8 m points.
func _base(x: float, z: float) -> float:
	var u := clampf((x + SIZE * 0.5) / hstep, 0.0, hn - 1.001)
	var v := clampf((z + SIZE * 0.5) / hstep, 0.0, hn - 1.001)
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	var k := j * hn + i
	return lerpf(lerpf(hd[k], hd[k + 1], fu), lerpf(hd[k + hn], hd[k + hn + 1], fu), fv)

## The colour New Terra paints here (its biomes).
func colour_at(x: float, z: float) -> Color:
	var n := cimg.get_width()
	var i := clampi(int((x + SIZE * 0.5) / cstep), 0, n - 1)
	var j := clampi(int((z + SIZE * 0.5) / cstep), 0, n - 1)
	return cimg.get_pixel(i, j)

## The wild ground: New Terra's, with walking-scale bumps (none under the sea).
func _raw(x: float, z: float) -> float:
	var h := _base(x, z)
	var amt := clampf((h - SEA) / 6.0, 0.0, 1.0)
	return h + (noise_mid.get_noise_2d(x, z) * 3.0 + noise_detail.get_noise_2d(x, z) * 1.2) * amt

# ---------------------------------------------------------------- villages

## One village a land tile, on the widest gentle dry ground near the tile's middle (the capital where New Terra has
## it). Medieval names: no sci-fi. [tile, name, big]
const VILLAGES := [[1, "Saltmarsh", false], [2, "Dust Flats", false], [3, "Ridgeback Keep", false], [4, "Port Meridian", true],
	[5, "Elderwood", false], [6, "Frosthold", false], [7, "Ironmoor", false], [8, "Redrock", false]]
const TOWN_R := 38.0
const TOWN_EASE := 62.0
const BIG_R := 60.0
const BIG_EASE := 92.0
const TOWN_ROAD := 3.2
var towns: Array = []

func _tile_centre(t: int) -> Vector2:
	return Vector2((t % 3) * 5000.0 - 5000.0, (t / 3) * 5000.0 - 5000.0)

func _pick_towns() -> void:
	towns.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1187
	for vdef in VILLAGES:
		var t := int(vdef[0])
		var big := bool(vdef[2])
		var c := _tile_centre(t)
		for pl in meta.get("places", []):
			if str(pl.id) == "port_meridian" and big: c = Vector2(float(pl.x), float(pl.z))
		var best := Vector2.INF
		var bs := INF
		for k in 140:
			var p := c + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * (500.0 if big else 1700.0)
			if k == 0: p = c
			var h0 := _raw(p.x, p.y)
			if h0 < SEA + 4.0: continue
			var lo := h0
			var hi := h0
			for a in 12:
				for rr in [25.0, 50.0, 75.0]:
					var hh := _raw(p.x + cos(TAU * a / 12.0) * rr, p.y + sin(TAU * a / 12.0) * rr)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
					if hh < SEA + 1.5: hi = INF
			var score := (hi - lo) + p.distance_to(c) * 0.004
			if score < bs:
				bs = score
				best = p
		if best == Vector2.INF: continue
		var lv := 0.0
		for k in 12: lv += _raw(best.x + cos(TAU * k / 12.0) * 20.0, best.y + sin(TAU * k / 12.0) * 20.0)
		towns.append({"name": vdef[1], "pos": Vector3(best.x, lv / 12.0, best.y), "yaw": rng.randf() * TAU, "layout": towns.size() % 2,
			"big": big, "r": BIG_R if big else TOWN_R, "ease": BIG_EASE if big else TOWN_EASE, "tile": t, "kind": str(meta.tiles[t])})
	_pick_gates()

## Where you start: on the capital's road, looking at it.
func start_point() -> Dictionary:
	for t in towns:
		if bool(t.big):
			var d := Vector2(0, float(t.ease) + 6.0).rotated(float(t.yaw))
			var p := Vector3(t.pos.x + d.x, 0, t.pos.z + d.y)
			p.y = height(p.x, p.z)
			return {"pos": p, "look": t.pos}
	return {"pos": Vector3(0, height(0, 0), 0), "look": Vector3(0, 0, -10)}

## Dungeon gates: a crystal warp pad at the end of a village road, on a small levelled dais.
const GATES := [["Sky Citadel Gate", "citadel", "Port Meridian"]]
const GATE_R := 7.0
const GATE_EASE := 15.0
var gates: Array = []

func _pick_gates() -> void:
	gates.clear()
	for g in GATES:
		var t: Dictionary = {}
		for tw in towns: if str(tw.name) == str(g[2]): t = tw
		if t.is_empty(): continue
		var best := Vector3.INF
		var bs := INF
		for k in 4:
			for dist in [float(t.ease) + 35.0, float(t.ease) + 55.0, float(t.ease) + 80.0]:
				var d := Vector2(0, dist).rotated(float(t.yaw) + PI * 0.5 * k)
				var x := float(t.pos.x) + d.x
				var z := float(t.pos.z) + d.y
				var h0 := _raw(x, z)
				if h0 < SEA + 2.0: continue
				var lo := h0
				var hi := h0
				for a in 8:
					var hh := _raw(x + cos(TAU * a / 8.0) * 12.0, z + sin(TAU * a / 8.0) * 12.0)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
					if hh < SEA + 1.0: hi = INF
				if hi - lo < bs:
					bs = hi - lo
					best = Vector3(x, h0, z)
		if best != Vector3.INF:
			gates.append({"name": g[0], "stage": g[1], "pos": best, "town": t.name})

# ---------------------------------------------------------------- roads

## Dirt roads between the villages (a tree of the shortest links, plus the capital to its neighbours), each leaving a
## village along one of its own four roads and winding gently across the land; links that would cross the sea try a
## bend round it and are dropped if they still can't. Painted into a road map (ROAD_PX m a pixel) the ground, the
## grass, the trees and the map all read.
const ROAD_PX := 6.0
const ROAD_HALF := 2.6
var roads: Array = []         # PackedVector2Array per road
var road_img: Image
var road_tex: ImageTexture

func _make_roads() -> void:
	roads.clear()
	var n := towns.size()
	var links: Array = []
	var inside := [0]
	while inside.size() < n:   # Prim: the shortest link out of the joined villages each time
		var bd := INF
		var bl := []
		for a in inside:
			for b in n:
				if b in inside: continue
				var d := Vector2(towns[a].pos.x, towns[a].pos.z).distance_to(Vector2(towns[b].pos.x, towns[b].pos.z))
				if d < bd:
					bd = d
					bl = [a, b]
		if bl.is_empty(): break
		links.append(bl)
		inside.append(bl[1])
	for i in n:   # the capital to everyone within 6 km
		if not bool(towns[i].big): continue
		for b in n:
			if b == i: continue
			if Vector2(towns[i].pos.x, towns[i].pos.z).distance_to(Vector2(towns[b].pos.x, towns[b].pos.z)) < 6000.0:
				var dup := false
				for l in links: if (l[0] == i and l[1] == b) or (l[0] == b and l[1] == i): dup = true
				if not dup: links.append([i, b])
	for l in links:
		var r := _route(towns[l[0]], towns[l[1]])
		if not r.is_empty(): roads.append(r)
	# gates: a road on to each
	for g in gates:
		for t in towns:
			if str(t.name) == str(g.town):
				var a := _road_end(t, Vector2(g.pos.x, g.pos.z))
				roads.append(PackedVector2Array([a, Vector2(g.pos.x, g.pos.z)]))
	_paint_roads()

## Where a road leaves a village toward `to`: the end of the village road that points most that way.
func _road_end(t: Dictionary, to: Vector2) -> Vector2:
	var c := Vector2(t.pos.x, t.pos.z)
	var best := c
	var bd := -INF
	for k in 4:
		var d := Vector2(0, 1).rotated(float(t.yaw) + PI * 0.5 * k)
		var dd := d.dot((to - c).normalized())
		if dd > bd:
			bd = dd
			best = c + d * (float(t.ease) - 4.0)
	return best

## A road from village to village: the cheapest way over a 50 m grid (water can't be crossed, steep ground costs
## more, so roads keep to valleys and passes), then smoothed into gentle curves.
const ROAD_GRID := 50.0
var _astar: AStarGrid2D
func _road_grid() -> AStarGrid2D:
	if _astar != null: return _astar
	var n := int(SIZE / ROAD_GRID)
	_astar = AStarGrid2D.new()
	_astar.region = Rect2i(0, 0, n, n)
	_astar.cell_size = Vector2.ONE
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.update()
	for j in n:
		for i in n:
			var x := -SIZE * 0.5 + (i + 0.5) * ROAD_GRID
			var z := -SIZE * 0.5 + (j + 0.5) * ROAD_GRID
			var h := _base(x, z)
			if h < SEA + 2.0:
				_astar.set_point_solid(Vector2i(i, j), true)
				continue
			var sl := maxf(absf(_base(x + ROAD_GRID, z) - _base(x - ROAD_GRID, z)), absf(_base(x, z + ROAD_GRID) - _base(x, z - ROAD_GRID))) / (2.0 * ROAD_GRID)
			_astar.set_point_weight_scale(Vector2i(i, j), 1.0 + sl * sl * 60.0 + (6.0 if sl > 0.6 else 0.0))
	return _astar

func _cell(p: Vector2) -> Vector2i:
	var n := int(SIZE / ROAD_GRID)
	return Vector2i(clampi(int((p.x + SIZE * 0.5) / ROAD_GRID), 0, n - 1), clampi(int((p.y + SIZE * 0.5) / ROAD_GRID), 0, n - 1))

func _route(ta: Dictionary, tb: Dictionary) -> PackedVector2Array:
	var a := _road_end(ta, Vector2(tb.pos.x, tb.pos.z))
	var b := _road_end(tb, Vector2(ta.pos.x, ta.pos.z))
	var g := _road_grid()
	var ca := _cell(a)
	var cb := _cell(b)
	if g.is_point_solid(ca) or g.is_point_solid(cb): return PackedVector2Array()
	var path := g.get_id_path(ca, cb)
	if path.is_empty(): return PackedVector2Array()
	var pts := PackedVector2Array([a])
	for k in range(1, path.size() - 1, 2):
		var c: Vector2i = path[k]
		pts.append(Vector2(-SIZE * 0.5 + (c.x + 0.5) * ROAD_GRID, -SIZE * 0.5 + (c.y + 0.5) * ROAD_GRID))
	pts.append(b)
	for it in 3:   # Chaikin: corners cut into curves (the ends stay)
		var sm := PackedVector2Array([pts[0]])
		for k in pts.size() - 1:
			sm.append(pts[k].lerp(pts[k + 1], 0.25))
			sm.append(pts[k].lerp(pts[k + 1], 0.75))
		sm.append(pts[pts.size() - 1])
		pts = sm
	return pts

func _paint_roads() -> void:
	var n := int(SIZE / ROAD_PX)
	road_img = Image.create(n, n, false, Image.FORMAT_L8)
	for r: PackedVector2Array in roads:
		for k in r.size() - 1:
			var p0 := r[k]
			var p1 := r[k + 1]
			var steps := maxi(1, int(p0.distance_to(p1) / 2.0))
			for s in steps + 1:
				var p := p0.lerp(p1, float(s) / steps)
				var u := (p.x + SIZE * 0.5) / ROAD_PX
				var v := (p.y + SIZE * 0.5) / ROAD_PX
				var rad := ROAD_HALF / ROAD_PX + 1.0
				for jj in range(int(v - rad), int(v + rad) + 1):
					for ii in range(int(u - rad), int(u + rad) + 1):
						if ii < 0 or jj < 0 or ii >= n or jj >= n: continue
						var dd := Vector2(ii + 0.5 - u, jj + 0.5 - v).length() * ROAD_PX
						var val := 1.0 - smoothstep(ROAD_HALF - 1.5, ROAD_HALF + 2.5, dd)
						if val > road_img.get_pixel(ii, jj).r: road_img.set_pixel(ii, jj, Color(val, val, val))
	road_tex = ImageTexture.create_from_image(road_img)

## 0 .. 1: on a road between villages.
func road_at(x: float, z: float) -> float:
	if road_img == null: return 0.0
	var n := road_img.get_width()
	var u := (x + SIZE * 0.5) / ROAD_PX - 0.5
	var v := (z + SIZE * 0.5) / ROAD_PX - 0.5
	var i := clampi(int(u), 0, n - 2)
	var j := clampi(int(v), 0, n - 2)
	var fu := clampf(u - i, 0.0, 1.0)
	var fv := clampf(v - j, 0.0, 1.0)
	return lerpf(lerpf(road_img.get_pixel(i, j).r, road_img.get_pixel(i + 1, j).r, fu), lerpf(road_img.get_pixel(i, j + 1).r, road_img.get_pixel(i + 1, j + 1).r, fu), fv)

## 0 out of town .. 1 on a village square or the roads in and out (no grass or trees there; painted dirt).
func town_clear(x: float, z: float) -> float:
	var c := road_at(x, z)
	for t in towns:
		var d := Vector2(x - t.pos.x, z - t.pos.z)
		var dl := d.length()
		if dl > float(t.ease): continue
		var sq := 14.0 if bool(t.big) else 10.5
		c = maxf(c, 1.0 - smoothstep(sq - 1.5, sq + 1.5, dl))
		var ax := d.rotated(-float(t.yaw))
		var road := 1.0 - smoothstep(TOWN_ROAD - 1.0, TOWN_ROAD + 0.8, minf(absf(ax.x), absf(ax.y)))
		c = maxf(c, road * (1.0 - smoothstep(float(t.r), float(t.ease), dl)))
	return c

## Inside a village (or a gate's dais), give or take `pad` m.
func in_town(x: float, z: float, pad := 0.0) -> bool:
	for t in towns:
		if Vector2(x - t.pos.x, z - t.pos.z).length() < float(t.r) + pad: return true
	for g in gates:
		if Vector2(x - g.pos.x, z - g.pos.z).length() < GATE_R + pad: return true
	return false

## Grass height here: short (kept) in the villages, full in the wild.
func grass_scale(x: float, z: float) -> float:
	for t in towns:
		var dl := Vector2(x - t.pos.x, z - t.pos.z).length()
		if dl < float(t.ease) + 20.0: return lerpf(0.4, 1.0, smoothstep(float(t.r), float(t.ease) + 20.0, dl))
	return 1.0

## The ground's height at a point (m): the wild ground, levelled round the villages and the gates.
func height(x: float, z: float) -> float:
	var h := _raw(x, z)
	for t in towns:
		var d := Vector2(x - t.pos.x, z - t.pos.z).length()
		if d < float(t.ease): h = lerpf(h, float(t.pos.y), 1.0 - smoothstep(float(t.r), float(t.ease), d))
	for g in gates:
		var d := Vector2(x - g.pos.x, z - g.pos.z).length()
		if d < GATE_EASE: h = lerpf(h, float(g.pos.y), 1.0 - smoothstep(GATE_R, GATE_EASE, d))
	return h

func is_water(x: float, z: float) -> bool: return height(x, z) < SEA + 0.3
func slope(x: float, z: float) -> float:
	var h := height(x, z)
	return maxf(absf(height(x + 1.5, z) - h), absf(height(x, z + 1.5) - h)) / 1.5

## How green the ground is (0 sand / rock / snow / water / dirt .. 1 meadow): grass, flowers and trees use it. From
## New Terra's own colours: green land is green; the desert, the ice and the canyon are not.
func green(x: float, z: float) -> float:
	var h := height(x, z)
	if h < SEA + 0.6: return 0.0
	var c := colour_at(x, z)
	var g := clampf((c.g - maxf(c.r, c.b)) * 7.0 + 0.15, 0.0, 1.0)
	return g * (1.0 - smoothstep(0.55, 1.0, slope(x, z))) * (1.0 - smoothstep(SNOW_LINE - 150.0, SNOW_LINE, h)) * (1.0 - town_clear(x, z))

## How much of a forest it is here (New Terra's dark woods): trees thicken there.
func forest(x: float, z: float) -> float:
	var c := colour_at(x, z)
	return clampf((0.42 - (c.r + c.g + c.b) / 3.0) * 4.0, 0.0, 1.0) * clampf((c.g - c.r) * 6.0, 0.0, 1.0)

# ---------------------------------------------------------------- the map and the radar

var _map_tex: ImageTexture
## The whole land as a picture (row 0 = north): New Terra's colours with hill shading, the sea, the roads.
func map_texture(n := 750) -> ImageTexture:
	if _map_tex != null: return _map_tex
	var im := Image.create(n, n, false, Image.FORMAT_RGB8)
	var step := SIZE / n
	var light := Vector3(-0.6, 1.0, -0.5).normalized()
	for j in n:
		for i in n:
			var x := -SIZE * 0.5 + (i + 0.5) * step
			var z := -SIZE * 0.5 + (j + 0.5) * step
			im.set_pixel(i, j, _paint_px(x, z, step, light))
	_map_tex = ImageTexture.create_from_image(im)
	return _map_tex

func _paint_px(x: float, z: float, step: float, light: Vector3) -> Color:
	var h := _base(x, z)
	if h < SEA:
		return Color(0.3, 0.68, 0.74).lerp(Color(0.05, 0.22, 0.4), clampf((SEA - h) / 40.0, 0.0, 1.0))
	var hx := _base(x + step, z) - _base(x - step, z)
	var hz := _base(x, z + step) - _base(x, z - step)
	var nrm := Vector3(-hx, 2.0 * step, -hz).normalized()
	var c := colour_at(x, z)
	c = c.lerp(Color(0.93, 0.95, 0.98), smoothstep(SNOW_LINE - 60.0, SNOW_LINE + 40.0, h))
	c = c.lerp(Color(0.8, 0.74, 0.56), 1.0 - smoothstep(0.5, 4.0, h))
	c = c.lerp(Color(0.62, 0.5, 0.33), road_at(x, z))
	return c * (0.6 + 0.55 * clampf(nrm.dot(light), 0.0, 1.0))

## The radar's close-up picture: RADAR_N px over RADAR_W m round `at`, made again when you have moved a good way.
const RADAR_N := 96
const RADAR_W := 640.0
var _radar_tex: ImageTexture
var radar_at := Vector2.INF
func radar_texture(at: Vector3) -> ImageTexture:
	var c := Vector2(at.x, at.z)
	if _radar_tex != null and c.distance_to(radar_at) < RADAR_W * 0.2: return _radar_tex
	radar_at = Vector2(snappedf(c.x, 8.0), snappedf(c.y, 8.0))
	var im := Image.create(RADAR_N, RADAR_N, false, Image.FORMAT_RGB8)
	var step := RADAR_W / RADAR_N
	var light := Vector3(-0.6, 1.0, -0.5).normalized()
	for j in RADAR_N:
		for i in RADAR_N:
			var x := radar_at.x - RADAR_W * 0.5 + (i + 0.5) * step
			var z := radar_at.y - RADAR_W * 0.5 + (j + 0.5) * step
			var col := _paint_px(x, z, step, light)
			col = col.lerp(Color(0.62, 0.5, 0.33), town_clear(x, z) * 0.9)
			im.set_pixel(i, j, col)
	if _radar_tex == null: _radar_tex = ImageTexture.create_from_image(im)
	else: _radar_tex.update(im)
	return _radar_tex

# ---------------------------------------------------------------- streaming

func set_focus(n: Node3D) -> void:
	focus = n

func _process(_dt: float) -> void:
	if focus == null or not is_instance_valid(focus): return
	var p := focus.global_position
	var half := SIZE * 0.5
	# near
	var c0 := Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))
	var want := {}
	for dz in range(-NEAR_RING, NEAR_RING + 1):
		for dx in range(-NEAR_RING, NEAR_RING + 1):
			var k := c0 + Vector2i(dx, dz)
			if absf((k.x + 0.5) * CHUNK) > half or absf((k.y + 0.5) * CHUNK) > half: continue
			want[k] = true
	for k in chunks.keys():
		if not want.has(k):
			for nd in chunks[k].values(): if is_instance_valid(nd): (nd as Node).queue_free()
			chunks.erase(k)
	var q: Array = want.keys().filter(func(k): return not chunks.has(k))
	q.sort_custom(func(a, b): return Vector2(a - c0).length_squared() < Vector2(b - c0).length_squared())
	var made := 0
	for k in q:
		if made >= (3 if chunks.size() < 9 else 1): break
		chunks[k] = _build_chunk(k)
		made += 1
	var all_in := true
	for k in want: if not chunks.has(k): all_in = false
	var lo := c0 - Vector2i(NEAR_RING, NEAR_RING)
	var hi := c0 + Vector2i(NEAR_RING + 1, NEAR_RING + 1)
	mid_mat.set_shader_parameter("hole", Vector4(lo.x * CHUNK, lo.y * CHUNK, hi.x * CHUNK, hi.y * CHUNK) if all_in else Vector4.ZERO)
	# mid
	var m0 := Vector2i(floori(p.x / MID_CHUNK), floori(p.z / MID_CHUNK))
	var mw := {}
	for dz in range(-MID_RING, MID_RING + 1):
		for dx in range(-MID_RING, MID_RING + 1):
			var k := m0 + Vector2i(dx, dz)
			if absf((k.x + 0.5) * MID_CHUNK) > half or absf((k.y + 0.5) * MID_CHUNK) > half: continue
			mw[k] = true
	for k in mids.keys():
		if not mw.has(k):
			if is_instance_valid(mids[k]): (mids[k] as Node).queue_free()
			mids.erase(k)
	var mq: Array = mw.keys().filter(func(k): return not mids.has(k))
	mq.sort_custom(func(a, b): return Vector2(a - m0).length_squared() < Vector2(b - m0).length_squared())
	if made == 0 and not mq.is_empty(): mids[mq[0]] = _build_mid(mq[0])
	var mall := true
	for k in mw: if not mids.has(k): mall = false
	var mlo := m0 - Vector2i(MID_RING, MID_RING)
	var mhi := m0 + Vector2i(MID_RING + 1, MID_RING + 1)
	far_mat.set_shader_parameter("hole", Vector4(mlo.x * MID_CHUNK, mlo.y * MID_CHUNK, mhi.x * MID_CHUNK, mhi.y * MID_CHUNK) if mall else Vector4.ZERO)

## Everything round you is built (tests and the start wait for this).
func ready_round(p: Vector3) -> bool:
	var c0 := Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var k := c0 + Vector2i(dx, dz)
			if absf((k.x + 0.5) * CHUNK) > SIZE * 0.5 or absf((k.y + 0.5) * CHUNK) > SIZE * 0.5: continue
			if not chunks.has(k): return false
	return true

func _build_chunk(k: Vector2i) -> Dictionary:
	var x0 := k.x * CHUNK
	var z0 := k.y * CHUNK
	var n1 := int(CHUNK) + 1
	var hs := PackedFloat32Array()
	hs.resize(n1 * n1)
	for j in n1:
		for i in n1:
			hs[j * n1 + i] = height(x0 + i, z0 + j)
	var body := StaticBody3D.new()
	body.name = "Ground_%d_%d" % [k.x, k.y]
	body.set_meta("surface", "grass")
	body.add_to_group("cc_climbable")
	var cs := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = n1
	hm.map_depth = n1
	hm.map_data = hs
	cs.shape = hm
	body.add_child(cs)
	add_child(body)
	body.position = Vector3(x0 + CHUNK * 0.5, 0.0, z0 + CHUNK * 0.5)
	var mi := MeshInstance3D.new()
	mi.name = "GroundMesh_%d_%d" % [k.x, k.y]
	var s := int(NEAR_STEP)
	var n := int(CHUNK / NEAR_STEP)
	mi.mesh = _sheet(n, NEAR_STEP, func(i: int, j: int) -> float: return hs[(j * s) * n1 + i * s])
	mi.material_override = ground_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = Vector3(x0, 0.0, z0)
	built += 1
	return {"mesh": mi, "body": body}

func _build_mid(k: Vector2i) -> MeshInstance3D:
	var x0 := k.x * MID_CHUNK
	var z0 := k.y * MID_CHUNK
	var mi := MeshInstance3D.new()
	mi.name = "MidGround_%d_%d" % [k.x, k.y]
	mi.mesh = _sheet(int(MID_CHUNK / MID_STEP), MID_STEP, func(i: int, j: int) -> float: return height(x0 + i * MID_STEP, z0 + j * MID_STEP) - 0.15)
	mi.material_override = mid_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = Vector3(x0, 0.0, z0)
	return mi

func _build_far() -> void:
	var n := int(SIZE / FAR_STEP)
	var h0 := -SIZE * 0.5
	far = MeshInstance3D.new()
	far.name = "FarGround"
	far.mesh = _sheet(n, FAR_STEP, func(i: int, j: int) -> float: return height(h0 + i * FAR_STEP, h0 + j * FAR_STEP) - 0.6)
	far.material_override = far_mat
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far.custom_aabb = AABB(Vector3(0, -800, 0), Vector3(SIZE, 2600, SIZE))
	add_child(far)
	far.position = Vector3(h0, 0.0, h0)

## The edge of the land: walls you can't pass (the map ends there).
func _build_walls() -> void:
	var body := StaticBody3D.new()
	body.name = "EdgeWalls"
	for k in 4:
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(SIZE + 40.0, 6000.0, 20.0) if k < 2 else Vector3(20.0, 6000.0, SIZE + 40.0)
		cs.shape = b
		cs.position = [Vector3(0, 0, -SIZE * 0.5 - 10.0), Vector3(0, 0, SIZE * 0.5 + 10.0), Vector3(-SIZE * 0.5 - 10.0, 0, 0), Vector3(SIZE * 0.5 + 10.0, 0, 0)][k]
		body.add_child(cs)
	add_child(body)

## A grid of (n+1)^2 points `step` apart from its corner, heights from h(i, j), with smooth normals.
func _sheet(n: int, step: float, h: Callable) -> ArrayMesh:
	var w := n + 1
	var hs := PackedFloat32Array()
	hs.resize(w * w)
	for j in w:
		for i in w:
			hs[j * w + i] = h.call(i, j)
	var verts := PackedVector3Array()
	var nrm := PackedVector3Array()
	verts.resize(w * w)
	nrm.resize(w * w)
	for j in w:
		for i in w:
			var k := j * w + i
			verts[k] = Vector3(i * step, hs[k], j * step)
			var hl := hs[j * w + maxi(i - 1, 0)]
			var hr := hs[j * w + mini(i + 1, n)]
			var hu := hs[maxi(j - 1, 0) * w + i]
			var hd := hs[mini(j + 1, n) * w + i]
			nrm[k] = Vector3(hl - hr, 2.0 * step, hu - hd).normalized()
	var idx := PackedInt32Array()
	for j in n:
		for i in n:
			var a := j * w + i
			idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])   # (clockwise seen from above: Godot's front)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

# ---------------------------------------------------------------- the painted ground

const GROUND_SHADER := """shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
uniform sampler2DArray layers : source_color, filter_linear_mipmap, repeat_enable;   // grass, forest floor, dirt, rock
uniform sampler2D cmap : source_color, filter_linear;   // New Terra's colours over the whole land
uniform sampler2D roads : filter_linear;                // the dirt roads between the villages
uniform float size = 15000.0;
uniform vec3 grass_avg = vec3(0.36, 0.36, 0.063);
uniform float snow_line = 1150.0;
uniform vec4 hole = vec4(0.0);   // x0 z0 x1 z1: not drawn there (the finer sections are)
uniform vec4 towns[8];           // x, z, yaw, radius (0 = none): the square and the roads in are dirt
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	if (hole.z > hole.x && wpos.x > hole.x && wpos.x < hole.z && wpos.z > hole.y && wpos.z < hole.w) discard;
	float slope = clamp((1.0 - wnrm.y) * 2.2, 0.0, 1.0);
	vec2 gu = wpos.xz / 11.0;
	vec2 muv = (wpos.xz + size * 0.5) / size;
	vec3 base = texture(cmap, muv).rgb;
	float pa = sin(wpos.x * 0.004 + sin(wpos.z * 0.003) * 2.0) * 0.5 + 0.5;
	vec3 meadow = base * (0.92 + 0.16 * pa);
	float greenish = clamp((base.g - max(base.r, base.b)) * 7.0 + 0.15, 0.0, 1.0);
	float near_g = clamp(1.0 - length(VERTEX) / 900.0, 0.0, 1.0);
	vec3 tg = mix(texture(layers, vec3(gu, 0.0)).rgb, texture(layers, vec3(gu * 0.19 + 0.31, 0.0)).rgb, 0.4) / grass_avg;
	vec3 tf = mix(texture(layers, vec3(gu * 0.8, 1.0)).rgb, texture(layers, vec3(gu * 0.17 + 0.57, 1.0)).rgb, 0.35);
	vec3 td = mix(texture(layers, vec3(gu * 0.9, 2.0)).rgb, texture(layers, vec3(gu * 0.21 + 0.13, 2.0)).rgb, 0.35);
	vec2 ru = vec2(wpos.x + wpos.z, wpos.y * 1.3) / 16.0;
	vec3 tr = mix(texture(layers, vec3(ru, 3.0)).rgb, texture(layers, vec3(wpos.xz / 16.0, 3.0)).rgb, 1.0 - slope);
	float lum_g = dot(tg, vec3(0.33));
	vec3 grass = meadow * mix(vec3(1.0), mix(vec3(lum_g), tg, greenish), 0.7 * near_g);
	float fpatch = smoothstep(0.55, 0.8, sin(wpos.x * 0.006 + 1.7) * sin(wpos.z * 0.0052 - 0.6) * 0.5 + 0.5 + 0.25 * sin(wpos.x * 0.021 + wpos.z * 0.017));
	float dpatch = smoothstep(0.62, 0.86, sin(wpos.x * 0.009 - 0.4) * sin(wpos.z * 0.0077 + 1.2) * 0.5 + 0.5 + 0.2 * sin(wpos.x * 0.033 - wpos.z * 0.027)) + smoothstep(0.55, 0.75, slope) * 0.45;
	vec3 col = mix(grass, tf * 0.85, fpatch * 0.45 * greenish);
	col = mix(col, td * (base / max(dot(base, vec3(0.33)), 0.05)) * 0.55 + td * 0.45, clamp(dpatch, 0.0, 1.0) * 0.6 * greenish);
	vec3 path = mix(td * vec3(1.05, 1.0, 0.9), tf * 0.9, 0.25 + 0.2 * sin(wpos.x * 1.3 + wpos.z * 0.8));
	float wob = sin(wpos.x * 0.7) * 0.3 + sin(wpos.z * 0.9) * 0.3;
	float dirt = smoothstep(0.25, 0.75, texture(roads, muv).r + wob * 0.15);
	for (int i = 0; i < 8; i++) {
		if (towns[i].w < 1.0) continue;
		vec2 d = wpos.xz - towns[i].xy;
		float dl = length(d);
		float ease = towns[i].w * 1.6;
		if (dl > ease) continue;
		float cy = cos(towns[i].z), sy = sin(towns[i].z);
		vec2 ax = vec2(d.x * cy + d.y * sy, -d.x * sy + d.y * cy);
		float road = (1.0 - smoothstep(2.2 + wob, 4.0 + wob, min(abs(ax.x), abs(ax.y)))) * (1.0 - smoothstep(towns[i].w, ease, dl));
		float sqr = towns[i].w > 45.0 ? 14.0 : 10.5;
		float sq = 1.0 - smoothstep(sqr - 1.5 + wob, sqr + 2.0 + wob, dl);
		dirt = max(dirt, max(road, sq));
	}
	col = mix(col, path, dirt * 0.92);
	col = mix(col, tr * vec3(0.92, 0.88, 0.8), smoothstep(0.72, 0.97, slope));
	// wet sand and pebbles at the lake shores, snow on the peaks (not on the steepest faces)
	col = mix(col, td * vec3(0.8, 0.78, 0.72), 1.0 - smoothstep(0.2, 2.2, wpos.y));
	float snow = smoothstep(snow_line - 60.0, snow_line + 30.0, wpos.y + sin(wpos.x * 0.05) * 12.0) * (1.0 - smoothstep(0.8, 0.98, slope));
	// (the sky light washed the meadows pale teal: a little richer and warmer, not on snow)
	vec3 rich = mix(vec3(dot(col, vec3(0.333))), col, 1.35) * vec3(1.04, 1.0, 0.86);
	col = mix(rich, col, snow);
	col = mix(col, vec3(0.93, 0.95, 0.98), snow);
	ALBEDO = col;
	ROUGHNESS = 0.95;
}
"""
static var _layers: Texture2DArray
static func ground_layers() -> Texture2DArray:
	if _layers != null: return _layers
	var imgs: Array[Image] = []
	for k in ["grass", "forest", "dirt", "rock"]:
		var tp := "res://assets/nature/ground/%s.jpg" % k
		if not ResourceLoader.exists(tp): return null
		var im: Image = (load(tp) as Texture2D).get_image()
		if im.is_compressed(): im.decompress()
		im.clear_mipmaps()
		im.convert(Image.FORMAT_RGBA8)
		if im.get_width() != 512 or im.get_height() != 512: im.resize(512, 512)
		im.generate_mipmaps()
		imgs.append(im)
	_layers = Texture2DArray.new()
	_layers.create_from_images(imgs)
	return _layers

static var _ground_shader: Shader
func make_material() -> ShaderMaterial:
	if _ground_shader == null:
		_ground_shader = Shader.new()
		_ground_shader.code = GROUND_SHADER
	var m := ShaderMaterial.new()
	m.shader = _ground_shader
	var gl := ground_layers()
	if gl != null: m.set_shader_parameter("layers", gl)
	m.set_shader_parameter("snow_line", SNOW_LINE)
	m.set_shader_parameter("size", SIZE)
	m.set_shader_parameter("cmap", load(DATA + "nt_color.png"))
	if road_tex != null: m.set_shader_parameter("roads", road_tex)
	var tv: Array = []
	for i in 8:
		if i < towns.size(): tv.append(Vector4(towns[i].pos.x, towns[i].pos.z, float(towns[i].yaw), float(towns[i].r)))
		else: tv.append(Vector4.ZERO)
	m.set_shader_parameter("towns", tv)
	return m

# ---------------------------------------------------------------- the lakes

const WATER_SHADER := """shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded;   // (unlit: lit see-through water took a pass per campfire light in the
                                                 // phone browser and nothing else drew; its shine is made here)
uniform vec3 deep_col : source_color = vec3(0.04, 0.27, 0.36);
uniform vec3 shallow_col : source_color = vec3(0.28, 0.78, 0.72);
uniform vec3 sky_col : source_color = vec3(0.7, 0.8, 0.9);
varying float depth;
varying vec3 wpos;
float waves(vec2 p, float t) {
	return sin(dot(p, vec2(0.96, 0.29)) * 0.021 + t * 1.1) * 0.5 + sin(dot(p, vec2(-0.37, 0.93)) * 0.034 + t * 1.5) * 0.3
		+ sin(dot(p, vec2(0.66, -0.75)) * 0.061 + t * 2.2) * 0.15;
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	depth = COLOR.r * 64.0;
	VERTEX.y += waves(wpos.xz, TIME) * 0.35 * clamp(depth / 3.0, 0.1, 1.0);
}
void fragment() {
	if (depth < 0.02) discard;
	float t = TIME;
	vec2 p = wpos.xz;
	float e = 1.5;
	float hx = waves(p + vec2(e, 0.0), t) - waves(p - vec2(e, 0.0), t);
	float hz = waves(p + vec2(0.0, e), t) - waves(p - vec2(0.0, e), t);
	float r1 = sin(p.x * 0.37 + p.y * 0.21 + t * 4.0) + sin(p.x * -0.29 + p.y * 0.41 + t * 3.3);
	vec3 n = normalize(vec3(-hx * 0.25 - r1 * 0.03, 2.0 * e, -hz * 0.25 - r1 * 0.03));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float sh = 1.0 - smoothstep(0.0, 5.0, depth);
	vec3 col = mix(deep_col, shallow_col, sh * sh);
	float fres = pow(1.0 - clamp(dot(NORMAL, normalize(-VERTEX)), 0.0, 1.0), 4.0);
	col = mix(col, sky_col, fres * 0.7);
	float fb = 1.0 - smoothstep(0.0, 0.6, depth + sin(t * 1.3 + p.x * 0.05 + p.y * 0.04) * 0.2);
	vec3 sun_v = normalize((VIEW_MATRIX * vec4(0.45, 0.64, 0.62, 0.0)).xyz);
	float glint = pow(clamp(dot(reflect(normalize(VERTEX), NORMAL), sun_v), 0.0, 1.0), 60.0);
	ALBEDO = mix(col, vec3(0.95, 0.97, 1.0), fb * 0.8) * 0.85 + vec3(1.0, 0.95, 0.85) * glint * 0.8;
	ALPHA = clamp(mix(0.7, 0.95, clamp(depth / 5.0, 0.0, 1.0)) + fb * 0.2, 0.0, 1.0);
}
"""
## The sea and the lakes: water at SEA in 2 km pieces wherever any ground is under it (its depth in the mesh
## colour); also the swim / dive volume for Lance (group cc_water: contains(), surface_y()).
func _build_water() -> void:
	water = Node3D.new()
	water.name = "Lakes"
	water.set_script(load("res://scripts/cc/wilds/wild_water.gd"))
	water.set("land", self)
	add_child(water)
	var sh := Shader.new()
	sh.code = WATER_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	var WC := 2048.0   # (few big pieces: hundreds of small ones with the villages left the phone browser drawing nothing)
	var cn := int(ceil(SIZE / WC))
	var step := 32.0
	var n := int(WC / step)
	var w := n + 1
	for cj in cn:
		for ci in cn:
			var x0 := -SIZE * 0.5 + ci * WC
			var z0 := -SIZE * 0.5 + cj * WC
			if x0 >= SIZE * 0.5 or z0 >= SIZE * 0.5: continue
			var wet := false
			var verts := PackedVector3Array()
			var cols := PackedColorArray()
			verts.resize(w * w)
			cols.resize(w * w)
			for j in w:
				for i in w:
					var x := minf(x0 + i * step, SIZE * 0.5)
					var z := minf(z0 + j * step, SIZE * 0.5)
					var hh := _base(x, z)
					if hh < SEA: wet = true
					verts[j * w + i] = Vector3(x, SEA, z)
					cols[j * w + i] = Color(clampf((SEA - hh) / 64.0, 0.0, 1.0), 0, 0, 1)
			if not wet: continue
			var idx := PackedInt32Array()
			for j in n:
				for i in n:
					var a := j * w + i
					idx.append_array([a, a + w, a + 1, a + 1, a + w, a + w + 1])
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = verts
			arr[Mesh.ARRAY_COLOR] = cols
			arr[Mesh.ARRAY_INDEX] = idx
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var mi := MeshInstance3D.new()
			mi.name = "Water_%d_%d" % [ci, cj]
			mi.mesh = am
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			water.add_child(mi)
