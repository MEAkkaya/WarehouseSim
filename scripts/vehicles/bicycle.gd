class_name Bicycle
extends Vehicle
## Your bicycle. E gets you on. W pedals, S brakes (and walks it backwards when stopped), A/D steer, Shift stands on
## the pedals, Space hops (hold it to crouch first: higher), Ctrl pulls the front wheel up, E or Q gets off (it brakes
## first if you are fast).
##
## It steers like a real bicycle, tuned to be nimble:
## - speed builds up with pedalling and comes off again quickly when you let go; hills help or hold you back,
## - A/D turn the handlebar; the bike only turns while it ROLLS, round its back wheel. At walking pace the bar goes to
##   full lock (a U-turn in under 3 metres); the faster you go the less the tyres let it turn, so brake before corners,
## - hard turns cost a little speed; braking while turning at speed locks the back wheel: it skids out sideways, throwing
##   up dust, and the bike comes round much tighter. Let go and ride out of it with a kick of speed,
## - the faster you go the more you feel it: the view widens, the air streaks past and the pedal strokes push,
## - in the air there is no pedalling, braking or turning; coming down too hard hurts, or throws you,
## - rain makes it grip less: longer braking, wider turns,
## - deep water is no place to ride: you hop off and it rolls on and sinks (see Vehicle),
## - brushing a wall (or a car) at a flat angle scrapes you: it turns the bike along it and you ride on, a bit hurt,
## - the front tyre rides up onto anything no higher than its axle (half the tyre): the bike bounces off it like off a
##   ramp. With the front wheel up (Ctrl) the axle is higher, so higher things can be taken,
## - hitting something higher than that steeply and fast throws you off: you fly (see Player.throw_body).
##
## The model (assets/models/bicycle.glb) is moved bone by bone from code, so the wheels follow the real distance and the
## pedals stop when you coast (its `ride` clip is not played). Bones used: tire_front, tire_rear, pedal_left_base,
## pedal_left_tip, pedal_right_base, pedal_right_tip, and optionally `steer` (fork + handlebar + front wheel under it,
## the bone pointing up along the fork): if the model has it, the handlebar turns too.

@export_group("Speed")
@export var cruise_speed: float = 9.5        ## m/s while pedalling
@export var sprint_speed: float = 15.0       ## m/s standing on the pedals (Shift)
@export var pedal_acceleration: float = 4.6  ## m/s² from a standstill
@export var brake_deceleration: float = 8.5
@export var reverse_speed: float = 1.1       ## walking it backwards
@export var rolling_drag: float = 0.12        ## m/s², always
@export var coast_deceleration: float = 2.0   ## m/s² more when you let go (not pedalling, not braking); less downhill
@export var air_drag: float = 0.0035         ## x speed²
@export_group("Steering")
@export var max_steer_degrees: float = 38.0      ## full lock, at walking pace
@export var turn_grip: float = 11.0               ## m/s² sideways the tyres hold on a dry road: higher = tighter at speed
@export var steer_speed_degrees: float = 190.0   ## how fast the bar is turned in...
@export var steer_return_degrees: float = 300.0  ## ...and comes back
@export var brake_grip: float = 1.25             ## S + A/D: the back wheel gives a little, so it comes round tighter
@export var turn_scrub: float = 0.2              ## share of the top speed given up in a long full turn
@export var turn_slowing: float = 4.0            ## m/s², how fast that speed comes off
@export_group("Skid (S + A/D)")
@export var skid_min_speed: float = 6.5          ## m/s needed to break the back wheel loose...
@export var skid_end_speed: float = 4.5          ## ...and slower than this it grips again: at low speed it never slides
@export var skid_deceleration: float = 5.0       ## m/s², slower than braking straight: it slides on
@export var skid_turning: float = 1.7            ## x the turning while the back is sliding
@export var skid_angle_degrees: float = 32.0     ## how far the back swings out (looks)
@export var skid_exit_boost: float = 1.6         ## m/s back when you let go and pedal out of a proper skid
@export_group("Lean")
## Looks only: the bike leans into the turn it is making, less than a real one would (the view stays calm).
@export var max_lean_degrees: float = 21.0
@export var lean_amount: float = 0.55            ## share of the physically right lean that is shown
@export var lean_stiffness: float = 9.0          ## higher = it swings from side to side faster
@export var lean_damping: float = 0.9
@export var first_person_lean: float = 0.35      ## share of that lean shown through your own eyes (less motion)
@export var rider_upright: float = 0.45          ## share of the lean your upper body takes back (it stays more upright)
@export_group("Hop (Space)")
@export var hop_speed_min: float = 2.9           ## a tap, m/s upwards...
@export var hop_speed_max: float = 4.4           ## ...held down first
@export var hop_charge_seconds: float = 0.35
@export var standing_hop: float = 0.7            ## share of the hop from a standstill
@export var hard_landing_speed: float = 6.0      ## coming down faster than this (m/s) jolts you and slows the bike...
@export var crash_landing_speed: float = 9.5     ## ...and faster than this throws you off
@export_group("Feel")
@export var rain_grip_loss: float = 0.3
@export_group("Wheelie and bumps")
@export var wheelie_max_degrees: float = 33.0       ## how high the front comes at speed
@export var wheelie_rise_degrees: float = 38.0      ## per second at speed: it comes up slowly
@export var wheelie_drop_degrees: float = 100.0     ## per second when you let go
@export var wheelie_min_speed: float = 1.5          ## m/s: slower than this the wheel stays down
@export var wheelie_full_speed: float = 10.0        ## m/s: from here it rises fastest and highest
@export var wheelie_steering: float = 0.4           ## share of the turning left with the front wheel in the air
@export var bump_min_speed: float = 1.5             ## m/s needed to ride up onto something
@export var bump_up: float = 0.8                    ## the bounce off a bump, m/s upwards...
@export var bump_up_per_speed: float = 0.2          ## ...plus this x your speed (plus the bump's height)
@export var bump_speed_loss: float = 0.3            ## share of the speed lost per metre of bump
@export_group("Crashing")
## The angle between your path and the wall: steeper than this is a crash, flatter is a scrape (90 = straight into it).
@export_range(10.0, 85.0) var throw_angle_degrees: float = 50.0
@export var throw_speed: float = 7.5             ## ...and only throws you when you go INTO it faster than this (m/s; 27 km/h)
@export var scrape_keep: float = 0.92            ## share of the speed along the wall that survives a scrape
@export var scrape_hurt_speed: float = 2.5       ## hitting INTO the wall faster than this (m/s) costs health
@export var wall_align_speed: float = 7.0        ## rad/s the bike swings round to lie along the wall
@export var launch_forward: float = 0.9          ## how much of your speed you keep flying
@export var launch_up: float = 3.2               ## m/s upwards, plus `launch_up_per_speed` x the impact
@export var launch_up_per_speed: float = 0.38
@export var tumble: float = 3.5                  ## rad/s head over heels
@export var vault_below: float = 2.4             ## obstacles lower than this (a car) you are thrown OVER:
@export var vault_up: float = 8.5                ## ...at least this fast upwards (m/s)
@export var vault_forward: float = 4.5           ## ...and no faster than this forwards, so you rise before reaching it
@export_group("Feel")
@export var step_height: float = 0.16            ## curbs it rolls up
@export var camera_roll_factor: float = 0.1      ## how much of the (shown) lean the camera rolls with
@export var parked_lean_degrees: float = 9.0
@export_group("Model")
@export var wheel_radius: float = 0.364
@export var gear_ratio: float = 2.7              ## wheel turns per pedal turn

