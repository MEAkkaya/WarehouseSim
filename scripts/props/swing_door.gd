class_name SwingDoor
extends Interactable
## A hinged door you open and close with a click (a Blender leaf from assets/models/doors, stretched to `door_size`).
## With `style` on Auto every door picks its look and paint from where it stands, so neighbours differ.
## Set `locked` and it stays shut: aiming at it says "Locked" and a click makes it rattle. Most flat doors
## in the apartment block are locked, so nothing has to be built behind them (no objects, no memory).
##
## Placement: the node's origin is the HINGE (bottom of the hinge edge) and the closed leaf runs along local +x,
## about 0.1 m thick around the z = 0 plane. Turn the node (yaw) to
## put it in a wall. An open door always swings AWAY from whoever opened it, so it never hits the player, and it
## shuts by itself when you walk far away.

enum Style { AUTO, PANELLED, COTTAGE, SHOP_GLASS, HALF_GLASS, STEEL }

const MODEL_DIR := "res://assets/models/doors/"
const MODELS: Array[String] = ["door_panelled", "door_cottage", "door_shop", "door_half_glass", "door_steel"]
## The models' own size (hinge edge at x = 0, centred on z = 0).
const MODEL_SIZE := Vector3(1.0, 2.1, 0.07)
## Wide doors are shop fronts, narrow ones flats and rooms: what AUTO picks from.
const SHOP_WIDTH := 1.2
const SHOP_STYLES: Array[Style] = [Style.SHOP_GLASS, Style.HALF_GLASS]
const HOME_STYLES: Array[Style] = [Style.PANELLED, Style.COTTAGE, Style.PANELLED, Style.HALF_GLASS]
const PAINTS: Array[Color] = [Color(0.45, 0.26, 0.14), Color(0.58, 0.17, 0.14), Color(0.16, 0.34, 0.24),
		Color(0.85, 0.80, 0.68), Color(0.17, 0.22, 0.35), Color(0.62, 0.44, 0.18), Color(0.30, 0.30, 0.32)]
const LEAF_THICKNESS := 0.1
## The leaf you see is this much bigger than `door_size` at the hinge, the handle and the top: it reaches into the wall (or the
## lining), so no light shows round a shut door.
const OVERLAP := 0.012
const SILL_HEIGHT := 0.014
## A hole over the door higher than this gets a window (a bar and a pane) instead of a thick beam.
const WINDOW_FROM := 0.4

## The leaf: width (hinge to handle) and height in metres.
@export var door_size: Vector2 = Vector2(0.95, 2.05)
## The look of the leaf.
@export var style: Style = Style.AUTO
## Paint colour (leave fully transparent to let the door pick one).
@export var paint: Color = Color(0, 0, 0, 0)
## A leaf model of its own instead of the style's (made 1.0 x 2.1 x 0.07, hinge edge at x = 0); not painted.
@export var leaf_model: PackedScene
## Locked doors never open.
@export var locked: bool = false
## Shown in the prompt and in the message when you click a locked door.
@export var locked_text: String = "Locked"
## A point on the INSIDE of the door (the middle of a shop, set by its ShopSchedule): while the door is locked, somebody on that
## side can still open it, so nobody is shut in. INF = no inside: locked is locked from both sides.
var inside_point: Vector3 = Vector3.INF
## How far the door swings open, in degrees.
@export var open_angle: float = 100.0
## Name shown in the prompt ("Open <name>").
@export var door_name: String = "door"
## How far away you may walk before an open door shuts again (metres).
@export var close_distance: float = 9.0
## Not 0: the door is only for show. It stands open by this many degrees (minus = the other way) and nobody can use it.
@export var stands_open: float = 0.0
@export_group("Lining")
## Where the hole in the wall is wider than the leaf: how much (m) at the hinge, at the handle and over the top. A lining (the
## frame inside the hole) fills that; high over the door it is a window. 0 = none. It stays where it is when the door swings.
@export var gap_hinge: float = 0.0
@export var gap_handle: float = 0.0
@export var gap_top: float = 0.0
## The two faces of the wall, seen from the leaf (z- and z+): the lining is this deep.
@export var wall_faces: Vector2 = Vector2(-0.075, 0.075)
@export var lining_colour: Color = Color(0.86, 0.84, 0.79)
## A wooden strip on the floor from the leaf to the wall's z- face.
@export var sill: bool = false
@export_group("")

var _is_open: bool = false
var _swing: float = 0.0          ## the current angle in degrees (0 = shut)
var _rest_basis: Basis
var _tween: Tween = null
var _known_locked: bool = false  ## the player tried it: only then does the prompt say "Locked" (forgotten when they walk away)


func _ready() -> void:
	add_to_group("doors")
	_rest_basis = transform.basis
	_add_leaf()
	_add_lining()
	var shape := BoxShape3D.new()
	shape.size = Vector3(door_size.x, door_size.y, LEAF_THICKNESS)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(door_size.x / 2.0, door_size.y / 2.0, 0.0)
	add_child(collision)
	set_process(false)
	if stands_open != 0.0:
		_apply_swing(stands_open)


