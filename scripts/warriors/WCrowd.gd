extends Node3D
## The army: every foot soldier in ONE draw call. Positions and thinking here, real animation clips read from the baked
## textures by the shader (tools/warriors/bake_grunt.gd). Soldiers have no physics bodies; the land holds them.
enum {FREE, IDLE, CHASE, WIND, SWING, HIT, FLY, DIE, FROZEN, RISE}
const HP := 30.0
const RISE_T := 0.7
var game: Node3D
var cap := 150
var n_alive := 0
var pos := PackedVector3Array()
var vel := PackedVector3Array()
var yaw := PackedFloat32Array()
var st := PackedInt32Array()
var t := PackedFloat32Array()
var hp := PackedFloat32Array()
var flash := PackedFloat32Array()
var phase := PackedFloat32Array()
var size := PackedFloat32Array()
var area := PackedStringArray()
var foe := PackedInt32Array()       # which hero it is after
var ring := PackedFloat32Array()    # how far it stands off
var cool := PackedFloat32Array()
var buf := PackedFloat32Array()
var mm: MultiMesh
var blob: MultiMesh
var blob_buf := PackedFloat32Array()
var meta: Dictionary
var clips: Array                    # [start, n, len, loop] by clip index
var mat: ShaderMaterial
var waiting: Array = []             # [time left, area it fell in]: soldiers coming back somewhere else
var frame := 0
var swinging := 0
const C := {"idle": 0, "run": 1, "attack": 2, "hit": 3, "fly": 4, "die": 5}

func setup(g: Node3D, n: int, tint: Color) -> void:
	game = g
	cap = n
	meta = JSON.parse_string(FileAccess.get_file_as_string("res://assets/warriors/grunt.json"))
	for k in ["idle", "run", "attack", "hit", "fly", "die"]:
		var c: Dictionary = meta.clips[k]
		clips.append([int(c.start), int(c.n), float(c.len), bool(c.loop)])
	for a in [pos, vel]: a.resize(n)
	for a in [yaw, t, hp, flash, phase, size, ring, cool]: a.resize(n)
	st.resize(n)
	foe.resize(n)
	area.resize(n)
	buf.resize(n * 16)
	var pt := ImageTexture.create_from_image(load("res://assets/warriors/grunt_pos.res"))
	var nt := ImageTexture.create_from_image(load("res://assets/warriors/grunt_nor.res"))
	var sh := Shader.new()
	sh.code = SHADER
	mat = ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("pos_tex", pt)
	mat.set_shader_parameter("nor_tex", nt)
	mat.set_shader_parameter("vn", float(pt.get_width()))
	mat.set_shader_parameter("skin", load("res://assets/warriors/skins/%s.jpg" % game.Biomes.of(game.stage.biome).skin if game.Biomes.of(game.stage.biome).skin != "" else "res://assets/characters/knight_lite_Color_1b327262-dbe7-4be6-b59c-75714ce2f07f.jpg"))
	mat.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = load("res://assets/warriors/grunt.res")
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.custom_aabb = AABB(Vector3(-250, -50, -250), Vector3(500, 150, 500))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if game.phone else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mi)
	# soft round shadows under everyone (all there is on phones)
	blob = MultiMesh.new()
	blob.transform_format = MultiMesh.TRANSFORM_3D
	var q := PlaneMesh.new()
	q.size = Vector2(1.5, 1.5)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.albedo_texture = game.spark_texture()
	bm.albedo_color = Color(0, 0, 0, 0.55)
	q.material = bm
	blob.mesh = q
	blob.instance_count = n + 12      # and the fighters and captains
	blob_buf.resize((n + 12) * 12)
	var bi := MultiMeshInstance3D.new()
	bi.multimesh = blob
	bi.custom_aabb = mi.custom_aabb
	bi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bi)

func clear() -> void:
	for i in cap: st[i] = FREE
	waiting.clear()
	n_alive = 0

