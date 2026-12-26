class_name Skateboard
extends Vehicle
## A skateboard in the spirit of the "Skate" games: it is all momentum, and YOU only steer, crouch and jump (plus W to
## push and S to brake). Which move comes out is decided for you by the situation:
## - rolling: W pushes with the back foot, A/D carve (the faster, the wider), S drags a foot; S while carving at speed
##   throws it sideways into a powerslide; at a standstill A/D pivot it round (a kick turn),
## - hills and ramps give and take speed; crouching tucks you in (less drag) and PUMPS: staying low through the curve of a
##   ramp adds speed. Too little to reach the top and you roll back down the other way round ("switch"),
## - Space: hold to load, let go to jump (ollie). With enough air a flip or a grab is picked by itself; crouch in the air
##   to grab. Tap Space again in the air for another flip (or just before landing to jump again as you touch down).
##   A/D in the air spin you; the spin is always finished on a half turn before the ground,
## - jumping near anything with an edge (a rail, a ledge, a bench, a ramp's coping: see GrindFinder) steers you onto it
##   and you grind it; Space jumps off, holding A or D steps off that side,
## - riding hard up a steep ramp takes you straight up, turns you round in the air and sets you back down on it,
## - landing on top of a low block rolls it as a manual,
## - bails: coming down from too high, or riding into something fast. You fly. Curbs and cracks it just rolls over.
## - every move is worth points and strings into a combo (SkateCombo), shown on the screen by SkateHud. Only for show.

@export_group("Rolling")
@export var push_top_speed: float = 9.4       ## m/s you can reach by pushing
@export var push_gain: float = 3.2            ## m/s one push adds from a standstill
@export var push_seconds: float = 0.54
@export var rolling_drag: float = 0.14         ## m/s², always
@export var air_drag: float = 0.007            ## x speed²
@export var tuck_drag: float = 0.4            ## share of the air drag left when crouched
@export var brake_deceleration: float = 3.8   ## the foot dragging
@export var back_speed: float = 0.9           ## stepping it backwards
@export var max_speed: float = 17.0
@export var pump_gain: float = 1.2            ## m/s per radian of ramp curve ridden crouched
@export_group("Turning")
@export var turn_rate: float = 3.0            ## rad/s at walking pace
@export var turn_grip: float = 13.0            ## m/s² sideways the wheels hold: higher = tighter at speed
@export var kick_turn_rate: float = 2.2       ## rad/s pivoting on the spot
@export var slide_min_speed: float = 3.5      ## S + A/D faster than this: powerslide
@export var slide_deceleration: float = 6.0
@export_group("Jumping")
@export var ollie_speed_min: float = 3.35      ## a tap, m/s upwards...
@export var ollie_speed_max: float = 4.7      ## ...loaded first
@export var ollie_charge_seconds: float = 0.36
@export var spin_rate: float = 7.6            ## rad/s in the air
@export var spin_min_air: float = 0.45        ## seconds of air a jump needs before it can be turned
@export_range(5.0, 85.0) var spin_tolerance_degrees: float = 45.0   ## the board this far off your line at touchdown throws you
@export_range(30.0, 85.0) var vert_angle_degrees: float = 44.0   ## leaving a ramp steeper than this: straight up and back
@export_group("Landing and crashing")
@export var hard_landing_speed: float = 9.4   ## m/s into the ground you can take (a drop of 4.5 m, one roof)...
@export var crouch_absorb: float = 2.6        ## ...plus this when crouched (7 m)
@export var wall_bail_speed: float = 5.5      ## into something faster than this throws you
@export var step_height: float = 0.2          ## cracks and curbs it rolls up (anything higher you must jump)
@export var hang_gravity: float = 0.78        ## share of gravity round the top of a jump (a moment's float)
@export_group("Trick sounds")
@export var riff_gap: float = 0.13             ## seconds between the sounds of tricks that count at the same moment
@export var riff_volume_db: float = -5.0
@export var music_volume_db: float = -12.0     ## the backing loop that plays while you are on the board (ride_loop)
@export_group("Power cables")
@export var wire_climb: float = 0.08           ## the share of gravity that slows you going up a cable
@export var wire_drag: float = 0.2             ## m/s² along it
@export var wire_min_speed: float = 3.2        ## it never lets you slow below this
@export var wire_bonus: float = 1.5            ## a grind up there is worth this much more
@export_group("Grinding")
@export var grind_reach: float = 0.8         ## metres sideways an edge catches you in the air
@export var assist_reach: float = 1.35         ## ...and when you jump beside it
@export var assist_max_rise: float = 1.15     ## the highest edge a jump takes you up to
@export var ledge_drag: float = 0.65           ## m/s² while grinding stone and wood...
@export var rail_drag: float = 0.35            ## ...and a rail
@export_group("")

const GRAVITY := 9.81
const DECK := 0.115            ## height of the top of the board
const AXLE := 0.22             ## the wheels sit this far in front of and behind the middle
const WHEEL_RADIUS := 0.028
const BODY_RADIUS := 0.24      ## of the collision capsule

## name -> [flips (turns round the board's length), half spins of the board, seconds, least air time to choose it, weight]
const FLIPS := {
	&"ollie": [0, 0, 0.3, 0.0, 1.0],
	&"kickflip": [1, 0, 0.42, 0.42, 2.0],
	&"heelflip": [-1, 0, 0.42, 0.42, 1.6],
	&"shove_it": [0, 1, 0.36, 0.42, 1.2],
	&"front_shove": [0, -1, 0.36, 0.42, 0.9],
	&"varial_flip": [1, 1, 0.46, 0.55, 1.0],
	&"tre_flip": [1, 2, 0.56, 0.68, 1.0],
	&"double_flip": [2, 0, 0.58, 0.72, 0.7],
}
const GRABS: Array[StringName] = [&"indy", &"melon", &"nose", &"tail"]
## The grabs a jump picks by itself. (The melon and the Jesus pose, like the varial kickflip and the coffin, are John's
## moves: once learned they are thrown with the arrow keys, see CoolKids.LESSONS.)
const RANDOM_GRABS: Array[StringName] = [&"indy", &"nose", &"tail"]
## [points for getting hold, points a second while held] of the grabs that are worth more than usual.
const GRAB_POINTS := {&"melon": [260, 320.0], &"jesus": [600, 520.0]}
const GRINDS: Array[StringName] = [&"fifty", &"fifty", &"five_o", &"nosegrind", &"boardslide", &"boardslide", &"crooked"]
## What the screen calls each move, and what it is worth.
const NAMES := {
	&"ollie": "Ollie", &"kickflip": "Kickflip", &"heelflip": "Heelflip", &"shove_it": "Pop Shove-it",
	&"front_shove": "Front Shove-it", &"varial_flip": "Varial Flip", &"tre_flip": "360 Flip", &"double_flip": "Double Kickflip",
	&"jesus": "Jesus Pose", &"indy": "Indy Grab", &"melon": "Melon Grab", &"nose": "Nose Grab", &"tail": "Tail Grab",
	&"coffin": "Coffin Ride",
	&"fifty": "50-50 Grind", &"five_o": "5-0 Grind", &"nosegrind": "Nosegrind", &"boardslide": "Boardslide", &"crooked": "Crooked Grind",
}
const POINTS := {
	&"ollie": 60, &"kickflip": 180, &"heelflip": 180, &"shove_it": 130, &"front_shove": 140, &"varial_flip": 280,
	&"tre_flip": 420, &"double_flip": 380, &"coffin": 250,
	&"fifty": 150, &"five_o": 200, &"nosegrind": 220, &"boardslide": 210, &"crooked": 240,
}
const SPIN_POINTS: Array[int] = [150, 420, 750, 1200]
## Every trick has its own sound: assets/audio/skateboard/tricks/trick_<name>.ogg / .wav / .mp3 (docs/SOUNDS.md). These are the moves
## whose file is not simply named after their key.
const SOUND_NAMES := {
	&"tre_flip": "360_flip", &"coffin": "coffin_ride", &"double_flip": "double_kickflip", &"jesus": "jesus_pose", &"indy": "indy_grab",
	&"melon": "melon_grab", &"nose": "nose_grab", &"tail": "tail_grab", &"fifty": "50_50", &"five_o": "5_0",
}
const HUD_SCENE := preload("res://scenes/ui/skate_hud.tscn")

enum State { ROLL, AIR, GRIND }

var state: State = State.ROLL
## What the last jump chose (a key of FLIPS or one of GRABS) and the current grind: read by tests and effects.
var trick: StringName = &""
var grab: StringName = &""
var grind_style: StringName = &""
## True: riding with the other foot first (after a half turn).
var switch_stance: bool = false
## True: rolling on two wheels over a block.
var manual: bool = false
## True: lying on your back on the board, rolling feet first (a learned move, held on its key).
var coffin: bool = false
## Why you last came off (&"wall", &"hard"): for tests and effects.
var last_bail: StringName = &""
## The tricks strung together just now (for the show on the screen).
var combo := SkateCombo.new()

var _fx: RideFx = null
var _jump_down: bool = false   # the jump key, last frame
var _queued: bool = false      # another flip asked for while one is still turning
var _late: float = 0.0         # rolled off a lip with the jump loaded: letting go now still pops
var _buffer: float = 0.0       # tapped just before landing: jump again as the wheels touch
var _kick: float = 0.0         # a punch of speed to the view (pop, grind, landing)
var _takeoff_y: float = 0.0
var _riff: Array[StringName] = []   # trick sounds still to be played, in the order they counted
var _riff_wait: float = 0.0
var _off_wire: bool = false    # came off a power cable: however high, that landing does not throw you
var _air_scored: bool = false  # something was done in this air
var _grab_scored: bool = false
var _slide_time: float = 0.0

