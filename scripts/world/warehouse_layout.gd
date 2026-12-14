class_name WarehouseLayout
extends RefCounted
## The numbers that describe where things are in the warehouse (metres; x = east, z =
## south, the origin is the middle of the main entrance). The walls themselves are
## CSG boxes in the scenes (scenes/levels/world.tscn: the outer shell and the staff lobby;
## scenes/levels/warehouse.tscn: everything inside) - you can move them in the editor. When
## you do, check the numbers below: some events place things on the "work floor".
##
## One hall, x -24..52, z -52..10, laid out like a fulfilment centre (see docs/WAREHOUSE_BLUEPRINT.md):
##
##   z = -52 .. -40   reserve stock (tall racking), returns in the east corner
##   z = -40 .. -35   back walkway
##   z = -35 .. -22   the three pick towers (shelf regions X, Y, Z from west to east)
##   z = -21 .. -17   main walkway, with the overhead tote conveyor
##   z = -17 ..  -5   stow carts | put wall | pack stations and order desk | shift office
##   z =  -5 ..  10   inbound | staff lobby (x -7..7) | takeaway belt | sorter and shipping
##
## The loading line starts in the pack hall: the belt runs east past the SLAM arch, turns south
## and ends at the robot arm, which puts the boxes on a pallet that waits in front of the LOADING
## GAP (x 30..36.5 in the south wall, a garage door). The truck stands outside with its rear to
## the gap; the pallet goes out through the gap. The plaza and the parking lot are in front.

## The inside of the outer walls (x, z).
const BUILDING := Rect2(-23.85, -51.85, 75.7, 61.7)
## The staff lobby inside the main door (x, z): always loaded, the way in and out.
const LOBBY := Rect2(-7.0, 0.0, 14.0, 10.0)

## Height of the ceiling (the roof's underside) and of the walls in the warehouse, and of the staff lobby's own low ceiling.
const CEILING := 13.0
const HALL_CEILING := 3.7

## The rooms that get ceiling lights and roof decor (x, z): the lobby (room 0), then the hall in three
## bands: packing and shipping, the pick towers, reserve stock and returns.
const LIGHT_ROOMS: Array[Rect2] = [
	Rect2(-7.0, 0.0, 14.0, 10.0), Rect2(-24.0, -17.0, 76.0, 27.0), Rect2(-24.0, -40.0, 76.0, 23.0),
	Rect2(-24.0, -52.0, 76.0, 12.0),
]

## The ceiling height of room `index` (an index into LIGHT_ROOMS), and the underside of its roof trusses.
static func ceiling_for_room(index: int) -> float:
	return HALL_CEILING if index == 0 else CEILING


static func truss_bottom_for_room(index: int) -> float:
	return ceiling_for_room(index) - (0.0 if index == 0 else 1.12)


## The "work floor" where boxes are packed (x, z): the pack hall and the walkway.
const WORK_FLOOR := Rect2(-23.0, -21.0, 73.0, 20.0)

## The conveyor belt: east along the pack hall, south, then east to the robot arm.
const BELT_PATH: Array[Vector3] = [
	Vector3(4.0, 0.0, -4.0), Vector3(27.0, 0.0, -4.0), Vector3(27.0, 0.0, 8.6), Vector3(29.2, 0.0, 8.6),
]

## The loading line. The garage door is in the gap of the south wall (x 30..36.5): its middle is GAP_X.
const GAP_X := 33.25
const ROBOT_BASE := Vector3(30.9, 0.0, 6.9)
const PALLET_SPOT := Vector3(33.25, 0.0, 7.0)
## Middle of the cargo area of the truck at the bay: it stands with its rear (to the north) 1.5 m from the door.
const TRUCK_BAY := Vector3(33.25, 0.0, 15.3)
const TRUCK_QUEUE := Vector3(42.0, 0.0, 17.0)    ## a second truck parked for show
## Where the trucks come from and leave to: south from the bay to the street (the industrial road
## at z 40), then east. (x, z of the corner points; the turn is rounded.)
const TRUCK_ROUTE_Z := 33.0
const TRUCK_ROUTE_RADIUS := 7.0
const TRUCK_ROUTE_END_X := 120.0

## Rectangles of the work floor that are already used (x, z).
const WORK_FLOOR_BLOCKED: Array[Rect2] = [
	Rect2(7.4, -12.1, 3.2, 3.2),     # the order desk
	Rect2(3.5, -4.8, 24.3, 1.6),     # the belt along the pack hall
	Rect2(26.2, -4.8, 1.6, 4.8),     # the belt turning south
	Rect2(-8.0, -15.5, 2.0, 9.0),    # the put wall
	Rect2(-1.2, -14.5, 25.4, 1.8),   # the north row of pack stations
	Rect2(-1.2, -8.3, 25.4, 1.8),    # the south row of pack stations
	Rect2(5.4, -11.6, 2.0, 2.2),     # the box dispenser
	Rect2(17.0, -11.6, 4.0, 2.2),    # the small and big box dispensers
	Rect2(24.4, -5.4, 1.2, 2.8),     # the SLAM arch
	Rect2(25.8, -11.6, 1.8, 2.2),    # problem solve
	Rect2(32.5, -8.0, 19.5, 8.0),    # the sorter and its chutes
	Rect2(43.5, -15.0, 8.5, 6.0),    # the shift office
	Rect2(-22.0, -14.8, 8.5, 6.0),   # the stow carts
	Rect2(-21.5, -3.0, 11.0, 2.0),   # the decant benches
	Rect2(-2.0, -1.5, 4.0, 1.5),     # in front of the lobby door
]

## A patrol loop along the walkways (a closed path). Nothing walks it now: kept for characters added later.
const SUPERVISOR_ROUTE: Array[Vector3] = [
	Vector3(-2.0, 0.1, -2.0), Vector3(-2.0, 0.1, -19.5), Vector3(-10.0, 0.1, -19.5), Vector3(-10.0, 0.1, -37.5),
	Vector3(27.0, 0.1, -37.5), Vector3(27.0, 0.1, -19.5), Vector3(30.0, 0.1, -10.0), Vector3(30.0, 0.1, -2.0),
]

## Short loops for co-workers (none spawn now, see VisitGenerator.worker_count).
const WORK_LOOPS: Array = [
	[Vector3(-4.0, 0.1, -19.5), Vector3(20.0, 0.1, -19.5)],
	[Vector3(-4.0, 0.1, -37.5), Vector3(24.0, 0.1, -37.5)],
]