const GRAVITY := 9.81
const FRONT_AXLE := 0.57       ## metres ahead of the middle (and the rear one REAR_AXLE behind it)
const REAR_AXLE := 0.5
const WHEELBASE := FRONT_AXLE + REAR_AXLE

var _skeleton: Skeleton3D = null
var _bones: Dictionary = {}
var _steer_bone: int = -1
var _steer: float = 0.0        # handlebar angle (rad, positive = right)
var _yaw_rate: float = 0.0     # how fast the nose swings (rad/s, positive = left)
var _long_turn: float = 0.0    # -1..1: builds up while A or D is HELD (quick weaving hardly moves it)
var _lean: float = 0.0         # riding lean (rad, positive = right)
var _lean_velocity: float = 0.0
var _rest_lean: float = 0.0    # the lean while standing still (foot down / parked), blended into the visual
var _pitch: float = 0.0
var _wheel_angle: float = 0.0
var _crank_angle: float = 0.0
var _foot_down: float = 1.0    # 1 = stopped with the left foot on the ground
var _standing: float = 0.0     # 1 = up on the pedals
var _real_speed: float = 0.0   # how fast it really moved in the last physics tick (m/s, along the ground)
var _fall_side: float = 0.0    # +1 / -1: thrown over by a crash, lies on that side until you get on again
var _pose := RiderPose.new()
var _align_left: float = 0.0   # > 0: swinging round to lie along a wall we scraped
var _align_yaw: float = 0.0
var _scrape_wait: float = 0.0  # one scrape is counted once, not every frame we touch
var _wheelie: float = 0.0      # how far the front is up (rad)
var _popped: float = 0.0       # <= 0: the model still catching up after popping onto a bump
var _air_time: float = 0.0
var _crouch: float = 0.0       # 0..1 loading up for a hop
var _hop_armed: bool = false   # Space is down: letting go hops
var _hopping: bool = false     # in the air because of a hop
var _fx: RideFx = null
var _skid: float = 0.0         # 0..1 the back wheel sliding
var _skid_side: float = 1.0    # +1 turning right
var _skid_time: float = 0.0
var _dip: float = 0.0          # arms and knees giving after a landing
var _kick: float = 0.0         # a punch of speed to the view


func _ready() -> void:
	person_damage = 1.2
	lethal_to_people = false
	super()
	_skeleton = visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skeleton == null:
		push_warning("Bicycle: the model has no skeleton")
	else:
		for bone_name in ["tire_front", "tire_rear", "pedal_left_base", "pedal_left_tip", "pedal_right_base", "pedal_right_tip"]:
			var bone := _skeleton.find_bone(bone_name)
			if bone < 0:
				push_warning("Bicycle: the model has no bone '%s'" % bone_name)
			_bones[bone_name] = bone
		_steer_bone = _skeleton.find_bone("steer")
	_rest_lean = -deg_to_rad(parked_lean_degrees)
	_fx = RideFx.new()
	add_child(_fx)
	_apply_visual()
	_apply_bones()


func get_grip() -> float:
	return 1.0 - rain_grip_loss * Weather.rain


func is_pedalling() -> bool:
	return rider != null and throttle > 0.0 and speed > -0.05