var _pose := RiderPose.new()
var _board: Node3D = null
var _wheels: Array[Node3D] = []
var _steer: float = 0.0
var _crouch: float = 0.0       # 0 standing .. 1 as low as it goes
var _charge: float = 0.0
var _jump_armed: bool = false
var _push: float = -1.0        # 0..1 through a push, -1 = not pushing
var _push_blend: float = 0.0
var _still_for: float = 0.0    # standing on the board going nowhere...
var _idle_blend: float = 0.0   # ...0..1 into the relaxed stance, one foot on the ground
var _slide: float = 0.0        # 0..1 into a powerslide
var _sliding: bool = false
var _lean: float = 0.0         # carving (rad, positive = right)
var _pitch: float = 0.0
var _sink: float = 0.0         # the board lowered onto a slope (the round body touches it higher up)
var _dip: float = 0.0          # knees giving after a landing
var _popped: float = 0.0       # <= 0: the board and the camera still catching up after popping up a curb
var _pop: float = 0.0          # the nose coming up at take-off
var _slope: float = 0.0        # of the ground in the way you go (rad, positive = uphill)
var _recent_slope: float = 0.0 # the steepest of the last moments
var _air_time: float = 0.0
var _air_left: float = 0.0     # seconds until the ground, as far as can be told
var _spin: float = 0.0         # turned in the air (rad), on top of the way you are going
var _settle: float = 0.0       # what was left of a turn at touchdown, easing out of the picture
var _vert_turn: float = 0.0    # still to turn round after going straight up
var _vert_rate: float = 0.0
var _vert: bool = false        # in the air because of going straight up a ramp
var _vert_pitch: float = 0.0
var _slow_view: float = 0.0
var _trick_at: float = 1.0     # 0..1 through the flip
var _grab_blend: float = 0.0
var _grab_by_hand: bool = false  # asked for with the crouch key (lasts while it is held)
var _last_trick: StringName = &""
var _aim: GrindFinder.Hit = null   # the edge a jump is steering for
var _grind: GrindFinder.Edge = null
var _grind_way: float = 1.0
var _grind_wait: float = 0.0
var _lean_off: float = 0.0     # how long A/D has been held while grinding
var _grind_side: float = 1.0   # which way a sideways board points
var _grind_time: float = 0.0
var _manual_end: float = 1.0   # +1 on the tail, -1 on the nose
var _manual_blend: float = 0.0
var _manual_body: Object = null
var _coffin_blend: float = 0.0
var _coffin_time: float = 0.0
var _wheel_angle: float = 0.0
var _tumble: float = 0.0       # the loose board spinning after a bail
var _asked: StringName = &""    # a learned move asked for, kept a moment until it fits
var _asked_time: float = 0.0
var _key_grab: StringName = &""  # the grab being held with an arrow key
var _shown_on: SkateHud = null    # the HUD that lists the learned moves while you are on
var _roll_voice: AudioStreamPlayer3D = null
var _grind_voice: AudioStreamPlayer3D = null
var _music: AudioStreamPlayer = null
var _music_fade: Tween = null


func _ready() -> void:
	person_damage = 0.8
	lethal_to_people = false
	_board = $Visual/Board as Node3D
	for wheel in _board.find_children("Wheel*", "Node3D", false):
		_wheels.append(wheel as Node3D)
	super()
	floor_max_angle = deg_to_rad(68.0)
	floor_stop_on_slope = false
	# (only a run that had something to lose: SkateCombo says nothing about an empty one)
	combo.failed.connect(func(_lost: int) -> void: Cues.play(self, &"combo_fail", riff_volume_db))
	_roll_voice = _make_voice(&"deck_roll")
	_grind_voice = _make_voice(&"deck_grind")
	_fx = RideFx.new()
	add_child(_fx)


func _make_voice(sound: StringName) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.stream = Cues.fetch(sound)   # (started again whenever it runs out: see _set_voice)
	voice.unit_size = 5.0
	add_child(voice)
	return voice


## The backing loop: the same speed and loudness however you ride (it is music, the tricks play over it).
func _start_music() -> void:
	if _music == null:
		var stream := Cues.fetch(&"ride_loop")
		if stream == null:
			return
		stream = stream.duplicate()
		stream.set(&"loop", true)   # (ogg and mp3; a wav is started again when it ends)
		_music = AudioStreamPlayer.new()
		_music.stream = stream
		_music.finished.connect(_music.play)
		add_child(_music)
	if _music_fade != null:
		_music_fade.kill()
	_music.volume_db = music_volume_db
	if not _music.playing:
		_music.play()


## Getting off (or coming off) fades it away.
func _stop_music() -> void:
	if _music == null or not _music.playing:
		return
	if _music_fade != null:
		_music_fade.kill()
	_music_fade = create_tween()
	_music_fade.tween_property(_music, "volume_db", -50.0, 0.7)
	_music_fade.tween_callback(_music.stop)


func _on_mounted() -> void:
	_reset_ride()
	_air_time = -0.4   # (a moment to find the ground)
	switch_stance = false
	var root := rider.get_node("HUD/Root")
	var hud := root.get_node_or_null("SkateHud") as SkateHud
	if hud == null:
		hud = HUD_SCENE.instantiate() as SkateHud
		hud.name = "SkateHud"
		root.add_child(hud)
	hud.player_hud = rider.hud
	hud.watch(combo)
	hud.show_moves(true)
	_shown_on = hud
	_start_music()


func _on_dismounted() -> void:
	_stop_music()
	if is_instance_valid(_shown_on):
		_shown_on.show_moves(false)
	if get_no_ride_place() != &"":
		combo.fail()   # (into the water)
	else:
		combo.bank()
	_fx.stop()
	_reset_ride()
	_grind_voice.stop()


func _reset_ride() -> void:
	state = State.ROLL
	_off_wire = false
	_riff.clear()
	trick = &""
	grab = &""
	grind_style = &""
	manual = false
	coffin = false
	_coffin_blend = 0.0
	_coffin_time = 0.0
	_steer = 0.0
	_crouch = 0.0
	_charge = 0.0
	_jump_armed = false
	_push = -1.0
	_slide = 0.0
	_sliding = false
	_lean = 0.0
	_dip = 0.0
	_pop = 0.0
	_popped = 0.0
	_slope = 0.0
	_recent_slope = 0.0
	_air_time = 0.0
	_spin = 0.0
	_settle = 0.0
	_vert = false
	_vert_turn = 0.0
	_slow_view = 0.0
	_trick_at = 1.0
	_grab_blend = 0.0
	_aim = null
	_grind = null
	_grind_wait = 0.0
	_manual_blend = 0.0
	_jump_down = false
	_queued = false
	_late = 0.0
	_buffer = 0.0
	_kick = 0.0
	_air_scored = false
	_grab_scored = false
	_slide_time = 0.0
	_asked_time = 0.0
	_key_grab = &""


# ------------------------------------------------------------------------------------------ riding
func _drive(delta: float) -> void:
	_grind_wait = maxf(0.0, _grind_wait - delta)
	_slow_view = maxf(0.0, _slow_view - delta)
	_buffer = maxf(0.0, _buffer - delta)
	_kick = move_toward(_kick, 0.0, 3.0 * delta)
	match state:
		State.ROLL:
			_drive_roll(delta)
		State.AIR:
			_drive_air(delta)
		State.GRIND:
			_drive_grind(delta)
	if rider == null:
		return   # (thrown off)
	_jump_down = jump_held
	_update_score(delta)
	_update_fx()
	_update_looks(delta)
	_apply_visual()
	_update_sounds()


## Grabs, grinds, manuals and slides are worth more the longer they last; and the combo's clock runs while you only roll.
func _update_score(delta: float) -> void:
	if state == State.AIR and grab != &"" and _grab_blend > 0.55:
		var worth: Array = GRAB_POINTS.get(grab, [120, 260.0])
		if not _grab_scored:
			_grab_scored = true
			_air_scored = true
			_score(NAMES[grab], worth[0], _sound_of(grab))
		combo.extend(float(worth[1]) * delta)
	if state == State.GRIND:
		combo.extend(220.0 * delta)
	if manual:
		combo.extend(160.0 * delta)
	if coffin:
		var lain := _coffin_time
		_coffin_time += delta
		if lain < 0.35 and _coffin_time >= 0.35:
			_score(NAMES[&"coffin"], POINTS[&"coffin"], _sound_of(&"coffin"))
		elif _coffin_time > 0.35:
			combo.extend(200.0 * delta)
	else:
		_coffin_time = 0.0
	if _sliding and state == State.ROLL:
		var before := _slide_time
		_slide_time += delta
		if before < 0.25 and _slide_time >= 0.25:
			_score("Powerslide", 80, &"trick_powerslide")
		elif _slide_time > 0.25:
			combo.extend(120.0 * delta)
	else:
		_slide_time = 0.0
	if state != State.ROLL or manual or _sliding or coffin:
		combo.hold()
	else:
		combo.run_down(delta * (1.0 if absf(speed) > 0.6 else 2.5))
	_play_riff(delta)


