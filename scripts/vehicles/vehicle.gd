class_name Vehicle
extends CharacterBody3D
## Base class of everything you can get on or into (the bicycle now; scooters and cars later).
##
## Who does what:
## - the VEHICLE moves itself (it is the CharacterBody3D), decides how it handles, animates its own model and says where
##   the rider sits and sees from,
## - the PLAYER reads the input, gives it to the vehicle (`throttle`, `steer_input`, `boost`), calls `simulate()` every
##   physics frame and `animate()` every rendered frame, and puts its camera and body where the vehicle says.
##
## A new vehicle is a subclass that overrides the "virtual" methods at the bottom (`_drive`, `animate`, `get_eye_position`,
## `get_rider_pose`, `get_hints`...) and a scene with this layout:
##   Vehicle (CharacterBody3D, the subclass script)
##   ├─ CollisionShape3D(s)       <- direct children: what it rides with (they stay upright)
##   ├─ Parked...(CollisionShape3D), optional: direct children named "Parked..." that hug the model; once it stands (or
##   │                               lies) still they replace the others and lean / fall WITH the model
##   └─ Visual (Node3D)           <- everything you see; it leans and pitches, the body does not
##      ├─ Model
##      └─ Eye (Marker3D)         <- first-person camera

signal rider_changed(rider: Player)

## Name shown in the prompt and in notices.
@export var display_name: String = "vehicle"
## Key in the save file (empty = the node's name). Give two vehicles with the same node name different ids.
@export var vehicle_id: StringName = &""
## False: the warehouse lobby makes you get off.
@export var allowed_at_work: bool = false
## What the vehicle hits while ridden: 1 = the world, 8 = the "no bikes" barrier at the warehouse door.
@export_flags_3d_physics var ride_collision_mask: int = 1 | 8
## Where the rider may step off, tried in this order (vehicle space: -x left, -z forward).
@export var exit_offsets: Array[Vector3] = [Vector3(-0.85, 0.0, 0.1), Vector3(0.85, 0.0, 0.1), Vector3(0.0, 0.0, 1.5), Vector3(0.0, 0.0, -1.5)]
## How far the camera sits behind in the third-person view, and the height it circles around.
@export var chase_distance: float = 3.3
@export var chase_height: float = 1.35
## How quickly the view turns after the vehicle (higher = stuck to it, lower = it swings under you / lags behind).
@export var view_follow: float = 18.0          ## through the rider's eyes
@export var chase_follow: float = 5.5          ## the camera behind

@onready var visual: Node3D = $Visual

var rider: Player = null
## The controls, set by the rider: throttle -1 (brake / back) .. 1, steer_input -1 (left) .. 1 (right).
var throttle: float = 0.0
var steer_input: float = 0.0
var boost: bool = false
var lift: bool = false      # pull the front up (a wheelie), for those that can
## Signed speed along the vehicle's nose (m/s, negative = backwards).
var speed: float = 0.0

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _settled: bool = false
var _home: Transform3D
var _ride_shapes: Array[CollisionShape3D] = []
var _parked_shapes: Dictionary = {}     # "Parked..." shape -> where it sits relative to the visual
var _parked_active: bool = false


func _ready() -> void:
	add_to_group("vehicles")
	_home = global_transform
	for child in get_children():
		var shape := child as CollisionShape3D
		if shape == null:
			continue
		if shape.name.begins_with("Parked"):
			_parked_shapes[shape] = visual.transform.affine_inverse() * shape.transform
		else:
			_ride_shapes.append(shape)
	_use_parked_shapes(false)
	var saved := SaveGame.take_pending_vehicle(get_save_id())
	if saved.size() == 4:
		global_position = Vector3(float(saved[0]), float(saved[1]), float(saved[2]))
		rotation = Vector3(0.0, float(saved[3]), 0.0)
		reset_physics_interpolation()


# ------------------------------------------------------------------------------------------ interaction (see Interactor)
func can_interact(who: Node) -> bool:
	var player := who as Player
	return player != null and rider == null and player.vehicle == null and not player.frozen and not GameState.on_shift


func get_prompt(_who: Node) -> String:
	return "Ride the %s" % display_name


func interact(who: Node) -> void:
	(who as Player).enter_vehicle(self)


# ------------------------------------------------------------------------------------------ rider
## Called by Player.enter_vehicle.
func mount(who: Player) -> void:
	rider = who
	collision_mask = ride_collision_mask
	speed = 0.0
	velocity = Vector3.ZERO
	_settled = false
	_use_parked_shapes(false)
	_clear_controls()
	_on_mounted()
	rider_changed.emit(rider)


## Called by Player.exit_vehicle.
func dismount() -> void:
	rider = null
	collision_mask = 1
	_clear_controls()
	_settled = false
	_use_parked_shapes(false)
	_on_dismounted()
	rider_changed.emit(null)


