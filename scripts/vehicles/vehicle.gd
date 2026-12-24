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

## Places you cannot ride into (deep water; add more in `get_no_ride_place`): you are put off where you are and the
## vehicle goes on by itself with the speed it had ("loose"). In water it slows, sinks and lies on the bottom; E on it
## drags it out if you can reach it, otherwise it turns up on the shore again after a while.

signal rider_changed(rider: Player)

## Name shown in the prompt and in notices.
@export var display_name: String = "vehicle"
## Key in the save file (empty = the node's name). Give two vehicles with the same node name different ids.
@export var vehicle_id: StringName = &""
## Not empty: it is this item (data/items, whose `vehicle_scene` is this scene): the save lists it among the things
## that are not part of the world scene, and if `pocketable`, left click puts it in your hotbar.
@export var item_id: StringName = &""
## False: it has an item (you bought it) but is too big for a pocket.
@export var pocketable: bool = true
## False: the warehouse lobby makes you get off.
@export var allowed_at_work: bool = false
## What a hit costs a person: health per m/s above `HIT_SOFT_SPEED` (a car 3.5, a truck or ambulance more, a bicycle or board little).
@export var person_damage: float = 3.5
## False: it can knock people down but never kill them (a bicycle, a skateboard).
@export var lethal_to_people: bool = true
## What the vehicle hits while ridden: 1 = the world, 8 = the "no bikes" barrier at the warehouse door.
## Q / E gets you off at once instead of braking first (cars). Faster than `ragdoll_exit_speed` (m/s) you fly off as a ragdoll.
@export var instant_exit: bool = false
@export var ragdoll_exit_speed: float = 7.0
@export_flags_3d_physics var ride_collision_mask: int = 1 | 8
## Where the rider may step off, tried in this order (vehicle space: -x left, -z forward).
@export var exit_offsets: Array[Vector3] = [Vector3(-0.85, 0.0, 0.1), Vector3(0.85, 0.0, 0.1), Vector3(0.0, 0.0, 1.5), Vector3(0.0, 0.0, -1.5)]
## How far the camera sits behind in the third-person view, and the height it circles around.
@export var chase_distance: float = 3.3
@export var chase_height: float = 1.35
## How quickly the view turns after the vehicle (higher = stuck to it, lower = it swings under you / lags behind).
@export var view_follow: float = 18.0          ## through the rider's eyes
## True: you get on seeing yourself from behind (V changes it, and it stays as you left it).
@export var chase_view: bool = false
@export var chase_follow: float = 8.5          ## the camera behind (low = the vehicle swings across the view in turns)
@export_group("In water")
@export var ride_water_depth: float = 0.3       ## deeper than this at the wheels and you cannot ride
@export var water_drag: float = 1.1             ## how hard the water brakes it (per m/s, fully under)
@export var sink_speed: float = 0.55            ## m/s downwards
@export var sunk_return_seconds: float = 30.0   ## on the bottom this long, it turns up on the shore again

@onready var visual: Node3D = $Visual

var rider: Player = null
## Somebody is in it or on it (the player, or a driver): traffic queues behind it and gives way to it. Without anybody (parked,
## left behind, a bike or a board lying about) it is something to steer round.
func is_occupied() -> bool:
	return rider != null or ai_driven


## Driven by a CarDriver (the town traffic): it moves itself, so it does not park.
var ai_driven: bool = false
## Made by the traffic / the ambulance for a while: not saved, nothing you own (the Garage and SaveGame skip it).
var transient: bool = false
## It stands where the save says it was left (set in _ready): whoever makes it leaves it there.
var from_save: bool = false
## True: made from an item (put down, thrown, or restored from a save), not part of the world scene.
var from_item: bool = false
## The controls, set by the rider: throttle -1 (brake / back) .. 1, steer_input -1 (left) .. 1 (right).
var throttle: float = 0.0
var steer_input: float = 0.0
var boost: bool = false
var lift: bool = false      # pull the front up (a wheelie), for those that can
var jump_held: bool = false # the jump key, for those that can
var crouch_held: bool = false # the crouch key, for those that can
## Energy the rider has put in since it was last taken (pedalling hard, hopping...).
var exertion: float = 0.0
## Signed speed along the vehicle's nose (m/s, negative = backwards).
var speed: float = 0.0

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _settled: bool = false
var _home: Transform3D
var _ride_shapes: Array[CollisionShape3D] = []
var _footprint := Rect2()
var _parked_shapes: Dictionary = {}     # "Parked..." shape -> where it sits relative to the visual
var _parked_active: bool = false
var _loose: bool = false             # going on by itself after you were put off
var _dry_spot: Transform3D           # the last good ground: where it is put back after sinking
var _dry_wait: float = 0.0
var _sunk_time: float = 0.0
var _depth: float = 0.0              # how deep in the water, last frame
var _ripple_wait: float = 0.0
var _left_by: Player = null          # still on top of us: no bumping into each other until apart
var _left_time: float = 0.0


