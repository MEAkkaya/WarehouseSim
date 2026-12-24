class_name WalkingNPC
extends CharacterBody3D
## A person walking about: a co-worker on the work floor (they walk a loop, `route`), or somebody from the town (TownFolk moves
## them along their day with `follow_schedule`). The visible model is the shared HumanModel; the skin and clothes come from
## CharacterRegistry under the person's name, so a person always looks the same.
##
## They have a SOLID BODY (a capsule on the people layer: the player cannot walk through them, cars do not collide with it but
## knock them down, see TownFolk) and HEALTH: the `Combatant` child lets the player punch them. A punched person turns angry, gets
## into the guard stance and fights back; a beaten one goes down and the ambulance comes. While they are `is_busy()` (angry,
## down, thrown) their day pauses; afterwards they walk back to where their day says they should be.

## On their feet and free again after a fall, a fight or a fright, wherever that left them: whoever plans their day
## carries on from here (TownFolk).
signal got_back

@export var employee_name: String = "Worker"
@export var walk_speed: float = 1.4

var route: PackedVector3Array = PackedVector3Array()
var _target_index: int = 0
var _pause_left: float = 0.0
var _blasted: bool = false
var _combatant: Combatant = null
var _returning: bool = false
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _last_spot: Vector3 = Vector3.ZERO
var _stride: float = 0.0
var _ground_probe: float = 0.0
var _flee_from: Node3D = null      # the car that honked, while getting out of its way
var _flee_side: float = 1.0
var _flee_time: float = 0.0

## Walking about without walking through things (the schedule says where they should be; the body is solid and goes there by itself):
## every SENSE_EVERY seconds a feeler is cast ahead of them (chest height, so the kerbs are no obstacle). If something solid is in the
## way (a wall, a parked car, a tree, a person, the player) they go ALONG its surface (the way the feeler's hit surface runs, towards the
## goal, or to the side with more room), keep that direction while it is still in the way (so they go along the obstacle instead of
## back and forth in front of it) and turn back to the goal once it is clear. A person who does not move for a while tries the other way. They stop at the kerb for a car that is coming for them (see _car_coming). Whoever fell behind the
## schedule walks a little faster (CATCH_UP, still a walk: nobody runs to be on time, the day waits for them instead, see
## TownFolk.WAITS_FROM); and one that is far behind (LEASH) while nobody is looking is put back on the schedule.
const SENSE_HEIGHT := 0.55
const SENSE_AHEAD := 1.6
const SENSE_EVERY := 0.12
const SIDE_REACH := 2.5            # how far the feelers along an obstacle look to tell which way has more room
const SENSE_MASK := 1 | 2 | Combatant.PEOPLE_LAYER
const LEASH := 9.0
const CATCH_UP := 1.45
const CAR_LOOK := 22.0             # a car farther than this does not matter; one nearer than CAR_TOO_CLOSE is too late to wait for
const CAR_TOO_CLOSE := 4.0

static var _cars: Array = []
static var _cars_frame: int = -100

var _sense_in: float = randf() * SENSE_EVERY
var _slide: Vector3 = Vector3.ZERO   # the way along the obstacle in the way, while there is one
var _commit: float = 0.0
var _mark: Vector3 = Vector3.ZERO
var _mark_time: float = 0.0
var _stuck: int = 0
var _car_wait: float = 0.0
var _car_waited: float = 0.0
var _facing: Vector3 = Vector3.ZERO

## How fast somebody honked at gets out of the way, how far ahead of the car counts as "in front", and how far to the side.
const FLEE_SPEED := 4.2
const HONK_AHEAD := 16.0
const HONK_WIDTH := 2.5


## (Before the model's own _ready, which dresses it: the name is known by then.)
func _enter_tree() -> void:
	var id := StringName("npc:" + employee_name)
	CharacterRegistry.set_body(id, CharacterLibrary.body_for_name(employee_name))
	($Model as HumanModel).character_id = id


func _ready() -> void:
	add_to_group("named")
	# They are moved by setting their position (the day / the route), not by physics: so the model must not read the body's
	# velocity or floor contact (it would stand in its jump pose, floating) but how fast they really move.
	var model := $Model as HumanModel
	model.always_grounded = true
	model.stride_speed = 0.0
	_last_spot = global_position
	collision_layer = Combatant.PEOPLE_LAYER
	collision_mask = 1 | 2 | Combatant.PEOPLE_LAYER   # the ground and walls, the player, other people
	_combatant = Combatant.new()
	_combatant.name = "Combatant"
	add_child(_combatant)
	_combatant.calmed.connect(_on_free_again)
	_combatant.got_up.connect(_on_free_again)


