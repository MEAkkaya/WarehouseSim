# Warehouse decoration (the cliche factory look)

The warehouse is dressed with generated decoration built from primitives and shared materials, so it works without any new model or
texture. Everything is a placeholder for the better assets in [WAREHOUSE_ASSET_WISHLIST.md](WAREHOUSE_ASSET_WISHLIST.md).

## What was done

| Part | Where | What |
|---|---|---|
| Floor | `assets/shaders/warehouse_floor.gdshader` + `assets/materials/warehouse_floor.tres` | polished stone slabs from your marble textures (`marble_01_diff/arm/nor_gl_1k`), mapped from world coordinates, one repeat per 6 m, with soft mottling so the repeat does not show, ARM = ambient occlusion / roughness (multiplied by `polish` to make it glossy), a normal map and a clear coat. The old procedural polished concrete is still in the shader (`use_marble` = 0). Used by the warehouse floors and the lobby floor (world.tscn) |
| Walls and ceiling | `assets/shaders/warehouse_wall.gdshader` + `assets/materials/warehouse_wall.tres` | glossy dark-teal dado with a yellow stripe; above it your **corrugated iron** (`corrugated_iron_*`, 1 m per repeat = a real sheet pitch) with vertical panel seams, grime and a dark band under the roof; the underside of the roof is corrugated iron too. Applied to `Mat_wall` (warehouse.tscn) and `Mat_shell` (world.tscn: the outside faces of the shell get the same look) |
| Lamps | `scripts/world/ceiling_lights.gd` | the flat panels became hanging high-bay domes on two chains (MultiMesh); the lights themselves are unchanged (`spacing`, `light_range`, `energy`) |
| Everything else | `scripts/world/warehouse_decor.gd` (`WarehouseDecor`) | see below |
| Hazard stripes, light shafts | `assets/shaders/hazard_stripes.gdshader`, `light_shaft.gdshader` | yellow/black stripes from world coordinates; fake daylight shafts (additive, fade with the sun) |
| Barrels, CCTV cameras | `warehouse.tscn` nodes `Barrels`, `Cameras` | real nodes you can move (barrel.tscn, cctv_camera.tscn) |

`WarehouseDecor` has two instances: `Decor` in `scenes/levels/warehouse.tscn` (rooms 1-6, created and deleted with the interior) and
`HallDecor` in `scenes/levels/world.tscn` (room 0 = the entrance hall and office, always loaded). `rooms` are indexes into
`WarehouseLayout.LIGHT_ROOMS`. Switches (exports): `trusses`, `pipes`, `pilasters`, `fans`, `crane`, `skylights`, `markings`, `signs`,
`stains`, `reflections`, `hall_props`.

What it builds:
- **Roof trusses** (Warren lattice, every ~5.5 m across the short side) and purlins; one MultiMesh for all beams.
- **Pipes** along the long walls: red (sprinkler), blue (water), yellow (gas), grey cable tray, brackets every 3 m.
- **Steel pilasters** against the corridor and stock room walls every ~7 m, with yellow/black foot guards and an extinguisher on every
  second one. They keep clear of the door gaps (`CLEAR` in the script).
- **Wall fans** (turning blades, grille) high on the south wall of the corridor, on alternate walls in the stock room.
- **Overhead gantry crane** over the corridor: two runway beams, a yellow bridge that rolls along them, a trolley that crosses it, chain
  and hook. It moves by itself (`_process`: 40 s per trip along the corridor, 13 s across) and is 6.35 m up, above everyone.
- **Skylights** with shafts of light in the corridor, Y room and stock room, and three **dock doors** with daylight windows in the
  corridor's south wall (decoration: the real loading gap is at x 23..29.5). The shafts, skylights and windows follow the sun
  (`GameState.get_sun_height()`) and are dark at night and in a blackout.
- **Floor markings** in the corridor: yellow lane lines, hazard hatches in front of doors and the loading gap, an outline around the
  robot, floor text ("LOADING", "DOCK 1", "MIND THE FORKLIFT"). Thin boxes just above the floor (no textures).