func _on_mounted() -> void:
	_fall_side = 0.0
	_steer = 0.0
	_yaw_rate = 0.0
	_long_turn = 0.0
	_lean = 0.0
	_lean_velocity = 0.0
	_foot_down = 1.0
	_standing = 0.0
	_align_left = 0.0
	_scrape_wait = 0.0
	_wheelie = 0.0
	_popped = 0.0
	_air_time = 0.0
	_crouch = 0.0
	_hop_armed = false
	_hopping = false
	_skid = 0.0
	_skid_time = 0.0
	_dip = 0.0
	_kick = 0.0


func _on_dismounted() -> void:
	_steer = 0.0
	_yaw_rate = 0.0
	_lean_velocity = 0.0
	_wheelie = 0.0
	_popped = 0.0
	_crouch = 0.0
	_hop_armed = false
	_hopping = false
	_skid = 0.0
	_skid_time = 0.0
	_dip = 0.0
	_fx.stop()


# ------------------------------------------------------------------------------------------ riding
var _boost_time: float = 0.0
var _boost_counted: bool = false


func _drive(delta: float) -> void:
	var grip := get_grip()
	_drive_skid(delta)
	if _air_time <= 0.1:
		_drive_speed(delta, grip)
	else:   # (flying: only the air slows you)
		speed = move_toward(speed, 0.0, air_drag * speed * speed * delta)
	_drive_wheelie(delta)
	if boost and is_pedalling():   # (standing on the pedals)
		exertion += 7.0 * delta
		_boost_time += delta
		if _boost_time > 2.0 and not _boost_counted:
			_boost_counted = true
			Stats.add(&"bike_boosts")
	else:
		_boost_time = 0.0
		_boost_counted = false
	if _wheelie > 0.1:
		exertion += 2.5 * delta
	var yaw_rate := _drive_steering(delta, grip) * lerpf(1.0, wheelie_steering, clampf(_wheelie / 0.25, 0.0, 1.0))
	yaw_rate *= lerpf(1.0, skid_turning, _skid)
	_scrape_wait = maxf(0.0, _scrape_wait - delta)
	if _align_left > 0.0:   # (just scraped something: the wall steers for a moment)
		_align_left -= delta
		rotation.y = rotate_toward(rotation.y, _align_yaw, wall_align_speed * delta)
		_steer = 0.0
		yaw_rate = 0.0
		_yaw_rate = 0.0
	else:
		rotation.y = wrapf(rotation.y + yaw_rate * delta, -PI, PI)

	var forward := get_forward()
	var hop := _drive_hop(delta)
	var bounce := maxf(_front_tire(delta, forward), hop)
	if rider == null:
		return   # (the front wheel hit something too high: you are flying)
	# It turns round the back wheel, so the middle of the bike swings a little into the turn.
	var left := Vector3(forward.z, 0.0, -forward.x)
	var swing := left * yaw_rate * REAR_AXLE
	velocity.x = forward.x * speed + swing.x
	velocity.z = forward.z * speed + swing.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - _gravity * delta
	if bounce > 0.0:
		velocity.y = bounce
	if hop > 0.0:
		_air_time = 0.12
		_hopping = true
	var before := speed
	var falling := maxf(0.0, -velocity.y)
	_step_up(delta)
	move_and_slide()
	_collide(delta, before, forward)
	var moved := get_real_velocity()
	_real_speed = Vector2(moved.x, moved.z).length()
	if rider == null:
		return
	if is_on_floor():
		if _air_time > 0.15:
			_touch_down(falling, forward)
			if rider == null:
				return
		_air_time = 0.0
		_hopping = false
	else:
		_air_time += delta
	_popped = move_toward(_popped, 0.0, delta * (1.2 - 7.0 * _popped))
	_dip = move_toward(_dip, 0.0, delta * 3.0)
	_kick = move_toward(_kick, 0.0, delta * 2.0)
	_update_fx()

	_update_ground_pitch(delta)
	var stopped := absf(speed) < 0.45 and throttle <= 0.0 and _air_time <= 0.1
	_foot_down = move_toward(_foot_down, 1.0 if stopped and not _hop_armed else 0.0, delta * 3.5)
	var up_on_pedals := (boost and is_pedalling()) or _air_time > 0.1
	_standing = move_toward(_standing, 1.0 if up_on_pedals else 0.0, delta * (6.0 if _air_time > 0.1 else 3.0))
	_apply_visual()


## S with A or D at speed: the back wheel locks and swings out. Letting go of S out of a good one gives a kick of speed.
func _drive_skid(delta: float) -> void:
	var may := throttle < -0.2 and absf(steer_input) > 0.4 and speed > (skid_min_speed if _skid < 0.1 else skid_end_speed) \
			and _air_time <= 0.1 and _wheelie < 0.05
	if may:
		if _skid < 0.1:
			_skid_side = signf(steer_input)
			_fx.puff(_rear_wheel(), 0.45)
		_skid_time += delta
	else:
		if _skid_time > 0.35 and throttle > 0.2 and speed > 1.0:
			speed = minf(speed + skid_exit_boost, sprint_speed)
			_kick = 1.0
			_fx.puff(_rear_wheel(), 0.7)
		if throttle >= -0.2:
			_skid_time = 0.0
	_skid = move_toward(_skid, 1.0 if may else 0.0, delta * (6.0 if may else 4.5))