func _ready() -> void:
	if item_id != &"" and not from_item and SaveGame.pending_item_vehicles != null:
		queue_free()   # (the save says where such things are: see SaveGame.restore_world)
	else:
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
		from_save = true
		global_position = Vector3(float(saved[0]), float(saved[1]), float(saved[2]))
		rotation = Vector3(0.0, float(saved[3]), 0.0)
		reset_physics_interpolation()
	_dry_spot = global_transform


# ------------------------------------------------------------------------------------------ interaction (see Interactor)
func can_interact(who: Node) -> bool:
	var player := who as Player
	return player != null and rider == null and player.vehicle == null and not player.frozen and not GameState.on_shift


func get_prompt(who: Node) -> String:
	if get_no_ride_place() != &"":
		return "Drag the %s out" % display_name
	if (who as Player).held != null:
		return "Ride the %s (put the box down first)" % display_name
	return "Ride the %s" % display_name


func interact(who: Node) -> void:
	if get_no_ride_place() != &"":
		Cues.at(who as Node3D, &"plop", 2.0, 0.7)
		recover()
		return
	(who as Player).enter_vehicle(self)


## What left click does with it ("" = nothing). See Interactor.
func get_click_prompt(who: Node) -> String:
	var player := who as Player
	return "Pick up" if player != null and can_pick_up(player) else ""


# ------------------------------------------------------------------------------------------ as an item
func can_pick_up(who: Player) -> bool:
	return item_id != &"" and pocketable and rider == null and not is_queued_for_deletion() and who.vehicle == null \
			and who.carried == null and not who.frozen and who.inventory.has_room()


## Into `who`'s hotbar: it is gone from the world until it is put down again.
func pick_up(who: Player) -> void:
	var item := ItemCatalog.find(String(item_id))
	if item == null or not can_pick_up(who):
		return
	_forget_left_by()
	remove_from_group("vehicles")
	queue_free()
	who.inventory.add(InventoryEntry.make_item(item, null))


## The vehicle of `item`, standing at `at` with its nose along `yaw`.
static func spawn_from_item(item: ItemData, parent: Node, at: Vector3, yaw: float) -> Vehicle:
	var made := (load(item.vehicle_scene) as PackedScene).instantiate() as Vehicle
	made.from_item = true
	made.position = at
	made.rotation = Vector3(0.0, yaw, 0.0)
	parent.add_child(made, true)
	made.global_position = at
	made.reset_physics_interpolation()
	return made


## Thrown by `from` with `with` (m/s): it flies, comes down and goes on by itself.
func launch(from: Player, with: Vector3) -> void:
	var flat := Vector3(with.x, 0.0, with.z)
	if flat.length() > 0.2:
		rotation.y = atan2(-flat.x, -flat.z)
	speed = minf(flat.length(), 7.0)
	velocity = get_forward() * speed + Vector3.UP * with.y
	cast_off(from)
	_dry_spot = Transform3D(Basis(Vector3.UP, rotation.y + PI), from.global_position + Vector3.UP * 0.1)


# ------------------------------------------------------------------------------------------ rider
## Called by Player.enter_vehicle.
func mount(who: Player) -> void:
	rider = who
	collision_mask = ride_collision_mask
	speed = 0.0
	velocity = Vector3.ZERO
	_settled = false
	_loose = false
	_sunk_time = 0.0
	_forget_left_by()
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
	jump_held = false
	crouch_held = false


# ------------------------------------------------------------------------------------------ where you cannot ride
## &"" = you may ride here, else what is wrong with the place. A new kind of place is one more line here.
func get_no_ride_place() -> StringName:
	if Water.depth_at(global_position) > ride_water_depth:
		return &"water"
	return &""


## The rider has just been put off in such a place (after `dismount`): carry on with the speed it had.
func cast_off(from: Player) -> void:
	_loose = true
	_settled = false
	_use_parked_shapes(false)
	collision_mask = ride_collision_mask
	_left_by = from
	_left_time = 0.0
	add_collision_exception_with(from)
	from.add_collision_exception_with(self)
	if Water.depth_at(global_position) > 0.0:
		Water.splash(get_parent(), global_position, clampf(absf(speed) / 8.0, 0.3, 1.2))
	_on_cast_off()


