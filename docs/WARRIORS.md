# Chronicle Clash: the Warriors build (Dec 24, 2026)

The game now opens here (`scenes/warriors.tscn`). Owner's direction: one complete game with the flow of Hyrule Warriors,
walled zones like Final Fantasy XI (soldiers come back later in a different part of the zone), a swords-and-tech era,
several fighters who each play differently, and a village that is calm, turns into a battle, and goes calm again.
The older stages are untouched: OLDER STAGES on the map, or `play/?citadel`, `?village`, `?isles`, `?wilds` and so on.

## Loop
World map (the owner's painted map) -> choose two fighters (you and one friend) -> stage.
| Stage | Land | What makes it its own |
|---|---|---|
| Highmere Foothills | meadow | first battle, two watchposts, Dark Knight |
| Bramblehaven | village | calm, then a raid in the streets, then calm again; smith, apothecary, shrine |
| Redwold Canyon | desert canyon | giant bones, mesas, sandstorms |
| Gloamwood | dark forest | giant dead trees, glowing mushrooms, spores |
| Wintermaw Keep | snow | three beacons, Winter Warlord |
| Falconmere Harbor | open coast | warships shelling the beach |
| Veilwater Marsh | swamp | mangroves; wading slows you |
| Hollowspire Range | mountain climb | outrun the rockslide, green foot to snowy summit |
| Siege of Highmere | castle city | walls, towers, streets, siege engines; hold the line |
| Cinderjaw Crater | volcano | lava pools, falling fire |
| Solbloom Gardens | cherry blossom | light four beacons, pagoda court |
| Tideward Haven | jungle ruins | the tide comes in and floods the low roads |
| Sunvault Fields | golden farmland | the biggest open battle, hold the great field |
| Crownriver Ironworks | factory | steel walls, steam jets, shut down three cores |
| The Drowned Archive | crystal cave | a rock roof, falling stone, sunken bookshelves |
| Stormbreak Cliffs | storm coast | rain, and lightning that aims at you |
| The Ivory Sepulcher | graveyard | soldiers get back up until the lamps are lit; fog |
| Zenith Heights | temples over a sea of clouds | climb, two bosses |
| Ravenspire Citadel | the enemy capital | black walls, twin warlords at once, the Raven King |
| Eclipse Spire | under a broken moon | finale, two bosses |

Order and what opens what: `ORDER` and `needs` in `WStages.gd`. Maps are our own; the shared idea is the genre's flow.
`?stage=eclipse` goes straight to one stage. TEST: OPEN ALL STAGES on the map opens everything. `?unlockall` opens everything for testing. Progress saves in the browser.

## Controls
Touch: left stick, drag the right side to look, buttons on screen, tap a portrait to swap fighter.
Keys: WASD, J attack, K strong, Space jump (twice, then hold to glide), L or Shift dodge, U skill, I special, 1 bomb (tap throws, hold aims), 2 frost, 3 time, R potion, E use, Q swap, Esc pause.
ATTACK builds a string of up to five; STRONG ends it with a different finisher each time. Dodge late for slow motion.
After a big swing (or a rune hit) a captain's rune circle shows: empty it, then STRONG to smash.

## Files (`scripts/warriors/`)
- `WStages.gd` stage data: areas, paths, gates, goals. New stage = new entry here.
- `WLand.gd` terrain from that data, cliffs, gates, route finding. `WFlora.gd` trees.
- `WBiomes.gd` how each land looks: ground, rock, leaves, sky, fog, scenery, far landmarks. New land = new entry.
- `WProps.gd` scenery built in code (palms, mangroves, ships, crystals, castle walls and towers, volcano, moon).
- `WHazard.gd` falling danger with red warning circles, storms, weather.
- Goal kinds: clear, take, boss, `hold` (survive the clock), `race` (arrive before it), `light` (stand at each beacon to wake it).
- `WProps2.gd` scenery for the second set of lands. `tools/warriors/prop_sheet.gd` makes contact sheets of it.
- Stage extras: `tide` [low, high, seconds], `rise` (the fallen get up again), `pools`, `shore`; land extras: `isle` (sea of clouds), `ceiling` (cave), `walls` castle / basalt / iron.
- `WCrowd.gd` the army: one MultiMesh, animation read from textures baked by `tools/warriors/`
  (`dump_mesh.gd` -> `simplify.py` -> `bake_grunt.gd`). 1,300 triangles a soldier, 150 at once (84 on phones).
- `WRoster.gd` fighters and moves. `WHero.gd` control, computer allies. `WElite.gd` captains and warlords.
- `WVillage.gd`, `WFolk.gd` village and people. `WVfx.gd` effects. `WHud.gd` all screens. `WArms.gd` weapon shapes.
- `WTest.gd` plays the game by itself.

## Swap in the owner's own things
- Weapons: `assets/warriors/arms/<sword|great|staff|bow|gun>.glb`, grip at the origin, blade up.
- Music: `audio/warriors/music_map.mp3`, `music_battle.mp3`, `music_boss.mp3`, `music_village.mp3`.
- Fighters: Lance, Elyza, Blonde Lance. Ranger and Gunner were the guards' model and are out (owner, Dec 26); their moves are kept in WRoster.gd for real archer/gunner models.
- In the air: ATTACK keeps you up, STRONG slams down. Ordinary blows pass under a fighter higher than 1.5 m.
- No freezes: the walking map is measured once per stage, gates only open their own squares; phones show at most about 13 see-through effects at once. Check with `--lite --warriors-test=spikes,<stage>`; `moves,<stage>` pictures the jump, glide, slam and bomb.
- Stand-ins: villagers (recoloured heroes).

## Test
`godot --headless --fixed-fps 30 --path . res://scenes/warriors.tscn -- --warriors-test=highmere,bramblehaven,icevein`

Pictures of a stage: `... --warriors-test=vista,eclipse --shots=<folder>` (needs a screen, not headless).

## Phones
`phone` (set in `Warriors.gd`; `--lite` / `?lite` forces it, `?full` turns it off) switches on: 3D picture smaller than the
screen (buttons stay sharp), moving by itself between five sizes to hold 40+ a second; the six-read ground shader and
coarse cliffs (`WLand.lite`); light grass and trees; soldiers off screen skipped, far ones thinking every 4th frame; the
others' animation every 2nd frame; HUD redrawn 20 times a second; effects warmed as a stage opens.
Pause > SHOW SPEED prints frames a second in play. `?speedtest=1` logs what each part costs.
`--lite --warriors-test=bench,<stage>` counts triangles, draws and script time. Keep a phone view under ~240k triangles.
