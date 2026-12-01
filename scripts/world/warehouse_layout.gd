class_name WarehouseLayout
extends RefCounted
## The numbers that describe where things are in the warehouse (metres; x = east, z =
## south, the origin is the middle of the main entrance). The walls themselves are
## CSG boxes in the scenes (scenes/levels/world.tscn: the outer shell, the hall and the
## office; scenes/levels/warehouse.tscn: the walls between the rooms) - you can move them
## in the editor. When you do, check the routes below: supervisors and co-workers walk
## fixed paths, and some events place things on the "work floor".
##
##   z = -39.5 .. -27.7  Y room (north), shelves; a second floor over its two ends
##   z = -27.7 ..  -4.8  Z room (west part) | utility block | X room (east part)
##   z =  -4.8 ..  10    the corridor (reception, boxes, loading line); at its west end
##                       the hall (x -10..10, z -14..10) with the main door and the office
##   z = -51.4 .. -39.5  a passage (x 33.6..42.1) from the Y room to ...
##   z = -80.7 .. -51.4  ... the extra stock room (restocking crates), x 23.2..45.5
##
## The loading line is inside the corridor, at its south wall: the belt (x 14.5..22.2) ends at the
## robot arm, which puts the boxes on a pallet that waits in front of the LOADING GAP (x 23..29.5, a
## garage door). The truck stands outside with its rear to the gap; the pallet goes out through
## the gap. The plaza and the parking lot are in front of the hall.

## Height of the ceiling (the roof's underside) and of the walls (they reach the roof) in the warehouse proper (the corridor, the
## storerooms, the passage and the extra stock room), and in the entrance hall and office (a lower building next to it).
const CEILING := 13.0
const HALL_CEILING := 8.5
## Top of the second floor (its underside is 20 cm lower). The shelf staircase (region Y, 6 layers = 3.1 m, then a jump of 0.9 m)
## must reach it with a little to spare.
const SECOND_FLOOR_TOP := 3.8
## Where the ladder-ramp's foot may be dragged to (x): along the cross aisle at the south end of the gap between the two halves of the second floor.
const LADDER_X_MIN := 26.2
const LADDER_X_MAX := 34.6
## The edges of the second floor that face the gap (x), and the slab's far end in z.
const GAP_WEST_EDGE := 25.9
const GAP_EAST_EDGE := 34.9

## The rooms that get ceiling lights (x, z): the hall and office (room 0, the low building), the corridor, the Z, X and Y
## rooms, the passage and the extra stock room.
const LIGHT_ROOMS: Array[Rect2] = [
	Rect2(-10.0, -14.0, 20.0, 24.0), Rect2(10.0, -4.8, 43.5, 14.8), Rect2(10.0, -27.7, 18.5, 22.9),
	Rect2(35.0, -27.7, 18.5, 22.9), Rect2(10.0, -39.5, 43.5, 11.8), Rect2(33.6, -51.4, 8.5, 11.9),
	Rect2(23.2, -80.7, 22.3, 29.3),
]

## The ceiling height of room `index` (an index into LIGHT_ROOMS), and the underside of its roof trusses.
static func ceiling_for_room(index: int) -> float:
	return HALL_CEILING if index == 0 else CEILING


static func truss_bottom_for_room(index: int) -> float:
	return ceiling_for_room(index) - (0.64 if index == 0 else 1.12)


## The corridor: the "work floor" where boxes are packed (x, z).
const WORK_FLOOR := Rect2(11.0, -4.0, 41.0, 13.4)

## The conveyor belt: along the corridor's south wall, flowing east, to the robot arm.
const BELT_PATH: Array[Vector3] = [Vector3(14.5, 0.0, 8.6), Vector3(22.2, 0.0, 8.6)]

## The loading line. The garage door is in the gap of the south wall (x 23..29.5): its middle is GAP_X.
const GAP_X := 26.25
const ROBOT_BASE := Vector3(23.9, 0.0, 6.9)
const PALLET_SPOT := Vector3(26.25, 0.0, 7.0)
## Middle of the cargo area of the truck at the bay: it stands with its rear (to the north) 1.5 m from the door.
const TRUCK_BAY := Vector3(26.25, 0.0, 15.3)
const TRUCK_QUEUE := Vector3(35.0, 0.0, 17.0)    ## a second truck parked for show
## Where the trucks come from and leave to: south from the bay to the street (the industrial road
## at z 40), then east. (x, z of the corner points; the turn is rounded.)
const TRUCK_ROUTE_Z := 33.0
const TRUCK_ROUTE_RADIUS := 7.0
const TRUCK_ROUTE_END_X := 120.0

## Rectangles of the work floor that are already used (x, z): the order desk, the belt, the
## robot and the pallet, the box dispensers, the doors to the Z and X rooms, the electric unit,
## the forklift.
const WORK_FLOOR_BLOCKED: Array[Rect2] = [
	Rect2(28.4, -3.2, 3.2, 2.8),    # the order desk
	Rect2(14.0, 8.0, 8.6, 1.4),     # the belt along the south wall
	Rect2(22.6, 5.8, 6.0, 4.2),     # the robot arm, the pallet and the way out through the gap
	Rect2(47.0, -2.8, 5.5, 6.4),    # box dispensers and spare boxes
	Rect2(14.0, -4.8, 6.0, 3.0),    # in front of the door to the Z room
	Rect2(43.0, -4.8, 6.0, 3.0),    # in front of the door to the X room
	Rect2(10.0, 4.0, 2.4, 6.0),     # in front of the warehouse door
	Rect2(20.8, -4.8, 2.4, 3.3),    # the electric unit
	Rect2(48.2, 7.7, 2.7, 1.4),     # the forklift
]

## The supervisors' patrol loop (a closed path, see SupervisorManager): the corridor, the
## Z room's aisles, the Y room, the X room's aisles and back. They never go to the extra
## stock room (that is where the blind spots are).
const SUPERVISOR_ROUTE: Array[Vector3] = [
	Vector3(12.0, 0.1, 6.8), Vector3(16.75, 0.1, 6.6), Vector3(16.75, 0.1, -6.33), Vector3(11.2, 0.1, -6.33),
	Vector3(11.2, 0.1, -26.73), Vector3(15.25, 0.1, -26.73), Vector3(15.25, 0.1, -28.73),
	Vector3(51.0, 0.1, -28.73), Vector3(51.0, 0.1, -26.73), Vector3(52.0, 0.1, -26.73),
	Vector3(52.0, 0.1, -6.33), Vector3(45.75, 0.1, -6.33), Vector3(45.75, 0.1, 6.6), Vector3(24.0, 0.1, 6.8),
]

## Loops the co-workers walk (clear of the belt, the desk and the dispensers).
const WORK_LOOPS: Array = [
	[Vector3(19.0, 0.1, 2.6), Vector3(27.0, 0.1, 2.6), Vector3(27.0, 0.1, 4.2), Vector3(19.0, 0.1, 4.2)],
	[Vector3(35.0, 0.1, 5.6), Vector3(45.0, 0.1, 5.6), Vector3(45.0, 0.1, 7.6), Vector3(35.0, 0.1, 7.6)],
	[Vector3(21.0, 0.1, -28.73), Vector3(45.0, 0.1, -28.73)],
]
