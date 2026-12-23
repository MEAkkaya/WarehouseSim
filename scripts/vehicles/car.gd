class_name Car
extends Vehicle
## A car (sedan, SUV, ambulance: scenes/vehicles/car_*.tscn). E gets you in. W drives, S brakes and then reverses,
## A/D steer, Space is the handbrake (the tail steps out), V changes the view, Q or E gets you out.
##
## How it drives:
## - it turns like a car: only while rolling, round a wheelbase, less sharply the faster it goes, and never more than the
##   tyres can hold (`turn_grip`), so brake before corners,
## - the tyres drag the speed round with the nose; with the handbrake on they let go and the car slides,
## - rain makes it grip less,
## - hitting something shakes you but never hurts YOU: the car takes the damage (CarDamage: dents, a torn-off hood, smoke,
##   fire and finally an explosion), and street props (signs, lamps, hydrants, benches, bushes...) are smashed (Debris),
## - sliding (handbrake, or a hard turn) leaves black tyre marks (TyreMarks) and smoke from the rear wheels,
## - E / Q gets you out AT ONCE (see Player.request_exit_vehicle): fast = you fly off as a ragdoll,
## - deep water is no place for a car: you climb out and it rolls on and sinks (see Vehicle).
##
## Scene: four sphere shapes at the wheels (they ride up kerbs) and a box for the body; under `Visual` the `Chassis`
## (the model and the steering wheel, which lean a little), the four wheel nodes and the `Eye`.

@export_group("Looks")
## The body colour. Fully transparent keeps the model's own.
@export var paint: Color = Color(0, 0, 0, 0)
@export_group("Engine")
@export var max_speed: float = 24.0              ## m/s (24 = 86 km/h)
@export var reverse_speed: float = 6.0
@export var acceleration: float = 7.0            ## m/s² from a standstill; fades towards the top speed
@export var brake_deceleration: float = 14.0
@export var coast_deceleration: float = 1.6      ## with no key held
@export var air_drag: float = 0.0016             ## x speed²
@export_group("Steering")
@export var max_steer_degrees: float = 34.0      ## full lock, when slow
@export var fast_steer_degrees: float = 10.0     ## ...and at top speed
## Full lock for a car the traffic drives: it turns tighter than yours, so it keeps to its lane round a corner.
@export var ai_max_steer_degrees: float = 46.0
@export var steer_speed_degrees: float = 100.0
@export var steer_return_degrees: float = 190.0
@export var wheelbase: float = 2.71
@export var turn_grip: float = 10.0              ## m/s² sideways a dry road holds
@export var tyre_grip: float = 10.0              ## how fast a sideways slide dies out (per second)
@export_group("Handbrake (Space)")
@export var handbrake_grip: float = 1.4          ## what is left of `tyre_grip`
@export var handbrake_deceleration: float = 5.0
@export var handbrake_turning: float = 1.6       ## x the turning while it is pulled
@export_group("Feel")
@export var rain_grip_loss: float = 0.3
@export var lean_degrees: float = 2.2
@export_group("Driver (in Visual space, -z is the nose)")
@export var driver_hips: Vector3 = Vector3(-0.4, 0.56, 0.13)
@export var wheel_radius: float = 0.33
@export var foot_height: float = 0.33

const STEERING_RATIO := 6.0
## A car you do not own is locked. Once you have tried the door you may hold E this long to break in, and then hold W this long
## to hot-wire the engine.
const BREAK_SECONDS := 1.6
const HOTWIRE_SECONDS := 2.2

## Nothing saved: a car you broke into stays open and started until the world is loaded again.
var door_broken: bool = false
var hot_wired: bool = false
var engine_on: bool = true       ## false while you sit in a car you have not hot-wired yet
var _known_locked: bool = false  ## the player tried the door (forgotten when they walk away, see Interactor.remember)
var _hotwire: float = 0.0

var _steer: float = 0.0          # front wheels, radians, positive = right
var _yaw_rate: float = 0.0
var _spin: float = 0.0           # how far the wheels have rolled (radians)
var _lean := Vector2.ZERO        # x = nose up, y = leaning left
var _last_speed: float = 0.0
var _bump_wait: float = 0.0
var _braking: bool = false
var _pose := RiderPose.new()
var _engine_voice: AudioStreamPlayer3D = null
var _brake_materials: Array[StandardMaterial3D] = []
var _light_materials: Array[StandardMaterial3D] = []
var _headlights: Array[SpotLight3D] = []
var _lights_on: bool = false
var _beacons: Array[StandardMaterial3D] = []   # flash while someone drives (the ambulance)
var _flash: float = 0.0
var _damage: CarDamage = null
var _marks: TyreMarks = null
var _sliding: bool = false
var _slide_strength: float = 0.0
var _slide_smoke: Array[CPUParticles3D] = []
var _last_mark: Array[Vector3] = [Vector3.INF, Vector3.INF]