func spawn(p: Vector3, ar: String) -> int:
	for i in cap:
		if st[i] != FREE: continue
		pos[i] = game.land.ground(game.land.keep(p, p))
		vel[i] = Vector3.ZERO
		st[i] = RISE
		t[i] = 0.0
		hp[i] = HP * game.foe_hp
		phase[i] = randf()
		size[i] = randf_range(0.94, 1.08)
		yaw[i] = randf() * TAU
		area[i] = ar
		foe[i] = 0
		ring[i] = randf_range(1.9, 6.5)
		cool[i] = randf_range(1.0, 4.0)
		flash[i] = 0.0
		n_alive += 1
		return i
	return -1

## Fill an area with n soldiers in loose squads.
func fill(ar: String, n: int) -> void:
	var a: Dictionary = game.stage.areas[ar]
	var i := 0
	while i < n:
		var c: Vector2 = a.p + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * (float(a.r) * 0.72)
		for k in mini(randi_range(5, 9), n - i):
			var o := c + Vector2(k % 3 - 1, k / 3 - 1) * 1.7 + Vector2(randf(), randf()) * 0.6
			spawn(Vector3(o.x, 0, o.y), ar)
			i += 1

func count_in(ar: String) -> int:
	var n := 0
	for i in cap: if st[i] != FREE and st[i] != DIE and st[i] != FLY and area[i] == ar: n += 1
	return n

## make room for n newcomers: those standing idle farthest from you leave
func make_room(n: int) -> void:
	var free := 0
	var far: Array = []
	var me: Vector3 = game.hero.global_position
	for i in cap:
		if st[i] == FREE: free += 1
		elif st[i] <= CHASE and pos[i].distance_squared_to(me) > 1200.0: far.append([pos[i].distance_squared_to(me), i])
	far.sort_custom(func(a, b): return a[0] > b[0])
	for q in far.slice(0, maxi(0, n - free)):
		st[q[1]] = FREE
		n_alive -= 1

func set_state(i: int, s: int) -> void:
	st[i] = s
	t[i] = 0.0