## One trick's sound at a time, `riff_gap` apart: a landing that counts several at once becomes a short run of notes.
func _play_riff(delta: float) -> void:
	_riff_wait = maxf(0.0, _riff_wait - delta)
	if _riff_wait <= 0.0 and not _riff.is_empty():
		Cues.play(self, _riff.pop_front(), riff_volume_db)
		_riff_wait = riff_gap


static func _sound_of(move: StringName) -> StringName:
	return StringName("trick_" + String(SOUND_NAMES.get(move, move)))


## Counts a trick; `sound` is its cue (the same for the switch and the on-a-wire versions of it).
func _score(text: String, points: int, sound: StringName) -> void:
	_riff.append(sound)
	if switch_stance:
		text = "Switch " + text
		points = int(points * 1.2)
	combo.add(text, points)


func _score_spin(half_turns: float) -> void:
	var count := absi(int(half_turns))
	if count > 0:
		_air_scored = true
		# (anything past a 720 shares its sound)
		_score("%d Spin" % (180 * count), SPIN_POINTS[mini(count, SPIN_POINTS.size()) - 1], StringName("trick_%d" % (180 * mini(count, 4))))


func _update_fx() -> void:
	if _sliding and state == State.ROLL and is_on_floor():
		_fx.set_dust(true, global_position)
	else:
		_fx.set_dust(false)
	_fx.set_wind(smoothstep(8.5, 13.5, absf(speed)))
	if state == State.GRIND and _grind != null:
		_fx.set_sparks(true, global_position + Vector3.UP * 0.02, -_grind.direction() * _grind_way)
	else:
		_fx.set_sparks(false)


## The direction along the ground under you, in the way you are going.
func _along_ground(normal: Vector3) -> Vector3:
	var flat := get_forward()
	return (flat - normal * flat.dot(normal)).normalized()


func _drive_roll(delta: float) -> void:
	var grounded := is_on_floor()
	var normal := _ground_normal() if grounded else Vector3.UP
	var along := _along_ground(normal)
	var slope := asin(clampf(along.y, -1.0, 1.0))
	if grounded:
		speed -= GRAVITY * along.y * delta
		# pumping: staying low while the ground curves up under you (into a ramp, or out of it on the way down)
		var curve := slope - _slope
		if crouch_held and speed > 1.0 and curve > 0.0 and curve < 0.4:
			speed += pump_gain * curve
		_slope = slope
		_recent_slope = maxf(slope, _recent_slope - 2.5 * delta)
	_drive_brake_and_push(delta, along)
	_drive_coffin()
	var drag := rolling_drag + air_drag * speed * speed * (tuck_drag if crouch_held or coffin else 1.0)
	speed = move_toward(speed, 0.0, drag * delta)
	if absf(speed) < 0.06 and throttle == 0.0 and absf(along.y) < 0.04:
		speed = 0.0
	speed = clampf(speed, -max_speed, max_speed)
	if speed < -0.35 and along.y > 0.12 and throttle > -0.2:
		_roll_back()   # (did not make it up: back down the other way round)
		along = _along_ground(normal)
	_drive_turn(delta)
	along = _along_ground(normal)
	# Space: load, let go to jump.
	if jump_held:
		_jump_armed = true
		_charge = move_toward(_charge, 1.0, delta / ollie_charge_seconds)
	elif _jump_armed and (grounded or _air_time < 0.12):
		_jump_armed = false
		Stats.add(&"ollies")
		_ollie(along)
		return
	velocity = along * speed
	if not grounded:
		velocity.y -= GRAVITY * delta
	var before := velocity
	_step_up(delta)
	move_and_slide()
	_hit_things(before, true)
	if rider == null:
		return
	if grounded and not is_on_floor():
		_hug_curve(slope)
	if is_on_floor():
		_air_time = 0.0
		if manual and _floor_body() != _manual_body:
			manual = false
	else:
		_air_time += delta
		# (going up off a lip you fly at once, keeping the climb; over a flat edge there is a moment's grace)
		if _air_time > 0.07 or (grounded and before.y > 0.6):
			_leave_ground(before)


## The slope of the ground under the board, taken from the face of what is straight below. (Not from what the round body
## touches: against the edge of a curb that is a slant that is not there, and it used to throw you in the air.)
func _ground_normal() -> Vector3:
	var under := _surface_under()
	return under if under != Vector3.ZERO else Vector3.UP


## ZERO when there is no ground to stand on straight below (within reach of the steepest ramp).
func _surface_under() -> Vector3:
	var middle := global_position + Vector3.UP * BODY_RADIUS
	var reach := BODY_RADIUS / cos(floor_max_angle) + 0.14
	var query := PhysicsRayQueryParameters3D.create(middle, middle + Vector3.DOWN * reach, 1, _skip())
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or (hit.normal as Vector3).y < cos(floor_max_angle):
		return Vector3.ZERO
	return hit.normal


## Going up into a curve the body can lift off by a hair between two flat pieces of it: pull it back on, unless the
## ground really falls away (the top of the ramp, an edge).
func _hug_curve(slope: float) -> void:
	var under := _surface_under()
	if under == Vector3.ZERO or slope < 0.05:
		return
	if asin(clampf(_along_ground(under).y, -1.0, 1.0)) >= slope - 0.06:
		apply_floor_snap()


func _drive_brake_and_push(delta: float, along: Vector3) -> void:
	_sliding = false
	if throttle < -0.2:
		_push = -1.0
		if speed > slide_min_speed and absf(steer_input) > 0.4:
			_sliding = true
			speed = move_toward(speed, 0.0, slide_deceleration * delta)
		elif speed > 0.05:
			speed = move_toward(speed, 0.0, brake_deceleration * delta)
		elif along.y < 0.12:
			speed = move_toward(speed, -back_speed, 2.2 * delta)
		return
	var may_push := rider != null and GameState.can_exert() and throttle > 0.2 and not crouch_held and not jump_held and speed < push_top_speed and along.y < 0.35 \
			and is_on_floor() and not manual and not coffin
	if _push < 0.0:
		if may_push:
			_push = 0.0
			exertion += 1.5
		return
	if crouch_held or jump_held:
		_push = -1.0
		return
	var before := _push
	_push += delta / push_seconds
	if before < 0.22 and _push >= 0.22:
		Cues.at(self, &"deck_push", -8.0, randf_range(0.9, 1.1))
		_fx.puff(global_position + global_basis.x * 0.2 * _stance(), 0.12)
	if _push > 0.22 and _push < 0.64:   # (the foot is on the ground, sweeping back)
		var gain := push_gain * clampf(1.0 - speed / (push_top_speed + 0.6), 0.28, 1.0)
		speed = move_toward(speed, 0.0, 8.0 * delta) if speed < -0.05 else speed + gain * delta / (0.42 * push_seconds)
	if _push >= 1.0:
		_push = -1.0


func _drive_turn(delta: float) -> void:
	_steer = move_toward(_steer, steer_input, 9.0 * delta)
	var rate := kick_turn_rate
	if absf(speed) > 0.8:
		rate = minf(turn_rate, turn_grip / absf(speed)) * (1.2 if crouch_held else 1.0)
	if _sliding:
		rate *= 0.7
	if manual or coffin:
		rate *= 0.35
	if absf(_slope) > 0.5:
		rate *= 0.35   # (high on a ramp you hold your line)
	var yaw := -_steer * rate
	if speed < -0.1:
		yaw = -yaw
	rotation.y = wrapf(rotation.y + yaw * delta, -PI, PI)


## Rolling back down: the way you are going is now behind you, and you ride it switch.
func _roll_back() -> void:
	rotation.y = wrapf(rotation.y + PI, -PI, PI)
	speed = -speed
	_slope = -_slope
	_recent_slope = 0.0
	_pitch = -_pitch
	switch_stance = not switch_stance
	_slow_view = 0.8


# ------------------------------------------------------------------------------------------ jumping and flying
func _ollie(along: Vector3) -> void:
	exertion += 4.0
	var power := lerpf(ollie_speed_min, ollie_speed_max, _charge)
	_charge = 0.0
	Cues.at(self, &"deck_pop", 0.0, randf_range(0.95, 1.08))
	_pop = 1.0
	_kick = 0.6
	_fx.puff(global_position - get_forward() * 0.25, 0.2)
	var steep := maxf(_slope, _recent_slope) > deg_to_rad(vert_angle_degrees) and speed > 1.0
	var take_off := along * speed
	if steep:
		take_off.y += power * 0.55
		_start_air(take_off)
		_go_vert()
	else:
		take_off.y += power
		_start_air(take_off)
		_aim_for_edge()
	_choose_trick(_predict_air(velocity))


## Rolled off an edge, a kicker or the top of a ramp without jumping.
func _leave_ground(with: Vector3) -> void:
	var steep := _recent_slope > deg_to_rad(vert_angle_degrees) and with.y > 1.0
	var loaded := _jump_armed
	var charge := _charge
	_start_air(with)
	if loaded:
		_late = 0.22
		_charge = charge
	if steep:
		_go_vert()
	var air := _predict_air(velocity)
	if air > 0.75 and not loaded:
		grab = GRABS.pick_random()


func _start_air(with: Vector3) -> void:
	state = State.AIR
	grind_style = &""
	velocity = with
	_air_time = 0.08
	_air_left = 1.0
	_spin = 0.0
	trick = &""
	grab = &""
	_grab_by_hand = false
	_trick_at = 1.0
	_aim = null
	_push = -1.0
	_sliding = false
	_jump_armed = false
	_charge = 0.0
	_vert = false
	manual = false
	coffin = false
	_queued = false
	_late = 0.0
	_takeoff_y = global_position.y
	_air_scored = false
	_grab_scored = false