@onready var _chassis: Node3D = $Visual/Chassis
@onready var _front_wheels: Array[Node3D] = [$Visual/WheelFL, $Visual/WheelFR]
@onready var _rear_wheels: Array[Node3D] = [$Visual/WheelRL, $Visual/WheelRR]
@onready var _steering_wheel: Node3D = $Visual/Chassis/SteeringWheel/Spin


func _ready() -> void:
	super()
	instant_exit = true
	_damage = CarDamage.new()
	_damage.name = "Damage"
	add_child(_damage)
	_damage.attach_to(self, _chassis)
	_prepare_materials()
	_make_headlights()
	for wheel in _rear_wheels:
		var smoke := Fx.make({"one_shot": false, "amount": 22, "lifetime": 0.9, "direction": Vector3.UP, "spread": 35.0, "speed": [0.4, 1.2],
				"gravity": Vector3(0.0, 0.4, 0.0), "size": 0.5, "grow": true, "radius": 0.12, "damping": [0.3, 0.8], "color": Color(0.86, 0.86, 0.86, 0.4)})
		$Visual.add_child(smoke)
		smoke.position = wheel.position + Vector3(0.0, -wheel_radius + 0.08, 0.1)
		_slide_smoke.append(smoke)
	_engine_voice = AudioStreamPlayer3D.new()
	_engine_voice.stream = Cues.fetch(&"car_engine")
	_engine_voice.unit_size = 6.0
	add_child(_engine_voice)


## Own copies of the materials this car changes: its paint and its lamps.
func _prepare_materials() -> void:
	for node in _chassis.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		for i in mesh_instance.mesh.get_surface_count():
			var material := mesh_instance.mesh.surface_get_material(i) as StandardMaterial3D
			if material == null:
				continue
			var kind := material.resource_name
			var own: StandardMaterial3D = null
			if kind.ends_with("_paint"):
				own = material.duplicate() as StandardMaterial3D
				if paint.a > 0.0:
					own.albedo_color = paint
				_damage.register_paint(own)
			elif kind.ends_with("_taillight") or kind.ends_with("_headlight"):
				own = material.duplicate() as StandardMaterial3D
				own.emission = own.albedo_color
				own.emission_energy_multiplier = 1.6
				(_brake_materials if kind.ends_with("_taillight") else _light_materials).append(own)
			elif kind.contains("_beacon"):
				own = material.duplicate() as StandardMaterial3D
				own.emission = own.albedo_color
				own.emission_energy_multiplier = 2.4
				_beacons.append(own)
			if own != null:
				mesh_instance.set_surface_override_material(i, own)


# ------------------------------------------------------------------------------------------ interaction
func is_wrecked() -> bool:
	return _damage.wrecked or (_damage.health < _damage.max_health * 0.5 and _damage.hood_gone)


## A whole car again: dents, smoke, fire, soot gone.
func restore() -> void:
	_damage.repair()
	_on_recovered()


## A burnt-out wreck cannot be driven, and nobody takes a car somebody else is driving.
func can_interact(who: Node) -> bool:
	return not _damage.wrecked and not ai_driven and super(who)


## Cars you do not own are locked until you break in.
func is_locked() -> bool:
	return not door_broken and not Garage.is_owned_car(self)


func get_prompt(who: Node) -> String:
	if get_no_ride_place() != &"":
		return "Drag the %s out" % display_name
	if (who as Player).held != null:
		return "Drive the %s (put the box down first)" % display_name
	if _known_locked and is_locked():
		return "Locked - break the door"
	return "Drive the %s" % display_name


## Trying the door of a locked car tells you it is locked (see Interactor.remember); until then it looks like any other car.
func interact(who: Node) -> void:
	if get_no_ride_place() == &"" and is_locked():
		_known_locked = true
		(who as Player).interactor.remember(self)
		Cues.at(self, &"car_locked", 2.0)
		return
	super(who)


