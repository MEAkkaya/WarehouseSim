class_name CarDriver
extends Node
## Drives a Car by itself along the roads: the town's traffic, the ambulance. It presses the same controls a player would
## (throttle, steering, then Car.simulate), so the car behaves, crashes, dents and burns like any other.
##
## The rules it lives by:
##  - It keeps to its lane on the road. Behind a vehicle with somebody in it, moving or waiting for a reason, it queues.
##  - A vehicle with NOBODY in it (parked, left behind, a bike or a board) that only sticks out a little into the lane (half
##    on the pavement) it passes with a small shift sideways, out and back in smoothly, without stopping (`_dodges`). One
##    that blocks the lane, or when there is no room beside it, it steers round with CarPlanner as soon as it comes to it.
##  - The same for anything SOLID and standing still (a tree, a bollard, a bin, a bus parked half on the road): a few boxes
##    shaped like the car's body are laid along the lane ahead and asked of the physics engine (`_scan_statics`, no model of
##    any particular thing). A box that is blocked is tried again shifted sideways, the smallest shift that is free becomes a
##    dodge like the one for a parked car; when none is free and the way really is shut, it slows to a stop in front of it
##    (and the stuck rules take over) instead of driving into it.
##  - Passing on the LEFT uses the other lane: a car that does so CLAIMS the passage (`_claim`), the others stop short of the road it will use
##    and wait (`_yield_arc`), so two cars never take one gap and nobody waits for a parked car's side of the road. Only occupied vehicles count as
##    traffic. See docs/SYSTEMS.md.
##  - Before TURNING at a junction it looks along the road it turns into, and waits while something is coming.
##  - Somebody or something on foot in the way: it stops, HONKS, then drives on and does not care what happens next.
##  - A SIREN (a vehicle in the group "sirens": the ambulance on a call) coming its way makes it pull over to the free pavement
##    on its right (the road's edge where there is none) and wait, until the siren is well past (`_scan_sirens`).
##  - Off the roads (pushed there, say), it plans its way back with CarPlanner.
##  - STUCK: it backs up a few metres and plans a way round. Stuck again without having got anywhere, it gives up on that
##    stretch and takes the other way. Stuck a third time, the driver gets out (`abandoned`) and Traffic sends them on foot.

signal arrived
## The driver has given up on the car (the third time stuck).
signal abandoned

enum State { DRIVE, GIVE_WAY, HONK, BACK, PLANNED }

const BEND_LOOK: Array[float] = [4.0, 10.0, 16.0, 23.0]   ## how far ahead (m) it looks for bends
const BRAKING := 5.0             ## how hard it reckons it can slow down for them (m/s2)
const STUCK_SECONDS := 2.5       ## this long without moving MOVED metres, while it wants to: stuck
const MOVED := 2.0
const FREED := 12.0              ## this far from where it last stuck, the count starts again
const BACK_DISTANCE := 3.5
const BACK_SECONDS := 2.2
const PLAN_SPEED := 3.0
const BACK_SPEED := 2.2
const CAR_ROOM := Vector2(1.7, 2.6)     ## how near its middle (across, along) counts as in the way: a car ...
const SMALL_ROOM := Vector2(1.2, 1.2)   ## ... or anything smaller
const TURN_ANGLE := 40.0         ## a junction where the way bends more than this (degrees) is a turn
const TURN_LOOK := 11.0          ## how far before a turn it looks (m)
const GIVE_WAY_LONGEST := 8.0
const QUEUE_LONGEST := 15.0      ## a queue that does not move at all is treated as being stuck
const GO_ROUND := 14.0           ## how near an empty vehicle in the lane is when it plans its way round (m)
const GO_ROUND_SPEED := 4.5
const DODGE_LOOK := 40.0         ## how far ahead along the lane it looks for empty vehicles sticking out into it (m)
const DODGE_MARGIN := 0.4        ## room it leaves beside such a vehicle (m)
const DODGE_RAMP := 5.0          ## the stretch over which it moves out, and back in (m)
const DODGE_TRAIL := 4.0         ## it stays out this far past the vehicle (the point it aims at is ahead of the car)
const DODGE_SPEED := 6.5         ## and it slows to this while passing (m/s)
const DODGE_SCAN := 0.2          ## seconds between looks
const CLAIM_LIFE := 1.2          ## a claim on a passage lapses this long (s) after its car stops renewing it (it has passed, or stopped)
const CLAIM_REACH := 16.0        ## obstacles this close together (m) are one passage: opposite sides of the road count
const PARK_PULL_FROM := 16.0     ## it starts pulling over this far (m) from the end of its way ...
const PARK_PULL_TO := 6.0        ## ... and is over by here
const YIELD_STANDOFF := 6.0      ## it stops this far short of the road another car has claimed (m)
const YIELD_LONGEST := 6.0       ## nobody waits for a passage longer than this (s): a too polite driver must still get through
const PROBE_START := 0.5         ## the boxes begin this far ahead of the car's middle (m) ...
const PROBE_PIECE := 4.5         ## ... and are this long each (the lane is followed in pieces, so a bend is followed too)
const PROBE_PIECES := 5
const PROBE_MARGIN := 0.3        ## room each side of the car's body that a box asks for
const PROBE_STEPS: Array[float] = [0.5, 1.0, 1.6, 2.2, 2.8]   ## the sideways shifts tried, smallest first
const PROBE_HEIGHT := Vector2(0.55, 1.45)   ## the box spans these heights above the car's origin: kerbs and the ground are not in it
const HONK_PAUSE := 1.2
## The horn of each kind of vehicle (its `display_name`): a sound of that name in assets/sounds, else plain `car_honk`.
const HONKS := {
	"sedan": &"car_honk_sedan", "SUV": &"car_honk_suv", "hatchback": &"car_honk_hatch", "sports coupe": &"car_honk_coupe",
	"police SUV": &"car_honk_police", "delivery truck": &"truck", "ambulance": &"",   # (the ambulance has its siren instead)
}
const AFTER_HONK := 5.0          ## seconds it does not stop for anybody after honking
const SIGNAL_STOP := 7.5         ## the invisible stop line of a junction lies this far (m) before its middle ...
const SIGNAL_LOOK := 28.0        ## ... and it starts asking for the green this far before the line
const SIGNAL_COMMIT := 0.6       ## on a red it goes on through when it could not stop in this fraction of the distance to the line
const SIREN_RANGE := 60.0        ## a siren this near (m) that is coming its way makes the car pull over
const SIREN_PASSED := 14.0       ## it drives on once the siren is this far past it (m) ...
const SIREN_LONGEST := 40.0      ## ... or after this long (s) at the most
const SIREN_SCAN := 0.25         ## seconds between looks
const SIREN_SPOTS: Array[float] = [7.0, 12.0, 18.0, 26.0]   ## how far ahead (m) it looks for a free place on the pavement, nearest first

