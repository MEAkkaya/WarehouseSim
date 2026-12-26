# How the game systems fit together

## Controls
WASD move, Shift sprint, Space jump, Ctrl/C crouch, mouse look. **E** USES what you aim at (doors, vehicles, people, counters,
machines, desks, the bed). **Left click** HANDLES what you do over and over (take items, boxes and bills, buy shop products, pallet,
belt). Which is which: a class returning `&"interact"` from `get_use_action()` is click, everything else is E
(`Interactor`). With an item selected in the hotbar,
**Left click** puts it into the box you aim at, or - if you aim at nothing usable - places it where you aim (it stands on the ground there, also below a wall or the air you aim at: `Player._place_selected`)
(an item with a function, like the bat or the golf club, is USED instead: "Usable items and stance" below);
**Right click (hold)** throws it - the longer you hold, the harder (a bar fills under the crosshair and the item in your
hand shakes more), **E** (aiming at nothing you can use with E) eat the selected edible item (takes 3 s, you cannot move meanwhile, and a supervisor who sees it catches you), **B** stick a bill from the hotbar
on the box you aim at or carry (the selected bill, else the first one), **F** close/open the carried box, **R** take the last item out of the box you look at or carry (it must be open), **T** take the bill off
that box (it goes to your hotbar, so you can stick it on another box), **Q** put down (also gets off the bike), **V** first / third person while riding (riding controls: "Vehicles and the bicycle"), 1-5 / wheel select hotbar, **Z** hotbar <-> equipment ("Equipment" below), **arrow keys** the taught skateboard moves (in the air), **G** (held) give up a BMX run, **Esc** phone, **M** the phone with the navigation app already open (M again puts it away).
While you carry a box the hotbar is locked (greyed out; no selecting, eating or throwing - boxes are never thrown): **Left click** puts the
box down (unless you aim at something usable, e.g. the belt), **Q** does too.

## Equipment
Some items are worn instead of placed (`ItemData.equippable`). With one selected, **Left click** or **E** moves it to its
equipment slot (what was in that slot comes back to the hotbar); a click on something you aim at and can use comes first.
**Z** swaps the hotbar for the equipment slots and back (not while carrying a box; getting on a vehicle goes back to the
hotbar). There, **Left click** or **E** takes the chosen thing off, into the first free hotbar slot (full: denied).
- Slots: `Inventory.EQUIPMENT_SLOTS` (one so far, `glasses`). A new kind of slot is a new name there and the same name in
  the item's `equip_slot`.
- What you wear is yours, not the job's: it stays through clock-in / clock-out and is saved (`equipment`). Equippable and
  pocketed-vehicle items go in no box.