## How long E must be held for this (0 = a tap does it). See Player: once you know the car is locked, breaking the door is a hold.
func get_hold_time(_who: Node) -> float:
	return BREAK_SECONDS if _known_locked and is_locked() and get_no_ride_place() == &"" else 0.0


## The hold is over: the door is broken and you get in.
func hold_done(who: Node) -> void:
	door_broken = true
	_known_locked = false
	Cues.at(self, &"car_break_in", 4.0)
	(who as Player).enter_vehicle(self)


## The Interactor: the player walked away, so they do not know any more that it is locked.
func forget() -> void:
	_known_locked = false


# ------------------------------------------------------------------------------------------ hills
## Cars lie along the ground (a hill, a ramp): the model and the collision shapes tip together about the point on the
## ground under the car. The body itself stays upright, so steering and speed work as on the flat. Below TILT_MIN the
## ground counts as flat (kerbs and the like change nothing).
const TILT_MIN := 0.035      # about 2 degrees
const TILT_MAX := 0.6        # about 35 degrees
const AXLES := [Vector3(-0.7, 0.0, -1.38), Vector3(0.7, 0.0, -1.38), Vector3(-0.7, 0.0, 1.33), Vector3(0.7, 0.0, 1.33)]

var _tilt := Vector2.ZERO                  # pitch (nose up) and roll (right side up), radians
var _shape_rest: Dictionary = {}           # collision shape -> where it sits on flat ground


func _follow_ground(delta: float) -> void:
	if _damage.wrecked:
		return
	var wanted := _ground_tilt()
	if wanted == Vector2.ZERO and _tilt == Vector2.ZERO:
		return
	_tilt = _tilt.lerp(wanted, 1.0 - exp(-12.0 * delta))
	if wanted == Vector2.ZERO and _tilt.length() < 0.004:
		_tilt = Vector2.ZERO
	if _shape_rest.is_empty():
		for child in get_children():
			if child is CollisionShape3D:
				_shape_rest[child] = (child as CollisionShape3D).transform
	var lean := Basis.from_euler(Vector3(_tilt.x, 0.0, _tilt.y))
	visual.basis = lean
	for shape: CollisionShape3D in _shape_rest:
		shape.transform = Transform3D(lean, Vector3.ZERO) * (_shape_rest[shape] as Transform3D)


## The slope under the four wheels. While a wheel is over nothing (a drop, a jump) the car keeps the tilt it had.
func _ground_tilt() -> Vector2:
	var space := get_world_3d().direct_space_state
	var heights: Array[float] = []
	for axle: Vector3 in AXLES:
		var at := global_transform * axle
		var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.6, at + Vector3.DOWN * 1.6, 1, [get_rid()])
		var hit := space.intersect_ray(query)
		if hit.is_empty() or not (hit.collider is StaticBody3D) or (hit.normal as Vector3).y < 0.6 \
				or absf((hit.position as Vector3).y - global_position.y) > 1.2:
			return _tilt
		heights.append((hit.position as Vector3).y)
	var pitch := atan2((heights[0] + heights[1] - heights[2] - heights[3]) * 0.5, AXLES[2].z - AXLES[0].z)
	var roll := atan2((heights[1] + heights[3] - heights[0] - heights[2]) * 0.5, AXLES[1].x - AXLES[0].x)
	var tilt := Vector2(clampf(pitch, -TILT_MAX, TILT_MAX), clampf(roll, -TILT_MAX, TILT_MAX))
	return tilt if tilt.length() >= TILT_MIN else Vector2.ZERO


## (The outside camera looks along the slope too.)
func get_view_pitch() -> float:
	return _tilt.x


## Rolling on by itself, or settling where it was put down: it lies on the ground like a driven one.
func _update_parked_visual(delta: float) -> void:
	if not _settled:
		_follow_ground(delta)