func _on_free_again() -> void:
	if _combatant.down:   # (a beaten person "calms" as they drop)
		return
	_returning = true
	got_back.emit()


func get_character_name() -> String:
	return employee_name


## Angry, beaten or thrown: their day waits.
func is_busy() -> bool:
	return _blasted or _combatant.is_busy()


func get_health() -> float:
	return _combatant.health


## Flung by an explosion or a car: a ragdoll for a few seconds, then they get up. `ignore` are bodies they pass through (the
## car that hit them) and `carry` is extra speed (m/s) for the whole body: with the car's speed they fly ahead of it.
func blast(from: Vector3, force: float, ignore: Array[RID] = [], carry: Vector3 = Vector3.ZERO, damage: float = 0.0, lethal: bool = true) -> void:
	if _blasted or _combatant.down:
		return
	_blasted = true
	var away := global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	var model := $Model as HumanModel
	$CollisionShape3D.set_deferred("disabled", true)
	model.start_ragdoll(away * force + Vector3.UP * force * 0.45, ignore)
	if carry != Vector3.ZERO:
		model.add_ragdoll_velocity(carry)
	if _combatant.hurt(damage, lethal):
		_combatant.go_down_limp()   # (the last of their health: the ambulance comes)
	await get_tree().create_timer(6.0).timeout
	if _combatant.down:
		return
	# up where they came to lie, not where they were hit
	var seconds := _combatant.rise()
	if seconds > 0.0:
		await get_tree().create_timer(seconds).timeout
	if _combatant.down:
		return
	$CollisionShape3D.disabled = false
	_blasted = false
	_on_free_again()


## A car honked. Whoever is in front of it runs to the side until they are not.
func hear_honk(source: Node3D) -> void:
	if is_busy() or _flee_from != null:
		return
	var at := _seen_from(source)
	if at.x <= 0.0 or at.x > HONK_AHEAD or absf(at.y) > HONK_WIDTH:
		return
	_flee_from = source
	_flee_side = signf(at.y) if absf(at.y) > 0.15 else (1.0 if randf() < 0.5 else -1.0)
	_flee_time = 0.0


func is_fleeing() -> bool:
	return _flee_from != null


## True while they walk back to where they should be (after a fight, a fall or a fright).
func is_returning() -> bool:
	return _returning


## (metres ahead of the car, metres to its right)
func _seen_from(source: Node3D) -> Vector2:
	var forward := -source.global_basis.z
	forward = Vector3(forward.x, 0.0, forward.z).normalized()
	var rel := global_position - source.global_position
	return Vector2(rel.dot(forward), rel.dot(forward.cross(Vector3.UP)))


func _flee(delta: float) -> void:
	_flee_time += delta
	var gone := not is_instance_valid(_flee_from) or is_busy()
	var at := Vector2.ZERO if gone else _seen_from(_flee_from)
	if gone or at.x <= -1.0 or at.x > HONK_AHEAD + 4.0 or absf(at.y) > HONK_WIDTH + 0.3 or _flee_time > 4.0:
		_flee_from = null
		if not is_busy():
			_on_free_again()
		return
	var forward := -_flee_from.global_basis.z
	var away := Vector3(forward.x, 0.0, forward.z).normalized().cross(Vector3.UP) * _flee_side
	velocity.x = away.x * FLEE_SPEED
	velocity.z = away.z * FLEE_SPEED
	velocity.y = 0.0 if is_on_floor() else velocity.y - _gravity * delta
	var was := global_position
	move_and_slide()
	if global_position.distance_to(was) < FLEE_SPEED * delta * 0.3 and _flee_time > 0.6:
		_flee_side = -_flee_side   # (a wall that way: the other)
		_flee_time = 0.5
	rotation.y = lerp_angle(rotation.y, atan2(-away.x, -away.z), clampf(10.0 * delta, 0.0, 1.0))


