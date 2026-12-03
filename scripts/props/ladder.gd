class_name Ladder
extends Interactable
## A long aluminium ladder-ramp: the backup way up to the second floor when the shelf staircase is too hard.
##
## It is a RAMP: leaning on the edge of the second floor it rises 3.7 m over 4.2 m (41 degrees), a walkable plank with rungs on it,
## and you simply walk up it (the player's floor angle is 45 degrees). It cannot be carried (5.6 m long, it does not go in the hotbar)
## and it lives in the cross aisle at the south end of the gap between the two halves of the second floor
## (WarehouseLayout.LADDER_X_MIN .. LADDER_X_MAX). HOLD the click while looking at it and it follows you along the aisle (it keeps
## 1.25 m ahead of you in the direction you face). Near one of the two lean spots (`SPOTS`) it snaps and leans on that half of the
## second floor; anywhere else it lies flat on the floor (you can step over it) with its top end pointing at the nearer half.

const RUN := 4.2                                ## how far the foot is from the edge it leans on
const RISE := 3.7                               ## from the floor to the top of the second floor
const Z := -29.2                                ## the cross aisle: the shelves start at -29.7, the supervisors walk at -28.73
const FLOOR_Y := 0.1
const WIDTH := 0.8
const THICK := 0.06                             ## the walking plank
const RUNG_GAP := 0.3
const HOLD_SECONDS := 0.22                      ## a click shorter than this does nothing, longer is a drag
const DRAG_SPEED := 5.0
const FOLLOW_DISTANCE := 1.25
const SNAP_DISTANCE := 0.9
## The x of the foot when it leans on the west half of the second floor, and on the east half.
const SPOTS: Array[float] = [WarehouseLayout.GAP_WEST_EDGE + RUN, WarehouseLayout.GAP_EAST_EDGE - RUN]

## Where it starts: 0 = flat on the floor, 1 = leaning on the west half of the second floor, 2 = the east half.
@export_range(0, 2) var start_lean: int = 1

## 0 = lying flat, 1 = leaning on the west edge, 2 = on the east edge.
var lean: int = 0
## The x of the foot (the lower end) and which way the top points (-1 = west, +1 = east).
var foot_x: float = 0.0
var side: float = -1.0

var _edges: Array[CollisionShape3D] = []   ## the low side rails (only while leaning: flat on the floor they would block your way)
var _grab: Player = null
var _grab_time: float = 0.0
var _dragging: bool = false

static var _metal: StandardMaterial3D = null
static var _rubber: StandardMaterial3D = null


## The length of the ladder (the rails).
static func rail_length() -> float:
	return sqrt(RUN * RUN + RISE * RISE)


static func lean_angle() -> float:
	return atan2(RISE, RUN)


func _ready() -> void:
	prompt_text = "Ladder"
	_build()
	if start_lean > 0:
		_set_foot(SPOTS[start_lean - 1])
	else:
		_set_foot(30.4)


func _build() -> void:
	if _metal == null:
		_metal = StandardMaterial3D.new()
		_metal.albedo_color = Color(0.78, 0.8, 0.83)
		_metal.metallic = 0.85
		_metal.roughness = 0.3
		_rubber = StandardMaterial3D.new()
		_rubber.albedo_color = Color(0.06, 0.06, 0.07)
		_rubber.roughness = 0.9
	var rail := rail_length()
	# (local +x runs up the ramp, local y is up from its walking surface, the surface is y = 0)
	for s in [-1.0, 1.0]:
		_box(Vector3(rail, 0.08, 0.06), Vector3(rail * 0.5, -0.02, s * (WIDTH * 0.5 - 0.03)), _metal)
		_box(Vector3(0.14, 0.05, 0.12), Vector3(0.02, -0.04, s * (WIDTH * 0.5 - 0.03)), _rubber)
	var x := 0.25
	while x < rail - 0.1:
		_box(Vector3(0.05, 0.035, WIDTH - 0.1), Vector3(x, -0.018, 0.0), _metal)
		x += RUNG_GAP
	# Collision: the plank you walk on and a low edge on each side so you do not slide off it. The shapes must be direct children of
	# the body (a shape under another node is ignored).
	var plank := CollisionShape3D.new()
	var plank_box := BoxShape3D.new()
	plank_box.size = Vector3(rail, THICK, WIDTH)
	plank.shape = plank_box
	plank.position = Vector3(rail * 0.5, -THICK * 0.5, 0.0)
	add_child(plank)
	for s in [-1.0, 1.0]:
		var edge := CollisionShape3D.new()
		var edge_box := BoxShape3D.new()
		edge_box.size = Vector3(rail, 0.12, 0.05)
		edge.shape = edge_box
		edge.position = Vector3(rail * 0.5, 0.05, s * (WIDTH * 0.5 - 0.025))
		add_child(edge)
		_edges.append(edge)


