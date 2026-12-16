# Building sizes (a reference to design the town with)

The idea: build a place from the INSIDE out (door, seats, space to move, counter, kitchen, toilet), then close it with
walls, and read the real size off the result. First one: a small diner (placeholder name "Waffle Diner", the sign is
a paper label you can rename). Scene: `scenes/buildings/waffle_diner.tscn`, placed in the town at (178, 62) under
`Town/Buildings/WaffleDiner`. Floor plan with the main dimensions: [diner_plan.png](diner_plan.png).

## The diner (what is built)
| Part | Size |
|---|---|
| Outside | 14.4 m x 10.4 m (150 m2), 3.2 m high, walls 0.25 m, flat roof |
| Inside | 13.9 m x 9.9 m (138 m2) |
| Front door | 1.2 m wide opening, 2.1 m high, in the MIDDLE of the long front wall |
| Front windows | 1.5 m tall glass from 0.9 m to 2.4 m, over the whole front and the front 7.6 m of both side walls |
| Booth (4 seats) | table 0.75 x 1.7 m between two benches, each bench = two of your `bar_couch` models side by side (1.8 m); footprint 1.83 m across x 1.8 m. Every table is a booth: 3 along the front window (right of the door), 3 in a row in the middle, 4 along the east wall, 4 along the back wall |
| Counter | a quarter ring round the front-LEFT corner (left as you come in): radius 3.95-4.65 m (0.7 m deep body), top 0.9 m deep (0.2 m over the customer side), 1.12 m high because your `bar_stool` is 0.9 m high; a 1.1 m gap for the staff at the west wall; 11 stools at 0.6 m spacing on a circle of radius 5.3 m |
| Kitchen | in the corner inside the ring: a run along the front wall (fryers, grill) and one along the west wall (fridge, prep), 0.8 m deep, about 1.1 m of staff lane in front, hood at 2.4 m; a small staff pocket (dish sink, shelving) between the counter's end and the restroom |
| Restroom | 2.45 m x 2.4 m in the far (back-left) corner next to the counter side, door 0.8 m wide, toilet and sink |
| Seats | 56 (14 booths) + 11 (stools) = 67 |
| Parking | 26 m x 17 m lot, 9 yellow bays per row (2.6 m each, 5 m deep), two rows, 1.6 m walkway at the front |
| Total plot | about 26 m x 36 m (lot, building and dumpster yard) |

Walkways: about 2 m between the rows of booths, 1.1 m between the kitchen equipment and the counter, 1.0 m between the stools and the door. (0.9-1.0 m is the tightest walkable aisle, 1.2-1.5 m is comfortable.)

## Rules of thumb that came out of it
- A small restaurant like this is about 140-150 m2 (about 1,500 sq ft), roughly 14 x 10 m. These numbers are from memory and approximate, not measured
  from a specific restaurant; adjust the diner if you know better.
- Human-scale details: door 1.0-1.2 m wide and 2.1 m high; ceiling 3.0-3.2 m; counter 1.05 m; stool seat 0.65 m; table 0.75 m; booth bench 0.45 m high
  with a 0.95 m back; aisles 1.2-1.5 m; one parking bay 2.6 x 5 m, an aisle between two rows 7 m.
- The player is 1.8 m tall: a 2.1 m door is tight but right; tell me if it feels low and I will raise it.
- Buildings in the town now (measured from the scene): the shops are 8 x 7 m (4.6 m high), the houses about 6 x 5.5 m (they differ), the apartment
  blocks about 9 x 8 m. For comparison the diner is 14.4 x 10.4 m: the shops are about a third of its floor area, so a shop this size could not hold a counter, a
  kitchen and 67 seats. A real restaurant wants about 10 x 14 m and up; a small shop 6 x 10 m.

## How it is made
No script is needed: the diner is plain nodes (boxes) in one scene, so it can be moved piece by piece in the editor. The seats are two small prop scenes in
`scenes/props/diner/`: `booth.tscn` (your `bar_couch.glb` x4 and a table) and `stool.tscn` (your `bar_stool.glb` and a collision cylinder). The counter is 16 straight pieces on a circle, so it looks round. Collision is on the walls, the counter, the kitchen equipment, the booths and the stools. Inside there are 8 omni lights (always on). Nothing in it is interactive yet.

# The American house (an example home: size reference)

A two-storey suburban house with an attached two-car garage, an attic, and everything made of plain boxes (no models), so it can be moved piece by piece in
the editor. Scene: `scenes/buildings/american_house.tscn` (drag it into the town; its origin is at ground level, the FRONT faces +Z, the street side).
Two of them stand in the town now, on a terraced block of ground (see below). Floor plans: [house_plan.png](house_plan.png). This is the size to model a house for: the town has
a low population, so houses are cheap and big.