func _rear_wheel() -> Vector3:
	return visual.global_transform * Vector3(0.0, 0.03, REAR_AXLE)


func _update_fx() -> void:
	_fx.set_dust(_skid > 0.3 and is_on_floor(), _rear_wheel())
	_fx.set_wind(smoothstep(9.0, sprint_speed, speed))


## Space: down = crouch over the bars, let go = hop (higher the longer you crouched). Returns the take-off speed.
func _drive_hop(delta: float) -> float:
	var grounded := _air_time <= 0.1
	if jump_held and grounded:
		_hop_armed = true
		_crouch = move_toward(_crouch, 1.0, delta / hop_charge_seconds)
		return 0.0
	var power := 0.0
	if _hop_armed and not jump_held and grounded:
		power = lerpf(hop_speed_min, hop_speed_max, _crouch) * lerpf(standing_hop, 1.0, smoothstep(0.0, 3.0, absf(speed)))
		exertion += 6.0
	if not jump_held:
		_hop_armed = false
	_crouch = move_toward(_crouch, 0.0, delta * 7.0)
	return power


## The wheels meet the ground again, coming down at `falling` m/s.
func _touch_down(falling: float, forward: Vector3) -> void:
	if falling > crash_landing_speed:
		_crash(falling, forward * speed)
		return
	if falling > hard_landing_speed:
		rider.add_shake(clampf(falling * 0.1, 0.3, 0.9), 0.35)   # (a rider is not hurt by a landing: only by being thrown)
		speed *= 0.8
	elif falling > 1.5:
		rider.add_shake(clampf(falling * 0.07, 0.1, 0.4), 0.2)
	if falling > 1.5:
		_dip = clampf(falling / 5.0, 0.2, 1.0)
		_kick = maxf(_kick, 0.5)
		_fx.puff(_rear_wheel(), clampf(falling / 7.0, 0.2, 1.0))
	_lean_velocity += randf_range(-0.25, 0.25) * clampf(falling / 4.0, 0.0, 1.0)


func _drive_speed(delta: float, grip: float) -> void:
	var drag := rolling_drag + air_drag * speed * speed
	if throttle > 0.0:
		if speed < -0.05:
			speed = move_toward(speed, 0.0, brake_deceleration * grip * delta)
		else:
			var top := (sprint_speed if boost else cruise_speed) * (1.0 - turn_scrub * absf(_long_turn))
			if speed > top and steer_input != 0.0:   # (a long hard turn costs speed)
				speed = move_toward(speed, top, turn_slowing * absf(_long_turn) * delta)
			if speed < top:
				var push := pedal_acceleration * (1.45 if boost else 1.0) * maxf(0.0, 1.0 - pow(maxf(speed, 0.0) / top, 3.0))
				push *= 1.0 + 0.45 * (absf(sin(_crank_angle)) - 0.64)   # (you feel each stroke of the pedals)
				# (turning hard at a crawl you hold back, so a U-turn stays tight)
				push *= lerpf(1.0, 0.25, absf(_long_turn) * (1.0 - smoothstep(3.0, 7.0, speed)))
				speed = minf(top, speed + (push * throttle + drag) * delta)
	elif throttle < 0.0:
		if speed > 0.05:
			speed = move_toward(speed, 0.0, lerpf(brake_deceleration, skid_deceleration, _skid) * grip * -throttle * delta)
		else:
			speed = move_toward(speed, -reverse_speed, 1.8 * delta)
	speed = move_toward(speed, 0.0, drag * delta)
	if throttle == 0.0 and is_on_floor():   # (let go and it does not roll on for ever; down a slope it still does)
		var normal := get_floor_normal()
		var downhill := (normal.x * get_forward().x + normal.z * get_forward().z) * signf(speed)
		speed = move_toward(speed, 0.0, coast_deceleration * (1.0 - clampf(downhill / 0.1, 0.0, 1.0)) * delta)
	if throttle == 0.0 and speed < 0.35:
		speed = move_toward(speed, 0.0, (3.0 if speed < 0.0 else 1.5) * delta)   # a foot goes down
	# Hills: downhill speeds you up, uphill holds you back (standing still, your foot holds it).
	if is_on_floor() and (throttle != 0.0 or absf(speed) > 0.35):
		var normal := get_floor_normal()
		speed += GRAVITY * (normal.x * get_forward().x + normal.z * get_forward().z) * delta


## How far the handlebar may be turned at this speed (rad): full lock when slow, then only as far as the tyres hold
## (sideways acceleration = speed² x tan(bar) / wheelbase).
func get_max_steer(at_speed: float, grip: float = 1.0) -> float:
	var held := turn_grip * grip * (brake_grip if throttle < 0.0 and at_speed > 1.0 else 1.0)
	var fast := maxf(absf(at_speed), 0.1)
	return minf(deg_to_rad(max_steer_degrees), atan(WHEELBASE * held / (fast * fast)))


