# Warehouse asset wish list

What would make the warehouse better than the generated placeholders ([WAREHOUSE_DECOR.md](WAREHOUSE_DECOR.md)). Everything in "Models" and
"Textures" replaces a placeholder I built from boxes and cylinders; the rest is new. Sizes assume the game's scale (1 unit = 1 m, the
ceiling is 8.5 m, the floor top 0.1).

Done since: floor marble, corrugated iron, diamond plate, wood and a first set of decals (see WAREHOUSE_DECOR.md, "Textures used"). Still wanted: the marking decal sheet, more dirt decals (oil, tyre marks, puddles), and everything under "Models".

Order of value for the money (do these first): 1. floor + wall textures, 2. floor marking decal sheet, 3. dock door, 4. roof truss +
lamp, 5. wall fan + crane parts, 6. pallet racking + stacked cargo, 7. sign set.

## Models (Blender, low poly like the rest, origin at the point it attaches)
| # | Model | Notes |
|---|---|---|
| 1 | **Roof truss** (one 5.5 m span, 14 m span variant) + purlin | gusset plates, bolts; modular so I can scale to the room |
| 2 | **High-bay lamp** (dome, 2 chains, emissive disc as a separate surface) | one mesh, 600 tris is plenty |
| 3 | **Wall exhaust fan**: louvred housing + the rotor as a separate mesh with its pivot at the centre | so it can spin |
| 4 | **Gantry crane parts**: runway beam, bridge girder with end trucks, trolley/hoist, chain, hook block | separate meshes with pivots, yellow paint |
| 5 | **Steel pilaster / I-beam column** with base plate, top bracket, and a yellow/black foot guard | |
| 6 | **Roll-up dock door** (frame, slats, side rails, motor box), dock bumper, dock leveler, traffic light | open version too if the door should ever open |
| 7 | **Pipe kit**: straight, elbow, tee, flange, valve wheel, gauge, bracket, sprinkler head; **cable tray** (straight, corner), conduit | |
| 8 | **Safety kit**: steel bollard, concrete barrier, safety railing (straight, corner, gate), traffic cone, wet floor sign, wheel chock, convex corner mirror | |
| 9 | **Wall fixtures**: fire extinguisher + cabinet, first aid cabinet, eyewash station, exit sign (with arrow), emergency light, PA horn speaker, smoke detector, electrical panel, wall clock | |
| 10 | **Industrial vehicles/tools**: pallet jack, hand truck, floor scrubber, platform trolley, tool chest, workbench, ladder, gas cylinder rack | |
| 11 | **Heavy-duty pallet racking** (blue uprights, orange beams, wire deck, column protectors) | the current boltless shelf stays for the shelves |
| 12 | **Stacked cargo**: shrink-wrapped pallet (4-5 variants), drums (2-3 colours), IBC tote, cable drum, tyre stack, coil | |
| 13 | **Mezzanine kit**: steel stairs (straight, landing), railing, grating deck, I-beam supports, glazed supervisor booth | for a real second floor / overlook |
| 14 | **Windows**: clerestory frame with mullions (modular), skylight frame | |
| 15 | **Doors**: personnel door, double swing door with a porthole, fire door with push bar | |
| 16 | **Ladder** (aluminium, 4.5 m, feet and rungs) and **pallet racking** (uprights, beams, bay of boxes, pallet with shrink wrap) | the ladder is built in code now (scripts/props/ladder.gd), the racks in warehouse_decor.gd |
| 17 | **Office/break room**: vending machine (2 variants), water cooler, bench, locker (single/double), bin, plant, notice board | replaces the box versions in the hall |

## Textures (seamless, 1024 or 2048, PBR; albedo + roughness + normal + AO unless noted)
| # | Texture | Used for |
|---|---|---|
| 1 | **Polished concrete floor**: albedo, roughness (with worn patches), fine normal (trowel + aggregate) | the floor shader now makes this in code; a texture would add cracks and character |
| 2 | **Large-scale floor dirt overlay** (non-tiling 2048, greyscale) | breaks up the tiling over 40 m |
| 3 | **Painted corrugated steel siding** (albedo, normal, roughness, AO): light and dado variants | walls |
| 4 | **Roof deck** (corrugated, rust at the seams) albedo + normal | ceiling |
| 5 | **Steel**: galvanised, painted with worn edges, diamond/checker plate, rust | trusses, pipes, doors |
| 6 | **Hazard stripe** (tileable, slightly worn) | guards, hatches, bollards |
| 7 | **Floor marking decal sheet**: solid / dashed lines, corners, arrows, STOP, numbers 0-9, letters A-Z, crosswalk, forklift/pedestrian symbols, hatched boxes; clean + worn versions, with alpha | `Decal` nodes |
| 8 | **Dirt decals** (with alpha and normal): oil stains (4-5), tyre marks, scuffs, cracks, puddles, cardboard bits, drain grate | `Decal` nodes (now one generated noise texture) |
| 9 | **Wall grime decals**: rust streaks, water drips, soot above the lamps, scuffs at pallet height | `Decal` nodes |
| 10 | **Safety sign atlas**: ISO prohibition / mandatory / warning / safe-condition signs; 3 company posters; "days without accident" digits | signs |
| 11 | **Props textures**: cardboard, shrink-wrap (alpha), rubber mat, cork, wood bench, vending machine front art (drinks / snacks), locker doors | props |
| 12 | **Emissive maps**: lamp disc, exit sign, window sky, panel lights | |
| 13 | **Light cookie / gobo** (soft round gradient, maybe with a grille) | to put a pool of light under each lamp |

Normal maps are needed for: floor (trowel), siding (corrugation), roof deck, diamond plate, rust, cracks/puddle decals, rubber mat.

## Other
- **Fonts**: a stencil font (Saira Stencil, Stardos Stencil) for floor and wall text; a condensed sans for signs.
- **Audio**: warehouse ambience loop (distant hum, fans, ventilation), crane/chain, roll-up door, forklift beeper, PA announcements (short corporate
  messages), footsteps on polished concrete, a reverb preset for the warehouse bus.
- **Particles / effects** (I can build these in Godot): dust motes in the light shafts, steam from a pipe valve, sparks from a welder. Need a small
  soft-dot sprite and a steam puff sprite sheet if you want them nicer.
- **Reference**: a few photos of the look you want (a real distribution centre, a cold store, the company's brand colours) so the palette and the
  slogans match.
