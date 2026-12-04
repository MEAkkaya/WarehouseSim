# World map (stub)

Sketch by the designer: [map_stub.png](map_stub.png). Not to scale.

## Overview
- **Neighbourhood**: lots of houses and shop spots; buildings stay empty shells for now.
- **Train station** (under construction): will allow travel to other areas later.
- **Truck** parks on a yard east of the loading area.
- NOTE: the town layout was redone after the first sketch to follow an aerial photo
  (see "Town" below); the sea/rocky beach of the first sketch is gone, replaced by lakes.
- **Warehouse** (north): loading area + reception/boxes at the south, three shelf
  regions (X east, Z west, Y north across the top), and a separate **Storage**
  room to the east (bulk boxes for restocking, Phase 3).

## The gambling flat
Two standard apartment blocks stand on the neighbourhood's south street at (44.5, 127.5) and (60.5, 128.5). In the first one the first-floor
left flat is the shady **Back Room** (Mon-Fri); it is marked on the phone map and listed in the Places app. The night club was removed for now.

## Police station
`scenes/buildings/town/PoliceStation.tscn` (16 x 12 m) at (34, 74.5) on High Street, replacing the model that was removed: lobby with a front desk,
benches and wanted posters; behind a locked door three holding cells with bars; an open office area (3 desks), the chief's office (locked) and
two patrol cars and a flag pole outside. The front door and the office door open; the cells and the chief's room are locked.

## Warehouse layout (the big version, as the walls stand after the last editor changes)
```
 z=-80.7  +---------------- EXTRA STOCK ROOM (x 23.2..45.5) --------------+
          |  tall racks, 3 rack islands, forklift, crate stacks              |
 z=-51.4  +-----------------------[ opening ]----------------------------+
          z -51.4..-39.5          | passage x 33.6..42.1 (floor in warehouse.tscn, walls + roof in the shell)
 z=-39.5  +-------------------------[ opening ]-----------------------------+
          |  Y room (8 corridors), 2nd floor over both ends                |   x 9.85..53.65
 z=-27.7  +-----------+---------+------------------+-------+---------------+
          |  Z room   | utility |      X room                                |
 z=-4.8   +--[door]---+---------+--------------------[door]----------------+
          | HALL |      CORRIDOR (desk, dispensers, belt, robot, pallet)    |
 z=10     +--[door]-+----+----+--[LOADING GAP x 23..29.5, garage door]----+
          x=10  (hall + office are west of x=10)                            x=53.5
```
All walls and the roof: the warehouse proper is 13 m high (`WarehouseLayout.CEILING` = 13); the hall and office are 8.5 m (`HALL_CEILING`). The second floor's top is 3.8 m; the extra stock room has 8.75 m racking, a forklift and a pallet jack; the ladder-ramp (second-floor backup, walk up it) lives in the cross aisle at the south end of the gap between the two halves of the second floor.
The OUTER shell (outer walls, roofs, the walls around the stock room and the passage, the garage door) is in `world.tscn`
(`WarehouseShell`, always loaded); the rooms' floors and inner walls are in `warehouse.tscn` (loaded while you are inside).
When you move one of them, move the other (the shell follows the floors).
Aisles between the shelf rows are 2.6 m wide (`StorageRegion.aisle_width`), the rooms have 2-3 m of free floor around the shelves.
Outside: plaza + parking (west), the loading yard (the trucks) south of the corridor, in front of the loading gap.
Older layouts are kept for reference in docs/old_layout/.

## Warehouse look
The floor is polished concrete, the walls have a dark-teal dado with a yellow stripe, the roof is ribbed steel on trusses with hanging dome lamps; pipes,
pilasters with hazard guards, wall fans, a moving gantry crane, dock doors with daylight windows, skylight shafts, floor markings, signs, and a furnished
entrance hall/office. See [WAREHOUSE_DECOR.md](WAREHOUSE_DECOR.md) (what exists, how to change it) and [WAREHOUSE_ASSET_WISHLIST.md](WAREHOUSE_ASSET_WISHLIST.md) (models and
textures that would replace the generated placeholders).

