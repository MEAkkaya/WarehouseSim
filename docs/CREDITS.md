# Credits (third-party assets)

Everything below is CC0 1.0 (public domain dedication). Credit is not required but given anyway. Each asset was
restyled in Blender to the game's flat low-poly look: textures removed, colours snapped to the game's palette
(the colours of the apartment block / town buildings), scale in metres, origin on the ground, front = -Y,
duplicate / hidden / coplanar faces removed, flat shading. Sources of the restyle are in `RAW/WarehouseSim/*.blend`,
scripts in `RAW/WarehouseSim/blender_scripts/assets_*.py`.

| Output file(s) in `assets/models/street/` | Original asset | Author | Source (licence checked on the page / in the pack's License.txt) | Changes |
|---|---|---|---|---|
| `car_sedan_*`, `car_hatch_*`, `car_suv_*`, `car_van_*`, `car_delivery`, `car_taxi` | Car Kit 3.1: sedan, hatchback-sports, suv, van, delivery, taxi | Kenney (www.kenney.nl) | https://opengameart.org/content/car-kit (licence CC0; pack License.txt: "Creative Commons Zero, CC0"); same pack as https://kenney.nl/assets/car-kit | Body stretched to real car size (non-uniform scale), wheels replaced by own 12-sided wheels (separate `wheel_*` objects), windows split into `glass`, texture replaced by flat palette colours, body colour = material `<car>_body` (colourway per file) |
| `street_tree_oak`, `street_tree_round`, `street_tree_tall`, `street_tree_pine`, `street_tree_small`, `shrub_round`, `fence_wood_rail` | Nature Kit 2.1: tree_oak, tree_default, tree_tall, tree_pineTallA, tree_small, plant_bushLarge, fence_simple | Kenney | https://opengameart.org/content/nature-kit (CC0) | Scaled to street-tree sizes (4-10 m), foliage and trunk recoloured to palette greens / wood, topology cleaned |
| `fence_board`, `flower_planter` | City Kit (Suburban) 2.0: fence, planter | Kenney | https://opengameart.org/content/city-kit-suburban (CC0) | Fence recoloured white, planter flowers recoloured, coplanar faces removed |
| `traffic_cone` | City Kit (Roads) 2.2: construction-cone | Kenney | https://opengameart.org/content/city-kit-roads (CC0) | Scaled to 0.7 m, palette colours |
| `sign_stop`, `sign_no_parking`, `sign_warning` | Street Pack: Sign_Stop, Sign_NoParking, Sign_Triangle | Quaternius | https://opengameart.org/content/lowpoly-modular-street-pack (CC0; pack License.txt: "CC0 1.0 Universal, Public Domain Dedication") | Rotated so the face looks to -Y, palette colours, 2.5 m pole |
| `pickup_truck` | Pickup Truck | Quaternius | https://poly.pizza/m/qn4grQgHm8 (Poly Pizza page: "CC0 1.0") | Palette colours, body = material `pickup_truck_body`, scaled to 5.3 m |
| `hedge_straight` | Hedge Straight | Isa Lousberg | https://poly.pizza/m/0ffeaITgEG (CC0 1.0) | Scaled to 2 m, flat palette green, decimated |
| `fence_iron` | Iron Fence | Kay Lousberg | https://poly.pizza/m/MDROOJeCSQ (CC0 1.0) | Scaled to 2 m, palette colours |
| `fence_metal_panel` | Metal Fence | Quaternius | https://poly.pizza/m/qWKhREFj7H (CC0 1.0) | Scaled to 3 m, palette colours |
| `gazebo` | Gazebo | Quaternius | https://poly.pizza/m/xYZB1TmGMv (CC0 1.0) | Scaled to 4 m, recoloured (cream posts, brick-red roof), hidden faces removed |
| `market_stall` | Market Stand | Quaternius | https://poly.pizza/m/DGIM5HGISb (CC0 1.0) | Scaled to 3 m, recoloured (wood, red/cream awning), hidden faces removed |

## Made by us (no third-party asset)
No suitable free model was found (or the free ones did not fit the style), so these were modelled from scratch in
Blender (a script, `blender_scripts/assets_proc.py`): `school_bus`, `fence_picket`, `chain_link_fence`, `brick_wall`,
`bollard`, `power_pole`, `billboard`, `street_clock`, `garden_shed`, `swing_set`, `slide`, `seesaw`, `bike_rack`,
`picnic_table`, `sign_speed_limit`, `sign_parking`, `sign_crossing`. They carry no licence obligations.

## Fonts (SIL Open Font License 1.1)
Used only to build the 3D lettering of the sign models (the font files are not shipped with the game). From
https://github.com/google/fonts (`ofl/` folder); the files and their licences are in `RAW/WarehouseSim/fonts/`.
Lilita One, Bebas Neue, Alfa Slab One, Pacifico, Rye.

## Looked at and rejected
- Kenney Retro Urban Kit (CC0): photo-like textures, gritty look, does not match the flat style.
- Kay Lousberg cars from Poly Pizza (CC0): tiny scale, low quality; Kenney Car Kit used instead.
- Quaternius storage sheds / huts, village market stalls (CC0): medieval look; the gazebo and one market stall were kept after recolouring, sheds were modelled instead.
- Kenney kits were downloaded from the OpenGameArt mirrors (kenney.nl blocks scripted downloads; nothing was bypassed).