func tick(full_dt: float) -> void:
	frame += 1
	var phone: bool = game.phone
	var me: Vector3 = game.hero.global_position
	var land: Node3D = game.land
	var hs: Array = game.heroes
	var hp_pos: Array = []
	for h in hs: hp_pos.append(h.global_position if h.alive() else Vector3(9999, 0, 9999))
	var cells := {}
	swinging = 0
	for i in cap: if st[i] == WIND or st[i] == SWING: swinging += 1
	for i in cap:
		var s := st[i]
		if s == FREE: continue
		var dt := full_dt
		if phone and s <= CHASE:      # those far off think every fourth frame
			if pos[i].distance_squared_to(me) > 676.0:
				if (frame + i) & 3: continue
				dt *= 4.0
		# one who chased you out of his own ground now belongs to where he stands, so his old post is filled again
		if s == IDLE and (frame + i) % 128 == 0: area[i] = land.area_at(pos[i])
		t[i] += dt
		flash[i] = maxf(0.0, flash[i] - dt * 5.0)
		var p := pos[i]
		var from := p
		if s == FLY:
			vel[i].y -= 24.0 * dt
			p += vel[i] * dt
			var g: float = land.height(p.x, p.z)
			if p.y <= g:
				p.y = g
				if hp[i] <= 0.0: set_state(i, DIE)
				elif t[i] > 0.75: set_state(i, IDLE)
				vel[i] = Vector3(vel[i].x * 0.8, 0, vel[i].z * 0.8)
			if frame % 2 == i % 2: p = land.keep(p, from, 0.4)
			pos[i] = p
			continue
		if s == DIE:
			if t[i] > 1.7:
				st[i] = FREE
			continue
		if s == FROZEN:
			if t[i] > cool[i]: set_state(i, IDLE)
			continue
		if s == RISE:
			if t[i] > RISE_T: set_state(i, IDLE)
			continue
		# pick the nearest hero now and then
		if (frame + i) % 24 == 0:
			var bd := 1e9
			for k in hp_pos.size():
				var d2: float = p.distance_squared_to(hp_pos[k])
				if hs[k] != game.hero: d2 *= 1.7      # most of them come for you
				if d2 < bd:
					bd = d2
					foe[i] = k
		var to: Vector3 = hp_pos[mini(foe[i], hp_pos.size() - 1)] - p
		to.y = 0.0
		var dist := to.length()
		cool[i] -= dt
		var v := Vector3.ZERO
		match s:
			IDLE, CHASE:
				if dist < 24.0 and game.mode != "talk":
					var dir := to / maxf(dist, 0.01)
					yaw[i] = lerp_angle(yaw[i], atan2(-dir.x, -dir.z), minf(1.0, dt * 7.0))
					var want := ring[i]
					if cool[i] <= 0.0 and swinging < game.max_swings: want = 1.5
					if dist > want + (0.6 if s == IDLE else 0.0):
						v = dir * (5.2 if dist > 9.0 else 3.6)
						if s == IDLE: st[i] = CHASE
					elif want == 1.5:
						set_state(i, WIND)
						swinging += 1
					else:
						if s == CHASE: st[i] = IDLE
						if dist < want - 1.2: v = -dir * 1.2
				elif s == CHASE: st[i] = IDLE
			WIND:
				yaw[i] = lerp_angle(yaw[i], atan2(-to.x, -to.z), minf(1.0, dt * 4.0))
				if t[i] >= 0.62:
					set_state(i, SWING)
					game.grunt_hit(i, p, Vector3(-sin(yaw[i]), 0, -cos(yaw[i])))
			SWING:
				if t[i] >= 0.6:
					set_state(i, IDLE)
					cool[i] = randf_range(2.5, 6.0)
			HIT:
				v = vel[i]
				vel[i] *= maxf(0.0, 1.0 - 7.0 * dt)
				if t[i] >= 0.42: set_state(i, IDLE)
		p += v * dt
		# elbow room: one to a cell; the later one gives way
		var c := Vector2i(floori(p.x / 1.15), floori(p.z / 1.15))
		if cells.has(c):
			var o: Vector3 = p - pos[cells[c]]
			o.y = 0.0
			p += (o.normalized() if o.length() > 0.01 else Vector3(randf() - 0.5, 0, randf() - 0.5)) * dt * 2.6
		else: cells[c] = i
		if v != Vector3.ZERO and (frame + i) % 3 == 0: p = land.keep(p, from, 0.5)
		p.y = land.height(p.x, p.z)
		pos[i] = p
	# fallen soldiers come back later in another part of the zone
	for w in range(waiting.size() - 1, -1, -1):
		waiting[w][0] -= full_dt
		if waiting[w][0] <= 0.0:
			var ar: String = game.respawn_area(waiting[w][1])
			if ar == "": waiting[w][0] = 4.0
			else:
				waiting.remove_at(w)
				var a: Dictionary = game.stage.areas[ar]
				for tr in 6:
					var o: Vector2 = a.p + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * (float(a.r) * 0.75)
					var q := Vector3(o.x, 0, o.y)
					if q.distance_to(Vector3(game.hero.global_position.x, 0, game.hero.global_position.z)) > 14.0 or tr == 5:
						spawn(q, ar)
						break
	draw()