## Off the top of a steep ramp: straight up, a half turn, and back down onto it.
func _go_vert() -> void:
	var total := velocity.length()
	var up := total * 0.93
	var air := maxf(2.0 * up / GRAVITY, 0.3)
	var back := clampf(0.42 / air, 0.35, 1.6)
	var forward := get_forward()
	velocity = Vector3.UP * up - forward * back
	_vert = true
	_vert_turn = PI * (-1.0 if steer_input > 0.0 else 1.0)
	_vert_rate = PI / (air * 0.62)
	_vert_pitch = maxf(_recent_slope, 0.9)
	_slow_view = air + 0.5


## Seconds in the air if you take off with `with` from here.
func _predict_air(with: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var from := global_position
	var last := from + Vector3.UP * 0.05
	var step := 0.07
	for i in range(1, 36):
		var t := step * i
		var at := from + Vector3(with.x * t, with.y * t - 0.5 * GRAVITY * t * t, with.z * t)
		if with.y - GRAVITY * t < 0.0:
			var query := PhysicsRayQueryParameters3D.create(last, at, 1, [get_rid()])
			if not space.intersect_ray(query).is_empty():
				return t
		last = at
	return step * 36.0


## Seconds until the ground under you.
func _time_to_ground() -> float:
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.25, global_position + Vector3.DOWN * 12.0, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return 2.0
	var height := maxf(0.0, global_position.y - (hit.position as Vector3).y)
	return (velocity.y + sqrt(maxf(0.0, velocity.y * velocity.y + 2.0 * GRAVITY * height))) / GRAVITY


## Picks what to do with `air` seconds of it: only what can be finished, not twice the same in a row.
func _choose_trick(air: float) -> void:
	var held := _held_lesson(air)
	if held != &"":
		_do_lesson(held)
		return
	if _vert_turn != 0.0:
		if air > 0.5:
			grab = RANDOM_GRABS.pick_random()
		return
	var names: Array[StringName] = []
	var weights: Array[float] = []
	for key: StringName in FLIPS:
		var data: Array = FLIPS[key]
		if air >= float(data[3]) and key != _last_trick and not CoolKids.LESSONS.has(key):
			names.append(key)
			weights.append(float(data[4]))
	if air >= 0.7:
		for key in RANDOM_GRABS:
			if key != _last_trick:
				names.append(key)
				weights.append(0.45)
	var total := 0.0
	for weight in weights:
		total += weight
	var roll := randf() * total
	for i in names.size():
		roll -= weights[i]
		if roll <= 0.0:
			start_trick(names[i])
			return
	start_trick(&"ollie")


## Starts a certain flip or grab (the jump picks one by itself; this is also for tests and scripted moments).
func start_trick(key: StringName) -> void:
	_last_trick = key
	if FLIPS.has(key):
		trick = key
		_trick_at = 0.0 if key != &"ollie" else 1.0
		if key == &"ollie":
			_air_scored = true
			_score(NAMES[key], POINTS[key], _sound_of(key))
	else:
		grab = key


## A flip asked for in mid air, if there is time left to finish one. False when there is not.
func _throw_flip() -> bool:
	var names: Array[StringName] = []
	var weights: Array[float] = []
	var total := 0.0
	for key: StringName in FLIPS:
		var data: Array = FLIPS[key]
		if key != &"ollie" and key != _last_trick and float(data[2]) + 0.05 <= _air_left and not CoolKids.LESSONS.has(key):
			names.append(key)
			weights.append(float(data[4]))
			total += float(data[4])
	if names.is_empty():
		return false
	var roll := randf() * total
	var pick := names[0]
	for i in names.size():
		roll -= weights[i]
		if roll <= 0.0:
			pick = names[i]
			break
	grab = &""
	_grab_by_hand = false
	_grab_scored = false
	_grab_blend = 0.0
	_kick = maxf(_kick, 0.35)
	Cues.at(self, &"deck_pop", -6.0, 1.3)
	start_trick(pick)
	return true


## Jumping beside an edge: lift enough to get on it and remember it, to steer for it.
func _aim_for_edge() -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() < 1.5:
		return
	var travel := flat.normalized()
	var skip: Array[RID] = _skip()
	var edges := GrindFinder.gather(get_world_3d(), global_position + travel * 1.8, 3.2, skip)
	if _grind != null:
		edges = edges.filter(func(e: GrindFinder.Edge) -> bool: return not e.a.is_equal_approx(_grind.a))
	for t: float in [0.18, 0.3, 0.42, 0.55]:
		var hit := GrindFinder.pick(get_world_3d(), edges, global_position + flat * t, travel, assist_reach, 0.3,
				assist_max_rise, deg_to_rad(36.0), skip)
		if hit != null:
			var rise := hit.point.y - global_position.y
			velocity.y = maxf(velocity.y, sqrt(2.0 * GRAVITY * (maxf(rise, 0.05) + 0.24)))
			_aim = hit
			return


func _skip() -> Array[RID]:
	var skip: Array[RID] = [get_rid()]
	if rider != null:
		skip.append(rider.get_rid())
	return skip


func _drive_air(delta: float) -> void:
	_air_time += delta
	var floating := absf(velocity.y) < 1.5 and not _vert
	velocity.y -= GRAVITY * (hang_gravity if floating else 1.0) * delta
	_air_left = _time_to_ground()
	if _late > 0.0:   # (rolled off a lip with the jump loaded: letting go pops off it)
		_late -= delta
		if not jump_held:
			_late = 0.0
			velocity.y += lerpf(ollie_speed_min, ollie_speed_max, _charge) * 0.75
			_charge = 0.0
			_pop = 1.0
			_kick = 0.6
			Cues.at(self, &"deck_pop", 0.0, 1.05)
			_choose_trick(_predict_air(velocity))
	elif jump_held and not _jump_down and _air_time > 0.1:   # (tapped again: another flip)
		if _trick_at < 1.0:
			_queued = true
		elif not _throw_flip():
			_buffer = 0.3
	# spinning: A/D turn you; whatever you do, it comes to rest on a half turn before the ground
	_steer = move_toward(_steer, steer_input, 5.5 * delta)
	if _vert_turn != 0.0:
		var step := minf(absf(_vert_turn), _vert_rate * delta) * signf(_vert_turn)
		rotation.y = wrapf(rotation.y + step, -PI, PI)
		_vert_turn = move_toward(_vert_turn, 0.0, absf(step))
	else:
		_drive_spin(delta)
	# the flip is finished in time, whatever happens
	if _trick_at < 1.0:
		var data: Array = FLIPS.get(trick, FLIPS[&"ollie"])
		var pace := maxf(1.0 / float(data[2]), (1.0 - _trick_at) / maxf(_air_left - 0.08, 0.02))
		_trick_at = minf(1.0, _trick_at + pace * delta)
		if _trick_at >= 1.0 and FLIPS.has(trick):
			_finish_flip()
	elif _queued:
		_queued = false
		if not _throw_flip():
			_buffer = 0.3
	elif crouch_held and grab == &"" and _air_left > 0.28 and _air_time > 0.15:
		grab = RANDOM_GRABS.pick_random()
		_grab_by_hand = true
	if _grab_by_hand and not crouch_held:
		grab = &""
		_grab_by_hand = false
	_drive_lessons(delta)
	# steering onto the edge jumped for (touch A/D and it is up to you)
	if _aim != null and absf(steer_input) < 0.2:
		var line := _aim.edge.b - _aim.edge.a
		var way := Vector3(line.x, 0.0, line.z).normalized()
		var off := Vector3(_aim.point.x - global_position.x, 0.0, _aim.point.z - global_position.z)
		off -= way * off.dot(way)
		var flat := Vector3(velocity.x, 0.0, velocity.z)
		var side := flat - way * flat.dot(way)
		if global_position.y < _aim.point.y - 0.12:   # (still under it: do not run into its side)
			off -= off.limit_length(BODY_RADIUS + 0.1)
		side = side.move_toward((off / 0.2).limit_length(4.0), 30.0 * delta)
		flat = way * flat.dot(way) + side
		velocity.x = flat.x
		velocity.z = flat.z
	# (a cable is caught on the way up too: a support wire climbs away faster than a jump does)
	if _grind_wait <= 0.0 and _vert_turn == 0.0 and _air_time > 0.12 and _try_grind(velocity.y >= 1.1):
		return
	var before := velocity
	move_and_slide()
	_hit_things(before, false)
	if rider == null:
		return
	speed = velocity.length()
	if is_on_floor() and _air_time > 0.12 and before.dot(get_floor_normal()) < 0.05:
		_land(before)


## Lying down on the board for as long as the coffin's key is held: only while really rolling, on fairly flat ground.
func _drive_coffin() -> void:
	var at := CoolKids.LESSONS.find(&"coffin")
	var held := rider != null and CoolKids.knows(&"coffin") and Input.is_action_pressed(CoolKids.LESSON_ACTIONS[at])
	coffin = held and is_on_floor() and absf(speed) > (0.8 if coffin else 1.8) and absf(_slope) < 0.45 \
			and not manual and not _sliding and not jump_held and _trick_at >= 1.0


## John's moves, asked for with the arrow keys while in the air. A flip waits for the one in hand to finish; a grab lasts
## for as long as its key is held.
func _drive_lessons(delta: float) -> void:
	_asked_time = maxf(0.0, _asked_time - delta)
	if rider == null:
		return
	for i in CoolKids.LESSONS.size():
		if CoolKids.LESSONS[i] != &"coffin" and CoolKids.knows(CoolKids.LESSONS[i]) and Input.is_action_just_pressed(CoolKids.LESSON_ACTIONS[i]):
			_asked = CoolKids.LESSONS[i]
			_asked_time = 0.35
			# (the jump has only just picked something by itself: yours takes its place)
			if _air_time < 0.25 and _trick_at < 0.75 and grab == &"":
				trick = &"ollie"
				_trick_at = 1.0
	if _key_grab != &"" and not Input.is_action_pressed(CoolKids.LESSON_ACTIONS[CoolKids.LESSONS.find(_key_grab)]):
		if grab == _key_grab:
			grab = &""
		_key_grab = &""
	if _asked_time > 0.0 and _trick_at >= 1.0 and _air_left >= _lesson_air(_asked) and grab != _asked:
		_do_lesson(_asked)


## The least air time still needed to do a learned move.
func _lesson_air(move: StringName) -> float:
	if FLIPS.has(move):
		return float(FLIPS[move][2]) + 0.05
	if move == &"coffin":
		return INF   # (on the ground only)
	return 0.34 if move == &"jesus" else 0.28


## The learned move whose key is down as you take off (&"" = none).
func _held_lesson(air: float) -> StringName:
	if rider == null:
		return &""
	for i in CoolKids.LESSONS.size():
		var move := CoolKids.LESSONS[i]
		if CoolKids.knows(move) and Input.is_action_pressed(CoolKids.LESSON_ACTIONS[i]) and air >= _lesson_air(move):
			return move
	return &""


func _do_lesson(move: StringName) -> void:
	_asked_time = 0.0
	if not FLIPS.has(move):
		_key_grab = move
		_grab_by_hand = false
		_grab_scored = false
		_grab_blend = 0.0
		grab = move
		return
	grab = &""
	_grab_by_hand = false
	_kick = maxf(_kick, 0.35)
	start_trick(move)


## The board is back under your feet: it counts.
func _finish_flip() -> void:
	_trick_at = 1.0
	_air_scored = true
	_score(NAMES[trick], POINTS[trick], _sound_of(trick))


## A/D in the air turns the board and you with it, for as long as it is held: nothing squares it up for you (see _land).
## A little drop (rolling off a curb while carving) is too short to turn in.
func _drive_spin(delta: float) -> void:
	if _vert or absf(steer_input) <= 0.2 or _air_time <= 0.1:
		return
	if _spin == 0.0 and _air_time + _air_left < spin_min_air:
		return
	_spin -= signf(steer_input) * spin_rate * delta


func _land(coming: Vector3) -> void:
	var normal := _ground_normal()
	var into := -coming.dot(normal)
	var limit := hard_landing_speed + (crouch_absorb if crouch_held else 0.0)
	if _off_wire:
		limit = 1000.0
		_off_wire = false
	if _vert:   # (dropping back into the curve it left: much kinder than a flat landing)
		limit *= 1.45
	var half_turns := roundf(_spin / PI)
	var left_over := _spin - half_turns * PI   # (the board against your line, either end first)
	var off := absf(left_over)
	if into > limit:
		last_bail = &"hard"
		_bail(into, coming)
		return
	# Across the way you are going: the wheels catch and you come off. (Hardly moving, there is no line to be off.)
	if off > deg_to_rad(spin_tolerance_degrees) and Vector2(coming.x, coming.z).length() > 1.5:
		last_bail = &"crooked"
		_bail(maxf(into, 2.0), coming)
		return
	# what the air was worth
	_score_spin(half_turns)
	if _vert:
		_air_scored = true
		_score("Vert Air", 250, &"trick_vert_air")
	elif _air_time > 1.15:
		_air_scored = true
		_score("Big Air", 300, &"trick_big_air")
	var drop := _takeoff_y - global_position.y
	if drop > 1.7:
		_air_scored = true
		_score("%d m Drop" % roundi(drop), roundi(drop) * 160, &"trick_drop")
	if posmod(int(half_turns), 2) == 1:
		switch_stance = not switch_stance
	_spin = 0.0
	_settle = left_over
	if _vert_turn != 0.0:
		rotation.y = wrapf(rotation.y + _vert_turn, -PI, PI)
		_vert_turn = 0.0
	# Keep the speed along the ground: coming down into a ramp sends you off down it.
	var along_ground := coming - normal * coming.dot(normal)
	var flat := Vector3(along_ground.x, 0.0, along_ground.z)
	if flat.length() > 0.25:
		rotation.y = atan2(-flat.x, -flat.z)
	speed = along_ground.length()
	if _vert:   # (set back down into the ramp it came from: the ramp turns the fall into speed)
		speed = maxf(speed, coming.length() * 0.9)
	speed *= 1.0 - 0.12 * minf(off, 0.8)   # (put down askew: a bit of speed lost)
	if _air_scored and off < 0.25 and speed > 1.0:   # (put down clean: a little push for it)
		speed = minf(speed + 0.5, maxf(speed, push_top_speed + 2.5))
	var along := _along_ground(normal)
	_slope = asin(clampf(along.y, -1.0, 1.0))
	_recent_slope = _slope
	velocity = along * speed
	state = State.ROLL
	_air_time = 0.0
	_vert = false
	trick = &""
	grab = &""
	_trick_at = 1.0
	_aim = null
	_dip = clampf(0.25 + into / limit, 0.0, 1.0)
	Cues.at(self, &"deck_land", -8.0 + into * 1.4, randf_range(0.92, 1.06))
	if into > 2.5:
		rider.add_shake(clampf(into * 0.05, 0.1, 0.55), 0.22)
		_kick = maxf(_kick, 0.45)
		_fx.puff(global_position, clampf(into / 8.0, 0.2, 1.0))
	_check_manual()
	if _buffer > 0.0 and not jump_held:   # (tapped just before touching down: up again at once)
		_buffer = 0.0
		_charge = 0.55
		_ollie(along)


## Landing on top of a low block (clear air to both sides of you): roll it out on two wheels.
func _check_manual() -> void:
	var space := get_world_3d().direct_space_state
	var right := Vector3(-get_forward().z, 0.0, get_forward().x)
	var raised := 0
	for s: float in [-1.4, 1.4]:
		var from := global_position + right * s + Vector3.UP * 0.4
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 1.8, 1, _skip()))
		if not hit.is_empty() and global_position.y - (hit.position as Vector3).y > 0.15:
			raised += 1
	if raised == 2 and speed > 1.5:
		manual = true
		_manual_end = 1.0 if randf() < 0.6 else -1.0
		_manual_body = _floor_body()
		_score("Manual" if _manual_end > 0.0 else "Nose Manual", 120, &"trick_manual" if _manual_end > 0.0 else &"trick_nose_manual")