## Sizes
| Part | Size |
|---|---|
| Main block (outside) | 14.0 m x 10.0 m, two storeys |
| Garage (outside) | 6.4 m x 7.0 m, one storey, attached at the front right; inside 6.2 m x 6.5 m (40 m2): two cars 4.5 x 1.8 m with a 1.1 m walkway beside them |
| Whole footprint | 20.4 m x 10.0 m, plus the porch (3.6 x 2.0 m); the driveway (6 m wide) and the path are part of the lot, see `american_suburb.tscn` |
| Living space | about 125 m2 on the ground floor + 125 m2 upstairs (about 140 m2 per floor with the walls: roughly 3,000 sq ft in all), plus an attic and the garage |
| Heights | ground floor 2.6 m clear, upper floor 2.5 m clear, floors 0.25 m thick, walls 0.25 m (inside walls 0.12 m); eaves at 5.6 m, ridge at 9.64 m, roof 30 degrees (the gable faces the street) |
| Doors | 1.0 m wide x 2.1 m high inside, the front door 1.2 m, wide openings 1.6-3.0 m, garage door 4.9 m x 2.2 m (closed: the garage is entered from the mudroom) |
| Windows | 1.2-1.5 m wide, sill 0.9 m, top 2.1 m |
| Stairs | main stairs 1.2 m wide, 15 steps of 0.19 m, 3.7 m long; attic stairs 0.8 m wide, steep (14 steps, 3.0 m long) |

## Rooms (clear size between the walls, in metres)
| Ground floor | Size | Upper floor | Size |
|---|---|---|---|
| Living room | 6.5 x 4.2 | Parents' bedroom | 6.5 x 4.2 |
| Dining room | 6.5 x 5.2 | Master bath | 3.2 x 2.2 |
| Kitchen (island, stools) | 6.9 x 4.2 | Walk-in closet | 3.2 x 2.2 |
| Foyer with the stairs | 3.3 x 5.2 | Kid 1 bedroom | 6.5 x 2.9 |
| Mudroom / laundry (garage door) | 3.5 x 3.0 | Kid 2 bedroom | 3.5 x 3.5 |
| Half bath | 3.5 x 2.1 | Family bath | 3.5 x 3.7 |
| Garage (2 cars) | 6.2 x 6.5 | Linen closet | 3.5 x 2.1 |
| | | Hall (3.3 m wide, with the stairwell) | 3.3 x 9.5 |
| | | Attic (headroom over 1.8 m only in the middle, about 7 m wide) | |

Every room has its name and size printed flat on the floor (Label3D nodes under `Rooms`), and furniture as boxes (sofa, beds, tables, cars...) so you can feel the scale.
Collision: walls, floors, furniture, stairs (a solid ramp under the drawn steps, like the apartments) and glass. The inside has 17 warm omni lights (always on).

## Checked
I walked the player capsule (0.7 m across, 1.8 m high) through every doorway and the main and attic stairs in a scripted test: all of them are passable; the closed garage door blocks, as it should.
Nothing else is interactive (no doors to open, no lights switches).

## Notes for the ground
The house has no ground of its own (it stands on whatever is there, floors are drawn a hair above the origin). The porch is a thin visual slab. The player cannot
climb steps: keep floors and thresholds level, and use ramps (the terrain slope itself is the walkable surface; steps drawn on it are visual only).

## The suburb block (two American houses) - removed from the town 2026-12-16
Replaced by the new houses (`house_a/b/c`, docs/MAP.md); the scenes stay as a size reference.
Scenes: `american_house.tscn` = ONE house (the building only); `american_lot.tscn` = ONE house + its driveway, path with steps, mailbox and front bushes (made for a 0.9 m pad with the street 14 m ahead);
`american_suburb.tscn` = the terrain, the stairs, rocks, trees and two lots (`Lots/LotA`, `Lots/LotB`).
`scenes/buildings/american_suburb.tscn`, placed at `Town/Buildings/AmericanSuburb` (world 51, 0.09, 162): the block between the streets x 24 and x 78, z 138 and z 186.
The 25 small houses that stood there were removed (House15, 16, 18, 22, 24-27, 30, 33, 36, 37, 40-42, 44-46, 48, 52, 53, 55, 56, 58 and Apartment03).
- **Ground**: one `TerraceBlock` (`scripts/world/terrace_block.gd`): flat, slope, flat, slope along z (north to south): street level -> 1.6 m up a slope of 6 m (15 degrees) ->
  flat terrace 4 m -> down to the 0.9 m pad (10 degrees) -> flat pad 14 m (the houses) -> down to the street over 6 m (8.5 degrees, the driveways). The sides taper to the normal ground over 1.7 m.
  Edit the `profile` (z, height pairs), `size` and `side_slope` in the Inspector; heights are metres above the town's ground.