var car: Car = null
var path: PackedVector2Array = PackedVector2Array()     ## its lane
var centre: PackedVector2Array = PackedVector2Array()   ## the road's middle, the same way
var lane_offset: float = 1.2
var cruise_speed: float = 11.0
## The path may end somewhere the car should STOP (parking, the ambulance at the scene) or run on (into the tunnel).
var stop_at_end: bool = true
## A car that parks pulls over for the last stretch: how far to the right of its lane it ends (m, 0: it stops in the lane).
var park_shift: float = 0.0
var done: bool = false
var state: State = State.DRIVE
var times_stuck: int = 0
var holding: bool = false        ## standing still for a reason (a turn, a honk, a queue): others queue behind, not stuck

var _segment: int = 0            ## the part of the path (from point _segment to the next) the car is on
var _mark: Vector2 = Vector2.INF
var _since_moved: float = 0.0
var _stuck_at: Vector2 = Vector2.ZERO
var _state_time: float = 0.0
var _queue_time: float = 0.0
var _ignore_people: float = 0.0
var _honked: bool = false
var _back_from: Vector2 = Vector2.ZERO
var _back_steer: float = 0.0
var _plan: Array[Dictionary] = []   # {pos, gear}
var _plan_index: int = 0
var _plan_from: Vector2 = Vector2.ZERO
var _plan_speed: float = PLAN_SPEED
var _go_round_wait: float = 0.0
var _turns: Array[Dictionary] = []  # {at, into, from, passed}
var _turn: Dictionary = {}
var _off_road_wait: float = 1.0
var _arc := PackedFloat32Array()    ## how far along the path (m) each of its points lies
var _dodges: Array[Dictionary] = [] # {from, to, shift}: along the path (arc), how far to the right (metres, negative: left)
var _dodge_ids: Dictionary = {}     ## the vehicles those are for (they are left out of the queue / go-round rules)
var _dodge_wait: float = 0.0
var _static_dodge: Dictionary = {}  ## the dodge round something solid it began last look (see _scan_statics)
var _block_arc: float = INF         ## where along the path the way is shut by something solid it cannot pass (else INF)
var _room := Vector2.ZERO           ## how far it may move over (left, right) just now
var _stay_out := Vector2.ZERO       ## ... and how far for a pass that has begun, with somebody coming
var _room_known := false
var _probe_shape := BoxShape3D.new()
var _probe := PhysicsShapeQueryParameters3D.new()
static var _claims: Dictionary = {}  ## the passages in use: car instance id -> {at: Vector2, until: msec}
var _my_id: int = 0                 ## the car's instance id, the key of its claim
var _yield_arc: float = INF         ## where along the path it waits for somebody else to get through first (else INF)
var _yield_time: float = 0.0
var _yield_ignore: float = 0.0      ## after waiting too long it goes without asking, for this many seconds
var _room_free := Vector2.ZERO      ## how far it could move over with nobody coming (see _find_room)
var _signals: Array[Dictionary] = []   # {at, from, arc, passed}: the junctions with lights on the way (see JunctionSignals)
var _pull: Dictionary = {}          ## the way it has moved over for a siren: {from, to, shift} along the path (to is INF while it waits)
var _pull_time: float = 0.0
var _siren_wait: float = 0.0
var _border := RID()                ## the invisible walls round the map: made for the player, the traffic drives through them (the tunnels)


## `line` is the middle of the road; the car keeps `offset` metres to the right of it.
func setup(for_car: Car, line: PackedVector2Array, offset: float, speed: float = 11.0, stop: bool = true) -> void:
	car = for_car
	_my_id = car.get_instance_id()
	cruise_speed = speed
	stop_at_end = stop
	lane_offset = offset
	car.ai_driven = true
	var walls := car.get_tree().current_scene.get_node_or_null("TownBuilder/WorldBorder/InvisibleWalls") as CollisionObject3D
	if walls != null:
		_border = walls.get_rid()
	_dodge_wait = randf() * DODGE_SCAN   # (cars look at different moments, not all in the same frame)
	_set_route(line)


func _set_route(line: PackedVector2Array) -> void:
	centre = line
	path = RoadNet.lane(line, lane_offset)
	_segment = 0
	_arc.resize(path.size())
	var run := 0.0
	for i in path.size():
		if i > 0:
			run += path[i - 1].distance_to(path[i])
		_arc[i] = run
	_dodges.clear()
	_dodge_ids.clear()
	_static_dodge = {}
	_block_arc = INF
	_pull = {}
	_find_turns()
	_find_signals()


## The way set out on is behind the car (the ambulance going home): plan the turn round instead of swinging at it.
func turn_to_path() -> void:
	if path.size() < 2:
		return
	var nose := car.get_forward()
	var first := (path[1] - path[0]).normalized()
	if first.dot(Vector2(nose.x, nose.z)) > -0.2:
		return
	var found := CarPlanner.plan(car, path[0].move_toward(path[1], 9.0), first)
	if not found.is_empty():
		_start_plan(found)


## Faces the car along the first leg of its path (call after placing it).
func start_heading() -> void:
	for i in range(1, path.size()):
		if path[i].distance_to(path[0]) >= 8.0 or i == path.size() - 1:
			var d := path[i] - path[0]
			car.rotation.y = atan2(-d.x, -d.y)
			return


func _physics_process(delta: float) -> void:
	if car == null or not is_instance_valid(car) or done:
		return
	if car.rider != null:
		return
	if car.is_wrecked():
		car.ai_driven = false
		done = true
		return
	var here := Vector2(car.global_position.x, car.global_position.z)
	_ignore_people -= delta
	_yield_ignore -= delta
	_go_round_wait -= delta
	_state_time += delta
	holding = state == State.GIVE_WAY or state == State.HONK
	match state:
		State.DRIVE:
			_drive(here, delta)
		State.GIVE_WAY:
			_brake()
			if _state_time > GIVE_WAY_LONGEST or not _something_coming(_turn):
				_turn.passed = true
				_enter(State.DRIVE)
		State.HONK:
			_brake()
			if not _honked and (absf(car.speed) < 1.0 or _state_time > 1.0):
				_honk()
				_state_time = 0.0
			elif _honked and _state_time > HONK_PAUSE:
				_ignore_people = AFTER_HONK
				_enter(State.DRIVE)
		State.BACK:
			_back(here)
		State.PLANNED:
			_follow_plan(here)
	if done:
		return
	car.simulate(delta)
	_watch_progress(here, delta)


func _exit_tree() -> void:
	_claims.erase(_my_id)


