extends RefCounted
## Who can fight and how. As in Hyrule Warriors: ATTACK builds a string of up to five, STRONG ends it with a different
## finisher depending on how far the string got (the 1st, 2nd .. 5th entry), plus one unique SKILL and one SPECIAL each.
## A move: clip [from, strike, to] played over `dur` with the strike landing at `hit`; ops happen on the strike.
## ops: arc / line / burst (circle in front) / proj (shots) / rain / quake (ring that spreads) / lance
## Ranger and Gunner wore the guards' model and are out of the game (owner, Dec 26: "they're just guards"). Their moves
## stay below for when the owner's own archer and gunner models arrive: add the name to ORDER again.
const ORDER := ["lance", "elyza", "blonde"]

static func mv(clip: String, a: float, h: float, b: float, dur: float, hit: float, ops: Array, step := 0.0, extra := {}) -> Dictionary:
	var d := {"clip": clip, "a": a, "h": h, "b": b, "dur": dur, "hit": hit, "ops": ops, "step": step}
	d.merge(extra)
	return d

static func arc(reach: float, deg: float, dmg: float, out := 3.0, up := 0.0, tilt := 0.2, flip := false) -> Dictionary:
	return {"k": "arc", "reach": reach, "deg": deg, "dmg": dmg, "out": out, "up": up, "tilt": tilt, "flip": flip}
static func line(length: float, w: float, dmg: float, out := 5.0, up := 3.0, fx := "wave") -> Dictionary:
	return {"k": "line", "len": length, "w": w, "dmg": dmg, "out": out, "up": up, "fx": fx}
static func burst(at: float, r: float, dmg: float, out := 6.0, up := 7.0, fx := "nova", delay := 0.0, freeze := 0.0) -> Dictionary:
	return {"k": "burst", "at": at, "r": r, "dmg": dmg, "out": out, "up": up, "fx": fx, "delay": delay, "freeze": freeze}
static func proj(n: int, spread: float, dmg: float, kind := "arrow", speed := 42.0, reach := 24.0, w := 0.9, boom := 0.0, pierce := 3) -> Dictionary:
	return {"k": "proj", "n": n, "spread": spread, "dmg": dmg, "kind": kind, "speed": speed, "reach": reach, "w": w, "boom": boom, "pierce": pierce}
static func rain(at: float, r: float, n: int, dmg: float, kind := "arrow", over := 1.0, each := 2.0) -> Dictionary:
	return {"k": "rain", "at": at, "r": r, "n": n, "dmg": dmg, "kind": kind, "over": over, "each": each}