# ------------------------------------------------------------------------------------------ driving
func _drive(delta: float) -> void:
	if not engine_on:
		_hot_wire(delta)
		throttle = 0.0   # (the pedal does nothing until the engine runs)
	var grip := 1.0 - rain_grip_loss * Weather.rain
	var forward := get_forward()
	var right := forward.cross(Vector3.UP)
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var along := flat.dot(forward)
	var side := flat.dot(right)
	var handbrake := jump_held
	_braking = handbrake or (throttle < 0.0 and along > 0.5) or (throttle > 0.0 and along < -0.5)
	if is_on_floor():
		if throttle > 0.0:
			if along < -0.5:
				along = move_toward(along, 0.0, brake_deceleration * grip * delta)
			else:
				var fade := 1.0 - pow(clampf(along / max_speed, 0.0, 1.0), 2.0)
				along += acceleration * _damage.get_power() * fade * throttle * delta
		elif throttle < 0.0:
			if along > 0.5:
				along = move_toward(along, 0.0, brake_deceleration * grip * -throttle * delta)
			else:
				along = move_toward(along, -reverse_speed, acceleration * 0.6 * -throttle * delta)
		else:
			along = move_toward(along, 0.0, coast_deceleration * delta)
		along -= along * absf(along) * air_drag * delta
		if handbrake:
			along = move_toward(along, 0.0, handbrake_deceleration * grip * delta)
	# the front wheels follow A / D, less far the faster you go
	var full := ai_max_steer_degrees if ai_driven and rider == null else max_steer_degrees
	var lock := deg_to_rad(lerpf(full, fast_steer_degrees, clampf(absf(along) / max_speed * 1.4, 0.0, 1.0)))
	var wanted := steer_input * lock
	var turning_back := absf(wanted) < absf(_steer) or wanted * _steer < 0.0
	_steer = move_toward(_steer, wanted, deg_to_rad(steer_return_degrees if turning_back else steer_speed_degrees) * delta)
	_yaw_rate = 0.0
	if is_on_floor() and absf(along) > 0.05:
		_yaw_rate = -along * tan(_steer) / wheelbase
		var most := turn_grip * grip / maxf(absf(along), 0.1)
		if handbrake:
			_yaw_rate *= handbrake_turning
			most *= handbrake_turning
		_yaw_rate = clampf(_yaw_rate, -most, most)
		rotation.y += _yaw_rate * delta
	# the speed is still where it was pointing: the tyres pull it round with the nose
	var moving := forward * along + right * side
	var nose := get_forward()
	var nose_right := nose.cross(Vector3.UP)
	along = moving.dot(nose)
	side = moving.dot(nose_right)
	if is_on_floor():
		_sliding = (handbrake and absf(along) > 4.0) or (absf(side) > 3.0 and absf(along) > 3.0)
		_slide_strength = clampf(maxf(absf(side) / 6.0, 0.5 if handbrake else 0.0), 0.0, 1.0)
		side *= exp(-(handbrake_grip if handbrake else tyre_grip) * grip * delta)
	else:
		_sliding = false
	velocity.x = nose.x * along + nose_right.x * side
	velocity.z = nose.z * along + nose_right.z * side
	velocity.y = 0.0 if is_on_floor() else velocity.y - _gravity * delta
	var before := Vector3(velocity.x, 0.0, velocity.z)
	move_and_slide()
	_feel_impacts(before, delta)
	speed = Vector3(velocity.x, 0.0, velocity.z).dot(get_forward())
	_follow_ground(delta)


## Holding W with a stranger's car under you: the wires are twisted together, then the engine starts.
func _hot_wire(delta: float) -> void:
	if throttle > 0.0:
		_hotwire += delta
	else:
		_hotwire = maxf(_hotwire - delta * 2.0, 0.0)
	if _hotwire >= HOTWIRE_SECONDS:
		_hotwire = 0.0
		engine_on = true
		hot_wired = true
		Cues.at(self, &"car_start", 2.0)
	if is_instance_valid(rider):
		rider.hud.set_hold_progress(_hotwire / HOTWIRE_SECONDS if _hotwire > 0.0 else -1.0)


## Something got in the way this frame: street props break, anything solid shakes the car and dents it. The DRIVER is never hurt.
## Struck by a weapon or a golf ball: a dent where it landed and `cost` off its health. `force` (m/s) sets the dent.
func take_blow(point: Vector3, normal: Vector3, force: float, cost: float) -> void:
	if _damage != null:
		_damage.hit_prop(point, normal, force, cost)


