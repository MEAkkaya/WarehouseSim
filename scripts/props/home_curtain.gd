class_name HomeCurtain
extends Interactable
## Curtains (two halves on a rod) or a roller blind that you open and close with E. Closed they really keep the daylight out:
## they throw a shadow for the sun, and HomeFlat counts how much daylight is left (`openness`).
## The node sits on the wall in the middle of the rod (or of the blind's roll), front = +Z.
##
## Two halves: `tied` is what hangs at each side while they are open, `drawn` what is pulled across (both are the LEFT half with
## its outer edge at x = 0; the right one is the same mirrored). A blind has only `drawn`: a sheet 1 m long, pulled down.

## The rod or the roll: always there.
@export var rod: PackedScene
@export var tied: PackedScene
@export var drawn: PackedScene
## Between the outer edges of the two halves (m); not used by a blind.
@export var width: float = 1.56
@export var is_blind: bool = false
## Length of the blind's sheet when it is up / down (m).
@export var blind_up: float = 0.38
@export var blind_down: float = 1.28
## The box you aim at: size, and its middle seen from the node.
@export var aim_size: Vector3 = Vector3(1.6, 1.5, 0.14)
@export var aim_middle: Vector3 = Vector3(0.0, -0.75, 0.09)
@export var seconds: float = 0.7
## Share of the width a half takes up when it is bunched at the side.
@export_range(0.05, 1.0) var bunched: float = 0.36

## 1 = open, 0 = closed (moves while they are drawn).
var openness: float = 1.0
var _closed: bool = false
var _tied: Array[Node3D] = []
var _drawn: Array[Node3D] = []
var _tween: Tween = null


func _ready() -> void:
	add_to_group("home_curtains")
	_add(rod, 1.0)
	if is_blind:
		_drawn.append(_add(drawn, 1.0))
	else:
		for side: float in [1.0, -1.0]:
			var bunch := _add(tied, side)
			# (tied back they throw no shadow: the whole window shows in the patch of sun on the floor)
			for mesh in bunch.find_children("*", "GeometryInstance3D", true, false):
				(mesh as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_tied.append(bunch)
			_drawn.append(_add(drawn, side))
	var shape := BoxShape3D.new()
	shape.size = aim_size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = aim_middle
	add_child(collision)
	_apply(1.0)


func _add(scene: PackedScene, side: float) -> Node3D:
	if scene == null:
		return null
	var piece := scene.instantiate() as Node3D
	if scene != rod and not is_blind:
		piece.position.x = -side * width / 2.0
		piece.scale.x = side
		piece.set_meta(&"side", side)
	add_child(piece)
	return piece


func is_closed() -> bool:
	return _closed


func get_prompt(_who: Node) -> String:
	var what := "blind" if is_blind else "curtains"
	return ("Open the %s" if _closed else "Close the %s") % what


func interact(who: Node) -> void:
	set_closed(not _closed)
	super(who)


func set_closed(closed: bool, at_once: bool = false) -> void:
	_closed = closed
	var target := 0.0 if closed else 1.0
	if _tween != null:
		_tween.kill()
	if at_once:
		_apply(target)
		return
	Cues.at(self, &"curtain", -4.0, randf_range(0.95, 1.05))
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(_apply, openness, target, seconds)


func _apply(open: float) -> void:
	openness = open
	if is_blind:
		_drawn[0].scale.y = lerpf(blind_down, blind_up, open)
		return
	var tied_back := open >= 0.999
	for piece in _tied:
		piece.visible = tied_back
	for piece in _drawn:
		piece.visible = not tied_back
		piece.scale.x = (piece.get_meta(&"side") as float) * lerpf(1.0, bunched, open)