## A siren coming this way (the group "sirens": the ambulance on a call): pull over to the free pavement on the right and wait,
## until the siren is well past, then rejoin. Only vehicles that carry a siren are looked at, a handful at most: nothing is scanned
## but the few spots (a ray each and a box) that are tried once, when the siren comes near.
func _scan_sirens(here: Vector2, arc_now: float) -> void:
	if car.is_in_group(&"sirens"):
		return   # (the siren car itself)
	var coming := false
	for node in car.get_tree().get_nodes_in_group(&"sirens"):
		var siren := node as Node3D
		if siren == null or siren == car:
			continue
		var to_me := here - Vector2(siren.global_position.x, siren.global_position.z)
		if to_me.length() > SIREN_RANGE:
			continue
		var f: Vector3 = (siren as Vehicle).get_forward()
		var heading := Vector2(f.x, f.z)
		var ahead := to_me.dot(heading)   # (positive: it is behind me, or coming at me; negative: it has gone past)
		var beside := absf(to_me.dot(Vector2(-heading.y, heading.x)))
		if ahead > -SIREN_PASSED and beside < 16.0 and (to_me.length() < 14.0 or to_me.normalized().dot(heading) > 0.35):
			coming = true
			break
	if coming:
		_pull_time += SIREN_SCAN
		if _pull.is_empty() or float(_pull.to) < INF:
			_pull_over_for_siren(arc_now)
		if _pull_time > SIREN_LONGEST:
			coming = false
	if not coming and not _pull.is_empty():
		if float(_pull.to) == INF:
			_pull.to = arc_now + 1.0   # (it rejoins: the shift fades out over the next few metres)
			_pull_time = 0.0
		elif arc_now > float(_pull.to) + DODGE_RAMP + 1.0:
			_pull = {}
	elif not coming:
		_pull_time = 0.0


## Moves over: onto the nearest free place on the pavement ahead, else to the edge of the road.
func _pull_over_for_siren(arc_now: float) -> void:
	var mine := car.get_footprint().size * 0.5
	var shift := 0.0
	var from := arc_now + 6.0
	var found := false
	var traffic := Traffic.instance
	if traffic != null:
		var exclude: Array[RID] = [car.get_rid()]
		if _border.is_valid():
			exclude.append(_border)
		for pavement in [true, false]:   # (a free pavement first, then any free ground beside the road)
			for ahead in SIREN_SPOTS:
				var at := _point_at(arc_now + ahead)
				var way := (_point_at(arc_now + ahead + 2.0) - at).normalized()
				if way == Vector2.ZERO:
					continue
				var middle := at - Vector2(-way.y, way.x) * lane_offset   # (the road's middle: the lane is to the right of it)
				var half := RoadNet.width_at(at) * 0.5
				if traffic.parking_slot_ok(middle, way, half, 1.0, exclude, pavement):
					shift = half + Traffic.PARK_INSET - lane_offset
					from = arc_now + ahead
					found = true
					break
			if found:
				break
	if not found:   # (no free pavement: the right-hand edge of the road)
		shift = maxf(RoadNet.width_at(_point_at(arc_now + 6.0)) * 0.5 - mine.x - 0.2 - lane_offset, 0.0)
	_pull = {"from": from, "to": INF, "shift": shift}


func _enter(next: State) -> void:
	state = next
	_state_time = 0.0
	_mark = Vector2.INF
	_since_moved = 0.0


func _brake() -> void:
	car.steer_input = 0.0
	car.throttle = clampf(-car.speed * 0.7, -1.0, 1.0)
	car.jump_held = absf(car.speed) > 1.0