func draw() -> void:
	var fps: float = meta.fps
	var phone: bool = game.phone
	var eye: Vector3 = game.camera.global_position
	var fwd: Vector3 = -game.camera.global_basis.z
	var flat := Vector2(fwd.x, fwd.z).normalized()
	var vis := 0      # only those on screen go to the graphics chip
	for i in cap:
		var s := st[i]
		if s == FREE: continue
		if phone:
			var dx := pos[i].x - eye.x
			var dz := pos[i].z - eye.z
			var ahead := dx * flat.x + dz * flat.y
			if ahead < -2.0 or ahead > game.see_far or absf(dx * flat.y - dz * flat.x) > maxf(ahead, 0.0) * 1.5 + 4.0: continue
		var o := vis * 16
		var b := vis * 12
		vis += 1
		var c: Array
		var tt := t[i]
		match s:
			IDLE: c = clips[0]; tt = game.clock + phase[i] * 2.0
			CHASE: c = clips[1]; tt = game.clock * 1.15 + phase[i]
			WIND: c = clips[2]; tt = minf(tt * 0.6, 0.36)
			SWING: c = clips[2]; tt = 0.36 + tt * 1.1
			HIT: c = clips[3]
			FLY: c = clips[4]; tt = minf(tt * 1.3, 0.5)
			DIE: c = clips[5]; tt = 0.75 + tt * 0.9
			FROZEN: c = clips[2]; tt = 0.2 + phase[i] * 0.3
			_: c = clips[0]
		var f: float = tt * fps
		var a: int
		var a2: int
		var n: int = c[1]
		if c[3]:
			f = fposmod(f, n)
			a = int(f)
			a2 = (a + 1) % n
		else:
			f = clampf(f, 0.0, n - 1.001)
			a = int(f)
			a2 = a + 1
		var sc := size[i]
		var y := pos[i].y
		if s == RISE: sc *= smoothstep(0.0, RISE_T, t[i])
		if s == DIE: y -= maxf(0.0, t[i] - 1.1) * 1.4
		var cy := cos(yaw[i]) * sc
		var sy := sin(yaw[i]) * sc
		buf[o] = cy; buf[o + 1] = 0.0; buf[o + 2] = sy; buf[o + 3] = pos[i].x
		buf[o + 4] = 0.0; buf[o + 5] = sc; buf[o + 6] = 0.0; buf[o + 7] = y
		buf[o + 8] = -sy; buf[o + 9] = 0.0; buf[o + 10] = cy; buf[o + 11] = pos[i].z
		buf[o + 12] = c[0] + a; buf[o + 13] = c[0] + a2; buf[o + 14] = f - a
		var fl := flash[i]
		if s == WIND: fl = maxf(fl, 0.01) + 2.0      # 2..3: about to strike (red)
		elif s == FROZEN: fl = 4.0 + phase[i]        # 4..5: held in ice / time
		elif s == RISE: fl = 6.0 + 1.0 - t[i] / RISE_T
		buf[o + 15] = fl
		blob_buf[b] = sc; blob_buf[b + 3] = pos[i].x; blob_buf[b + 5] = 1.0
		blob_buf[b + 7] = (game.land.height(pos[i].x, pos[i].z) if s == FLY else pos[i].y) + 0.07; blob_buf[b + 1] = 0.0; blob_buf[b + 10] = sc; blob_buf[b + 11] = pos[i].z
	mm.visible_instance_count = vis
	var bl := vis
	if phone:
		for e in game.heroes + game.elites:
			if bl >= vis + 12 or not is_instance_valid(e): continue
			var p: Vector3 = e.global_position
			var b := bl * 12
			bl += 1
			for k in 12: blob_buf[b + k] = 0.0
			blob_buf[b] = 1.25; blob_buf[b + 5] = 1.0; blob_buf[b + 10] = 1.25
			blob_buf[b + 3] = p.x; blob_buf[b + 7] = game.land.height(p.x, p.z) + 0.08; blob_buf[b + 11] = p.z
	blob.visible_instance_count = bl
	mm.buffer = buf
	blob.buffer = blob_buf