## The Blender leaf, stretched to the door's size and painted.
func _add_leaf() -> void:
	if leaf_model != null:
		_stretch(leaf_model.instantiate() as Node3D)
		return
	# (the same every run: from where the door stands, not from chance)
	var place := hash("%s %s" % [global_position.snapped(Vector3.ONE * 0.5), door_name])
	var look := style
	if look == Style.AUTO:
		var from := SHOP_STYLES if door_size.x >= SHOP_WIDTH else HOME_STYLES
		look = from[place % from.size()]
	var model := (load(MODEL_DIR + MODELS[look - 1] + ".glb") as PackedScene).instantiate() as Node3D
	_stretch(model)
	PropModel.tint(model, paint if paint.a > 0.0 else PAINTS[(place / 7) % PAINTS.size()])


func _stretch(model: Node3D) -> void:
	model.scale = Vector3((door_size.x + OVERLAP * 2.0) / MODEL_SIZE.x, (door_size.y + OVERLAP) / MODEL_SIZE.y, LEAF_THICKNESS / MODEL_SIZE.z)
	model.position.x = -OVERLAP
	add_child(model)


## The frame inside the hole in the wall, as thick as the gap, and the sill.
func _add_lining() -> void:
	if gap_hinge + gap_handle + gap_top <= 0.0 and not sill:
		return
	var lining := Node3D.new()
	lining.name = "Lining"
	add_child(lining)
	lining.top_level = true   # (it does not swing with the leaf)
	lining.global_transform = global_transform
	var high := door_size.y + gap_top
	_lining_piece(lining, "Hinge", Vector2(-gap_hinge, 0.0), Vector2(0.0, high), wall_faces, lining_colour)
	_lining_piece(lining, "Handle", Vector2(door_size.x, door_size.x + gap_handle), Vector2(0.0, high), wall_faces, lining_colour)
	var head := high if gap_top < WINDOW_FROM else door_size.y + 0.1
	_lining_piece(lining, "Top", Vector2(0.0, door_size.x), Vector2(door_size.y, head), wall_faces, lining_colour)
	if head < high:
		_lining_piece(lining, "Glass", Vector2(-gap_hinge, door_size.x + gap_handle), Vector2(head, high), Vector2(-0.01, 0.01), Color(0.62, 0.74, 0.8, 0.28))
	if sill:
		_lining_piece(lining, "RoomSill", Vector2(-gap_hinge, door_size.x + gap_handle), Vector2(0.0, SILL_HEIGHT), Vector2(wall_faces.x, 0.0), Color(0.42, 0.25, 0.13))


func _lining_piece(lining: Node3D, piece_name: String, x: Vector2, y: Vector2, z: Vector2, colour: Color) -> void:
	if x.y - x.x < 0.002 or y.y - y.x < 0.002:
		return
	# A door with a sill leads into a room with its own light: cut at the leaf, so each half is lit by its own side (HomeFlat).
	if sill and z.x < 0.0 and z.y > 0.0:
		_lining_piece(lining, "Room" + piece_name, x, y, Vector2(z.x, 0.0), colour)
		_lining_piece(lining, piece_name, x, y, Vector2(0.0, z.y), colour)
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.8
	if colour.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.roughness = 0.1
	var box := BoxMesh.new()
	box.size = Vector3(x.y - x.x, y.y - y.x, z.y - z.x)
	box.material = material
	var piece := MeshInstance3D.new()
	piece.name = piece_name
	piece.mesh = box
	piece.position = Vector3(x.x + x.y, y.x + y.y, z.x + z.y) / 2.0
	lining.add_child(piece)


## Is `at` on the inside of the door (see `inside_point`)?
func is_inside(at: Vector3) -> bool:
	if inside_point == Vector3.INF:
		return false
	var to_inside := Vector3(inside_point.x - global_position.x, 0.0, inside_point.z - global_position.z)
	var to_point := Vector3(at.x - global_position.x, 0.0, at.z - global_position.z)
	return to_inside.dot(to_point) > 0.0


## Shuts an open door whatever the lock (closing time).
func set_open_even_locked(open: bool) -> void:
	_set_open(open, 1.0)


func can_interact(_who: Node) -> bool:
	return stands_open == 0.0


func get_prompt(who: Node) -> String:
	if locked and _known_locked and not is_inside((who as Node3D).global_position):
		return "%s (%s)" % [locked_text, door_name]
	return ("Close the %s" if _is_open else "Open the %s") % door_name


func interact(who: Node) -> void:
	if locked and not is_inside((who as Node3D).global_position):
		_rattle()
		Cues.at(self, &"rattle", 2.0)
		_known_locked = true
		(who as Player).interactor.remember(self)
	elif _is_open:
		_set_open(false, 1.0)
	else:
		# swing away from the player: positive turns the free end towards local -z
		var normal := (get_parent_node_3d().global_transform.basis * _rest_basis).z
		var side := (who as Node3D).global_position - global_position
		_set_open(true, 1.0 if side.dot(normal) > 0.0 else -1.0)
	super(who)


## The Interactor: the player walked away, so they do not know any more that it is locked.
func forget() -> void:
	_known_locked = false


func is_open() -> bool:
	return _is_open


## Open or shut it from code (quests, events). `direction` is +1 or -1 (which way it swings).
func set_open(open: bool, direction: float = 1.0) -> void:
	if not locked and stands_open == 0.0:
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
