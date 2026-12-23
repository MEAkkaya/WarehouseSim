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
func blast(from: Vector3, force: float, ignore: Array[RID] = [], carry: Vector3 = Vector3.ZERO) -> void:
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


## TownFolk calls this every frame with where the day says this person is. Free people stand exactly there; a person who was
## in a fight walks back to the spot first.
func follow_schedule(target: Vector3, heading: Vector2, delta: float) -> void:
	if is_busy() or is_fleeing():
		return
	if _returning:
		var to := target - global_position
		to.y = 0.0
		if to.length() < 1.0:
			_returning = false
		else:
			velocity.x = to.normalized().x * walk_speed * 1.6
			velocity.z = to.normalized().z * walk_speed * 1.6
			velocity.y = 0.0 if is_on_floor() else velocity.y - _gravity * delta
			move_and_slide()
			rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), clampf(8.0 * delta, 0.0, 1.0))
			return
	var keep_height := global_position.y
	global_position = Vector3(target.x, keep_height if keep_height > 0.0 else target.y, target.z)
	_snap_to_ground(delta)
	if heading.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-heading.x, -heading.y), clampf(8.0 * delta, 0.0, 1.0))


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
