# Town ideas ("make it feel like a city")

Reference: a screenshot of Schedule 1 (a town with an elevated railway, utility poles, parked
cars, forested hills, mountains behind). Our town feels like a village of boxes next to that.
These notes are the wish list taken from it, so we do not forget them when we implement things.
Status: DONE / PARTLY / LATER (needs models, or needs a design decision).

## The general direction
- **Fewer, bigger, more detailed buildings** that feel real size (stores, restaurants, a gas station), instead of
  many small boxes. Detail comes from the user's own models and hand-placed nodes (see
  `prefer-scene-nodes-over-generators`): the generator only does high-count things.
- **City furniture everywhere**: street lamps, utility poles with cables, traffic lights, parking bays,
  road markings, benches, fire hydrants, bus stops, signs.
- **Uneven ground**: the ground has highs and lows (not a flat slab). LATER: it touches everything
  (roads, buildings, lakes sit on the flat ground now), so it needs a plan: gentle noise on a
  heightmap ground, roads and building lots flattened.
- **Close, forested hills / sharp borders**: DONE as a cliff wall all round the town (about 40 m high) with a forested plateau on top
  (about 10,500 pines in two levels of detail) and higher mountains behind; fog halved. The first version was a belt of soft hills;
  the user asked for cliffs, so the border is sharp. See docs/SYSTEMS.md "Landscape".
