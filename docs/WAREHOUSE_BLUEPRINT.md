# The warehouse: a single-order fulfilment centre

The warehouse is modelled on how "e-commerce" fulfilment centres work: goods move in one direction and the worker walks
as little as possible. It replaced the old hall / corridor / three-rooms building on 2026-12-14.

![Floor plan](warehouse_blueprint.png)

## How real ones are laid out

1. **Receive / decant**: cartons come off trucks and are opened into yellow totes.
2. **Stow**: totes are put away into any free shelf slot, scanned as they go.
3. **Pick**: a picker takes items from multi-level "pick towers" into totes; a conveyor takes full totes away.
4. **Rebin**: orders with several items are sorted into a put wall, one cubby per order.
5. **Pack**: a station screen names the box size; pack, tape, label.
6. **SLAM**: the parcel is weighed and labelled automatically; wrong weights are pulled aside.
7. **Sort and load**: a sorter drops parcels into chutes by truck.

Off to the side: returns, problem solve, and the staff entrance (security, lockers, time clock).

## The building

76 x 62 m, 13 m high (x -24..52, z -52..10), one open hall on one floor. The front wall and main door are where they
were before.

| Area | Where | What is there |
|---|---|---|
| Staff lobby | front, x -7..7, 3.7 m ceiling | Lockers, metal detector, turnstiles, time clock, vending machines, bench |
| Inbound | front left | Docks 1-3, restock pallets, decant benches |
| Stow | left | Carts of totes |
| Pick towers X, Y, Z | north | The shelf regions: 5 corridors x 9 columns each, random height 2-4 shelves |
| Main walkway | across the middle | Overhead tote conveyor to the put wall |
| Pack hall | centre | Order desk, box dispensers, 12 stations, put wall, problem solve |
| Ship | front right | Belt, SLAM, sorter chutes, robot arm, pallet, docks 4-6 (4 is the working one) |
| Office | right | Shift office |
| Reserve stock | back | Tall pallet racking, restock pallets, forklift |
| Returns | back right | Benches for opening and grading |

The player's loop: **clock in, print a bill, pick, pack, belt, truck.**

Walking distance from the desk to a shelf, measured on the greybox with the same positions: 31.6 m on average (old
building 43.5 m), 56.6 m at most (old 68.5 m).

## What the change removed

- The second floor (regions U and V), the ladder and the parkour route up to them.
- Hiding places (blind spots).
- Co-workers and supervisors. **Nothing enforces the workplace rules now**: phone, smoking or eating on the floor have
  no consequence until persistent characters are added. The NPC scripts and scenes are still in the project, unused.
- The gantry crane.

## Decoration only, for now

The overhead totes, put wall, pack stations, SLAM arch, sorter, stow carts, inbound and returns benches and docks
other than 4 cannot be used.

## Jobs this layout makes possible (ideas, not built)

- **Stow**: put inbound totes onto empty shelves.
- **Returns**: open a parcel, judge it, restock it or bin it.
- **Rebin**: sort a mixed tote into the put wall under time pressure.
- **Problem solve**: fix a wrong-weight parcel flagged by SLAM.
- **Damaged goods**: broken items go into a marked tote, or cost you.

## Sources

No dimensioned interior blueprint of an Amazon building was found. The plan is our own design from published
descriptions of the process; station, shelf and conveyor sizes are estimates, and the game's shelves set the scale.

- https://www.allaboutlean.com/amazon-fulfillment-2/ (includes a floor diagram of the Bad Hersfeld site), and parts 3 and 4
- https://www.aboutamazon.com/news/operations/amazon-fulfillment-center-photo-tour
- https://www.mmh.com/article/a_visit_to_amazons_robotic_fulfillment_center
- https://ise.washington.edu/files/students/seniorprojects/senior_amazon.pdf (rebin and pack layout)
