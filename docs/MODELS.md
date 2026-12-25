# Models wanted

Everything is a placeholder until a model exists, so nothing here blocks
development. Ordered by when the game needs it. Make them when you have time.

## Export conventions (so they drop straight in)
- Format: `.glb`, saved to `assets/models/`, names in `snake_case` (`pallet.glb`).
- **Scale:** ideally model at real size, 1 Blender unit = 1 metre, scale applied
  (Ctrl+A > Scale). Current `cardboardbox_open.glb` and `shelf.glb` were made at a
  larger scale and are shrunk to 0.22 inside Godot. New models at real size need
  no scaling.
- **Origin:** bottom centre for anything that sits on a floor or shelf (items,
  props, furniture). Wall-mounted pieces: origin at the wall contact point.
- **Facing:** the front of the object should face Blender's front view (-Y), which
  becomes +Z in Godot.
- **Materials:** simple colours or one texture is fine; flat shading looks right
  for the placeholder style. Keep texture size modest (512 or 1024).
- **Animations:** name them exactly as listed below; they appear in Godot's
  AnimationPlayer. Export all actions, with Sampling Animations on.

## Box animation conventions (flat box model)
- Rest pose = the FLAT blank box. Actions named exactly `form` (flat -> open box,
  bottom flaps folded, top left open), `open` and `close` (open <-> closed).
- The last frame of `form` must be the same pose as the last frame of `open`.
- The dispenser plays `form` in the player's hands; boxes placed in the level skip
  straight to the end of it.

## Blender-built props, signs and items (2026-12-16)
Objects are exported from Blender rather than assembled from Godot primitives. Scripts are in `RAW/Phantoss/blender_scripts/`
(run them with `blender -b --factory-startup --python <script>`), Blender sources in `RAW/Phantoss/`.

| Models | Made by | What |
|---|---|---|
| `assets/models/vehicles/car_hatch.glb`, `car_coupe.glb`, `car_wheel_hatch.glb` | `cars_extra.py` (uses `cars.car()`) | the dealer's hatchback and sports coupe |
| `assets/models/vehicles/car_truck.glb`, `car_wheel_truck.glb` | `cars_truck.py` | the highway box truck (cab from the SUV generator + a cargo box) |
| `assets/models/items/fish_*.glb` | `camp.py -- <project folder> [names]` | the four fish, raw and `_cooked` (they must look right at 20 m) |
| `assets/models/camp/*.glb` | `camp.py` | campfire with a grate, folding chair, rod rest, bucket |
| `assets/models/baked/golf_club.glb` (scene `scenes/props/golf_club_model.tscn`) | `golf_club.py` | the golf club, 0.95 m, standing on its head: shaft up, toe to +X, face to -Z (the golf stance relies on that) |
| `assets/models/baked/baseball_bat_model.glb` | `baseball_bat.py` (replaces the old baked placeholder) | the chunky bat, 0.86 m, standing on its knob |
| `assets/models/baked/golf_drone.glb` (scene `scenes/props/golf_drone_model.tscn`) | `golf_drone.py` | the golf drone, 0.36 m across, camera to the front |
| `assets/models/seasonal/*.glb` | `seasonal.py` | snowman, Christmas tree, gift, pumpkin, bat, balloons, heart |
| `assets/models/signs/` | `signs.py` + `signkit.py` (fonts in `RAW/Phantoss/fonts/`) | named shop signs, warehouse posters, plates, the small `PaperLabel` tag |
| `assets/models/baked/` (from scenes) | `dump_primitives.gd` -> `box2model.py plan` -> `bake.py` -> `box2model.py apply` | furniture and props that were boxes in the .tscn files; single boxes got a modelled version from `propkit.py` |
| `assets/models/baked/` (from code) | `codeprops.py` -> `bake.py` | ATM, gambling machines, lockers, vending machines, dock doors, robot arm, street lamp, pole, event props... |
| `assets/models/items/` | `items.py` -> `bake.py` -> `items.py --apply` | the 33 items that were coloured boxes; one vertex-coloured material each (`assets/materials/painted.tres`, set in each `.import`); 48 to 284 triangles each (a whey protein tub is 180) |
| `assets/models/doors/` | `doors.py` -> `bake.py` | five door leaves 1.0 x 2.1 x 0.07 m, hinge at x = 0, paint material `tint` (256 to 524 triangles) |
| `assets/models/buildings/furniture_shell.glb`, `baked/sofa`, `armchair`, `floor_lamp`, `coffee_machine`, `rug_*`, `furniture_counter` | `furniture_store.py`, `furniture.py` | the furniture store and its furniture |

- To change one object: edit its function in the script and run the pipeline again, or edit the `.glb` source in Blender.
- `bake.py` takes lists of simple solids, merges them (no hidden or doubled faces) and chamfers the small ones.
- The scenes as they were before the swap are in `RAW/Phantoss/box_sources/`, with `dump.json` (the list of boxes they
  held; `box2model.py plan dump.json jobs.json edits.json` makes the jobs from it again). Do not run `box2model.py plan` on a dump
  of the already-converted scenes (there is nothing left to find, and `jobs.json` would come out empty).
- Code loads models with `PropModel.add(parent, slug)`; a material named `tint` in a model takes a colour from `PropModel.tint`.
- **Still primitives on purpose:** walls, floors, stairs, windows and other structure; road paint and ground slabs; steel beams,
  pipes and rails drawn hundreds at a time (MultiMesh); the skate ramps (their shape is computed from numbers you edit); glows,
  water, rain and laser beams.
- **Not converted yet:** the textured blocks, ledges and rails of the two parks; the far pine trees on the hills.

## Done
- [x] `cardboardbox_open.glb` - box with `open` / `close` animations
- [x] `shelf.glb` - wall-mounted board with brackets
- [x] `tree1.glb` - tree (real size, ~5.5 m; origin at the trunk base). Placed 238x in scenes/levels/trees.tscn
- [x] `pallet.glb` - wooden pallet (modelled large, scaled 0.2146 in Godot)

