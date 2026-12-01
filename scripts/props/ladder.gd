class_name Ladder
extends Interactable
## A tall aluminium ladder: the backup way up to the second floor when the shelf staircase is too hard.
##
## It cannot be carried (it is 4.5 m long and does not go in the hotbar); it lives in the gap between the two halves of the second
## floor (WarehouseLayout.LADDER_AREA) and is DRAGGED: hold the click while looking at it and it follows you (it keeps 1.25 m in front
## of you, slides along walls and shelves instead of going through them, and cannot leave the gap). Drag it next to the floor's edge, in
## the cross aisle on the south side of the gap, and it leans against the edge (it snaps there when it is close: `SPOTS`). A quick
## CLICK on a leaning ladder starts the climb: W / S go up and down, Space lets go, and at the top you step onto the floor.
## Climbing itself is in Player (start_climb / _climb_step); this script gives it the geometry (climb_point, exits).

## The two places it leans (the foot of the ladder, x z), one against each half of the second floor.
const SPOTS: Array[Vector3] = [Vector3(27.2, 0.1, -28.2), Vector3(33.6, 0.1, -28.2)]
const FLOOR_Y := 0.1
const LENGTH := 4.45           ## the rails
const WIDTH := 0.5
const RUNG_GAP := 0.3
const HOLD_SECONDS := 0.22     ## a click shorter than this is a tap (climb), longer is a drag
const DRAG_SPEED := 5.0
const FOLLOW_DISTANCE := 1.25
## How far the climber stands in front of the rails.
const CLIMB_OFFSET := 0.55

## Where it stands at the start: 0 = free standing in the gap, 1 = leaning on the west half of the floor, 2 = the east half.
@export_range(0, 2) var start_lean: int = 1

## 0 = standing free (nearly upright), 1 = leaning on the west edge, 2 = on the east edge.
var lean: int = 0
var foot: Vector3 = Vector3.ZERO

var _rig: Node3D = null
var _grab: Player = null
var _grab_time: float = 0.0
var _dragging: bool = false

static var _metal: StandardMaterial3D = null
static var _rubber: StandardMaterial3D = null


func _ready() -> void:
	prompt_text = "Ladder"
	_build()
	var spot := start_lean
	if spot > 0:
		_set_foot(SPOTS[spot - 1])
	else:
		_set_foot(Vector3(30.4, FLOOR_Y, -28.2))


func _build() -> void:
	if _metal == null:
		_metal = StandardMaterial3D.new()
		_metal.albedo_color = Color(0.78, 0.8, 0.83)
		_metal.metallic = 0.85
		_metal.roughness = 0.3
		_rubber = StandardMaterial3D.new()
		_rubber.albedo_color = Color(0.06, 0.06, 0.07)
		_rubber.roughness = 0.9
	_rig = Node3D.new()
	add_child(_rig)
	for side in [-1.0, 1.0]:
		_box(Vector3(0.05, LENGTH, 0.07), Vector3(0.0, LENGTH * 0.5, side * (WIDTH * 0.5 - 0.035)), _metal)
		_box(Vector3(0.09, 0.07, 0.11), Vector3(0.0, 0.03, side * (WIDTH * 0.5 - 0.035)), _rubber)
	var y := 0.35
	while y < LENGTH - 0.15:
		_box(Vector3(0.04, 0.04, WIDTH - 0.07), Vector3(0.0, y, 0.0), _metal)
		y += RUNG_GAP
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.14, LENGTH, WIDTH)
	shape.shape = box
	shape.position = Vector3(0.0, LENGTH * 0.5, 0.0)
	_rig.add_child(shape)