func _clear_controls() -> void:
	throttle = 0.0
	steer_input = 0.0
	boost = false
	lift = false


## One physics frame with a rider on (called by the rider, after setting the controls).
func simulate(delta: float) -> void:
	_drive(delta)


func _physics_process(delta: float) -> void:
	if rider == null:
		_park(delta)


func _process(delta: float) -> void:
	if rider == null:
		animate(delta)   # (with a rider, the Player calls it, so its body is posed after the vehicle moved)


## Nobody on it: it rolls out, falls to the ground and then costs nothing.
func _park(delta: float) -> void:
	if global_position.y < -20.0:   # (fell out of the world: back to where it started)
		global_transform = _home
		velocity = Vector3.ZERO
		speed = 0.0
		reset_physics_interpolation()
	_update_parked_visual(delta)
	if _settled:
		if _parked_active:
			_follow_model()
		return
	speed = move_toward(speed, 0.0, 6.0 * delta)
	var forward := get_forward()
	velocity.x = forward.x * speed
	velocity.z = forward.z * speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - _gravity * delta
	move_and_slide()
	_settled = is_on_floor() and absf(speed) < 0.01
	if _settled:
		_use_parked_shapes(true)   # (it no longer moves: the shapes may tip over with the model)


## Switches between the upright riding shapes and the ones that follow the model (if the scene has any).
func _use_parked_shapes(parked: bool) -> void:
	_parked_active = parked and not _parked_shapes.is_empty()
	for shape in _ride_shapes:
		shape.disabled = _parked_active
	for shape: CollisionShape3D in _parked_shapes:
		shape.disabled = not _parked_active
	if _parked_active:
		_follow_model()


func _follow_model() -> void:
	for shape: CollisionShape3D in _parked_shapes:
		var wanted: Transform3D = visual.transform * (_parked_shapes[shape] as Transform3D)
		if not shape.transform.is_equal_approx(wanted):
			shape.transform = wanted


## The direction the nose points (flat).
func get_forward() -> Vector3:
	return Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))


## A free spot next to the vehicle where the rider can stand (a Vector3), or null.
func find_exit_spot(who: Player) -> Variant:
	var space := get_world_3d().direct_space_state
	var skip: Array[RID] = [get_rid(), who.get_rid()]
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.33
	capsule.height = 1.75
	for offset in exit_offsets:
		var spot := global_position + Basis(Vector3.UP, rotation.y) * offset
		var down := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 1.0, spot + Vector3.DOWN * 1.2, 1, skip)
		var ground := space.intersect_ray(down)
		if ground.is_empty():
			continue
		spot.y = (ground.position as Vector3).y + 0.03
		var through := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.9, spot + Vector3.UP * 0.9, 1, skip)
		if not space.intersect_ray(through).is_empty():
			continue   # (a wall between us and the spot)
		var room := PhysicsShapeQueryParameters3D.new()
		room.shape = capsule
		room.transform = Transform3D(Basis(), spot + Vector3.UP * 0.92)
		room.collision_mask = 1
		room.exclude = skip
		if space.intersect_shape(room, 1).is_empty():
			return spot
	return null


# ------------------------------------------------------------------------------------------ saving
func get_save_id() -> StringName:
	return vehicle_id if vehicle_id != &"" else StringName(name)


## [x, y, z, yaw]
func get_save_data() -> Array:
	return [global_position.x, global_position.y, global_position.z, rotation.y]


# ------------------------------------------------------------------------------------------ to override
## Moves the vehicle one physics frame using the controls.
func _drive(delta: float) -> void:
	velocity.y = 0.0 if is_on_floor() else velocity.y - _gravity * delta
	move_and_slide()


## Moves the parts of the model (every rendered frame).
func animate(_delta: float) -> void:
	pass


func _on_mounted() -> void:
	pass


func _on_dismounted() -> void:
	pass


func _update_parked_visual(_delta: float) -> void:
	pass


## The first-person camera, in the space of `visual`.
func get_eye_position() -> Vector3:
	var eye := visual.get_node_or_null("Eye") as Node3D
	return eye.position if eye != null else Vector3(0.0, 1.5, 0.0)


## How the rider's body sits (null = the body is not shown, e.g. inside a closed cab).
func get_rider_pose() -> RiderPose:
	return null


## How far the camera should roll (radians, positive = to the right) and tilt with the ground (positive = nose up).
func get_view_roll() -> float:
	return 0.0


func get_view_pitch() -> float:
	return 0.0


## Height the outside camera is still behind by (the vehicle was just popped up onto something).
func get_view_lift() -> float:
	return 0.0


## Extra field of view in degrees (the feeling of speed).
func get_view_fov_boost() -> float:
	return 0.0


## The lines shown on the left side of the screen while riding.
func get_hints() -> PackedStringArray:
	return PackedStringArray(["[Q] Get off the %s" % display_name])