# ------------------------------------------------------------------------------------------ driving the road
func _drive(here: Vector2, delta: float) -> void:
	var on_path := _track(here)
	var end := path[path.size() - 1]
	var remaining := here.distance_to(end)
	var on_last := _segment >= path.size() - 2
	var passed_end := on_last and on_path.distance_to(end) < 0.1 and remaining < 7.0
	var near_enough := stop_at_end and times_stuck > 0 and remaining < 14.0   # (the way to the very spot is shut)
	if near_enough or passed_end or (on_last and remaining < (2.5 + absf(park_shift) if stop_at_end else 9.0)):
		done = true
		car.throttle = -1.0 if stop_at_end else 0.0
		car.steer_input = 0.0
		arrived.emit()
		return
	_off_road_wait -= delta
	if _off_road_wait <= 0.0:
		_off_road_wait = 0.5
		if here.distance_to(on_path) > 4.0 and _is_off_road(here) and _plan_ahead(here):
			_off_road_wait = 5.0
			return

	var arc_now := _arc_of(on_path)
	_dodge_wait -= delta
	if _dodge_wait <= 0.0:
		_dodge_wait = DODGE_SCAN
		_scan_dodges(arc_now, remaining)
	_siren_wait -= delta
	if _siren_wait <= 0.0:
		_siren_wait = SIREN_SCAN
		_scan_sirens(here, arc_now)

	# aim close in a bend (a far point cuts across it and swings wide), farther on the straight
	var bending := (_ahead(on_path, 9.0) - _ahead(on_path, 4.0)).normalized()
	var look := clampf(car.speed * 0.6, 5.0, 10.0)
	if bending != Vector2.ZERO and bending.dot(Vector2(car.get_forward().x, car.get_forward().z)) < 0.9:
		look = 3.6
	var target := _shifted(on_path, look, arc_now)
	var forward := car.get_forward()
	var forward2 := Vector2(forward.x, forward.z)
	var to_target := target - here
	var side := 0.0
	var facing := 1.0
	if to_target.length() > 0.1:
		to_target = to_target.normalized()
		side = to_target.dot(Vector2(-forward2.y, forward2.x))
		facing = to_target.dot(forward2)
		if facing < 0.0:
			side = signf(side if side != 0.0 else 1.0)
	car.steer_input = clampf(side * 2.2, -1.0, 1.0)

	# how fast: slow enough for every bend within braking distance, slow when facing the wrong way, off the lane, at the end
	var wanted := cruise_speed
	for distance in BEND_LOOK:
		var coming := (_ahead(on_path, distance + 5.0) - _ahead(on_path, distance)).normalized()
		if coming == Vector2.ZERO:
			continue
		var bend := 1.0 - clampf(forward2.dot(coming), 0.0, 1.0)
		var through := cruise_speed * (1.0 - 0.7 * clampf(bend * 2.5, 0.0, 1.0))
		wanted = minf(wanted, sqrt(through * through + 2.0 * BRAKING * maxf(distance - 4.0, 0.0)))
	if facing < 0.7 or here.distance_to(on_path) > 4.0:
		wanted = minf(wanted, 4.0)
	if not _dodges.is_empty():   # (passing something close: take it slowly)
		var peak := 0.0
		for ahead in [0.0, 4.0, 8.0, 12.0]:
			peak = maxf(peak, absf(_dodge_shift(arc_now + ahead)))
		if peak > 0.25:
			wanted = minf(wanted, DODGE_SPEED)
	if stop_at_end:
		wanted = minf(wanted, maxf(2.0, remaining * 0.55))
		if park_shift != 0.0 and remaining < PARK_PULL_FROM + 4.0:
			wanted = minf(wanted, 3.5)   # (up over the kerb gently)

	wanted = minf(wanted, _signal_limit(arc_now, remaining))
	if not _pull.is_empty() and float(_pull.to) == INF:   # (a siren is coming: stop once it is over on the pavement, and wait there)
		wanted = minf(wanted, minf(4.0, maxf(0.0, (float(_pull.from) - arc_now) * 0.8)))
		if float(_pull.from) - arc_now < 1.0 and car.speed < 1.5:
			holding = true

	var line := PackedVector2Array()
	var reach := clampf(6.0 + car.speed * car.speed / 14.0, 7.0, 26.0)
	var s := 1.5
	while s <= reach:
		line.append(_shifted(on_path, s, arc_now))   # (where it WILL drive, shift and all)
		s += 1.0
	if _stop_for_people(here, line, clampf(4.0 + car.speed * car.speed / 18.0, 5.0, 18.0)):
		return
	var gap := _vehicle_gap(line, _dodge_ids)
	if gap.distance < INF:
		if not gap.occupied and gap.distance < GO_ROUND and _go_round_wait <= 0.0:
			if _oncoming(here, forward2):
				holding = true       # (let them by first)
				wanted = 0.0
			elif _go_round(on_path, gap.distance):
				return
			else:
				_go_round_wait = 3.0   # (no way past from here: it stops, and the stuck rules take over)
		wanted = minf(wanted, maxf(0.0, (gap.distance - 3.5) * 0.9))
		if wanted < 0.5 and gap.moving:
			_queue_time += delta
			holding = _queue_time < QUEUE_LONGEST
	if not holding:
		_queue_time = 0.0   # (a queue's patience runs out: see QUEUE_LONGEST)

	if _yield_arc < INF:   # (the gap is being used, or somebody is coming through it: stop short of it and let them by)
		var room := maxf(0.0, (_yield_arc - arc_now - 5.0) * 0.9)
		if here.distance_to(on_path) > 0.5 and _yield_arc - arc_now > 2.5:
			room = maxf(room, 2.5)   # (it waits in its own lane: a car that is still out of it creeps back in first, not across the road)
		wanted = minf(wanted, room)
		if _yield_arc - arc_now < 10.0 and car.speed < 3.0 and here.distance_to(on_path) <= 0.5:
			holding = true      # (waiting for a reason: the cars behind queue, they are not stuck)
			_yield_time += delta
			if _yield_time > YIELD_LONGEST:
				_yield_time = 0.0
				_yield_ignore = 5.0   # (it goes on its own now)
	else:
		_yield_time = 0.0
	if _block_arc < INF:   # (something solid shuts the lane and there is no way beside it: stop in front of it, and plan round it)
		wanted = minf(wanted, maxf(0.0, (_block_arc - arc_now - 4.5) * 0.9))
		if _block_arc - arc_now < GO_ROUND and _go_round_wait <= 0.0:
			if _oncoming(here, forward2):
				holding = true
				wanted = 0.0
			elif _go_round(on_path, _block_arc - arc_now, [9.0, 15.0, 22.0, 30.0]):
				return
			else:
				_go_round_wait = 3.0
	var turn := _turn_ahead(here, forward2)
	if not turn.is_empty() and _something_coming(turn):
		_turn = turn
		_enter(State.GIVE_WAY)
		return

	car.throttle = clampf((wanted - car.speed) * 0.7, -1.0, 1.0)
	if wanted < 0.5 and absf(car.speed) < 0.6:
		car.throttle = clampf(-car.speed * 0.7, -1.0, 1.0)   # (stand still, do not creep backwards)
	car.jump_held = wanted < 1.0 and car.speed > 8.0


## The nearest point of the path from the part the car was on onward (it never goes back), remembering which part that is.
func _track(here: Vector2) -> Vector2:
	var best := INF
	var best_at := path[_segment]
	var best_segment := _segment
	var walked := 0.0
	for i in range(_segment, path.size() - 1):
		var at := Geometry2D.get_closest_point_to_segment(here, path[i], path[i + 1])
		var distance := here.distance_to(at)
		if distance <= best + 0.01:
			best = distance
			best_at = at
			best_segment = i
		if i > _segment:
			walked += path[i].distance_to(path[i + 1])
			if walked > 14.0:
				break
	_segment = best_segment
	return best_at


## The point `distance` metres further along the path than `from` (which lies on the current part).
func _ahead(from: Vector2, distance: float) -> Vector2:
	var at := from
	for i in range(_segment + 1, path.size()):
		var step := at.distance_to(path[i])
		if step >= distance:
			return at.move_toward(path[i], distance)
		distance -= step
		at = path[i]
	return at


func _is_off_road(here: Vector2) -> bool:
	var road := RoadNet.nearest_on_road(here)
	return float(road.distance) > float(road.width) * 0.5 + 1.5


# ------------------------------------------------------------------------------------------ what is in the way
## Somebody or something on foot within `reach` along `line`: brake, and honk.
func _stop_for_people(here: Vector2, line: PackedVector2Array, reach: float) -> bool:
	if _ignore_people > 0.0:
		return false
	var found := false
	for node in _on_foot():
		var flat := Vector2(node.global_position.x, node.global_position.z)
		if flat.distance_to(here) > reach + 1.5:
			continue
		for point in line:
			if point.distance_to(here) <= reach and flat.distance_to(point) < 1.5:
				found = true
				break
		if found:
			break
	if not found:
		return false
	_honked = false
	_enter(State.HONK)
	holding = true
	_brake()
	return true


## People and animals out and about, and the player when not in a vehicle.
func _on_foot() -> Array[Node3D]:
	var out: Array[Node3D] = []
	var tree := car.get_tree()
	for group in [&"named", &"animals"]:
		for node in tree.get_nodes_in_group(group):
			var thing := node as Node3D
			if thing != null and thing.is_visible_in_tree():
				out.append(thing)
	var player := tree.get_first_node_in_group("players") as Node3D
	if player != null:
		var riding := false
		for node in tree.get_nodes_in_group("vehicles"):
			riding = riding or (node as Vehicle).rider == player
		if not riding:
			out.append(player)
	return out


func _honk() -> void:
	_honked = true
	var sound: StringName = HONKS.get(car.display_name, &"car_honk")
	if sound != &"" and Cues.fetch(sound) == null:   # (no file for this kind of vehicle: the plain one)
		sound = &"car_honk"
	if sound != &"":
		Cues.at(car, sound, 2.0)
	for node in car.get_tree().get_nodes_in_group("named"):
		if node.has_method(&"hear_honk"):
			node.hear_honk(car)


