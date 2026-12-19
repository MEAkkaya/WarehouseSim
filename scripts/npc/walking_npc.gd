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

@export var employee_name: String = "Worker"
@export var walk_speed: float = 1.4

var route: PackedVector3Array = PackedVector3Array()
var _target_index: int = 0
var _pause_left: float = 0.0
var _blasted: bool = false
var _combatant: Combatant = null
var _returning: bool = false
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


## (Before the model's own _ready, which dresses it: the name is known by then.)
func _enter_tree() -> void:
	($Model as HumanModel).character_id = StringName("npc:" + employee_name)


func _ready() -> void:
	add_to_group("named")
	collision_layer = Combatant.PEOPLE_LAYER
	collision_mask = 1 | 2 | Combatant.PEOPLE_LAYER   # the ground and walls, the player, other people
	_combatant = Combatant.new()
	_combatant.name = "Combatant"
	add_child(_combatant)
	_combatant.calmed.connect(func() -> void: _returning = true)
	_combatant.got_up.connect(func() -> void: _returning = true)


func get_character_name() -> String:
	return employee_name


## Angry, beaten or thrown: their day waits.
func is_busy() -> bool:
	return _blasted or _combatant.is_busy()


func get_health() -> float:
	return _combatant.health


## Flung by an explosion or a car: a ragdoll for a few seconds, then they get up.
func blast(from: Vector3, force: float) -> void:
	if _blasted or _combatant.down:
		return
	_blasted = true
	var away := global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	var model := $Model as HumanModel
	$CollisionShape3D.set_deferred("disabled", true)
	model.start_ragdoll(away * force + Vector3.UP * force * 0.45)
	await get_tree().create_timer(6.0).timeout
	if _combatant.down:
		return
	model.stop_ragdoll()
	$CollisionShape3D.disabled = false
	_blasted = false
	_returning = true


## TownFolk calls this every frame with where the day says this person is. Free people stand exactly there; a person who was
## in a fight walks back to the spot first.
func follow_schedule(target: Vector3, heading: Vector2, delta: float) -> void:
	if is_busy():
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
	global_position = target
	if heading.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-heading.x, -heading.y), clampf(8.0 * delta, 0.0, 1.0))


## The coworkers' loop (town people have no route: TownFolk moves them).
func _process(delta: float) -> void:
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