## A/D turn the handlebar; the bike follows its front wheel, so standing still it goes nowhere.
## Returns how fast the nose swings (rad/s, positive = left).
func _drive_steering(delta: float, grip: float) -> float:
	var fast := absf(speed)
	var limit := get_max_steer(speed, grip)
	var wanted := steer_input * limit
	var turning_in := wanted * _steer >= 0.0 and absf(wanted) > absf(_steer)
	_steer = clampf(move_toward(_steer, wanted, deg_to_rad(steer_speed_degrees if turning_in else steer_return_degrees) * delta),
			-deg_to_rad(max_steer_degrees), deg_to_rad(max_steer_degrees))
	_steer = clampf(_steer, -limit, limit)
	_yaw_rate = 0.0 if _air_time > 0.1 else -speed * tan(_steer) / WHEELBASE
	_long_turn = move_toward(_long_turn, steer_input * clampf(fast / 4.0, 0.0, 1.0),
			delta * (1.8 if absf(steer_input) > absf(_long_turn) else 3.0))

	var right_lean := atan(-_yaw_rate * speed / GRAVITY) * lean_amount
	var needed := clampf(right_lean, -deg_to_rad(max_lean_degrees), deg_to_rad(max_lean_degrees))
	# A little wobble when crawling along.
	if fast > 0.2 and fast < 2.0 and steer_input == 0.0:
		needed += sin(Time.get_ticks_msec() / 1000.0 * 5.1) * 0.03 * (1.0 - fast / 2.0)
	# Standing on the pedals the bike rocks from side to side with every stroke.
	needed += sin(_crank_angle) * 0.06 * _standing * (1.0 if _air_time <= 0.1 else 0.0)
	_lean_velocity += (lean_stiffness * lean_stiffness * (needed - _lean) - 2.0 * lean_damping * lean_stiffness * _lean_velocity) * delta
	_lean += _lean_velocity * delta
	return _yaw_rate


## Ctrl: the front comes up slowly, higher and quicker the faster you go; let go and it drops.
func _drive_wheelie(delta: float) -> void:
	var pace := lerpf(0.45, 1.0, smoothstep(wheelie_min_speed, wheelie_full_speed, speed))
	if lift and speed > wheelie_min_speed:
		var top := deg_to_rad(wheelie_max_degrees) * pace
		var rate := deg_to_rad(wheelie_rise_degrees) * pace if _wheelie < top else deg_to_rad(wheelie_drop_degrees)
		_wheelie = move_toward(_wheelie, top, rate * delta)
	else:
		_wheelie = move_toward(_wheelie, 0.0, deg_to_rad(wheelie_drop_degrees) * delta)


## How high the front tyre's bottom is above the ground (0 unless the front is up).
func get_front_height() -> float:
	return (FRONT_AXLE + REAR_AXLE) * sin(_wheelie)


## The highest thing the front tyre can get onto: up to its axle, i.e. half the tyre above where its bottom is.
func get_climb_height() -> float:
	return get_front_height() + wheel_radius


## What the front tyre runs into. No higher than its axle: the bike pops onto it and bounces, as off a ramp (the upward
## speed is returned). Higher: the tyre cannot get on top, which is a crash if you came steeply and fast.
func _front_tire(delta: float, forward: Vector3) -> float:
	if rider == null or speed < bump_min_speed or _air_time > 0.1:
		return 0.0
	var reach := FRONT_AXLE + wheel_radius + speed * delta + 0.04
	var low := _probe(forward, step_height + 0.01, reach)
	if low.is_empty():
		return 0.0
	var climb := get_climb_height()
	var high := _probe(forward, climb + 0.01, reach)
	if not high.is_empty():
		var flat := _flat(high.normal)
		var into := -forward.dot(flat)
		if into > sin(deg_to_rad(throw_angle_degrees)):
			_hit_head_on(speed * into, speed, forward, false)
		return 0.0   # (at a flatter angle the body scrapes along it, see _collide)

	# Low enough. How high exactly?
	var inside: Vector3 = (low.position as Vector3) - _flat(low.normal) * 0.03
	var from := Vector3(inside.x, global_position.y + climb + 0.02, inside.z)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (climb + 0.2), 1, [get_rid(), rider.get_rid()])
	var top := get_world_3d().direct_space_state.intersect_ray(query)
	var height: float = (top.position as Vector3).y - global_position.y if not top.is_empty() else climb
	if height <= step_height:
		return 0.0
	var up := Vector3.UP * (height + 0.04)
	if test_move(global_transform, up) or test_move(global_transform.translated(up), forward * (speed * delta + 0.05)):
		return 0.0   # (no room above it)
	global_position += up
	_popped -= up.y
	var bounce := bump_up + bump_up_per_speed * speed + height
	speed *= clampf(1.0 - bump_speed_loss * height, 0.5, 1.0)
	_air_time = 0.2
	rider.add_shake(clampf(height * 1.2, 0.2, 0.9), 0.25)
	return bounce


## A level ray from under the saddle to just past the front tyre, `height` above the ground, three across the tyre's
## width. Returns the nearest steep face hit (not slopes, not loose things), or {}.
func _probe(forward: Vector3, height: float, reach: float) -> Dictionary:
	var side := Vector3(-forward.z, 0.0, forward.x)
	var nearest := {}
	var space := get_world_3d().direct_space_state
	for across: float in [-0.12, 0.0, 0.12]:
		var from := global_position + Vector3.UP * height + side * across + forward * 0.15
		var to := global_position + Vector3.UP * height + side * across + forward * reach
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, [get_rid(), rider.get_rid()]))
		if hit.is_empty() or hit.collider is RigidBody3D or (hit.normal as Vector3).y > 0.6:
			continue
		if nearest.is_empty() or from.distance_to(hit.position) < nearest.distance:
			nearest = hit
			nearest.distance = from.distance_to(hit.position)
	return nearest


