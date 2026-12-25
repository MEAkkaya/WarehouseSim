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
two police SUVs you can drive (`car_police.tscn`, placed under `Town/Vehicles`) and a flag pole outside. The front door and the office door open; the cells and the chief's room are locked.

## Warehouse layout (fulfilment centre)
See [WAREHOUSE_BLUEPRINT.md](WAREHOUSE_BLUEPRINT.md) for the floor plan and what each area is.

The OUTER shell (outer walls, roof, the staff lobby, the loading-gap garage door) is in `world.tscn`
(`WarehouseShell`, always loaded); floors, inner walls, shelves and equipment are in `warehouse.tscn` (loaded while you
are inside). Shared coordinates are in `scripts/world/warehouse_layout.gd`. The warehouse is 13 m high
(`WarehouseLayout.CEILING`), the lobby 3.7 m (`HALL_CEILING`). Aisles between shelf rows are 2.6 m
(`StorageRegion.aisle_width`). Outside: the loading yard and trucks south of the front wall.
Older layouts are kept for reference in docs/old_layout/.

## Warehouse look
Polished stone floor, walls with a dark-teal dado and yellow stripe, ribbed steel roof on trusses with hanging dome
lamps, pipes and columns along the outer walls, wall fans, dock doors with daylight windows, skylight shafts, floor
markings, signs and a furnished staff lobby. See [WAREHOUSE_DECOR.md](WAREHOUSE_DECOR.md) and
[WAREHOUSE_ASSET_WISHLIST.md](WAREHOUSE_ASSET_WISHLIST.md).

## Pick towers (built: `scripts/world/storage_region.gd`)
Regions X (west), Y (middle) and Z (east) are blocks of parallel corridors of free-standing boltless shelves
(`boltlessshelf.glb`, one layer per shelf, stacked), side by side in the north half of the hall. Each has 5 corridors
(A-E) of 9 columns per side, 2 to 4 shelves high (random every visit). There are no walls between them.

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

## Scenes
- `scenes/levels/world.tscn` - MAIN SCENE: sky/sun/moon, player, town, warehouse
  shell (outer walls, lobby) and the `WarehouseSite` entrance logic.
- `scenes/levels/warehouse.tscn` - the INTERIOR only: floor, pick towers, reserve and returns walls, equipment.
  Created when you walk in, deleted when you walk out.
- The town is part of `world.tscn` (node `Town`); see "Town" below.

## Town (built: blockout from an aerial reference photo)
Reference: [map_reference_photo.webp](map_reference_photo.webp). The town is generated
as ordinary nodes in `world.tscn` under `Town` (ground, roads, railway, lakes, fields,
buildings, props, sidewalks, signs, trees: move them in the editor). Only the neighbourhood's houses
and the vegetation are generated at start-up by `scripts/world/town_builder.gd`,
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
  with an open shore (you can wade in and float; a bike ridden in sinks); each lake is a real basin (sheer rock bank, sand slope at the beach, water 1 m below the ground). **Farmland** with farm buildings and hedgerows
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
- **Home-made skate park** in the field north of the barn, beside the farm track, around (276, 63)
  (`Town/Props/FarmSkatePark`): plywood ramps, a pipe rail, a beam, pallets and a "SKATE HERE" sign.
- **Cool Kids event** (Summer 22-24 only): the field x 209-255, z 51-85, west of the skate park: the arena, stall and John
  Eagle (`Town/CoolKids`). The BMX course runs from there over the town.
- **Farm animals** by the barn (still placeholders): Wilson the chicken (262, 93) and Jimothy the raccoon (267, 91) on its
  north side, Juan the horse (275, 102) east of it.