func _box(size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = at
	add_child(mesh)


## Is `world_point` on top of the ladder (so a player standing on it cannot grab it)?
func is_on_it(world_point: Vector3) -> bool:
	var p := to_local(world_point)
	return p.x > -0.2 and p.x < rail_length() + 0.2 and absf(p.z) < WIDTH * 0.5 + 0.15 and p.y > -0.3 and p.y < 1.2


func _set_foot(x: float) -> void:
	foot_x = x
	lean = 0
	for i in SPOTS.size():
		if absf(x - SPOTS[i]) < 0.05:
			lean = i + 1
	if lean > 0:
		side = -1.0 if lean == 1 else 1.0
	else:
		side = -1.0 if x < (SPOTS[0] + SPOTS[1]) * 0.5 else 1.0
	# (tilt about z first, then turn about y: the yaw of PI points the top at the west half)
	var yaw := PI if side < 0.0 else 0.0
	var angle := lean_angle() if lean > 0 else 0.0
	basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, angle)
	global_position = Vector3(x, FLOOR_Y + (0.0 if lean > 0 else THICK), Z)
	for edge in _edges:
		edge.set_deferred(&"disabled", lean == 0)


## Handled over and over, so it stays on the left mouse button (see Interactor).
func get_use_action() -> StringName:
	return &"interact"


# ----------------------------------------------------------------------------------------------------- interaction
func can_interact(who: Node) -> bool:
	var player := who as Player
	return player != null and not player.busy and player.carried == null and not player.frozen and not is_on_it(player.global_position)


func get_prompt(_who: Node) -> String:
	if lean > 0:
		return "Hold the click to drag the ladder (it is a ramp: just walk up it)"
	return "Hold the click to drag the ladder - lean it on the second floor's edge, then walk up it"


## Pressed: a hold (decided in _physics_process while the button is held) drags it.
func interact(who: Node) -> void:
	_grab = who as Player
	_grab_time = 0.0
	_dragging = false


func _physics_process(delta: float) -> void:
	if _grab == null:
		return
	if not is_instance_valid(_grab) or not Input.is_action_pressed("interact") or _grab.busy or _grab.frozen:
		if not _dragging and lean > 0 and is_instance_valid(_grab):
			GameState.notice.emit("Just walk up the ladder like a ramp. Hold the click to drag it.")
		_grab = null
		_dragging = false
		return
	_grab_time += delta
	if _grab_time >= HOLD_SECONDS:
		_dragging = true
		_drag(_grab, delta)


func _drag(player: Player, delta: float) -> void:
	var forward := -player.global_transform.basis.z
	forward.y = 0.0
	var ahead := 0.0
	if forward.length() > 0.01:
		ahead = forward.normalized().x * FOLLOW_DISTANCE
	var target := clampf(player.global_position.x + ahead, WarehouseLayout.LADDER_X_MIN, WarehouseLayout.LADDER_X_MAX)
	var nearest := 0 if absf(target - SPOTS[0]) <= absf(target - SPOTS[1]) else 1
	if absf(target - SPOTS[nearest]) < SNAP_DISTANCE:
		target = SPOTS[nearest]
	var step := clampf(target - foot_x, -DRAG_SPEED * delta, DRAG_SPEED * delta)
	if absf(step) < 0.0001:
		return
	var next := foot_x + step
	if _is_free(next, player):
		_set_foot(next)


## Is the floor free where the ladder would lie (flat) with its foot at `x`? (Nothing solid in the strip.)
func _is_free(x: float, player: Player) -> bool:
	var towards := -1.0 if x < (SPOTS[0] + SPOTS[1]) * 0.5 else 1.0
	var query := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(rail_length(), 0.8, WIDTH)
	query.shape = box
	query.transform = Transform3D(Basis(), Vector3(x + towards * rail_length() * 0.5, FLOOR_Y + 0.55, Z))
	query.exclude = [get_rid(), player.get_rid()]
	query.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