### Added 2026-12-15 (Blender agent)
All real size (1 unit = 1 m, scale applied), flat shading, colour materials only (no textures), front = -Y in Blender (+Z in Godot), sources in `RAW/Phantoss/<same name>.blend`. Meshes named below are separate objects the game can find. Buildings have a 6 cm floor slab (edges slope down over 0.3 m so there is no kerb), a door opening (no door leaf), opaque `glass` windows, no interior; `sign` = blank dark plane with UVs 0..1 (u right, v up) 5 mm in front of its board, for painting text.
- [x] `mirror_wall_tall.glb` - wall mirror 0.8 x 1.7 x 0.04 m, origin at the back, middle of the bottom edge. Meshes `frame` (`mirror_frame`, dark wood, 5 cm border) and `glass` (`mirror_glass`, one quad 0.70 x 1.60 m, normal -Y, UV 0..1, 1 mm in front of the frame's back plate)
- [x] `mirror_wall_small.glb` - bathroom mirror 0.6 x 0.8 x 0.03 m, same layout, light frame 3 cm; glass quad 0.54 x 0.74 m
- [x] `traffic_light.glb` - signal pole 0.55 x 0.59 x 3.98 m, origin = floor in the middle of the pole. Vehicle head faces -Y with meshes `lamp_red`/`lamp_yellow`/`lamp_green` (materials of the same names, dim colours; origin of each = lamp centre); pedestrian head (faces +X) with `ped_red`/`ped_green`; push button on the pole
- [x] `fire_hydrant.glb` - 0.47 x 0.40 x 0.78 m, origin = floor in the middle; big outlet faces -Y
- [x] `atm_street.glb` - free-standing street ATM 0.84 x 0.82 x 1.95 m (keypad shelf sticks out to -Y), origin = floor in the middle; meshes `screen` (quad 0.37 x 0.30 m, UV 0..1, material `atm_screen`) and `sign` (header, `atm_sign`)
- [x] `bus_stop.glb` - shelter 3.2 x 1.3 m, roof 2.56 m, open side -Y, bench against the back glass, sign post on the right (+X); 4.08 x 1.6 x 2.9 m in all; origin = floor in the middle of the shelter; mesh `glass` (alpha-blended `glass`), `sign` (0.48 x 0.70 m)
- [x] `mailbox_street.glb` - blue collection box 0.54 x 0.55 x 1.22 m on four legs, origin = floor in the middle, chute faces -Y
- [x] `phone_booth.glb` - red booth 1.07 x 1.08 x 2.5 m, open front -Y, origin = floor in the middle; mesh `glass` (alpha-blended), `sign` (0.76 x 0.15 m)
- [x] `gas_station.glb` - 8 x 6 x 3.7 m shop (door x 1.2..2.4 on the front, door 1.2 x 2.1 m) at the back, canopy 12 x 8 m with its underside at 4.5 m on 4 pillars in front (-Y), two pump islands, 4 pumps `pump_1`..`pump_4` (origin = pump base on the island, display on both faces, -Y = road side), price pylon; the whole lot is 14.6 x 16.7 x 5.6 m on one slab. Origin = middle of the shop floor (bottom centre of the shop). Meshes `sign` (shop), `sign_canopy`, `sign_pylon`, `glass`
- [x] `pizzeria.glb` - 10 x 8 x 4.3 m, striped awning projecting 1.7 m (11.6 x 11.1 m with slab), brick-oven chimney (6.45 m), pizza emblem, back door; origin = middle of the floor; meshes `sign`, `glass`
- [x] `pub.glb` - 12 x 9 m, two storeys (6.7 m to the eaves, ridge 9.1 m, chimneys 10.2 m), brick red, slate gable roof along X; origin = middle of the floor; meshes `sign` (over the door), `sign_hanging` (two planes, +X and -X sides, hangs from the bracket at the front right), `sign_board`, `glass`
- [x] `tobacco_kiosk.glb` - 3 x 3 x 2.9 m kiosk, serving window with a counter on the front (-Y), side door on +X, roof overhangs 0.8 m at the front; origin = middle of the floor; meshes `sign`, `glass`
- [x] `theatre_front.glb` - 16 x 12 x 9.5 m (cornice 9.75 m), three door openings, marquee 9.2 x 1.5 m over them with bulbs, `sign` (marquee face), three poster planes `poster_1`..`poster_3`, `sign_blade` (vertical blade on the left corner); origin = middle of the floor; cannot be entered (no interior)
- [x] `pigeon.glb` - static pigeon 0.30 m long (beak at -Y), 0.22 m high, materials `pigeon_grey`, `pigeon_dark`, origin between the feet on the ground
- [x] `street_banner_pole.glb` - pole 6.1 m with two arms to +X holding a banner (0.8 x 1.8 m, mesh `banner`: two quads, front -Y and back +Y, UV 0..1; the cloth `banner_cloth` can be swapped for a texture), origin = floor in the middle of the pole

### Free assets, 2026-12-15 (assets)
Everything in `assets/models/street/`, credits in `docs/CREDITS.md`. All real size (1 unit = 1 m, scale applied), origin = middle of the footprint on the ground (z = 0), front / "face" looks to -Y in Blender (+Z in Godot), flat shading, flat palette-colour materials only (no textures), named `<model>_<colour>` (e.g. `car_sedan_red_body`). Sources: `RAW/Phantoss/<name>.blend`. All materials are opaque except `glass` and `chain_link_fence_wire` (alpha-blended). Tris include wheels/glass.
**Vehicles** (front = -Y, left side = +X; wheels = separate objects `wheel_fl/fr/bl/br`, origin at the hub centre, axle along X so they can be spun around X; windows = object `glass`; paint = material `<file>_body`, swap its colour for more colourways):
- `car_sedan_red|blue|white.glb` 1.8 x 4.46 x 1.46 m, 1036 tris
- `car_hatch_green|grey.glb` 1.72 x 4.13 x 1.43 m, 1108 tris
- `car_suv_navy|white.glb` 1.95 x 4.44 x 1.76 m, 1068 tris
- `car_van_white|grey.glb` 2.0 x 5.23 x 2.0 m, 1078 tris
- `car_delivery.glb` box van 2.2 x 6.17 x 2.89 m, 1114 tris
- `car_taxi.glb` 1.8 x 4.81 x 1.68 m, 1092 tris (yellow)
- `pickup_truck.glb` 2.37 x 5.3 x 1.88 m, 1356 tris, one object (wheels and glass are not separate), body material `pickup_truck_body` (blue)
- `school_bus.glb` 2.93 x 11.45 x 3.12 m, 536 tris, yellow, `glass`, `wheel_*` (r 0.5 m)
**Plants** (origin = trunk / centre on the ground): `street_tree_oak` 3.7 x 4.2 x 7 m, `street_tree_round` 6 m, `street_tree_tall` 9 m, `street_tree_pine` 10 m, `street_tree_small` 4 m (62-196 tris each; materials `_leaf`, `_wood`), `shrub_round` 1.7 x 1.5 x 1.1 m, `hedge_straight` 2 x 1.5 x 1.5 m (joins end to end), `flower_planter` 1.4 x 1.05 x 0.62 m.
**Fences / walls** (all 2-4 m long along X, front -Y, origin = middle of the bottom): `fence_picket` 2.1 x 0.11 x 1.04 (white, 188 tris), `fence_board` 2.0 x 0.32 x 1.14 (solid white board fence), `fence_wood_rail` 2 x 0.14 x 0.69, `fence_iron` 2 x 0.08 x 1.0 (wrought iron, 312 tris), `fence_metal_panel` 3 x 0.1 x 2.43 (construction panel), `chain_link_fence` 2.57 x 0.07 x 1.8 (posts + rails; the wire is the alpha-blended object `mesh`, two-sided quad), `brick_wall` 4 x 0.36 x 1.46 (real brick courses, concrete coping, 566 tris).
**Street furniture:** `bollard` 0.2 x 0.2 x 0.96 m; `bike_rack` 1.24 x 0.64 x 0.84 m (4 hoops); `street_clock` 0.8 x 0.4 x 4.15 m (dial faces +-Y, hands at 10:10); `power_pole` wooden utility pole 9.2 m with two cross-arms (2.4 m) and a transformer (no wires); `billboard` 6.4 x 1.1 x 8.3 m, the poster face is a flat quad 6 x 3 m (material `billboard_cream`, UV 0..1) facing -Y, catwalk below; `traffic_cone` 0.56 x 0.56 x 0.7 m.
**Signs** (pole 2.4-2.5 m, plate faces -Y): `sign_stop`, `sign_no_parking`, `sign_warning` (triangle), `sign_speed_limit` (blank white disc in a red ring: the white face is a quad with UV 0..1 for painting a number), `sign_parking` (blue, white P), `sign_crossing` (yellow, pedestrian).
**Park / garden:** `garden_shed` 2.8 x 2.2 x 2.7 m (door and window on -Y, window = `glass`; very few tris, 46), `swing_set` 3.4 x 1.44 x 2.47 m (two swings, bar at 2.4 m), `slide` 1.25 x 4.53 x 2.09 m (ladder at -Y, slide ramp towards +Y), `seesaw` 0.35 x 3.1 x 0.86 m (plank along Y, tilted 8 degrees), `picnic_table` 1.8 x 1.84 x 0.89 m, `gazebo` 4 x 4.86 x 5.2 m (cream posts, tiled roof, half-timber look, medieval flavour), `market_stall` 3 x 3.75 x 3.31 m (red/cream striped awning, counter).
Not added because the game already has them: bench, bins, crates / crate stack, dumpster, street lamp, trashbags. Notes: no inner/duplicate faces and no coplanar overlaps (checked by script), spare wheel of the Kenney SUV and all text on signs are not modelled; small props (shrub, signs, bollard, fences) are below 100 tris on purpose.

## Phase 1 - needed now / next
| Model | Notes |
|---|---|
| **Pallet** | Standard 1.2 x 0.8 x 0.15 m wooden pallet. Closed boxes get placed on top (step 1.3). |
| **Order desk + printer** | Supervisor/reception desk with a printer or terminal on it that prints orders (step 1.4). Can be one model or desk + printer separately. |
| **Box stack / dispenser** | Stack of flat-packed boxes or a box dispenser; players take empty boxes from it. Currently a placeholder of brown slabs. |
| **Paper bill** | A sheet/receipt (about 0.21 x 0.30 m, flat) that lies on the floor when dropped. Currently a flat white box. |
| **Product models** (replace the placeholder cuboids) | Each product as its own `.glb` (one model = one item). Make an `ItemData` in `data/items`, set its `model`, and `model_scale` to bring the model to real metres (a bar drawn 1.15 long that should be 15 cm: 0.13). The game centres the model and stands it on its feet, so its origin does not matter. Done so far: 8 bars (4 flavours x normal/bio), 3 whey tubs, chickpea powder, 3 pill packs (`i_*.glb`). |

## Phase 2-3 - warehouse itself
| Model | Notes |
|---|---|
| **Time clock** | Clock-in/out machine at the entrance. |
| **Entrance door / turnstile** | The boundary between town and warehouse. |
| **Wall, floor and pillar kit** | Plain wall segments, a door frame, floor trim, support pillars, so levels are built from pieces. |
| **Ceiling lights** | Long fluorescent tubes or industrial lamps. |
| **Floor pallet racking** | Tall metal shelving for the stockroom/back storage; 3-4 levels of boards. |
| **Bulk item crate** | Big sealed crate or large cardboard box, for restocking from back storage. |
| **Truck + loading dock** | Cargo area: box truck with open rear, plus a dock edge. |
| **Pallet jack / hand trolley** | Props for atmosphere (and possibly carrying later). |
| **Supervisor desk set** | Office chair, monitor, papers, lamp, phone. |
| **Bins, bags, small clutter** | Trash can, tape roll, clipboard, safety cones, wet-floor sign, fire extinguisher. |

## Phase 4-6 - people and mischief
| Model | Notes |
|---|---|
| **Supervisor character** | Rigged. Animations: `idle`, `walk`, `talk` (lecture), `point`. |
| **NPC employee characters** (2-3 variants) | Rigged. Animations: `idle`, `walk`, `carry` (box in hands), `pick_up`, `stumble`. |
| **Player hands / body** (optional) | Only if you want visible arms; first person works without. |
| **Break-area props** | Vending machine, bench, ashtray. |
| **Gambling spot** | Stacked crates as a table, dice, cards, stools. |
| **Hiding-spot props** | Stacked boxes and tall pallets that block supervisor sight lines. |
| **Black market snacks** | Chips, candy bar, energy drink, sandwich, soda can (edible goods). |
| **Corporate branding** | Logo, posters, banners, floor signs (mostly textures; can be flat planes). |

## Phase 7 - town and home
| Model | Notes |
|---|---|
| **Corporation supermarket + other buildings** | A few distinct low-poly buildings; branded supermarket is the most important. |
| **Your home** | Small interior shell. |
| **Furniture** | Bed (starter and upgrades), sofa, TV, fridge, desk, lamp, rug. Upgrades should look clearly better. |
| **Bike, scooter, car** | Starting bike DONE (`bicycle.glb`; wanted: a `steer` bone for the handlebar, fork and front tyre). Skateboard: placeholder boxes in `scenes/props/skateboard_model.tscn`, used both for riding and in the hotbar (wanted: a board about 0.82 m long, 0.21 wide, deck top at 0.115, nose towards -z, wheels as separate nodes named `Wheel*`; replace the meshes in that scene). Cars DONE (sedan and SUV, below). Vehicles you can buy later. |
| **Glasses and sports goods** | Placeholders built from primitives: `scenes/props/glasses_model.tscn`, `basketball_model.tscn`, `golf_ball_model.tscn`, `tennis_racket_model.tscn`, `baseball_bat_model.tscn`. Replace the meshes in those scenes, or point the item's `model` at a glb. Real size; racket and bat stand upright on the handle end. |
| **Street props** | Trees, street lamps, benches, fences, mailboxes, road pieces. |
| **Sun and moon** | Simple discs or small models for the sky. |

## Suggested order to make them
1. Pallet
2. Order desk + printer
3. Real models for the 3 starter products
4. Time clock + entrance door
5. Wall/floor kit
6. Bulk crate + floor racking
7. Truck
8. Characters (the biggest effort, so start once the earlier pieces are in)

## Diner furniture (replace the placeholders in `scenes/props/diner/`)
Since 2026-12-22 `booth.tscn` and `stool.tscn` use `assets/models/diner/diner_booth.glb` and `diner_stool.glb`; the notes below
about the leather couch and stool describe the earlier models.

- **Booth** (`booth.tscn`): footprint 1.85 m across x 1.3 m deep, origin at the floor in the middle; the table is in the middle, a bench on each side, the
  open end faces -Z (the wall is behind +Z). Bench seat 0.45 m high, back 0.95 m high, table top 0.74 m. Keep the collision shapes of the scene when you put
  your model inside it (or replace the meshes `BenchLSeat`, `BenchLBack`... with your glb instance).
- **Stool** (`stool.tscn`): seat top 0.65 m, seat 0.38 m across, origin at the floor in the middle.
- **Leather look**: one shared material, `assets/materials/leather_red.tres`: red albedo, `leather_normal.png` (OpenGL/GL normal map, Godot's convention) as
  the normal map, and `leather_arm.png` (AO in R, roughness in G, metal in B, metal is unused) for ambient occlusion and roughness; roughness 0.6 x the map
  (about 0.3: shiny), clearcoat 0.8. It is TRIPLANAR in WORLD space (`uv1_world_triplanar`, 1.5 tiles per metre), so it needs no UVs and looks the same on every mesh,
  whatever its size; the grain stays still if you move the object (fine for furniture; for things that are carried, switch to object-space triplanar). Colour: change
  `albedo_color` (a second leather colour = duplicate the .tres). It is applied by two small inherited scenes, `scenes/props/diner/bar_couch.tscn` (surface
  `leather` of your glb) and `bar_stool.tscn` (surface 1, the seat). Your glb files stay untouched, so re-exporting does not break it. To use the leather on a new model: name its
  leather material `leather` in Blender (as you did), make an inherited scene and set `surface_material_override/<index>`.
- **Blender tip**: the couch and stool have non-uniform object scales (e.g. 0.45 / 0.023 / 0.225) and big mesh units. Apply scale (Ctrl+A > Scale) before export: then
  UVs, normals and physics behave, and the material scale does not depend on the model.

## Fishing
- **Rod** (`assets/models/fishing_rod.glb`, done): bones `rod_1..rod_6`, `coil`, `handle`; clips `Bend` and `reel` (the names and the
  `Armature/Skeleton3D` path are used by `FishingRodView`). About 2.5 m in the file, used at 0.68. Butt at the origin, rod along +Y,
  reel on the +X side, crank on +Z.
- **Reel dial textures** (`assets/ui/fishing/`, placeholders; all "dial" pictures are 640 x 640 with the dial's middle in the middle):
  - dial: `back` (plate), `track` (the water strip), `rim_empty` / `rim_tension` / `rim_power` / `rim_bite` (27 lamps over 270 degrees,
    filled clockwise from bottom left), `line_empty` / `line_full` (ring of reeled-in line, filled clockwise from the top), `spool`
    (turns), `cap` (behind the number), `claw` / `claw_on` (drawn at the top, spans about 29 degrees each side), `arrow` (bolt
    chevrons at the top, pointing right);
  - pieces: `catch` and `ghost` 96 x 96, `star` 48, `burst` 260 (bite), `key` / `key_lit` 112 (the letters are labels), `pill` /
    `pill_fill` / `pill_ready` 340 x 80 (yank button), `mouse` / `mouse_lit` 72 x 96, `tag` 520 x 320 (string hole at 260, 50; hung in the world under a new catch).
- **Float** (`scenes/props/bobber.tscn`): a placeholder box; origin at the waterline.
- **Lake junk** (`scenes/trash/*.tscn`): primitive placeholders for the can, bottle, newspaper, boot, tyre, battery, duck, phone and
  watch (the soda can and trash bag use your models). Real size, origin anywhere (items are centred on their feet); replace a scene or
  point the item's `model` at a glb.

## HUD
- **Pickup feed icons** (`assets/ui/feed/money.png`, `bill.png`, placeholders): 64 x 64, transparent background.

### Town buildings, 2026-12-15 (fill)
Not enterable (closed doors, windows are dark glass in recessed niches, no interior). One glb per building in `assets/models/buildings/`, sources `RAW/Phantoss/<name>.blend`, generated by `RAW/Phantoss/blender_scripts/*.py` (library `bld_lib.py`; `run_blender.sh <script>`). 1 unit = 1 m, scale applied, flat shading, colour materials only (named `<building>_<part>`), backface culling on, origin = middle of the footprint on the ground, front = -Y in Blender = +Z in Godot. Meshes: `body` (walls, trim, steps...), `roof`, `glass` (alpha blended material `<b>_glass`), `door` (the door leaves / roller doors, flat slabs recessed in their niche), `sign` (blank quad(s) with UV 0..1, u right, v up, 2 cm in front of a dark board; material `<b>_sign`). All sit on y = 0 with no slab (add a pavement or lot yourself). Walls are real (windows/doors are true niches 0.2-0.3 m deep, glass recessed 8-12 cm, sills, lintels, trim stands off the wall by 2 cm or more), no coplanar overlaps (checked by a scanner in `bld_lib.py` for every model: 0 same-facing and 0 back-to-back overlaps).

**Collision**: use a `BoxShape3D` of the footprint W (x) x D (z) and height H from the table, centred at (0, H/2, 0). Extras that stick out of the box (porch, terrace, ramp, flag pole...) are listed in the notes: add a second box if you need them solid. Roofs with overhangs stick out about 0.4-0.6 m beyond W x D.

**Terraces**: `townhouse_a/b/c` have full-thickness side walls and NO roof/cornice overhang on the side walls, so place them edge to edge with a 5 cm gap (x step = W + 0.05). Their side walls have a few small windows (visible at the end of a terrace). Roof edges and parapets are flush with the side walls.

| Model | Footprint W x D (m) | Height H (m) | Overall bbox (m) | Tris | Meshes |
|---|---|---|---|---|---|
| `townhouse_a.glb` | 5.6 x 9.6 | 10.8 | 5.7 x 10.9 x 11.7 | 1392 | body, door, glass, roof, sign |
| `townhouse_b.glb` | 5.4 x 9.4 | 8.6 | 5.5 x 10.6 x 8.6 | 1292 | body, door, glass, roof, sign |
| `townhouse_c.glb` | 5.8 x 9.0 | 6.9 | 5.9 x 10.4 x 7.1 | 1106 | body, door, glass, roof, sign |
| `corner_shop.glb` | 10.0 x 9.0 | 7.3 | 11.3 x 10.3 x 7.6 | 1795 | body, door, glass, roof, sign |
| `cafe.glb` | 9.0 x 8.0 | 6.5 | 10.1 x 11.4 x 7.3 | 1434 | body, door, glass, roof, sign |
| `midrise_apartment_a.glb` | 18.0 x 12.0 | 22.6 | 18.3 x 14.8 x 22.6 | 4712 | body, door, glass, roof, sign |
| `midrise_apartment_b.glb` | 18.0 x 12.0 | 19.6 | 18.3 x 14.8 x 19.6 | 3664 | body, door, glass, roof, sign |
| `office_block.glb` | 22.0 x 16.0 | 28.4 | 22.4 x 19.2 x 28.4 | 1924 | body, door, glass, roof, sign |
| `school.glb` | 34.0 x 14.0 | 9.4 | 34.6 x 18.9 x 10.1 | 2368 | body, door, glass, roof, sign |
| `fire_station.glb` | 18.0 x 13.0 | 17.4 | 18.4 x 13.4 x 17.4 | 1704 | body, door, glass, roof, sign |
| `warehouse_shed_a.glb` | 20.0 x 14.0 | 8.5 | 20.8 x 15.0 x 8.5 | 2910 | body, door, glass, roof, sign |
| `warehouse_shed_b.glb` | 20.0 x 14.0 | 9.7 | 20.8 x 15.0 x 9.7 | 2124 | body, door, glass, roof, sign |
| `garage_workshop.glb` | 10.0 x 8.0 | 5.2 | 12.1 x 8.7 x 5.2 | 746 | body, door, glass, roof, sign |
| `auto_repair.glb` | 16.0 x 11.0 | 6.5 | 16.9 x 13.4 x 6.5 | 910 | body, door, glass, roof, sign |
| `storage_units.glb` | 24.0 x 8.0 | 3.3 | 24.4 x 8.8 x 3.3 | 672 | body, door, roof, sign |
| `laundromat.glb` | 9.0 x 7.0 | 4.4 | 9.2 x 8.0 x 5.0 | 612 | body, door, glass, roof, sign |
| `diner_small.glb` | 13.0 x 7.5 | 4.5 | 14.9 x 12.1 x 8.2 | 534 | body, door, glass, roof, sign |
| `barber_shop.glb` | 7.0 x 9.0 | 7.2 | 7.3 x 9.4 x 7.5 | 1302 | body, door, glass, roof, sign |
| `library_small.glb` | 14.0 x 11.0 | 8.8 | 15.0 x 14.6 x 8.8 | 1390 | body, door, glass, roof, sign |
| `motel.glb` | 32.0 x 10.0 | 8.1 | 33.0 x 14.2 x 8.1 | 2890 | body, door, glass, roof, sign |
| `small_church_chapel.glb` | 8.0 x 14.6 | 15.4 | 9.0 x 15.8 x 15.4 | 869 | body, door, glass, roof, sign |
| `parking_garage.glb` | 30.0 x 20.0 | 13.2 | 47.2 x 20.0 x 13.2 | 1260 | body, sign |
| `water_tower.glb` | 7.2 x 7.2 | 14.5 | 7.2 x 7.2 x 14.5 | 374 | body, sign |
| `grain_silo_cluster.glb` | 16.0 x 13.0 | 14.9 | 17.1 x 14.3 x 14.9 | 2206 | body, roof |

- `townhouse_a`: brick row house, 3 storeys, gable front (ridge along depth), chimney, bay window (ground floor, right), raised door on the left with 3 steps, house-number plate `sign`. Door green.
- `townhouse_b`: mint plaster row house, 3 storeys with a mansard roof and two dormers, porch roof on two posts, first-floor balcony. Door navy.
- `townhouse_c`: yellow plaster row house, 2 storeys, flat roof with parapet and cornice, two-storey bay (left), porch on two posts with 3 steps, rooftop units. Door red.
- `corner_shop`: two street faces (front -Y and right +X) joined by a 1.7 m cut corner holding the shop door; striped awnings on both faces, flat above, parapet. `sign` over the corner door.
- `cafe`: one-storey cafe, hip roof with chimney, striped awning, wooden terrace deck 2.8 m deep in front with a fence (gap in the middle) and 2 table sets. Terrace is NOT inside the footprint figures.
- `midrise_apartment_a`: 6 storeys, cream with brick base, 6 window columns, balcony pairs on columns 2 and 5, entrance canopy, rooftop plant room + water tank + AC units. Over the tri budget (4.7k).
- `midrise_apartment_b`: 5 storeys, brick with continuous balcony strips on the middle four columns, yellow entrance canopy, rooftop plant + water tank.
- `office_block`: 5 floors over a tall lobby (about 28 m with the mast), concrete piers, dark spandrels, ribbon glazing, 6 structural fins on the front, entrance canopy with `sign` on its fascia, rooftop plant and mast.
- `school`: two-storey brick wing with a low green gable roof, central gabled entrance vestibule (projects 2.8 m), a taller cream gym block at the +X end (9.4 m, flat roof), flagpole in front of the left wing.
- `fire_station`: brick, two big roller bay doors (4.2 x 4.2 m, red) + side door, hose tower (15 m, pyramid roof) at the back right corner, flat roof with parapet. `sign` over the bays.
- `warehouse_shed_a`: corrugated tin shed (eave wall at the front), roller door 4 x 4.5 m + man door, high clerestory strips, 3 roof vents.
- `warehouse_shed_b`: corrugated shed with the gable at the front, two roller doors 5 x 4.5 m, 3 roof vents.
- `garage_workshop`: small brick workshop with a roller door, mono-pitch roof sloping to the back, drums and tyres beside it.
- `auto_repair`: two roller bays plus a glazed office under a red canopy, yellow walls, gable roof, tyre stack. `sign` over the bays.
- `storage_units`: a row of 8 roller doors (alternating orange/blue), low mono-pitch roof.
- `laundromat`: small flat-roofed shop, wide glass front, awning, rooftop unit. `sign` is the long fascia above the front.
- `diner_small`: low diner with red/white bands, glazed all round, overhanging flat roof slab, pole sign 3 m in front of and 1.2 m to the left of the building (pole 8.2 m high); `sign` = the two faces of the pole sign + a small sign over the door.
- `barber_shop`: shopfront with a flat above, 2 storeys, striped barber pole beside the door, flat roof with parapet.
- `library_small`: brick hall/library with a pedimented portico (4 columns, deck and 2 steps) in front; roof and deck project 2.6 m / 2.4 m to -Y.
- `motel`: long two-storey motel: 5 rooms per floor with doors + windows, upper walkway with rail on posts, a 15-step stair at the +X end, office with glass front at the -X end, wide eave overhang. `sign` over the office.
- `small_church_chapel`: white chapel, gable roof, front steeple tower 3.8 x 2.6 m (belfry openings, pyramid spire with gold cross), door with 2 steps.
- `parking_garage`: open-sided 4-level car park (slabs, columns, 0.9 m parapets), stair/lift core on the -X side, 14 m ramp on the +X side up to level 1. Open at ground level (columns only).
- `water_tower`: steel-legged tower, tank on 4 slanted legs with X braces, conical roof, `sign` panel on the front of the tank.
- `grain_silo_cluster`: 4 silos (3 big r 2.2 m / 13 m, one r 1.7 m / 9.5 m) with ribs and conical caps, small shed at +X.

Not made from the wish list: a separate `community_hall` (`library_small` is the hall/library), the barber shopfront is `barber_shop`. Everything else asked for was made. `parking_garage`, `water_tower` and `grain_silo_cluster` have no `glass`/`door` meshes (nothing to glaze); `storage_units` has no `glass`; silos and the tower have no `sign` except the tank panel of the water tower. Triangle budgets: all under 3000 except `midrise_apartment_a` (4.7k) and `midrise_apartment_b` (3.7k), `motel` (2.9k), `warehouse_shed_a` (2.9k).


### Houses and street props, 2026-12-16
- **Detached houses** (`assets/models/buildings/house_a/b/c.glb`, wrapper scenes `scenes/buildings/fill/house_*.tscn`, collider = one box, roughly sized): `house_a` brick, gable along the street, porch, chimney (10 x 8.6 m body + 1.8 m porch, 1390 tris);
  `house_b` sage siding, gable end to the street, bay window (8.2 x 10.4, 1244 tris); `house_c` peach bungalow, hip roof, porch (11 x 7.6 + 1.6 porch, 770 tris). Front = +Z. Source: `RAW/Phantoss/blender_scripts/houses.py`.
- **Street props**: wrapper scenes `scenes/props/street/<model>.tscn` for the 47 free models of `assets/models/street/` (credits: docs/CREDITS.md) and the earlier props (traffic light, hydrant, ATM, bus stop, phone booth, gas station,
  pizzeria, tobacco kiosk, theatre front, pigeon). Each is the model + a few box colliders (cars: one box, 85 % of the height; trees: a trunk box; poles and signs: a thin box; the gas station: only the shop block; the pigeon has none).
  The colliders are rough on purpose: adjust them in the editor.

## Apartment shell and cars, 2026-12-16
- `assets/models/buildings/apartment_shell.glb` (2774 tris, source `RAW/Phantoss/blender_scripts/apartments.py`): exterior of the two walk-in apartment
  blocks. Materials ending `_wall` are recoloured by `ApartmentFacade`.
- `assets/models/vehicles/car_sedan.glb` (about 1260 tris, 4.5 x 1.82 m), `car_suv.glb` (about 1660 tris, 4.6 x 1.96 m), `car_wheel_sedan.glb`,
  `car_wheel_suv.glb`, `car_steering_wheel.glb`; source `RAW/Phantoss/blender_scripts/cars.py`. Nose towards -z, origin on the ground between the
  axles. Materials ending `_paint` take the car's `paint`; `_headlight` / `_taillight` glow. To replace a model keep those endings and the wheel positions.

## Town buildings, 2026-12-15 (shops)

Exterior + interior-skin shells for the 15 enterable town buildings (`assets/models/buildings/<name>_shell.glb`, sources `RAW/Phantoss/<name>_shell.blend`, built by the scripts in `RAW/Phantoss/blender_scripts/` - `shelllib.py`, `shopkit.py`, `flatshop.py`, `roofs.py`, one `<name>.py` per building, `convert_scene.py`). Each shell replaces the old plain BoxMesh walls/plinth/cornice/mullions/sills/roof/parapet/awning/sign board of the scene; it is added as the child node `Shell` (instance of the glb) of the building scene `scenes/buildings/town/<Name>.tscn` (diner: `scenes/buildings/waffle_diner.tscn`). The scenes keep every StaticBody/collision shape, SwingDoor, glass/shutter slab, label, interior object, light and marker (Clinic `WakeSpot`, Bank vault); only the visual meshes of the wall pieces were removed, so footprints, doors and openings are exactly as before.

Common: 1 unit = 1 m, origin at the centre of the footprint at floor level (building local, front = +Z, the glb carries the front on +Z). Walls 0.25 thick with real openings and reveals; the inner faces form the interior wall (material `<name>_inner`, same colour as the old room walls). Two mesh objects per file: `shell` (walls, trim, frames, awnings, sign panel, ...) and `roof` (roof deck only, material `<name>_roof`). Materials: `<name>_wall`, `_inner`, `_trim`, `_roof`, `_frame`, `_dark`, `_awning`, `_awning2`, `_slat` (shutter slats), plus `_stone` (bank, hardware, church), `_chim` (pub), `_band` (diner), `_stained` (church). No glass mesh: the window glass is still the scene's own glass slab (`Walls/Window*`), shutters of the closed shops are the scene's dark boxes with slats added in the shell. Colour materials only, flat shading, no textures. The sign text is the scene's `Sign` label (paper_label.gd) sitting on the sign panel of the shell (Bank: on the portico slab).

| file | footprint (m) | height | tris | notes |
|---|---|---|---|---|
| `pharmacy_shell` | 10 x 8 | 4.2 | 894 | flat roof + parapet, striped awning, two cross plaques (the scene's red `CrossV/H` + duplicates `CrossV2/H2` were scaled 0.5 and moved onto them) |
| `bakery_shell` | 8 x 8 | 4.9 | 1020 | closed shutters, awning, scene's `BreadBoard` (scaled) + `BreadBoard2` on two plaques |
| `barber_shell` | 7 x 8 | 4.5 | 978 | closed shutters, awning, bracket for the barber pole (poles moved to x=-3.25) |
| `postoffice_shell` | 9 x 10 | 5.1 | 1000 | closed shutters, stepped crest |
| `pub_shell` | 10 x 12 | 7.7 | 1086 | gable roof 28 deg (ridge along Z), brick chimney, gable vent, awning |
| `bank_shell` | 16 x 14 | 5.0 | 1005 | stone base, portico with pediment (projects 1.7 m, scene's two column bodies stay), ATM niche, upper blind windows |
| `library_shell` | 15 x 12 | 6.1 | 1308 | pediment over the entrance, upper blind windows |
| `market_shell` | 14 x 11 | 5.6 | 1090 | wide shopfront, striped awning |
| `hardware_shell` | 11 x 11 | 5.2 | 938 | stone base, awning, orange trim |
| `sports_shell` | 9 x 9 | 4.9 | 848 | awning |
| `clinic_shell` | 18 x 13 | 4.8 | 1132 | long glazed front, entrance canopy (1.8 m), two cross plaques (scene's red cross scaled 0.4, duplicated) |
| `church_shell` | 9 x 17 | 17.0 | 1725 | steep gable roof (42 deg), front tower on the centre axis with belfry louvres, pinnacles and a pyramid spire, 5 lancet windows per side + buttresses; scene's `Tower` collision moved to the centre and resized, two portal collision boxes `PortalL/R` added next to the door; `TowerCross`/`CrossV/H` moved to match, rose window `RoseWindow` moved onto the frontispiece |
| `fishing_shell` | 9 x 9 | 6.0 | 828 | gable roof 26 deg, awning |
| `police_shell` | 16 x 12 | 5.7 | 1018 | blue plinth/cornice, two stepped crest blocks, scene's badge scaled 0.6 and moved up |
| `diner_shell` | 14.4 x 10.4 | 3.8 | 1114 | red base, yellow fascia, ribbon windows on three sides, striped awning along the whole front (1.3 m), open entrance gap (no door leaf, as before) |

Checks done in Blender (`shelllib.Shell.check`): no same-facing overlapping coplanar faces in any shell.

**No two meshes in the same spot (fixed 2026-12-16).** Rules to keep when editing a shell or a building scene:

- Shell materials are **one-sided** (`use_backface_culling = True` in `shelllib.py`). Exported two-sided, the touching back-to-back faces inside a shell flicker.
- Side and back windows that do not open are *fake windows* (`shopkit.fake_window`: pane, frame, mullion, sill), not bare recesses, which read as walled-over windows.
- A scene's window pane sits **behind** the shell's frame (12 mm thick, 6.5 cm in from the wall face); shutter boxes are inside the frame opening; the door trim (`shopkit.door_frame`) only fills the gap around the door model.
- A shop's sign is only the text (plain `Label3D`, no `PaperLabel`): the sign board is part of the shell.
- Boxes that cross (crosses, crossbars, wall corners) are cut so that only one of them fills the crossing. The diner's counter top is one `CSGPolygon3D`, not a row of boxes.
- `ShopStand` / `ShopBasket` space their goods by the goods' size and put out fewer if they do not fit.
- The shop builders read the original shop layouts from `RAW/Phantoss/blender_scripts/shop_sources/`.

The same day in the fill buildings (`civic.py`, `misc.py`, `sheds.py`): the community hall's columns end inside the roof slab instead of poking through it, the chapel tower has a back wall above the nave roof, and the sheds have a flashing strip under each gable (the flat gable and the ribbed wall left a slit).

In the town itself (`world.tscn`, `central_park.tscn`) nothing solid stands inside a building any more: 16 trees removed, the cafe and laundromat moved apart from the corner shop, the small barber shop, bakery, furniture stall, dumpster, trash collector and school bus shifted, park trees pulled in from the apartment walls.

Left as they are (hidden, nothing to see): furniture feet sunk a few mm into floors, glass and fittings set into wall or frame thickness, the parts of an imported model that overlap each other by less than a few mm.

## Roadside (2026-12-18)
| file | script | what |
|---|---|---|
| `assets/models/street/motel_lot.glb` | `motel_lot.py` | the motel's 24 x 14 m car park: asphalt slab with cut corners, painted bays and arrows; `scenes/props/motel_parking.tscn` adds the sign |
| `assets/models/props/road_barrier.glb` | `roadside.py` | 3.1 m striped barrier (red/white slats, amber lamps, skids), front = -Y; `RoadSide` puts it across dead-end roads |
| `assets/models/props/guard_rail.glb` | `roadside.py` | one 4 m piece of steel guard rail on a post (beam with two ridges, a reflector), the road side = -Y; `RoadSide` repeats it with a MultiMesh |
Map icons (`assets/icons/map/*.svg`, 37 white-on-colour drawings) are original; replace one by dropping a PNG of the same name next to it.

## Walk-in shells and interior props (2026-12-18)
| File | Script | What |
|---|---|---|
| `assets/models/buildings/pizzeria_shell.glb` | `pizza_shell.py` | Mario's Pizza, 11 x 11 m (see "Pizzeria building and props" below) |
| `assets/models/signs/pizzeria.glb` | `signs.py` | "Mario's Pizza" sign (arch, script lettering) |
| `cafe.glb`, `diner_small.glb`, `library_small.glb`, `auto_repair.glb`, `fire_station.glb` | `cafe.py`, `shops_misc.py`, `civic.py`, `garages.py`, `fire_station.py` | re-exported with a real doorway instead of the blind door niche, plus inner walls, floor and ceiling (`interior.room`) |
| (helper) | `interior.py` | `room(M, W, D, H, T, front=[(s0, s1, height)])`; matching Godot side is `BuildingShell` |
| `assets/models/props/nav_arrow.glb` | `nav_arrow_3d.py` | the 3D guide arrow (thick, bevelled, green and about half transparent: light green top, dark green sides, pale bevel, 1.3 x 2.0 x 0.4 m, 192 tris, tip towards -Z), shown in a HUD viewport by the `Navigation` autoload for every pointer (jobs, the tutorial, your own map point). The older flat arrow is `nav_arrow.py` / `nav_arrow_v1.py` |
| `assets/models/items/pizza.glb`, `pizza_box.glb` | `pizza_items.py` | a whole pizza (the meal Mario sells) and the closed pizza box of the delivery job (items; `data/items/pizza.tres`, `pizza_box.tres`) |
| `assets/models/props/trafficsigns.glb` | `RAW/Phantoss/trafficsigns.blend` (by hand) | nine traffic signs with poles, textures embedded (Godot extracted them next to it as `trafficsigns_*.png/jpg`); shown by `TrafficSign`. Textures from the `traffic-sign-boards-collection` pack in Downloads: CHECK ITS LICENCE before publishing |
| `assets/models/human_female.glb` | `RAW/Phantoss/human_female_slim.blend` (made by `blender_scripts/femalize.py` from your `human_female.blend`) | slimmer body on the SAME 18-bone armature, same 3 meshes (`upperbody`, `arms`, `lowerbody`), same vertex order and UVs as `human_male.glb`, so every animation and every texture layer works on it unchanged; import settings copied from the male (same humanoid bone map). Worn by every person whose `CharacterLook.body` is `female` (`HumanModel` picks it) |
| `assets/models/props/boulders_single.glb`, `boulders_group.glb` | yours (copied from `RAW/Phantoss/props`; re-export over these copies) | one boulder (2.2 x 3.3 m) and a cluster (6 x 10 m), no material; `BorderBoulders` colours them and lines the map edge |
| `assets/models/props/cliff_lookout.glb`, `cliff_a.glb`, `cliff_b.glb`, `cliff_c.glb` | `cliffs.py` (in the look of your `cliff.blend`) | the drivable lookout and three plain cliffs, real size, materials `Grass` and `Dirt` (the game swaps in its own); shapes and heights are tables at the top of the script |

## Sports shop building and props (2026-12-22)

Vertex coloured, materials swapped in the `.import` files: `painted` -> `assets/materials/painted.tres`, `glass` ->
`shop_glass.tres`, `glow` (lamp bulbs, screens) -> `shop_glow.tres`. Sources in `RAW/Phantoss/blender_scripts/`:

| Script | Makes | Run |
|---|---|---|
| `sportkit.py` | the small modelling kit the two below use (written in Godot's axes) | (library) |
| `sport_shell.py` | `buildings/sports_store.glb` | `blender -b --python sport_shell.py -- <out.glb>` |
| `sport_props.py` | the 38 glbs in `assets/models/shop/` | `blender -b --python sport_props.py -- <out dir> [names]` |
| `shop_art.py` (plain Python + Pillow) | posters, signs, floor textures, wear decals | `python shop_art.py <project dir>` |

Props: clothing and round racks, two mannequins, display table, fitting rooms, shoe / gear / racket walls, trophy shelf,
framed jerseys, hoop, stand fixtures (`fix_*`), golf bag, putting mat, ball bin, weights, counter, bench, price tag, pendant
lamp, duct, pennants, shop door, and for the street: A-frame board, planter, bike rack, wall lantern, crates, cartons, doormat.

`sports_shell.glb` and `baked/sportsshop_interior.glb` (the old shop) are no longer used.

## Pizzeria building and props (2026-12-22)

Sources in `RAW/Phantoss/blender_scripts/` (same kit and material names as the sports shop props):

| Script | Makes | Run |
|---|---|---|
| `pizza_shell.py` | `buildings/pizzeria_shell.glb` | `blender -b --python pizza_shell.py -- <out.glb>` |
| `pizza_props.py` | the 26 glbs in `assets/models/pizzeria/` | `blender -b --python pizza_props.py -- <out dir> [names]` |
| `pizza_art.py` (Python + Pillow) | `assets/textures/pizzeria/` (floors, menus, signs, posters, photos) and the `soot` / `flour` decals | `python pizza_art.py <project dir>` |

The front door and the bench, planters, chalkboard, lanterns, bike rack, crates and doormat are the sports shop's. The old
`pizzeria.py` script and `scenes/props/street/pizzeria.tscn` are no longer used. All names on the walls are made up.

## Diner and shop fittings (2026-12-22)

Sources in `RAW/Phantoss/blender_scripts/`; the shelves and props are all made by script, so edit the script and re-run.

| Script | Makes | Run |
|---|---|---|
| `diner_shell.py` | `diner/diner_shell.glb` | `blender -b --python diner_shell.py -- <out.glb>` |
| `diner_props.py` | the other glbs in `assets/models/diner/` | `blender -b --python diner_props.py -- <out dir>` |
| `shop_fittings.py` | shelves, counters, stands, decor in `assets/models/shopfit/` | `blender -b --python shop_fittings.py -- <out dir>` |
| `shop_trim.py` | `shopfit/trim_<shop>.glb` (room sizes are a table at the top) | `blender -b --python shop_trim.py -- <out dir>` |
| `diner_art.py`, `shopfit_art.py` (Pillow) | `assets/textures/diner/`, `assets/textures/shopfit/` | `python <script> <project dir>` |

The old `buildings/diner_shell.glb` and the baked `waffle_diner*` pieces are no longer used, except the car park
(`baked/waffle_diner_outside.glb`). The kitchen and restroom still use the old baked appliances. All names are made up.

## Civic buildings (2026-12-22)

| Script | Makes | Run |
|---|---|---|
| `civic_fittings.py` | the props in `assets/models/civic/` | `blender -b --python civic_fittings.py -- <out dir>` |
| `civic_trim.py` | `civic/trim_<room>.glb` (room sizes are a table at the top) | `blender -b --python civic_trim.py -- <out dir>` |
| `civic_art.py` (Pillow) | `assets/textures/civic/` | `python civic_art.py <project dir>` |

All names and posters are made up.

## Cool Kids event and head accessories (2026-12-22)

Sources in `RAW/Phantoss/blender_scripts/` (same kit and material names as the sports shop props):

| Script | Makes | Run |
|---|---|---|
| `event_props.py` | the 16 glbs in `assets/models/event/` (arena pad, rails, ledge, funbox, arch, stall, barrier, bunting, speaker, gate ring, BMX board and block, Eagle board and bird, cosmic device) | `blender -b --python event_props.py -- <project dir>` |
| `event_art.py` (Python + Pillow) | `assets/textures/event/` (banner and signs) | `python event_art.py <project dir>` |
| `hats.py` | `assets/models/accessories/hat_*.glb` | `blender -b --python hats.py -- <project dir>` |

The BMX and skateboard posters in the sports shop are cut from your two pictures (`shop_art.py`); your originals are kept in
`RAW/Phantoss/poster_sources/`.

## Street props and street marks (2026-12-22)

- Models: `RAW/Phantoss/blender_scripts/street_props.py` -> `assets/models/street/` (post_box, news_box,
  parking_meter, utility_cabinet, trash_bags, tree_pit, name_post, roadworks, pallets, street_tree_leafy_a/b) and
  `guy_anchor.py` -> `guy_anchor.glb`. Scenes in `scenes/props/street/`.
- Pictures: `street_art.py` -> `assets/textures/street/` (seals, patch, oil, damp, drain, plate, cracks, gum, slab,
  leaves, flyers). Replace any PNG with your own of the same name.
- Font for the name posts: Lilita One (`assets/fonts/`, open font licence beside it).

## Rusty bicycle and the low globe (2026-12-23)
- `scenes/props/bike_rusty.tscn` uses the bicycle model with its green and iron materials replaced in code (`RustyBike`: orange-brown rust with darker patches, a dull frame); no new Blender file.
- `assets/models/street/roundabout_globe.glb` (`roundabout_globe.py`): the top of a huge globe, 2.7 m across at the foot and 1 m high, inside the ring of kerb stones, with a brass band at the foot. Africa and Europe face the warehouse end.

## Ambulance and venue props (2026-12-24)
- `ambulance.py` -> `assets/models/vehicles/car_ambulance.glb`: a van body with rounded roof corners, a cab-over fairing, a blue Star of Life
  and "AMBULANCE" block letters on both sides, belt stripes, side and rear doors with windows, red/yellow rear chevrons, step and bumper bar, roof
  vent, aerial, a big light bar (materials `beacon_red`/`beacon_blue` still flash in `car.gd`) and a push bar with wig-wag lights. The scene and
  its collision are unchanged. The old model is kept as `ambulance_v1.py`.
- `venue_props.py` -> `assets/models/venues/`: the pub, post office, barber and church furniture (46 models, listed in `MAKE` at the bottom).
  Wall pieces have their back at z = 0; hanging pieces have their lowest point at y = 0. Pairs: `pub_pendant` / `pub_pendant_long`.

## Starlit Curios (2026-12-24)
- `mystic_shell.py` -> `assets/models/buildings/mystic_shell.glb`: the octagonal cottage (faces numbered by `sin 45k, cos 45k`; face 0 holds the door
  and faces +z). Inner faces and the roof lining are flipped on purpose (shared materials cull back faces).
- `mystic_props.py` -> `assets/models/mystic/` (35 models; `cord.glb` is a 1 m cord to scale in y for hanging things). Wall pieces have their back at
  z = 0, hanging pieces their lowest point at y = 0. The `.glb.import` files map the materials to the shared ones (chrome, glass, glow, painted),
  or the models come out white.
- `signs.py`: new `mystic` sign (crescent, "Starlit Curios", "FORTUNES & CURIOSITIES").
- Vine cards are textures, not models: `assets/textures/vines/` (made by a small Pillow script; edit the PNGs freely), `scenes/props/vines/`.
- Forest card: `assets/textures/trees/pine_card.png`, the side view of `tree2.glb` (480 x 800 px for 4.8 x 8 m).
- `hats.py`: `hat_straw.glb` (the farmer's straw hat: ringed crown, band, wide drooping brim with a bound edge, a wheat ear in the band) and
  `straw_stalk.glb` (the wheat between his teeth; origin = the end in his mouth). Their `.glb.import` files map the shared materials like the other hats.
- `hammock.py` -> `assets/models/props/hammock.glb`: striped canvas hammock slung between two trees (the rope ends wrap round trunks at x = +-2.5; the trees are scene instances, not part of the
  model), rolled blanket pillow at -x, a stool and
  a jug on the +z side. Origin on the ground in the middle; the cloth's lowest point is y = 0.62.

- `intro_props.py` (built with signkit; run `blender -b --python intro_props.py`): `props/phantoss_box.glb` (the PHANTOSS medicine carton, 7.4 x 11.5 x 3 cm:
  indigo with a violet moon-and-stars panel, a teal name band, small print; front +Z, origin in the middle of the back, 3.2k tris) and `items/apartment_key.glb`
  (a brass key with a red tag marked 3, lying flat, 9 cm long, 0.4k tris).

## Homes and yards (2026-12-24)
- `home_props.py` -> `assets/models/home/` (46 models: garden, doorstep, balcony, children's, storage and farm things; the list is the `@prop`
  functions). Run `blender -b --python home_props.py -- <out dir> [names]`, then copy the glb files over. Two-sided sheets are added twice.
- `home_trim.py` -> `assets/models/home/trim_*.glb`: the wall fittings of one building type each, in the building's own coordinates.
- `signs.py`: `shed_a` "Bolt & Barrel Freight", `shed_b` "Frosty Bros Cold Store".
- The `.glb.import` files map the materials to the shared ones, as in the other prop folders.

## The player's flat (`assets/models/flat/`)
`flat_shell`, `flat_kitchen`, `flat_bath` and `flat_art` are built in place (building coordinates, y = 0 on the flat's floor). `flat_rod_*`, `flat_curtain_*_tied` / `_drawn` (the left half; the right one is mirrored), `flat_blind_*`, `flat_bulb` + `flat_bulb_glass`, `flat_switch` + `flat_switch_rocker` and `flat_clock_face` / `_hour` / `_minute` are the parts of scenes in `scenes/props/home/`: keep their origins when you change them (the hands turn round theirs). The others are loose props with their origin where they touch: floor or table pieces at the bottom, wall pieces at the wall, front = +Z. Vertex colours (`painted`), glass and glow as in the shops. How they are used: docs/SYSTEMS.md, "Furniture models and the player's home".
