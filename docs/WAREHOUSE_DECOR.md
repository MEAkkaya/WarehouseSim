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

`WarehouseDecor` has two instances: `Decor` in `scenes/levels/warehouse.tscn` (rooms 1-3: the warehouse floor, created
and deleted with the interior) and `HallDecor` in `scenes/levels/world.tscn` (room 0 = the staff lobby, always loaded).
`rooms` are indexes into `WarehouseLayout.LIGHT_ROOMS`. Switches (exports): `trusses`, `pipes`, `pilasters`, `fans`,
`skylights`, `markings`, `signs`, `stains`, `reflections`, `hall_props`, `stock_racks`, `wall_decals`.

What it builds:
- **Roof trusses** (Warren lattice) and purlins; one MultiMesh for all beams.
- **Pipes** along the outer walls: red (sprinkler), blue (water), yellow (gas), grey cable tray.
- **Steel columns** against the outer walls, with yellow/black foot guards and an extinguisher on every third one.
- **Wall fans** (turning blades, grille) high on the west, east and south walls.
- **Skylights** with shafts of light (one row per roof band), and **dock doors** with daylight windows along the front
  wall (docks 1-3 and 5-6; dock 4 is the real loading gap at x 30..36.5). Shafts, skylights and windows follow the sun
  (`GameState.get_sun_height()`) and are dark at night and in a blackout.
- **Reserve stock racking:** 8.75 m pallet racking (blue uprights, orange beams) along the back wall and behind the
  walkway wall, loaded with cardboard boxes (MultiMeshes: decoration only; the racks have collision), loose pallets and
  a hand pallet truck.
- **Floor markings:** yellow walkway lines, hazard hatches at the lobby door and loading gap, an outline around the robot,
  floor text. Lines only, no painted slabs, so the floor heating event shows the whole floor as hot.
- **Decals** (your `assets/textures/decals`): dark leak and splatter stains, rust streaks, grease near the robot and
  forklift, litter along walls. No cracks and nothing gory.
- **Diamond plates** (`metal_plate_*`) as dock levelers in front of the dock doors.
- **A reflection probe per room** (updates once).
- **Beacons** at the loading gap, **traffic cones**, **wet floor A-frames**, **signs** and wall lettering.
- **Staff lobby:** lockers, metal detector, turnstiles, time clock, vending machines, bench, notice board, plants,
  banners, welcome mat.

The gantry crane of the old building was removed.

## Textures used and not used
Used: marble (floor), corrugated iron (walls, roof), metal plate (dock plates), wood_table (hall benches), decals leakage, industrial_leak, splatter,
litter_edge (+ normal). Not used: concrete crack (waiting for a concrete surface), blood splatter, hand smear and HELP graffiti (removed on request),
the four road signs, white/yellow road lines, caution stripes (the hazard shader draws the same stripes; the texture could replace it).
The `.import` files of the marble, corrugated iron, metal plate, wood and decal textures have mipmaps switched on (they were off): without them
the textures shimmer in the distance.

## Changing it
- Positions and counts are written in `warehouse_decor.gd` (look for the `_add_...` functions).
- Colours of the walls and floor are shader uniforms (`assets/shaders/warehouse_*.gdshader`, `Mat_*` in the scenes).
- When you move a wall in the editor, check the columns, dock doors, fans, signs and markings next to it.
- Things at floor level that you walk through (cones, wet floor signs, floor lines) have no collision on purpose.

## Cost
Test views of the finished warehouse (1280x720, town drawn outside, 2026-12-14) took 2 to 4 ms a frame on this PC, with
up to about 4,900 draw calls in the views towards the shipping end.