static var _d: Dictionary
static func all() -> Dictionary:
	if not _d.is_empty(): return _d
	_d = {
		"lance": {"name": "LANCE", "style": "SWORD AND SHIELD", "tip": "Fast and close. Dashes from foe to foe.", "model": "lance", "face": "portrait_lance", "h": 1.8, "arm": "sword", "shield": true,
			"col": Color("b48cff"), "speed": 8.6, "hp": 110.0, "atk": 1.0, "blade": 1.02, "skill": "DASH", "special": "VIOLET CRESCENT", "range": 3.0,
			"light": [mv("ual_slash_a", 0.02, 0.267, 0.42, 0.30, 0.12, [arc(3.0, 130, 12, 3, 0, 0.7)], 1.6), mv("ual_slash_b", 0.02, 0.267, 0.52, 0.32, 0.13, [arc(3.0, 140, 12, 3, 0, -0.6, true)], 1.6),
				mv("ual_combo", 0.55, 0.72, 0.95, 0.32, 0.14, [arc(3.1, 150, 13, 3, 0, 0.1)], 1.7), mv("ual_dash_slash", 0.02, 0.32, 0.7, 0.36, 0.15, [arc(3.4, 120, 14, 5, 0, 1.2)], 2.6), mv("ual_slash_c", 0.2, 0.65, 1.2, 0.55, 0.24, [arc(3.7, 360, 20, 9, 6)], 1.4)],
			"strong": [mv("ual_shield_bash", 0.0, 0.2, 0.7, 0.45, 0.14, [arc(3.2, 110, 22, 11, 3), line(7, 1.8, 14, 9, 3)], 3.0), mv("ual_dash_slash", 0.05, 0.32, 1.0, 0.55, 0.16, [arc(3.6, 140, 24, 2, 13, 1.45)], 2.0),
				mv("ual_dash_slash", 0.05, 0.32, 1.2, 0.6, 0.18, [line(13, 2.0, 30, 8, 5)], 6.0), mv("ual_heavy_combo", 0.9, 1.14, 1.6, 0.62, 0.24, [arc(4.4, 360, 32, 10, 7), arc(4.4, 360, 10, 8, 6, 0.4, true)], 1.0),
				mv("ual_slash_c", 0.1, 0.65, 1.9, 0.95, 0.36, [burst(0, 6.5, 46, 12, 10, "nova"), line(14, 2.4, 30, 9, 6)], 1.0)],
			"unique": mv("ual_dash_slash", 0.02, 0.32, 0.9, 0.25, 0.1, [], 0.0, {"act": "chain", "n": 5}),
			"ultra": mv("ual_heavy_combo", 0.0, 0.42, 1.6, 1.5, 0.75, [{"k": "ultra", "fx": "crescent"}])},
		"elyza": {"name": "ELYZA", "style": "STAR MAGIC", "tip": "Floats back and rains light from range.", "model": "eliza", "face": "portrait_ally", "h": 1.7, "arm": "staff",
			"col": Color("8fe9ff"), "speed": 7.8, "hp": 90.0, "atk": 1.0, "blade": 0.9, "skill": "FROST BLOOM", "special": "STARFALL", "range": 11.0,
			"light": [mv("ual_cast", 0.0, 0.1, 0.45, 0.30, 0.09, [proj(3, 16, 10, "star", 34, 14, 1.0)]), mv("ual_throw", 0.1, 0.3, 0.8, 0.32, 0.12, [proj(3, 26, 10, "star", 34, 14, 1.0)]), mv("ual_cast", 0.0, 0.1, 0.45, 0.30, 0.09, [proj(5, 40, 10, "star", 34, 14, 1.0)]),
				mv("ual_throw", 0.1, 0.3, 0.8, 0.34, 0.12, [burst(6, 3.4, 16, 4, 6, "star")]), mv("ual_cast_hold", 0.2, 0.55, 1.2, 0.5, 0.2, [proj(12, 360, 14, "star", 26, 11, 1.2)])],
			"strong": [mv("ual_cast", 0.0, 0.1, 0.49, 0.5, 0.14, [line(12, 1.9, 24, 3, 9, "ice")]), mv("ual_throw", 0.05, 0.3, 1.0, 0.55, 0.18, [burst(7, 4.4, 28, 2, 12, "pillar")]), mv("ual_cast_hold", 0.2, 0.55, 1.4, 0.6, 0.2, [burst(0, 6.0, 26, 12, 5, "nova")]),
				mv("ual_throw", 0.05, 0.3, 1.0, 0.6, 0.2, [rain(8, 5.0, 8, 15, "star", 0.9)]), mv("ual_cast_hold", 0.0, 0.55, 2.0, 0.95, 0.4, [burst(8, 7.5, 60, 9, 13, "comet", 0.35)])],
			"unique": mv("ual_cast_hold", 0.1, 0.55, 1.4, 0.55, 0.2, [burst(0, 8.0, 14, 0, 0, "ice", 0.0, 3.2)]),
			"ultra": mv("ual_cast_hold", 0.0, 0.8, 2.05, 1.8, 0.75, [{"k": "ultra", "fx": "stars"}])},
		"blonde": {"name": "BLONDE LANCE", "style": "GREATBLADE", "tip": "Slow and huge. Every swing throws a crowd.", "model": "blonde_lance", "face": "portrait_blonde_lance", "h": 1.88, "arm": "great",
			"col": Color("ffc65c"), "speed": 7.7, "hp": 145.0, "atk": 1.35, "blade": 1.55, "skill": "WAR CRY", "special": "EARTHSPLITTER", "range": 3.6,
			"light": [mv("ual_heavy_combo", 0.1, 0.42, 0.75, 0.46, 0.2, [arc(4.2, 170, 18, 6, 2, 0.5)], 1.6), mv("ual_heavy_combo", 0.85, 1.13, 1.45, 0.46, 0.2, [arc(4.2, 180, 18, 6, 2, -0.4, true)], 1.6), mv("ual_heavy_combo", 1.5, 1.8, 2.15, 0.5, 0.22, [arc(4.4, 200, 22, 7, 3, 0.1)], 1.8),
				mv("ual_heavy_combo", 2.2, 2.56, 3.0, 0.56, 0.26, [arc(4.6, 120, 28, 6, 8, 1.45), burst(3, 3.4, 14, 5, 7, "quake")], 1.6), mv("ual_slash_c", 0.2, 0.65, 1.3, 0.7, 0.32, [arc(5.0, 360, 32, 13, 7)], 1.0)],
			"strong": [mv("ual_heavy_combo", 2.2, 2.56, 3.1, 0.7, 0.3, [burst(3.5, 5.0, 34, 8, 10, "quake")], 1.5), mv("ual_dash_slash", 0.0, 0.32, 1.2, 0.7, 0.24, [arc(5.0, 160, 34, 3, 15, 1.4)], 2.0), mv("ual_heavy_combo", 2.1, 2.56, 3.2, 0.8, 0.34, [line(16, 2.8, 38, 6, 11, "rock")], 0.6),
				mv("ual_slash_c", 0.1, 0.65, 1.6, 0.9, 0.34, [arc(5.6, 360, 34, 15, 6), arc(5.6, 360, 16, 12, 8, 0.4, true)], 1.0), mv("ual_heavy_combo", 2.0, 2.56, 3.6, 1.1, 0.5, [burst(2, 9.0, 70, 13, 15, "quake")], 1.0)],
			"unique": mv("ual_shield_break", 0.0, 0.3, 0.8, 0.7, 0.25, [burst(0, 6.5, 16, 14, 4, "nova")], 0.0, {"act": "rage", "secs": 9.0}),
			"ultra": mv("ual_heavy_combo", 1.9, 2.56, 3.9, 1.8, 0.95, [{"k": "ultra", "fx": "split"}])},
		"ranger": {"name": "RANGER", "style": "LONGBOW", "stand_in": true, "tip": "Arrows that go through whole lines.", "model": "knight", "face": "ranger", "skin": "knight_ranger", "h": 1.8, "arm": "bow",
			"col": Color("7dffb0"), "speed": 8.9, "hp": 95.0, "atk": 1.0, "blade": 0.7, "skill": "ARROW RAIN", "special": "THOUSAND ARROWS", "range": 15.0,
			"light": [mv("bow", 0, 0, 0, 0.30, 0.12, [proj(1, 0, 16, "arrow", 58, 26, 1.0, 0, 9)]), mv("bow", 0, 0, 0, 0.28, 0.11, [proj(1, 0, 16, "arrow", 58, 26, 1.0, 0, 9)]), mv("bow", 0, 0, 0, 0.32, 0.13, [proj(3, 14, 14, "arrow", 58, 24, 1.0, 0, 5)]),
				mv("bow", 0, 0, 0, 0.32, 0.13, [proj(3, 26, 14, "arrow", 58, 24, 1.0, 0, 5)]), mv("bow", 0, 0, 0, 0.46, 0.2, [proj(7, 60, 17, "arrow", 58, 24, 1.1, 0, 5)])],
			"strong": [mv("bow", 0, 0, 0, 0.5, 0.22, [proj(1, 0, 34, "bolt", 74, 32, 1.7, 0, 40)]), mv("ual_hook_punch", 0.0, 0.26, 0.45, 0.45, 0.16, [arc(3.6, 200, 20, 12, 6)], -4.0), mv("bow", 0, 0, 0, 0.55, 0.24, [proj(1, 0, 22, "arrow", 58, 20, 1.0, 5.2, 1)]),
				mv("bow", 0, 0, 0, 0.6, 0.24, [proj(16, 360, 20, "arrow", 50, 18, 1.1, 0, 5)]), mv("bow", 0, 0, 0, 0.9, 0.4, [proj(5, 34, 30, "bolt", 74, 30, 1.6, 3.6, 40)])],
			"unique": mv("bow", 0, 0, 0, 0.6, 0.22, [rain(10, 6.5, 26, 13, "arrow", 2.6, 1.7)], 0.0, {"aim_up": true}),
			"ultra": mv("bow", 0, 0, 0, 1.6, 0.7, [{"k": "ultra", "fx": "arrows"}], 0.0, {"aim_up": true})},
		"gunner": {"name": "GUNNER", "style": "HAND CANNON", "stand_in": true, "tip": "Point-blank blasts, grenades, a drone.", "model": "knight", "face": "gunner", "skin": "knight_gunner", "h": 1.84, "arm": "gun",
			"col": Color("ff8a4a"), "speed": 8.0, "hp": 115.0, "atk": 1.0, "blade": 0.63, "skill": "DRONE", "special": "SKY LASER", "range": 10.0,
			"light": [mv("ual_pistol_shoot", 0.0, 0.03, 0.4, 0.22, 0.05, [proj(1, 0, 14, "shot", 90, 20, 1.2, 0, 4)]), mv("ual_pistol_shoot", 0.0, 0.03, 0.4, 0.22, 0.05, [proj(1, 0, 14, "shot", 90, 20, 1.2, 0, 4)]), mv("ual_pistol_shoot", 0.0, 0.03, 0.4, 0.22, 0.05, [proj(2, 10, 14, "shot", 90, 20, 1.2, 0, 4)]),
				mv("ual_hook_punch", 0.02, 0.26, 0.45, 0.32, 0.14, [arc(3.0, 130, 20, 8, 3)], 1.8), mv("ual_pistol_shoot", 0.0, 0.03, 0.6, 0.45, 0.06, [arc(6.5, 60, 26, 12, 5, 0.0)], -1.2)],
			"strong": [mv("ual_pistol_shoot", 0.0, 0.03, 0.6, 0.5, 0.08, [arc(7.5, 70, 30, 14, 5)], -1.5), mv("ual_throw", 0.05, 0.36, 1.1, 0.55, 0.2, [burst(7.5, 4.8, 34, 7, 12, "fire", 0.35)]), mv("ual_pistol_shoot", 0.0, 0.03, 0.6, 0.6, 0.08, [line(20, 1.6, 34, 7, 5, "laser")]),
				mv("ual_throw", 0.05, 0.36, 1.1, 0.7, 0.22, [burst(5, 4, 24, 6, 10, "fire", 0.3), burst(9, 4, 24, 6, 10, "fire", 0.5), burst(13, 4, 24, 6, 10, "fire", 0.7)]), mv("ual_pistol_shoot", 0.0, 0.03, 0.6, 0.95, 0.35, [line(26, 3.2, 66, 10, 9, "laser")], -1.0)],
			"unique": mv("ual_phone", 0.0, 0.3, 1.0, 0.45, 0.2, [], 0.0, {"act": "drone", "secs": 10.0}),
			"ultra": mv("ual_pistol_aim_up", 0.0, 0.08, 0.16, 1.7, 0.7, [{"k": "ultra", "fx": "laser"}])},
	}
	return _d