func _feel_impacts(before: Vector3, delta: float) -> void:
	_bump_wait -= delta
	var worst := 0.0
	var away := Vector3.ZERO
	var worst_point := Vector3.ZERO
	var worst_normal := Vector3.ZERO
	var plowed := 0.0
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		var normal := collision.get_normal()
		if normal.y > 0.6 or collision.get_collider() is RigidBody3D:
			continue
		var flat_normal := Vector3(normal.x, 0.0, normal.z)
		var into := -before.dot(flat_normal)
		var thing := _smash_target(collision)
		if thing != null and not thing.broken and into >= thing.min_speed:
			Debris.smash(thing, before, collision.get_position())
			_damage.hit_prop(collision.get_position(), normal, into, thing.damage)
			Stats.add(&"props_smashed")
			plowed = maxf(plowed, thing.resistance)
			continue
		if into > worst:
			worst = into
			away = flat_normal
			worst_point = collision.get_position()
			worst_normal = normal
	if plowed > 0.0 and worst < 2.5:
		velocity.x = before.x * (1.0 - plowed)   # (it ploughs on through, a little slower)
		velocity.z = before.z * (1.0 - plowed)
	if worst < 2.5 or _bump_wait > 0.0:
		return
	_bump_wait = 0.4
	Cues.at(self, &"car_crash", clampf(worst - 10.0, -10.0, 4.0))
	if rider != null:
		rider.add_shake(clampf(worst * 0.08, 0.2, 1.4), 0.5)
	_damage.hit(worst_point, worst_normal, worst)
	if worst > 5.0:
		velocity += away * worst * 0.12


## The smashable thing this collision hit (a Smashable on the shape, see Breakable / TownScenery), or null.
func _smash_target(collision: KinematicCollision3D) -> Smashable:
	var body := collision.get_collider() as CollisionObject3D
	if body == null:
		return null
	var owner_id := body.shape_find_owner(collision.get_collider_shape_index())
	if owner_id < 0:
		return null
	var shape_node := body.shape_owner_get_owner(owner_id)
	if shape_node != null and shape_node.has_meta(&"smash"):
		return shape_node.get_meta(&"smash") as Smashable
	return null


# ------------------------------------------------------------------------------------------ looks and sound
func animate(delta: float) -> void:
	if delta <= 0.0:
		return
	_update_slide(delta)
	if rider == null and speed == 0.0 and _steer == 0.0 and _lean.length_squared() < 0.000001:
		return   # (a parked car costs nothing: the town is full of them)
	_spin = wrapf(_spin - speed / wheel_radius * delta, -PI, PI)
	if rider == null:
		_steer = move_toward(_steer, 0.0, delta)
		_yaw_rate = 0.0
		_braking = false
	var roll := Basis(Vector3.RIGHT, _spin)
	for wheel in _front_wheels:
		wheel.basis = Basis(Vector3.UP, -_steer) * roll
	for wheel in _rear_wheels:
		wheel.basis = roll
	_steering_wheel.rotation.z = -_steer * STEERING_RATIO
	# the body leans out of turns and pitches with the pedals
	var push := clampf((speed - _last_speed) / maxf(delta, 0.001) / 10.0, -1.0, 1.0) if rider != null else 0.0
	_last_speed = speed
	var sideways := clampf(-_yaw_rate * speed / turn_grip, -1.0, 1.0)
	_lean = _lean.lerp(Vector2(push * 0.6, sideways) * deg_to_rad(lean_degrees), 1.0 - exp(-7.0 * delta))
	_chassis.rotation = Vector3(_lean.x, 0.0, _lean.y)
	for material in _brake_materials:
		material.emission_enabled = _braking
	_update_headlights()
	# red and blue take turns
	_flash = fmod(_flash + delta, 0.5)
	for material in _beacons:
		material.emission_enabled = ((rider != null and engine_on) or ai_driven) and (_flash < 0.25) == material.resource_name.contains("_red")
	_update_engine_sound()


## Tyre marks and smoke from the rear wheels while the car slides.
func _update_slide(_delta: float) -> void:
	var active := _sliding and rider != null and is_on_floor()
	for smoke in _slide_smoke:
		smoke.emitting = active
	if not active:
		_last_mark = [Vector3.INF, Vector3.INF]
		return
	if not is_instance_valid(_marks):
		_marks = TyreMarks.fetch(self)
	var heading := Vector3(velocity.x, 0.0, velocity.z)
	for i in _rear_wheels.size():
		var spot := _rear_wheels[i].global_position - Vector3.UP * wheel_radius
		if _last_mark[i] == Vector3.INF or spot.distance_to(_last_mark[i]) > 0.45:
			var stroke_heading := heading if _last_mark[i] == Vector3.INF else spot - _last_mark[i]
			stroke_heading.y = 0.0
			_marks.stamp(spot, stroke_heading if stroke_heading.length() > 0.05 else heading, 0.3, 0.8, 0.35 + 0.65 * _slide_strength)
			_last_mark[i] = spot