## Storeroom regions (built: `scripts/world/storage_region.gd`)
Regions X, Y and Z are blocks of parallel corridors made of free-standing boltless
shelves (`boltlessshelf.glb`, one layer per shelf, stacked). Shelves stand back
to back between corridors; there are no walls inside the regions.

| Region | Corridors | Notes |
|---|---|---|
| X | 5 (A-E) | east, below Y |
| Z | 5 (A-E) | west, below Y |
| Y | 8 (A-H) | north, across the top |

Each corridor has 10 columns (5 per side) and 4 shelf levels = 40 shelves, so X/Z
have 200 shelves each and Y has 320. Counts are exports on the region node
(`corridor_count`, `columns_per_side`, `levels`, `aisle_width`).

## Shelf IDs
`<region><corridor letter> <column> <level>` - e.g. **XC 04 03**:
region X, corridor C (3rd), column 04, level 03 (3rd board, counted from the bottom).

- Walking into a corridor from its entrance: the **left** side holds the **odd**
  columns, the **right** side the **even** columns.
- Columns grow as you walk further in: 01 (left) / 02 (right) are at the entrance,
  03 / 04 behind them, and so on.
- Levels count from the bottom starting at 1.
- Shelves are created empty. Items will be assigned per ID later
  (`StorageRegion.get_shelf("XC 04 03")`).

## Test level placement
`scenes/levels/warehouse.tscn`: the old work area (desk, box piles, pallet, the 9
test shelves on the back wall) stays around the origin; the regions sit north of
the work area (Z at x -22.8, X at x 4.8, both starting z -8; Y at x -14.4, z -19.7).
The test back wall was removed; the 9 test shelves stand free as 3 stacks of 3.

## Route through the storeroom (built)
The storeroom is a one-way loop: **entrance door (reception wall, above region X) ->
X -> up to the cross aisle -> Y (up one corridor, along the north aisle, down
another) -> Z -> exit door (reception wall, below Z)**. A divider wall between X
and Z, closed corners at the cross aisle and the outer walls force this order.
Verified with a flood fill over the physics world: with Y blocked off, Z and the
exit are unreachable from the entrance. (The doors are open gaps, so walking
backwards is possible; real one-way doors/turnstiles come later.)

## Scenes
- `scenes/levels/world.tscn` - MAIN SCENE: sky/sun/moon, player, town, warehouse
  shell (outer walls + door) and the `WarehouseSite` entrance logic.
- `scenes/levels/warehouse.tscn` - the INTERIOR only: floor, work area, storeroom
  regions, inner walls. Created when you walk in, deleted when you walk out.
- The town is part of `world.tscn` (node `Town`); see "Town" below.

## Town (built: blockout from an aerial reference photo)
Reference: [map_reference_photo.webp](map_reference_photo.webp). The town is generated
as ordinary nodes in `world.tscn` under `Town` (ground, roads, railway, lakes, fields,
buildings, props, trees: move them in the editor). Only the neighbourhood's houses, the
sidewalks and the vegetation are generated at start-up by `scripts/world/town_builder.gd`,
which first reads those nodes so nothing lands on them (see docs/SYSTEMS.md "Town").
Map coordinates are metres, x east, z south, origin = warehouse centre.

- **Industrial terrain** (north-west, around the warehouse): paved estate with ring
  roads (the bigger warehouse leaves no room for the random factory boxes of the first
  version: place `Buildings/Industrial` boxes by hand); truck yard east of the warehouse.
- **Neighbourhood** (south-west): 74 houses with pitched roofs, 7 apartment blocks (all placed nodes under
  `Town/Buildings/Houses`, `House01`..`Apartment07`) on a street grid, a
  shopping street with 6 shops on the entrance street.
- **Railway and main road** curve between industry and neighbourhood; the station
  (under construction, with a train car) sits on the rail beside the neighbourhood.
