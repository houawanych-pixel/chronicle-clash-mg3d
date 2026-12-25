# Chronicle Clash: the Warriors build (Dec 24, 2026)

The game now opens here (`scenes/warriors.tscn`). Owner's direction: one complete game with the flow of Hyrule Warriors,
walled zones like Final Fantasy XI (soldiers come back later in a different part of the zone), a swords-and-tech era,
several fighters who each play differently, and a village that is calm, turns into a battle, and goes calm again.
The older stages are untouched: OLDER STAGES on the map, or `play/?citadel`, `?village`, `?isles`, `?wilds` and so on.

## Loop
World map (the owner's painted map) -> choose up to four fighters (three on phones) -> stage.
1. **Highmere Foothills**: vanguard, two watchposts, gates open, counterattack, Dark Knight. Opens Bramblehaven.
2. **Bramblehaven**: walk, talk, shop (smith, apothecary, shrine). The raid starts after about 85 calm seconds the first
   time, or ring the bell by the shrine. Clearing it opens Wintermaw Keep.
3. **Wintermaw Keep**: snow zone, three beacons, outer court, Winter Warlord.
`?unlockall` opens everything for testing. Progress saves in the browser.

## Controls
Touch: left stick, drag the right side to look, buttons on screen, tap a portrait to swap fighter.
Keys: WASD, J attack, K strong, L or Space dodge, U skill, I special, 1 2 3 runes, R potion, E use, Q swap, Esc pause.
ATTACK builds a string of up to five; STRONG ends it with a different finisher each time. Dodge late for slow motion.
After a big swing (or a rune hit) a captain's rune circle shows: empty it, then STRONG to smash.

## Files (`scripts/warriors/`)
- `WStages.gd` stage data: areas, paths, gates, goals. New stage = new entry here.
- `WLand.gd` terrain from that data, cliffs, gates, route finding. `WFlora.gd` trees.
- `WCrowd.gd` the army: one MultiMesh, animation read from textures baked by `tools/warriors/`
  (`dump_mesh.gd` -> `simplify.py` -> `bake_grunt.gd`). 1,300 triangles a soldier, 150 at once (84 on phones).
- `WRoster.gd` fighters and moves. `WHero.gd` control, computer allies. `WElite.gd` captains and warlords.
- `WVillage.gd`, `WFolk.gd` village and people. `WVfx.gd` effects. `WHud.gd` all screens. `WArms.gd` weapon shapes.
- `WTest.gd` plays the game by itself.

## Swap in the owner's own things
- Weapons: `assets/warriors/arms/<sword|great|staff|bow|gun>.glb`, grip at the origin, blade up.
- Music: `audio/warriors/music_map.mp3`, `music_battle.mp3`, `music_boss.mp3`, `music_village.mp3`.
- Stand-ins: Ranger and Gunner (recoloured knight), villagers (recoloured heroes), the bow draw pose (no bow clip yet).

## Test
`godot --headless --fixed-fps 30 --path . res://scenes/warriors.tscn -- --warriors-test=highmere,bramblehaven,icevein`