func _box(size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = at
	_rig.add_child(mesh)


# ------------------------------------------------------------------------------------------------------------ geometry
## The lean angle (radians from vertical) of a ladder that reaches the second floor's top from a foot LEAN_RUN away.
static func lean_angle() -> float:
	return atan2(1.3, WarehouseLayout.SECOND_FLOOR_TOP - FLOOR_Y)


## +1 / -1: the direction the top leans (+x = east).
func _top_side() -> float:
	if lean == 1:
		return -1.0
	if lean == 2:
		return 1.0
	return -1.0 if foot.x < (WarehouseLayout.GAP_WEST_EDGE + WarehouseLayout.GAP_EAST_EDGE) * 0.5 else 1.0


## Along the rails (unit, pointing up).
func rail_direction() -> Vector3:
	var angle := lean_angle() if lean > 0 else deg_to_rad(4.0)
	return Vector3(_top_side() * sin(angle), cos(angle), 0.0)


## The world position of the climber's feet when s metres up the rails.
func climb_point(s: float) -> Vector3:
	var u := rail_direction()
	var away := Vector3(-_top_side(), 0.0, 0.0)   # (the climber stands on the floor side, away from the edge)
	return foot + u * s + away * CLIMB_OFFSET


## Is the climber's foot level with the second floor's top at s?
func reached_top(s: float) -> bool:
	return climb_point(s).y >= WarehouseLayout.SECOND_FLOOR_TOP + 0.02


## Where you step out onto the second floor, and where you step out at the bottom.
func top_exit_point() -> Vector3:
	var edge := WarehouseLayout.GAP_WEST_EDGE if lean == 1 else WarehouseLayout.GAP_EAST_EDGE
	return Vector3(edge + (-0.9 if lean == 1 else 0.9), WarehouseLayout.SECOND_FLOOR_TOP + 0.05, foot.z)


func bottom_exit_point() -> Vector3:
	return Vector3(foot.x - _top_side() * 0.8, FLOOR_Y + 0.05, foot.z)


func _set_foot(at: Vector3) -> void:
	foot = Vector3(at.x, FLOOR_Y, at.z)
	lean = 0
	for i in SPOTS.size():
		if foot.distance_to(SPOTS[i]) < 0.05:
			lean = i + 1
	global_position = foot
	var angle := lean_angle() if lean > 0 else deg_to_rad(4.0)
	# (rotating +Y by +angle about Z tips the top towards -x = the west edge)
	_rig.rotation.z = angle if _top_side() < 0.0 else -angle


# ----------------------------------------------------------------------------------------------------- interaction
func can_interact(who: Node) -> bool:
	var player := who as Player
	return player != null and not player.busy and player.carried == null and not player.frozen


func get_prompt(_who: Node) -> String:
	if lean > 0:
		return "Climb the ladder (click) - hold the click to drag it"
	return "Hold the click to drag the ladder - lean it on the second floor's edge (south end of the gap)"


## Pressed: the rest (tap = climb, hold = drag) is decided in _physics_process while the button is held.
func interact(who: Node) -> void:
	_grab = who as Player
	_grab_time = 0.0
	_dragging = false


func _physics_process(delta: float) -> void:
	if _grab == null:
		return
	if not is_instance_valid(_grab) or not Input.is_action_pressed("interact") or _grab.busy or _grab.frozen:
		var player := _grab
		_grab = null
		if is_instance_valid(player) and not _dragging and lean > 0 and not player.busy and not player.frozen:
			player.start_climb(self)
		elif _dragging and lean > 0:
			GameState.notice.emit("The ladder leans on the second floor. Click it to climb.")
		_dragging = false
		return
	_grab_time += delta
	if _grab_time >= HOLD_SECONDS:
		_dragging = true
		_drag(_grab, delta)


func _drag(player: Player, delta: float) -> void:
	var forward := -player.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var target := player.global_position + forward * FOLLOW_DISTANCE
	var area := WarehouseLayout.LADDER_AREA
	target.x = clampf(target.x, area.position.x, area.end.x)
	target.z = clampf(target.z, area.position.y, area.end.y)
	target.y = FLOOR_Y
	for spot in SPOTS:
		if target.distance_to(spot) < 0.8:
			target = spot
	var step := target - foot
	step.y = 0.0
	step = step.limit_length(DRAG_SPEED * delta)
	var candidate := foot + step
	for option in [candidate, Vector3(candidate.x, FLOOR_Y, foot.z), Vector3(foot.x, FLOOR_Y, candidate.z)]:
		if _is_free(option, player):
			_set_foot(option)
			return


## Is there room for the foot of the ladder at `at` (nothing solid there)?
func _is_free(at: Vector3, player: Player) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 1.5, WIDTH + 0.1)
	query.shape = box
	query.transform = Transform3D(Basis(), at + Vector3(0.0, 0.85, 0.0))
	query.exclude = [get_rid(), player.get_rid()]
	query.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