## TownFolk calls this every frame with where the day says this person is. They walk there (see the feelers above): on a free way
## they are exactly on it, after a fight, a fall or a detour they catch up.
func follow_schedule(target: Vector3, heading: Vector2, delta: float) -> void:
	if is_busy() or is_fleeing():
		return
	var lag := lag_to(target)
	if lag > LEASH and is_unseen():
		_put_at(target)   # (nobody sees: back on the schedule, no need to walk the whole way)
		lag = 0.0
	if _returning and lag < 1.0:
		_returning = false
	var speed := walk_speed * clampf(1.0 + (lag - 0.4) * 0.8, 1.0, CATCH_UP)
	_walk_toward(target, speed, delta)
	if _facing.length() > 0.1 and lag > 0.4:
		rotation.y = lerp_angle(rotation.y, atan2(-_facing.x, -_facing.z), clampf(8.0 * delta, 0.0, 1.0))
	elif heading.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-heading.x, -heading.y), clampf(8.0 * delta, 0.0, 1.0))


## How far (m, along the ground) they are from `target`.
func lag_to(target: Vector3) -> float:
	return Vector2(target.x - global_position.x, target.z - global_position.z).length()


## Out of the player's sight: far away, or well behind where the camera looks.
func is_unseen() -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return true
	var to := global_position - camera.global_position
	var distance := to.length()
	return distance > 45.0 or (distance > 8.0 and to.normalized().dot(-camera.global_basis.z) < 0.15)


func _put_at(target: Vector3) -> void:
	global_position = Vector3(target.x, global_position.y, target.z)
	_ground_probe = 0.0
	_snap_to_ground(0.0)
	_commit = 0.0
	_stuck = 0
	_returning = false


## One step towards `target` (a point on the ground) at up to `speed`: round whatever is in the way, and not into a car's path.
func _walk_toward(target: Vector3, speed: float, delta: float) -> void:
	var to := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	var distance := to.length()
	velocity.y = 0.0 if is_on_floor() else velocity.y - _gravity * delta
	_commit -= delta
	_car_wait -= delta
	if distance < 0.03:
		_facing = Vector3.ZERO
		_stuck = 0
		if is_on_floor():
			velocity.x = 0.0
			velocity.z = 0.0
			return   # (standing where the day says: nothing to do)
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return
	var goal := to / distance
	_sense_in -= delta
	if _sense_in <= 0.0:
		_sense_in = SENSE_EVERY
		_feel(goal, distance)
		if _car_wait <= 0.0 and _car_coming(goal):
			_car_wait = 0.5
			_car_waited += SENSE_EVERY
	_watch_progress(distance, delta)
	if _car_wait > 0.0 and _car_waited < 8.0:
		velocity.x = 0.0   # (at the kerb: let it pass)
		velocity.z = 0.0
		_facing = Vector3.ZERO
		move_and_slide()
		return
	if _car_wait <= 0.0 and _car_waited > 0.0:
		_car_waited = maxf(0.0, _car_waited - delta * 2.0)
	var way := goal if _commit <= 0.0 or _slide == Vector3.ZERO else (_slide + goal * 0.25).normalized()
	_facing = way
	var wanted := way * minf(speed, distance / maxf(delta, 0.0001))
	velocity.x = wanted.x
	velocity.z = wanted.z
	move_and_slide()


## Feels ahead of them for something solid. Blocked: go along the surface that is in the way (and keep going that way for a moment).
func _feel(goal: Vector3, distance: float) -> void:
	var reach := minf(SENSE_AHEAD, distance - 0.3)   # (what is beyond the goal does not matter)
	if reach < 0.3:
		return
	var origin := global_position + Vector3(0.0, SENSE_HEIGHT, 0.0)
	var hit := _feeler(origin, goal, reach)
	if hit.is_empty():
		return
	var normal := hit.normal as Vector3
	normal.y = 0.0
	normal = -goal if normal.length() < 0.1 else normal.normalized()
	var along := Vector3(-normal.z, 0.0, normal.x)   # (one way along it; the other is the opposite)
	if _commit > 0.0 and _slide != Vector3.ZERO:
		_slide = along if along.dot(_slide) > 0.0 else -along   # (still going the way I chose: round a corner too)
	else:
		var toward := along.dot(goal)
		if absf(toward) < 0.3:   # (straight at it: the side with more room)
			var one := _free_run(origin, along, SIDE_REACH)
			var other := _free_run(origin, -along, SIDE_REACH)
			toward = (one - other) if absf(one - other) > 0.25 else (1.0 if randf() < 0.5 else -1.0)
		_slide = along if toward > 0.0 else -along
	_commit = 0.5


