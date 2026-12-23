class_name CarDriver
extends Node
## Drives a Car by itself along the roads: the town's traffic, the ambulance. It presses the same controls a player would
## (throttle, steering, then Car.simulate), so the car behaves, crashes, dents and burns like any other.
##
## The rules it lives by:
##  - It keeps to its lane on the road. Behind a vehicle with somebody in it, moving or waiting for a reason, it queues.
##  - A vehicle with NOBODY in it (parked, left behind, a bike or a board) it steers round as soon as it comes to it.
##  - Before TURNING at a junction it looks along the road it turns into, and waits while something is coming.
##  - Somebody or something on foot in the way: it stops, HONKS, then drives on and does not care what happens next.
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
const HONK_PAUSE := 1.2
const AFTER_HONK := 5.0          ## seconds it does not stop for anybody after honking

var car: Car = null
var path: PackedVector2Array = PackedVector2Array()     ## its lane
var centre: PackedVector2Array = PackedVector2Array()   ## the road's middle, the same way
var lane_offset: float = 1.2
var cruise_speed: float = 11.0
## The path may end somewhere the car should STOP (parking, the ambulance at the scene) or run on (into the tunnel).
var stop_at_end: bool = true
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


## `line` is the middle of the road; the car keeps `offset` metres to the right of it.
func setup(for_car: Car, line: PackedVector2Array, offset: float, speed: float = 11.0, stop: bool = true) -> void:
	car = for_car
	cruise_speed = speed
	stop_at_end = stop
	lane_offset = offset
	car.ai_driven = true
	_set_route(line)


func _set_route(line: PackedVector2Array) -> void:
	centre = line
	path = RoadNet.lane(line, lane_offset)
	_segment = 0
	_find_turns()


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
	if near_enough or passed_end or (on_last and remaining < (2.5 if stop_at_end else 9.0)):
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

	# aim close in a bend (a far point cuts across it and swings wide), farther on the straight
	var bending := (_ahead(on_path, 9.0) - _ahead(on_path, 4.0)).normalized()
	var look := clampf(car.speed * 0.6, 5.0, 10.0)
	if bending != Vector2.ZERO and bending.dot(Vector2(car.get_forward().x, car.get_forward().z)) < 0.9:
		look = 3.6
	var target := _ahead(on_path, look)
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
	if stop_at_end:
		wanted = minf(wanted, maxf(2.0, remaining * 0.55))

	var line := PackedVector2Array()
	var reach := clampf(6.0 + car.speed * car.speed / 14.0, 7.0, 26.0)
	var s := 1.5
	while s <= reach:
		line.append(_ahead(on_path, s))
		s += 1.0
	if _stop_for_people(here, line, clampf(4.0 + car.speed * car.speed / 18.0, 5.0, 18.0)):
		return
	var gap := _vehicle_gap(line)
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
	Cues.at(car, &"car_honk", 2.0)
	for node in car.get_tree().get_nodes_in_group("named"):
		if node.has_method(&"hear_honk"):
			node.hear_honk(car)


## A way past the empty vehicle `distance` metres along the lane, back into the lane beyond it.
func _go_round(on_path: Vector2, distance: float) -> bool:
	for past in [9.0, 15.0]:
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
		var nose := other.get_forward()
		if (Vector2(nose.x, nose.z) * signf(other.speed)).dot(-rel.normalized()) > 0.7:
			return true
	return false


## How far along `line` the first other vehicle is, whether somebody is in it, and whether they are on the move (or waiting
## for a reason themselves).
func _vehicle_gap(line: PackedVector2Array) -> Dictionary:
	var here := car.global_position
	var near: Array[Vehicle] = []
	for node in car.get_tree().get_nodes_in_group("vehicles"):
		var other := node as Vehicle
		if other != null and other != car and other.global_position.distance_to(here) < 32.0:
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