## How far along the path (m) the car is, given the nearest point of it.
func _arc_of(on_path: Vector2) -> float:
	return _arc[_segment] + path[_segment].distance_to(on_path)


## A point of the path (`arc` metres along it, `lateral` to the right of it): its place along the path and its sideways
## distance. Looks only a little behind the car and not far ahead of it.
func _project(p: Vector2) -> Vector2:
	var best := INF
	var out := Vector2.ZERO
	for i in range(maxi(_segment - 1, 0), path.size() - 1):
		if _arc[i] > _arc[_segment] + DODGE_LOOK + 14.0:
			break
		var way := path[i + 1] - path[i]
		var length := way.length()
		if length < 0.001:
			continue
		var t := clampf((p - path[i]).dot(way) / (length * length), 0.0, 1.0)
		var on := path[i] + way * t
		var away := p.distance_to(on)
		if away < best:
			best = away
			out = Vector2(_arc[i] + t * length, (p - on).dot(Vector2(-way.y, way.x) / length))
	return out


## Looks along the lane for EMPTY vehicles that stick out into it and works out, for each, how far to the side the car
## must move to clear it, over what stretch: `_dodges`. Cheap (a handful of corners), done a few times a second. Left out
## are those that leave the lane free, those that block more than there is room for (the planner's job), and anything the
## wrong way round (two that want opposite sides at once: it does not guess).
func _scan_dodges(arc_now: float, remaining: float) -> void:
	var before := _dodge_ids.duplicate()   # (vehicle id -> where along the path its dodge began)
	_dodges.clear()
	_dodge_ids.clear()
	_room_known = false
	_yield_arc = INF
	_claims.erase(car.get_instance_id())   # (renewed below while it is still passing something on the left)
	var mine := car.get_footprint().size * 0.5   # (across, along)
	var need := mine.x + DODGE_MARGIN
	var here := car.global_position
	var skip: Array[RID] = [car.get_rid()]   # (vehicles are not "solid" to the probe: they have rules of their own)
	for node in car.get_tree().get_nodes_in_group("vehicles"):
		var other := node as Vehicle
		if other == null or other == car:
			continue
		var away := other.global_position.distance_to(here)
		if away < 45.0:
			skip.append(other.get_rid())
		if away > DODGE_LOOK + 6.0:
			continue
		if other.is_occupied() and not (car.is_in_group(&"sirens") and absf(other.speed) < 2.0):   # (a siren goes round the cars that have pulled over)
			continue
		var box := other.get_footprint()
		if box.size == Vector2.ZERO:
			continue
		var from := INF
		var to := -INF
		var left := INF     # its left edge, seen from the lane (negative: left of the lane's line)
		var right := -INF
		for corner in [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]:
			var world := other.global_transform * Vector3(corner.x, 0.0, corner.y)
			var at := _project(Vector2(world.x, world.z))
			from = minf(from, at.x)
			to = maxf(to, at.x)
			left = minf(left, at.y)
			right = maxf(right, at.y)
		if to + mine.y + DODGE_TRAIL + DODGE_RAMP < arc_now or from - mine.y > arc_now + DODGE_LOOK:
			continue   # (behind us and long left, or too far on)
		if left >= need or right <= -need:
			continue   # (it leaves the lane free)
		_find_room(mine)
		var shift_left := left - need     # negative
		var shift_right := right + need
		var shift := 0.0
		var allowed := _room
		if before.has(other.get_instance_id()) and arc_now >= float(before[other.get_instance_id()]) - 1.0 and _stay_out != Vector2.ZERO:
			allowed = _stay_out   # (already on its way past)
		var can_left := -shift_left <= allowed.x
		var can_right := shift_right <= allowed.y
		var middle := Vector2(other.global_position.x, other.global_position.z)
		var own_room := maxf(lane_offset - mine.x - 0.1, 0.0)   # (what fits without using the other lane)
		var wait_at := INF
		if -shift_left > own_room and -shift_left <= _room_free.x and _yield_ignore <= 0.0:   # (it needs the other lane, and that fits)
			var taken := _claimed_by_other(middle)
			if not taken.is_empty():
				can_left = false   # (somebody has already committed to this gap: they go first, and it stops clear of their way)
				wait_at = _stop_for(taken, arc_now)
			elif not can_left:
				wait_at = from - mine.y - 0.3   # (it would fit if nobody were coming: it waits for them to pass)
		if can_left and (not can_right or -shift_left <= shift_right):
			shift = shift_left
			if -shift_left > own_room:
				_claim(middle, from - mine.y - 0.3, to + mine.y + 0.3 + DODGE_TRAIL)
		elif can_right:
			shift = shift_right
		else:
			if wait_at < INF:
				_yield_arc = minf(_yield_arc, wait_at)
				_dodge_ids[other.get_instance_id()] = from - mine.y - 0.3   # (it is waiting for a reason: not a stopped leader)
			continue   # (no room beside it: the stop / go-round rules take over)
		_dodges.append({"from": from - mine.y - 0.3, "to": to + mine.y + 0.3 + DODGE_TRAIL, "shift": shift})
		_dodge_ids[other.get_instance_id()] = from - mine.y - 0.3
	_scan_statics(arc_now, mine, remaining, skip)
	for i in _dodges.size():
		for j in range(i + 1, _dodges.size()):
			var a := _dodges[i]
			var b := _dodges[j]
			if signf(a.shift) != signf(b.shift) and a.from - DODGE_RAMP < b.to + DODGE_RAMP and b.from - DODGE_RAMP < a.to + DODGE_RAMP:
				_dodges.clear()
				_dodge_ids.clear()
				return


## Passing something on the left uses the lane of whoever comes the other way. A car that does so writes a claim (where, and until
## when) that the others read: the first to commit goes and the rest hold short of the obstacle, even when it is on their side of
## the road or they are not the ones moving. A claim lapses when its car stops renewing it (it has passed, or stopped), and
## nobody waits more than YIELD_LONGEST. Nothing here scans: it is a lookup in a dictionary of a few entries.
func _claim(at: Vector2, from_arc: float, to_arc: float) -> void:
	_claims[_my_id] = {"at": at, "a": _point_at(from_arc - DODGE_RAMP), "b": _point_at(to_arc + DODGE_RAMP), "until": Time.get_ticks_msec() + int(CLAIM_LIFE * 1000.0)}


## The claim of somebody else on a passage near `at` ({} when there is none).
func _claimed_by_other(at: Vector2) -> Dictionary:
	var now := Time.get_ticks_msec()
	var lapsed: Array = []
	var taken := {}
	for id in _claims:
		var claim: Dictionary = _claims[id]
		if claim.until < now or not is_instance_id_valid(id):
			lapsed.append(id)
		elif id != _my_id and (claim.at as Vector2).distance_to(at) < CLAIM_REACH:
			taken = claim
	for id in lapsed:
		_claims.erase(id)
	return taken