## What a feeler from `origin` along `dir` hits within `reach` ({} when nothing).
func _feeler(origin: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * reach, SENSE_MASK)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)


## How far (m, up to `reach`) it is clear from `origin` along `dir`.
func _free_run(origin: Vector3, dir: Vector3, reach: float) -> float:
	var hit := _feeler(origin, dir, reach)
	return reach if hit.is_empty() else origin.distance_to(hit.position as Vector3)


## Standing still for a second although there is a way (a corner that holds them): try the other side.
func _watch_progress(distance: float, delta: float) -> void:
	_mark_time += delta
	if _mark_time < 1.0:
		return
	_mark_time = 0.0
	if distance > 0.6 and global_position.distance_to(_mark) < 0.25 and _car_wait <= 0.0:
		_stuck += 1
		if _stuck >= 2:
			_slide = -_slide if _slide != Vector3.ZERO else Vector3(randf() - 0.5, 0.0, randf() - 0.5).normalized()
			_commit = 1.2
			_stuck = 0
	else:
		_stuck = 0
	_mark = global_position


## Is a moving car going to cross their way within two seconds, while it is still far enough to be waited for? (Relative motion: the
## closest approach of the car to them, both going on as they are.)
func _car_coming(goal: Vector3) -> bool:
	var frame := Engine.get_physics_frames()
	if frame - _cars_frame > 6:
		_cars = get_tree().get_nodes_in_group(&"vehicles")
		_cars_frame = frame
	var mine := goal * walk_speed
	for node in _cars:
		if not is_instance_valid(node):
			continue
		var car := node as Vehicle
		if car == null or absf(car.speed) < 1.5:
			continue
		var rel := car.global_position - global_position
		rel.y = 0.0
		var distance := rel.length()
		if distance > CAR_LOOK or distance < CAR_TOO_CLOSE:
			continue
		var forward := car.get_forward()
		var rv := forward * car.speed - mine
		rv.y = 0.0
		var closing := rv.length_squared()
		if closing < 0.01:
			continue
		var t := clampf(-rel.dot(rv) / closing, 0.0, 2.0)
		if (rel + rv * t).length() < 2.4 and rel.dot(rv) < 0.0:
			return true
	return false


## How fast they really move over the ground (smoothed), for the walk / idle animation of the model.
func _track_stride(delta: float) -> void:
	if delta <= 0.0:
		return
	var moved := Vector2(global_position.x - _last_spot.x, global_position.z - _last_spot.z).length()
	_last_spot = global_position
	var speed := moved / delta
	if speed > 8.0:                      # (a jump to somewhere else, not a walk)
		speed = 0.0
	_stride = lerpf(_stride, speed, clampf(delta * 8.0, 0.0, 1.0))
	($Model as HumanModel).stride_speed = _stride if _stride > 0.12 else 0.0


## Puts the feet on whatever they walk on (the pavement is a little higher than the road), a few times a second.
func _snap_to_ground(delta: float) -> void:
	_ground_probe -= delta
	if _ground_probe > 0.0:
		return
	_ground_probe = 0.2
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3(0.0, 0.6, 0.0), global_position + Vector3(0.0, -0.6, 0.0), 1)
	query.exclude = [get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and (hit.position as Vector3).y < 0.4:    # (the pavement or the road, not a car roof or a prop)
		global_position.y = move_toward(global_position.y, (hit.position as Vector3).y, 0.25)


## The coworkers' loop (town people have no route: TownFolk moves them).
func _process(delta: float) -> void:
	_track_stride(delta)
	if _flee_from != null:
		_flee(delta)
		return
	if route.is_empty() or is_busy():
		return
	if _pause_left > 0.0:
		_pause_left -= delta
		return
	var target := route[_target_index]
	var to := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	var distance := to.length()
	if distance < 0.3:
		_target_index = (_target_index + 1) % route.size()
		_pause_left = randf_range(0.0, 2.5)  # stop and "work" for a moment
		return
	global_position += to.normalized() * minf(walk_speed * delta, distance)
	rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), clampf(6.0 * delta, 0.0, 1.0))