func _floor_body() -> Object:
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.3, global_position + Vector3.DOWN * 0.4, 1, _skip())
	return get_world_3d().direct_space_state.intersect_ray(query).get("collider")


# ------------------------------------------------------------------------------------------ grinding
func _try_grind(wires_only: bool = false) -> bool:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() < 1.2:
		return false
	var skip := _skip()
	var edges := GrindFinder.gather(get_world_3d(), global_position, 1.8, skip)
	# (the edge jumped for catches from a little further)
	var reach := grind_reach if _aim == null else maxf(grind_reach, 0.8)
	var hit: GrindFinder.Hit = null
	if not wires_only:
		hit = GrindFinder.pick(get_world_3d(), edges, global_position, flat.normalized(), reach, 0.34, 0.3, deg_to_rad(40.0), skip)
	if hit == null:   # (a cable is more forgiving: there is nothing beside it to run into)
		var wires := edges.filter(func(e: GrindFinder.Edge) -> bool: return e.wire)
		if not wires.is_empty():
			hit = GrindFinder.pick(get_world_3d(), wires, global_position, flat.normalized(), 1.0, 0.45, 0.75, deg_to_rad(40.0), skip)
	if hit == null:
		return false
	return start_grind(hit)


## Locks onto the edge in `hit`. False when there is not enough speed along it.
func start_grind(hit: GrindFinder.Hit) -> bool:
	var along := hit.edge.direction() * hit.way
	var onto := velocity.dot(along)
	if onto < 1.2:
		return false
	var crossways := absf(sin(_spin))
	state = State.GRIND
	_grind = hit.edge
	_grind_way = hit.way
	speed = onto
	global_position = hit.point
	velocity = along * speed
	rotation.y = atan2(-along.x, -along.z)
	if _trick_at < 1.0 and FLIPS.has(trick):
		_finish_flip()
	grind_style = &"boardslide" if crossways > 0.7 else GRINDS.pick_random()
	_grind_side = 1.0 if randf() < 0.5 else -1.0
	var half_turns := roundf(_spin / PI)
	_score_spin(half_turns)
	if posmod(int(half_turns), 2) == 1:
		switch_stance = not switch_stance
	_spin = 0.0
	_vert = false
	_vert_turn = 0.0
	if hit.edge.wire:
		_score("Wire " + NAMES[grind_style], int(POINTS[grind_style] * wire_bonus), _sound_of(grind_style))
	else:
		_score(NAMES[grind_style], POINTS[grind_style], _sound_of(grind_style))
	_queued = false
	_late = 0.0
	_kick = 1.0
	_shake_rider(0.2)
	trick = &""
	grab = &""
	_trick_at = 1.0
	_aim = null
	_lean_off = 0.0
	_grind_time = 0.0
	_slope = asin(clampf(along.y, -1.0, 1.0))
	_dip = 0.5
	Cues.at(self, &"deck_land", -6.0, 1.3)
	reset_physics_interpolation()
	return true