func _flat(normal: Vector3) -> Vector3:
	return Vector3(normal.x, 0.0, normal.z).normalized()


## Ran steeply into something: `impact` m/s into it. Fast enough, you are thrown off; else the bike just stops.
func _hit_head_on(impact: float, before: float, travel: Vector3, barrier: bool) -> void:
	# (`speed` is what the pedals say; pushing against something you may really be hardly moving)
	if rider != null and not barrier and minf(impact, _real_speed) > throw_speed:
		_crash(impact, travel * absf(before))
		return
	if rider != null and not barrier and impact > scrape_hurt_speed and _scrape_wait <= 0.0:
		rider.add_shake(clampf(impact * 0.08, 0.2, 0.7), 0.3)
		_scrape_wait = 0.6
	speed = 0.0


## Rolls up curbs: if something low is in the way and there is room above it, lift the bike first.
func _step_up(delta: float) -> void:
	if not is_on_floor() or absf(speed) < 0.4:
		return
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, motion, hit) or hit.get_normal().y > 0.7:
		return
	var lift := Vector3.UP * step_height
	if test_move(global_transform, lift):
		return
	var over := global_transform.translated(lift)
	if test_move(over, motion + motion.normalized() * 0.06):
		return
	global_position.y += step_height


## What we ran into this frame: a flat hit turns us along it, a steep one stops us or throws the rider.
func _collide(delta: float, before: float, forward: Vector3) -> void:
	var travel := forward * (-1.0 if before < 0.0 else 1.0)
	var into := 0.0          # sine of the angle between our path and the surface: 1 = straight into it
	var wall := Vector3.ZERO
	var barrier := false
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		var normal := collision.get_normal()
		if normal.y > 0.6:
			continue
		var body := collision.get_collider() as Node
		if body is RigidBody3D:
			continue   # (loose things are pushed by the rider, see Player._push_items)
		var flat := Vector3(normal.x, 0.0, normal.z).normalized()
		var steepness := -travel.dot(flat)
		if steepness > into:
			into = steepness
			wall = flat
			barrier = body is CollisionObject3D and (body as CollisionObject3D).collision_layer == 8
	if into <= 0.04:
		return
	if absf(before) < 1.0:
		# Hardly moving: no swinging along it (you could never turn round beside a wall), you just do not go forward.
		if into > sin(deg_to_rad(throw_angle_degrees)):
			speed = 0.0
		return
	var impact := absf(before) * into   # m/s straight into the surface
	if into > sin(deg_to_rad(throw_angle_degrees)):
		_hit_head_on(impact, before, travel, barrier)
		return
	# A scrape: the bike swings round to lie along the surface and rolls on.
	var along := (travel - wall * travel.dot(wall)).normalized()
	var heading := (along + wall * 0.07).normalized() * (-1.0 if before < 0.0 else 1.0)   # (a touch away from it)
	_align_yaw = atan2(-heading.x, -heading.z)
	_align_left = absf(angle_difference(rotation.y, _align_yaw)) / wall_align_speed + 0.05
	if _scrape_wait <= 0.0:
		speed = before * sqrt(1.0 - into * into) * scrape_keep
		if rider != null and not barrier and impact > scrape_hurt_speed:
			rider.add_shake(clampf(impact * 0.08, 0.2, 0.7), 0.3)
		# the jolt rocks the bike away from the wall
		var side := signf(wall.dot(Vector3(-forward.z, 0.0, forward.x)))
		_lean_velocity += side * minf(impact * 0.45, 2.2)
		_scrape_wait = 0.6
	else:
		speed = move_toward(before, 0.0, 2.0 * delta)


func _crash(impact: float, travel: Vector3) -> void:
	var thrown := rider
	var launch := travel * launch_forward + Vector3.UP * (launch_up + impact * launch_up_per_speed)
	if _can_vault(travel.normalized()):
		launch = travel.limit_length(vault_forward) + Vector3.UP * maxf(launch.y, vault_up)
	var spin := Vector3.UP.cross(travel.normalized()) * tumble + Vector3.UP * randf_range(-2.0, 2.0)
	speed = 0.0
	velocity = Vector3.ZERO
	_fall_side = 1.0 if _lean > 0.02 else -1.0
	_rest_lean = 0.0
	_lean = 0.0
	_lean_velocity = 0.0
	_align_left = 0.0
	thrown.crash_off_vehicle(impact, launch, spin)