- **Lakes** (south-east): three lakes, one with a sand beach, ringed with trees and
  with an open shore (you can wade in and float; a bike ridden in sinks); each lake is a real basin (bank, bed, water 0.7 m below the ground). **Farmland** with farm buildings and hedgerows
  to the east. Woods between neighbourhood and lakes.
- **Park**: west of the neighbourhood, (-46, 120): lawn, benches, trees, lamps and a dog-park pen (`Town/Props/Park`).
- **Trees**: 238 instances of `scenes/props/tree.tscn` (your tree1.glb + a trunk collider)
  placed by hand under `Town/Trees` in `world.tscn` with random rotations: rings around the
  lakes, woods and hedgerows along the fields. Move/delete/add them in the editor.
- **Waffle Diner** (a size study): east of the main road at (178, 62), front facing south, with its parking lot; see docs/BUILDING_SIZES.md.
- **Cliffs**: a cliff wall (about 40 m high) closes the town on every side, just behind the invisible border walls.
- **Tunnels**: the main road leaves the map through two tunnels, north (185, -95) and west (-60, 298); each is a node under `Town/Tunnels`. The main road got two extra points so it meets the border straight.
- **World border**: invisible walls around x -60..360, z -95..300, a huge ground slab
  beyond it, and distance fog (colour follows the sky) so the edge is never seen.
  Far chunks of houses/trees are also not drawn beyond `view_distance` (330 m).
- You spawn on the entrance street in the neighbourhood (about 85 m from the door); the bike and the skateboard lie just
  ahead.
- **Skate spot** on the paving east of the warehouse, around (100, 4) (`Town/Props/SkateSpot`): two facing quarter pipes, a
  flat rail, a ledge, a kicker, a manual pad and a bench (see "The skateboard" in docs/SYSTEMS.md).
- **Home-made skate park** in the field north of the barn, beside the farm track, around (276, 63)
  (`Town/Props/FarmSkatePark`): plywood ramps, a pipe rail, a beam, pallets and a "SKATE HERE" sign.

## Lobby (built)
Behind the outer door is a small lobby (16 x 5 m) that belongs to the building shell
and is ALWAYS loaded, so entering never shows an unloaded room. A second wall with
the "WAREHOUSE FLOOR - CLOCK IN" door separates it from the warehouse floor. Standing
in the lobby loads the interior; the inner door stays shut until it is ready, then
slides down into the floor. Stepping onto the floor clocks you in; stepping back into
the lobby clocks you out (what you carry stays behind); leaving to town deletes the
interior. Logic: `scripts/world/warehouse_site.gd` (LobbyZone and WorkZone).

## The town now (small-town layout, hand-editable)
The neighbourhood was redone as an organic small town (the old grid of straight streets and ~55 block houses is gone). Everything below is a node under `Town` in
`scenes/levels/world.tscn`: move, delete and add them in the editor.
- **Roads** (`Town/Roads`, `TownRoad` Path3Ds): `EntranceStreet` (the spine from the warehouse, straight past the shops, then curving south-west to the station),
  `HighStreet` (the main east-west street, bending past the park to the diner and the main road), `GreenStreet` (a loop round the central park),
  `MapleLane` + `NorthLane` + `OrchardLane` (the west side, kept inside the playable area: x > -60), `HillCourt` (a cul-de-sac in the north-east), `TerraceRoad` (a long curve in the south, ending at the
  main road) and `LakeRoad`. `IndustrialRoad`, `MainRoad` and the railway are unchanged.