func _shake_rider(amount: float) -> void:
	if rider != null:
		rider.add_shake(amount, 0.15)


func _drive_grind(delta: float) -> void:
	_grind_time += delta
	var along := _grind.direction() * _grind_way
	var rail := _grind.side == Vector3.ZERO
	if _grind.wire:
		# a cable carries you: climbing it costs little, and you never stall on it
		speed -= GRAVITY * along.y * delta * (wire_climb if along.y > 0.0 else 0.5)
		speed = clampf(move_toward(speed, 0.0, wire_drag * delta), wire_min_speed, max_speed)
	else:
		speed -= GRAVITY * along.y * delta
		speed = move_toward(speed, 0.0, (rail_drag if rail else ledge_drag) * delta)
	_slope = asin(clampf(along.y, -1.0, 1.0))
	if speed < 0.8:
		_leave_grind(along, _open_side(along) * 0.8, 1.2)
		return
	if jump_held:
		_jump_armed = true
		_charge = move_toward(_charge, 1.0, delta / ollie_charge_seconds)
	elif _jump_armed:
		_jump_armed = false
		var right := Vector3(-along.z, 0.0, along.x).normalized()
		var aside := right * steer_input * 1.4 if absf(steer_input) > 0.2 else _open_side(along) * 0.55
		var power := lerpf(ollie_speed_min, ollie_speed_max, _charge) * 0.9
		_charge = 0.0
		Cues.at(self, &"deck_pop", 0.0, 1.1)
		_pop = 1.0
		_leave_grind(along, aside, power)
		_aim_for_edge()
		_grind = null
		_choose_trick(_predict_air(velocity))
		return
	_lean_off = _lean_off + delta if absf(steer_input) > 0.7 and _grind_time > 0.2 else 0.0
	if _lean_off > 0.28:   # (leaning far over: off that side)
		var right := Vector3(-along.z, 0.0, along.x).normalized()
		_leave_grind(along, right * signf(steer_input) * 1.5, 1.6)
		return
	var next := global_position + along * speed * delta
	var span := _grind.b - _grind.a
	var t := (next - _grind.a).dot(span) / span.length_squared()
	if t < 0.0 or t > 1.0:
		var skip := _skip()
		var end := _grind.b if t > 1.0 else _grind.a
		var edges := GrindFinder.gather(get_world_3d(), end, 1.0, skip)
		var old := _grind
		edges = edges.filter(func(e: GrindFinder.Edge) -> bool: return not (e.a.is_equal_approx(old.a) and e.b.is_equal_approx(old.b)))
		var more := GrindFinder.pick(get_world_3d(), edges, end + along * 0.12, Vector3(along.x, 0.0, along.z).normalized(),
				0.16, 0.12, 0.12, deg_to_rad(30.0), skip)
		if more == null:   # (the end of it: off you go)
			_leave_grind(along, Vector3.ZERO, maxf(along.y * speed, 1.0))
			return
		_grind = more.edge
		_grind_way = more.way
		next = more.point
		along = _grind.direction() * _grind_way
	else:
		next = _grind.a + span * t
	var ahead := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.55, next + along * 0.3 + Vector3.UP * 0.55, 1, _skip())
	if not get_world_3d().direct_space_state.intersect_ray(ahead).is_empty():
		speed *= 0.25   # (something in the way along it: hop off to the side)
		_leave_grind(along, _open_side(along) * 1.8, 2.2)
		return
	global_position = next
	velocity = along * speed
	rotation.y = atan2(-along.x, -along.z)


## The side of the edge there is room to hop down on (flat).
func _open_side(along: Vector3) -> Vector3:
	if _grind != null and _grind.side != Vector3.ZERO:
		return _grind.side
	var right := Vector3(-along.z, 0.0, along.x).normalized()
	return right * _grind_side


func _leave_grind(along: Vector3, aside: Vector3, up: float) -> void:
	if _grind != null and _grind.wire:
		_off_wire = true
	var with := along * speed + aside
	with.y = maxf(up, along.y * speed)
	_start_air(with)
	_grind_wait = 0.35
	global_position.y += 0.03


# ------------------------------------------------------------------------------------------ knocks
## A curb or a crack just ahead: lift the board onto it before the body reaches its edge.
func _step_up(delta: float) -> void:
	if not is_on_floor():
		return
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var ahead := flat.length() * delta
	if ahead < 0.001:
		return
	var way := flat.normalized()
	var space := get_world_3d().direct_space_state
	var low := global_position + Vector3.UP * 0.025
	var face := space.intersect_ray(PhysicsRayQueryParameters3D.create(low, low + way * (BODY_RADIUS + ahead + 0.05), 1, _skip()))
	if face.is_empty() or (face.normal as Vector3).y > 0.35:
		return   # (nothing, or a ramp: that is ridden, not stepped)
	var over: Vector3 = (face.position as Vector3) + way * 0.03
	over.y = global_position.y + step_height + 0.1
	var top := space.intersect_ray(PhysicsRayQueryParameters3D.create(over, over + Vector3.DOWN * (step_height + 0.1), 1, _skip()))
	if top.is_empty():
		return
	var rise: float = (top.position as Vector3).y - global_position.y
	if rise < 0.01 or rise > step_height or test_move(global_transform, Vector3.UP * (rise + 0.02)):
		return
	global_position.y += rise + 0.012
	_popped = maxf(_popped - rise, -step_height)
	speed *= 1.0 - rise * 0.25
	_dip = maxf(_dip, rise * 2.5)


## After moving: did something stop us? `before` is the velocity we tried to move with.
func _hit_things(before: Vector3, grounded: bool) -> void:
	for i in get_slide_collision_count():
		var knock := get_slide_collision(i)
		var normal := knock.get_normal()
		if normal.y > cos(floor_max_angle):
			continue
		var loose := knock.get_collider() as RigidBody3D
		if loose != null:
			loose.apply_central_impulse(-normal * minf(before.length(), 5.0) * 0.6)
			continue
		var flat_normal := Vector3(normal.x, 0.0, normal.z).normalized()
		var flat := Vector3(before.x, 0.0, before.z)
		var into := -flat.dot(flat_normal)
		if into < 0.35:
			continue
		if into > wall_bail_speed:
			last_bail = &"wall"
			_bail(into, before)
			return
		if grounded:   # a soft bump: slide along it, or stop dead in front of it
			var slid := flat - flat_normal * flat.dot(flat_normal)
			if slid.length() > 0.6 and into < flat.length() * 0.8:
				var yaw := atan2(-slid.x, -slid.z) + (PI if speed < 0.0 else 0.0)
				rotation.y = rotate_toward(rotation.y, yaw, 0.2)
				speed = signf(speed) * slid.length()
			else:
				speed = -speed * 0.12
		return


## Off you come, flying; the board goes its own way.
func _bail(impact: float, with: Vector3) -> void:
	combo.fail()
	_fx.stop()
	var who := rider
	var flat := Vector3(with.x, 0.0, with.z)
	var forward := flat.normalized() if flat.length() > 0.5 else get_forward()
	var launch := forward * clampf(flat.length() * 0.85, 1.5, 9.0) + Vector3.UP * clampf(1.4 + impact * 0.2, 1.5, 4.0)
	var spin := Vector3(forward.z, 0.0, -forward.x) * -randf_range(2.5, 4.5) + Vector3.UP * randf_range(-2.0, 2.0)
	Cues.at(self, &"deck_land", 4.0, 0.7)
	who.crash_off_vehicle(maxf(impact, 4.5), launch, spin)
	if rider != null:
		return
	speed = clampf(flat.length() * 0.6, 1.0, 7.0)
	rotation.y = wrapf(atan2(-forward.x, -forward.z) + randf_range(-0.6, 0.6), -PI, PI)
	velocity = get_forward() * speed + Vector3.UP * randf_range(1.5, 3.0)
	_tumble = 1.0
	cast_off(who)


