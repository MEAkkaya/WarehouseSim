class_name GarageDoor
extends StaticBody3D
## A roller-shutter garage door for a gap in a wall (the loading gap of the warehouse). Closed,
## it is a solid grey shutter (so nobody sees into the unfinished inside from outside, and nothing
## walks through). `open()` rolls it up into the wall above the gap (it shrinks towards the top,
## like a rolled-up shutter), `close()` lets it down again. Both are coroutines:
## `await door.open()`. The loading yard opens it while a pallet goes out to the truck.
##
## The origin is the middle of the gap at floor level; the door lies in the plane z = 0
## (put the node on the wall's centre line). The size fits the gap: set `door_width` and
## `door_height` to it (the gap in the shell is 6.5 m wide and 4.5 m high).

signal opened
signal closed

@export var door_width: float = 6.5
@export var door_height: float = 4.5
@export var open_seconds: float = 1.8

var is_open: bool = false

var _panel: Node3D = null
var _shape: CollisionShape3D = null
var _tween: Tween = null


func _ready() -> void:
	add_to_group("garage_doors")
	# The panel hangs from a pivot at the top of the gap; shrinking the pivot rolls the door up.
	_panel = Node3D.new()
	_panel.name = "Panel"
	_panel.position.y = door_height
	add_child(_panel)
	# The roll-up shutter (made 1 wide and 1 high) and the dark bar along its bottom edge.
	var shutter := PropModel.add(_panel, "garage_shutter")
	shutter.scale = Vector3(door_width - 0.04, door_height, 1.0)
	var bar := PropModel.add(_panel, "garage_bar", Vector3(0.0, -door_height + 0.07, 0.0))
	bar.scale.x = door_width - 0.04
	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(door_width, door_height, 0.2)
	_shape.shape = box
	_shape.position.y = door_height / 2.0
	add_child(_shape)


func open() -> void:
	if is_open:
		return
	is_open = true
	_shape.set_deferred("disabled", true)
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(_panel, "scale:y", 0.03, open_seconds)
	await _tween.finished
	opened.emit()


func close() -> void:
	if not is_open:
		return
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(_panel, "scale:y", 1.0, open_seconds)
	await _tween.finished
	_shape.disabled = false
	is_open = false
	closed.emit()
