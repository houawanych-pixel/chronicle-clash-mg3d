extends RefCounted
## The Warriors stages as data. Flow follows the Hyrule Warriors rhythm (vanguard, outposts, gates that open, captains,
## a warlord) on the owner's own places from his region maps. x east, z south; areas are open ground, paths join them.
## goal types: ko (n knock-outs), captains (beat the captains of these areas; takes the outpost), boss.
const ORDER := ["highmere", "bramblehaven", "icevein"]
const STAGES := {
	"highmere": {
		"name": "HIGHMERE FOOTHILLS", "region": "ELINDOR", "map": Vector2(1220, 366), "art": "highmere", "art_at": Vector2(0.18, 0.40),
		"needs": "", "level": "EASY", "biome": "meadow", "music": "battle", "start": "camp", "coins": 300,
		"blurb": "Vharos soldiers hold the foothill road. Take both watchposts, open the pass and break their warlord.",
		"areas": {
			"camp": {"p": Vector2(0, 132), "r": 21.0, "y": 9.0, "name": "Foothill Camp"},
			"meadow": {"p": Vector2(4, 78), "r": 33.0, "y": 11.0, "name": "Lower Meadow", "pop": 1.0},
			"west": {"p": Vector2(-88, 46), "r": 24.0, "y": 18.0, "name": "Westwatch", "outpost": true, "pop": 0.8},
			"east": {"p": Vector2(90, 40), "r": 24.0, "y": 15.0, "name": "Eastwatch", "outpost": true, "pop": 0.8},
			"cross": {"p": Vector2(0, 8), "r": 30.0, "y": 14.0, "name": "Crownriver Crossing", "pop": 1.0},
			"ridge": {"p": Vector2(-66, -42), "r": 25.0, "y": 24.0, "name": "Silverpine Ridge", "pop": 0.8, "captain": true},
			"hollow": {"p": Vector2(68, -44), "r": 25.0, "y": 19.0, "name": "Lantern Hollow", "pop": 0.8, "captain": true},
			"keep": {"p": Vector2(0, -108), "r": 36.0, "y": 27.0, "name": "Skywatch Gate", "boss": true, "pop": 0.7},
		},
		"paths": [["camp", "meadow", 9.0], ["meadow", "west", 9.0], ["meadow", "east", 9.0], ["meadow", "cross", 10.0], ["west", "ridge", 7.0], ["east", "hollow", 7.0],
			["cross", "ridge", 8.0], ["cross", "hollow", 8.0], ["ridge", "keep", 8.5], ["hollow", "keep", 8.5]],
		"gates": [["west", "ridge", 1], ["east", "hollow", 1], ["cross", "ridge", 1], ["cross", "hollow", 1], ["ridge", "keep", 2], ["hollow", "keep", 2]],
		"goals": [
			{"type": "ko", "n": 60, "text": "DRIVE BACK THE VANGUARD", "at": ["meadow"], "say": ["elyza", "They hold the whole road, Lance. Push through the meadow!"]},
			{"type": "captains", "at": ["west", "east"], "text": "TAKE WESTWATCH AND EASTWATCH", "say": ["elyza", "Two watchposts. Beat each captain and the post is ours."]},
			{"type": "captains", "at": ["ridge", "hollow"], "text": "BREAK THE COUNTERATTACK", "say": ["ranger", "The passes are open! Two captains are coming down on us!"]},
			{"type": "boss", "at": ["keep"], "text": "DEFEAT THE DARK KNIGHT", "say": ["elyza", "He's at Skywatch Gate. Watch for the red glow before he strikes!"], "boss": "DARK KNIGHT", "hp": 5200.0},
		],
		"tint": Color(1, 1, 1),
	},
	"icevein": {
		"name": "WINTERMAW KEEP", "region": "FROSTCROWN ISLES", "map": Vector2(531, 168), "art": "icevein", "art_at": Vector2(0.92, 0.46),
		"needs": "bramblehaven", "level": "TOUGH", "biome": "snow", "music": "battle", "start": "landing", "coins": 600,
		"blurb": "Cross the Blueglass Tundra, take three frozen beacons, and face the Winter Warlord at his keep.",
		"areas": {
			"landing": {"p": Vector2(-118, 124), "r": 21.0, "y": 9.0, "name": "Frostfang Landing"},
			"tundra": {"p": Vector2(-74, 74), "r": 30.0, "y": 12.0, "name": "Blueglass Tundra", "pop": 1.0},
			"b1": {"p": Vector2(-118, 4), "r": 22.0, "y": 21.0, "name": "West Beacon", "outpost": true, "pop": 0.7},
			"lake": {"p": Vector2(-24, 14), "r": 33.0, "y": 13.0, "name": "Mirror Lake", "pop": 1.0},
			"b2": {"p": Vector2(38, 90), "r": 23.0, "y": 17.0, "name": "South Beacon", "outpost": true, "pop": 0.8},
			"vale": {"p": Vector2(76, 26), "r": 27.0, "y": 18.0, "name": "Shiverpine Vale", "pop": 1.0},
			"b3": {"p": Vector2(120, -44), "r": 22.0, "y": 26.0, "name": "East Beacon", "outpost": true, "pop": 0.7},
			"court": {"p": Vector2(30, -58), "r": 27.0, "y": 25.0, "name": "Outer Court", "pop": 0.8, "captain": true},
			"stair": {"p": Vector2(-62, -62), "r": 24.0, "y": 27.0, "name": "Glacier Stair", "pop": 0.8, "captain": true},
			"keep": {"p": Vector2(-14, -122), "r": 35.0, "y": 34.0, "name": "Wintermaw Keep", "boss": true, "pop": 0.7},
		},
		"paths": [["landing", "tundra", 9.0], ["tundra", "b1", 8.0], ["tundra", "lake", 9.0], ["tundra", "b2", 8.0], ["b2", "vale", 8.0], ["lake", "vale", 9.0], ["vale", "b3", 8.0],
			["lake", "stair", 8.0], ["vale", "court", 8.0], ["b1", "stair", 7.0], ["b3", "court", 7.0], ["stair", "keep", 8.5], ["court", "keep", 8.5]],
		"gates": [["lake", "stair", 1], ["vale", "court", 1], ["b1", "stair", 1], ["b3", "court", 1], ["stair", "keep", 2], ["court", "keep", 2]],
		"goals": [
			{"type": "ko", "n": 80, "text": "CLEAR THE BLUEGLASS TUNDRA", "at": ["tundra"], "say": ["elyza", "So this is Frostcrown. Stay close, the cold bites."]},
			{"type": "captains", "at": ["b1", "b2", "b3"], "text": "LIGHT THE THREE BEACONS", "say": ["gunner", "Three beacons. Drop the captains guarding them and I'll light them up."]},
			{"type": "captains", "at": ["court", "stair"], "text": "STORM THE OUTER COURT", "say": ["ranger", "The ice gates are falling. Hit them from both sides!"]},
			{"type": "boss", "at": ["keep"], "text": "DEFEAT THE WINTER WARLORD", "say": ["elyza", "The Warlord himself. Together now!"], "boss": "WINTER WARLORD", "hp": 8200.0},
		],
		"tint": Color(0.9, 0.96, 1.08),
	},
	"bramblehaven": {
		"name": "BRAMBLEHAVEN", "region": "ELINDOR", "map": Vector2(1187, 519), "art": "larkhollow", "art_at": Vector2(0.62, 0.67),
		"needs": "highmere", "level": "VILLAGE", "biome": "autumn", "music": "village", "start": "gate", "coins": 250, "village": true,
		"blurb": "A quiet village in the bramble wood. Rest, shop, and talk to people. Trouble is never far behind.",
		"areas": {
			"gate": {"p": Vector2(0, 84), "r": 15.0, "y": 9.0, "name": "South Gate"},
			"square": {"p": Vector2(0, 14), "r": 27.0, "paved": 19.0, "y": 11.0, "name": "Village Square", "pop": 1.0, "captain": true},
			"mill": {"p": Vector2(-74, 4), "r": 20.0, "paved": 11.0, "y": 14.0, "name": "Mill Lane", "pop": 0.8, "captain": true},
			"market": {"p": Vector2(74, 10), "r": 20.0, "paved": 15.0, "y": 12.0, "name": "Market Street", "pop": 0.8, "captain": true},
			"shrine": {"p": Vector2(0, -62), "r": 20.0, "paved": 10.0, "y": 18.0, "name": "Shrine Hill", "pop": 0.6},
		},
		"paths": [["gate", "square", 7.0], ["square", "mill", 7.0], ["square", "market", 7.0], ["square", "shrine", 7.0]],
		"gates": [],
		"goals": [
			{"type": "ko", "n": 60, "text": "DEFEND THE VILLAGE STREETS", "at": ["square"], "say": ["elder", "Raiders! Everyone inside! Please, help us!"]},
			{"type": "captains", "at": ["mill", "square", "market"], "text": "DRIVE OUT THE RAID CAPTAINS", "say": ["elyza", "Three captains in the streets. Clear them out!"]},
		],
		"tint": Color(1.15, 0.92, 0.8),
	},
}