func is_loose() -> bool:
	return _loose


## Puts it at `xf` standing still (the active car coming back to the door, a traffic car at its start).
func place_at(xf: Transform3D) -> void:
	_dry_spot = xf
	recover()


## Knocked by something nearby (an explosion): it rolls on along its own heading by the part of `push` (m/s) that points
## that way, and bounces up on its tyres (`hop`) with nobody having got off it.
func nudge(push: Vector3, height: float) -> void:
	if rider == null:
		_loose = true
		_settled = false
		_use_parked_shapes(false)
		collision_mask = ride_collision_mask
		speed += push.dot(get_forward())
	hop(height, 0.18 * height)


## A bounce of the whole model (`height` m up and back with two smaller bounces; tilted by up to `tilt` radians).
func hop(height: float, tilt: float) -> void:
	var tween := create_tween()
	var lean := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * tilt
	tween.set_parallel(true)
	tween.tween_property(visual, "position:y", height, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(visual, "rotation", lean, 0.28)
	tween.chain().tween_property(visual, "position:y", 0.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_property(visual, "position:y", height * 0.25, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.chain().tween_property(visual, "position:y", 0.0, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(visual, "rotation", -lean * 0.3, 0.3)
	tween.chain().tween_property(visual, "rotation", Vector3.ZERO, 0.3)


## Puts it back on the last good ground (out of the lake).
func recover() -> void:
	global_transform = _dry_spot
	velocity = Vector3.ZERO
	speed = 0.0
	_loose = false
	_settled = false
	_sunk_time = 0.0
	_depth = 0.0
	collision_mask = 1
	_use_parked_shapes(false)
	_on_recovered()
	reset_physics_interpolation()


func _forget_left_by() -> void:
	if is_instance_valid(_left_by):
		remove_collision_exception_with(_left_by)
		_left_by.remove_collision_exception_with(self)
	_left_by = null


## One physics frame with a rider on (called by the rider, after setting the controls).
func simulate(delta: float) -> void:
	_drive(delta)
	_dry_wait -= delta
	if _dry_wait <= 0.0 and rider != null and is_on_floor() \
			and not Water.is_water(Vector2(global_position.x, global_position.z), -0.15):
		_dry_wait = 0.4
		_dry_spot = Transform3D(Basis(Vector3.UP, rotation.y + PI), global_position)   # (facing away from where it went)


func _physics_process(delta: float) -> void:
	if rider == null and not ai_driven:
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
	if _left_by != null:
		_left_time += delta
		var apart := _left_by.global_position - global_position
		if Vector2(apart.x, apart.z).length() > 1.6 or _left_time > 4.0:
			_forget_left_by()
	_update_in_water(delta)
	_update_parked_visual(delta)
	if _settled:
		if _parked_active:
			_follow_model()
		return
	if _loose or _depth > 0.0:
		_roll_loose(delta)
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


## Going on by itself: it keeps its speed, less what the ground or the water takes, and sinks in deep water.
func _roll_loose(delta: float) -> void:
	var wet := clampf(_depth / 0.7, 0.0, 1.0)
	var down := is_on_floor()
	var forward := get_forward()
	var friction := _get_loose_friction() * (1.0 - 0.6 * wet) if down else 0.0   # (in water it half floats)
	speed = move_toward(speed, 0.0, (friction + wet * (0.6 + water_drag * absf(speed))) * delta)
	if down and wet == 0.0 and _rolls_on_slopes():
		var normal := get_floor_normal()
		speed += _gravity * (normal.x * forward.x + normal.z * forward.z) * delta
	velocity.x = forward.x * speed
	velocity.z = forward.z * speed
	if _depth > ride_water_depth:   # the water breaks the fall, then it goes down steadily
		velocity.y = lerpf(velocity.y, -sink_speed, 1.0 - exp(-5.0 * delta))
	else:
		velocity.y = 0.0 if down else velocity.y - _gravity * delta
	var before := speed
	move_and_slide()
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		var normal := collision.get_normal()
		if normal.y > 0.6 or collision.get_collider() is RigidBody3D:
			continue
		if -(forward * signf(before)).dot(normal) > 0.5:
			speed = -before * 0.15    # clonk: it bounces back a little
			break
	if is_on_floor() and absf(speed) < 0.05 and (_is_loose_done() or not _loose):
		speed = 0.0
		velocity = Vector3.ZERO
		_loose = false
		_settled = true
		_use_parked_shapes(true)


## Splashes and bubbles, and the clock that brings a sunken vehicle back.
func _update_in_water(delta: float) -> void:
	var depth := Water.depth_at(global_position)
	if depth > 0.05 and _depth <= 0.05:
		Water.splash(get_parent(), global_position, clampf(0.3 + absf(speed) / 10.0 - velocity.y / 10.0, 0.3, 1.3))
		Cues.at(self, &"plop", 4.0, 0.6)
	_depth = depth
	if depth <= 0.05:
		_sunk_time = 0.0
		return
	var sinking := not _settled
	_sunk_time = 0.0 if sinking or depth <= ride_water_depth else _sunk_time + delta
	_ripple_wait -= delta
	if _ripple_wait <= 0.0 and (sinking or _sunk_time < 6.0):   # bubbles coming up
		_ripple_wait = 0.22 if sinking else 0.7
		var spread := Vector3(randf_range(-0.5, 0.5), 0.0, randf_range(-0.5, 0.5))
		Water.ripple(get_parent(), global_position + spread, randf_range(0.15, 0.6), 1.0)
	if _sunk_time > sunk_return_seconds:
		recover()   # (somebody fished it out)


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


## The ground it covers, from the shapes it rides with: x across, y along its own +Z (the nose is at -Z).
func get_footprint() -> Rect2:
	if _footprint.size == Vector2.ZERO:
		var first := true
		for shape: CollisionShape3D in _ride_shapes:
			var half := Vector3.ZERO
			var form := shape.shape
			if form is BoxShape3D:
				half = (form as BoxShape3D).size * 0.5
			elif form is CapsuleShape3D:
				half = Vector3((form as CapsuleShape3D).radius, (form as CapsuleShape3D).height * 0.5, (form as CapsuleShape3D).radius)
			elif form is CylinderShape3D:
				half = Vector3((form as CylinderShape3D).radius, (form as CylinderShape3D).height * 0.5, (form as CylinderShape3D).radius)
			elif form is SphereShape3D:
				half = Vector3.ONE * (form as SphereShape3D).radius
			else:
				continue
			var box: AABB = shape.transform * AABB(-half, half * 2.0)
			var flat := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
			_footprint = flat if first else _footprint.merge(flat)
			first = false
	return _footprint


## Below this speed (m/s) a touch costs nothing.
const HIT_SOFT_SPEED := 3.0


## The health it takes off a person it runs into now: by speed and by what kind of vehicle it is.
func person_hit_damage() -> float:
	return maxf(0.0, absf(speed) - HIT_SOFT_SPEED) * person_damage


## Does it run into somebody standing at `person` now, or within `lead` seconds at this speed? `reach` is their half width.
func strikes(person: Vector3, reach: float, lead: float) -> bool:
	var local := Basis(Vector3.UP, rotation.y).inverse() * (person - global_position)
	if absf(local.y) > 2.0:
		return false
	var area := get_footprint().grow(reach)
	var ahead := speed * lead
	if ahead > 0.0:
		area = area.grow_side(SIDE_TOP, ahead)   # (towards -Z)
	else:
		area = area.grow_side(SIDE_BOTTOM, -ahead)
	return area.has_point(Vector2(local.x, local.z))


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


## [x, y, z, yaw]  (in the lake: where it would be put back)
func get_save_data() -> Array:
	var at := global_transform if get_no_ride_place() == &"" else _dry_spot
	return [at.origin.x, at.origin.y, at.origin.z, at.basis.get_euler().y]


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


## Going on by itself: how fast the ground stops it (m/s²), whether slopes still push it, and whether it has come to
## the end of that (fallen over).
func _get_loose_friction() -> float:
	return 3.0


func _rolls_on_slopes() -> bool:
	return true


func _is_loose_done() -> bool:
	return true


func _on_cast_off() -> void:
	pass


func _on_recovered() -> void:
	pass


## The first-person camera, in the space of `visual`.
func take_exertion() -> float:
	var spent := exertion
	exertion = 0.0
	return spent


func get_eye_position() -> Vector3:
	var eye := visual.get_node_or_null("Eye") as Node3D
	return eye.position if eye != null else Vector3(0.0, 1.5, 0.0)


## Through your own eyes the shoulders are pushed out of the way (RiderPose.shoulder_shift): by this much.
func get_first_person_shoulders() -> Vector3:
	return Vector3(0.08, -0.18, 0.2)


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


## Less than 1: the view takes its time coming round after the vehicle (for a moment).
func get_view_follow_scale() -> float:
	return 1.0


## Extra field of view in degrees (the feeling of speed).
func get_view_fov_boost() -> float:
	return 0.0


## The lines shown on the left side of the screen while riding.
func get_hints() -> PackedStringArray:
	return PackedStringArray(["[Q] Get off the %s" % display_name])