# ------------------------------------------------------------------------------------------ looks
func _update_looks(delta: float) -> void:
	var low := 0.0
	if _jump_armed:
		low = 0.35 + 0.65 * _charge
	if crouch_held:
		low = maxf(low, 0.8)
	match state:
		State.AIR:
			low = maxf(low, 0.45 if _air_left > 0.18 else 0.25)
			if grab == &"jesus":
				low = 0.0   # (stretched out straight)
			elif grab != &"" and _air_left > 0.2:
				low = maxf(low, 1.0)   # (folded up to reach the board)
		State.GRIND:
			low = maxf(low, 0.38)
		State.ROLL:
			if _sliding:
				low = maxf(low, 0.55)
	_dip = move_toward(_dip, 0.0, 2.6 * delta)
	_settle = move_toward(_settle, 0.0, 5.0 * delta)
	_popped = move_toward(_popped, 0.0, 1.1 * delta)
	_pop = move_toward(_pop, 0.0, 4.5 * delta)
	_crouch = lerpf(_crouch, clampf(low + _dip * 0.6, 0.0, 1.0), 1.0 - exp(-14.0 * delta))
	var grabbing := grab != &"" and state == State.AIR and _trick_at >= 1.0 and _air_left > 0.16
	_grab_blend = move_toward(_grab_blend, 1.0 if grabbing else 0.0, delta * 7.0)
	_push_blend = move_toward(_push_blend, 1.0 if _push >= 0.0 and state == State.ROLL else 0.0, delta * 6.0)
	_slide = move_toward(_slide, 1.0 if _sliding and state == State.ROLL else 0.0, delta * 6.0)
	_manual_blend = move_toward(_manual_blend, 1.0 if manual else 0.0, delta * 6.0)
	_coffin_blend = move_toward(_coffin_blend, 1.0 if coffin else 0.0, delta * 3.5)
	var still := rider != null and state == State.ROLL and absf(speed) < 0.25 and is_on_floor() and _push < 0.0 \
			and not jump_held and not crouch_held and not manual and not coffin and _trick_at >= 1.0
	_still_for = _still_for + delta if still else 0.0
	_idle_blend = move_toward(_idle_blend, 1.0 if _still_for > 0.35 else 0.0, delta * (2.5 if _still_for > 0.35 else 5.0))
	var carve := _steer * clampf(absf(speed) / 6.0, 0.0, 1.0) * 0.3 if state == State.ROLL else 0.0
	_lean = lerpf(_lean, carve, 1.0 - exp(-9.0 * delta))
	var pitch := _slope
	var sink := 0.0
	if state == State.AIR:
		pitch = clampf(velocity.y * 0.04, -0.25, 0.25)
		if _vert:   # (straight up: nose up, over the top, nose down)
			pitch = _vert_pitch * cos(PI - absf(_vert_turn))
	elif state == State.ROLL and is_on_floor():
		sink = -BODY_RADIUS * (1.0 / maxf(cos(_slope), 0.4) - 1.0)
	_pitch = lerpf(_pitch, pitch, 1.0 - exp(-(18.0 if state == State.ROLL else 9.0) * delta))
	_sink = lerpf(_sink, sink, 1.0 - exp(-18.0 * delta))
	_wheel_angle = wrapf(_wheel_angle + speed / WHEEL_RADIUS * delta, -PI, PI)


## +1: left foot first (regular), -1: right foot first.
func _stance() -> float:
	return -1.0 if switch_stance else 1.0


func _apply_visual() -> void:
	var turned := Basis(Vector3.UP, _spin + _settle + _slide * 1.25 * _stance())
	var shown := turned * Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, -_lean)
	visual.transform = Transform3D(shown, Vector3(0.0, _sink + _popped, 0.0))
	_board.transform = _board_place()
	for wheel in _wheels:
		wheel.basis = Basis(Vector3.RIGHT, -_wheel_angle)


## The tipping of the board that the feet follow (nose up at take-off, manuals, grinds).
func _deck_tip() -> Transform3D:
	var pitch := _pop * 0.38
	var yaw := 0.0
	var around := 0.0   # z of the point it tips about
	if _manual_blend > 0.0:
		pitch += 0.2 * _manual_end * _manual_blend
		around = AXLE * _manual_end
	if state == State.GRIND:
		match grind_style:
			&"five_o":
				pitch += 0.24
				around = AXLE
			&"nosegrind":
				pitch -= 0.24
				around = -AXLE
			&"boardslide":
				yaw = PI * 0.5 * _grind_side
			&"crooked":
				pitch -= 0.17
				yaw = 0.38 * _grind_side
				around = -AXLE
	var pivot := Vector3(0.0, 0.03, around)
	return Transform3D(Basis(), pivot) * Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), Vector3.ZERO) \
			* Transform3D(Basis(), -pivot)


## How high the board comes up under you (a grab tucks it up; a boardslide rides on the middle of the deck).
func _deck_lift() -> float:
	var lift_by := 0.0 if grab == &"jesus" else 0.26 * _grab_blend
	if state == State.GRIND and grind_style == &"boardslide":
		lift_by -= 0.06
	return lift_by


## The whole board: the tip, plus the flip it is doing on its own.
func _board_place() -> Transform3D:
	var place := Transform3D(Basis(), Vector3(0.0, _deck_lift(), 0.0)) * _deck_tip()
	if _trick_at < 1.0 and FLIPS.has(trick):
		var data: Array = FLIPS[trick]
		var t := smoothstep(0.0, 1.0, _trick_at)
		var middle := Vector3(0.0, 0.085, 0.0)
		var turn := Basis(Vector3.UP, int(data[1]) * PI * t) * Basis(Vector3.BACK, int(data[0]) * TAU * t * _stance())
		place = place * Transform3D(Basis(), middle) * Transform3D(turn, Vector3.ZERO) * Transform3D(Basis(), -middle)
	elif _lean != 0.0:
		place = place * Transform3D(Basis(Vector3.BACK, -_lean * 0.35), Vector3.ZERO)
	return place


func _update_parked_visual(delta: float) -> void:
	var down := is_on_floor()
	if _tumble > 0.0:
		_tumble = 0.0 if down and velocity.y <= 0.01 else _tumble
	var pitch := 0.0
	if down:
		var normal := get_floor_normal()
		var forward := get_forward()
		pitch = clampf(atan2(-(normal.x * forward.x + normal.z * forward.z), maxf(normal.y, 0.3)), -1.0, 1.0)
	_pitch = lerpf(_pitch, pitch, 1.0 - exp(-8.0 * delta))
	_sink = lerpf(_sink, 0.0, 1.0 - exp(-8.0 * delta))
	visual.transform = Transform3D(Basis(Vector3.RIGHT, _pitch), Vector3(0.0, _sink, 0.0))
	var middle := Vector3(0.0, 0.085, 0.0)
	if _tumble > 0.0:
		var turn := Basis(Vector3(0.4, 0.3, 1.0).normalized(), 13.0 * delta)
		_board.transform = Transform3D(Basis(), middle) * Transform3D(turn, Vector3.ZERO) * Transform3D(Basis(), -middle) * _board.transform
	elif not _board.transform.is_equal_approx(Transform3D.IDENTITY):
		_board.transform = _board.transform.orthonormalized().interpolate_with(Transform3D.IDENTITY, 1.0 - exp(-14.0 * delta))
	_update_sounds()


func animate(delta: float) -> void:
	if rider != null or absf(speed) < 0.01:
		return
	_wheel_angle = wrapf(_wheel_angle + speed / WHEEL_RADIUS * delta, -PI, PI)
	for wheel in _wheels:
		wheel.basis = Basis(Vector3.RIGHT, -_wheel_angle)


func _update_sounds() -> void:
	var rolling := (state == State.ROLL or rider == null) and is_on_floor() and absf(speed) > 0.35
	_set_voice(_roll_voice, rolling, clampf(absf(speed) / 9.0, 0.05, 1.0) * (1.6 if _sliding else 1.0),
			0.65 + absf(speed) * 0.065 + (0.5 if _sliding else 0.0))
	_set_voice(_grind_voice, state == State.GRIND and rider != null, 0.9, 0.8 + absf(speed) * 0.05)


func _set_voice(voice: AudioStreamPlayer3D, on: bool, loudness: float, pitch: float) -> void:
	if voice.stream == null:
		return
	if not on:
		if voice.playing:
			voice.stop()
		return
	voice.volume_db = linear_to_db(loudness) - 4.0
	voice.pitch_scale = clampf(pitch, 0.4, 2.2)
	if not voice.playing:
		voice.play()


func _on_cast_off() -> void:
	_grind_voice.stop()


## Thrown: it turns over in the air on the way down.
func launch(from: Player, with: Vector3) -> void:
	super(from, with)
	_tumble = 1.0


func _on_recovered() -> void:
	_tumble = 0.0
	_pitch = 0.0
	_sink = 0.0
	visual.transform = Transform3D.IDENTITY
	_board.transform = Transform3D.IDENTITY


func _get_loose_friction() -> float:
	return 1.4