## True if whatever is ahead leaves the air above it free: low enough to go flying over.
func _can_vault(ahead: Vector3) -> bool:
	var from := global_position + Vector3.UP * vault_below - ahead * 0.3
	var query := PhysicsRayQueryParameters3D.create(from, from + ahead * 2.8, 1, [get_rid(), rider.get_rid() if rider != null else RID()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _update_ground_pitch(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var forward := get_forward()
	var heights: Array[float] = []
	for end in [0.52, -0.52]:
		var at: Vector3 = global_position + forward * float(end)
		var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.DOWN * 0.8, 1, [get_rid()])
		if rider != null:
			query.exclude = [get_rid(), rider.get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			heights.append((hit.position as Vector3).y)
	var wanted := atan2(heights[0] - heights[1], 1.04) if heights.size() == 2 else 0.0
	if _air_time > 0.1:   # (flying: after a hop the front leads and levels out, off a bump the nose follows the arc)
		wanted = clampf(velocity.y * 0.09, -0.06, 0.3) if _hopping else atan2(velocity.y, maxf(absf(speed), 5.0)) * 0.7
	_pitch = lerpf(_pitch, clampf(wanted, -0.7, 0.7), 1.0 - exp(-12.0 * delta))


# ------------------------------------------------------------------------------------------ the model
func _update_parked_visual(delta: float) -> void:
	var depth := Water.depth_at(global_position)
	# Rolling on by itself it stays up while it has the speed for it, then topples.
	if is_loose() and _fall_side == 0.0 and (absf(speed) < 1.4 or depth > 0.75):
		_fall_side = 1.0 if _lean + _rest_lean > 0.0 or randf() < 0.5 else -1.0
	var wanted := _fall_side * deg_to_rad(78.0) if _fall_side != 0.0 else -deg_to_rad(parked_lean_degrees)
	if is_loose() and _fall_side == 0.0:
		wanted = sin(Time.get_ticks_msec() / 1000.0 * 6.0) * 0.12 / maxf(absf(speed) - 0.6, 0.8)
	_pitch = lerpf(_pitch, _loose_pitch(), 1.0 - exp(-5.0 * delta))
	_rest_lean = lerpf(_rest_lean, wanted, 1.0 - exp(-(1.6 if depth > 0.3 else 6.0) * delta))   # (slowly under water)
	_lean = lerpf(_lean, 0.0, 1.0 - exp(-8.0 * delta))
	_foot_down = 1.0
	_standing = 0.0
	_apply_visual()


## The slope under a bike nobody sits on (sinking: the heavy middle goes first, nose a little down).
func _loose_pitch() -> float:
	if not is_on_floor():
		return -0.18 if Water.depth_at(global_position) > 0.3 else _pitch
	var normal := get_floor_normal()
	var forward := get_forward()
	return clampf(atan2(-(normal.x * forward.x + normal.z * forward.z), maxf(normal.y, 0.3)), -0.6, 0.6)


func _get_loose_friction() -> float:
	return 0.7 if _fall_side == 0.0 else 6.0    # rolling on its wheels / sliding on its side


func _rolls_on_slopes() -> bool:
	return _fall_side == 0.0


func _is_loose_done() -> bool:
	return _fall_side != 0.0


func _on_cast_off() -> void:
	_fall_side = 0.0
	_rest_lean = _lean
	_lean = 0.0


func _on_recovered() -> void:
	_fall_side = 0.0
	_rest_lean = -deg_to_rad(parked_lean_degrees)
	_lean = 0.0
	_pitch = 0.0
	_apply_visual()


## The visual leans and pitches around the line where the tyres touch the ground.
func _apply_visual() -> void:
	var roll := _shown_lean()
	if rider == null:
		roll += _rest_lean
	else:
		roll -= deg_to_rad(7.0) * _foot_down   # leaning on the foot that is down
	# (lying flat, the wide parts would sink into the ground)
	var posed := Transform3D(Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, -roll),
			Vector3(0.0, 0.03 * smoothstep(0.5, 1.3, absf(roll)) + _popped, 0.0))
	if _wheelie > 0.0:   # (the front comes up around the rear axle)
		var axle := Vector3(0.0, wheel_radius, REAR_AXLE)
		posed = posed * Transform3D(Basis(Vector3.RIGHT, _wheelie), axle) * Transform3D(Basis(), -axle)
	if _skid > 0.0:   # (the back swings out around the front wheel)
		var front := Vector3(0.0, 0.0, -FRONT_AXLE)
		var out := -_skid_side * deg_to_rad(skid_angle_degrees) * smoothstep(0.0, 1.0, _skid)
		posed = Transform3D(Basis(Vector3.UP, out), front) * Transform3D(Basis(), -front) * posed
	visual.transform = posed


## The lean you see: all of it from outside, only a part through the rider's own eyes (the world should not swing about).
func _shown_lean() -> float:
	return _lean * (first_person_lean if rider != null and not rider.third_person else 1.0)


func animate(delta: float) -> void:
	if rider == null and absf(speed) < 0.01:
		return   # (standing there: nothing moves)
	_wheel_angle = wrapf(_wheel_angle + speed / wheel_radius * delta, -PI, PI)
	if is_pedalling():
		var turns := clampf(speed / (TAU * wheel_radius * gear_ratio), 0.4, 2.1)
		_crank_angle = wrapf(_crank_angle + turns * TAU * delta, -PI, PI)
	_apply_bones()


func _apply_bones() -> void:
	if _skeleton == null:
		return
	_spin("tire_front", -_wheel_angle)
	_spin("tire_rear", -_wheel_angle)
	_spin("pedal_left_base", -_crank_angle)
	_spin("pedal_right_base", -_crank_angle)
	# The pedals themselves stay level while the cranks go round.
	_level("pedal_left_tip", "pedal_left_base", _crank_angle)
	_level("pedal_right_tip", "pedal_right_base", _crank_angle)
	if _steer_bone >= 0:
		var rest := _skeleton.get_bone_rest(_steer_bone).basis.get_rotation_quaternion()
		_skeleton.set_bone_pose_rotation(_steer_bone, rest * Quaternion(Vector3.UP, -_steer))


## Turns a bone about the bike's sideways axis (x), from its rest pose.
func _spin(bone_name: String, angle: float) -> void:
	var bone: int = _bones.get(bone_name, -1)
	if bone < 0:
		return
	var axis := (_skeleton.get_bone_global_rest(bone).basis.orthonormalized().inverse() * Vector3.RIGHT).normalized()
	_skeleton.set_bone_pose_rotation(bone, _skeleton.get_bone_rest(bone).basis.get_rotation_quaternion() * Quaternion(axis, angle))


func _level(tip_name: String, base_name: String, angle: float) -> void:
	var tip: int = _bones.get(tip_name, -1)
	var base: int = _bones.get(base_name, -1)
	if tip < 0 or base < 0:
		return
	var axis := (_skeleton.get_bone_global_rest(base).basis.orthonormalized().inverse() * Vector3.RIGHT).normalized()
	_skeleton.set_bone_pose_rotation(tip, Quaternion(axis, angle) * _skeleton.get_bone_rest(tip).basis.get_rotation_quaternion())


## The middle of a pedal plate, in the space of `visual`. `side` is -1 left, +1 right.
func get_pedal_position(side: float) -> Vector3:
	var bone: int = _bones.get("pedal_left_tip" if side < 0.0 else "pedal_right_tip", -1)
	if bone < 0:
		return Vector3(side * 0.07, 0.3, 0.03)
	var to_visual := visual.global_transform.affine_inverse() * _skeleton.global_transform
	return to_visual * _skeleton.get_bone_global_pose(bone).origin + Vector3(side * 0.024, 0.0, 0.0)


# ------------------------------------------------------------------------------------------ the rider
func get_rider_pose() -> RiderPose:
	var down := smoothstep(0.0, 1.0, _foot_down)
	var seat := (visual.get_node("Seat") as Node3D).position
	var bounce := sin(_crank_angle * 2.0) * 0.008 * (1.0 if is_pedalling() else 0.0)
	_pose.hips = seat + Vector3(0.0, bounce, 0.0)
	_pose.hips = _pose.hips.lerp(seat + Vector3(sin(_crank_angle) * 0.025, -0.005 + absf(cos(_crank_angle)) * 0.012, -0.17), _standing)
	_pose.hips = _pose.hips.lerp(seat + Vector3(-0.07, -0.12, -0.14), down)   # slid off the saddle
	_pose.pelvis_lean = lerpf(lerpf(0.36, 0.5, _standing), 0.2, down)
	_pose.spine_lean = lerpf(lerpf(0.86, 0.98, _standing), 0.7, down)
	_pose.head_lean = 0.12
	# crouched for a hop: low over the bars; leaning in a turn: the upper body stays more upright than the bike
	_pose.hips += Vector3(0.0, -0.11, -0.05) * _crouch
	_pose.spine_lean += 0.16 * _crouch
	_pose.torso_roll = _shown_lean() * rider_upright
	_pose.left_hand = (visual.get_node("GripLeft") as Node3D).position
	_pose.right_hand = (visual.get_node("GripRight") as Node3D).position
	# The ankle sits above and behind the pedal (the ball of the foot is on it); toes dip on the way down and back.
	_pose.left_foot = get_pedal_position(-1.0) + Vector3(-0.04, 0.115, 0.075)
	_pose.right_foot = get_pedal_position(1.0) + Vector3(0.04, 0.115, 0.075)
	_pose.left_foot_pitch = 0.22 + 0.22 * sin(_crank_angle)
	_pose.right_foot_pitch = 0.22 - 0.22 * sin(_crank_angle)
	if down > 0.0:
		var ground := visual.transform.affine_inverse() * Vector3(-0.34, 0.11, 0.0)
		_pose.left_foot = _pose.left_foot.lerp(ground, down)
		_pose.left_foot_pitch = lerpf(_pose.left_foot_pitch, 0.0, down)
	return _pose


func get_eye_position() -> Vector3:
	var eye := super()
	var stroke := sin(_crank_angle * 2.0) * 0.012 * (1.0 if is_pedalling() else 0.0)
	return eye + Vector3(sin(_crank_angle) * 0.015 * _standing, stroke + 0.03 * _standing, -0.1 * _standing) \
			+ Vector3(-0.06, -0.06, -0.08) * _foot_down + Vector3(0.0, -0.13, -0.06) * _crouch + Vector3(0.0, -0.08, 0.0) * _dip


func get_view_roll() -> float:
	return _shown_lean() * camera_roll_factor + sin(_crank_angle) * 0.012 * _standing


## In a skid the bike swings round under you: the view follows lazily.
func get_view_follow_scale() -> float:
	return lerpf(1.0, 0.2, _skid)


func get_view_pitch() -> float:
	return _pitch + _wheelie * 0.4


func get_view_lift() -> float:
	return _popped - _dip * 0.1


func get_view_fov_boost() -> float:
	return 16.0 * smoothstep(4.0, sprint_speed, speed) + 5.0 * _kick


func get_hints() -> PackedStringArray:
	return PackedStringArray([
		"%d km/h%s" % [roundi(absf(speed) * 3.6), "  (wet road)" if Weather.rain > 0.3 else ""],
		"[W] Pedal   [Shift] Stand on the pedals",
		"[S] Brake / walk it back",
		"[A] [D] Steer (only while rolling)",
		"[S] + [A] [D] Skid round",
		"[Space] Hop - hold, then let go: higher",
		"[Ctrl] Lift the front wheel",
		"[V] Change view",
		"[E] / [Q] Get off",
	])