## Everyone inside f(position) takes dmg. out / up: how hard they are thrown (0 = just a stagger). Returns how many.
func strike(test: Callable, dmg: float, from: Vector3, out: float, up: float, by: Node3D, freeze := 0.0) -> int:
	var n := 0
	var kos := 0
	for i in cap:
		var s := st[i]
		if s == FREE or s == DIE or s == RISE: continue
		if not test.call(pos[i]): continue
		n += 1
		flash[i] = 1.0
		if hp[i] <= 0.0:      # juggled: the fallen bounce in the air
			if s == FLY: vel[i].y = maxf(vel[i].y, up * 0.6)
			continue
		if freeze > 0.0:
			set_state(i, FROZEN)
			cool[i] = freeze
		hp[i] -= dmg
		var d := pos[i] - from
		d.y = 0.0
		d = d.normalized() if d.length() > 0.05 else Vector3(randf() - 0.5, 0, randf() - 0.5).normalized()
		if hp[i] <= 0.0:
			kos += 1
			n_alive -= 1
			waiting.append([randf_range(9.0, 17.0), area[i]])
			set_state(i, FLY)
			vel[i] = d * maxf(out, 6.0) * randf_range(0.8, 1.25) + Vector3.UP * maxf(up, 5.0) * randf_range(0.8, 1.2)
			yaw[i] = atan2(d.x, d.z)
		elif freeze <= 0.0:
			if up > 3.0:
				set_state(i, FLY)
				vel[i] = d * out + Vector3.UP * up
			else:
				set_state(i, HIT)
				vel[i] = d * maxf(out, 2.5)
			yaw[i] = atan2(d.x, d.z)
	if kos > 0: game.on_ko(kos, by)
	return n

func nearest(p: Vector3, r: float) -> Vector3:
	var best := Vector3.INF
	var bd := r * r
	for i in cap:
		if st[i] == FREE or st[i] == DIE or hp[i] <= 0.0: continue
		var d := pos[i].distance_squared_to(p)
		if d < bd:
			bd = d
			best = pos[i]
	return best

const SHADER := """shader_type spatial;
render_mode diffuse_lambert_wrap;
uniform sampler2D pos_tex : filter_nearest, repeat_disable;
uniform sampler2D nor_tex : filter_nearest, repeat_disable;
uniform sampler2D skin : source_color, filter_linear_mipmap;
uniform float vn = 1.0;
uniform vec3 tint = vec3(1.0);
varying float mark;
varying float steel;
void vertex() {
	int v = int(UV2.x * vn);
	ivec2 a = ivec2(v, int(INSTANCE_CUSTOM.x + 0.5));
	ivec2 b = ivec2(v, int(INSTANCE_CUSTOM.y + 0.5));
	VERTEX = mix(texelFetch(pos_tex, a, 0).xyz, texelFetch(pos_tex, b, 0).xyz, INSTANCE_CUSTOM.z);
	NORMAL = normalize(mix(texelFetch(nor_tex, a, 0).xyz, texelFetch(nor_tex, b, 0).xyz, INSTANCE_CUSTOM.z) * 2.0 - 1.0);
	mark = INSTANCE_CUSTOM.w;
	steel = UV2.y;
}
void fragment() {
	vec3 c = mix(texture(skin, UV).rgb * 1.35, vec3(0.62, 0.68, 0.78), step(0.5, steel));
	c *= mix(tint, vec3(1.0), 0.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 e = c * rim * 0.5;
	if (mark > 5.5) { e += vec3(0.5, 0.15, 0.9) * (mark - 6.0) * 1.6; }
	else if (mark > 3.5) { c = mix(c, vec3(0.45, 0.8, 1.0), 0.65); e += vec3(0.1, 0.3, 0.45) + rim * vec3(0.4, 0.8, 1.0); }
	else if (mark > 1.5) { e += vec3(0.75, 0.08, 0.03) * (0.35 + rim); }
	else { e += vec3(1.0, 0.92, 0.75) * mark * 0.7; }
	ALBEDO = c;
	METALLIC = steel * 0.5;
	ROUGHNESS = 0.55;
	EMISSION = e;
}
"""