## Where along this car's path it must stop to leave `claim`'s stretch of road free: short of the end of it that it meets first.
## (The stretch is longer than the obstacle: it includes the way back into the claimant's own lane. Standing at the obstacle would
## block the very lane the claimant is about to use.)
func _stop_for(claim: Dictionary, arc_now: float) -> float:
	var first := minf(_project(claim.a).x, _project(claim.b).x)
	return maxf(first - YIELD_STANDOFF, arc_now + 3.0)


## How far the car may move over to either side just now (worked out once per look, and only when something is in the way).
func _find_room(mine: Vector2) -> void:
	if _room_known:
		return
	_room_known = true
	var here := Vector2(car.global_position.x, car.global_position.z)
	var nose := car.get_forward()
	var half_road := float(RoadNet.nearest_on_road(here).width) * 0.5
	var to_left := minf(lane_offset + mine.x * 0.9, lane_offset + half_road - mine.x - 0.2)   # (over the middle line)
	_room = Vector2(maxf(to_left, 0.0), maxf(half_road - lane_offset - mine.x - 0.15, 0.0))
	_room_free = _room
	_stay_out = Vector2.ZERO
	if _yield_ignore > 0.0:
		return   # (it has waited long enough: it goes as if nobody was coming)
	if _oncoming(here, Vector2(nose.x, nose.z)):
		# (not with somebody coming: one already passing goes on, it cannot pull back in beside the obstacle)
		_stay_out = _room
		_room.x = maxf(lane_offset - mine.x - 0.1, 0.0)


## Anything solid in the way (a tree, a bollard, a bus half on the road, a wall at a bend), found with the physics engine and
## no knowledge of what it is: boxes the size of the car are laid along the lane ahead, a piece at a time, and each is asked
## "is anything in here?" (a handful of queries, a few times a second, only while driving). Blocked: the same boxes are tried
## shifted to one side then the other, smallest shift first, and the first that is free becomes a dodge. None free: if the
## car's body itself (no margin) would hit it, `_block_arc` makes the car slow to a stop in front of it.
func _scan_statics(arc_now: float, mine: Vector2, remaining: float, skip: Array[RID]) -> void:
	var before := _static_dodge
	_static_dodge = {}
	_block_arc = INF
	var pieces := mini(PROBE_PIECES, int((remaining - 3.0) / PROBE_PIECE))   # (not into its own parking place)
	if pieces <= 0:
		return
	_probe.shape = _probe_shape
	_probe.collision_mask = 1
	if _border.is_valid():
		skip.append(_border)   # (the south road lane lies partly outside the map's wall: it is not an obstacle to a car)
	_probe.exclude = skip
	var blocked: Array[int] = []
	for i in pieces:
		if _probe_hits(arc_now, i, 0.0, mine, PROBE_MARGIN):
			blocked.append(i)
	if blocked.is_empty():
		return
	_find_room(mine)
	var first: int = blocked[0]
	var last: int = blocked[blocked.size() - 1]
	var allowed := _room
	if not before.is_empty() and arc_now >= float(before.from) - 1.0 and _stay_out != Vector2.ZERO:
		allowed = _stay_out   # (already on its way past)
	var pick := 0.0
	var found := false
	var wait_at := INF
	var own_room := maxf(lane_offset - mine.x - 0.1, 0.0)
	var gap_at := _point_at(arc_now + PROBE_START + first * PROBE_PIECE)
	var taken := _claimed_by_other(gap_at) if _yield_ignore <= 0.0 else {}
	for step in PROBE_STEPS:
		for side in [1.0, -1.0]:
			var shift: float = step * side
			if shift < 0.0 and -shift > own_room and _yield_ignore <= 0.0 and -shift <= _room_free.x:   # (it needs the other lane for this one)
				if not taken.is_empty():
					wait_at = minf(wait_at, _stop_for(taken, arc_now))
					continue
				if -shift > allowed.x:
					wait_at = minf(wait_at, arc_now + PROBE_START + first * PROBE_PIECE)
					continue
			if (shift > 0.0 and shift > allowed.y) or (shift < 0.0 and -shift > allowed.x):
				continue
			var clear := true
			for i in range(maxi(first - 1, 0), mini(last + 2, pieces)):
				if _probe_hits(arc_now, i, shift, mine, PROBE_MARGIN):
					clear = false
					break
			if clear:
				pick = shift
				found = true
				break
		if found:
			break
	if found:
		_static_dodge = {"from": arc_now + PROBE_START + first * PROBE_PIECE, "to": arc_now + PROBE_START + (last + 1) * PROBE_PIECE + DODGE_TRAIL, "shift": pick}
		_dodges.append(_static_dodge)
		if pick < 0.0 and -pick > own_room:
			_claim(gap_at, float(_static_dodge.from), float(_static_dodge.to))
		return
	if wait_at < INF:   # (the only way past is through the other lane and somebody is using it: wait, do not plan a way round)
		_yield_arc = minf(_yield_arc, wait_at)
		return
	for i in blocked:   # (no way beside it: is it really in the car's own way?)
		if _probe_hits(arc_now, i, 0.0, mine, 0.05):
			_block_arc = arc_now + PROBE_START + i * PROBE_PIECE
			return


## Is something solid in piece `index` of the lane ahead, moved `shift` to the right (negative: left), with `margin` to spare each side?
func _probe_hits(arc_now: float, index: int, shift: float, mine: Vector2, margin: float) -> bool:
	var a := arc_now + PROBE_START + index * PROBE_PIECE
	var way := _point_at(a + PROBE_PIECE) - _point_at(a)
	if way.length() < 1.0:
		return false
	var along := way.normalized()
	var middle := _point_at(a + PROBE_PIECE * 0.5) + Vector2(-along.y, along.x) * shift
	_probe_shape.size = Vector3((mine.x + margin) * 2.0, PROBE_HEIGHT.y - PROBE_HEIGHT.x, PROBE_PIECE + mine.y * 1.6)
	_probe.transform = Transform3D(Basis(Vector3.UP, atan2(-along.x, -along.y)), Vector3(middle.x, car.global_position.y + (PROBE_HEIGHT.x + PROBE_HEIGHT.y) * 0.5, middle.y))
	for hit in car.get_world_3d().direct_space_state.intersect_shape(_probe, 4):
		if not (hit.collider is RigidBody3D):   # (loose debris is driven through)
			return true
	return false


## The point `arc` metres along the path (from its start).
func _point_at(arc: float) -> Vector2:
	var i := _segment
	while i < path.size() - 2 and _arc[i + 1] < arc:
		i += 1
	var span := _arc[i + 1] - _arc[i]
	return path[i].lerp(path[i + 1], 0.0 if span < 0.001 else clampf((arc - _arc[i]) / span, 0.0, 1.0))


