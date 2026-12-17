class_name WalkingNPC
extends Node3D
## A co-worker walking a loop around the work floor. Purely atmosphere for now (the
## ranking numbers are simulated separately in Career). The visible model is the shared HumanModel; the skin and clothes
## come from CharacterRegistry under the person's name, so a person always looks the same.

@export var employee_name: String = "Worker"
@export var walk_speed: float = 1.4

var route: PackedVector3Array = PackedVector3Array()
var _target_index: int = 0
var _pause_left: float = 0.0
var _blasted: bool = false


## (Before the model's own _ready, which dresses it: the name is known by then.)
func _enter_tree() -> void:
	($Model as HumanModel).character_id = StringName("npc:" + employee_name)


func _ready() -> void:
	add_to_group("named")


func get_character_name() -> String:
	return employee_name


## Flung by an explosion: a ragdoll for a few seconds, then it walks on.
func blast(from: Vector3, force: float) -> void:
	if _blasted:
		return
	_blasted = true
	var away := global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	var model := $Model as HumanModel
	model.start_ragdoll(away * force + Vector3.UP * force * 0.45)
	await get_tree().create_timer(6.0).timeout
	model.stop_ragdoll()
	_blasted = false


func _process(delta: float) -> void:
	if route.is_empty():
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