- **Decals** (your `assets/textures/decals`; `Decal` nodes, fading out with distance): dark leak and splatter stains on the floor in every big room; rust streaks (`leakage`) under the pipes, fans and windows; grease splatters near the robot and the forklift; litter along the foot of some walls. `leakage_soft.png` / `industrial_leak_soft.png` are copies with the edges faded so the square outline does not show. No cracks (the concrete crack does not belong on marble or corrugated iron) and nothing gory: the blood, hand smear and HELP graffiti decals are not used.
- **Diamond plates** (`metal_plate_*`, triplanar) as dock levelers in front of the three dock doors; the hall benches use the `wood_table_*` textures.
- **A reflection probe per room** (updates once): the polished floor reflects the room, not the sky.
- **Beacons** (orange, pulsing, with a small light), **traffic cones**, **wet floor A-frames**, **signs** (company banner, "SAFETY FIRST
  (PRODUCTIVITY SECOND)", "DAYS WITHOUT AN ACCIDENT: 0", green EXIT signs), giant slogan "SAFETY - EFFICIENCY - OBEDIENCE" on the north wall.
- **Entrance hall and office:** 12 lockers, two vending machines, a notice board with memos, two benches, five sad plants, banners
  ("THE COMPANY LOVES YOU. YOU OWE THE COMPANY."), welcome mat; the lockers, machines, benches and plants have collision.

The black market dealer (`scenes/npc/black_market_npc.tscn`) was removed from the warehouse; the scene and script are still in the project but
nothing uses them.

## Height and the extra stock room (second pass)
- **The roof is 13 m** (`WarehouseLayout.CEILING`) over everything except the hall and office (8.5 m, `HALL_CEILING`): the walls and roofs in world.tscn
  (`WarehouseShell`) and warehouse.tscn were raised (the hall stays low, so the building steps down at x = 10). `WarehouseLayout.ceiling_for_room()` /
  `truss_bottom_for_room()` give the heights per room; `WarehouseDecor`, `CeilingLights` and the wall shader (dark band under the roof) use them.
  Trusses are 1 m deep, the lamps hang on long chains 8 m above the floor (so the floor is still lit), the pipes run higher up the walls, the ducts
  (`Ventilation` in warehouse.tscn) were lifted 3.6 m to hang under the trusses. The wrecking balls keep their old pivot height (a rod from the roof, `PIVOT_HEIGHT`).
- **Extra stock room:** pallet racking 8.75 m tall (blue uprights, orange beams, 5 levels) along both long walls (two pieces each) and the back wall,
  plus three double-row islands in the middle (`ISLAND_X`, each cut by a cross aisle at z -69 .. -62, aisles of about 3 m), every pallet position loaded
  with cardboard boxes (a few empty), four pallets on the floor, a forklift (`StockForklift`) and a hand pallet truck in the cross aisle. The boxes are MultiMeshes:
  decoration only, no interaction; the racks have collision. The old small interactive shelves (ShelfA1..C3) are gone. The three blue "restock pallet" crate stacks stay.

## Textures used and not used
Used: marble (floor), corrugated iron (walls, roof), metal plate (dock plates), wood_table (hall benches), decals leakage, industrial_leak, splatter,
litter_edge (+ normal). Not used: concrete crack (waiting for a concrete surface), blood splatter, hand smear and HELP graffiti (removed on request),
the four road signs, white/yellow road lines, caution stripes (the hazard shader draws the same stripes; the texture could replace it).
The `.import` files of the marble, corrugated iron, metal plate, wood and decal textures have mipmaps switched on (they were off): without them
the textures shimmer in the distance.

## Changing it
- Positions and counts are constants in `warehouse_decor.gd` (look for the `_add_...` functions; the door gaps are in `CLEAR`).
- Colours of the walls and floor are shader uniforms (`assets/shaders/warehouse_*.gdshader`, `Mat_*` in the scenes).
- When you move a wall in the editor, check the pilasters, dock doors, fans, signs and markings next to it.
- Things at floor level that the NPCs walk through (cones, wet floor signs, floor lines) have no collision on purpose.

## Cost (measured in the corridor, 1280x720, with the town drawn outside)
About +330 draw calls in the corridor view, +100 in the Y room, +70 in the stock room; the frame rate did not change (~197 fps with and
without). The interior builds in well under a second.