## How far to the right of the lane (negative: left) the car should be `arc` metres along the path.
func _dodge_shift(arc: float) -> float:
	var out := 0.0
	for d in _dodges:
		if arc < d.from - DODGE_RAMP or arc > d.to + DODGE_RAMP:
			continue
		var k := 1.0
		if arc < d.from:
			k = smoothstep(d.from - DODGE_RAMP, d.from, arc)
		elif arc > d.to:
			k = 1.0 - smoothstep(d.to, d.to + DODGE_RAMP, arc)
		if absf(d.shift * k) > absf(out):
			out = d.shift * k
	if park_shift != 0.0 and not _arc.is_empty():
		var end := _arc[_arc.size() - 1]
		var pull := park_shift * smoothstep(end - PARK_PULL_FROM, end - PARK_PULL_TO, arc)
		if absf(pull) > absf(out):
			out = pull
	if not _pull.is_empty() and arc >= float(_pull.from) - DODGE_RAMP and arc <= float(_pull.to) + DODGE_RAMP:   # (over for a siren: it wins)
		var k := smoothstep(float(_pull.from) - DODGE_RAMP, float(_pull.from), arc)
		if arc > float(_pull.to):
			k = 1.0 - smoothstep(float(_pull.to), float(_pull.to) + DODGE_RAMP, arc)
		out = float(_pull.shift) * k
	return out


## The point of the lane `distance` metres ahead, moved sideways as the dodges ask.
func _shifted(on_path: Vector2, distance: float, arc_now: float) -> Vector2:
	var at := _ahead(on_path, distance)
	if _dodges.is_empty() and park_shift == 0.0 and _pull.is_empty():
		return at
	var shift := _dodge_shift(arc_now + distance)
	if shift == 0.0:
		return at
	var way := _ahead(on_path, distance + 1.0) - at
	if way.length() < 0.01:
		way = at - _ahead(on_path, maxf(distance - 1.0, 0.0))
	if way.length() < 0.01:
		return at
	way = way.normalized()
	return at + Vector2(-way.y, way.x) * shift


## A way past the empty vehicle `distance` metres along the lane, back into the lane beyond it.
func _go_round(on_path: Vector2, distance: float, reaches: Array[float] = [9.0, 15.0]) -> bool:
	for past in reaches:
		var goal := _ahead(on_path, distance + past)
		var heading := (_ahead(on_path, distance + past + 2.0) - goal).normalized()
		var found := CarPlanner.plan(car, goal, heading, true)
		if not found.is_empty():
			_start_plan(found, GO_ROUND_SPEED)
			return true
	return false


## Somebody driving towards us close enough that pulling out now would meet them.
func _oncoming(here: Vector2, forward: Vector2) -> bool:
	for node in car.get_tree().get_nodes_in_group("vehicles"):
		var other := node as Vehicle
		if other == null or other == car or not other.is_occupied() or absf(other.speed) < 1.0:
			continue
		var rel := Vector2(other.global_position.x, other.global_position.z) - here
		if rel.length() > 25.0 or rel.dot(forward) < 0.0:
			continue
		var theirs := other.get_node_or_null("CarDriver") as CarDriver
		if theirs != null and theirs._yield_arc < INF:
			continue   # (it is waiting for a gap itself: it will let us through, not come at us)
		var nose := other.get_forward()
		if (Vector2(nose.x, nose.z) * signf(other.speed)).dot(-rel.normalized()) > 0.7:
			return true
	return false


## How far along `line` the first other vehicle is, whether somebody is in it, and whether they are on the move (or waiting
## for a reason themselves).
func _vehicle_gap(line: PackedVector2Array, skip: Dictionary = {}) -> Dictionary:
	var here := car.global_position
	var near: Array[Vehicle] = []
	for node in car.get_tree().get_nodes_in_group("vehicles"):
		var other := node as Vehicle
		if other != null and other != car and other.global_position.distance_to(here) < 32.0 and not skip.has(other.get_instance_id()):
			near.append(other)
	var along := 0.0
	var last := Vector2(here.x, here.z)
	for point in line:
		along += last.distance_to(point)
		last = point
		for other in near:
			var local := other.global_transform.affine_inverse() * Vector3(point.x, other.global_position.y, point.y)
			# (its size, widened by half of ours: a bike or a board takes far less room than a car)
			var size: Vector2 = CAR_ROOM if other is Car else SMALL_ROOM
			if absf(local.x) < size.x and absf(local.z) < size.y:
				var driver := other.get_node_or_null("CarDriver") as CarDriver
				var taken := other.is_occupied()
				var moving := taken and (absf(other.speed) > 0.6 or (driver != null and driver.holding))
				return {"distance": along, "occupied": taken, "moving": moving}
	return {"distance": INF, "occupied": false, "moving": false}


# ------------------------------------------------------------------------------------------ turns
func _find_turns() -> void:
	_turns.clear()
	for i in range(1, centre.size() - 1):
		var at := centre[i]
		if not RoadNet.is_junction(at):
			continue
		var before := _walk_centre(i, -6.0)
		var after := _walk_centre(i, 6.0)
		var came := (at - before).normalized()
		var goes := (after - at).normalized()
		if came == Vector2.ZERO or goes == Vector2.ZERO or absf(rad_to_deg(came.angle_to(goes))) < TURN_ANGLE:
			continue
		if not _turns.is_empty() and (_turns[_turns.size() - 1].at as Vector2).distance_to(at) < 8.0:
			continue
		_turns.append({"at": at, "into": goes, "from": came, "passed": false})


## The junctions with lights along the way: where, which street the car comes in by, and how far along the lane they lie.
func _find_signals() -> void:
	_signals.clear()
	for i in range(1, centre.size() - 1):
		var at := centre[i]
		if not RoadNet.is_junction(at) or RoadNet.signal_arms(at).is_empty():
			continue
		var from := (centre[i - 1] - at).normalized()
		if from == Vector2.ZERO:
			continue
		var arc := 0.0
		var best := INF
		for j in path.size():
			var d := path[j].distance_to(at)
			if d < best:
				best = d
				arc = _arc[j]
		_signals.append({"at": at, "from": from, "arc": arc, "passed": false})


## The speed the lights allow: no limit (INF) when the way is free, else slow enough to stop at the line of the next junction that is
## red. A car that could no longer stop in time goes on through (it is already in the junction when the others start).
func _signal_limit(arc_now: float, remaining: float) -> float:
	if _signals.is_empty() or car.is_in_group(&"sirens"):
		return INF
	var now := float(Engine.get_physics_frames()) / 60.0
	for s in _signals:
		if s.passed:
			continue
		var to_line: float = float(s.arc) - SIGNAL_STOP - arc_now
		if to_line < -1.5:
			s.passed = true   # (over the line: it is in the junction)
			continue
		if to_line > SIGNAL_LOOK:
			return INF   # (the later ones are further still)
		if stop_at_end and float(s.arc) > _arc[_arc.size() - 1] - 6.0:
			s.passed = true   # (its own place is at the junction)
			continue
		if JunctionSignals.may_go(s.at, s.from, now):
			return INF
		var braking := car.speed * car.speed / (2.0 * BRAKING)
		if car.speed > 3.0 and to_line < braking * SIGNAL_COMMIT:
			return INF   # (too late to stop)
		if to_line < 1.0 and car.speed < 1.0:
			holding = true   # (waiting at the line for a reason: the cars behind queue, nobody is stuck)
		return maxf(0.0, to_line * 0.8)
	return INF