- **Odd Glasses** (`data/items/glasses.tres`): not sold anywhere; meant to be found through an easter egg or a quest,
  which does not exist yet (give them with `inventory.add(InventoryEntry.make_item(ItemCatalog.find("glasses"), null))`;
  for testing, the phone's Dev app has "Give odd glasses"). Dropped in the world they are a loose item, and loose items
  are not saved. They are not shown on the character's face.
- **What you see through them:** `ItemData.view_effect`, a canvas material that reads the screen, drawn by `VisionEffect`
  (scripts/player/vision_effect.gd) on a layer under the HUD, so only the world changes. The glasses use
  `assets/shaders/vision_comic.tres` (flat bands of light and ink outlines). `vision_pixel.tres` (big dithered pixels) is
  there too: put it in the item's `view_effect` to use it instead. Strength and colours are uniforms in the shaders.

## Autoloads (global singletons)
- `GameState` (scripts/core/game_state.gd): bank, health, energy, the clock, shift pay + multiplier,
  clock-in/out, pass-out, phone state. Emits signals; knows nothing about scenes.
- `Career` (scripts/core/career.gd): fixed warehouse rules + strikes, today's absurd event (at most one per day), being caught + ban, ranking,
  furniture perks.

- `SaveGame` (scripts/core/save_game.gd): ONE save slot (user://savegame.json) + a backup of the last good save
  (savegame.bak; written via a temp file, loading falls back to the backup). Saves bank, health, energy, date, furniture,
  ban, stats, the player's position/look direction, hotbar, equipment, where vehicles are, what you dropped and a running pizza order. The warehouse is never saved: inside
  it you are saved as clocked out, in front of the door, hotbar empty (but for a pocketed skateboard); closing the window
  inside asks first ("Clock out and quit").
  **Left lying about:** `dropped` lists the loose things in the town (`WorldItem`s that are on no shelf): `[item id, x, y, z, and how it is turned]`,
  nothing else. `last_vehicle` is the vehicle you were on last (`Garage.last_used`) when nothing else would bring it back: Mario's bicycle, a car off the
  street (not a wreck, not the event's boards). Your own cars and bicycles and the boards are saved anyway. `SaveGame.restore_world` puts it all back once
  the world is there; until then `save()` does nothing, so quitting during the loading screen cannot spoil the save.
  Autosave: Saves a second after money changes, at shift end, at midnight, every
  30 s and on window close - only while `SaveGame.active` (set by the main menu). `GameSettings` (class, not an autoload)
  keeps volume / fullscreen / mouse sensitivity in user://settings.cfg.
- `Quests` (scripts/core/quests.gd): the quest log. `Quests.add(&"id", "Short title", "Description")`, `Quests.complete(&"id")`.
  Titles show at the top right of the HUD (the log flashes gold when one is added), titles with descriptions in the phone's
  **Quests** app. Saved with the game. The ban after being caught is a quest ("Banned until Tue 14:30") that completes by
  itself when the ban ends.
- `Stats` (scripts/core/stats.gd): counters for the phone's Stats app (days passed, shifts, orders, gambling...).
  Call `Stats.add(&"key", amount)` from anywhere. `add` and `set_max` also tell `Achievements`.
- `Achievements` (scripts/core/achievements.gd): the list of things to do in the game (see "Achievements and the phone app").

## Telling the player what happened (no narration on the screen)
**Rule: no HUD text about the result of an action** ("You bought...", "Clocked in", "It got away"). The place, the people and
the things show it. This holds for everything added from now on. What stays on screen: interaction prompts and key hints (they
say what you CAN do, including why not: "- you cannot afford it"), bars and the shift line, the hotbar, the carried box, the
bill, the quest log, the reel dial's gauges and buttons, the pickup feed, and the one banner: the company loudspeaker
(`GameState.announcement`, the boss announcing the day's event).

**Pickup feed** (bottom left, clear of the phone; `scenes/ui/pickup_feed.tscn` + `pickup_row.tscn`, `PickupFeed`): one row per thing - icon,
name, count, green in, red out.
- **Money:** every `GameState.add_money(amount, what)`; icon `assets/ui/feed/money.png`, name `what` ("Money" unless given;
  "Wages", "Half wages", "Bonus").
- **Items and bills:** whatever enters or leaves the hotbar, for any reason (picked up, bought, caught, eaten, dropped,
  packed, handed in, left behind on clocking out). `PlayerHUD` compares the hotbar's contents after each change
  (`_list_item_changes`), so new ways of getting things need no extra code; moving or selecting lists nothing. Items show
  a rendered picture of their model, bills `assets/ui/feed/bill.png`. Call `hud.take_stock()` after filling the hotbar
  silently (loading a save does).
- More of the same adds to its row. Rows stay `stay_seconds`, turn transparent and vanish one by one, oldest first (at
  most `max_rows`); they wait while the screen is black. The key hints sit a little above the middle to leave it room.

Tools (`Cues`, scripts/core/cues.gd). **The game ships without sound effects** (the user adds their own): sounds are asked for
by name and play once a file of that name is in `assets/audio/` (docs/SOUNDS.md).
- `Cues.play(node, &"coin")` a sound that is yours; `Cues.at(node3d, &"rattle")` a sound from a place.
- `Cues.say(speaker, words, height)` words over a character or a machine; `Cues.shake(thing)` a refusing wobble.
- `PlayerHUD.deny(hotbar)` "that does not work": the `deny` sound, with `true` the slots shake red. `pulse_quests()` flashes the log.

| What happened | How you see it |
|---|---|
| bought, sold, paid, ate, drank | coin / munch / gulp, the pickup feed and bars, the thing in your hotbar |
| not possible (full, no money, box shut...) | `deny`; a shop price tag also shakes |
| nurse, black market, supervisor lectures and kick-out, the card table | they say it (words over them) |
| ATM | the figures on its screen |
| slot machines | reels spinning over the machine, then gold or red |
| box checked at the end of the belt | the signal tower there (`scenes/props/verdict_lamp.tscn`, under LoadingYard) lights green or red |
| locked door | rattle (swing door shakes, a timed door's sign wobbles) |
| clock in / out, pay | the time clock's stamp, a coin, the shift line, "Wages" in the pickup feed |
| alarm, aftershock, rat | siren and flashing red light, rumble and shaking, a squeak and the stolen thing in its jaws |
| fishing | the float, the shadow in the water, the rod, sounds; the catch flies out to you and turns up in the pickup feed |
| skating tricks | **the exception (asked for):** trick names, points and the combo pop up on screen, only while skating |

## The week
The game shows WEEKDAYS only (Monday to Sunday; the first day is a Monday). `GameState.weekday` (0 = Monday),
`get_weekday_name()`, `get_clock_text()` ("Mon 08:30"). The old integer `GameState.day` still exists internally
(seeds, bans) and is shown only as "Days passed" in the Stats app. Opening hours: `OpeningHours`
(scripts/core/opening_hours.gd), e.g. `OpeningHours.make([4, 5, 6], 20.0, 6.0)` = Fri-Sun nights.

## Weather
`Weather` autoload (`scripts/core/weather.gd`): every day is clear, rain (10% of days) or fog (3%), the whole day, drawn from the day
number (`DAILY_CHANCE`; same day, same weather, also after loading). Changes fade over 8 real seconds. It is shown next to the weekday on the
phone and in the Job app.

**Triggering it from code** (strongest first):
```gdscript
Weather.force(Weather.RAIN, 3.0)   # for 3 in-game hours; without the hours: until Weather.release()
Weather.add_condition(&"my_id", Weather.FOG, func() -> bool: return GameState.bank < 0)   # on while it returns true
Weather.remove_condition(&"my_id")
```
Conditions are checked every in-game minute; the one added last wins. Forced weather is saved; conditions are not (add them again from code,
for example in an autoload's `_ready`; note `GameState.reset()` (new game) clears them). `Weather.changed(kind)` fires on a change.

**Lightning and thunder** (`Thunder`, scripts/world/thunder.gd, made by `WeatherView`): while it rains properly it strikes every 15-55 s (`PAUSE`), 200-2200 m away (`DISTANCE`). `Weather.flash` jumps to 1 two or three
times within half a second; `DayNightCycle` brightens the sky and the ambient light with it and borrows the sun's light (with shadows, from `Weather.flash_yaw`), `HomeFlat` sends a beam through the flat's windows. Strengths: `flash_energy`,
`flash_ambient_night`, `flash_ambient_day` on DayNightCycle, `flash_energy` on `Daylight`. `thunder_clap` plays with the flash (`NEAR_DB`, `FAR_DB`; `thunder_clap_2`... are found by themselves). To see it: phone, Dev app, "Rain", then "Lightning";
from code `get_tree().call_group("thunder", "strike", 300.0)`.

**Sound**: `OutdoorSounds` (made by `WeatherView`) plays the air outside: one of `ambience_1`, `ambience_2`... (never the same twice in a row, 12-40 s of quiet in between) and on its own time a
`wind_gust` that blows 14 m past you. Each plays at a real place 8-20 m from the camera with open sky over it, so indoors it comes from outside the building. Everything on its sound bus "Outside" goes
through a low-pass filter and gets softer under a roof (`Weather.indoors`; `WALLS_HZ`, `WALLS_DB`). `RainSound` loops `rain_loop` on the same bus, as loud as it rains. More recordings: add `ambience_5.ogg`...

**Looks** (no textures): `DayNightCycle` greys the sky (`overcast` in sky_clouds.gdshader), weakens sun and moon and thickens the distance
fog; `WeatherView` (node in world.tscn, `scripts/world/weather_view.gd`) rains GPU particles around the camera with ring splashes, stopped by a
particle height field (so no rain indoors, under tunnels), and fades the weather fog away while there is a roof over the
camera. The rain is on visual layer 11 (the phone map leaves it out). No sound yet.

## Core loop
Clock in (walk onto the warehouse floor) -> print a bill at the computer -> pick products from shelves
(hotbar or open box) -> attach the bill to a box -> close it -> put it on the CONVEYOR BELT (no taking it back!) -> at the end of the
belt the box is checked against its own bill, and a robot arm stacks it on a pallet; a full pallet is loaded into a truck. Only a box WITH a bill can be put on the belt.
Correct: $7 base pay + multiplier up by 0.05 (`GameState.BASE_ORDER_PAY`, `MULTIPLIER_STEP`). Wrong: multiplier
back to 1. The bill lists the products in walking order (region X, then Y, then Z; inside a region by corridor/column/level). Clock out (step into the lobby): pay = earnings x multiplier x compliance.

## On-screen hints
The prompt under the crosshair shows only the interaction you are AIMING at (`[Click] Take Water Bottle`, `[E] Open the flat 3 door`). Every other
action that is possible right now (place/throw the held item, eat, drop, take items or the bill out of a box, close the box,
get off the bike...) is listed small and half transparent on the left side (`Player._update_use_prompt` ->
`PlayerHUD.set_hints`).

## The warehouse layout and the loading line
The building is a single-order fulfilment centre on one floor: see [WAREHOUSE_BLUEPRINT.md](WAREHOUSE_BLUEPRINT.md).
Shared numbers: `scripts/world/warehouse_layout.gd` (building, work floor, belt path, robot, pallet, truck, lamp rooms).
- Persistent walls (outer shell, staff lobby, roof) are in scenes/levels/world.tscn under `WarehouseShell`; inner walls,
  columns, shelves and equipment are in scenes/levels/warehouse.tscn.
- `CeilingLights`: lamps everywhere (they go out in a power outage). `WarehouseOutside`: loading-yard pavement.
- `LoadingYard` (world scene): the loading line is inside, next to the LOADING GAP (dock 4, x 30..36.5 in the front wall):
  `ConveyorBelt` (scripts/props/conveyor_belt.gd; `path` is an export) runs past the pack stations from x 4 east to x 27,
  turns towards the front wall and ends at the robot. You put a CLOSED box on it where you aim; at the end the box is
  checked (pay / multiplier) and `RobotArm` (at (30.9, 6.9)) stacks it on the pallet (8 boxes) that waits in front of
  the gap. A full pallet is pushed out through the gap into the truck at the bay: the truck stands OUTSIDE with its rear
  to the gap (rear door opens with the truck model's "Open" animation), the `GarageDoor` rolls up for it and closes
  again, the truck drives off and the next one backs in along the same way. If the player is outside (the interior is
  not loaded) the door stays shut and the pallet just goes. The truck is assets/models/truck.glb (scaled 0.7 in
  loading_yard.gd); the belt, robot and pallet are placeholders.
- A save made outdoors on ground the building now covers is moved to the main door (`SaveGame.take_pending_player`,
  and parked vehicles go back to their place in the scene).
- `GarageDoor` (scripts/props/garage_door.gd, scenes/props/garage_door.tscn): a roller shutter (6.5 x 4.5 m) for a wall gap. `open()` /
  `close()` are coroutines (the shutter shrinks up into the wall above the gap, no collision while open). Group "garage_doors".
- New models (scenes/props, each a wrapper with collision): `electric_unit` (1 in the warehouse), `forklift` (1 in shipping, 1 in reserve stock),
  `water_tower` (2, by the farms), `crate` and `barrel` (scale the root for other sizes; 26 + 13 placed in `Town/Props/Clutter`),
  `chimney` (4, on the factory roofs: `Town/Buildings/Industrial/Chimneys`), `brick_patch` (43 on outside walls: `Town/Props/BrickPatches`,
  origin on the wall surface, faces +z: turn it to the way the wall faces).
- Thrown/dropped items use continuous collision detection (fast items no longer slip through walls) and a safety net
  puts back items that fall out of the world.

## Walk animation follows the keys
The player's walk/run clip, camera bob and carried-box bob follow the speed your OWN legs give you (`Player._stride_speed`,
passed to `HumanModel.stride_speed`), not the speed of the body: conveyor belts, fans, knocks and sliding on a waxed floor move
you without making you walk. Walking into a wall stops the legs; being put off a moving vehicle still makes them run off the
momentum. NPC models keep animating from their movement.

## Pushing items
The player is far heavier than any item: walking into a LOOSE item (dropped, knocked off a shelf) pushes it along
at your speed in the direction you walk, never up or down - so you can jump onto items and stand on them
(`Player._push_items`: a sphere query in front of your feet each physics frame). Items on shelves are fixed, so shelves
can be climbed without knocking the stock off.

## Dangers and mischief
- Working makes you tired faster; when you are, the "Tired" status halves your energy until you sleep. See "Energy and meals".
- **No supervisors or co-workers are in the warehouse at the moment** (persistent characters are to come), so nothing
  catches you: phone, smoking or eating at work have no consequence. The code for it is still there:
- Getting caught (`WarehouseSite._on_caught`): the camera turns to whoever caught you (`Player.look_at_point`), they say
  why, the screen fades, you wake up in front of the warehouse and a quest-style entry (`Hud.show_quest`) tells you how
  long you are banned for (also the top line of the phone's Job app).
- Supervisors (scripts/npc, unused): see you in a cone, blocked by shelves. Core violations (phone, smoking, gambling)
  in sight = caught (multiplier halved, thrown out, 3 h ban). Daily rule violations = strikes.

## Where things live
- Interior (created on entry, deleted on exit): scenes/levels/warehouse.tscn. It contains the
  VisitGenerator (random stock), the EventRunner and the LoadQueue.
- Vegetation: `TownScenery` (scripts/world/town_scenery.gd, created by TownBuilder after the buildings). Sidewalks are not
  generated: they are nodes of the scene (see "Sidewalks and poles").
  `grass.glb` are scattered over the free ground (woods thick, a tree belt along the world border, shores of the lakes);
  trees have trunk colliders, bushes and grass do not. The grass has a wind (visual only): `assets/shaders/grass_wind.gdshader`
  sends gust BANDS across the world (about 9 m/s, one every ~50 m): each tuft starts leaning a moment after the tuft upwind of
  it, because its delay depends only on where it stands, so a gust visibly travels while neighbours stay almost in step; the
  wind direction drifts slowly (uniforms: `wind_strength`, `wind_speed`, `gust_scale`, `gust_sharpness`, `turn_speed`). All MultiMesh, in 60 m chunks hidden when far. Density constants
  (square metres of free ground per thing) are at the top of the script; the hand-placed `tree1` trees stay as they are.
- Scenery beyond the border: `Landscape` (scripts/world/landscape.gd, created by TownBuilder): a few mountain ranges
  (about a third of the directions; open low land elsewhere), no back sides, about 2,000 triangles, no collision. Tune `reach`,
  `max_height`, `ramp_distance`, `cell`, or delete the node for a real model.
- Town: ONE scene with the rest of the world, `scenes/levels/world.tscn`, node `Town`: `Ground`, `IndustrialPaving`, `Fields`,
  `Sidewalks` (`Sidewalk` nodes),
  `Roads` (`TownRoad` = a Path3D with a visible strip; kind ROAD or RAIL), `Lakes` (`TownLake`: scale = the two radii; `beach`
  flag), `Buildings` (Houses = 74 houses + 7 apartment blocks, one node each; Industrial, Shops, Farms, Station,
  GamblingApartment, ClubApartment), `Props`, `Trees`. All are plain nodes: select and move them in the editor. The node
  `TownBuilder` (scripts/world/town_builder.gd) only generates the high count things at game start: the lake beds,
  vegetation, street furniture, guard rails, the world border, the landscape.
  Lakes (scripts/world/lake_basin.gd, assets/shaders/lake_water.gdshader): the `TownLake` disc in the scene is the handle
  (move, turn and scale it; everything follows). At game start the builder cuts a hole in the ground slab and builds a
  sheer, ragged rock bank, a bed (1.5 m of water at the foot of the bank, 3.2 m in the middle, collider included) and puts
  the water 1 m below the ground with a depth shader: colour and see-through-ness follow the depth, a foam line at the
  shore, ripples that fade with distance. Where the lake's sand disc (`BeachSand`) reaches the shore the cliff turns into a
  sand slope you can walk in and out on. Elsewhere, swim to the bank, face it and jump: `Player._climb_out` hauls you up a
  ledge at most 1.4 m above the water. The basin exists only in the running game, not in the editor. It first reads the
  scene (`TownLayout.scan`, scripts/world/town_layout.gd; `lake_value`, `lake_point` and `lake_bounds` take the lake's turn
  into account), so nothing
  generated lands on a road, lake or building (every MeshInstance3D under `Buildings` and `Props` counts as standing).
  Nodes in the group `editor_only` are removed when the game starts (the orange boxes marking the two apartment blocks).
  Still numbers in TownLayout: the playable area, the neighbourhood zone, the woods, KEEP_OUT.
- Data you can edit in the Inspector without code: data/items, data/events, data/furniture.

- **Terraced ground** (`scripts/world/terrace_block.gd`, class `TerraceBlock`, a MeshInstance3D): a rectangle of ground whose height follows a profile along z (flat, slope, flat, slope), tapering to the normal ground at the sides. A generated mesh with a trimesh collider, vertex-coloured grass, no shadows. Used by `scenes/buildings/american_suburb.tscn`. Roads, curbs and the old ground stay at y = 0.09: only put blocks BETWEEN streets, and put things on them at `height + 0.012`.
- **Graphics settings** (`scripts/core/game_settings.gd` data + presets, `scripts/core/graphics.gd` autoload `Graphics`, `scripts/ui/graphics_panel.gd` UI): Low / Medium / High / Custom and
  every option behind them, in the phone's Settings app > "Graphics..." and in the main menu's Settings. Everything applies live, no restart; saved in `user://settings.cfg` ([graphics]).
  Options: SDFGI, SSAO, SSIL, bloom ("Glow"; Environment flags), sun shadows (off/low/medium/high: atlas size, distance, softness), clouds and wind (two shader globals in project.godot
  `[shader_globals]`: `sky_clouds`, `wind_amount`, read by sky_clouds / foliage / grass_wind shaders), grass and distant forest density (`MultiMesh.visible_instance_count`, the scatter order is random so
  it thins evenly; `Graphics.register_thinnable(holder, "grass"|"forest")`), render scale (FSR below 100%) and anti-aliasing (off, FXAA, SMAA, MSAA 2x/4x; Low uses FXAA, Medium SMAA, High MSAA 4x). DayNightCycle registers the Environment and sun. Not covered (need
  a restart or a different export): the rendering method (Forward+ / Mobile / Compatibility; Compatibility has no SDFGI/SSAO/SSIL).
- **Sky, light and look** (world.tscn Environment, `day_night_cycle.gd`, `assets/shaders/sky_clouds.gdshader`, `foliage.gdshader`): the sky is a shader (gradient with
  a warm horizon at sunrise/sunset, drifting clouds lit from the sun's side, sun and moon discs, a few stars at night); DayNightCycle feeds it the time of day and its colours are
  exports of that node (`cloud_cover` too). The sky also lights the world (ambient light source = Sky) and the fog takes the horizon colour (`fog_sky_affect` 0, or the fog
  would hide the sky). Sun: warm white at noon, orange when low. Moon: icy blue. Rendering: AgX tonemap (exposure 1.1, AgX contrast 1.3), SSAO (radius 1.4, intensity 2.4),
  SSIL (radius 6), SDFGI (energy 1.3), bloom (glow, HDR threshold 1.3: only what is brighter than a sunlit white wall glows - neon, lamps, fire; to make a thing glow give it an emission energy
  of 2 or more). The sun's shadows have hard edges (`shadow_blur` 0.3). Foliage: the crown parts (green) of tree1/tree2/bush1 get the foliage shader through `Foliage` (`foliage.gd`): normals from the canopy centre
  (smooth round shading on a low-poly crown, darker underside) and a tiny sway of the outer leaves, each tree out of step. Hand-placed trees do it in `FoliageTree`
  (the script on tree.tscn); the batches (TownScenery, HillForest) get the same materials. Grass tufts are 0.2-0.45 (they were 0.28-0.6). Before/after pictures:
  docs/env_before_after/.
- **Landscape, cliffs and tunnels** (`landscape.gd`, `hill_forest.gd`, `scenes/props/tunnel.tscn`): the town's sharp border is a CLIFF wall all
  round it (a metre or two behind the invisible walls it rises 32-46 m within 5 m, with a meandering lip, rock strata and streaks painted on the face),
  with a forested plateau on top that falls away gently, and mountain ranges (`max_height` 170 m) further out. One generated mesh (a RING of
  vertices round the border, rows 0.75 m apart at the cliff and further apart outward, no collision); tune it with the exports of the `Landscape`
  node (`cliff_height`, `cliff_start`, `cliff_jitter`, `cliff_width`, `plateau_end`, `max_height`). HillForest plants about 10,500 pines on the plateau and the
  mountain slopes (not on the steep face): the full model (tree2.glb) within 80 m of you, a flat card with a picture of it further out (see "Starlit Curios" below), cross-fading. Tunnels:
  `tunnel.tscn` (CSG shell with an arched opening, lights, a shutter with a sign, runs along its local -Z) sits in the cliff foot, under the nodes
  `Town/Tunnels`; the world border has a gap where a tunnel passes. Fog density is 0.0016 (it was 0.0045) in the Environment of world.tscn.
- **Street furniture** (`scripts/world/street_furniture.gd`, shapes in `street_fixtures.gd`, no models): made at game start from
  the TownRoad nodes. Each road has switches in the Inspector: `street_lamps` (every 26 m, alternating sides, a lit panel and a pool
  of light at night, driven by the sun height), `utility_poles` (a pole every 34 m on one side, three cables with sag between
  neighbouring poles; on in the scene for EntranceStreet, HighStreet, MainRoad and IndustrialRoad), `center_line` (dashed
  centre line, off for LakeRoad) and `parking` (painted bays on the left/right/both sides; EntranceStreet has both). Things keep off
  crossing streets, the railway, lakes, the warehouse yard, buildings and props. Lamps and bays are MultiMesh chunks; poles have thin
  colliders. Hand-placed lamps: `scenes/props/street_lamp.tscn` (script StreetLamp, `@tool`, arm along local +X). If you make a
  lamp/pole model, replace the meshes in `StreetFixtures`.
- **Park** (`Town/Props/Park`, plain nodes): lawn, paths with a small plaza, 8 benches (`scenes/props/bench.tscn`), 10 trees, 4 lamps and
  a fenced "dog park" pen with a gate and sign (no dogs yet). Everything under `Town/Props` also keeps the generated vegetation off.

## Tuning numbers (all constants at the top of the scripts)
Pay and multiplier, energy drain/regen, ban length, rule count: GameState and Career.
Supervisor sight and lecture timing: Supervisor exports. Heat thresholds: SupervisorManager exports.

## Items, boxes, weight
- Every item on a shelf is a physical `WorldItem`. Aim at it (it glows), click: it goes into the open
  box you carry if there is room, otherwise into the hotbar. Q drops the selected hotbar item as a
  physics object. Shelves themselves cannot be clicked (you can stand and climb on them).
- `ItemData.size` = packing spaces (1 toothbrush, 2-3 medium, 4 toilet paper). Boxes: small 4,
  medium 8, big 16 spaces. `ItemData.weight` (kg) + box weight slow you down (Player.get_carry_speed_factor).
- Orders ask for a space budget (4-12), so they fit a box. Stock is finite per visit.

## Daily events (scripts/events, data/events)
One at most per day (about 50% of days have none). `EventRunner` (in the interior) creates the effect
node from `EventData.effect_script`; each effect extends `WarehouseEvent` and implements `_start/_stop`.
New event = a script + a .tres, no other changes.

Where they play in the current building: earthquake and dementia work on every shelf; floor heating on the three floor
slabs; rats on `WarehouseLayout.WORK_FLOOR` (the pack hall); fans on outer and `fan_walls` walls; six wrecking balls over
the walkways and towers; security beams, trampolines, overflow boxes and low gravity are placed from the work floor.

## Loading the warehouse
- `LoadQueue` (scripts/world/load_queue.gd) is a node in warehouse.tscn. Shelf creation, stocking and heavy events add small tasks with `enqueue()`; it runs ~4 ms of them per frame, so entering never freezes. Shelves fill in about a second while the player walks in. The order desk and the daily event wait for `finished`.
- Without a LoadQueue (a lone region in a test scene) everything is built at once.

## Vehicles and the bicycle

**Riding** (the bicycle, `scenes/props/bike.tscn`): **E** to get on (you move to its saddle; empty arms, no box). **W** pedal,
**Shift** stand on the pedals, **S** brake, and walk it backwards when stopped, **A/D** steer, **Space** hop, mouse looks around
(it does NOT steer; the view drifts back to the front while moving), **Ctrl** (hold) lift the front wheel, **V** view from behind,
**E** or **Q** get off (above 2.5 m/s it brakes first; E uses what you aim at instead, if there is something). **S + A/D**
at speed skids.

**How it handles** (`Bicycle`, all numbers are exports on the node): cruise 9.5 m/s (6 m/s in 1.4 s), standing on the pedals
15 m/s, 8.5 m/s² brakes; let go and it comes to a stop in about 4 s from cruise, 6 s flat out (`coast_deceleration` 2, less
downhill), hills count, and you feel each pedal stroke push. Rain: 30% less grip. It rolls up curbs to 16 cm. The warehouse door barrier (layer 4
`no_bikes`) stops it, and the lobby takes you off. Where you leave it is saved.

**Steering is like a real bicycle, tuned nimble** (export group "Steering"). A/D turn the handlebar; the bike follows its front
wheel and turns round the back one, so **standing still it does not turn** (walk it back with S + A/D to get round). At walking
pace the bar goes to full lock (`max_steer_degrees` 38); faster, it only turns as far as the tyres hold (`turn_grip` 9 m/s²
sideways: `turn_grip` 11). A U-turn from a crawl is about 3-4 m across (pedalling is held back while you turn hard); about
16 m at cruise and 40 m flat out, so brake or skid before corners. S while turning gives `brake_grip` more. Holding a turn takes off up to 20% of the top speed (`turn_scrub`). Below
1 m/s a wall does not swing the bike along itself.

**Skid** (group "Skid"): S with A or D above `skid_min_speed` (6.5 m/s) locks the back wheel: it swings out, throws up dust and
the bike comes round `skid_turning` times as fast, braking gentler than straight. Below `skid_end_speed` (4.5 m/s) it grips
again, so at low speed it never slides. Let go of S with W held after a proper skid
and you get `skid_exit_boost` (1.6 m/s) back.

**Feel of speed:** the view widens from 4 m/s up, streaks of air go past above 9 m/s, landings dip the view and raise dust
(`RideFx`, scripts/vehicles/ride_fx.gd, shared with the skateboard).

**Hop** (export group "Hop"): hold Space to crouch over the bars, let go to jump; a tap is a small hop. Measured heights: 0.2 m
(tap, standing) to 1 m (held `hop_charge_seconds`, at speed), enough for a half metre wall. In the air there is no pedalling,
braking or turning. Landing faster than 6 m/s downwards hurts (`hard_landing_speed`), faster than 9.5 m/s throws you
(`crash_landing_speed`).

**Lean** (group "Lean", looks only): `lean_amount` of the physically right lean, at most 21 degrees, and the rider's upper body
takes `rider_upright` of it back.

**Places you cannot ride** (`Vehicle.get_no_ride_place`; today: water deeper than `ride_water_depth` 0.3 m): you ride in, are put
off on the spot (keeping some momentum, `Player.bail_off_vehicle`) and the bike goes on **by itself** with the speed it had
(`Vehicle.cast_off`, group "In water"). On dry ground it would roll until too slow and topple; in water it is braked hard, tips
over and sinks to the bed with ripples. **E** on it ("Drag the bicycle out", if you can reach it) puts it back on the last good
ground; left `sunk_return_seconds` (30) on the bottom it turns up there by itself. Saving while it is sunk saves that spot. A new
kind of place is one more line in `get_no_ride_place` (plus its drag or friction in `_roll_loose`). The warehouse is not one: its
barrier simply stops you.

**The camera in turns** stays calm: in first person only 30% of the lean is shown (`first_person_lean`) and the view rolls
with a tenth of that (`camera_roll_factor`). The view follows the nose with a short delay (`Vehicle.view_follow` 18, higher =
stiffer); behind the bike (**V**) it swings round a little more lazily (`chase_follow` 8.5).

**The outside camera** (`ChaseCamera`, scripts/player/chase_camera.gd; third person on a vehicle and while thrown):
- **It has weight.** It hangs on a spring: pedalling, braking, steering and jumping move it only a few centimetres, but when
  you hit something it carries on the way it was going (up to 1.4 m, about 0.2 s) and swings back in under a second.
  Being thrown off gives it your riding speed, and your body hitting things jolts it again, less. Tuning at the top of the
  script: `STIFFNESS` (lower = longer, bigger jolt), `DAMPING`, `GENTLE_SHARE`, `LONGEST`.
- **It finds its way back** (third person on a vehicle). Leave the mouse alone and it swings behind you again, after 1.2 s
  while rolling or 2.5 s standing. Back up (faster than 0.8 m/s for half a second) and it swings in front, looking the way
  you are going; pedal forwards, or stand still, and it returns. The `CENTRE_*` and `REAR_VIEW_*` numbers are in `Player`.
- **It is solid.** It stays `RADIUS` 0.24 m clear of everything on the "world" layer, coming in at once and easing back out.
  Things without collision (leaves, bushes, flat signs) do not stop it.

**Front wheel and bumps** (export group "Wheelie and bumps"): Ctrl brings the front up (about 1 s to 33 degrees at
speed; slower and lower when slow, not at all below 1.5 m/s) and leaves less steering. The front tyre can get onto anything no
higher than its axle, i.e. half the tyre above where its bottom is: 36 cm with the wheel down, up to about 90 cm with it up.
Such a thing pops the bike up onto it with a bounce, like a ramp (more with speed), costing a little speed and no health. Up to
16 cm it simply rolls. Anything higher counts as hitting a wall (below). Too slow (under 1.5 m/s) it cannot climb.

**Hitting things** depends on the angle between your path and the surface (export group "Crashing" on the bike):
- **Flatter than 50 degrees** (`throw_angle_degrees`): a scrape. The bike swings round to lie along the wall and rolls on with
  most of the speed that ran along it; hitting INTO the wall faster than 2.5 m/s costs some health (at most 12).
- **Steeper, going into it faster than 7.5 m/s** (`throw_speed`, 27 km/h; counted straight into the surface and by how fast the bike really
  moved, slower than that it just stops): you are thrown off (5-30 health, never fatal; the bike lies there until you get on
  again). **Steeper but slower:** the bike just stops.
- Anything lower than 2.4 m (`vault_below`: a car) you are thrown OVER (`vault_up`, `vault_forward`); against a wall you fly into it.

**Being thrown** (`Player.throw_body(launch, spin)`): the body becomes a ragdoll, the camera watches from outside (the mouse
looks around; it picks another angle when something is in the way) until the body lies still (7 s at most), you climb to your
feet beside whatever you landed on, and the camera goes back into your eyes. `throw_body` also works on foot, so a moving car or
a blast can use it later. Getting up: the bones glide into the first pose of the `standing_up` clip and it plays; where the
body lies there is no room (a bench, a wall) you slide to a free spot meanwhile. Without the clip they glide into a crouch and
`crouch_up` plays (see WORLD_BUILDING.md "Characters").

**Collision** is two sets of shapes on the bike. While ridden: three upright capsules (they never lean, so handling stays
stable). Once it stands or lies still: the boxes `ParkedFrame` and `ParkedBars`, which hug the model and lean or fall with it,
so a crashed bike is clicked and bumped into where it lies (it is a low obstacle: jump over it).

**Model:** `assets/models/bicycle.glb` is posed bone by bone (`tire_front`, `tire_rear`, `pedal_left_base/tip`,
`pedal_right_base/tip`), so the wheels match the distance and the pedals stop when coasting; its `ride` clip is not played.
Optional bone `steer` (handlebar + fork + front tyre under it, the bone pointing up along the fork): if present the handlebar turns.
Today there is no such bone, so the handlebar does not move. Seat, camera and grips are markers under `Visual` in the scene.

**The rider** has no animation clips: `RiderIK` (scripts/npc/rider_ik.gd) bends the human skeleton into the vehicle's `RiderPose`
(pelvis on the seat, wrists on the grips, ankles on the pedals, two-bone IK). In first person the shoulders are moved low and back
(`Player.FIRST_PERSON_SHOULDERS`) so the headless body does not fill the screen.

**Adding a vehicle** (scooter, car): subclass `Vehicle` (scripts/vehicles/vehicle.gd) and make a scene with collision shapes as
direct children and a `Visual` node holding the model and an `Eye` marker. Shapes named `Parked...` are optional (see Collision). Override `_drive` (handling), `animate` (model parts),
`get_rider_pose` (null = body not posed), `get_eye_position`, `get_hints`. Mounting, the camera (both views), getting off,
saving, the warehouse rule (`allowed_at_work`) and the input are already done by `Vehicle` + `Player`. A car will still need:
hiding the body or a seated pose, passenger doors/seats if wanted, and its own camera numbers. Also available: `crouch_held`
(the crouch key), `chase_view` (you get on seeing yourself from behind; V is remembered per vehicle), `get_view_follow_scale`
(let the camera lag for a moment), and in `RiderPose` the way the body faces (`facing`, `head_turn`, `loose_hands`).

### The skateboard
`scenes/props/skateboard.tscn` (class `Skateboard`, a `Vehicle`). One lies on the pavement beside the bike near spawn.
One place is built for it: the **home-made park** in the field north of the barn (`Town/Props/FarmSkatePark` at x 276, z 63).
It is built to play like the "Skate" games as far as momentum, ramps and grinds go, with far simpler controls (user request):
**you only steer, crouch and jump** (plus push and brake) and the move is picked from the situation. Every move is named on
screen and scored (see "Score" below).

| Key | On the ground | In the air |
|---|---|---|
| **W** | push with the back foot (to about 9.5 m/s) | |
| **S** | drag a foot; at a standstill, step backwards. With **A/D** above 3.5 m/s: powerslide | |
| **A / D** | carve (the faster, the wider); standing still, pivot | spin while held; land with the board along your line, either end first, or you come off |
| **Ctrl / C** | tuck (less drag); through a ramp's curve it **pumps** speed | grab |
| **Space** | hold to load, let go to jump (tap 0.6 m, held about 1.1 m) | tap again: **another flip**; tap just before landing: jump again at once |
| **V** / **E, Q** | view (starts behind you) / get off (brakes first) | |

**It goes in your pocket** (user request: take it anywhere, put it down, skate there). Aim at a lying board: **E** rides it,
**Left click** picks it up into the hotbar. With it selected: **Left click** puts it down where you aim (on anything flat,
up to 3.4 m; else on the ground just in front of you), nose the way you look; **Q** puts it at your feet; **hold right
click** throws it (it lands and rolls off). So: walk or climb anywhere, put it down, E, push off. Not while on shift; it
goes in no box; clocking out keeps it (the job's things are dropped); saves keep it wherever it is.
- Any vehicle can do this: give it an `item_id` (leave `pocketable` on) and an item in data/items with `vehicle_scene` set to its scene (see
  `data/items/skateboard.tres`). In the world it is always the vehicle, never a loose item. The save lists such vehicles
  separately (`item_vehicles`: where each one lies); the one in the world scene steps aside when that list is loaded.
- The board you ride and the one in your hand are the same model, `scenes/props/skateboard_model.tscn`.

**What happens by itself**
- **Flips and grabs:** a jump picks one that fits the time in the air (`Skateboard.FLIPS`: ollie, kickflip, heelflip, two
  shove-its, varial flip, 360 flip, double flip; `GRABS`: indy, melon, nose, tail), never the same twice running. The four moves John Eagle
  teaches (varial flip, melon grab, coffin ride, Jesus pose) are never picked by themselves: they are on the arrow keys ("The Cool Kids event"). A flip is
  always finished before the ground: flips never make you fall.
- **Grinds:** in the air near the top edge of **any box-shaped static thing** (`GrindFinder`: StaticBody3D + BoxShape3D, 0.16
  to 1.4 m above the ground beside it, at least 0.7 m long, roughly the way you are going) you lock on and grind: rail, ledge,
  bench, low wall, a ramp's coping. Nothing needs marking. Jumping beside an edge up to 1.15 m high also lifts you enough
  and steers you onto it (touch A/D and it leaves you alone). Landing well in on top of a wide block is not a grind. Styles
  (picked): 50-50, 5-0, nosegrind, boardslide, crooked. It follows edges that continue. Space jumps off; hold A/D to step off.
- **Ramps:** speed trades with height. Too slow for the top: you roll back down **switch** (other foot first). Leaving a ramp
  steeper than 44 degrees (`vert_angle_degrees`) you go straight up, turn round in the air and come back down into it.
- **Manual:** landing on a low block with a drop on both sides rolls it on two wheels.
- **Coffin ride** (a lesson): hold the down arrow while rolling (over 1.8 m/s, fairly flat ground) to lie back on the board,
  feet first. It counts after a moment and is worth more the longer you stay; turning is slow, and there is no pushing.
- **Wide-angle view** (`SkateFisheye`, `assets/shaders/skate_fisheye.gdshader`): the world bulges softly as the combo's score
  grows, up to 10,000 points, then stays; it eases off when the combo is banked or lost. The HUD does not bend
  (`FULL_AT`, `MOST`).
- **Ride loop:** `ride_loop` plays while you are on the board, at one speed and loudness (**Music volume db**), and fades
  out as you come off.
- **Curbs:** anything up to 20 cm (`step_height`: every sidewalk) is rolled up. The slope of the ground is read from the
  face straight below, never from the contact with an edge.
- **Bails** (ragdoll, the board flies off on its own): riding or flying into something faster than 5.5 m/s into it (a rail,
  ledge, bench or post too, if you do not jump), or coming down faster than 9.4 m/s: a one-storey roof (4.5 m) can be
  landed, about 7 m with Ctrl held, and dropping back into a ramp is kinder still. Touching down with the board more than 45 degrees off your line
  (`spin_tolerance_degrees`) throws you too, unless you are barely moving. Something in the way of a grind makes you hop off.

**Feedback:** the pose (`get_rider_pose`: sideways stance, pushing, crouch, grabs, feet clear of a flipping board), dust off
pushes, pops, landings and powerslides, sparks and a glow off grinds, streaks of air at speed, the view widening and dipping
(`RideFx`), and the `deck_*` sounds (docs/SOUNDS.md). A jump floats a little at the top (`hang_gravity`), and a trick put
down cleanly gives a small push of speed.

**Score** (only for show; nothing reads it): each flip, grab, spin, grind, manual, powerslide, big air, vert air and drop is
named in a popup and added to the **combo** at the bottom of the screen; the multiplier is the number of tricks in it. Grabs,
grinds, manuals and slides keep adding while they last. The combo stays open in the air, on a rail or on two wheels, and for
3.4 s of rolling (the little bar): another trick in time carries it on. Then it is banked: the total counts up with a word for
it (NICE, SWEET, SICK, INSANE, LEGENDARY) and the best of the session is announced. Getting off banks it; a bail or the water
loses it. Code: `SkateCombo` (the rules), `scenes/ui/skate_hud.tscn` + `SkateHud` (the looks: move or restyle the nodes),
points and names in `Skateboard.POINTS` / `NAMES`.

**Skate ramps** (`scripts/props/skate_ramp.gd`, @tool): quarter pipe or kicker from `width`, `height`, `lip_degrees` (up to 62)
and `deck`; ride up towards its local -z. `open_frame` makes one look knocked together (separate sheets on a timber frame
you can see under; `surface`, `patch`, `timber`); what you ride is the same. Add more by copying the nodes in
`scenes/props/makeshift_park.tscn`.

**The home-made park** (`scenes/props/makeshift_park.tscn`, plain nodes): patches of old concrete and trodden earth, a big
and a small plywood quarter pipe facing each other (run along x), a door on a cinder block as a kicker, a scaffold pipe
rail, a timber beam ledge, two pallets with a sheet on top (manual pad), loose cones, tyres, barrels, a windbreak of
corrugated iron with spray paint, a hand-painted sign and some salvaged seats.

**Power cables (2026-12-22).** The cables between the utility poles can be ground. `StreetFurniture` gives every stretch
of them a narrow box on its own physics layer (7 "wires", group "wires"), so only `GrindFinder` sees them; cars, people
and the camera pass through. They hang 8.6 m up and nothing leads to them from the
ground: you have to find your own way there (a ramp, a roof). On a cable you climb
almost without losing speed, never stall (`wire_min_speed`), catch it on the way up as well as down, and whatever you
drop from it, the landing does not throw you. A grind up there is named "Wire ..." and is worth 1.5 times as much.
Tune under **Power cables** on the skateboard.

## Cars
`Car` (scripts/vehicles/car.gd, a `Vehicle`), scenes `scenes/vehicles/car_sedan.tscn`, `car_suv.tscn`, `car_police.tscn` (the SUV in
white with a light bar). Every parked car in the town, the warehouse parking lot and the police station is one of these, under
`Town/Vehicles` in world.tscn (40 cars; only the school bus is still a static prop). Each has its own `vehicle_id` (save key) and `paint`.

**Driving**: **E** to get in, **W** gas, **S** brake then reverse, **A/D** steer, **Space** handbrake (the tail steps out),
**V** first / third person, **E** or **Q** get out AT ONCE: slow (the car's real speed now, not what it was before a crash: under `ragdoll_exit_speed`, 7 m/s; so after a crash that stopped it you just step out and can run from the fire) you just step out and the car rolls on by itself; faster you are thrown off as a ragdoll in the car's direction (`Player._exit_at_once`; only cars, `Vehicle.instant_exit`; bike and skateboard still brake first). Speedometer and keys are in the hint lines.

**Handling** (exports on the node): sedan 24 m/s (86 km/h), SUV 22 m/s; reverse 6 m/s. It turns only while rolling, less sharply
the faster it goes and never more than the tyres hold (`turn_grip`), so brake before corners. Rain: 30% less grip. It climbs
kerbs (the tyre collision balls). Hitting something shakes you and does not hurt you: the car takes the damage (below); you are only hurt by the fall when you are thrown (see "Health, hits and falls" at the end). Deep water puts you out and the car sinks. Where you leave a car is saved. A parked car standing still costs next to nothing.

**Damage** (`CarDamage`, scripts/vehicles/car_damage.gd, a child node "Damage" made by the Car): the car has 100 health; hard knocks
cost `(impact-3)*3.2`, smashed props a little. Where it was hit the panels of the model are crumpled in (vertices pushed along the
hit normal, noise, capped at 0.5 m; each car gets its own copy of the meshes on the first hit); a hard hit on the nose tears the
HOOD off (the upward triangles over the engine are cut out and thrown as a loose panel, a dark engine bay shows). By health: under 60%
light white smoke, under 35% grey, under 15% black smoke, flames and a flickering light, and the engine loses power (`get_power`). At
0 it burns for 5 s and EXPLODES (fireball, smoke, sparks, light flash, the wreck jumps 2.4 m: `Vehicle.hop`). The blast (`CarDamage._blast`,
radius 12 m, weaker with distance) throws the driver (or anyone near) out as a ragdoll, and the burn costs a little (`hurt_in_crash`, up to 5, never your last health) on top of the fall; it smashes street props (Debris), throws loose items and debris (impulse), bounces and shoves other cars
(`Vehicle.nudge`) and flings people as ragdolls for 6 s (`blast(from, force)` on `Fighter` and `WalkingNPC`; anything with such a method). A charred wreck stays (black paint, no glass, cannot be entered) and is
made whole again (`repair`) when the player is 90 m away. Test it from a script with `car._damage.hit(point, normal, impact)`.

**Drifting**: while the handbrake is held at speed, or the car slides sideways (> 3 m/s), `TyreMarks` (scripts/vehicles/tyre_marks.gd,
one node under the scene, a pool of 180 Decals, each fades over its last 10 s and the oldest is reused) draws a dark stroke every
0.45 m behind each rear wheel and the rear wheels puff white smoke (CPUParticles3D from `Fx.make`).

**Not there yet**: people are not solid (you drive through them), no traffic, no fuel, headlights glow but do not light the road.

## People's skin and clothes, the creator and the mirror
Everybody is one of two bodies (male / female, same rig) with LAYERED textures on one UV atlas; looks are remembered per person and saved. New Game
starts the world at home in front of the tall mirror, with the character creator open over it (the camera glides to a shot over your shoulder, Done glides
back into your eyes and the game goes on from the same spot, behind a loading screen until the world stands); the mirrors in your flat reopen it the same way. Full description: [CHARACTERS.md](CHARACTERS.md). (The first-person body parts that only a mirror shows are on visual layer 4,
`HumanModel.MIRROR_LAYER`; cameras that should not show them leave that layer out of their `cull_mask`.)

## Apartments and the gambling flat
- The neighbourhood has standard apartment blocks (scenes/buildings/apartment_block.tscn: 6 flats, only flat 3 has an interior; the rest are locked masses).
  `Town/Buildings/Apartments/AptGamble` uses scenes/buildings/apartment_block_gamble.tscn instead: its first-floor left flat is "The Back Room"
  (slots, poker, roulette = `GamblingMachine`, red light) behind a `TimedDoor`, unlocked **Monday-Friday**. `AptSouthEast` next to it is a standard block.
  The old hand-made GamblingApartment/ClubApartment (corner shop, stairs, the Underground Club with its dance floor and the club's ground hole) were
  removed; there is no night club for now (ApartmentBuilding, DanceFloor, TownLayout.CLUB_SPOT are gone; `PurchaseCounter` is still there).
- `TimedDoor` (scripts/props/timed_door.gd): exports `venue_name`, `open_days`, `open_from`, `open_to`. Locked doors
  always open from the inside. Every TimedDoor is listed (with open/closed) in the phone's **Places** app. To add a
  venue: build a room, put a TimedDoor in its doorway.
- Phone (`scripts/ui/phone.gd`, **Esc** opens/closes it): a 340 x 590 screen with the home page showing four apps per row in a scrolling grid. The
  apps show no name: hover one and its name appears under the grid. Icons: put `assets/icons/phone/<id>.png` (ids: bank, messages, map, job,
  stats, places, quests, pause, settings, menu) and it replaces the letter on the button. Apps: Bank, Messages, Map, Job, **Stats**,
  **Places**, **Quests**, **Pause** (freezes the whole game, the phone keeps working; putting the phone away resumes), **Settings** (volume,
  fullscreen, sensitivity, saved when you leave the page) and **Main Menu** (`SaveGame.exit_to_main_menu()`: clocks you out if you are in the
  warehouse, saves, leaves). The game does NOT pause while the phone is out. It does pause while its window is not in front (Alt+Tab) and goes on when you are back (`AutoPause`, made by SaveGame; not in the menu, not while loading, and a game you paused yourself stays paused). Settings and Main Menu do not count as phone use for the supervisors.
  Every app's Back button returns to the home page. To add an app: one `_add_app(...)` line and a page in `_build_ui`.

## Loading the warehouse in slices
- Entering: WarehouseSite instantiates warehouse.tscn, takes the children out of it (clearing their `owner`, which
  makes re-adding ~15 ms faster each) and adds them through the LoadQueue in view order: walls and signs, furniture,
  second-floor slabs, storage regions (shelves, then stock), and last stocking + events. The door opens once walls and
  furniture are in. Stocking is cut into the smallest pieces: one task per shelf-grid and one per item.
  `ItemCatalog` keeps every item and its model in memory for the whole game (they used to be re-read from disk on every
  entry: a 30 ms hitch). At the start of every game the warehouse is built once behind a black screen and looked at
  from a few angles (`WarehouseSite._warm_up`), so the first real entry does not pay the one-time costs of drawing it
  (set the environment variable NO_WARMUP to skip this, e.g. in tests). Debugging: start the game with the environment
  variable LOADQUEUE_LOG set and the LoadQueue prints its slow tasks and long frames when it is done.
  Leaving: the room is freed a few ms per frame (`_destroy_sliced`), and a new one waits for that.

## Sleeping, notifications, box details
- **Sleeping** (`HomeBed`): interact with the bed -> you lie on your back, head on the pillow, looking up past your feet (`HomeBed.lying_place`,
  `Player.lie_down` / `rise`, `HumanModel.pose_on_back`, which the farmer in his hammock uses too), the screen dims and the
  clock runs at 30 in-game minutes per second. Tiredness goes (the bed's `sleep_restore` per 8 h night) and health comes back as the hours pass.
  E or a left click gets you up at any time.
- **Order results** (belt check): the signal tower at the end of the belt (`VerdictLamp`) lights green or red with a ding or a buzzer.
- **Carried box**: its details (size, space, weight, contents, bill) are listed on the right side, half transparent
  (`Box.get_detail_lines` -> `PlayerHUD.set_carry_lines`).
- Bike speeds are exports on the bike (see "Vehicles and the bicycle"). What food does is the "Meal" group in data/items/*.tres (see "Energy and meals").
- Letters: each tower is lettered A to E from its west side. Bills go X, Y, Z, each A upwards.

## Signs and labels
There is no floating text that turns to face you, and no generic "APARTMENTS"-style boards: a building only has a sign when its
name is worth knowing, and then it is a custom one (Waffle's Diner, The Crusty Loaf, The Gilded Reel...).
- **Named signs** are Blender models with 3D lettering in `assets/models/signs/` (built by `signs.py`, see MODELS.md). Place one in
  the editor like any scene, or from code with `SignModel.add(parent, slug, at, yaw)` (`SignModel.post` puts a post under it).
- **Small text that changes or comes from data** (shelf ids, prices, stock counts) is a `PaperLabel`
  (scripts/world/paper_label.gd): a Label3D on a small navy tag with a gold edge, stretched to the text. After changing `text` at
  run time call `set_paper_text()` so the tag is refitted.

## Names of people and animals
Nobody has a floating name tag. `NameSpotter` (scripts/ui/name_spotter.gd, the `CharacterName` label in hud.tscn) shows a
name above the crosshair while you aim at someone within 4.5 m with nothing solid in between. Put a node in the group `named`
and give it `get_character_name()`; animals are in `animals` already and use their node name. Metadata `name_height` and
`name_radius` fit the aim to smaller or bigger creatures.

## Sitting on benches (Seat)
`scripts/props/seat.gd` (class `Seat`, an `Interactable`) goes on the bench's own StaticBody3D: aim and press E to sit where
you aim along it; E, Space, Q or a move key gets you up. The bench runs along local x with its front at +z. Exports:
`floor_y`, `seat_height`, `seat_depth`, `half_length`, `both_sides` (backless benches). It is on the street and park benches,
the bus stops, the police station, pub, pier, lobby and house foyer benches. Sitting is only sitting: it restores nothing.
The player code is under "sitting" in player.gd (the body uses the same posing as vehicle riders).

## Doors you can open (SwingDoor)
`scripts/props/swing_door.gd` (class `SwingDoor`, an `Interactable`) shows one of five Blender leaves from `assets/models/doors/`
(panelled, cottage, shop glass, half glass, steel). With `style` = Auto each door picks a look and a paint colour from where it
stands: wide doors (1.2 m or more) get shop styles, narrow ones home styles. Set `style` / `paint` to choose yourself. E opens and E again closes; it swings away from you
and shuts itself when you walk more than 9 m away. The node's origin is the HINGE (bottom of the hinge edge), the leaf runs along +x.
Exports: `door_size`, `style`, `paint`, `locked`, `locked_text`, `open_angle`, `door_name`. A locked door says "Open the door of flat 4" until you try it, then "Locked (door of flat 4)" (see "What the player knows"); it rattles when tried. Scenes:
`scenes/props/flat_door.tscn` (0.95 x 2.05, unlocked) and `shop_door.tscn` (1.3 x 2.1, locked: the shops are empty). The American house has a front and a back
door, the apartment block a front door, the bathroom door and flat 3's door (all open) and five locked flat doors.

**No gaps round a shut door.** The leaf you see is 1.2 cm bigger than `door_size` at the hinge, the handle and the top (`OVERLAP`; the collision box keeps the exact size). Where the hole in the wall is wider than that, fill it with a lining, in the door's `Lining` group in the Inspector: `gap_hinge`, `gap_handle` and `gap_top` (metres), `wall_faces` (the wall's two faces seen from the leaf), `lining_colour`. A gap of 0.4 m or more over the door becomes a bar with a window above it (the small library). `sill` adds a wooden strip on the floor and cuts the lining at the leaf, so the room's half takes the room's light (your flat). The lining stays put when the door swings and has no collision.

## Furniture models and the player's home
Your bedroom models live as small wrapper scenes in `scenes/props/furniture/` (scale, facing, collision). `scenes/props/home_bed.tscn` is the bed with the sleeping script
(`home_bed.gd`), now in flat 3 of the apartment block (docs/BUILDING_SIZES.md). Sleeping works as before.

**Buying furniture changes the flat.** The furniture store's clerk (Marge, a `Talker`) opens a catalogue (`ShopPanel`) of `FurnitureData` (data/furniture/*.tres): floor lamp, two rugs, double bed,
sofa, coffee machine, memory foam bed, reading chair, luxury bed. `Career.buy_furniture(f)` pays, remembers it (saved) and emits `furniture_changed`; `HomeFurniture`
(scripts/props/home_furniture.gd, node `Flat3/Furniture/Owned`) listens and puts every owned piece on the Marker3D of its `slot` (`living`, `rug_a`, `rug_b`, `corner`, `kitchen`, `reading`),
tints it (`FurnitureData.tint`) and gives it collision; beds swap the model of the bed you sleep in (the best owned bed wins). A piece can improve sleep (`sleep_restore`), recovery
(`regen_multiplier`) or `max_energy_bonus`. To add a piece: a `.tres` in data/furniture, and a Marker3D with a new slot name if no slot fits.

**The player's flat is dressed.** `HomeApartment` uses its own scene, `scenes/buildings/apartment_home.tscn`: it inherits `apartment_block.tscn` (the other blocks keep using
that one, unchanged) and only changes `Flat3`. The old kitchen, bathroom and floor models are hidden there but keep their collision; everything new is under `Flat3/Dressing`,
a `NearOnly` (26 m, no shadows), so it costs nothing from across town. `Shell` (plank floor, tiles, striped wallpaper, skirting, cornice, radiators),
`KitchenUnits`, `Bathroom` and `Pictures` are fitted to the room and stay at (0, 3, 0); the rest are loose props you can move or delete. `Dressing/Solid` holds the boxes
for the pieces you bump into. The pictures share one atlas (`assets/textures/flat/flat_art.png`, material `flat_art.tres`). The TV shows `assets/textures/art/tvscreen.png`.
The slots of the bought furniture moved so that all of it fits at once: the sofa faces the TV, the rugs no longer overlap, and the reading chair stands by the front windows
(it used to block the bathroom door, and everything together cut the door off from the bed). Leave the floor in front of the tall mirror and the bed's open side free: the character
creator and the intro use them. Sources in `RAW/Phantoss/blender_scripts`: `flat_art.py` (pictures), `flat_props.py` (models), `flat_scene.py` (wrote the scene once;
running it again throws away changes made in the editor, and `flat_props.py` those made to the models in `assets/models/flat/`).
The bathroom is only for show: its door is a `SwingDoor` with `stands_open` (degrees; nobody can use it) and its mirror has `works` off (plain glass, nothing is drawn for it). Its window is covered by a blind that stays down (`BlindBath`, `BlindBathSheet` under `Flat3/Dressing`; so `back_windows` on `Daylight` is empty: no sun comes in there).

**Light in the flat** (`HomeFlat`, scripts/world/home_flat.gd, node `Flat3/Daylight`). There is one bulb, in the middle of the room, worked by the two `LightSwitch`es (by the front
door and by the bed). The four windows have a `HomeCurtain` each (scenes `curtains_long`, `curtains_short`, `window_blind` in `scenes/props/home/`; E opens and closes). Outdoors the sky lights
everything evenly, walls or not; in the flat an ambient-only `ReflectionProbe` replaces that with what comes in through the windows (sun height, weather, how open the curtains are) plus the bulb. Each window
also has a weak soft spot light. **The sun in the room** is a light of its own (`_beam`, a spotlight 60 m away, so its rays are parallel): it follows the clock (the moon at night), leaves sharp window
patterns on the floor and furniture throws hard shadows in it. The town's sun leaves the rooms out, houses and trees across the street do not block the beam, and it never stands higher than `BEAM_HIGHEST` (40 degrees),
so the patches stay long. What it shines through are invisible paper-thin walls with window crosses (`front_windows`, `side_windows`, `back_windows`, `window_heights` on `Daylight`: change them when you move a window).
A closed curtain makes its window light-tight. Strengths are exports on `Daylight` (`sun_energy`, `moon_energy`, `window_energy`, `day_ambient`...). The rooms are on visual layer 14 and the outer walls on 15, so the
stairwell's lamps do not shine through the wall. The moon has no shadows either, so it leaves out the rooms and, on layer 16, your doors and the door frames (they still get the stairwell's lamps on their other side). While you are inside, the moon also leaves out the outer walls, and your shut front door counts as part of the rooms.
You and what is in your hand move to layer 14 while you are home. The switch and the curtains are not saved.
**The TV** (`TvScreen` on `Flat3/Dressing/TvPicture`): the picture glows and throws a faint wavering light without shadows; change the picture with the material's texture, then `brightness` until it glows but stays readable. E on the TV turns it on and off (`TvSet`, scripts/props/tv_set.gd; not saved, like the lamp). With lamp and TV off and the curtains closed only the alarm clock and the toy robot's eyes still glow.

**The wall clock** (`WallClock`, `scenes/props/home/wall_clock.tscn`) shows the game's time; the hands move every in-game minute; every fifth one it ticks (`TICK_EVERY`, `clock_tick`), heard only while you are in the flat (`HomeFlat.is_home`).

## Sidewalks and poles (changed)
- **Sidewalks are nodes of the scene**: each piece is a `Sidewalk` (scripts/world/sidewalk.gd, a Path3D tool script) under
  `Town/Sidewalks` in `world.tscn` (37 of them). Select one and drag its points, move or delete it, or make a new one (add a
  Node3D with the script, then add points). `width`, `kerb` (which side has the kerb stone) and `smoothing` (rounded corners)
  are in the Inspector. The paving repeats along the length instead of stretching, so one long straight piece is fine. They do
  NOT follow the roads any more: after moving a road, move its sidewalks too. Top 8.7 cm over the ground (the player's
  `step_height` rolls over it). Plants and lamps still keep a strip beside each road free (`TownScenery.SIDEWALK_WIDTH`, `StreetFurniture.LAMP_SET_BACK`).
- **Utility poles** (`StreetFurniture`, still generated): a pole is only built when it can be joined by cables to a neighbour (runs of one pole are dropped), and stands 2.7 m behind the road
  edge, behind the sidewalk.

## The phone map (top-down picture) and the sideways phone
`scripts/ui/map_view.gd` (`MapView`) shows a real orthographic top-down picture of the town. It is taken ONCE, the first time the map app opens (`ensure_snapshot`, about 16 frames):
a temporary SubViewport shares the game world, a camera looks straight down at each of 4 x 4 tiles of `MAP_RECT` (the buildings and trees have a 330 m visibility range, so one
camera high above everything would see nothing at the corners), drawn unshaded with no fog or sky so it looks the same at any time of day; the tiles are stitched into a 2560 px image. The picture (`MAP_RECT`) is the town plus about 90 m of the cliff-top forest round it, and the view always fills the control
with it and cannot be dragged past its edge, so the end of the world never shows as an empty strip (the old square view left dark-green bars at the sides).
The camera must not use physics interpolation (the project turns it on): it would glide between the tiles and the picture would not fit together.
It is never refreshed (a new scene = a new map); only the player's arrow, the area names and the place icons are redrawn, and only when the player moves or turns. While the picture is
being taken the old drawn schematic (from `TownLayout`) is shown. Tuning: `TILES`, `IMAGE_WIDTH`, `CAMERA_HEIGHT`, `ZOOM_MIN/MAX/STEP` at the top of the script.
**Zoom and move**: mouse wheel over the map zooms about the cursor (x1 to x6), dragging with the left button moves the view, and the bar has `-`, `+`, `Me` (zoom in on you), `All` (the whole town)
and `Back`. There is a scale bar and no legend text. `MAP_RECT` is `Rect2(-150, -185, 600, 575)`: the town plus 90 m all round (so the new hills show).
**Place icons** (`scripts/ui/map_places.gd`, `MapPlaces.LIST`, about 41 places): a round coloured badge with a white drawing (`assets/icons/map/<id>.svg`, 37 original icons; drop a
`<id>.png` next to one to replace it). Each place has a zoom level at which it appears (1.0 = the main ones: warehouse, flat, clinic, pizzeria, car dealer, station, gas station, bank, police,
diner, theatre, gambling flat, pier, church, farm, school, fire station, tunnels...; 1.7 shops and parks; 2.2 small things), and names a scene node or a fixed spot (`resolve()` skips nodes
that do not exist, so a removed building just loses its icon). Badges that would overlap are left out in list order. The name shows when the mouse hovers over a badge. Add a place = one line in `LIST` (+ an icon).

**Sideways (landscape) phone** (`scripts/ui/phone.gd`): a page with the meta `landscape` (`page.set_meta("landscape", true)`) makes the phone turn. Opening it plays a quarter turn
(`TURN_SECONDS`): the upright phone rotates counter-clockwise, grows and moves to the middle of the screen, then the wide layout takes over (HEIGHT x WIDTH times a scale that fills about
84% x 88% of the screen, the return button on the right) and the page fades in. Back, another page or putting the phone away turns it back (`_turn_to`, `_put_away`, `_apply_pose`). The
bezel and margins grow with the phone, so the turn and the wide layout look the same where they meet. The Map is the only sideways app so far.

## Road blocks, asphalt and decals
- **`RoadBlock`** (`scripts/world/road_block.gd`, scenes in `scenes/props/roads/`): one chainable piece of road. The child `Model` (the .glb) only supplies geometry; the script builds the visible copy itself
  (hidden `Surface` node, never saved): it puts the asphalt on it, puts it on visual layer 2 and, when `mirrored` is on, flips the mesh sideways (a reversed copy: negative scale would render black). Every piece
  is 6 m wide, starts on local z = 0 (middle of the start edge = `start_point`) and runs towards -Z. `end_point` and `end_turn_degrees` (positive = left) say where the road leaves. `snap_after(previous)` puts
  a piece exactly on the end of the previous one (in the editor: the "Snap to previous piece" button on the node). Checked: a ring of 4 corners + 4 straights closes with a 0.000004 m gap, S-curves chain flush.
- **Asphalt** (`assets/materials/asphalt.tres`): grey with a tileable fine grain (generated: `asphalt_albedo.png`, `asphalt_normal.png`), world-space triplanar, so the UVs of the models do not matter and the
  texture is the same on every piece. `TownRoad` (the current box roads) uses it too.
- **Decals** (`scenes/props/decals/`): `manhole_cover` (your texture + normal), `tire_tracks` (two wheel tracks, long axis along -Z), `asphalt_damage` (a 4 m patch). Tire tracks and damage need an albedo/alpha
  mask because a Decal blends its normal map with the albedo's alpha: `decal_tire_tracks.png` and `decal_asphalt_damage.png` are derived from your normal maps (script in the scratchpad, easy to redo). The
  road decals have `cull_mask = 2` and the road surfaces are on visual layer 2, so decals land on the road only: not on grass, sidewalks, people or cars (those stay on layer 1). Distance fade 45-60 m.
  `Town/Props/RoadDecals` holds 38 of them (18 manholes, 8 tire tracks, 12 damage patches), all plain nodes to move or delete in the editor.
- The texture import flags for your normal maps were set (normal map on, VRAM compression, mipmaps); the .png.import files record it.

## Items with models
`data/items/*.tres` are loaded automatically (ItemCatalog), so a new `.tres` is stocked on shelves, ordered and sold with no code.
Items with a real model so far: the bars and whey powders, the pills, and the soda can (`soda.tres`, assets/models/sodacan1.fbx,
`model_scale` 0.0325: the FBX is 3.7 m tall, the can is 12 cm; it has no colours yet, only white/grey). Toothpaste still uses its
placeholder box (there is no toothpaste model in assets/models yet).

## Shelf labels and where the regions stand
- A shelf label shows only the shelf's position ("ZD 03 03"), never the product: checking that it is the right item is the player's job
  (`Shelf._refresh_label`). Orders still say what to pick and where.
- The shelf regions are `StorageX`, `StorageY` and `StorageZ` in warehouse.tscn, west to east in the north half of the hall.

## Ground normal maps (bumps without colour)
All are world-space (triplanar: no UVs, no stretching) and set by `TerrainDetail` (scripts/world/terrain_detail.gd: the tile size in metres
and the strength of each are constants at the top). Imported as normal maps with compression and mipmaps.
| Surface | Texture | Where |
|---|---|---|
| main grass | sparse_grass_nor_gl_1k + grass_albedo.png (a generated soft colour mottling: dry/lush patches, 6 m repeat) | the town's ground, the field patches, the terrace blocks, the lake banks (the 7 green materials in world.tscn have the values set by hand) |
| hills and cliffs | rocky_terrain_normalGL | the Landscape (strongest on the cliff faces) |
| beach sand, lake cliffs | gravel_floor_02_nor_gl_1k | the sand by the beach lake and the rock of the lake banks (`LakeBasin`) |
| pedestrian paths | concrete_rock_path_nor_gl_1k | the park paths (the sidewalks have their own generated paving, `Sidewalk`) |
| farm tracks | mud_cracked_nor_gl_1k | `TownRoad.dirt` roads: sandy colour, no lamps or centre line |
Farm tracks (5 `TownRoad` nodes with `dirt` on, under Town/Roads): FarmTrackNorth and FarmTrackMiddle leave the main road along the
hedgerow rows between the fields (z -35 and z 45.6), FarmTrackBarns goes up to the north barns, FarmTrackEast runs down between the
fields to the south barn, and FarmTrackBarn2 branches off to the middle barn. They are 3.4 m wide and lie 2 cm above the ground so they
show over the field slabs. Move or add them in the editor like any road (tick `dirt`).

**The ground slab is rebuilt at start** (`TownBuilder._build_ground` cuts the lake and club holes out of it): the pieces now use the slab's OWN
material from world.tscn. Before, they got a plain colour, which is why the ground looked fully green and flat whatever you set on the
Ground node. Edit the grass on `Town/Ground`'s mesh material.

**The suburb is gone:** the stub American houses were replaced by the new houses (docs/MAP.md). `scripts/world/terrace_block.gd` still exists as a tool for hills.

## Events: what changed (all in scripts/events, scripts/player/player.gd)
- **Combinations:** an event day is now a mix of 2 (or 3) events 40 % of the time (`Career.random_combo`, `EventData.combo`): a made-up
  `EventData` whose `combined` list runs all parts at once (`EventRunner` starts each effect). The old Workplace Safety Training event was deleted.
- **Demolition:** 6 wrecking balls (`wrecking_ball_event.BALLS`) hang on chains long enough that the ball's bottom sweeps 30 cm above the floor
  (the ceiling went up to 8.5 m, so the old 4.9 m chain was out of reach). The hit is tested against the real player capsule (sphere vs capsule,
  `Pendulum._hit_direction`): violent knockback, camera shake, red flash, hit points drop to 5, then the knock-out (`GameState.knockout_health`
  is what you wake up with, set by the event).
- **Falling over:** knock-outs play `Player.fall_over()` (the camera drops to the floor and tips onto its side, random side),
  you wake up lying outside and `get_up()`.
- **Earthquake:** the shake lasts 1 s (`add_shake(amount, seconds)`); every shelf item within 32 m (nearest 650, 90 per frame) is un-frozen and thrown
  up and sideways, and 6 stacks collapse. (Shelf items are frozen; walking or jumping on shelves does not move them, by design.)
- **Emergency Floor Heating:** 1.5 s on the floor fills the heat; the orange screen glow (assets/shaders/screen_effects.gdshader, `Hud.set_heat`) replaces
  the bar. Full heat burns 16 hit points per second (no more instant knock-out; at 0 hp you are knocked out and wake with 8 hp). Heat cools off the floor.
- **Floor waxing:** grip 0.03 (was 0.1): you build speed slowly and slide metres.
- **Exercise hour:** 16 trampolines + 16 treadmills, 70 % in the shelf aisles (lined up with the aisle). Loose items bounce on trampolines and
  ride on treadmills. The loading belt (`ConveyorBelt`) carries the player standing on it the way the boxes go, at the belt speed.
- **Security lasers:** each beam runs between two solid surfaces (ray cast both ways): 6 west-east, 6 north-south, 5 upright floor-to-roof;
  any direction is tested segment-to-segment against the player's capsule.
- **Ventilation:** 9 `FanZone`s bolted to walls (a ray from inside a room finds a CSG wall), turned 20-45 degrees sideways and tilted 10-35 degrees.
- **Player feel:** a walking camera bob (`STEP_LENGTH`, `BOB_*`); crouching in the AIR pulls the feet up (the body moves up by the height
  difference and the camera height follows, so the camera does not drop) and standing up in the air lets them down again.

## Pushing items, crouching in the air (changed)
- `Player._push_items` now queries with the body's real collision capsule (+4 cm skin) instead of a sphere in front of the feet: only an item
  that touches the body is pushed, so brushing a boltless shelf from the side no longer moves its items. A shelf item the body touches is woken
  (`WorldItem.release`) and becomes a normal physics item; shelf items nobody touches stay frozen (they are frozen for speed: thousands of
  free bodies cost too much), which is why items you place by hand have physics at once and shelf stock does not.
- Movement speeds are matched to the animation clips so the feet do not slide: walk 1.8 m/s (the 24-frame `walk` clip's feet move at 1.2 m/s, played 1.5x), sprint 4.5 m/s (the 24-frame
  `run` clip: 1.1 m/s, played at most `run_max_playback` 2x = 2.2 m/s, so the feet slide at 4.5: a long cycle for a run; a shorter cycle with a longer stride would fix it), crouch walk 0.9 m/s (`crouch_walk`: 0.85 m/s). The run clip plays above `run_from_speed` 2.4 m/s. Guarding halves the speed. When a clip changes, change `HumanModel.walk_stride_speed` /
  `run_stride_speed` / `crouch_stride_speed` and these.
- Crouching in the air only pulls the legs up: the slower crouch walking speed applies only while standing on the ground, so the air speed is kept.

## Talking to people (dialogue bubbles, Talker, ShopPanel)
- `DialogueBox` (scripts/ui/dialogue_box.gd, built by the HUD as `hud.dialogue`): a speech bubble at the bottom of the screen. `begin(speaker, player)` freezes the player, shows the mouse and turns
  the view to the speaker; `say(name, words)` types a line (click, Space, Enter or E = next); `ask(name, words, options)` shows the answers as buttons INSIDE the same bubble (or keys 1-9) and returns the
  index; Esc ends it. `await` both. Something bigger than a line opens its own container: `ShopPanel` (`hud.shop_panel`, `await open(title, provider)`) is a list of goods with
  a Buy button, redrawn when the bank changes; the dialogue bubble hides behind it and comes back when it closes.
- **Voices** (`SpeechVoice`, scripts/core/speech_voice.gd): the words appear at 32 letters a second (`LETTERS_PER_SECOND`; a short breath after commas and full stops) and every vowel plays the sound of that
  vowel from `assets/audio/voice/<voice>/` (`..._a`, `_e`, `_i`, `_o`, `_u`); after 4 letters without one a random vowel fills the hole. Every person has a pitch of their own (from the name), every sound a random
  one around it, and the line falls at the end or rises for a question. `VOICES` says which voice each body uses (male1, female1). Silence at the start of a file and its loudness are measured and evened out,
  so a new recording needs no preparation. Nora speaks the same way in the opening. The first click on a line shows all of it and stops the voice.
- **On the phone**: `begin(null, player)` is a conversation with nobody in front of you (Esc hangs up).
- **Bubble looks** (`DialogueSkin`, scripts/ui/dialogue_skin.gd; drawn and animated by `BubbleArt`, scripts/ui/bubble_art.gd): `standard` (cream, blue name tag that rides on the top edge, a lopsided wobbly body that breathes (`Shape.WOBBLY`, no sparks),
  a blue arrow that bobs when the line is finished), `red` (dark, jagged outline that boils, flickering lightning) and `glitch` (dark, wobbling outline with a colour fringe, scan lines, flashing bars, a hooded
  silhouette on the left that slips sideways). Every bubble pops in and bounces a little on each new line. `dialogue.begin(speaker, player, &"red")` picks one for a conversation, `dialogue.set_skin(&"glitch")`
  switches mid-conversation, a Talker has the export `bubble_style`. A new look without code: save a `DialogueSkin` resource as `data/dialogue_skins/<name>.tres` (it wins over a built-in of that name).
  Only `standard` is used so far; `red` and `glitch` wait for their content (use "???" as the name).
- **Facing**: while the bubble is open the player's view eases onto the speaker's eyes every frame (`Player.face_point`, `get_eye_point()` on the speaker), and a Talker turns its body to the player and its head
  follows (a `LookAtModifier3D` on the Head bone, `HEAD_FORWARD_AXIS` 4 = +Z, checked on screen), then it turns back to where it stood.
- `Talker` (scripts/npc/talker.gd, scene `scenes/npc/talker.tscn`): a person you can talk to. Exports: `person_name`, `role`, `shirt`, `pants` (dressed through `CharacterRegistry`, persistent), `greeting`,
  `small_talk`, `farewell` (lines), `goods` + `prices` (sold through the panel; the price falls back to the item's own), `sells_furniture`, `open_shop_right_away` (the diner's cook opens the menu after the greeting),
  `buy_stat` (extra `Stats` key counted per purchase). It refuses to sell while you are on shift. A subclass adds answers by overriding `_extra_answers()` (`ClinicNurse`: treatment for $25).
  Talking counts `talks`; buying counts `shop_purchases`.
- Who stands where: Earl (cook, Waffle Diner: waffles, burger, fries, milkshake, coffee, apple pie, soup, soda), Rosa (baker, Bakery: bread, croissant, donut, coffee), Marge (furniture), Nora (pharmacy),
  Gus (market), Hank (hardware), Old Finn (fishing), Coach Dee (sports), Wren (library), Ines (bank), Officer Park (police), Nurse Odile (clinic). The chat lines teach the game's rules
  (three different meals, sleep, rent) in the Company's dry tone. The shops with click-to-buy stands keep them; the person is there to talk to.
- The nine new meals (data/items: waffles, burger, fries, milkshake, coffee, apple_pie, bread, croissant, donut) have Blender models in assets/models/items (makers in RAW blender_scripts/items.py) and are
  `edible` with meal numbers; `warehouse = false` keeps them out of the boxes. The Bakery is now open (glass front, unlocked door, lights, counters).

## Achievements and the phone app
`Achievements` (autoload, scripts/core/achievements.gd) is a list of everything the game lets you do, in groups (Getting around, Work, Fighting, Food and health, Town life, Fun and games). It doubles as the
developer's overview: an entry is `{id, group, title, text, stat, need, planned}`. It unlocks by itself when `Stats` reaches `need` for its `stat` (every `Stats.add/set_max` calls `on_stat`), so a new thing to
do is one line in `_define_all()` plus one `Stats.add(&"key")` where it happens. Every daily event gets its own entry (`event_<id>`, counted by `Career.count_order_for_events()` when a correct order is shipped
that day). `planned = true` marks things not built yet (minigolf, real fish, dancing): they show "Coming soon" and do not count towards the total. Saved with the game.
No on-screen toast (no narration on the HUD): the phone's **Achievements** app has a red dot while something unlocked has not been looked at, and a NEW tag on those rows.
The hooks: `GameState.eat`, `Player.enter_vehicle`/`sit_down`/swimming, `PunchCombo` (punches, knock-downs), `Fighter._die` (fights won), `Skateboard` (ollies), `Bicycle` (boosts), `Inventory` (glasses),
`Atm`, `ClinicDesk`, `HomeBed`, shops and talkers.

**Phone icons**: every app's icon is `assets/icons/phone/<app id>.svg` (or `.png`, which wins) from Lucide (ISC licence, see assets/icons/phone/CREDITS.md) on a coloured tile (`Phone.APP_COLORS`).

## Shops, clinic (new)
- `ShopBasket` (extends `ShopStand`): the market's produce basket (grocery_basket model, `basket_scale` 0.27).
- `ShopStand`, `Atm`, `ClinicDesk`, `WaterWell` (scripts/props): all `Interactable`s that build their own box. Buying needs a free hotbar slot and money
  (`GameState.spend_money`); eating (E) now also heals (`ItemData.health_restore`).
- **Goods too big for a pocket** (`ItemData.delivered`, the bicycle): the stand shows it from the side and, when you
  buy it, stands it outside at the stand's `delivery` node (a row of `DELIVERY_PLACES` 4, `DELIVERY_GAP` 0.8 m apart).
  Every place taken: not sold, nothing is paid. A bought bicycle is `scenes/props/bike_bought.tscn`: it has an `item_id`,
  so the save lists it, and `pocketable = false`, so it cannot go in the hotbar. The free bike near spawn is still there.
- `ShopStand.display_turn_degrees` turns the goods on the stand (bats lean back, the golf club lies across, skateboards stand up).
- **Balls** (`ItemData.ball_bounce` above 0: basketball 0.8, golf ball 0.65): dropped or thrown they have a round
  collider, roll and bounce (`WorldItem._setup_ball`). The bat and the golf club are weapons and the club hits the
  golf ball ("Usable items and stance"). The sports shop sells the club where the tennis racket was (the racket item
  is kept for older saves; it is an ordinary item).
- Fainting (energy) and knock-outs (wrecking ball, burning floor) wake you up in the clinic ward: `WarehouseSite._wake_in_clinic` finds the node in the group
  "wake_spot" (without one it uses `wake_position`). Being caught by a supervisor still throws you out at the warehouse door.
- The shore is open: people walk in; a vehicle ridden in loses its rider and sinks ("Vehicles and the bicycle").
- **Bends and junctions**: `TownRoad.bend_radius` (15 on the realigned streets, 30 on MarketLane) makes every corner of the line
  a true arc of that radius; move the points in the editor and the arcs follow (a point too close to its neighbour gets a
  tighter one). `Town/RoadCorners` (`RoadCorners`, scripts/world/road_corners.gd) fills the inside corner of every junction
  with asphalt at a 6 m kerb radius (3 m at driveways) and draws the island of any road named `Roundabout*`; after moving
  roads press **Rebuild the corners**. The sidewalks are separate nodes and do not follow by themselves.
- `TownRoad.dirt` tracks: FishingTrack leads to the fishing shop. The building generator (make_town_buildings.py, townlib.py) is not in the project: ask for a
  regeneration, or edit the scenes by hand.

## Water (wading and floating)
- `Water` (scripts/world/water.gd, static): `level()`, `is_water(Vector2(x, z))`, `depth_at(position)` (0 when dry), `splash()`, `ripple()`.
- The player (`Player._update_water`, export group "Water"): wading slows you (down to `wade_speed_factor`); no jumping from 0.6 m of
  water, no crouching from 0.4 m. Deeper than `float_depth` (1.35 m) you float with your head out at `swim_speed` (Shift: 1.5x, uses
  energy like sprinting). No swim animation yet (`HumanModel.floating` keeps the walk / idle clips). The camera under the surface gets a
  blue wash (`HUD.set_underwater`).
- Loose items float on the surface (`WorldItem._float_in_water`), so nothing dropped in a lake is out of reach.

## Fishing
Works like Minecraft's: cast, wait, and click when the float is pulled under. There is no screen part and no minigame.
- Select the fishing rod (fishing shop, $45) in the hotbar. **Left click** (or right click) throws the float where you are
  looking: look up for further. It floats on water; on anything else it just lies there.
- After `wait_min`..`wait_max` seconds (4-13, sooner in the rain) a **shadow swims up to the float**, throwing up drops, and
  then **pulls it under** with a splash; the rod bends. **Click within `bite_window` (1.1 s)** and the catch flies out of the
  water into your hotbar. Too late: it lets go and the wait starts again. A click at any other time reels in an empty line.
- You can walk about with the line out; it comes in by itself beyond `line_length` (24 m) from the float. Q reels in first,
  another hotbar slot puts the rod away, swimming too. A full hotbar blocks casting. The rod is never thrown away.
- Code: `Fishing` (scripts/fishing/fishing.gd, a child node of the player) draws the rod, line, float, shadow and spray and
  poses the arms. Tuning: its inspector groups "Casting", "Biting" and "Holding" (where the rod and shoulders sit in front of
  the eyes; the arms are IK on top of the clips, `ArmIK` + `RiderIK.hold`).
- **Catches, four tiers:** common, rare, epic, legendary (`FishingCatches.TIER_ODDS` 64 / 25 / 9 / 2 %). Each tier has ONE fish and ONE trash
  item, 50:50: common perch / tin can, rare trout / boot, epic carp / old phone, legendary koi / watch (`data/items/fish_*.tres`, models
  `assets/models/items/fish_*.glb`; the bin pays for all of them: perch $6, trout $16, carp $45, koi $140). Rain adds a little luck.
- **Every fish has a size** (`FishSizes`, scripts/fishing/fish_sizes.gd). Plain ones are 30-60 cm. A catch is that size times a rolled
  factor that gets exponentially rarer: 2x or more 37 %, 4x 13 %, 8x 4.5 %, 16x 1.5 %, 33x 0.5 %, at most 25 m. With the first rod 10 m or
  more is about 1 catch in 280, 20 m about 1 in 860. The shadow in the water already shows how big it is.
  - A sized fish is its own item: id `fish_koi@8.0` ("Moonfin Koi 4.8 m"), made by `ItemCatalog.find` / `ItemCatalog.sized`. So the hotbar,
    wardrobe, campfire, dropped things and saves keep the size by keeping the id. The model is that much bigger in the hand and in the world;
    the hotbar picture is always the plain fish.
  - Price grows a little faster than length (perch 30 cm $6, 2.4 m $66; koi 60 cm $140, 4.8 m $1530, 20 m $7887).
- **The catch flies out of the water at its real size**, on the line, over the rod into your hands (longer flight for big ones).
- **Raw fish slap** (left click, `MeleeUse` made by `FishSizes._slap`): longer = more reach, damage and push, and more energy. 30 cm: reach 2 m,
  damage 5, energy 2. 4.8 m: 6 m, 32, 8. 20 m: 19 m, 123, 31. The long ones sweep: everybody in front in the open is hit, and cars and props too.
  Hold right click throws. A fish longer than `Player.LONG_ITEM` (0.8 m) is laid down in front of you and refused where there is no room.
- **Cooked fish** (`data/items/fish_*_cooked.tres`, "Grilled ...") are food and cannot slap. A bigger one is a better meal, up to 2.5x.
- Achievement "The big one": a fish longer than two metres. Dev app: "Give a 1 / 5 / 20 m koi".
- **Rods** (`ItemData.rod_tier`) shift the odds towards rarer tiers a little (`ROD_SHIFT`): the Old Rod $45, Angler's Rod $120, Master Rod $320,
  Legendary Rod $800, all at Old Finn's (a `Talker` with `goods`). A legendary catch goes from ~1.9 % with the first rod to ~4.8 % with the best.
- **Trash collection** (`scenes/props/trash_collector.tscn`, `Town/Props/TrashCollector`, left of the fishing shop door): click it to hand
  in all the trash in your hotbar, or throw / drop a piece into the bin.
- The rod in your hands is `scenes/props/fishing_rod_view.tscn` (the model plus a `Grip` marker; `FishingRodView` bends it from the
  `Bend` clip and turns the reel from the `reel` clip); the rod lying in the world or on the shop stand is
  `scenes/props/fishing_rod_item.tscn`. The float is `scenes/props/bobber.tscn` (placeholder box); sounds: docs/SOUNDS.md.
- Stats app: pieces pulled out, handed in and the money (`trash_fished`, `trash_handed_in`, `trash_money`).

## Farm animals
Three placeholder animals stand still by the barn, built from boxes and balls: **Wilson** the chicken, **Juan** the horse and
**Jimothy** the raccoon (`scenes/animals/*.tscn`, placed as `Town/Props/Wilson`, `Juan`, `Jimothy`; group `animals`). No
interaction or animation yet. To give one a real model, replace what is under its `Model` node (it faces -z); `Body` is its
collision box.

## Fighting (bare hands)
- Combat mode: HOLD the right mouse button with empty hands (nothing selected in the hotbar, no box carried, not on the bike, not busy):
  the guard goes up (the `guard` clip, arms raised; they fade up/down in 0.14 s), you walk at half speed and cannot sprint. While it is held, a
  left click throws a jab (`PunchCombo`, scripts/player/punch_combo.gd): jab_left, jab_right, jab_left... (restarts with the left jab after
  1.1 s without a click; click during a jab to chain the next as soon as the fist has landed). Damage 8 and stance damage 4 each. Let go of the right button
  and the arms come down: left click is the normal interact again and throws nothing. With an item selected the right button still charges a throw.
  The impact time of each jab (0.21 s in) is the `impact` field of `ATTACKS`.
- The guard and the jabs are arm-only clips played on `HumanModel`'s second AnimationPlayer (the upper-body layer: `set_guard()`,
  `play_upper_action()`, `upper_finished`), on top of idle/walk, so the legs keep walking with the guard up. While guarding the player's body
  The player's body is at the camera (no offset). What of it you see (`HumanModel.first_person` and `holding_item`; hidden
  parts still cast their shadow): in first person the lower body and arms, only the lower body while something is held (a box,
  the selected hotbar item, the fishing rod); in third person and while thrown all three parts (`upperbody`, `arms`,
  `lowerbody`). What you hold is drawn only once the view is really back in your eyes (`Player.hands_in_view()`: not while
  riding, thrown, getting up or flying back from an outside view), and the body stays whole during that flight back.
- **Everybody can be fought** (`Combatant`, scripts/npc/combatant.gd, a child of every `WalkingNPC` and every `Talker`): people have a solid capsule body
  (layer 64 `Combatant.PEOPLE_LAYER`, the player's mask includes it; cars still only knock the walkers down by distance) and 60 health. A punch shoves them, makes them ANGRY
  (`set_guard(true)`: they raise their fists) and they chase you at 2.7 m/s and jab back (6 damage, halved while your guard is up, `Player.take_punch`). Shopkeepers and other
  talkers fight from their post (`mobile = false`) and refuse to talk while angry. They calm down when you are 32 m away, in a vehicle or down. At 0 health they ragdoll
  (an ambulance comes), count as `fights_won` and get up again after 25 s. If YOU reach 0 health in a fight you are knocked out like at the warehouse (`GameState.knocked_out`, clinic).
- The target is the nearest `Fighter` (group "fighters", `Fighter` and `Combatant` alike) within 1.8 m and 55 degrees in front of you. `Fighter` (scenes/npc/fighter.tscn,
  60 health): a jab shoves it, a knock-down (no attack knocks down right now, the old hook is gone) plays `knocked_down`, it lies 0.6 s, then `HumanModel.align_for_stand_up()` moves it so
  `standing_up` starts where the body lies and it gets up. Health 0 = ragdoll; it gets up again at its start spot after 25 s (`revive_seconds`).
- The four practice dummies were removed from the world (the `Fighter` scene and script stay for later opponents).
- Not done yet: no kick (the clip `kick_left` is in the library), no hit sounds for the fists.

## The wardrobe at home
E on the wardrobe in your flat opens `StoragePanel` (scripts/ui/storage_panel.gd): 24 places above, your hotbar below;
click something to move it across; Close, Esc or E shuts it. The contents are `HomeStorage` (autoload, item ids), saved
with the game and empty on a new one. Only the wardrobe under the node `HomeApartment` opens (`HomeWardrobe`, set on
`Flat3/Furniture/Wardrobe` in apartment_block.tscn). Items with `no_storage` (the pizza box) stay in your hands.

## Usable items and stance
**Usable items.** `ItemData.use` (an `ItemUse` resource, scripts/data) is what a left click does with the item in your
hand instead of putting it down. Its `make_action()` returns a `HeldAction` node (scripts/player/held_action.gd) that
the player adds while the item is selected: it takes the clicks (`wants_click`), moves the hand (`hand_pose`), slows you
(`speed_factor`) and names itself in the hints. Something you click to use (a shop stand, a loose item) still comes
first. A new function = a new `ItemUse` + `HeldAction` pair and a `use` on the item. Right click still throws, Q drops.
- **Swinging** (`MeleeUse` + `SwingAction`): click for a quick swing, hold to wind up (bar under the crosshair) and
  let go for a harder one. Everybody within `reach` and `cone_degrees` is hit; a car in front is dented and loses health;
  light street props (those a car breaks at `smash_limit` m/s or slower: signs, bins, cones, bushes, barricades) go
  over. Costs energy. `bat_hits` unlocks the "Batter up" achievement.

| | damage (tap / full) | stance damage | push when floored |
|---|---|---|---|
| fists (`PunchCombo`) | 8 | 4 | - |
| baseball bat (`data/items/baseball_bat.tres`) | 14 / 28 | 18 / 45 | 3 / 8 |
| golf club (`data/items/golf_club.tres`) | 10 / 20 | 12 / 30 | 2 / 5 |
| golf ball, by its speed | 2 to 8 | 12 to 67 | 2 to 9 |

- **Golf** (`GolfClubUse` + `GolfAction`): go slowly (under 2.2 m/s) and look down (past 38 degrees) with the club and
  you take a golf stance, side on: the club rests on the ground before you, toe away, face to your left. A ball lying
  there lights up. Hold the left button to draw back to the RIGHT, let go to swing through: the ball flies to your
  LEFT, so turn until the target is on your left. With no ball at your feet one from your pocket is set down first
  (none: a practice swing). The longer the hold the faster the ball (4 to 34 m/s); looking barely past the stance angle
  lofts it, far down drives it low; a tap is a putt. Looking up, or running, ends the stance and the club swings like
  any weapon.
- **Golf drone** (`data/items/golf_drone.tres`, $600, the sports shop): with it anywhere in the hotbar, hitting a ball
  sends the view after it (`BallCam`, scripts/player/ball_cam.gd) until the ball has lain still for a moment (25 s at
  most). Click, E, Space or Esc brings you back at once; a hit on you does too. You stand still meanwhile.
- **The struck ball** (`GolfShot`, a child of the `WorldItem` while it is faster than 6 m/s): hits people (and bounces
  off), dents cars, knocks over light props. Slower, it only rolls. Pick it up to use it again.

**Holding a weapon.** `ItemData.hand_grip` above 0 shows an item at its real size, held by the point that many
metres above its bottom; `hand_offset` is where that point is from your eyes and `hand_rotation_degrees` how it points
(bat and club). A swing turns about that point.

**Stance** (`Stance`, scripts/combat/stance.gd) is how firmly somebody stands, apart from health. Every blow has a
stance damage; at zero they are floored: a ragdoll thrown with the blow's push, on the ground 3 s, then up again where
they landed (a shopkeeper at their post) and angry. No ambulance, that is for those who lose all their health. At half
or less they stagger (they reel back and their next jab waits). It comes back 2.5 s after the last blow, in 2 s.
People and the player have 40 (`Combatant.max_stance`): give an enemy or a monster more. The player's is worn by
punches (4 each, halved with the guard up): ten quick ones put you on the ground, without extra health loss.

## Energy and meals (GameState)
- **Energy is stamina.** Sprinting, jumping, swimming, punching, throwing, carrying while sprinting, fast pedalling, wheelies, bunny hops,
  ollies and skate pushes use it (`Player.*_ENERGY`, `Vehicle.exertion`). Sprinting empties a full bar in about 12 s. It refills 1.5 s after
  you stop. Run it to zero and you are winded: nothing strenuous until a quarter is back.
- **The maximum:** 100 is always yours; a meal (for its hours) or furniture adds to it. The only thing that lowers it is the "Tired" status.
- **Tiredness** (hidden) builds with the hours (`TIRED_PER_HOUR` 2.5, 5 at work). At 100 you get the **"Tired" status**
  (`GameState.tired`, signal `tired_changed`): the maximum energy, meals included, is halved (`TIRED_ENERGY_SHARE`), and a "Tired" plate
  stands right of the energy bar (`HUD._make_status`, icon `assets/icons/status/tired.svg`; use it for more statuses). Only sleeping removes it
  (`sleep_off`, once tiredness is down to `SLEPT_OFF_AT` 90: about an hour in the starter bed). Coffee, breaks and the like (`rest`) only
  put it off. It is saved. Nobody passes out from tiredness any more. Test it with "Get tired" in the phone's Dev app.
- **Food is optional.** Not eating never damages anything; a meal is a reward (more max health / energy, faster recovery). See `no-punishing-economy`:
  there are no bills, rent or repair fees anywhere. Fun first, like the old GTA games.
- **Meals:** the last three things you ate are active, each for some in-game hours: more max health, more max energy, faster recovery,
  slow healing, staying awake. Eating the same thing again restarts it. The HUD shows the three slots with the hours left. Drinks and pills
  also give a little energy at once; medicine only heals.
- There is no money goal any more: the bank app just shows your balance.

## The calendar and the seasons (`Calendar` autoload, `SeasonalDecor`)
- 4 seasons of 30 days = a 120-day year. The game starts on day 2 of spring (year 1). `Calendar.get_date_text()`, `get_year()`, `get_season()`,
  `get_holidays()`, `has_theme(&"snow")`. It follows `GameState.day`; the phone has a **Calendar** app (month grid, today ringed, holidays coloured).
- Holidays (`Calendar.HOLIDAYS`): Valentine's week (spring 10-14), summer festival (14-16), Halloween week (autumn 24-30), winter (all 30 days: snow),
  Christmas (winter 18-28, peak 25).
- `scripts/world/seasonal_decor.gd` (node `SeasonalDecor` in world.tscn) builds the themes from `assets/models/seasonal/*.glb` (Blender: `seasonal.py`):
  snow (white ground tint, snowfall round the camera, off indoors, a snowman), a Christmas tree with gifts, pumpkins and circling bats,
  Valentine balloons and hearts, festival balloons. Everything is removed again when the theme ends.

## Cars you own, Vic's Autos and the reset (`Garage` autoload, `CarSpots`, `CarDealer`)
- **Dealer:** Vic (`scripts/npc/car_dealer.gd`, a `Talker`) beside the car park sells `Garage.MODELS`: hatchbacks (yellow, mint), sedans (blue, black),
  an SUV and a sports coupe. A new hatchback and coupe were made for this (`cars_extra.py`, `scenes/vehicles/car_hatch.tscn`, `car_coupe.tscn`; the
  coupe is fast). A bought car appears in the first free bay of the car park (the `Autopark1..8` markers under `Town/CarSpots`).
- **Active car:** the owned car you drove last (`Garage.on_driven`, called by `Player.enter_vehicle`). Saved with the game (`garage`).
- **The reset:** walking into your flat (`CarZone` named HomeZone) or the warehouse lobby calls `Garage.enter_building(place)`: the active car is made whole
  (dents, fire, wreck) and put at `CarSpots/Home` (the loop road in front of the flat) or `CarSpots/Warehouse`; every other wrecked car is
  repaired where it stands; all smashed street props come back (`Debris.reset_all`) and loose debris and tyre marks are freed (memory). Repairs
  cost nothing.
- `Vehicle.transient` marks cars made for a moment (traffic, ambulance, pizza bike): not saved (except the one you used last, see `SaveGame`), not the Garage's.
  `Vehicle.from_save`: it stands where the save says, so whoever made it leaves it there.

## Road sides, driveways and the outline of the world
- **`RoadSide`** (scripts/world/road_side.gd, built by TownBuilder): a **guard rail** along both sides of every road with `TownRoad.guard_rails` (only MainRoad, the highway, which has no sidewalks):
  `assets/models/props/guard_rail.glb` (4 m pieces, MultiMesh) and one solid box per piece, exactly on the metal, so it stops
  you there from both sides and the skateboard can grind it (pieces in line carry the grind on). Left out where another road
  comes in FROM THAT SIDE (a side street from the west does not open the east rail), near tunnels, the railway, lakes,
  crossings, building doors and `entrances` markers (`Town/Crossings/BmxRampRunUp` keeps the storage ramp rideable). A **road barrier**
  (`road_barrier.glb`: striped slats, amber lamps, solid) is put across every road that ends in the open (EntranceStreet's end is now PlazaStreet, so NorthLane and OrchardLane and PlazaStreet's end get one);
  not at junctions, tunnels, the warehouse grounds, dirt tracks or roads named `Driveway*`. Roads whose name starts with `Driveway` (the two gas station lanes) are no part of `RoadNet`, so no traffic drives into them.
- Roads changed: IndustrialRoad is one clean line from the entrance street (x 0) to the highway and has sidewalks; HillCourt now ends on the highway; **PlazaStreet** (new) continues the entrance street
  south through the open land (the dead end is gone) with the **theatre** and the **furniture store** along it, far from the industrial zone; the **gas station** moved 7 m east and has an asphalt
  entry and exit lane (`DrivewayGasIn`, `DrivewayGasOut`).
- **Landscape outline** (`landscape.gd`): the border is no square any more. `meadow_at(p)` (0-42 m of flat meadow between the invisible wall and the hill foot, from noise) and `cliff_width_at(p)` (5-42 m)
  make the hills wander in and out; the meadow carries a wood (HillForest) that hides the invisible wall; slopes get baked relief shading and more rock (`relief_shading`, `max_meadow`, `max_cliff_width`).
  At the tunnel portals the meadow is 0 so the cliff stays right behind them (`_tunnel_free`). BOUNDS did not change.
  **Flicker fix (2026-12-19):** the ground slab reaches hundreds of metres past the border, so the meadow IS the slab. The landscape used to draw a pale flat
  skirt there at exactly the slab's height (`MEADOW_LIFT` 0.05 on a base 0.05 under it): two coplanar surfaces z-fought and pale patches flickered along the whole border.
  Now nothing is drawn level with the slab (`MEADOW_LIFT` 0, the skirt quads are gone) and a hill quad is drawn as soon as it rises above the slab (`FLAT_BELOW` 0.06 instead of 0.3),
  which also removed the stepped edge where the hills met the grass.

## Traffic, the ambulance and the people of the town
- `RoadNet` (scripts/world/road_net.gd): the roads (TownLayout.ROADS, not the farm tracks) as an `AStar2D` graph; roads join where one ends on another.
  `find_path`, `nearest_on_road`, `shifted` (right-hand lane or pavement offset).
- `CarDriver` (scripts/vehicles/car_driver.gd): drives any `Car` along the road by pressing the same controls (throttle, steering, `simulate`), so the
  car crashes, dents and burns like yours. Its lane is `RoadNet.lane`: kept to the right; a turn at a junction is swept like an 8 m arc (`RoadNet.TURN_RADIUS`), and AI cars may lock their wheels to
  46 degrees (`Car.ai_max_steer_degrees`; yours is unchanged). A road named `Roundabout*` is a ring driven anticlockwise: going
  the other way round costs `RoadNet` thirty times as much. The rules:
  - **Vehicles:** `Vehicle.is_occupied()` (a rider, or a driver) splits them. Behind an occupied one it queues. An empty one (parked, abandoned, a
    bike or a board) it steers round once it is within 14 m, after letting oncoming traffic pass.
  - **Small dodges** (the first thing tried, and the cheap one): every 0.15 s `_scan_dodges` looks 40 m down the lane for EMPTY vehicles whose
    footprint (`Vehicle.get_footprint()`, from the shapes it rides with) reaches into the car's lane, half on the pavement say. Each corner is
    projected onto the lane (arc length, sideways) and the car works out how far to move over to clear it with 0.4 m to spare. That becomes a
    sideways shift of the point it aims at and of the line it checks for people and queues, eased in and out over 5 m (`_dodges`,
    `_dodge_shift`), held 4 m past the vehicle, and it slows to 6.5 m/s while passing. No stop, no planner. It takes the side that needs the
    smaller move; to the left it may go over the middle line (up to 0.9 of its width) when nobody is coming, otherwise only inside its own lane; to
    the right as far as the kerb. A pass that has begun is finished even if somebody turns up. If there is no room (the vehicle blocks the lane, two
    want opposite sides) nothing is added and the go-round / stuck rules below apply. Tune the `DODGE_*` constants at the top of the script.
  - **Passages** (two cars, one gap): passing something on the LEFT uses the other lane. A car that does so writes a claim in a shared
    dictionary (where, and the stretch of road it will use, renewed with every look and lapsing 1.2 s after it stops): the first car to commit goes. A
    car that needs the same gap (obstacles within 16 m of each other count as one, so a parked car on each side of the road is one passage) stops
    6 m short of the end of the claimed stretch it meets first (not at its own obstacle: standing there would block the lane the other car is about
    to use), creeps back into its own lane first if it was out of it, and counts as waiting for a reason (the cars behind queue, nobody is "stuck").
    A car coming the other way that is itself waiting does not count as traffic. Nobody waits longer than 6 s: after that it goes on its own for 5 s.
    Only EMPTY vehicles and solid things are obstacles, and only occupied moving ones are traffic, so a parked car never blocks the other lane.
    It is a dictionary lookup in the existing 0.2 s look: nothing new is scanned. `talk/narrow.gd`-style check: two sedans parked on opposite sides
    of a street with a car coming from each end at once: both pass, no damage, no stuck (16 s for the pair); a gap too narrow for a car is still
    left to the stuck rules.
  - **Solid things in the lane** (a tree at a bend, a bollard, a bin, a bus half on the road): the same dodge, found without knowing what the
    thing is. `_scan_statics` lays 5 boxes of 4.5 m, the width of the car plus 0.3 m a side, along the lane ahead (they follow bends, 0.55-1.45 m
    above the car so kerbs and ground are not in them), and asks the physics engine (layer 1, other vehicles and loose debris left out) whether
    anything is inside. All free: nothing more is done. Blocked: the boxes are tried again moved 0.5, 1.0, 1.6, 2.2, 2.8 m to the right or left
    (inside the same room limits as above), and the smallest shift that clears becomes a dodge. None clears and the car's own body would hit it:
    `_block_arc` slows the car to a stop 4.5 m short and `_go_round` plans a way round it (reaching up to 30 m past, a bus is long); stuck rules
    after that. Cost: about 0.35 ms a look for a car (debug build), 5 looks a second, staggered; nothing is scanned while parking (last 3 m of the
    path) or while the car is not driving. Constants `PROBE_*` at the top of `car_driver.gd`.
  - **Turning** at a junction (three or more ways): it waits while something is coming on the road it turns into (8 s at most).
  - **Somebody on foot** in the way: it stops, **honks** (`car_honk`), waits a moment and drives on whatever happens. Whoever is in front of a honk
    runs to the side (`WalkingNPC.hear_honk`).
  - **Off the road:** `CarPlanner` (scripts/vehicles/car_planner.gd), an A* over the moves a car can make (short arcs, forwards and back), finds the
    way back.
  - **Stuck** (2.5 s without getting anywhere): it backs up and plans round. Stuck again within 12 m, it takes the other way
    (`RoadNet.route_back`). A third time, the driver gets out (`abandoned`) and walks (`TownFolk.walk_off`): from a trip within town to a home,
    through traffic to the motel (gone the moment you cannot see them), the ambulance crew to the scene and back.
- `Traffic` (scripts/world/traffic.gd, node `Traffic`): up to 7 cars at a time (fewer at night), **only round the player**: made 60-105 m away and
  removed when the trip is over or beyond 130 m (`active_radius`). From a tunnel to a street, from a street out through a tunnel, or from one street
  to another. Rarely a **truck** (`car_truck.tscn`, `cars_truck.py`) drives the main road. Cars have headlights on at night and in rain/fog. The
  traffic ignores the invisible border walls (the tunnels sit right at them) and cannot be entered: the wall is also left out of the driver's solid-obstacle
  probe and the planner (the south lane of the highway lies partly outside the wall, and the probe once took it for an obstacle and sent the cars
  head-on). **Tunnels** are 60 m deep (`tunnel.tscn`, 6 lights); a car going in drives `Traffic.TUNNEL_DEPTH` (44 m) into the dark and is taken away
  there, one coming out is made that deep inside, so neither is seen appearing or vanishing. **Parking:** trips that end in a parking place (kinds `in`
  and `local`) end at `Traffic._pick_parking()`: one of `RoadNet.parking_candidates()` (every 3 m along a street that has a pavement: not the
  highway, a dirt track, a driveway or a roundabout; at least 20 m from any junction, roundabout or bend, 40 m from a tunnel) for which
  `Traffic.parking_slot_ok` holds on BOTH sides: a pavement (ray hit between 0.14 and 0.27 m) under the car's place and 4 and 7 m ahead and
  behind it, so never at a corner, a driveway or where the pavement ends, and a car-sized box free of trees, lamps and cars. The car then pulls
  over for the last stretch (`CarDriver.park_shift`, slowly over the kerb) to `PARK_INSET` (0.81 m) beyond the road's edge: only its tyres are
  on the tarmac. The same rule placed every car under `Town/Vehicles` (fixed positions in `world.tscn`, nothing random; the lot, police and
  ambulance cars are not part of it) and `SchoolBus1` (on grass behind the guard rail). To place a car by hand, stand it on a straight stretch
  of pavement with its middle 0.81 m beyond the road's edge, facing the way the traffic on that side goes.
- **Drive nodes** (`Town/DriveNet`, scripts/world/drive_street.gd): the traffic, the ambulance and the people on the pavements find their way along
  chains of nodes, NOT along the road meshes. Each child of `DriveNet` is a `DriveStreet` (`width`, `sidewalk`, `ring`, `join_distance`) whose
  `Marker3D` children are the nodes in order (a straight line from one to the next; the orange line in the editor shows the chain). A street
  can run across grass, a field or a forest, wherever its nodes are. The end of a street joins the nearest other street within `join_distance`
  (a T-junction, the street it joins is split there); a name starting with `Roundabout` (or `ring`) is a loop driven anticlockwise. 14 streets,
  388 nodes (at most 10 m apart) were made from the old roads; **move a road and its nodes with it**. `RoadNet` falls back to the road meshes when
  the scene has no `DriveNet`. A route starts and ends at the nearest point ON a street (`RoadNet._snap` puts a temporary point on that stretch): the
  old nearest-node snap sent cars in a straight line across country (the High Street cluster of stuck cars).
- **Hidden junction signals** (`JunctionSignals`, scripts/world/junction_signals.gd, nothing drawn): every junction of three or more streets (not a
  roundabout or its entries) has an invisible stop line 7.5 m before its middle on each street, and only ONE street has the green. A car asks
  from 28 m before the line (`CarDriver._signal_limit`): green, it goes on; red, it slows to stop at the line (and queues behind). A car that could not
  stop in time goes on, a siren car and a car whose goal is at the junction ignore it. A junction nobody is waiting at gives the first car its green at
  once; with traffic the green lasts at least 2 s and at most 14 s while another street waits, then ALL are red for 2.6 s (`CLEARANCE`), so the cars already in
  the junction get out, and the street that has waited longest is next. A junction is made from the graph the first time a car asks.
- **Siren:** the ambulance on a call has the group `sirens` and a looping `ambulance_siren` (assets/audio/vehicles, CC0 stand-in, see SOUNDS.md; cars
  with no `Siren` sound still pull over). Any other driver within 60 m of it, ahead of or beside it (and 14 m behind it at most), stops
  and pulls onto free pavement (any free ground beside the road when there is none), waits until it has passed (`CarDriver._scan_sirens`, `_pull`), and
  drives on. The ambulance dodges nearly-stopped occupied cars itself.
- **Trips never start at a dead end:** a street that stops in the open (NorthLane, OrchardLane, PlazaStreet) has a road barrier 1-2 m from its last node;
  a trip made at that node stood against the barrier and could never drive off (the stuck car at (31, 237) on Plaza Street). `RoadNet.random_point`
  now skips every node within 14 m of such an end (tunnel mouths excepted: through traffic still starts there).
- **Out of sight:** a car on a trip that is behind the camera and more than 55 m from it is taken away (`Traffic.DESPAWN_BEHIND`), besides the 130 m radius; the
  ambulance and anything with a rider stay.
- **Ambulance:** `Traffic.call_ambulance(position)` (only when a person's health runs out: `Combatant._go_down` after a beating, `Combatant.go_down_limp` after a car or a blast; an exploding car alone does not call it; you waking in the clinic: `WarehouseSite._wake_in_clinic`) sends `car_ambulance.tscn` from the clinic to the nearest road point, waits 22 s with its beacons flashing and drives back. One at a time,
  at least 60 s apart. Its route starts and ends exactly on the road (`RoadNet.route`), so it never runs on past the scene and doubles back. A trip
  that drags on for 3 minutes is dropped out of sight, and a wrecked one is cleared like any wreck.
- `TownFolk` (scripts/world/town_folk.gd): one person per house and 6 per apartment block (66 now). Each morning every person plans a day as a list
  of timed legs: stay home (25 %), go to work in a shop (1 in 4, in the daytime, inside and unseen) or do 1-3 simple things (shopping, the park, the pier,
  the diner, the pub, a jog, a visit to a neighbour, church on Sundays). Where somebody is follows from the clock, so only people within 75 m get a body
  (`WalkingNPC` + `HumanModel`); walking is along the pavements (`RoadNet`). A moving vehicle that touches a person knocks them down, by its own size (`Vehicle.strikes`: the
  shapes it rides with, so a bicycle is 0.7 m wide). After 6 s they climb to their feet where they came to lie (`Combatant.rise`: the bones glide
  from the ragdoll into standing up) and walk on from there: `WalkingNPC.got_back` makes `TownFolk` re-plan their walk or their day from that spot, and
  later things move back if they are now late. The same after a fight or running from a horn.
  **Walking without walking through things:** a person is no longer put on the schedule's point: the body is solid and walks there
  (`WalkingNPC._walk_toward`, `follow_schedule`). Every 0.12 s a feeler (chest height, so kerbs do not count) looks 1.6 m ahead for something solid
  (walls, parked cars, trees, people, the player); a hit makes them go ALONG that surface (towards the goal, or the side with more room when they
  face it straight on), keep that way for 0.5 s and turn back when clear; no progress for 2 s tries the other way. A moving car that would pass
  within 2.4 m of them in the next 2 s makes them wait at the kerb (`_car_coming`: not for a car nearer than 4 m, a slow one, or after 8 s). Whoever is
  behind the schedule walks a little faster (`CATCH_UP` 1.45, never a run), and more than 1.2 m behind their own day waits for them (`TownFolk.WAITS_FROM`); more than 9 m behind and out of sight, they are put back on the schedule.
  A person whose day sends them in a building keeps walking to its door while in sight (10 s at most). **Out of sight:** behind the camera and more than
  30 m away (36 for one already there) nobody has a body (`TownFolk.keep_behind`), and a stroller going "home" is gone when behind and more than 30 m away. Tested: an 8 m
  wall across the way is walked round (20 m instead of 10), 25 s of the town's people never inside a solid, a car 16 m away aimed at a person crossing is waited for.
- **Pizza delivery** (`PizzaCook`, Mario next to the pizzeria): "I'll deliver some pizzas" puts a bicycle in front of the place and gives an order for a
  person of the town: base price `10 + distance x 0.1`, time `distance x 1.35 / 5.2 m/s + 25 s`. Each second late takes 1 % off the base price, each second
  early adds a 1 % tip. Mario does not recite the rules or the price.
  **Where to**: in front of the customer's front door: the `DeliverySpot` marker in every house and apartment scene (`TownFolk.pick_customer`). A new
  kind of house needs one too, on the ground or porch outside its door. The houses' `Doorstep` bodies are on physics layer 8 ("doorstep"), which
  only loose items collide with (`WorldItem.SOLID_MASK`), so a box lies on the step and nobody trips over it. Keep parked cars away from the doors.
  **The box**: an order puts a closed pizza box (`pizza_box`) in your hotbar (a full hotbar: no order) and the conversation ends (`Talker._end_conversation`).
  The BOX has to get there: put it down or throw it. Lying still within 1.6 m of the middle of the beacon's ring (`LAND_DISTANCE`) it is delivered, and
  somebody takes it in (`WorldItem.take_in`). In your hands it does not count. What it pays is fixed at that moment.
  **The pay**: Mario gives it to you when you are back and talk to him (`_pay_out`). Until then the money that waits shows where the clock was, and the pizzeria does not
  close (`PizzaCook.is_waiting`, asked by `ShopSchedule`; any keeper with that function can hold the shop open).
  **Failing**: 100 seconds late the pay is down to 0 %: the box is gone, wherever it is, and the order is failed (`_fail`, sound hook `pizza_failed`).
  Giving the order up does the same. The order and the pay to come are saved (`PizzaCook.get_save_data`).
  **Buying**: Mario also sells the whole pizza (`pizza`, $16, a meal: +30 max health, +15 max energy for 8 h, heals 12) through his shop container
  ("A pizza, please.").
  **Delivery guide** (`scripts/ui/delivery_guide.gd`, `DeliveryGuide`, a child of `PizzaCook`): the clock at the top middle of the screen (green while
  early, red with a minus sign when late), under it what the order pays if handed over this second (updates every second). The distance and the 3D arrow
  (`assets/models/props/nav_arrow.glb`, a thick half transparent arrow made by `nav_arrow_3d.py`) come from `Navigation` (below); the arrow points straight
  at the target in the world like in the old driving games (NOT along the roads). On the way back the pin and beacon are green at Mario's, and the pay that waits shows without a clock.
  The job owns the numbers (`PizzaCook._pay_for`) and calls `show_order` / `show_return` / `update_order` / `hide_guide`, so another timed job can reuse it.

## Ambulance, parking and the apartment loop
- `scenes/vehicles/car_ambulance.tscn`: a driveable car like the sedan and SUV (model: `ambulance.py`); its beacons flash while you drive.
- Cars have three collision boxes (bonnet, cabin, rear) that follow their shape.
- Street cars stand with one side on the pavement; street lamps stand at the pavement's outer edge.
- `scenes/props/parking_lot.tscn`: a flat car park off Lake Road (model: `parking_lot.py`).
- `SaveGame.LAYOUT`: bump it when buildings or roads move. Older saves keep your money and things, but the player and vehicles go back to the
  places the world scene gives them.

## Street names on the phone map
`StreetNames` (scripts/ui/street_names.gd) names every road for the navigation app: after the nearest map place within 30 m of its edge ("Pizzeria Lane",
"Bank Street", "Clinic Road": Street / Lane / Road / Court from the road node's own name, the more important places in `MapPlaces.LIST` win a tie, one
place names one street), else a number ("1st Street"...) in the alphabetical order of the road nodes; the highway is "Highway". Nothing is stored. `MapView` writes
the names along the roads, upright, from zoom 2.0 on (repeated on a long street, left out where the road bends under the text), under the icons.

## Smashing street props (Smashable, Breakable, Debris)
A car driving into a sign, street lamp, traffic light, hydrant, bench, bin, cone, bush or planter hard enough (`Smashable.min_speed`,
per kind in `Smashable.make`) breaks it: `Car._feel_impacts` finds the `Smashable` in the meta `&"smash"` of the hit CollisionShape3D
and calls `Debris.smash(thing, velocity, point)`. The original is hidden and its collision switched off, a loose RigidBody3D copy (physics
layer 6 "debris", collides with the world only) flies or tips over (poles fall like trees) with effects by kind (dust, hydrant water geyser
for 7 s, sparks and glass off lamps, wood / plastic chips, green leaves) and the car ploughs on, slowed by `resistance`. Nothing stays: every
0.5 s the Debris autoload removes any loose copy once the player is over 55 m from it and from where it stood (the original comes back
in its place, `broken = false`); at most 36 are loose at once (the oldest is put back first).
- Props in the scene get a `Breakable` child node (scripts/props/breakable.gd; `kind`, and `solid` = the node that holds the collision, `Body`
  by default, "." for the bench and bin): it builds the Smashable from the prop's own meshes and shapes. A new prop = instance it, add `Breakable`.
- **Road barricades** (kind `barrier`: breaks from 2.5 m/s, light, tips over): the red and white ones `RoadSide` puts across dead ends (their solid child is named `Body`, a
  `Breakable` is added in code) and the four at the train station (`Town/Buildings/Station/Barrier1..4` in world.tscn, `Breakable` with `solid` = "."). Tested at 12 m/s: both break and the car drives on (health 98 / 94.5 after).
- Generated things: street lamps (`StreetFurniture._add_lamp_colliders`, a thin post collider per lamp, none before) and bushes
  (`TownScenery._add_bush_colliders`, a 0.3 x 0.6 m trunk box per bush: it blocks you and the car, but a hard hit smashes it) have the same
  Smashables, hidden by zero-scaling their multimesh instance.
- `Fx` (scripts/core/fx.gd) makes the CPUParticles3D puffs for all of this (`Fx.make(options)`, `Fx.burst`, `Fx.dust`).
- Only cars smash things; walking and the bicycle just bump into them (the bench keeps its seat interaction until broken).

## Walk-in buildings: real walls, interiors, entrances (BuildingShell, InteriorProp, Crosswalk)
- **No more single-box collision for places you walk into.** `BuildingShell` (`scripts/world/building_shell.gd`, a node you give `size`, `height`, `thickness` and a list of `doors` = (x, width, height) in the front wall) builds the real collision: the back and side walls, the front wall in pieces between the doorways, a lintel over each doorway and a roof slab. It also lays a few warm ceiling lights (`light_area`, `light_height`) and drops an "entrances" marker at every door. Local frame: origin = middle of the footprint on the floor, front = +z (the Blender shells' frame). Nothing it builds is saved in the scene.
- **`InteriorProp`** (`scripts/props/interior_prop.gd`): `model_path` (+ `scale_factor`, `solid`, `collider_fit`, `lift`) puts a model on the floor with its middle over the origin and one fitted box collider. Interiors in the scenes are just rows of these (counter, kitchen, tables and chairs, shelves, lockers...), so you can move or swap them in the editor; the decoration comes later.
- **Blender side**: `blender_scripts/interior.py` (`room(M, W, D, H, T, front=[(s0, s1, h)])`) adds the inner wall faces with the doorways cut through, floor and ceiling to a `bld_lib` building; use an opening of kind `'hole'` for each doorway in the wall script. The scripts `pizzeria.py` (new `pizzeria_shell`), `cafe.py`, `shops_misc.py` (small diner), `civic.py` (small library), `garages.py` (auto repair), `fire_station.py` were changed this way. Re-export, run `godot --headless --import`.
- **Walk-in now** (door you open with a click, interior with the things the place needs, collision = its walls): Mario's Pizza (counter, kitchen row, tables, Mario behind the counter), the cafe (barista sells coffee, croissants, donuts), the small diner (cook sells burgers, fries, shakes, soda), the small library (shelf rows, reading tables, librarian; the portico deck, step and columns are solid too), the auto repair (a car in the bay, lockers, crates, Gus sells batteries, tape, paint), the fire station (lockers, kitchen, mess table, the chief). Test: a capsule walks through every door and is blocked beside it (all six pass).
- **Not done yet, still one box**: train station, gas station shop, theatre, school, motel, corner shop (its door is on a chamfered corner), the factory and the farm barn. They need their models changed (inner walls and a doorway) the same way.
- **Doors never face a guard rail**: `RoadSide` keeps 9 m of rail clear around every entrance (`BuildingShell` doors, plus any Marker3D in the group "entrances", e.g. `Town/Crossings/SchoolEntrance`).
- **MarketLane** (new road `Town/Roads/MarketLane`, from PlazaStreet near (-16, 240) south to the highway): the cafe, the laundromat and the corner shop stand on its west side, the small library on its east side, all facing the street (they used to face the highway). The fire station and the school still face the highway; their rails are open in front of the doors.
- **Pedestrian crossing** (`Town/Crossings/Crosswalk1`, script `scripts/world/crosswalk.gd`): zebra stripes over the highway at about (130.6, 123.5), a paved landing and a crossing sign on each side. The node is in the group "crossings"; `RoadSide` leaves 11 m of rail open around it. The dirt footpath `FootpathWest` (left out of `RoadNet`) leads from the west landing to HighStreet. `FootpathEast` was removed when the pizzeria moved (the crossing stays for a later east neighbourhood).
- Also fixed: `CarDamage._tear_off_hood` set the material on the wrong surface index (an error when a car lost its hood).

## Traffic signs (TrafficSign)
- `assets/models/props/trafficsigns.glb` (made in Blender by you, source `RAW/Phantoss/trafficsigns.blend`) has nine signs with pole and textures:
  stop, no entry, no parking, pedestrian, road closed, go ahead, go left, go right, turn left or right. `scripts/props/traffic_sign.gd` (`TrafficSign`, a
  Node3D, tool script) shows ONE of them by its `kind` (a drop-down): the origin of the node is the foot of the pole, the face looks along +Z. It adds a thin
  pole collider and a `Breakable` (kind "sign"), so a car at speed knocks it over like any street sign. Put one in the world as a Node3D with this script
  (see Town/TrafficSigns, the two pedestrian signs before the school) and turn it so that +Z points at the drivers.
- Every sign is a node under `Town/TrafficSigns` (or `Town/Props/Street/Signs`): none is generated any more, so each can be
  moved or deleted in the editor. The six that were generated from the roads are now nodes too; the NO ENTRY sign at the gas
  station exit was removed, and the Maple Lane stop sign moved off the EntranceStreet roadway.
- The old street signs were replaced (2026-12-19): the 12 `SignStop*` nodes in Town/Props/Street/Signs are now `TrafficSign` STOP nodes at the same spots
  and turns, and the zebra crossing (`Crosswalk`) uses the new pedestrian sign, one on each side on the drivers' right, facing the oncoming traffic. The two
  speed limit signs (`sign_speed_limit.tscn`) stay: the new pack has no speed limit. `sign_stop.tscn`, `sign_crossing.tscn` are no longer used.
- The models are drawn lying flat and stood up by a 90 degree turn in the glb, so `TrafficSign` takes the bounds AFTER that turn to put the foot of the pole
  on the ground (the first version took them before it and sank every sign about 1.1 m). `Debug check`: every TrafficSign has its lowest mesh point at its y.
- Not used yet: no parking, go ahead, go left, go right, turn left or right. Place them by hand as TrafficSign nodes.

## Town folk walk and stand properly (2026-12-19)
- The walkers (`WalkingNPC`) are moved by setting their position, never by physics, so the model (`HumanModel`) never saw a floor contact or a velocity and
  played its jump pose all the time: they floated with arms out. Now `WalkingNPC` measures how fast it really moves over the ground (smoothed, every frame)
  and gives it to the model as `stride_speed`, so the model picks idle / walk / run and scales the walk to the speed. `HumanModel.always_grounded` (new) makes the
  model count them as standing. Both work for the coworkers' loop too.
- Their feet are put on whatever they stand on with a short ray down five times a second (road 0.09, pavement 0.18), only hits below 0.4 m count.

## What the player knows: prompts that learn (2026-12-19)
- A prompt must not give away what you cannot know. A locked flat door, a shut venue (`TimedDoor`) and a car you do not own all show their STANDARD text
  ("Open the door of flat 1", "Open the door (the Club)", "Drive the SUV") until you try them. Trying tells you: the prompt changes ("Locked (door of flat 1)",
  "Locked - the Club opens Fri-Sun ...", "Locked - break the door").
- Nothing is saved. The thing calls `player.interactor.remember(self)`; the `Interactor` checks every 0.4 s and, once you are more than `FORGET_DISTANCE` (5 m)
  away, calls the thing's `forget()`: the standard text is back until you try again. New things that hide a condition do the same: a `_known_...` flag, set in
  `interact`, cleared in `forget()`.
- **Holds:** a target that has `get_hold_time(who)` (seconds, 0 = a plain press) and `hold_done(who)` is held with E: `Player._begin_hold` / `_tick_hold` fill
  the bar under the crosshair (`Hud.set_hold_progress`, a negative value hides it) and call `hold_done` when it is full. Letting go, looking away or being
  busy cancels it.

## Locked cars: break in and hot-wire (`Car`)
- A car you do not own (`Garage.is_owned_car` false and `door_broken` false) is locked: the town's parked cars, the ambulance... Owned cars are never locked and
  start at once. Cars driven by the traffic (`ai_driven`) cannot be used at all (no prompt).
- E on a locked car: it looks like any car ("Drive the SUV"), the press tells you it is locked (`car_locked` sound) and from then on the prompt is
  "Locked - break the door". **Hold E** for `Car.BREAK_SECONDS` (1.6 s) breaks the door (`car_break_in`) and you get in.
- In a car you have not started the engine is off: no power, no engine sound, no lights, and the hint says "[Hold W] Hot-wire". **Hold W** for
  `HOTWIRE_SECONDS` (2.2 s; the bar shows it and drains when you let go) starts it (`car_start`). `Car.door_broken` / `hot_wired` stay on the car until the world is loaded
  again (nothing is saved); getting out and back in does not lock it again.

## The crosshair while you ride, the engine bay and pedestrians that are hit (2026-12-19)
- Sitting in a vehicle switches the `Interactor` off (`Player.enter_vehicle`, `_apply_view_mode`) and the `NameSpotter` shows nothing: no prompts, names or
  rays from a seat (and it saves the per-frame ray and the name search).
- The torn-off hood used to leave the single-sided body open, so you looked through the fenders at the world. The bay is now a closed tub with its INSIDE faces
  showing (`CarDamage._show_engine_bay`: a `BoxMesh` with `flip_faces`, plus an engine block). Checked on the sedan and the SUV from outside, from low angles and from the driver's seat.
- A person hit by a car (`TownFolk._hit_by_cars`) used to ride on the nose: the ragdoll bones collided with the car's body, which only moves by `move_and_slide`
  and never pushes. `WalkingNPC.blast(from, force, ignore, carry)` now makes the ragdoll pass through that car (`HumanModel.start_ragdoll(impulse, ignore)`
  with collision exceptions, removed again when they get up) and gives it the car's speed, up and sideways (`TownFolk._thrown_by`), so they fly ahead and off to the side.
  Test: at 12 m/s the hips were inside the car's box for 194 of 226 frames before and 12 after.

## Start-up time (measured 2026-12-19, 1280x720, this PC)
- The world is generated EVERY time it loads; nothing of it is cached between launches. Only the scene file's read from disk (about 1.1 s, with a progress bar
  on the loading screen) is a first-launch cost; later loads in the same run read it from memory.
- Adding the scene to the tree runs every `_ready`: the Town buildings, `TownBuilder` (lakes, scenery, street furniture, road signs, the landscape and hill
  forest) and the rest. Before: 3.6-3.8 s. The traffic signs were a big part: each one took the whole 9-sign model apart (about 25 ms each, 0.65 s together).
  `TrafficSign` now cuts each kind out once and copies it (`_template`): 1.5-2.0 s now. What is left in `TownBuilder`: the landscape (0.55 s), the
  scenery (0.2 s), the lakes (0.07 s). The Town node itself: 0.3-0.5 s.
- The warehouse: the interior is built once behind the loading screen and thrown away (`WarehouseSite._warm_up`, about 30,000 nodes) so that the first real
  entry does not hitch on shader compiles: 1.3 s at the first start, 0.6-0.7 s later. The shell, hall decor, loading yard and lights that are always in the
  scene cost about 0.15 s more. It can be skipped with the `NO_WARMUP` environment variable (the tests do) but the first entry then stutters.

## Border boulders and soft puffs (2026-12-22)
- `BorderBoulders` (`scripts/world/border_boulders.gd`, made by `TownBuilder._build_landscape` under `WorldBorder/Boulders`) edges the playable area with the
  user's `boulders_single.glb` and `boulders_group.glb` (assets/models/props), about 1200 as 8 MultiMeshes (one per model and side). The front row is single
  boulders with their face ON the wall line (measured between knee and head height, `FACE` = 0.1 m over it), so you bump into rock. Behind it the strip up to
  the foot of the hills is filled with boulders growing from `FILL_SMALL` to `FILL_HUGE` (times the model; the biggest are about 20 m tall), never higher up
  the hill than `FILL_CLIMB`. Hill pines are not planted under them (`taken`). No collision (the invisible walls do that). The line stays open at roads, the
  railway and tunnels; boulders may lean against the cliffs but not stand in buildings or lakes. The models have no material: the stone is made in the
  script. Built in about 0.2 s. The phone map shows them (it is a picture of the world).
- Smoke, dust and fire (`Fx.make`, the see-through or glowing "ball" particles) are now soft round puffs facing the camera (`_soft_texture`, size x
  `PUFF_GROW`) instead of see-through spheres, which looked like hard-edged discs.

## Cliffs in the town and cars on slopes (2026-12-22)
- `Town/Cliffs` holds `RockCliff` nodes (`scripts/world/rock_cliff.gd`): a `Model` child plus anything put on it. At start the model gets grass and rock,
  an exact collision shape, and hand-placed trees under it are removed; `TownBuilder` keeps boulders and scattered trees out of its footprint, and off any
  `Marker3D` child (use markers to keep a way open). Move, turn or scale them in the editor. A scaled node is fine (collision is built from world triangles).
- `Lookout` (south-east): sheer towards the town, so it looks like the other cliffs. Behind it a long uneven hillside climbs to the top (15 m, the border
  cliffs are 32-46 m), about 12-20 degrees. The way on is round the back by the south wall, through a grove: no road, sign or map icon points there on
  purpose. A bench on top faces the lakes and town. Ten plain cliffs (`cliff_a/b/c`) stand along the map edges so it does not stand out.
- Cars lie along the ground (`Car._follow_ground`): four rays under the wheels give pitch and roll, and the model, the collision shapes and the chase camera
  tip with it. Below 2 degrees the ground counts as flat. The bicycle and skateboard are unchanged.

## Messages, the Job app and the phone's home page (2026-12-22)
- Home page: the date as "day season" (2 Spring) above the time, then the weekday and the weather. The quest list on the HUD hides while the
  phone is out.
- **Job app** (was Notices + Ranking): the company rules, today's event and the best-employee ranking.
- **Messages** (`Messages` autoload, `scripts/core/messages.gd`; saved in the game): the inbox. A new one pops up at the bottom right while
  the phone is away, and the app's icon has a red dot while the inbox is not empty. Each box shows the sender and the text with **Seen**
  (throw away), or **Accept** when it offers a quest: accepting moves it to the quest log. Code sends one with
  `Messages.send(id, sender, text)`. `MessageData` resources in `data/messages/` (folder not there yet) arrive by themselves on a set day
  and hour and can offer a quest (a Stats counter to raise, a reward); none exist at the moment.
- **Contacts** (`Contacts` autoload, `scripts/core/contacts.gd`; app of the same name): empty at the start. A person gives their number at a
  chosen moment in a conversation (`Contacts.add(id)`, never at random); who there can be is in `data/contacts/` (`ContactData`: name, a few
  words under it, and optionally a reminder). **Mario** gives his the first time you talk to him (`PizzaCook._greet`). When no pizza has been
  delivered for 5 to 7 days he writes "I could use a hand." (at 10:00, again after another 5 to 7 days; a delivery removes the note and
  starts the count again).
  **Calls**: a contact with `can_call` has a Call button; the node in the group `phone_lines` whose `phone_id` is that contact answers (`take_call(player)`). Mario takes an order for a
  pizza ($16, from the bank): it lies in front of your flat door at once (`data/items/pizza_order.tres`, at the marker in the group `home_doorstep`) and somebody knocks (`door_knock`). Outside opening
  hours he only tells you when they open.
- The weekly rent is gone (no bills: see the economy rule), with its stat and achievement.

## The sports shop and environment detail (2026-12-22)

The first area dressed to look lived in; the same parts are meant for the others.

- **The building** (`assets/models/buildings/sports_store.glb`): 13 x 10 m, one 4 m high room, front wall where the old one
  was (local z 4.5), grown to the sides and the back. Stone plinth, clapboard sides, pilasters, cornice and stepped parapet,
  large mullioned windows, striped awnings, a back door, pipes and roof units. The walls' collision is in the scene.
- **Props** (`assets/models/shop/`): each its own model. Those you bump into are scenes in `scenes/props/shop/` (model +
  collision); wall and ceiling pieces are placed as the glb itself. Drag them into any other scene.
- **`ShopStand.fixture`**: a model shown instead of the plain counter (rack, cabinet, plinth...). With it go `show_goods`
  (off when the model already shows them), `hit_height` (how tall a box you aim at), `tag_at` and `tag_pixel_size`.
- **`SwingDoor.leaf_model`**: a door of its own instead of the five styles (1.0 x 2.1 x 0.07, hinge edge at x = 0).
- **Posters and signs** are `Sprite3D` nodes (`shaded`) with textures from `assets/textures/posters/`. All brands are made up.
- **Wear decals** (`scenes/props/decals/`): `grime` (foot of a wall), `leak`, `mould`, `stain`, `crack`, `scuffs` (floors and
  paving) and `ghost_sign` (an old painted advert). A wall decal projects along its -Y, the image's top upwards: copy the
  transform of one in `SportsShop.tscn` for a wall facing the same way.
- **`NearOnly`** (scripts/world/near_only.gd): put it on the node holding close-up detail; everything under it is not drawn
  from more than `distance` (32 m) away. The shop's fittings, goods and wall decor use it.
- **Cost** (measured from the shop's own door and street): the shop is about 100 draw calls and 120k triangles of a view's
  1400 and 590k; past 32 m about 30 draw calls and 50k.

### Mario's pizzeria (2026-12-22)

- **The building** (`assets/models/buildings/pizzeria_shell.glb`): 11 x 11 m, ochre plaster over a brick foot, arched windows
  and door, a curved front gable, a clay tile roof and the oven's chimney. A second doorway in the west wall opens to a patio.
  The walls' collision is in `Pizzeria.tscn`; the windows are solid.
- **Inside**: the wood oven with its fire, the prep table and shelves, a brick counter with a glass case, two booths, checked
  tables, a jukebox, wine rack, framed photos and hanging lamps. Mario stands behind the counter.
- **Outside**: awnings, planters, the chalkboard and the slice sign at the front; pergola, umbrella, tables and a low wall on
  the patio; wood pile, bins, sacks and a delivery moped out the back.
- **Props** are in `assets/models/pizzeria/`; those you bump into are scenes in `scenes/props/pizzeria/`. New decals:
  `soot` (above a fire) and `flour` (kitchen floors). `ChimneySmoke` (scripts/world/chimney_smoke.gd) puffs from a chimney.
- **`NearOnly.casts_shadows`**: off for the indoor holders, since the sun cannot reach them.
- **Cost** (from the street): about 140 draw calls and 450k triangles of a view's 1550 and 1.25 million. That is several
  times the sports shop, mostly the building's brickwork and the patio, each drawn again for the sun's shadows.

### The Waffle Diner (2026-12-22)

- **Rebuilt as a railcar diner** (`assets/models/diner/diner_shell.glb`): fluted stainless walls, rounded corners with glass
  block, a barrel roof with a raised middle, neon under the eaves, a porch canopy, the name board and a giant waffle on top.
  Same spot, size (14.4 x 10.4 m) and car park; `waffle_diner.tscn` keeps its name, so the map still finds it.
- **Inside**: a long counter with seven stools, the back bar (coffee, milkshake mixers), menu boards, a pass-through to the
  kitchen, a restroom with its own door, red booths, a table, jukebox, pie case, gumball machine and records on the walls.
- **Earl** stands behind the counter; his menu is unchanged. The townsfolk's diner spot moved to outside the front door.
- **New glb materials** `chrome`, `neon_red`, `neon_teal` (`assets/materials/`), besides `painted`, `glass`, `glow`.

### The other shops (2026-12-22)

Bakery, Green Basket (market), pharmacy, Nuts & Bolts, fishing shop, furniture store and the cafe are dressed from one kit
(`assets/models/shopfit/`, scenes with collision in `scenes/props/shopfit/`):

- **Stocked shelves** (`shelf_bread`, `_pharmacy`, `_grocery`, `_hardware`, `_tackle`, `_cafe`), island `gondola_*`, counters,
  produce stands, lamps, plants, rugs and wall pieces. They replace the old shelves of coloured blocks.
- **Room trim** (`trim_<shop>.glb`): skirting, wainscot, cornice, window casings and beams or strip lights.
- **Buy stands** use `ShopStand.fixture` (crate, white cabinet or workbench models). Keepers and what they sell are unchanged.
- **Floors and pictures**: `assets/textures/shopfit/`.
- Each scene has `Fit` and `Outside` holders (`NearOnly`), so the detail is not drawn from more than 32 m away.
- **Cost** (from the shop's door and street): draw calls about the same as before, triangles up to about 40% higher
  (hardware and market the most).

### The other buildings (2026-12-22)

Props in `assets/models/civic/` (solid ones wrapped in `scenes/props/civic/`), pictures and floors in
`assets/textures/civic/`.

- **Walk-in rooms** have mouldings (`trim_<room>.glb`), a new floor and furniture for what they are: the bank (marble,
  pilasters, writing island, deposit boxes), clinic (waiting corner, curtains, drips), police station (bunks, evidence
  shelves, wanted posters), library and the small library, fire station (two engines, pole, turnout rack), auto repair (car
  lift, tool chests, tyre racks) and the small diner (diner tables, chairs and stools in place of the old ones).
- **Fire station light:** its lamps hung above the ceiling, so the room was black; `light_height = 5.0` on its `Walls`.
- **Outside only** (their doors stay locked or they have no interior): barber, post office, pub, church, school, corner
  shop, laundromat, Mr. Barber, motel, workshop and office block; a few things were also added outside the bank, libraries,
  police station and auto repair.
- Each scene has a `Fit` holder (indoor, not drawn past 32 m) and/or an `Outside` holder (75 m), both ordinary nodes.

## The Cool Kids event (2026-12-22)

**Summer 22 to 24, every year** (`Calendar.HOLIDAYS`, theme `coolkids`; state in the `CoolKids` autoload, saved). A phone
message from "Cool Kids" announces it on the first day, and the map shows an icon for those days.

- **The arena** (`scenes/events/cool_kids_arena.tscn`) stands on the field west of the farm skate park: quarter pipes, a bank,
  a funbox, rails and ledges, the arch, the Eagle board stall, John Eagle, fans and two boards to borrow. `CoolKidsSite`
  (`Town/CoolKids` in the world) builds it and takes it down when the town is **put straight**: on loading, on entering the
  flat or the warehouse, and on getting out of bed (`GameState.refresh_world()`, signal `world_refreshed`).
- **John Eagle** (`scripts/npc/john_eagle.gd`): signs you up for both tournaments and teaches **one skateboard move a year**, in
  the order varial flip (left arrow), melon grab (right), coffin ride (down), Jesus pose (up). The lesson is a short cinematic
  (`LessonShow`). A taught flip or grab is pressed in the air, the coffin ride on the ground; the bottom right lists the ones
  you know while you skate.
- **Skate jam** (`SkateTourney`): 3-2-1, then 2 minutes on the arena inside invisible walls, HUD away, phone locked. Only
  banked lines count. The best rival scores 86,000 to 94,000. A table shows the field at the end.
- **BMX run** (`BmxRace`): 3-2-1, then every gate of the course in any order, fastest wins; hold **G** to give up. The best
  rival's time comes from the gates (`par_time`, `PACE` m/s plus a climbing penalty), or `best_seconds` in the course file.
- **Prizes** (`TourneyPrize`): the first skate jam won gives the **Cosmic Platform Device** (an item with no use yet; in the
  wardrobe if the hotbar is full), the first BMX run the **Eagle bike** (`scenes/props/eagle_bike.tscn`, sprint 19 m/s
  instead of 15; it waits beside the car park and returns there when the town is put straight). Every later win pays $500.
  Winning either unlocks the skate helmet ("Head accessories").
- **The stall** sells the Eagle board ($90, as often as you like): a skateboard in other colours, nothing more.
- **The course** is `data/courses/bmx_course.json` (`BmxCourse`): `board` pieces from `a` to `b` (ramps and roof-to-roof
  planks, keep them under 45 degrees), `block` pieces and `checkpoints`. It is built only while the event is on. Change it with
  the course editor (docs/DEV_TOOLS.md) or by hand.

## Head accessories

`HeadAccessories.LIST` (`scripts/character/head_accessories.gd`): models in `assets/models/accessories/`, hung on the `Head`
bone, chosen on the **Hats** tab of the appearance screen, saved in `CharacterLook.accessory`. Each opens with an achievement:
cap (first purchase), bonnet (first fish), traffic cone (10 props smashed), skate helmet (winning a tournament). To add one:
export a glb around the crown of the head, add a row to `LIST` with the achievement that unlocks it.

## Streets: wear and dressing (2026-12-22)

Three layers, so the streets look used:

- **Paving** (`Sidewalk`): warm grey instead of white, four slabs of different shades with blotches, and a kerb
  stone along the road.
- **Wear** (`scripts/world/street_wear.gd`, made at start from the roads): sealed cracks, tarmac patches, oil and storm
  drains; stop lines at junctions; replaced and cracked slabs, gum, leaves, weeds and litter on the
  pavements; flyers and transformer cans on the utility poles. Flat or tiny, no collision, drawn only nearby.
- **Props** (hand-placed nodes under `Town/Props/StreetDressing` in `world.tscn`, one folder per kind, so they can be
  moved or deleted in the editor): trees in iron grates, street name posts, parking meters, post and newspaper boxes,
  switch cabinets, rubbish bags, pallets, dug-up patches with cones, benches, bins, hydrants, planters, bollards.
  All but the grates can be knocked over by a car (`Breakable`). `FarCull` on the holder hides them past 90 m.

`NamePost` (`scripts/props/name_post.gd`) letters a name post from its `street` and `cross_street` fields.
When placing more: keep the middle of the pavement free for walkers, trees away from junctions (cars cut the corners),
and the run-ups and ground checkpoints of the BMX course clear.

## Shop hours, bicycles, the half globe, thrown boards and names (2026-12-23)
- **Opening hours** (`ShopSchedule`, `scripts/world/shop_schedule.gd`): a `Schedule` child node of each shop building (open days, `open_from`, `open_to`; `open_to` smaller than `open_from` = until the small hours, the pub). Outside the hours the front door is locked and whoever keeps the shop has gone home (hidden, switched off); at opening time they are back. The door says "Closed, opens ..." once you have tried it (a locked door always opens from the inside, `SwingDoor.inside_point`: nobody is shut in, and the shop only closes once the player has left). Polled twice a second. 18 shops have one (bakery Tue-Sun 6-14, market 8-21, pub 16-02, pizzeria 11-23, ...); the clinic, police and fire stations, school and the others have none (always open). A keeper who lives in the world scene (Mario) is `adopt`ed by the nearest schedule. Hours are exports: change them in the editor.
- **Bicycles** (Garage, `BIKES`): three of them. The **rusty bicycle** (`bike_rusty.tscn`, `RustyBike`: slower, cruise 6.8 / sprint 10.5 m/s against the green one's 9.5 / 15) is yours from the start. The **green bicycle** is bought at the sports shop (`ItemData.garage_bike`; it is put outside the shop and registered). The **Eagle bike** is the BMX prize (registered by `TourneyPrize`). The **active** bicycle is the one you rode last; it stands in front of your flat (`Town/CarSpots/HomeBike`, in the small park), the others in `BikeBay1..6` by the car park. Same for cars: the active car is on the pavement by your flat (`Home`), the others in the car park (bays), whenever you go into the flat or the warehouse. A loaded game has them all where you left them. Saved: `bikes` and `active_bike`. The free green bike that stood in the world is gone.
- **Half globe**: the roundabout's centrepiece is now a low dome (2.7 m foot, 1 m high, 40 degrees at the foot, flat on top) and its collision is the same shape (`roundabout_globe.tscn`, a convex hull): both bicycles ride up and over it at full speed without being thrown (checked head on, off centre and from the other side). `blender_scripts/roundabout_globe.py` builds it; the old tall one with the flower beds is `roundabout_globe_tall.py`.
- **Thrown skateboards** are plain physics objects now (`WorldItem.turns_into_vehicle`): they tumble and land any way up. Lying still wheels down for 0.4 s they become the rideable board again; on the back or the side they stay an item ("Take Skateboard"): pick it up and put it down properly. In a test about 3 of 14 came up wheels down.
- **Names**: the town's people are named from `CharacterLibrary.TOWN_FEMALE_FIRST / TOWN_MALE_FIRST / TOWN_LAST` (common in the USA and England in the 2000s and 2010s; a person's body follows the list their first name is in), the warehouse co-workers from `Career.NPC_NAMES`. The named shopkeepers and quest people are set by hand (`person_name` on the Talker nodes).

## The warehouse co-workers live in the town (2026-12-23)
- The six co-workers (`Career.employees`) are people of the town (`TownFolk._make_employees`): each has a home (spread over the town), a **shift** at the warehouse (6-14, 14-22 or 22-6, two people per shift) and one day off a week, when they live an ordinary day. The warehouse itself stays open round the clock (there is no opening-hours node on it).
- Their day (`_plan_shift`, shared plan format with everybody): leave home in time, **commute**, stay inside the warehouse for the shift, commute home; after a day shift they may still do an errand or two (the usual things), the evening and night shifts end the plan at the warehouse or at home (the night shift starts the day still at work and walks home at 6).
- **Commute** (`_commute`): on foot when the walk is at most `drive_over` (150 m), otherwise walk to the road, a "drive" leg, walk in. The clock moves them along a drive leg like along a walk; when the leg is on and you are within `show_distance` and the spot is in front of the camera (the traffic takes a car away again at once when it cannot be seen), `TownFolk._drive_commute` asks `Traffic.commute` for a real car on the road where the clock says they are. It drives the rest of the way, parks, and the driver gets out and walks on to the door (`commuter_arrived`, a stroller like the other people on foot). A car that is taken away (farther than 130 m, out of sight) comes back from the clock's position when they are seen again. Out of range nothing is made.
- A commuter car does not wait for a clear 11 m like random traffic: 3.5 m is enough (cars stand at the kerb all over town).
- Checked: a car appears for a driver on the clock, drives, parks and the driver walks to the warehouse door (7, 19). The interior co-workers of the warehouse (`VisitGenerator.worker_count`, 0 for now) are unchanged: when you want them back, `TownFolk.on_shift_names()` lists who is on shift now.
- Shop keepers' names are all different now (the auto repair man is Walt).

## Health, hits and falls (2026-12-24)
- **Who calls the ambulance:** only somebody whose health reaches 0. A car hit or a blast that leaves a person alive calls nothing;
  one that takes their last health does (`Combatant.go_down_limp`: they lie ragdolled for `revive_seconds`, then get up). A beaten
  person calls it as before (`Combatant._go_down`). An exploding car with nobody close calls nothing.
- **Cars hurting people** (`TownFolk._hit_by_cars` -> `WalkingNPC.blast(..., damage, lethal)`): the damage is
  `(speed - 3) * Vehicle.person_damage` (default 3.5; truck 5.5, SUV, police and ambulance 4.5-4.0; bicycle 1.2, skateboard 0.8) against
  60 health, so a car at 8 m/s takes 17, at 14 m/s 38, at 20 m/s nearly everything and a truck at 16 m/s kills. `Vehicle.lethal_to_people`
  is false for the bicycle and skateboard: they leave at least 1 health (`Combatant.hurt(amount, lethal)`), so a bicycle never kills.
- **Blasts:** a car explosion does up to 80 damage to people close by (falls off with distance; 2.5 m away is a death, 9 m leaves them
  at about 40) and burns you for up to 5.
- **Falling hurts, crashing does not.** A crash only shakes the screen (and throws you if you are not belted in the car: `crash_off_vehicle`
  costs nothing itself); the cost comes when you land. On foot: landing faster than 10 m/s costs 4 per m/s over that, up to 40
  (9 m fall about 13, a 3.5 m hop nothing). Thrown by a crash or a blast: each landing costs by the speed you lose in that frame (safe
  under 3 m/s, 2 per m/s over, up to 14 each, 30 per throw, a 0.3 s gap between landings; a 14 m/s crash costs about 5). Riding anything
  (car, bicycle, skateboard) is safe: a hard bicycle landing and scrapes only shake the screen. Falls never take your last health.
- Tests: `hurt.gd` (hits by vehicle and speed, the ambulance trigger, falls, a thrown landing) and `boom.gd` (blast distances).

## Dressing: the pub, post office, barber and church (2026-12-24)
- Models: `RAW/Phantoss/blender_scripts/venue_props.py` -> `assets/models/venues/` (46 props; their `.import` files map painted,
  glass, glow and chrome to the shared materials like the other prop folders, without that they come out white). The pizzeria's
  jukebox and coat stand are reused. Props are `InteriorProp` nodes named `Dress_*` under each building's `Interior`, lights are a
  `Lights` node with a few `OmniLight3D` (these four buildings had none and were nearly black).
- **Pub** (39 props): a long bar with taps and hand pulls, the back bar with a mirror and bottles, stools, kegs, a pool table with
  lamps, a dartboard, two green leather booths with tables and chairs, round tables, the jukebox, pictures and a mirror.
- **Post office** (14): a counter with three windows and brass grilles, the post box wall, sorting table, mail cart, queue stanchions
  (a 1.3 m gap in the middle), parcel shelf, ticket machine, two writing desks, the scale, notice boards and a clock.
- **Barber** (14): three barber chairs at mirror stations, the shampoo chair and basin, a trolley, a sofa and coffee table, a wall cabinet,
  the price board, a clock and the coat stand.
- **Church** (27): 10 pews in two columns, a raised chancel with two steps (`scenes/props/venues/church_chancel.tscn`: a ramp
  collider on the steps, the player cannot climb steps), altar, cross, pulpit, lectern, banners, candle stands, a pipe organ, font,
  confessional, hymn board and three chandeliers.
- Checked: a player capsule fills every room from the door and reaches every spot (the benches and tables count as "near"); a
  character body walked up the chancel steps onto the platform; the new props add 46-66 draw calls and 22-48 thousand triangles to a
  view of a venue.

## Dressing: homes and the industrial corner (2026-12-24)
- **Gardens and yards**: every house, townhouse, apartment block and midrise, both sheds, the storage units, the grain silos and the water
  tower have a `Yard` node (`FarCull`, 75 m; 95 m for the big ones) as a child of their instance in `world.tscn`, 370 props over 41 buildings.
  Move a building and its garden goes with it; move or delete single props in the editor. Each home has its own story (a gardener with a
  greenhouse, families with a trampoline and a pool, a dog owner, a caravan, a neglected house with a sofa outside...).
- **Wall fittings**: each building scene in `scenes/buildings/fill/` has an `Outside` holder (`NearOnly`) with one `Fittings` model for its type
  (gutters, downpipes, lamps, shutters, meters, vents, aerials) and leak, grime, mould and crack decals. The two sheds have names now
  ("Bolt & Barrel Freight", "Frosty Bros Cold Store"), the storage doors are numbered 1 to 8.
- **Props** are in `scenes/props/home/` (model + collision; light ones are `Breakable`), small things without collision are the glb itself.
  The older `scenes/props/street/garden_shed.tscn` shows the new planked shed too.
- **Checked**: 287 solid pieces, the nearest 1.97 m from a road edge, none inside another object; doorsteps, walkers and pizza delivery pass;
  poles, lamps and cables stand where they were.
- **Cost**: 0.04 to 0.20 ms a frame at six street spots (2 to 7 % more), up to 260 draw calls.

## Starlit Curios, the fortune teller's shop, and flat cards for the far forest (2026-12-24)
- **Building** (`scenes/buildings/town/MysticShop.tscn`, shell `mystic_shell.glb` from `mystic_shell.py`): an octagonal tower cottage with a
  witch's-hat roof and a crooked chimney, lavender plaster, round windows, an arched door and a rose window at the back. It stands outside the
  town centre, in the open meadow south-east of the town (112, 266), door towards the highway, under `Town/Buildings/Outskirts`. A dirt footpath
  (`Town/Roads/FootpathMystic`) joins it to the nearest street, and the phone map has a crescent icon ("Starlit Curios").
- **Rules like the other shops**: wall colliders round the octagon with a 1.5 m door, a roof collider, a `Schedule` (Tuesday-Sunday, 13:00-22:00:
  the door says "Closed" and the keeper goes home outside those hours), ceiling lights (warm in the middle, violet round the crystal ball, green
  at the cauldron) and an `Interior` that is only shown within 38 m (`near_only.gd`, no shadows). A player capsule reaches every spot of the room
  from the door (54 m2 walkable).
- **Madame Odalys** (`scripts/npc/mystic_owner.gd`, class `MysticOwner`, a `Talker`) sits behind the reading table. Nothing is for sale: she greets
  you (first time and when you come back), reads three tarot cards for you (21 cards with dry, hoax-flavoured meanings; she gets tired of readings),
  talks about the herbs and the cabinet, and admits it is theatre. `_story_answers()` is an empty hook for the storyline you will tell me later.
- **Props**: 35 models in `assets/models/mystic/` (table, chairs, shelves, cabinet, herb rack, cauldron, crystals, odd plants, owl, wheel, tapestry,
  hanging lanterns, chandelier, flagstones, mushroom ring, bottle tree, moon signpost...), made by `mystic_props.py`; the sign is
  `assets/models/signs/mystic.glb` (`signs.py`).
- **Vine cards**: flat transparent cards with a painted vine picture (`assets/textures/vines/vine_hang|climb|patch.png`, materials
  `assets/materials/vine_*.tres`, scenes `scenes/props/vines/`) put on the walls and under the eaves instead of modelled ivy; each is 2
  triangles. Reuse them anywhere: `vine_hang` hangs from its top edge, `vine_climb` grows up from its base, `vine_patch` is a corner patch.
- **Moved for it**: two trees (`Town/Trees/Tree21`, `Tree24`) stood in its garden and were moved a few metres.
- **Cost**: standing inside, the furnishings add 53 draw calls and about 37 thousand triangles (345 draw calls and 589k triangles with them,
  292 and 552k without); the interior is hidden beyond 38 m.
- **Flat cards for the far forest** (`hill_forest.gd`, `assets/shaders/forest_card.gdshader`, `assets/textures/trees/pine_card.png`): the far
  trees are now a card with a picture of the pine (2 triangles, was a 12-triangle cone), turned to face you around the vertical axis only;
  the 3D pine (about 480 triangles) is used within 80 m (was 170 m) and the two cross-fade. The card is lit by the world's light (it goes dark
  at night) and darkened a little (`brightness` 0.8); its trunk is darkened in the picture. From the same viewpoints the picture needs 25-50%
  fewer triangles than before (442k against 591k, 189k against 380k, 777k against 840k) with the same or fewer draw calls. If `tree2.glb`
  changes, render it again (a side view, 480 x 800 px, y -1 to 7) and darken its trunk.

## Emir, the farmer, at the lake (2026-12-24, awake and fishing since 2026-12-25)
- **Who:** an old weathered farmer drawn from your picture `RAW/phantoss-refs/assets/ref/farmer.png`: tanned wrinkled face, bushy grey
  brows, grey-white moustache and beard, brown hair, an olive work shirt with the sleeves rolled up, dark bib overalls with a belt, dark
  trousers, boots, a straw hat and a stalk of wheat in his mouth. It is the normal male body with four new layer textures made by
  `tools/make_farmer_textures.py` (`face/npc_farmer`, `hair/npc_farmer`, `shirt/npc_farmer_overalls`, `pants/npc_farmer_trousers`; skin
  `weathered`, shoes `boots`). Textures whose name starts with `npc_` are never offered in the creator and never handed out at random
  (`CharacterLibrary._scan`). His look is made in `Farmer._enter_tree` (`CharacterRegistry.set_look`), so it never changes.
- **Straw hat:** `HeadAccessories` entry `straw` (`hat_straw.glb`) marked `hidden`: the creator's Hats tab skips it, nothing unlocks it. The
  wheat stalk (`straw_stalk.glb`) hangs on his head bone. Both are made by `blender_scripts/hats.py` (`straw()`, `stalk()`).
- **Camp:** `scenes/props/farmer_camp.tscn` at `Town/Props/FarmerCamp`, (231, 125), on the lake's EAST shore (the barn side), its -z towards
  the water: folding chair, Emir, his rod on a forked stick, an empty bucket and the campfire. Move the camp as one thing; the float
  is put on the water at `WaitingRod.float_spot`, so keep the lake in front of it.
- **`Farmer`** (a `Talker`): SITTING, STANDING or MOVING. Sitting is a `RiderPose` (no clip); he breathes and looks along the shore while you are
  within 32 m. Talk to him and only his head turns. A punch gets him to his feet beside the chair (`SitterCombatant`) and he fights like
  anybody; 20 s (`sit_after`) after he was last busy he sits down again.
- **`WaitingRod`** (scripts/props/waiting_rod.gd): the leaning rod with its line and a bobbing float. It twitches now and then; nothing bites.
- **Hammock:** `scenes/props/farmer_hammock.tscn` at `Town/Props/FarmerHammock` (244, 127) is decoration now: `hammock.glb`, its two trees, the stool.

## Campfire and cooking (2026-12-25)
- **`Campfire`** (`scenes/props/campfire.tscn`, scripts/props/campfire.gd): E opens `CampfirePanel`: one place for the raw fish, the **Cook** button (a bar
  fills in `cook_seconds`, 6 s) and one place for what is done; click things to move them between there and your hotbar. It goes on cooking
  with the panel shut, and the fish lies on the grate. The place for what is done has to be empty to cook the next one.
- **What can be cooked is data:** an `ItemData` with `cooks_into` (only the four raw fish so far). The size stays.
- **Fire, smoke, sparks and the flickering light** run only while you are within `near` (45 m).
- What lies on it is kept per `fire_id` and saved (`SaveGame` "campfires"). Give a second campfire its own `fire_id`.

## PHANTOSS: the new-game opening, the tutorial and the navigation arrow (2026-12-24)
- **The game is called PHANTOSS** (`config/name`, the main menu title, the export preset). The folder of saves and settings keeps its old name
  (`config/custom_user_dir_name="WarehouseSimulator"`) so nobody loses a save.
- **Navigation** (autoload, `scripts/core/navigation.gd`): the WAYPOINTS the game points you at. Each has an **importance**, a whole number (`Navigation.Importance`):
  `PLAYER` 0 (your click on the map), `QUEST` 1 (quests, the tutorial), `JOB` 2 (work with a clock: the pizza delivery); any other number works, higher wins. Any number of
  waypoints can share one importance. **Only the highest importance there is right now is shown** (`shown_points()`): the others wait and come back when those
  are gone. Among the shown ones the arrow follows the CLOSEST, and changes only when another is 3 m closer (`SWITCH_MARGIN`), so it does not jump to and fro.
  - Set one with `set_point(id, Vector3, importance, colour, label)` (a spot on a floor) or `drop_point(id, Vector2(x, z), importance, colour, label)` (a spot on the map:
    it falls from the sky onto the ground); take it away with `clear_point(id)`. An id exists once, so your own (`PERSONAL`) is always the only one. It goes when you get within 5 m.
  - Shown waypoints above `PLAYER` get a **beacon** by themselves (`FlagBeacon`, `scripts/world/flag_beacon.gd`): a 90 m beam (`flag_beam.gdshader`, wider the further away you are, no
    fog) and a ring round the exact spot (`flag_ring.gdshader`), in the waypoint's colour. Never build a beacon of your own.
  - The phone's map has a pin for EVERY waypoint, also the waiting ones (the followed one bigger). A waypoint only counts in the scene it was set in: one in the town
    shows nothing in the warehouse. `set_arrow_hidden(reason, bool)` hides the arrow and the beacons for a cutscene.
  **The arrow is HUD only**: it is not in the game world. It lives in a transparent `SubViewport` box of its own (`HUD_BOX`, top middle of the screen under
  the pizza job's clock and pay, `HUD_TOP`): `SubViewport > Camera3D` and `NavigationPivot > ArrowModel` (the imported glb, never touched). The camera
  stands still and looks LEVEL from right behind the arrow (0 degrees). **The direction** is taken from an invisible point `FACE_POINT` (1.5 m) in front of your
  face; near a target it comes closer (half the distance at most) so it is never behind the target. That direction, split along your level right and ahead, gives
  the turn and the tilt. The tilt is measured from where you LOOK: looking straight at the target the arrow points straight away from you (you see it end-on), look
  above it and it points down, look below it and it points up (at most `MAX_TILT`, 50 degrees). Your own look only counts for targets in front of you. A flat arrow
  seen level from its side is only a plank, so `_pose_arrow` leans its top towards you (`LEAN_SIDE`) as it turns sideways or back. The model is hung on its own
  middle. **A point dropped on the map** (`Navigation.drop_point(id, Vector2(x, z), ...)`) falls from the sky and lands on the first GROUND below: roofs, trees and
  the invisible border walls are passed through (`_ground_under`), so the arrow aims at the road. In the warehouse it waits until the town is there. Points set with
  `set_point` stand on a floor and are aimed at `AIM_HEIGHT` above it (its last argument, `lift`). **No flipping**: the turn is counted on past a full turn (`_aim`) instead of jumping from +180 to
  -180. Easing a wrapped angle (`lerp_angle`) made the arrow take the short cut BACKWARDS when you spun fast. The model is drawn solid and the finished picture
  is made see-through (`HUD_ALPHA`), so the bottom never shows through the top. The distance is a plain 2D
  label drawn in FRONT of the arrow, in the middle of the box. It eases to a new aim (`TURN_SPEED`) instead of snapping. The model (`nav_arrow.glb`) is green and
  half transparent, unlit, back faces skipped, one colour for every pointer (the colour of a point only shows on the map pin).
- **Map clicks** (`MapView._click`): a click that does not move (6 px) drops your own point there (on a place's icon it goes to the place);
  clicking within 16 px of it takes it away. Dragging still moves the map. Pins are drawn for every point, the arrow's bigger.
- **Intro cinematic** (`scripts/ui/intro_cinematic.gd`, `IntroCinematic.begin_new_game`, called by the Player in place of the creator): you stand at
  the pharmacy counter; Nora says "You can use these when you are having a bad dream." (subtitle), the camera drops from her face to her hand
  while she holds out a box of PHANTOSS (`phantoss_box.glb`; her arm is aimed by code), you shut your eyes, and wake up beside your own bed
  (the same camera as when you sleep), blinking awake and standing up. Then the creator opens at the mirror as before. The loading screen stays
  up until the pharmacy is staged (`IntroCinematic.active`); the clock stops, the HUD, the tutorial and the arrow wait. The pharmacy opens at
  09:00 and the game starts at 08:00, so `ShopSchedule.hold_open(true)` keeps Nora there for the scene. Only for a new game.
- **Tutorial** (autoload, `scripts/core/tutorial.gd`): cards in the top right, each asks for one thing and goes only when you did it: look
  around (turn the head 1.6 rad) -> walk (press W, A, S and D; the keys light up) -> get your apartment key (from the wardrobe; arrow to it) ->
  unlock the door (arrow to it) -> get on the bicycle (the one outside in the park; arrow to it, done when you ride it) -> go to the warehouse
  (NO arrow on purpose: you find it, or open the map and drop your own pin; done when its inside starts to load) with an
  OPTIONAL second card "Open the map" (Esc / M) that never holds anything up. Saved with the game (`tutorial`: stage, needs_key, door); an old
  save counts as finished with a plain door. Paused by `Tutorial.hold(reason, true)`, and while the creator is open. The texts are on purpose:
  this is the one place the game explains itself.
- **Flat door** (`HomeDoor`, on `Flat3Door` of `HomeApartment` only): from the corridor an ordinary door. From INSIDE it will not open without
  the apartment key (`apartment_key.tres`, a brass key with a red tag, `apartment_key.glb`) in your hotbar: the prompt says "Open the flat 3
  door" until you try, then "Locked (flat 3 door)" (the usual learn-by-trying rule). The first time you use it with the key, the key is USED UP
  (`Tutorial.use_key`) and the door is unlocked for good (`Tutorial.door_unlocked`): after that it is a plain door. A new game puts the key in the wardrobe
  (`Tutorial.start_new_game`, called by the main menu). An old save has no key rule.
- Sound hooks (silent until you add the files): `tutorial_step`, `door_unlock`, `intro_handover`.