- **Town centre**: the **central park** (`Town/Props/CentralPark`: fountain, paths, benches, 3 trash bins, lamps, trees) with six apartment blocks around it
  (`Town/Buildings/Apartments`; `HomeApartment` is the player's block, flat 3 on the first floor) and the two special apartment buildings (gambling room, night club) on its south side.
- **Outer parts**: 9 American houses on flat lots along the outer streets (`Town/Buildings/AmericanHouses`, scene `american_lot_flat.tscn` = house + driveway + path + mailbox + bushes)
  and the terraced suburb block with two more (`AmericanSuburb`, south). Everything must stay inside `TownLayout.BOUNDS` (x from -60): beyond it are the invisible walls.
- **Sidewalks**: real nodes under `Town/Sidewalks/<road>/` (tiles `L001...` left side, `R001...` right side of the road, a trailing `r` = a ramp tile at a crossing). 2.0 m wide, 2.2 m long.
  Set back every building from the road by at least `road half width + 2 m`. Only the town streets have them (not `MainRoad` / `IndustrialRoad`).
- Not changed: the warehouse and industrial area, the shops column along the entrance street, the furniture shop, the west park, the diner, the station, lakes, fields, tunnels.

## Town buildings (the main street and the lake)
The six single-rectangle shops (Town/Buildings/Shops) and House03 are gone. In their place, `Town/Buildings/TownCentre` holds 12 buildings made by
a generator (scenes/buildings/town/*.tscn, plain nodes: boxes, your furniture models, SwingDoors). Front = +z in each scene; sizes in metres (width x depth).
| Building | Size | Where | Inside |
|---|---|---|---|
| Bank | 16 x 14 | west side of the entrance street, z 95-109 | teller counter with glass, desks, queue posts; the VAULT (5 x 5.5 m, concrete, locked door + a viewing window: gold bars, cash pallets, deposit boxes); an ATM in the wall outside |
| Library | 15 x 12 | west side, z 112-125 | 12 wall bookcases, 6 double-sided rows (coloured book blocks), reading tables, librarian desk, children's corner |
| Pharmacy | 10 x 8 | east side, z 98-106 | 7 stands: painkillers, bandages, first-aid kit, cough syrup (health) and the three energy pills |
| Bakery, Barber, Pub, Post office, Church | 8x8, 7x8, 10x12, 9x10, 9x17 (the church at x 70-80, z 63-80) | east side z 107-124 and z 127-148, the church east of the hardware store | LOCKED (nothing inside to do): dark shutters instead of windows, a CLOSED sign |
| Market | 14 x 11 | north side of High Street, x 43-57 | 8 vegetable and 3 fruit stands (apple, orange, banana: also stocked in the warehouse) (small health + energy), produce tables, fridges, checkout |
| Hardware store | 11 x 11 | north side of High Street, x 59-70 | 8 stands: screwdriver, hammer, duct tape, padlock, paint, rope, crowbar, ladder; tool shelves |
| Town Clinic | 18 x 13 | east side of the entrance street, south of the post office, z 150-168 | waiting room, reception (pay $25 for full health), 2 exam rooms, a ward with 2 beds: the `WakeSpot` marker is where you wake up after fainting or a knock-out |
| Fishing shop | 9 x 9 | north shore of the beach lake | rod, bait tin, tackle box; aquarium, rod rack |
Outside the lake: the **fishing pier** (`scenes/props/fishing_pier.tscn`, 20 m into the lake; fish from it, from the shore or wading, see "Fishing" in docs/SYSTEMS.md), the **trash
collection** bin left of the shop door (pays for the junk you fish out),
a dirt track from the main road to the shop, and the farm's **well** (`water_well.tscn`, +8 energy, a minute to refill) by the middle barn.
The shop products are `ShopStand` nodes (scripts/props/shop_stand.gd): click to buy one for the item's price (off shift only). The market's produce is on `ShopBasket` nodes instead (scripts/props/shop_basket.gd, a ShopStand drawn as the grocery_basket model at scale 0.27 with the produce heaped inside). Items for the shops are in
data/items with `warehouse = false` (never stocked on the warehouse shelves): 4 medicines, 8 vegetables, fishing gear, 2 fish (nothing gives them yet), 8 tools (the `trash_*` items are lake catches). `ItemData.health_restore`
makes any item heal.
(House01 and House04 were removed to make room for the clinic and the church.)