- **Houses**: two, 20.4 m wide, side by side with a 2.3 m gap; the back yard is the terrace. Each has a concrete driveway (a flat apron then a ramp), a path with steps to the front door and a mailbox.
- **Hiding the joins**: a staircase (1.8 m wide, rails) up the first slope, rocks at the feet and tops of the slopes, bushes in front of the houses, trees on the terrace and the sides.
- Everything is plain nodes in that scene except the ground mesh. Nothing grows on the block by itself (TownBuilder treats it as a building).
- Checked by walking the real player: street -> front door, both driveway ramps, the stairs up to the terrace and down to the pad, and onto the sloped sides.

## The apartment block (the player's home)
`scenes/buildings/apartment_block.tscn`, made from boxes plus your furniture models. Six of them stand round the central park (`Town/Buildings/Apartments`); the player's block is
`HomeApartment` at (32, 110.8), its entrance facing east onto the park. It replaced the old one-room "Home" (`scenes/props/home.tscn` is no longer used).
- **Outside:** 13.6 x 8.4 m, 3 storeys of 3.0 m (9.0 m high plus a 0.9 m roof edge). **2 flats per floor, 6 flats.** A stair core in the middle (3.0 m wide), a flat on each side.
- **We live on the first floor** (the one up one flight of stairs), left flat, **flat 3**. Ground floor = flats 1 (left) and 2, first floor = 3 and 4, second floor = 5 and 6.
- **Flat 3 (the only one with an inside): 4.85 x 7.9 m = 38 m2.** One studio room (bed, wardrobe, bedside table, desk with monitor and keyboard,
  table with two chairs, beanbag, a kitchenette along the door wall) and a bathroom of 1.7 x 2.2 m in the back corner (toilet, sink, shower tray).
  Ceiling 2.75 m. Door 0.95 x 2.05 m. Windows 1.2 m wide, sill 0.9 m, head 2.1 m.
- **All other flat doors are locked** ("Locked (door of flat 4)"), so nothing is built behind them: those five flats are solid boxes with painted
  windows (no objects, no memory). Open one by unticking `Locked` on its door node (`Doors/Flat4Door`) and building the inside.
- **Stairs:** two flights per floor (8 steps of 0.19 m), a half landing at the back with a window, a small landing at the front where the two flat doors are
  (1.75 x 3.0 m). Slope about 34 degrees, so the player walks up them. Handrail on the inner side.
- Entrance: a canopy, the sign APARTMENTS, mailboxes inside, a camera and, on the roof, three air conditioners (your models).
- The dev phone's "Home (apartment)" teleport stands in front of the entrance. Houses stand at least road half width + 2 m (the sidewalk) back from the road: lot depth from the road centre to the house front is half width + 9 m.

## Your bedroom models (scenes/props/furniture)
All of them were drawn about 2.2 times too big, so the wrapper scenes scale them by 0.45 (and the double bed by 0.6 x 0.45 x 0.45).
Origin = the middle of the bottom, front = +z. Real sizes: single bed 1.15 x 2.05 x 0.84 m (the headboard end is -z), double bed 1.5 x 2.05,
bedside table 0.53 x 0.46 x 0.51, wardrobe 1.02 x 0.78 x 2.3, desk 1.26 x 0.80 x 0.77, table 1.26 x 0.77 x 0.77, chair 0.46 x 0.44 x 0.89,
beanbag 0.78 x 0.80, monitor 0.59 wide, keyboard 0.42 wide. The bedrooms of the American house use them too.

## New props (your models, wrapped in scenes/props)
| Model | Size (m) | Notes |
|---|---|---|
| barrel | 0.55 x 0.77 x 0.55 | scale the root 0.8-1.35 for variety |
| crate | 0.93 cube | scale 0.6-1.5, small ones stacked on big ones |
| brick_patch | 2.23 wide x 1.08 high x 0.08 thick | no collision; scale 1-1.8 on big walls |
| electric unit (ecunit) | 1.88 wide x 1.88 high x 2.93 deep | doors face +z |
| loader (forklift) | 2.4 long x 1.0 wide x 1.45 high | forks point +x |
| water tower | 5 x 5 footprint, 12.4 high | solid legs only |
| chimney | 1.38 x 1.38, 8.07 high | factory size; scale 0.35 for a house |
| garage door (script) | 6.5 x 4.5 | the loading gap |
| vent_base / vent_corner / vent_door | duct 2.1 m square, base 2.15 m long; grille 2.1 x 2.1 x 0.05 | used at scale 0.6; the corner opens to +x and -z |