func _update_engine_sound() -> void:
	if _engine_voice.stream == null:
		return
	if rider == null or not engine_on:
		_engine_voice.stop()
		return
	var effort := clampf(absf(speed) / max_speed, 0.0, 1.0)
	_engine_voice.pitch_scale = 0.7 + effort * 1.1 + absf(throttle) * 0.15
	_engine_voice.volume_db = -10.0 + absf(throttle) * 4.0 + effort * 3.0
	if not _engine_voice.playing:
		_engine_voice.play()


func _process(delta: float) -> void:
	super(delta)
	_damage.process(delta)


func _on_mounted() -> void:
	engine_on = hot_wired or Garage.is_owned_car(self)
	_hotwire = 0.0
	_steer = 0.0
	_last_speed = 0.0
	Cues.at(self, &"car_door")


## Two spot lights at the nose (a car in the dark, in rain or in fog that somebody drives lights up the road).
func _make_headlights() -> void:
	var box := _damage.get_front_box()
	for side in [-1.0, 1.0]:
		var light := SpotLight3D.new()
		light.spot_range = 26.0
		light.spot_angle = 34.0
		light.spot_attenuation = 0.8
		light.light_energy = 3.2
		light.light_color = Color(1.0, 0.95, 0.8)
		light.shadow_enabled = false
		light.visible = false
		light.position = Vector3(box.get_center().x + side * box.size.x * 0.32, box.get_center().y, box.position.z - 0.05)
		light.rotation_degrees = Vector3(-4.0, 0.0, 0.0)
		_chassis.add_child(light)
		_headlights.append(light)


func _update_headlights() -> void:
	var dark := GameState.get_sun_height() < 0.22 or Weather.rain > 0.3 or Weather.fog > 0.3
	var on := ((rider != null and engine_on) or ai_driven) and not _damage.wrecked
	_lights_on = on
	for material in _light_materials:
		material.emission_enabled = on
	var lit := on and dark
	for light in _headlights:
		light.visible = lit


func _on_dismounted() -> void:
	_hotwire = 0.0
	var player := get_tree().get_first_node_in_group("players") as Player
	if player != null:
		player.hud.set_hold_progress(-1.0)
	_braking = false
	_sliding = false
	for smoke in _slide_smoke:
		smoke.emitting = false
	for material in _light_materials:
		material.emission_enabled = false
	for light in _headlights:
		light.visible = false
	for material in _brake_materials:
		material.emission_enabled = false
	for material in _beacons:
		material.emission_enabled = false
	if _engine_voice.playing:
		_engine_voice.stop()
	Cues.at(self, &"car_door")


## The driver: sitting back, hands on the wheel (they follow it a little), feet by the pedals.
func get_rider_pose() -> RiderPose:
	var wheel := ($Visual/Chassis/SteeringWheel as Node3D).position
	var turn := clampf(-_steer * STEERING_RATIO, -0.7, 0.7)
	_pose.hips = driver_hips
	_pose.pelvis_lean = -0.2
	_pose.spine_lean = -0.05
	_pose.head_lean = 0.05
	_pose.left_hand = wheel + Vector3(-cos(turn), -sin(turn), 0.0) * 0.18 + Vector3(0.0, 0.02, 0.03)
	_pose.right_hand = wheel + Vector3(cos(turn), sin(turn), 0.0) * 0.18 + Vector3(0.0, 0.02, 0.03)
	_pose.left_foot = Vector3(driver_hips.x - 0.11, foot_height, wheel.z - 0.22)
	_pose.right_foot = Vector3(driver_hips.x + 0.11, foot_height, wheel.z - 0.27)
	_pose.facing = 0.0
	return _pose


## Seated in a car the shoulders stay where they are, or the hands would not reach the wheel.
func get_first_person_shoulders() -> Vector3:
	return Vector3(0.02, -0.04, 0.0)


func get_view_fov_boost() -> float:
	return 10.0 * smoothstep(6.0, max_speed, speed)


func get_hints() -> PackedStringArray:
	return PackedStringArray([
		"%d km/h%s" % [roundi(absf(speed) * 3.6), "  (wet road)" if Weather.rain > 0.3 else ""],
		"[W] Drive" if engine_on else "[Hold W] Hot-wire",
		"[S] Brake, then reverse",
		"[A] [D] Steer",
		"[Space] Handbrake",
		"[V] Change view",
		"[E] / [Q] Get out",
	])


func _get_loose_friction() -> float:
	return 2.5