## Staff lobby (built)
Behind the main door is the staff lobby (14 x 10 m) that belongs to the building shell and is ALWAYS loaded, so
entering never shows an unloaded room. Standing in it loads the interior; the inner door ("WAREHOUSE FLOOR - CLOCK
IN") stays shut until it is ready, then slides down into the floor. Stepping onto the floor clocks you in; stepping
back into the lobby clocks you out (what you carry stays behind); leaving to town deletes the interior. Logic:
`scripts/world/warehouse_site.gd` (LobbyZone and WorkZone).

## The town now (small-town layout, hand-editable)
The neighbourhood was redone as an organic small town (the old grid of straight streets and ~55 block houses is gone). Everything below is a node under `Town` in
`scenes/levels/world.tscn`: move, delete and add them in the editor.
- **Roads** (`Town/Roads`, `TownRoad` Path3Ds): `EntranceStreet` (the spine from the warehouse, straight past the shops, then curving south-west to the station),
  `HighStreet` (the main east-west street, bending past the park to the diner and the main road), `GreenStreet` (a loop round the central park),
  `MapleLane` + `NorthLane` + `OrchardLane` (the west side, kept inside the playable area: x > -60), `HillCourt` (a cul-de-sac in the north-east), `TerraceRoad` (a long curve in the south, ending at the
  main road) and `LakeRoad`. `IndustrialRoad`, `MainRoad` and the railway are unchanged.
- **Town centre**: the **central park** (`Town/Props/CentralPark`: fountain, paths, benches, 3 trash bins, lamps; no trees, and the grass is the real ground) with six apartment blocks around it
  (`Town/Buildings/Apartments`; `HomeApartment` is the player's block, flat 3 on the first floor) and the two special apartment buildings (gambling room, night club) on its south side.
- **Outer parts**: the old stub houses (9 American lots, the terraced suburb block) are gone. In their place `Town/Buildings/Houses` holds 18 houses and townhouses along TerraceRoad, LakeRoad, NorthLane, OrchardLane and HillCourt:
  `house_a` (brick, gable along the street), `house_b` (siding, bay window), `house_c` (bungalow) from `scenes/buildings/fill/`, plus the terrace pieces. Everything must stay inside `TownLayout.BOUNDS` (x from -60): beyond it are the invisible walls.
- **Roads**: each `TownRoad` is now ONE flat strip mesh (`Surface`, top face only, no box sides, no seams) at its own tiny `lift`, so two roads never share a height and cannot flicker against each other.
  The corners are rounded in code: `smoothing` (default 12 m) is the longest tangent of the rounded corner, 0 = the raw polyline. `get_line()` returns the smoothed line, so lamps, markings, the map and every audit follow the curve.
  Dirt tracks have the lowest lifts, so asphalt covers them at junctions.
- **Sidewalks**: 37 `Sidewalk` nodes under `Town/Sidewalks`, edited by hand (see docs/SYSTEMS.md "Sidewalks and poles").
  Dead ends and junctions are whatever you draw: they no longer follow the road lines.
- **Street props**: `Town/Props/Street/<group>` (Signs 14, Lights 4, Hydrants 4, Furniture 5, Park 6, Yards 5, Big 8), scenes in `scenes/props/street/` (model + a few box colliders; adjust them as you like).
  Big ones: gas station, theatre front, pizzeria and tobacco kiosk are placed with the street props; the two warehouse sheds, storage units and silo cluster went to `Town/Buildings/FillTown`.
- Not changed: the warehouse and industrial area, the shops column along the entrance street, the west park, the diner, the station, lakes, fields, tunnels.

## Changes, 2026-12-22 (your map edits)
- South lake moved and now one circle; the highway's lake-side rail is continuous again and the short sidewalk on the lake
  side is gone. Lakes are sunk with cliff banks.
- **Motel parking** (`Town/Props/MotelParking`): a small lot south of the motel with `DrivewayMotelIn` / `DrivewayMotelOut`
  to the road (no traffic drives into them). The sidewalks of the removed motel road are gone.
- The warehouse car park is unchanged; IndustrialRoad ends short of it and the paved apron connects them.

## Changes, 2026-12-18
- **PlazaStreet** (new road, `Town/Roads/PlazaStreet`) continues EntranceStreet from its old dead end (-54, 186) south and east through the open land to (32, 238). The **theatre** (`TheatreFront1`, now (-20, 214)) and the
  **furniture store** (`FurnitureStore`, now (6, 228)) stand on its north side, facing south. They used to stand right at the industrial zone.
- IndustrialRoad: one line (0, 40) to (160, 40), with sidewalks. HillCourt reaches the highway at (143, 79.5). The highway has guard rails, dead ends get road barriers (see SYSTEMS.md, "Road sides").
- **Gas station** (`GasStation1`) moved to (175.8, 67.4) so the two asphalt driveways (`DrivewayGasIn` / `DrivewayGasOut`, roads named `Driveway*`) fit between it and the highway.
- The odd green field `Field6` in the south-west was removed.

## Changes, 2026-12-16
- **Furniture store** (`Town/Buildings/TownCentre/FurnitureStore`, EntranceStreet side): a building you walk into, with the
  furniture counter inside; it replaces the open-air furniture stall.
- **Apartment block:** every entrance opens onto a stone path (`Town/Props/DoorPaths` and the central park's paths); some blocks,
  a kiosk and a bus stop moved a little for it. `TownLayout.NO_TREES` keeps scattered trees and bushes out of the courtyard.
- **West park:** the dead-end path is gone and the long path reaches both sidewalks.
- The street clock is gone from the map, the entrance street ends before the warehouse lobby, the cinema is "The Gilded Reel".

## Town buildings (the main street and the lake)
The six single-rectangle shops (Town/Buildings/Shops) and House03 are gone. In their place, `Town/Buildings/TownCentre` holds 13 buildings made by
a generator (scenes/buildings/town/*.tscn, plain nodes: boxes, your furniture models, SwingDoors). Front = +z in each scene; sizes in metres (width x depth).
| Building | Size | Where | Inside |
|---|---|---|---|
| Bank | 16 x 14 | west side of the entrance street, z 95-109 | teller counter with glass, desks, queue posts; the VAULT (5 x 5.5 m, concrete, locked door + a viewing window: gold bars, cash pallets, deposit boxes); an ATM in the wall outside |
| Library | 15 x 12 | west side, z 112-125 | 12 wall bookcases, 6 double-sided rows (coloured book blocks), reading tables, librarian desk, children's corner |
| Pharmacy | 10 x 8 | east side, z 98-106 | 7 stands: painkillers, bandages, first-aid kit, cough syrup (health) and the three energy pills |
| Bakery (OPEN since 2026-12-17: baker Rosa, bread/croissant/donut/coffee), Barber, Pub, Post office, Church | 8x8, 7x8, 10x12, 9x10, 9x17 (the church at x 70-80, z 63-80) | east side z 107-124 and z 127-148, the church east of the hardware store | LOCKED (nothing inside to do): dark shutters instead of windows, a CLOSED sign |
| Market | 14 x 11 | north side of High Street, x 43-57 | 8 vegetable and 3 fruit stands (apple, orange, banana: also stocked in the warehouse) (small health + energy), produce tables, fridges, checkout |
| Hardware store | 11 x 11 | north side of High Street, x 59-70 | 8 stands: screwdriver, hammer, duct tape, padlock, paint, rope, crowbar, ladder; tool shelves |
| Sports shop | 13 x 10 | north side of High Street, x 8.5-21.5, z 72-82 (paving to z 84.5) | basketball $25, golf ball $3, golf club $35, golf drone $600, baseball bat $30, skateboard $45, bicycle $180 (stood outside, right of the door) |
| Town Clinic | 18 x 13 | east side of the entrance street, south of the post office, z 150-168 | waiting room, reception (pay $25 for full health), 2 exam rooms, a ward with 2 beds: the `WakeSpot` marker is where you wake up after a knock-out |
| Fishing shop | 9 x 9 | north shore of the beach lake | rod, bait tin, tackle box; aquarium, rod rack |
Outside the lake: the **fishing pier** (`scenes/props/fishing_pier.tscn`, 20 m into the lake; fish from it, from the shore or wading, see "Fishing" in docs/SYSTEMS.md), the **trash
collection** bin left of the shop door (pays for the junk you fish out),
a dirt track from the main road to the shop, and the farm's **well** (`water_well.tscn`, +8 energy, a minute to refill) by the middle barn.
The shop products are `ShopStand` nodes (scripts/props/shop_stand.gd): click to buy one for the item's price (off shift only). The market's produce is on `ShopBasket` nodes instead (scripts/props/shop_basket.gd, a ShopStand drawn as the grocery_basket model at scale 0.27 with the produce heaped inside). Items for the shops are in
data/items with `warehouse = false` (never stocked on the warehouse shelves): 4 medicines, 8 vegetables, fishing gear, 2 fish (nothing gives them yet), 8 tools, 6 sports goods (`SportsShop.tscn`, made from the fishing shop's walls) (the `trash_*` items are lake catches). `ItemData.health_restore`
makes any item heal.
(House01 and House04 were removed to make room for the clinic and the church.)

## Town upgrade 2026-12-15 (exteriors, new buildings, flicker)
- **Shop exteriors**: the 15 enterable buildings (13 under `TownCentre`, `PoliceStation`, `WaffleDiner`) have a low-poly shell from Blender, `assets/models/buildings/<name>_shell.glb`
  (meshes `shell` + `roof`), added as a child node `Shell`. Real wall thickness and openings; the interiors, doors, colliders, scripts and the Clinic `WakeSpot` are as before.
  Details: docs/MODELS.md ("Town buildings, 2026-12-15 (shops)").
- **Moved off the roads**: Waffle Diner now at (105.65, 120.8), Police Station z 70.4, Post Office x 12.5, Clinic x 15.3 / z 160.2 (so the old coordinates in the table above are about 1-4 m out).
- **Non-enterable buildings** (`Town/Buildings/Fill` and `Town/Buildings/FillTown`, scenes `scenes/buildings/fill/<model>.tscn` = glb + a box collider). Each stands 3.2 m back from the road edge, front facing the road
  (checked: no overlap with roads, lakes, fields, the railway or other buildings).
  - Along the south part of `MainRoad` (z 236-290): office block, two mid-rise apartment blocks, fire station, school, small library, corner shop + cafe + laundromat (a terrace), water tower.
  - Town streets and edges: office block (Orchard Lane, x -40), barber + small diner (Entrance Street east side, z 53-64), a 3-house terrace on the wedge west of the south loop (-30, 163),
    a 3-house terrace and a garage on Lake Road, a motel (Hill Court, 100, 69), auto repair (Terrace Road), a 2-house terrace on Main Road (135, 155).
  - Models built but NOT placed: `townhouse` rows beyond those, `warehouse_shed_a/b`, `storage_units`, `grain_silo_cluster`, `parking_garage` (open-sided, would need its own collider).
- **Street assets**: 47 free (CC0) or self-made models in `assets/models/street/` (cars, trees, fences, signs, playground...), credits in docs/CREDITS.md. Not placed in the world yet, like the earlier props
  (traffic light, hydrant, ATM, bus stop...).
- **Apartment loop** (2026-12-16): `GreenStreet` was widened (x 19 to 79, south side at z 147), the apartment block and central park moved
  with it, the two south blocks moved further south, and a flat car park (`Town/Props/ParkingLot`) sits between Green Street and Terrace Road.
  Street cars stand half on the pavement. The chapel on Entrance Street is gone: the town has one church.
- **Library**: three free-standing stacks with aisles and a cross aisle along the back wall.
- **Cars**: all parked cars are drivable (`Town/Vehicles`: street sides, the warehouse parking lot, the police station), see docs/SYSTEMS.md "Cars".
- **Apartments** (2026-12-16): `apartment_block.tscn` and `apartment_block_gamble.tscn` have a new low-poly exterior (`assets/models/buildings/apartment_shell.glb`);
  interiors, doors and collisions as before. Each block's colour is the `wall_color` export on its root (set in world.tscn).
- **Flicker**: each road has its own `lift` (0.010 to 0.030 above the ground) and its pieces are staggered by 0.6 mm, so overlapping roads and bends do not shimmer; the pier end deck and the park paths
  were raised by 1.5 to 3 mm. What is left in a scan (about 260 pairs) is hidden or interior: bottoms of walls on the ground, furniture against walls, floor slabs inside the houses.
- To place another building: instance its wrapper scene under `Town/Buildings/<group>`, y = 0.09; the vegetation and sidewalks avoid every mesh there. Rotation about Y is `yaw`; local +Z is the front.

## Changes, 2026-12-18 (walk-in buildings)
- **Pizzeria** (`Pizzeria1`, (141, 139.7)) now faces NORTH and is a walk-in building (`scenes/buildings/town/Pizzeria.tscn`). `PizzaBikeSpot` is (144.4, 132.8) in front of its door, Mario (`PizzaCook`) stands behind the counter at (141.9, 142.2).
- **Crossing** over the highway at (130.6, 123.5) with footpaths to the pizzeria door and to HighStreet (see SYSTEMS.md).
- **MarketLane**: new street (-16, 240) -> (-16, 286), T-junctions on PlazaStreet and the highway. West side: Cafe1 (-28, 252), Laundromat1 (-28, 262), CornerShop1 (-28.5, 273); east side: LibrarySmall1 (-0.5, 255).

## Changes, 2026-12-19 (pizzeria moved)
- **Pizzeria** (`Pizzeria1`) moved to the grass lot west of the sports shop's junction, (-12.5, 73.4), facing SOUTH onto the road. `PizzaBikeSpot` (-7.4, 77.0) beside the door, Mario (`PizzaCook`) behind the counter at (-13.4, 70.9). The map icon follows the node. The old spot east of the highway is empty; the crossing stays, `FootpathEast` was removed.

## Changes, 2026-12-22 (pizzeria rebuilt)
- **Pizzeria** (`Pizzeria1`) is now 11 x 11 m, centred on (-13.8, 72.4), still facing SOUTH, with a patio on its west side
  out to about x = -25. Mario (`PizzaCook`) stands at (-13.2, 70.45); `PizzaBikeSpot` is unchanged.

## Changes, 2026-12-22 (streets)

Street props under `Town/Props/StreetDressing` (no roads or buildings moved). The power cables have no wire down to the
ground (removed later): the skateboard has to find its own way up to them.

## Changes, 2026-12-22 (other buildings dressed)

No building or road moved. The non-house buildings have new things just outside them (benches, planters, crates, bins,
tyres and drums at the garages, lawn chairs and parking blocks at the motel, a hoop, swings and hopscotch at the school).

## Changes, 2026-12-22 (diner and shops dressed)

No building or road moved. The Waffle Diner and seven shops were rebuilt or dressed; some have new things just outside
their doors (produce stands at the market, benches, planters, crates and bins).

## Road realignment (streets built to real corner rules)

The sections above that give road points or building coordinates predate this. Rules used (AASHTO low-speed street values and
NACTO / local corner radii, rounded to the game's scale): bends at least **15 m** radius to the road's middle, roads meet at
**75 to 90 degrees**, junction corners get a **6 m kerb radius**.

- **Roundabout** (`Town/Roads/Roundabout`, centre (0, 86.5), radius 6.5): a mini roundabout where HighStreet and NorthLane meet
  EntranceStreet. It splits the old spine: `EntranceStreetNorth` (0, 55)-(0, 80) and `EntranceStreet` (from z 93). Driven
  anticlockwise; keep-right arrows on the island. No stop signs there.
- **IndustrialRoad** now takes the corner at (0, 40) as a bend and meets the highway square at (156, 47).
- **PlazaStreet** takes the old elbow at (-54, 186) as a bend; **MapleLane** joins at 90 degrees at (-38.5, 180).
- **TerraceRoad** leaves EntranceStreet at (-23, 172) and reaches the highway square at (93.5, 206.6).
  **LakeRoad** goes to the highway on its own at (112, 176).
- **MarketLane** is a gentle S so both its junctions are near square. **GreenStreet**'s south-east corner is a 15 m bend.
- Moved for it: GarageWorkshop1 10 m south, Bank about 2 m west, SportsShop 3 m east, BarberShop1, DinerSmall1 and
  StorageUnits1 a little; signs, parked cars and street furniture followed their kerbs.
- **Later**: asphalt raised 3 cm (`TownRoad.ASPHALT_RAISE`) so grass no longer shows through it; the roundabout island holds a
  half globe of the Earth (`scenes/props/street/roundabout_globe.tscn`, model `roundabout_globe.py`) in place of its arrow signs;
  signs, lights, street trees and furniture were put back on the pavements.

## Changes, 2026-12-25 (Emir's camp)
- `Town/Props/FarmerCamp` at (231, 125) on the lake's east shore, facing the water: chair, rod, bucket, campfire. The hammock behind it is empty now.

## Changes, 2026-12-24 (Emir's hammock)
- `Town/Props/FarmerHammock` at (244, 127), yaw -90 degrees (the cloth runs north-south), on the lake's east shore towards Barn 2. No map icon.

## Changes, 2026-12-24 (Starlit Curios)
- New building `Town/Buildings/Outskirts/MysticShop` at (112, 266), yaw -139 degrees (door towards the highway), in the meadow south-east of the town.
  A dirt footpath `Town/Roads/FootpathMystic` runs from (77, 243) to (102, 255). Two trees were moved out of its garden. Phone map icon: crescent.

## Changes, 2026-12-24 (homes and industrial corner dressed)
No building or road moved. Every home, the two sheds, the storage units, the silos and the water tower have a `Yard` node with their own
garden, balcony or yard props (children of the building in `world.tscn`).