## The point `distance` metres along the centre line from its point `index` (negative: backwards).
func _walk_centre(index: int, distance: float) -> Vector2:
	var step := 1 if distance > 0.0 else -1
	var left := absf(distance)
	var at := centre[index]
	var i := index + step
	while i >= 0 and i < centre.size():
		var length := at.distance_to(centre[i])
		if length >= left:
			return at.move_toward(centre[i], left)
		left -= length
		at = centre[i]
		i += step
	return at


## The turn it is coming up to and has not looked at to the end yet, or nothing.
func _turn_ahead(here: Vector2, forward: Vector2) -> Dictionary:
	for turn in _turns:
		if turn.passed:
			continue
		var to: Vector2 = (turn.at as Vector2) - here
		var distance := to.length()
		if distance > TURN_LOOK:
			continue
		if distance < 4.0 or forward.dot(to) < 0.0:
			turn.passed = true   # (already in it: finish the turn)
			continue
		return turn
	return {}


## A moving vehicle on the road being turned into, on its way to the junction.
func _something_coming(turn: Dictionary) -> bool:
	var at: Vector2 = turn.at
	var into: Vector2 = turn.into
	var from: Vector2 = turn.from
	for node in car.get_tree().get_nodes_in_group("vehicles"):
		var other := node as Vehicle
		if other == null or other == car or absf(other.speed) < 1.0:
			continue
		var rel := Vector2(other.global_position.x, other.global_position.z) - at
		if absf(rel.dot(into)) > 18.0 or absf(rel.dot(into.orthogonal())) > 5.0:
			continue
		var nose := other.get_forward()
		var moving := Vector2(nose.x, nose.z) * signf(other.speed)
		if moving.dot(from) > 0.8:
			continue   # (the one behind us)
		if moving.dot(-rel) > 0.0:
			return true
	return false


# ------------------------------------------------------------------------------------------ stuck
func _watch_progress(here: Vector2, delta: float) -> void:
	if times_stuck > 0 and here.distance_to(_stuck_at) > FREED:
		times_stuck = 0
	if holding or (state != State.DRIVE and state != State.PLANNED):
		_mark = Vector2.INF
		_since_moved = 0.0
		return
	if _mark == Vector2.INF or here.distance_to(_mark) > MOVED:
		_mark = here
		_since_moved = 0.0
		return
	_since_moved += delta
	if _since_moved > STUCK_SECONDS:
		_get_stuck(here)


func _get_stuck(here: Vector2) -> void:
	times_stuck += 1
	_stuck_at = here
	if times_stuck >= 3:
		done = true
		car.ai_driven = false
		car.throttle = 0.0
		car.jump_held = false
		abandoned.emit()
		return
	_back_from = here
	_back_steer = 0.0
	_enter(State.BACK)


func _back(here: Vector2) -> void:
	if here.distance_to(_back_from) > BACK_DISTANCE or _state_time > BACK_SECONDS:
		if times_stuck >= 2 and _take_the_other_way(here):
			return
		if not _plan_ahead(here):
			_enter(State.DRIVE)
		return
	car.steer_input = _back_steer
	car.throttle = clampf((-BACK_SPEED - car.speed) * 0.7, -1.0, 1.0)
	car.jump_held = false


## Plans a way back to its lane, a little further on, around whatever is there. False when there is none.
func _plan_ahead(here: Vector2) -> bool:
	var on_path := _track(here)
	for distance in [11.0, 15.0, 20.0, 8.0]:
		var goal := _ahead(on_path, distance)
		var heading := (_ahead(on_path, distance + 2.0) - goal).normalized()
		var found := CarPlanner.plan(car, goal, heading)
		if not found.is_empty():
			_start_plan(found)
			return true
	return false


## The blocked stretch is left out: turn round and take the other way to the same place.
func _take_the_other_way(here: Vector2) -> bool:
	var forward := car.get_forward()
	var line := RoadNet.route_back(here, Vector2(forward.x, forward.z), centre[centre.size() - 1])
	if line.size() < 2:
		return false
	_set_route(line)
	var on_path := path[0].move_toward(path[1], 9.0)
	var found := CarPlanner.plan(car, on_path, (path[1] - path[0]).normalized())
	if found.is_empty():
		_enter(State.DRIVE)
	else:
		_start_plan(found)
	return true


func _start_plan(found: Array[Dictionary], speed: float = PLAN_SPEED) -> void:
	_plan = found
	_plan_speed = speed
	_plan_index = 0
	_plan_from = Vector2(car.global_position.x, car.global_position.z)
	_enter(State.PLANNED)


func _follow_plan(here: Vector2) -> void:
	var forward := car.get_forward()
	var forward2 := Vector2(forward.x, forward.z)
	# the points reached (or gone past) are ticked off, within the same gear
	while _plan_index < _plan.size():
		var point: Dictionary = _plan[_plan_index]
		var to: Vector2 = (point.pos as Vector2) - here
		var before: Vector2 = _plan[_plan_index - 1].pos if _plan_index > 0 else _plan_from
		var along: Vector2 = (point.pos as Vector2) - before
		if to.length() < 1.2 or (to.length() < 3.5 and to.dot(along) < 0.0):
			_plan_index += 1
		else:
			break
	if _plan_index >= _plan.size() or _state_time > 25.0:
		_enter(State.DRIVE)
		return
	var gear: float = _plan[_plan_index].gear
	var aim := _plan_index
	while aim < _plan.size() - 1 and _plan[aim + 1].gear == gear and here.distance_to(_plan[aim].pos) < 2.8:
		aim += 1
	var to_aim: Vector2 = (_plan[aim].pos as Vector2) - here
	car.steer_input = clampf(to_aim.normalized().dot(Vector2(-forward2.y, forward2.x)) * 2.5, -1.0, 1.0)
	var line := PackedVector2Array()
	for i in range(_plan_index, mini(_plan_index + 4, _plan.size())):
		line.append(_plan[i].pos)
	if gear > 0.0 and _stop_for_people(here, line, 6.0):
		return
	var wanted := gear * _plan_speed
	car.throttle = clampf((wanted - car.speed) * 0.7, -1.0, 1.0)
	car.jump_held = false