# ------------------------------------------------------------------------------------------ the rider
## Sideways on the board, knees loose, arms out for balance. `s` mirrors it all when riding switch.
func get_rider_pose() -> RiderPose:
	var s := _stance()
	var low := _crouch
	var wobble := sin(_grind_time * 7.0) * 0.05 if state == State.GRIND else 0.0
	_pose.facing = lerpf(-PI * 0.5 + 0.34, -0.42, _push_blend) * s
	_pose.head_turn = lerpf(1.02, 0.22, _push_blend) * s
	_pose.loose_hands = true
	var lift_by := _deck_lift()
	_pose.hips = Vector3(-0.045 * s - 0.1 * low * s, DECK + 0.93 - 0.37 * low + lift_by * 0.45, 0.0)
	_pose.hips = _pose.hips.lerp(Vector3(0.0, DECK + 0.82, -0.12), _push_blend)
	_pose.pelvis_lean = lerpf(0.08 + 0.34 * low, 0.18, _push_blend)
	_pose.spine_lean = lerpf(0.14 + 0.55 * low, 0.32, _push_blend)
	_pose.head_lean = -0.05 - 0.1 * low
	_pose.torso_roll = wobble * 2.0 - _slide * 0.12
	# feet: on the bolts, ankles behind the toes; they jump clear of a flipping board
	var clear := sin(PI * _trick_at) * 0.2 if _trick_at < 1.0 and trick != &"ollie" else 0.0
	var tip := Transform3D(Basis(), Vector3(0.0, lift_by + clear, 0.0)) * _deck_tip()
	if state == State.GRIND and (grind_style == &"boardslide" or grind_style == &"crooked"):
		tip = Transform3D(Basis(), tip.origin * Vector3(0.0, 1.0, 0.0))   # (the feet stay put, the board turns under them)
	var front := tip * Vector3(-0.045 * s, DECK + 0.085, -0.235)
	var back := tip * Vector3(-0.045 * s, DECK + 0.085, 0.235)
	var front_pitch := 0.0
	var back_pitch := 0.0
	if _push_blend > 0.0:
		var p := clampf(_push, 0.0, 1.0)
		var board_back := back
		var ground: Vector3
		if p < 0.22:
			ground = board_back.lerp(Vector3(0.19 * s, 0.09, -0.14), smoothstep(0.0, 0.22, p))
		elif p < 0.64:
			var k := (p - 0.22) / 0.42
			ground = Vector3(0.19 * s, 0.09 + 0.04 * smoothstep(0.7, 1.0, k), lerpf(-0.14, 0.44, k))
			back_pitch = 0.5 * smoothstep(0.55, 1.0, k)
		else:
			var k := smoothstep(0.64, 1.0, p)
			ground = Vector3(0.19 * s, 0.13, 0.44).lerp(board_back, k) + Vector3.UP * sin(PI * k) * 0.14
			back_pitch = 0.5 * (1.0 - k)
		back = back.lerp(ground, _push_blend)
		front = front.lerp(Vector3(-0.01 * s, DECK + 0.085, -0.1), _push_blend)
	var up := 0.2 if state == State.AIR else 0.0
	var front_hand := _pose.hips + Vector3((0.11 + 0.14 * low) * s, 0.0 + up + wobble, -0.4)
	var back_hand := _pose.hips + Vector3((0.08 + 0.14 * low) * s, -0.03 + up * 0.8 - wobble, 0.39)
	if rider != null and not rider.third_person:   # (through your own eyes the arms stay low, out of the way)
		front_hand = _pose.hips + Vector3((0.06 + 0.1 * low) * s, -0.14 + up * 0.5, -0.36)
		back_hand = _pose.hips + Vector3((0.04 + 0.1 * low) * s, -0.14 + up * 0.5, 0.36)
	if _push_blend > 0.0:
		var swing := sin(clampf(_push, 0.0, 1.0) * TAU) * 0.16
		front_hand = front_hand.lerp(_pose.hips + Vector3(-0.27, 0.0, -0.12 + swing), _push_blend)
		back_hand = back_hand.lerp(_pose.hips + Vector3(0.27, 0.0, -0.1 - swing), _push_blend)
	if _grab_blend > 0.0:
		match grab:
			&"indy":    # back hand, toe side, between the feet
				back_hand = back_hand.lerp(tip * Vector3(0.13 * s, DECK, 0.07), _grab_blend)
			&"melon":   # front hand, heel side
				front_hand = front_hand.lerp(tip * Vector3(-0.13 * s, DECK, -0.07), _grab_blend)
			&"nose":
				front_hand = front_hand.lerp(tip * Vector3(0.02 * s, DECK + 0.03, -0.39), _grab_blend)
			&"tail":
				back_hand = back_hand.lerp(tip * Vector3(0.02 * s, DECK + 0.03, 0.39), _grab_blend)
			&"jesus":    # arms straight out along the board, legs together, upright
				var shoulders := _pose.hips + Vector3(0.0, 0.5, 0.0)
				front_hand = front_hand.lerp(shoulders + Vector3(0.0, 0.0, -0.72), _grab_blend)
				back_hand = back_hand.lerp(shoulders + Vector3(0.0, 0.0, 0.72), _grab_blend)
				front = front.lerp(Vector3(-0.045 * s, DECK + 0.085, -0.08), _grab_blend)
				back = back.lerp(Vector3(-0.045 * s, DECK + 0.085, 0.08), _grab_blend)
				_pose.spine_lean = lerpf(_pose.spine_lean, 0.0, _grab_blend)
				_pose.pelvis_lean = lerpf(_pose.pelvis_lean, 0.0, _grab_blend)
				_pose.head_lean = lerpf(_pose.head_lean, -0.2, _grab_blend)
		if grab != &"jesus":
			_pose.spine_lean += 0.3 * _grab_blend
			_pose.hips.y -= 0.08 * _grab_blend
	# Standing still: up off the knees, front foot on the board, the other on the ground beside it, arms loose.
	if _idle_blend > 0.0:
		var idle := smoothstep(0.0, 1.0, _idle_blend)
		var time := Time.get_ticks_msec() / 1000.0
		_pose.facing = lerpf(_pose.facing, -0.55 * s, idle)
		_pose.head_turn = lerpf(_pose.head_turn, (0.35 + 0.3 * sin(time * 0.37)) * s, idle)
		_pose.hips = _pose.hips.lerp(Vector3(0.11 * s, 0.94 + sin(time * 1.7) * 0.006, 0.02), idle)
		_pose.pelvis_lean = lerpf(_pose.pelvis_lean, 0.0, idle)
		_pose.spine_lean = lerpf(_pose.spine_lean, 0.03, idle)
		_pose.head_lean = lerpf(_pose.head_lean, 0.0, idle)
		front = front.lerp(Vector3(-0.015 * s, DECK + 0.085, -0.17), idle)
		var ground := Vector3(0.25 * s, 0.09, 0.14)
		back = back.lerp(ground, idle) + Vector3.UP * sin(PI * idle) * 0.08
		var sideways := Basis(Vector3.UP, _pose.facing) * Vector3.RIGHT
		var ahead := Basis(Vector3.UP, _pose.facing) * Vector3.FORWARD
		var rest := _pose.hips + Vector3(0.0, -0.04, 0.0) + ahead * 0.03
		# (the hand that is "front" hangs on the body side that faces the nose)
		var nose_side := 1.0 if sideways.z < 0.0 else -1.0
		front_hand = front_hand.lerp(rest + sideways * 0.25 * nose_side, idle)
		back_hand = back_hand.lerp(rest - sideways * 0.25 * nose_side, idle)
	# The coffin: flat on your back along the board, feet towards the nose, arms folded on the chest.
	if _coffin_blend > 0.0:
		var lie := smoothstep(0.0, 1.0, _coffin_blend)
		_pose.facing = lerp_angle(_pose.facing, 0.0, lie)
		_pose.head_turn = lerpf(_pose.head_turn, 0.0, lie)
		_pose.hips = _pose.hips.lerp(Vector3(0.0, DECK + 0.1, 0.02), lie)
		_pose.pelvis_lean = lerpf(_pose.pelvis_lean, -1.5, lie)
		_pose.spine_lean = lerpf(_pose.spine_lean, -1.64, lie)
		_pose.head_lean = lerpf(_pose.head_lean, 0.15, lie)
		_pose.torso_roll = lerpf(_pose.torso_roll, 0.0, lie)
		front = front.lerp(Vector3(-0.09 * s, DECK + 0.07, -0.88), lie)
		back = back.lerp(Vector3(0.09 * s, DECK + 0.07, -0.84), lie)
		front_hand = front_hand.lerp(Vector3(0.07 * s, DECK + 0.25, 0.3), lie)
		back_hand = back_hand.lerp(Vector3(-0.07 * s, DECK + 0.23, 0.26), lie)
		front_pitch = lerpf(front_pitch, -0.5, lie)
		back_pitch = lerpf(back_pitch, -0.5, lie)
	# (which of the body's own sides is in front depends on the stance; pushing, the left side is left either way)
	var swap := switch_stance
	_pose.left_foot = back if swap else front
	_pose.right_foot = front if swap else back
	_pose.left_foot_pitch = back_pitch if swap else front_pitch
	_pose.right_foot_pitch = front_pitch if swap else back_pitch
	var hands_swapped := swap and _push_blend <= 0.5
	_pose.left_hand = back_hand if hands_swapped else front_hand
	_pose.right_hand = front_hand if hands_swapped else back_hand
	return _pose


func get_eye_position() -> Vector3:
	var s := _stance()
	var ahead := Vector3((0.14 + 0.28 * _crouch) * s, 0.0, 0.0).lerp(Vector3(0.0, 0.0, -0.3), _push_blend)
	var eye := Vector3(-0.1 * _crouch * s, DECK + 1.55 - 0.45 * _crouch, 0.0) + ahead.lerp(Vector3(0.11 * s, 0.0, -0.06), _idle_blend)
	return eye.lerp(Vector3(0.0, DECK + 0.6, 0.6), smoothstep(0.0, 1.0, _coffin_blend))   # (flat on your back)


func get_view_roll() -> float:
	return _lean * 0.25


func get_view_pitch() -> float:
	return _pitch * 0.35


func get_view_lift() -> float:
	return _popped - _dip * 0.1


func get_view_fov_boost() -> float:
	return 15.0 * smoothstep(3.5, 12.5, absf(speed)) + 5.0 * _kick


## Up a ramp and back the camera takes its time coming round.
func get_view_follow_scale() -> float:
	if _sliding:
		return 0.18
	return 0.3 if _slow_view > 0.0 else 1.0


func get_hints() -> PackedStringArray:
	return PackedStringArray([
		"%d km/h" % roundi(absf(speed) * 3.6),
		"[W] Push   [S] Brake",
		"[A] [D] Carve / spin in the air",
		"[S] + [A] [D] Powerslide",
		"[Ctrl] Crouch (in the air: grab)",
		"[Space] Jump - hold, then let go: higher",
		"[Space] again in the air: another flip",
		"[V] Change view",
		"[E] / [Q] Get off",
	])
