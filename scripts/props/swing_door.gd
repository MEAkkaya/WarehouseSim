class_name SwingDoor
extends Interactable
## A hinged door you open and close with a click (your own door.glb model, stretched to `door_size`).
## Set `locked` and it stays shut: aiming at it says "Locked" and a click makes it rattle. Most flat doors
## in the apartment block are locked, so nothing has to be built behind them (no objects, no memory).
##
## Placement: the node's origin is the HINGE (bottom of the hinge edge) and the closed leaf runs along local +x,
## about 0.1 m thick around the z = 0 plane, with the glass side of the model facing +z. Turn the node (yaw) to
## put it in a wall. An open door always swings AWAY from whoever opened it, so it never hits the player, and it
## shuts by itself when you walk far away.

const DOOR_MODEL := preload("res://assets/models/door.glb")
## The model's own size (hinge corner at the origin): 1.07 wide, 1.52 high, 0.07 thick.
const MODEL_SIZE := Vector3(1.07, 1.52, 0.07)
const LEAF_THICKNESS := 0.1

## The leaf: width (hinge to handle) and height in metres.
@export var door_size: Vector2 = Vector2(0.95, 2.05)
## Locked doors never open.
@export var locked: bool = false
## Shown in the prompt and in the message when you click a locked door.
@export var locked_text: String = "Locked"
## How far the door swings open, in degrees.
@export var open_angle: float = 100.0
## Name shown in the prompt ("Open <name>").
@export var door_name: String = "door"
## How far away you may walk before an open door shuts again (metres).
@export var close_distance: float = 9.0

var _is_open: bool = false
var _swing: float = 0.0          ## the current angle in degrees (0 = shut)
var _rest_basis: Basis
var _tween: Tween = null


func _ready() -> void:
	add_to_group("doors")
	_rest_basis = transform.basis
	var model := DOOR_MODEL.instantiate() as Node3D
	# stretch the model to the leaf size; the thickness follows the larger of the two stretches
	var sx := door_size.x / MODEL_SIZE.x
	var sy := door_size.y / MODEL_SIZE.y
	var sz := LEAF_THICKNESS / MODEL_SIZE.z
	model.transform = Transform3D(Basis.from_scale(Vector3(sx, sy, sz)), Vector3(0.0, 0.0, -LEAF_THICKNESS / 2.0))
	add_child(model)
	var shape := BoxShape3D.new()
	shape.size = Vector3(door_size.x, door_size.y, LEAF_THICKNESS)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(door_size.x / 2.0, door_size.y / 2.0, 0.0)
	add_child(collision)
	set_process(false)


func get_prompt(_who: Node) -> String:
	if locked:
		return "%s (%s)" % [locked_text, door_name]
	return ("Close the %s" if _is_open else "Open the %s") % door_name


func interact(who: Node) -> void:
	if locked:
		_rattle()
		GameState.notice.emit("%s." % locked_text)
	elif _is_open:
		_set_open(false, 1.0)
	else:
		# swing away from the player: positive turns the free end towards local -z
		var normal := (get_parent_node_3d().global_transform.basis * _rest_basis).z
		var side := (who as Node3D).global_position - global_position
		_set_open(true, 1.0 if side.dot(normal) > 0.0 else -1.0)
	super(who)


func is_open() -> bool:
	return _is_open


## Open or shut it from code (quests, events). `direction` is +1 or -1 (which way it swings).
func set_open(open: bool, direction: float = 1.0) -> void:
	if not locked:
		_set_open(open, direction)


func _set_open(open: bool, direction: float) -> void:
	if _is_open == open:
		return
	_is_open = open
	set_process(open)
	_animate(direction * open_angle if open else 0.0, 0.45)


func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("players") as Node3D
	if player != null and global_position.distance_to(player.global_position) > close_distance:
		_set_open(false, 1.0)


## A short shake of a locked door: the handle end jumps a few degrees and back.
func _rattle() -> void:
	if _tween != null and _tween.is_running():
		return
	_tween = create_tween()
	_tween.tween_method(_apply_swing, 0.0, 2.5, 0.05)
	_tween.tween_method(_apply_swing, 2.5, 0.0, 0.08)


func _animate(target: float, seconds: float) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(_apply_swing, _swing, target, seconds)


func _apply_swing(degrees: float) -> void:
	_swing = degrees
	transform.basis = _rest_basis * Basis(Vector3.UP, deg_to_rad(degrees))
