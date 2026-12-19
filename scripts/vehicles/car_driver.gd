class_name CarDriver
extends Node
## Drives a Car by itself along a path of (x, z) points: the town's traffic, the ambulance. It presses the same controls a player
## would (throttle, steering, then Car.simulate), so the car behaves, crashes, dents and burns like any other.
##
## When something is in the way it picks a reaction at random: brake and wait (most often), swerve round it with a reflex,
## or - rarely - carry on as if nothing was there.

signal arrived

enum Reaction { NONE, BRAKE, SWERVE, IGNORE }

var car: Car = null
var path: PackedVector2Array = PackedVector2Array()
var cruise_speed: float = 11.0
## The path may end somewhere the car should STOP (parking, the ambulance at the scene) or run on (into the tunnel).
var stop_at_end: bool = true
## An emergency vehicle never waits politely: it swerves round or pushes on.
var emergency: bool = false
var done: bool = false
var waited: float = 0.0         ## seconds spent standing (to give up when stuck)

var _index: int = 0
var _reaction: Reaction = Reaction.NONE
var _reaction_time: float = 0.0
var _clear_time: float = 0.0
var _swerve_side: float = 1.0
var _look_wait: float = 0.0
var _blocked: bool = false
var blocker: String = ""   ## what was in the way last time (for debugging)


func setup(for_car: Car, line: PackedVector2Array, speed: float = 11.0, stop: bool = true) -> void:
	car = for_car
	path = line
	cruise_speed = speed
	stop_at_end = stop
	car.ai_driven = true
	_index = 0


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
	_follow(delta)


func _follow(delta: float) -> void:
	var here := Vector2(car.global_position.x, car.global_position.z)
	# the path point to aim at: a little ahead of where we are
	while _index < path.size() - 1 and here.distance_to(path[_index]) < 4.0:
		_index += 1
	var remaining := here.distance_to(path[path.size() - 1])
	if _index >= path.size() - 1 and remaining < (2.5 if stop_at_end else 9.0):
		done = true
		car.throttle = -1.0 if stop_at_end else 0.0
		car.steer_input = 0.0
		arrived.emit()
		return
	var look := maxf(5.0, car.speed * 0.8)
	var target_index := _index
	var travelled := here.distance_to(path[target_index])
	while target_index < path.size() - 1 and travelled < look:
		travelled += path[target_index].distance_to(path[target_index + 1])
		target_index += 1
	var target := path[target_index]
	if _reaction == Reaction.SWERVE:
		var forward2 := Vector2(car.get_forward().x, car.get_forward().z)
		target += Vector2(-forward2.y, forward2.x) * _swerve_side * 2.4
	var heading := car.get_forward()
	var to_target := Vector3(target.x - car.global_position.x, 0.0, target.y - car.global_position.z)
	var side := 0.0
	if to_target.length() > 0.1:
		to_target = to_target.normalized()
		side = to_target.dot(heading.cross(Vector3.UP))
		if to_target.dot(heading) < 0.0:
			side = signf(side if side != 0.0 else 1.0)
	car.steer_input = clampf(side * 2.2, -1.0, 1.0)
	# how fast: slower into bends, nearer the end, and for what is in the way
	var bend := 0.0
	if target_index < path.size():
		var far := path[mini(target_index + 1, path.size() - 1)]
		var d1 := (target - here).normalized()
		var d2 := (far - target).normalized()
		bend = 1.0 - clampf(d1.dot(d2), 0.0, 1.0)
	var wanted := cruise_speed * (1.0 - 0.7 * clampf(bend * 4.0, 0.0, 1.0))
	if stop_at_end:
		wanted = minf(wanted, maxf(2.0, remaining * 0.55))
	_look_for_trouble(delta)
	match _reaction:
		Reaction.BRAKE:
			wanted = 0.0
		Reaction.SWERVE:
			wanted = minf(wanted, cruise_speed * 0.7)
	car.throttle = clampf((wanted - car.speed) * 0.7, -1.0, 1.0)
	car.jump_held = _reaction == Reaction.BRAKE and car.speed > 8.0 and _blocked
	car.simulate(delta)
	waited = waited + delta if absf(car.speed) < 0.4 else 0.0


## Looks ahead for something solid and alive that is in the way and decides what to do about it.
func _look_for_trouble(delta: float) -> void:
	_reaction_time -= delta
	_look_wait -= delta
	if _look_wait > 0.0:
		return
	_look_wait = 0.12
	var forward := car.get_forward()
	var right := forward.cross(Vector3.UP)
	var reach := 5.0 + maxf(car.speed, 0.0) * 1.5
	var space := car.get_world_3d().direct_space_state
	_blocked = false
	var closest := INF
	for lateral in [-0.9, 0.0, 0.9]:
		var from: Vector3 = car.global_position + Vector3.UP * 0.75 + forward * 2.5 + right * lateral
		var query := PhysicsRayQueryParameters3D.create(from, from + forward * reach, 0b110011)
		query.exclude = [car.get_rid()]
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var thing: Object = hit.collider
		if thing is Vehicle or thing is Player or thing is RigidBody3D or (thing is Node and (thing as Node).is_in_group("named")):
			closest = minf(closest, from.distance_to(hit.position))
			_blocked = true
			blocker = str((thing as Node).get_path())
	for node in car.get_tree().get_nodes_in_group("named"):   # (people on foot have no body to hit with a ray)
		var person := node as Node3D
		if person == null or not person.visible:
			continue
		var offset := person.global_position - car.global_position
		var ahead := offset.dot(forward)
		if ahead > 1.5 and ahead < reach and absf(offset.dot(right)) < 1.7:
			_blocked = true
			blocker = String(person.name)
	if not _blocked:
		_clear_time += 0.12
		if _clear_time > 1.2 and _reaction != Reaction.NONE and _reaction_time <= 0.0:
			_reaction = Reaction.NONE
		return
	_clear_time = 0.0
	if _reaction == Reaction.NONE:
		var roll := randf()
		if emergency:
			roll = 0.65 + roll * 0.35
		if roll < 0.62:
			_reaction = Reaction.BRAKE
		elif roll < 0.88:
			_reaction = Reaction.SWERVE
			_swerve_side = -1.0 if randf() < 0.5 else 1.0
		else:
			_reaction = Reaction.IGNORE
		_reaction_time = 1.6
	elif _reaction == Reaction.BRAKE and _reaction_time <= 0.0 and car.speed < 0.5 and waited > 4.0:
		# waited long enough: go round
		_reaction = Reaction.SWERVE
		_swerve_side = -1.0 if randf() < 0.5 else 1.0
		_reaction_time = 2.0