- **Entrance through tunnels**: PARTLY. Two tunnel portals at the ends of the main road (north and west), 36 m long,
  lit, ending in a closed shutter ("TOWN EXIT - CLOSED FOR MAINTENANCE"). They lead nowhere yet: when we have
  somewhere to go (other areas, fast travel, the player's arrival), the shutter becomes a door or a loading trigger.
- **Elevated railway** on a bridge (pillars, deck, rails) with roads passing underneath, instead of a
  railway on the ground. LATER (the station and the rail strip would move up; decide how the player gets to
  the platform).

## Systems
- **Wallet and bank account** (ATM on the street): cash in the wallet vs money in the bank. Today there is only
  the bank (phone app); the ATM would let you withdraw/deposit, and some shops/venues only take cash. LATER.
- **Size reference**: a first building was built from the inside out to learn real sizes: the "Waffle Diner" (14.4 x 10.4 m, 67 seats, round corner counter, kitchen, restroom,
  parking), see docs/BUILDING_SIZES.md. Since 2026-12-17 the cook Earl sells the menu (docs/SYSTEMS.md "Talking to people").
- **Food as energy sources**: the Waffle Diner (cheap, filling food) and the Bakery now sell meals through their staff (2026-12-17). A high-end restaurant (expensive, luxury food) is still LATER.
- **Gas station**: open 24/7, expensive and low quality goods (no fuelling: there are no vehicles to fuel). LATER.
- **Pub**: a night venue (opening hours in the Places app like the club). LATER.
- **Car gallery** (vehicle shop), **theatre** (cannot enter, only makes the town feel alive: posters,
  lit marquee). LATER.

## Public places
- **Central park** in the middle of town, surrounded by apartments: DONE (fountain, paths, benches, bins; docs/MAP.md). The old west park stays.
- **Green park with benches**: DONE (first version: lawn, paths, benches, trees, lamps), see `Town/Park` in the scene.
- **Dog park**: PARTLY (a fenced pen inside the park, empty: no dogs yet).
- **Skatepark**: DONE (a home-made park in the field north of the barn; the second one in the industrial area was removed; docs/SYSTEMS.md "The skateboard").
- **Autopark** (a car park lot, with painted bays) and **small parking spots at the side of the road**:
  PARTLY (painted roadside bays via `TownRoad.parking`; no cars: they need vehicle models).
- **Traffic lights** at junctions (with a light cycle) and **street lamps**: lamps DONE (`StreetFurniture`),
  traffic lights LATER (a prop scene + a cycle script, placed at the 4-way junctions).
- **Utility poles with cables** between them: DONE (`StreetFurniture`, per road: `TownRoad.utility_poles`).

## Life and humour
- **Pigeons**: flocks sit in the street (on the ground, on lamps, poles and roofs). When you come near they fly
  away, and they fly down and land again somewhere later. LATER (needs a bird model and an animation:
  idle, take-off, flight, landing; the behaviour is a small state machine, a few dozen birds at most, only
  simulated near the player). Source: the user's idea.
- **Meme easter eggs**: many of them, spread over the whole game, small and mostly optional.
  Keep a list here; every egg gets a line (where, trigger, what happens). LATER, one by one.
  - **"State property" dialogue while fishing**: when you fish (see
    "Fishing" below), the dialogue about the fish/the lake being state property appears. The exact wording and
    who says it are for the user to give when we build fishing out.

## Done on 2026-12-17 (polish pass)
People to talk to in every open shop, a dialogue bubble with answers and a shop panel (Talker, DialogueBox, ShopPanel), furniture that changes the flat, meals at the diner and the bakery, an Achievements app
(the list of things to do, which also shows what is still "coming soon"), real icons on the phone, and a map that always fills the view. Kept out on purpose: the elevated railway, uneven ground, traffic lights,
pigeons, the haunted house and a gas station (cars need no fuel) are big changes or need models.

## Gameplay ideas (added 2026-12-03)
The user gave these as titles. Anything marked "reading" is a guess to confirm before building.
- **Fishing**: PARTLY. Done: casting, waiting for the float to be pulled under (Minecraft style), trash catches and the trash
  collection bin (docs/SYSTEMS.md "Fishing"). Real fish with sizes and the campfire: done. Still open: better float model, recorded sounds, and the "state property" egg above.
- **Sledgehammer and breaking store windows**: LATER. Needs a sledgehammer (item, model, swing) and shop glass that
  shatters. Reading: breaking a window should get the police involved (see "Cops and stealth").
- **The grass plant from Resident Evil**: LATER. Reading: our own version of the green healing herb, a plant you find
  and use to get health back. Our own model and name, nothing copied from that game.
- **The lock from Silent Hill: Origins**: LATER. A nod to a lock in that game; the user to describe how it works and
  where it goes.
- **A hill you can visit**: LATER. Reading: a hill in or next to the town that you can walk up (today the town is
  ringed by cliffs you cannot climb). The player only handles slopes up to 45 degrees.
- **Cops and stealth**: LATER. The police station and two patrol cars already stand on High Street, nothing moves yet.
  Reading: police who notice crimes, and ways to avoid being seen (crouching exists already).
- **X-ray scanner at the warehouse exit**: LATER. Reading: a scanner you walk through when leaving that detects
  goods you are taking with you, so smuggling has to get around it.

## Places and venues (added 2026-12-04)
The user gave these as titles. Anything marked "reading" is a guess to confirm before building.
- **Pizzeria and delivery**: DONE 2026-12-18 (Mario, the pizza bike, timed orders with tips: see SYSTEMS "Traffic, the ambulance and the people of the town").
  Reading: a pizza place you can eat at, and delivering its pizzas around town as a job
  (the bike and the skateboard are already there to do it with).
- **Sports shop**: DONE (2026-12-08, north side of High Street; docs/MAP.md). It sells skateboards and bicycles too.
- **Odd glasses easter egg / quest**: LATER (wearing glasses is an achievement now). The glasses and what they do exist; nothing hands them out yet.
- **Skate shop**: covered by the sports shop (skateboards are sold there, with a talkative owner). LATER for a separate shop. Reading: sells skateboards (the board is already a hotbar item, so a shop can sell it) and things
  for it.
- **Tobacco shop**: LATER. Reading: where cigarettes are bought.
- **Gas tank**: LATER. The user to say what it is (a fuel can you carry, a big tank standing in town, or part of the "Gas
  station" under Systems).
- **Vehicle gallery**: LATER. The same idea as "Car gallery" under Systems: a shop that sells vehicles.
- **Haunted house on a hill**: LATER. Reading: could be the "hill you can visit" under Gameplay ideas.
- **The haunted house becomes a night club after restoration**: LATER. Needs a way to restore it (money? work?) and the
  club itself (there is no night club at the moment).
- **Cannibal lair**: LATER. Title only; the user to describe it.
- **Pub with 8-ball, bowling and karaoke nights**: LATER. Extends "Pub" under Systems: three things to do there (two games
  to build, and karaoke on certain nights; which nights is for the user to say).

## Ground and terrain (design notes from the user; the layout is not final)
- DONE as a first example: `TerraceBlock` (scripts/world/terrace_block.gd), used by the suburb block (see docs/BUILDING_SIZES.md). The rest of the town is still one flat slab (the slab's mesh was tilted in the editor, which made the generated ground sit at 1.4 m: it is flat again).
- The ground is NOT one flat plane and NOT one slope: use SEVERAL ground planes, flat, then a slope, then flat, then a slope, so there are small height differences
  and the town is not fully flat. Where something must be flat (a building, a plaza, a car park) its own flat ground mesh is put there.
- The joins between planes are hidden with stairs or natural objects (rocks, bushes, retaining walls, trees) around the slopey planes so it looks natural.
- Roads come as meshes (straight, turn, intersection...) and proper sidewalks; the user makes them. Houses stand on their own flat pad.
- Rules that follow from the player: it cannot climb steps (only slopes up to 45 degrees), so every doorstep must be level or a ramp.

## Story and mystery (LATER; the user has a plan that connects them, so no details here)
- Hospital
- Library
- Well into the sewers
- Blood moon
- Warehouse ventilation into the backrooms
- Friend raccoon Jimothy (a still placeholder of him stands by the barn; the friendship is yours to add)

## Your city models, placed to look at them (first pass)
Models in `assets/models/`: bench, trash bin, dumpster (`trashbin2`), CCTV camera, air conditioner, door, police station.
Each has a small wrapper scene (`scenes/props/street_bench.tscn`, `trash_bin.tscn`, `dumpster.tscn`, `cctv_camera.tscn`,
`ac_unit.tscn`, `shop_door.tscn`, `scenes/buildings/police_station.tscn`) that holds the scale, the facing (front = +z) and a
simple collision. They sit in `Town/Props/StreetStuff` (groups Benches, TrashBins, Dumpsters, Cameras, AcUnits, Doors) and
`Town/Buildings/PoliceStation`: police station north of the shopping street (14, 79.5) facing the road, benches on the
lawn and in front of the shops near the spawn, dumpsters/AC units/doors in the alleys between the shops, cameras on shop walls. Benches are also spread around town (`StreetStuff/CityBenches`: 15, one every ~30 m along the neighbourhood streets, found by walking the roads and skipping buildings/lakes) and in the park (`ParkBenches`; the 8 old park benches now use the new bench model too). Trash bins are only in the park for now (`ParkBins`, 4), none on the streets.
Scale used (the models come out small): bench x1.6, trash bin x1.6, camera x1.5, AC x1.3, door x1.3; police station x2 (about 9 x 10 x 13.5 m; the user found x1.0 and x1.6 too small, it can go bigger), dumpster x1.0.
The street lamp model is not in the folder yet (the town still uses the generated lamps).

## Road blocks and decals: first version built (see docs/SYSTEMS.md "Road blocks, asphalt and decals")
Built: `RoadBlock` scenes for the 3 models (base, corner1, curvy1) that snap end to start, the asphalt material, 3 decal scenes (manhole, tire tracks, asphalt damage), 38 decals placed on the real roads.
**Models still needed** (all 6 m wide, start edge on z = 0 with the road running towards -Z, same origin on every piece; the current left-corner origin works, `start_point` says where the middle is): corner with MORE SEGMENTS (16+ per 90 degrees; today the curves look faceted), a
second corner radius (tight, for side streets), left-hand versions are not needed (the script mirrors), a T-junction, a 4-way crossing, a road end/dead end (cul-de-sac turning circle), a 3 m road-to-driveway
apron, a narrow lane (4 m) for back streets, and a ramp/step piece for the sidewalk crossing. Also apply the scale in Blender (they carry a (3, 1, 1.5) object scale today), unwrap the corner UVs (corner1's
curve section is flattened to a line in UV space) and keep the UV direction along the road the same on every piece.

## Plan: chainable road blocks and decals (recommendations)
- **Decals = Godot `Decal` nodes** (Forward+), not transparent planes and not per-model baking: they project onto any surface (curved, stepped, several overlapping), no z-fighting, nothing to bake. Keep them thin,
  give them a distance fade (`distance_fade_begin/length`, about 40-60 m), and keep moving things (player, cars, NPCs, items) off the decals' `cull_mask` (put them on visual layer 2).
  Use for: tire marks, oil stains, cracks, manholes, puddles, mold and dirt on walls, dark rings under bins. Not for lane lines on curves (a decal is a straight projection): those belong in the road block's UVs.
- **Road blocks**: model them at REAL size in Blender (1 unit = 1 m, one standard width, for example 6 m = two 3 m lanes), apply scale before export, origin = the middle of the start edge, road runs towards -Z, and
  mirror pieces in Blender (do not use negative scale in Godot). Texel density the same on every block. A block scene = mesh + `Marker3D` Start/End + a lane `Path3D` curve per lane (for the cars), so a chain is a
  chain of lane curves. Make the lane marking texture start and end in the middle of a gap, so any two blocks join with a normal-looking dash. Asphalt grain: world-space triplanar; markings: UV.
- Scaling a block in Godot scales the painted lines and the texture too (a 15 cm line x3 = 45 cm), so scale in Blender. Corner proportions from the test (centre-line radius 1.25x and 2.25x the width) are good for streets.

## How the done parts are made (so they can be tuned or replaced)
See docs/SYSTEMS.md "Street furniture". Short version: `scripts/world/street_furniture.gd` reads the roads and
places lamps, poles, cables and road markings (MultiMesh, made from simple shapes, no models). If you make a lamp or
pole model, point the generator at it instead of the generated shapes. The park is plain nodes under
`Town/Park`: move, delete and add them in the editor.
