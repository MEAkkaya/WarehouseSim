class_name Player
extends CharacterBody3D
## First-person player: WASD movement, mouse look, interact key.
##
## Node layout (see scenes/player/player.tscn):
##   Player (CharacterBody3D)      <- moves in _physics_process (60 Hz)
##   ├─ CollisionShape3D
##   ├─ Head (Node3D)              <- top_level + interpolation OFF, see below
##   │  └─ Camera3D
##   │     └─ Interactor (RayCast3D)
##   └─ HUD (CanvasLayer)
##
## Smooth camera on any monitor: physics runs at a fixed 60 Hz but the screen
## may refresh at 144/200 Hz. Godot's physics interpolation smooths the BODY
## between physics ticks, but mouse look must not wait for a physics tick (that
## feels laggy). So Head is `top_level` (ignores the body's transform) with
## interpolation OFF, and every rendered frame `_process` places it at the
## body's interpolated position plus our own yaw/pitch from the mouse.
## Co-op note: nothing here is a singleton or reads a global "the player".
## `player_index` is reserved for choosing input devices/viewports later.

@export var player_index: int = 0

@export_group("Movement")
## (Matched to the walk clip: its feet do not slide at 1.2 m/s, HumanModel.walk_stride_speed; played 1.5x faster.)
@export var walk_speed: float = 1.8
## (The run clip's feet do not slide at 1.1 m/s, HumanModel.run_stride_speed; it is played at most `run_max_playback` = 2x = 2.2 m/s, so at
## sprint speed the feet slide. A run clip with a shorter cycle and a longer stride would let this go higher without sliding.)
@export var sprint_speed: float = 4.5
## How quickly velocity approaches the target speed while a key is held
## (metres/second per second; higher = snappier).
@export var acceleration: float = 45.0
## How quickly you stop when no key is held. Higher = less "walking on ice".
@export var deceleration: float = 70.0

@export_group("Water")
## Deeper than this (feet below the surface, m) you float, head and shoulders out of the water.
@export var float_depth: float = 1.35
## Walking speed left when waist deep, and the speed while floating (m/s; Shift = 1.5 times that).
@export var wade_speed_factor: float = 0.55
@export var swim_speed: float = 1.2

@export_group("Look")
## Radians of rotation per pixel of mouse movement.
@export var mouse_sensitivity: float = 0.0025
@export_range(0.0, 89.0) var max_pitch_degrees: float = 85.0
## Camera height above the player's feet, in metres.
@export var eye_height: float = 1.6

@export_group("Jump and crouch")
## How high a jump goes, in metres.
@export var jump_height: float = 0.9
## Body (capsule) height standing and crouching, in metres. The camera sits 0.2 m
## below the top of the body, so crouching lowers the eyes too.
@export var stand_height: float = 1.8
@export var crouch_height: float = 1.0
## Walking speed while crouched, as a fraction of walk_speed.
@export var crouch_speed_factor: float = 0.5   # (1.8 x 0.5 = 0.9 m/s: the crouch_walk clip's feet do not slide at 0.85 m/s)
## How fast the camera moves between standing and crouching height (higher = snappier).
@export var crouch_camera_speed: float = 12.0

# `@onready` runs when the node enters the scene tree (after children exist),
# the GDScript equivalent of grabbing child references in a C# constructor/Start().
@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var interactor: Interactor = $Head/Camera3D/Interactor
@onready var hud: PlayerHUD = $HUD
## Where a carried box is attached (in front of the camera, lower centre).
@onready var hold_point: Marker3D = $Head/Camera3D/HoldPoint
## The visible body (the new human rig); the camera sits at its eye level.
@onready var body: HumanModel = $Body
## Fishing with the rod from the hotbar (see Fishing).
@onready var fishing: Fishing = $Fishing

## How far in front of the player a dropped box is placed.
@export var drop_distance: float = 1.0

@export_group("Carry feel")
## Walking bob of the carried box: sideways/vertical travel in metres and roll in degrees.
@export var carry_bob_sideways: float = 0.03
@export var carry_bob_vertical: float = 0.025
@export var carry_bob_roll_degrees: float = 3.0
## Box slides backwards a little while you move forward (and sideways when strafing).
@export var carry_lag: float = 0.01
## Radians of bob cycle per metre walked.
@export var carry_bob_frequency: float = 3.0

## How many hotbar slots (small items and bills live there).
@export var hotbar_size: int = 5
## Where the selected hotbar item is shown in your hand: in front of the camera, low
## right (x right, y up, -z forward, in metres), and how big it appears (the longest side
## of the item is scaled to this many metres, so even a small bar is easy to see).
@export var hand_position: Vector3 = Vector3(0.3, -0.27, -0.66)
@export var hand_item_size: float = 0.22

const BILL_SCENE := preload("res://scenes/props/bill.tscn")
## Throwing (hold the right mouse button to charge): speed in m/s for a tap and for a
## fully charged throw, and the seconds a full charge takes.
const THROW_MIN_SPEED := 3.0
const THROW_MAX_SPEED := 15.0
const THROW_CHARGE_SECONDS := 1.2
## How far you can place something with a left click.
const PLACE_REACH := 2.5
const LONG_ITEM := 0.8             ## m: a fish longer than this is laid down and thrown with room for all of it
const PLACE_DROP := 4.0            ## how far below the place you aim at the ground is looked for
const VEHICLE_PLACE_REACH := 3.4   ## a board goes on the ground, further from the eyes than a shelf
## Eating takes this long (you stand still - and a supervisor can catch you at it).
const EAT_SECONDS := 3.0

## The BIG thing in the hands: a box (null = hands free). Stored on the PLAYER,
## not in a global. Small things go in the hotbar `inventory` instead.
var held: Carryable = null
## Convenience view of `held` (null when nothing is held).
var carried: Box:
	get:
		return held as Box
## The hotbar: small items and bills.
var inventory: Inventory
var _vision: VisionEffect = null   # how the world looks through what you wear

# What the selected-item model in the hand currently shows.
var _hand_entry: InventoryEntry = null
var _hand_visual: Node3D = null
var _last_use_prompt: String = ""
## The function of the item in your hand (swing a bat, a golf club...): null for an ordinary product.
var item_action: HeldAction = null
## The golf drone's view, while it follows a ball (else null).
var ball_cam: BallCam = null
## How firmly you stand (see Stance): blows wear it down, at nothing you are floored.
var stance: Stance = Stance.new(40.0)
var _charging_throw: bool = false
## Holding E on something that wants a hold (a locked car): what, how long it takes, how long it has been held.
var _hold_target: Node = null
var _hold_seconds: float = 1.0
var _hold_time: float = 0.0
var _throw_charge: float = 0.0

# Look angles in radians, updated straight from mouse events.
var _yaw: float = 0.0
var _pitch: float = 0.0

# Carry sway state. `_hold_rest` is HoldPoint's transform from the scene (the
# tilt toward the player is set there in the editor); the sway is added on top.
var _hold_rest: Transform3D
## The hand that shows the selected hotbar item (it sways like the box, and shakes while
## a throw is charged).
var _hand_anchor: Node3D = null
var _hand_rest: Transform3D
var _bob_phase: float = 0.0
var _bob_strength: float = 0.0
var _local_velocity: Vector3 = Vector3.ZERO

# Crouch state: `_crouching` follows the key (and headroom); `_eye` is the camera
# height, smoothed every rendered frame so crouching looks fluid.
var _crouching: bool = false

## True while the player is knocked out: no movement or actions.
var frozen: bool = false

## A timed action in progress ("smoking", "gambling"...): you cannot walk or use
## things, but you can look around. Empty when idle.
var activity: StringName = &""
var _activity_left: float = 0.0
var _activity_energy_rate: float = 0.0
var _activity_done: Callable = Callable()
## Seconds left in which the player counts as "eating" (for rules).
var _eating_left: float = 0.0
## How long the player has been standing still.
var _idle_time: float = 0.0

## How well feet grip (1.0 normal; the floor-waxing event makes it tiny) and how
## strongly gravity pulls the player (the low-gravity event lowers it).
var friction_factor: float = 1.0
var _stumble: float = 0.0        # seconds left of running off your own momentum (put off a vehicle that was moving)
## The level velocity your OWN legs give you, from the keys alone: belts, fans, knocks and a slippery floor move you
## without making you walk. The walk animation, the camera bob and the carried box's bob follow its length.
var _own_velocity: Vector2 = Vector2.ZERO
var _stride_speed: float = 0.0
var gravity_factor: float = 1.0
## Wind this frame (horizontal = extra walking speed, vertical = acceleration).
var _wind: Vector3 = Vector3.ZERO
var _wind_next: Vector3 = Vector3.ZERO
## Hot floor event: how long the feet have touched the burning floor in a row.
var hot_floor_active: bool = false
var hot_floor_time: float = 0.0
const HOT_FLOOR_LIMIT := 1.5
## At full heat the burning floor hurts instead of knocking you out: hit points per second.
const HOT_FLOOR_DAMAGE := 16.0
var _burn_flash_timer: float = 0.0
## Metres per step for the walking bob, and its size (metres up and down / sideways, and the roll).
const STEP_LENGTH := 1.5
const BOB_VERTICAL := 0.02
const BOB_SIDEWAYS := 0.012
const BOB_ROLL_DEGREES := 0.3
## Earthquake event: camera shake, fades out (`shake_decay` per second).
var shake: float = 0.0
var shake_decay: float = 0.6
## Falling over (a knock-out): 0 = on your feet, 1 = lying on the floor, the camera on its
## side. `faint_side` is the side you fall to (+1 / -1). See fall_over / get_up.
var faint_blend: float = 0.0
var faint_side: float = 1.0
var _faint_tween: Tween = null
## Walking bob: the phase moves with the distance walked, the strength follows the speed.
var _step_phase: float = 0.0
var _step_strength: float = 0.0
var _flashlight: SpotLight3D = null

## What you are riding (null = on foot). The vehicle moves and decides how it handles; this script feeds it the input,
## and puts the camera and the body where it says (see Vehicle).
var vehicle: Vehicle = null
## The bench you are sitting on (null = not sitting). See Seat, sit_down and stand_up.
var seat: Seat = null
var _seat_place: Transform3D    # the floor under you; -z is the way the bench faces
var _stand_spot: Vector3         # where you stood, and get up to
var _seat_pose := RiderPose.new()
## How far to each side you can look while sitting (radians).
const SEAT_LOOK_LIMIT := 2.0
## True: the camera follows from behind while riding (V).
var third_person: bool = false
## While riding: how far you look to the side of where the vehicle points (radians).
var _look_yaw: float = 0.0
var _view_heading: float = 0.0    # the way the riding view faces: follows the vehicle's nose smoothly
var _look_idle: float = 0.0       # seconds since the mouse last moved
var _follow_ease: float = 1.0     # how tightly the view sticks to the vehicle (loose in slides, eases back)
const FOLLOW_LOOSEN := 6.0        # per second, into a slide
const FOLLOW_TIGHTEN := 0.7       # ...and back out of it, so the view never snaps round
var _rear_view: bool = false      # backing up: the camera behind swings round to show where you are going
var _backing_time: float = 0.0    # seconds of rolling backwards...
var _stopped_time: float = 0.0    # ...and of standing still since
## The weight and solidity of the outside camera, and the speed it last felt.
var chase := ChaseCamera.new()
var _felt_velocity: Vector3 = Vector3.ZERO
var _exit_wanted: bool = false    # Q at speed: brake, then get off
## Smooth camera change (getting on and off, switching views): from `_view_from`, `_view_blend` 1 -> 0.
var _view_blend: float = 0.0
var _view_from: Transform3D
var _blend_from_outside: bool = false   # that change started with the camera away from the head
var _base_fov: float = 75.0
const VIEW_BLEND_SECONDS := 0.45
## Where you look when you get on (radians, down a little: the handlebar is in sight).
const RIDE_PITCH := -0.38
const THIRD_PERSON_PITCH := -0.18
## The camera behind finds its own way back (third person): this long after you let go of the mouse, while rolling and
## while standing; how fast it comes; and how fast / how long you must roll backwards before it turns to look back.
const CENTRE_AFTER_ROLLING := 1.2
const CENTRE_AFTER_STILL := 2.5
const CENTRE_RATE := 3.0
const REAR_VIEW_SPEED := 0.8
const REAR_VIEW_AFTER := 0.5
const REAR_VIEW_ENDS_STOPPED := 1.5
const LOOK_BACK_LIMIT := 2.6
const STUMBLE_RATE := 7.0   ## m/s², how fast that momentum goes
const FIRST_PERSON_SHOULDERS := Vector3(0.08, -0.18, 0.2)
## Thrown off (a crash): FLYING = the body is a ragdoll and the camera watches it from outside; GETTING_UP = it climbs
## back onto its feet (still watched), then the camera returns to the eyes.
enum Throw { NONE, FLYING, GETTING_UP }
var throw_state: Throw = Throw.NONE
var _throw_time: float = 0.0
var _throw_prev_speed: float = 0.0   # the ragdoll's speed last frame: a sudden drop is a landing
var _throw_hurt: float = 0.0         # health this throw has cost so far
var _throw_hurt_wait: float = 0.0
var _still_time: float = 0.0
var _throw_origin: Vector3
var _throw_focus: Vector3              # what the camera watches (follows the body smoothly)
var _throw_ignore: Array[RID] = []
var _get_up_time: float = 0.0
var _get_up_total: float = 0.0
var _returning: bool = false           # back on your feet: the camera is on its way to the eyes
var _watch_view: Transform3D           # the outside camera of a throw
var _watch_arm: Vector3                # from what it watches to where it wants to be (smoothed)
var _watch_yaw: float = 0.0
var _watch_pitch: float = 0.0
var _watch_distance: float = 0.0
var _rise_from: Vector3                # getting up: from where the clip starts you...
var _rise_to: Vector3                  # ...to where there is room to stand
var _view_blend_seconds: float = VIEW_BLEND_SECONDS
const THROW_CAMERA_DISTANCE := 4.2
const THROW_LONGEST := 7.0             ## seconds: get up even if still sliding
## Falling hurts: on foot from a fall faster than FALL_SAFE_SPEED (m/s, about a 5 m drop); thrown off something, from every landing
## that stops you faster than THROW_LANDING_SAFE in one frame. Riding never hurts, and a fall never takes the last health.
const FALL_SAFE_SPEED := 10.0
const FALL_DAMAGE_PER_SPEED := 4.0
const FALL_DAMAGE_MAX := 40.0
const THROW_LANDING_SAFE := 3.0
const THROW_LANDING_PER_SPEED := 2.0
const THROW_LANDING_MAX := 14.0
const THROW_HURT_MAX := 30.0
const GET_UP_BLEND := 0.9              ## seconds from lying to crouched
const GET_UP_VIEW_SECONDS := 0.8       ## seconds for the camera to come back, once on your feet
const THROW_CAMERA_ROOM := 2.8         ## closer than this to something, the camera looks for another angle
## The other angles it tries, as (turn, tip) added to where you are looking (radians).
const THROW_CAMERA_ANGLES: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.0, -0.45), Vector2(0.8, -0.35),
		Vector2(-0.8, -0.35), Vector2(1.6, -0.45), Vector2(-1.6, -0.45), Vector2(PI, -0.45), Vector2(0.0, -1.1)]

var busy: bool:
	get:
		return activity != &""
## Standing or floating in a lake: how far the feet are below the surface (0 = dry), and whether you float.
var water_depth: float = 0.0
var swimming: bool = false
## Hauling yourself out of the water onto a bank (see _climb_out).
var _climbing: bool = false
## A bank this high above the water (or less) can be climbed.
const CLIMB_REACH := 1.4
var _ripple_wait: float = 0.0
var _eye: float = 1.6
var _crouch_eye: float = 1.0
## Bare-handed fighting: hold the right mouse button (empty hands) for the guard, then left click jabs.
var punch: PunchCombo = null

## Lying in bed: 0 = on your feet, 1 = on your back on the mattress, looking up past your own feet. The bed (HomeBed)
## says where (`lie_down`), blends it in and out and calls `rise` when you are up again.
var sleep_blend: float = 0.0
## How far up from the line to your feet you look, lying (radians).
const SLEEP_PITCH := 0.75
var _bed_place: Transform3D = Transform3D.IDENTITY   # the model lying: its feet, turned face-up
var _stood_place: Transform3D = Transform3D.IDENTITY
var _in_bed: bool = false

# Pulled from Project Settings so it matches the physics engine's default gravity.
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	add_to_group("players")
	collision_mask |= Combatant.PEOPLE_LAYER   # people are solid
	GameSettings.load_settings()
	mouse_sensitivity = GameSettings.mouse_sensitivity
	inventory = Inventory.new(hotbar_size)
	hud.bind_inventory(inventory)
	inventory.changed.connect(_refresh_carry_hud)
	_vision = VisionEffect.new()
	add_child(_vision)
	inventory.changed.connect(_apply_vision)
	interactor.user = self
	interactor.prompt_changed.connect(hud.set_prompt)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_yaw = global_rotation.y  # respect however the level placed/rotated us
	_hold_rest = hold_point.transform
	_hand_anchor = Node3D.new()
	camera.add_child(_hand_anchor)
	_hand_rest = Transform3D(Basis.from_euler(Vector3(deg_to_rad(8.0), deg_to_rad(-28.0), deg_to_rad(6.0))), hand_position)
	_hand_anchor.transform = _hand_rest
	# Our own copy of the capsule, so resizing it can't affect other players.
	var collision := $CollisionShape3D as CollisionShape3D
	collision.shape = (collision.shape as CapsuleShape3D).duplicate()
	body.first_person = true   # we see out of the head: its mesh is not drawn for us (it still casts our shadow)
	camera.cull_mask &= ~HumanModel.MIRROR_LAYER   # (the hidden parts of the body are on that layer: only mirrors show them)
	eye_height = body.eye_height()   # the camera sits where the model's eyes are
	_eye = eye_height
	# Crouched: the eyes of the crouch clip, but never above the shrunken capsule.
	_crouch_eye = minf(body.pose_eye_height(&"crouch_idle"), crouch_height - 0.05)
	punch = PunchCombo.new()
	punch.player = self
	punch.body = body
	add_child(punch)
	# The flashlight for power outages (off until needed).
	_flashlight = SpotLight3D.new()
	_flashlight.spot_range = 18.0
	_flashlight.spot_angle = 30.0
	_flashlight.light_energy = 4.0
	_flashlight.visible = false
	camera.add_child(_flashlight)
	_base_fov = camera.fov
	_update_camera()
	fishing.setup(self)
	# "Continue": stand where the save says and hold what it says.
	var saved := SaveGame.take_pending_player()
	if not saved.is_empty():
		apply_save_data(saved)
	# ...and the vehicles and things you left lying about are where the save says (once the whole world is ready).
	SaveGame.restore_world.call_deferred(get_parent())
	# "New Game": you start at home, in front of the mirror, making your character.
	if SaveGame.take_new_game():
		IntroCinematic.begin_new_game.call_deferred(self)


# `_process` runs once per rendered frame (200 Hz on a 200 Hz monitor).
func _process(delta: float) -> void:
	_update_throw(delta)
	stance.update(delta)
	punch.set_guard(_can_guard() and Input.is_action_pressed("use_item"))
	shake = maxf(0.0, shake - delta * shake_decay)
	_update_step_bob(delta)
	_flashlight.visible = GameState.blackout and GameState.on_shift
	var target_eye := _crouch_eye if _crouching else eye_height
	_eye = lerpf(_eye, target_eye, 1.0 - exp(-crouch_camera_speed * delta))
	_view_blend = maxf(0.0, _view_blend - delta / _view_blend_seconds)
	_update_thrown_frame(delta)
	if vehicle != null:
		_update_riding_frame(delta)
	var fov_wanted := _base_fov + (vehicle.get_view_fov_boost() if vehicle != null else 0.0)
	camera.fov = lerpf(camera.fov, fov_wanted, 1.0 - exp(-4.0 * delta))
	chase.update(delta)
	_update_camera()
	_update_carry_sway(delta)
	_hand_anchor.visible = hands_in_view() and not (item_action != null and item_action.hides_hand())
	var underwater := camera.global_position.y < Water.level() and Water.is_water(Vector2(camera.global_position.x, camera.global_position.z))
	hud.set_underwater(underwater)
	# The body: crouches with the crouch clip, hidden in bed or flat on the floor.
	body.crouching = _crouching
	body.visible = faint_blend < 0.2
	if _in_bed:
		body.global_transform = _stood_place.interpolate_with(_bed_place, sleep_blend)
	if throw_state == Throw.NONE:   # (flying back in from outside: whole until the camera is nearly in the head)
		body.first_person = not (vehicle != null and third_person) and (not _blend_from_outside or _view_blend < 0.25)
	body.holding_item = held != null or (vehicle == null and seat == null and inventory.get_selected() != null)   # (no arms through it)
	hold_point.visible = hands_in_view()


## Onto your back in a bed: `place` is where the model goes (see HomeBed.lying_place). Blend `sleep_blend` to 1 yourself.
func lie_down(place: Transform3D) -> void:
	_bed_place = place
	_stood_place = body.global_transform
	_in_bed = true
	_crouching = false
	body.pose_on_back()
	body.top_level = true
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## Out of bed again (`sleep_blend` is back at 0).
func rise() -> void:
	if not _in_bed:
		return
	_in_bed = false
	sleep_blend = 0.0
	body.top_level = false
	body.transform = Transform3D.IDENTITY
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	body.end_seated()


## May what you hold be drawn in front of the camera? Only once you are looking out of your own eyes again: not while
## riding (hands on the handlebar), watching yourself fly or get up, on the way back from an outside view, or in bed.
func hands_in_view() -> bool:
	return vehicle == null and seat == null and throw_state == Throw.NONE and _view_blend <= 0.0 and sleep_blend < 0.05


## Makes the carried box bob and lag a little while the player moves, so it feels
## held rather than glued to the screen.
func _update_carry_sway(delta: float) -> void:
	var speed := _stride_speed
	var target_strength := clampf(speed / sprint_speed, 0.0, 1.0)
	_bob_strength = lerpf(_bob_strength, target_strength, 1.0 - exp(-8.0 * delta))
	_bob_phase += speed * carry_bob_frequency * delta
	# Velocity in the player's own frame (x = right, z = back), smoothed.
	var local_target := global_transform.basis.inverse() * velocity
	_local_velocity = _local_velocity.lerp(local_target, 1.0 - exp(-6.0 * delta))

	var offset := Vector3(
			sin(_bob_phase) * carry_bob_sideways * _bob_strength - _local_velocity.x * carry_lag,
			absf(sin(_bob_phase)) * carry_bob_vertical * _bob_strength,
			-_local_velocity.z * carry_lag)
	var roll := deg_to_rad(carry_bob_roll_degrees) * sin(_bob_phase) * _bob_strength
	var sway := Transform3D(Basis(Vector3.BACK, roll), offset)
	hold_point.transform = _hold_rest * sway
	# The hand item sways with the same walk bob; while a throw is charged it is drawn back
	# and SHAKES - the harder the charge, the harder the shake.
	var charge := _throw_charge / THROW_CHARGE_SECONDS if _charging_throw else 0.0
	var hand_offset := Vector3.ZERO
	var hand_roll := 0.0
	if charge > 0.0:
		var t := Time.get_ticks_msec() / 1000.0
		var amount := 0.004 + 0.03 * charge
		hand_offset = Vector3(sin(t * 53.0), sin(t * 61.0 + 1.3), sin(t * 47.0 + 2.1)) * amount \
				+ Vector3(0.0, 0.03, 0.1) * charge  # drawn back for the throw
		hand_roll = sin(t * 43.0 + 0.7) * deg_to_rad(10.0) * charge
	if activity == &"eating":
		# Bring it to the mouth, nibble at it, and it shrinks as it is eaten.
		var eaten := clampf(1.0 - _activity_left / EAT_SECONDS, 0.0, 1.0)
		var t_now := Time.get_ticks_msec() / 1000.0
		hand_offset = Vector3(-0.3, 0.08, 0.28) * smoothstep(0.0, 0.2, eaten) \
				+ Vector3(0.0, sin(t_now * 17.0) * 0.012, 0.0)
		if _hand_visual != null:
			_hand_visual.scale = Vector3.ONE * (1.0 - 0.7 * eaten)
	elif _hand_visual != null and _hand_visual.scale != Vector3.ONE:
		_hand_visual.scale = Vector3.ONE
	_hand_anchor.transform = _hand_rest * sway * Transform3D(Basis(Vector3.BACK, hand_roll), hand_offset)
	if item_action != null:
		_hand_anchor.transform *= item_action.hand_pose()


## The walking bob of the camera: a small bounce with every step and a slower sway side to side, stronger when
## sprinting, gentle when crouched, gone in the air, on a bike or lying down.
func _update_step_bob(delta: float) -> void:
	var ground_speed := _stride_speed
	var walking := is_on_floor() and ground_speed > 0.4 and not frozen and vehicle == null and seat == null and sleep_blend < 0.05
	var target := clampf(ground_speed / sprint_speed, 0.0, 1.0) if walking else 0.0
	if _crouching:
		target *= 0.5
	_step_strength = lerpf(_step_strength, target, 1.0 - exp(-9.0 * delta))
	if walking:
		_step_phase += ground_speed / STEP_LENGTH * TAU * delta


func _update_camera() -> void:
	if throw_state == Throw.FLYING or (throw_state == Throw.GETTING_UP and not _returning):
		head.global_transform = _watch_view
		var watched := body.get_ragdoll_position() if throw_state == Throw.FLYING else global_position + Vector3.UP
		_settle_outside_camera(watched, _throw_focus + Vector3.UP * 0.45, _throw_ignore)
		return
	if vehicle != null:
		head.global_transform = _riding_view()
		if third_person:
			var skip: Array[RID] = [get_rid(), vehicle.get_rid()]
			var base := vehicle.get_global_transform_interpolated().origin
			_settle_outside_camera(base + Vector3.UP * 0.9, _chase_pivot(), skip)
		else:
			_apply_view_blend()
			_apply_shake()
		return
	if seat != null:
		head.global_transform = Transform3D(Basis.from_euler(Vector3(_pitch, _yaw, 0.0)),
				_seat_place * Vector3(0.0, seat.seat_height + 0.73, -0.05))
		_apply_view_blend()
		_apply_shake()
		return
	# The body's position smoothed between physics ticks, for this exact frame.
	var body_pos := get_global_transform_interpolated().origin
	# Basis.from_euler uses YXZ order: yaw first, then pitch - what an FPS needs.
	head.global_transform = Transform3D(
			Basis.from_euler(Vector3(_pitch, _yaw, 0.0)),
			body_pos + Vector3.UP * _eye)
	if sleep_blend > 0.0:
		var breath := sin(Time.get_ticks_msec() / 1000.0 * 1.3) * 0.012 * sleep_blend  # slow breathing
		# (the eyes of the lying body; it looks towards its feet and up)
		var eyes := _bed_place * Vector3(0.0, eye_height, -0.09)
		var to_feet := -_bed_place.basis.y
		var lying := Transform3D(Basis.from_euler(Vector3(SLEEP_PITCH, atan2(-to_feet.x, -to_feet.z), 0.0)), eyes + Vector3.UP * breath)
		head.global_transform = head.global_transform.interpolate_with(lying, sleep_blend)
	if _step_strength > 0.001:
		var bob := Vector3.UP * sin(_step_phase) * BOB_VERTICAL + head.global_basis.x * sin(_step_phase * 0.5) * BOB_SIDEWAYS
		head.global_position += bob * _step_strength
		head.global_basis = head.global_basis * Basis(Vector3.BACK, deg_to_rad(BOB_ROLL_DEGREES) * sin(_step_phase * 0.5) * _step_strength)
	if faint_blend > 0.0:
		# Fallen over: the camera drops to the floor and tips onto its side.
		var f := faint_blend
		head.global_position = body_pos + Vector3.UP * lerpf(_eye, 0.2, f) - head.global_basis.x * (faint_side * 0.45 * f)
		head.global_basis = head.global_basis * Basis(Vector3.BACK, faint_side * deg_to_rad(84.0) * f)
	if _view_blend > 0.0:   # (coming back from outside: not through whatever is in between)
		var eyes := head.global_position
		_apply_view_blend()
		var mine: Array[RID] = [get_rid()]
		head.global_position = ChaseCamera.clear_point(get_world_3d().direct_space_state, eyes, head.global_position, mine)
	_apply_shake()


## The last steps of the outside camera: the change-over blend, its own weight, the shake, and never inside anything.
func _settle_outside_camera(watched: Vector3, pivot: Vector3, skip: Array[RID]) -> void:
	_apply_view_blend()
	head.global_position += chase.offset
	_apply_shake()
	head.global_position = chase.keep_out(get_world_3d().direct_space_state, watched, pivot, head.global_position,
			skip, get_process_delta_time())


## The point the camera behind a vehicle swings round.
func _chase_pivot() -> Vector3:
	return vehicle.get_global_transform_interpolated().origin + Vector3.UP * (vehicle.chase_height + vehicle.get_view_lift())


## What the camera follows moves at `now` this physics tick: it feels the change.
func _feel_motion(now: Vector3, share: float = 1.0) -> void:
	chase.feel((now - _felt_velocity) * share)
	_felt_velocity = now


func _apply_shake() -> void:
	if shake > 0.01:
		head.global_position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake * 0.04


func _apply_view_blend() -> void:
	if _view_blend > 0.0:
		head.global_transform = head.global_transform.interpolate_with(_view_from, smoothstep(0.0, 1.0, _view_blend))


func _start_view_blend(seconds: float = VIEW_BLEND_SECONDS) -> void:
	_view_from = head.global_transform
	_blend_from_outside = head.global_position.distance_to(global_position + Vector3.UP * _eye) > 1.0
	_view_blend = 1.0
	_view_blend_seconds = seconds


## The camera while riding: from the rider's eyes (rolling a little with the lean), or following behind.
func _riding_view() -> Transform3D:
	var seat := vehicle.visual.get_global_transform_interpolated()
	var yaw := _view_heading + _look_yaw
	if third_person:
		var look := Basis.from_euler(Vector3(clampf(_pitch, -1.2, 0.5), yaw, 0.0))
		return Transform3D(look, _chase_pivot() + look * Vector3(0.0, 0.2, vehicle.chase_distance))
	var tilt := vehicle.get_view_pitch() * cos(_look_yaw)
	var basis := Basis.from_euler(Vector3(_pitch + tilt, yaw, 0.0)) * Basis(Vector3.BACK, -vehicle.get_view_roll() * cos(_look_yaw))
	return Transform3D(basis, seat * vehicle.get_eye_position())


# `_unhandled_input` receives events that the UI didn't consume - the right
# place for gameplay input (as opposed to polling every frame).
func _unhandled_input(event: InputEvent) -> void:
	if throw_state == Throw.FLYING and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * mouse_sensitivity   # (you can look around your flying self)
		_pitch = clampf(_pitch - event.relative.y * mouse_sensitivity, -1.2, 0.3)
		return
	if frozen:
		return
	if busy and not event is InputEventMouseMotion:
		return  # smoking or gambling: only looking around is possible
	# While the phone is out the mouse belongs to its screen: clicks and the wheel
	# do nothing in the world (the apps handle their own clicks). Esc opens and puts
	# away the phone (Phone handles that key). The game keeps running and you can
	# still walk, unless you pressed the Pause app.
	if hud.phone.is_open and event is InputEventMouseButton:
		return
	# After the phone is put away the mouse may be free (e.g. after alt-tabbing): the
	# next click only recaptures it (it must not also count as an interaction).
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if vehicle != null and not event is InputEventMouseMotion:
		_riding_input(event)
		return
	if seat != null and not event is InputEventMouseMotion:
		if event.is_action_pressed("activate") or event.is_action_pressed("jump") or event.is_action_pressed("drop"):
			stand_up()
		return
	if fishing.handle_input(event):  # the rod in your hands: casting and reeling
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if vehicle != null:
			_look_yaw -= event.relative.x * mouse_sensitivity
			_look_yaw = wrapf(_look_yaw, -PI, PI) if third_person else clampf(_look_yaw, -LOOK_BACK_LIMIT, LOOK_BACK_LIMIT)
			_look_idle = 0.0
		else:
			_yaw -= event.relative.x * mouse_sensitivity
			if seat != null:   # (you cannot turn your head right round)
				var facing := _seat_place.basis.get_euler().y
				_yaw = facing + clampf(wrapf(_yaw - facing, -PI, PI), -SEAT_LOOK_LIMIT, SEAT_LOOK_LIMIT)
		var limit := deg_to_rad(max_pitch_degrees)
		_pitch = clampf(_pitch - event.relative.y * mouse_sensitivity, -limit, limit)
	elif event.is_action_pressed("activate") and interactor.wants(event):  # E on a door, a vehicle, a person...
		if not _begin_hold():
			interactor.try_interact()
	elif event.is_action_pressed("interact"):  # left mouse button
		if punch.guarding:
			punch.request()   # the guard is up (right button held): the click is a jab, not an interaction
		elif item_action != null and item_action.wants_click():
			item_action.press()   # a usable item in the hand: the click is its function
		# With something selected in the hotbar a click puts it in a box or places it;
		# otherwise it takes / handles what you aim at (things you USE want E instead).
		elif not _pick_up_vehicle() and not _use_equipment(true) and not _click_with_item():
			if interactor.wants(event):
				interactor.try_interact()
	elif event.is_action_pressed("attach_bill"):  # B
		attach_bill_to_box()
	elif event.is_action_pressed("use_item"):  # right mouse button: start charging a throw
		_begin_throw_charge()
	elif event.is_action_pressed("drop"):
		put_down()
	elif event.is_action_pressed("eat"):  # E, when there is nothing to use
		if carried != null:
			_hotbar_locked_notice()
		elif not _use_equipment(false):
			eat_selected()
	elif event.is_action_pressed("equipment"):  # Z
		toggle_equipment()
	elif event.is_action_pressed("box_take_item"):  # R
		take_item_from_box()
	elif event.is_action_pressed("box_detach_bill"):  # T
		detach_bill_from_box()
	elif event.is_action_pressed("box_close") and carried != null:
		carried.toggle_open()  # F: fold the carried box shut / open again
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
		if carried == null:
			inventory.cycle(-1)
		else:
			_hotbar_locked_notice()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		if carried == null:
			inventory.cycle(1)
		else:
			_hotbar_locked_notice()
	elif event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode >= KEY_1 and event.physical_keycode < KEY_1 + inventory.size():
		if carried == null:
			inventory.select(event.physical_keycode - KEY_1)  # number keys 1..n
		else:
			_hotbar_locked_notice()


## What you aim at wants E held (`get_hold_time`, `hold_done`): start the hold. False = it is an ordinary press.
func _begin_hold() -> bool:
	var target := interactor.focused
	if not is_instance_valid(target) or not target.has_method("get_hold_time"):
		return false
	var seconds: float = target.get_hold_time(self)
	if seconds <= 0.0:
		return false
	_hold_target = target
	_hold_seconds = seconds
	_hold_time = 0.0
	return true


func _cancel_hold() -> void:
	_hold_target = null
	hud.set_hold_progress(-1.0)


## While E is held on the thing you aim at the bar under the crosshair fills; full, `hold_done(self)` is called.
func _tick_hold(delta: float) -> void:
	if _hold_target == null:
		return
	if not is_instance_valid(_hold_target) or interactor.focused != _hold_target or frozen or busy \
			or not Input.is_action_pressed("activate"):
		_cancel_hold()
		return
	_hold_time += delta
	hud.set_hold_progress(_hold_time / _hold_seconds)
	if _hold_time >= _hold_seconds:
		var target := _hold_target
		_cancel_hold()
		target.call(&"hold_done", self)


## Z: the equipment slots take the hotbar's place, and back.
func toggle_equipment() -> void:
	if carried != null:
		_hotbar_locked_notice()
		return
	_charging_throw = false
	hud.set_throw_power(-1.0)
	inventory.show_equipment(not inventory.showing_equipment)


## Left click or E with something to wear in your hand puts it on; with the equipment shown, takes the chosen one off.
## What you aim at comes first for a click. Returns true if the press was used up.
func _use_equipment(click: bool) -> bool:
	if carried != null:
		return false
	var focus := interactor.focused
	if click and is_instance_valid(focus) and not focus is Box and focus.can_interact(self):
		return false
	if inventory.showing_equipment:
		if inventory.equipment[inventory.equipment_selected] == null:
			return false
		if inventory.unequip(inventory.equipment_selected):
			Cues.play(self, &"equip", -10.0, 0.9)
		else:
			hud.deny(true)
		return true
	if not inventory.equip_selected():
		return false
	Cues.play(self, &"equip", -10.0)
	return true


func _apply_vision() -> void:
	var glasses := inventory.get_worn(&"glasses")
	_vision.show_effect(glasses.view_effect if glasses != null else null)


## True when no box is in the hands.
func hands_empty() -> bool:
	return held == null


func pick_up(thing: Carryable) -> void:
	if not hands_empty():
		return
	held = thing
	thing.on_picked_up(hold_point)
	var box := thing as Box
	if box != null:
		# Keep the HUD readout in sync while this box is in our hands.
		box.contents_changed.connect(_refresh_carry_hud)
		box.open_changed.connect(_refresh_carry_hud)
		box.bill_changed.connect(_refresh_carry_hud)
	_refresh_carry_hud()


# The optional argument lets this one function serve every signal it is
# connected to (some pass a value, some pass nothing).
func _refresh_carry_hud(_unused: Variant = null) -> void:
	# A selected bill is read big in the middle of the screen.
	var entry := inventory.get_selected()
	if entry != null and entry.kind == InventoryEntry.Kind.BILL:
		hud.set_bill(entry.order)
	else:
		hud.set_bill(null)
	_refresh_hand_item()
	hud.set_hotbar_locked(carried != null)
	if carried != null:
		hud.set_carry_lines(carried.get_detail_lines())  # (the keys are listed in the hints on the left)
	else:
		hud.set_carry_lines(PackedStringArray())


## Shows the selected hotbar item in the hand (only while no box is carried -
## they would overlap).
func _refresh_hand_item() -> void:
	var entry := inventory.get_selected()
	var wanted: InventoryEntry = null
	if entry != null and entry.kind == InventoryEntry.Kind.ITEM and carried == null and entry.item.rod_tier < 0:
		wanted = entry   # (the fishing rod is held with both hands instead, see Fishing)
	if wanted == _hand_entry:
		return
	_hand_entry = wanted
	if item_action != null:
		item_action.cancel()
		item_action.queue_free()
		item_action = null
	if wanted != null and wanted.item.use != null:
		item_action = wanted.item.use.make_action()
		item_action.player = self
		item_action.item = wanted.item
		add_child(item_action)
	if _hand_visual != null:
		_hand_visual.queue_free()
		_hand_visual = null
	if wanted != null:
		# Scaled so its longest side is `hand_item_size`, and centred on the hand.
		var visual := wanted.item.create_visual()
		var bounds := wanted.item.measure_visual(visual)
		var longest := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
		var grip := wanted.item.hand_grip
		var hand_scale := clampf(hand_item_size / maxf(longest, 0.01), 0.6, 2.5)
		var held_point := bounds.get_center()
		if grip > 0.0:   # (held by one end: its real size, turned about that point - see ItemData.hand_grip)
			hand_scale = 1.0
			held_point.y = bounds.position.y + grip
			if wanted.item.hand_tail:   # (a fish: by the end of its tail)
				held_point = Vector3(bounds.get_center().x, bounds.position.y + bounds.size.y * 0.47, bounds.end.z - bounds.size.z * 0.06)
		visual.scale = Vector3.ONE * hand_scale
		visual.position = -held_point * hand_scale
		var turned := Node3D.new()
		turned.rotation_degrees = wanted.item.hand_rotation_degrees
		turned.add_child(visual)
		_hand_visual = Node3D.new()
		_hand_visual.add_child(turned)
		_hand_anchor.add_child(_hand_visual)
		if grip > 0.0:   # (placed and turned as seen from your eyes, not from the hand)
			_hand_visual.transform = _hand_rest.affine_inverse() * Transform3D(Basis.IDENTITY, wanted.item.hand_offset)


## Gives up everything carried (the box in the hands and the whole hotbar). Used
## when clocking out: what you carry belongs to the job and stays behind - except a
## vehicle in your pocket, which is your own.
func drop_everything() -> void:
	if held != null:
		var thing := release_held()
		thing.queue_free()
	inventory.clear(true)
	_refresh_carry_hud()


## Where dropped things go: the warehouse interior while you work (so they vanish
## when it is deleted), otherwise the world.
func _drop_parent() -> Node:
	var interior := get_tree().get_first_node_in_group("interior_root")
	if interior != null and GameState.on_shift:
		return interior
	return get_parent()


## Redraws what the HUD shows about the carried thing (after it changed).
func refresh_hud() -> void:
	_refresh_carry_hud()


## Lets go of the held box WITHOUT moving it (the caller - the floor drop or
## a pallet - decides where it goes) and returns it.
func release_held() -> Carryable:
	var thing := held
	held = null
	var box := thing as Box
	if box != null:
		box.contents_changed.disconnect(_refresh_carry_hud)
		box.open_changed.disconnect(_refresh_carry_hud)
		box.bill_changed.disconnect(_refresh_carry_hud)
	_refresh_carry_hud()
	return thing


## Left click with something selected in the hotbar. Returns true if the click was used up:
##   - aiming at a box: the item goes into it / the bill is attached to it,
##   - aiming at something else you can use (a shelf item, the order desk...): not used
##     here, that is the normal interact,
##   - carrying an open box and aiming at nothing usable: the item goes into your box,
##   - otherwise: the item is placed where you aim.
func _click_with_item() -> bool:
	var focus := interactor.focused
	# A box in the hands: the hotbar is locked. A click on something usable (the conveyor belt,
	# the order desk...) is the normal interact, anywhere else it puts the box down.
	if carried != null:
		if is_instance_valid(focus) and focus.can_interact(self):
			return false
		put_down()
		return true
	var entry := inventory.get_selected()
	if entry == null:
		return false
	if is_instance_valid(focus) and focus is Box and not entry.is_personal():
		use_selected_item()
		return true
	if is_instance_valid(focus) and focus.can_interact(self):
		return false
	_place_selected()
	return true


## Puts the selected hotbar entry down gently where you aim (on the floor, a shelf, a
## crate...), or in front of you if you aim at nothing.
func _place_selected() -> void:
	var entry := inventory.get_selected()
	if entry == null:
		return
	if entry.is_vehicle():
		_put_down_vehicle(true)
		return
	var from := camera.global_position
	var direction := -camera.global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(from, from + direction * PLACE_REACH)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var spot := from + direction * 1.2
	var on_floor := false
	if not hit.is_empty():
		spot = hit.position + hit.normal * 0.03
		on_floor = hit.normal.y > 0.7
	if entry.kind == InventoryEntry.Kind.BILL:
		# A bill is paper on a flat surface: where you aim if that is a floor, else at your feet.
		var bill := BILL_SCENE.instantiate() as Bill
		bill.order = entry.order
		bill.position = spot + Vector3.UP * 0.02 if on_floor else global_position - Basis(Vector3.UP, _yaw).z * drop_distance
		_drop_parent().add_child(bill)
		inventory.remove_selected()
	else:
		# Put down, not dropped: it stands on whatever is there (or below, if you aimed at a wall or into the air), facing
		# you, and lies still until something touches it.
		if not on_floor:
			if not hit.is_empty():
				spot += hit.normal * 0.2   # (beside the wall, not in it)
			var down := PhysicsRayQueryParameters3D.create(spot, spot + Vector3.DOWN * PLACE_DROP, WorldItem.SOLID_MASK, [get_rid()])
			var ground := get_world_3d().direct_space_state.intersect_ray(down)
			if not ground.is_empty():
				spot = ground.position
				on_floor = (ground.normal as Vector3).y > 0.7
		else:
			spot = hit.position
		if entry.item.length > LONG_ITEM:
			_put_long_item(entry.item, Vector3.ZERO)
			return
		var placed := WorldItem.spawn_loose(entry.item, _drop_parent(), spot + Vector3.UP * 0.002)
		placed.rotation.y = _yaw
		if on_floor and entry.item.ball_bounce <= 0.0:
			placed.sleeping = true
		inventory.remove_selected()


## A fish longer than you can reach: laid (or thrown, with a `velocity`) in front of you, tail towards you, where there is room
## for all of it. False = there is no room; it stays in your hand.
func _put_long_item(item: ItemData, launch: Vector3) -> bool:
	var size := WorldItem._collision_size(item)
	var turn := Basis(Vector3.UP, _yaw)
	var box := BoxShape3D.new()
	box.size = size * 0.94
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = WorldItem.SOLID_MASK
	query.exclude = [get_rid()]
	var spot := global_position - turn.z * (size.z * 0.5 + 0.6) + Vector3.UP * (0.12 if launch == Vector3.ZERO else 0.9)
	for lift: float in [0.0, 0.08, 0.2, 0.35]:
		var at := spot + Vector3.UP * lift * size.z
		query.transform = Transform3D(turn, at + Vector3.UP * size.y * 0.5)
		if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			continue
		inventory.remove_selected()
		var thing := WorldItem.spawn_loose(item, _drop_parent(), at, launch)
		thing.rotation.y = _yaw
		return true
	hud.deny(true)
	return false


# ---- A vehicle as an item (the skateboard) -----------------------------------------

## Left click on a vehicle you can pocket: into the hotbar. Returns true if that happened.
func _pick_up_vehicle() -> bool:
	if not is_instance_valid(interactor.focused):
		return false
	var target := interactor.focused as Vehicle
	if target == null or not target.can_pick_up(self):
		return false
	target.pick_up(self)
	return true


## Puts the selected vehicle down as itself, standing on its wheels with the nose the way you look: where you aim if that
## is something flat (`aim`), else on the ground just in front of you (over the edge of a roof: it drops). Not at work.
func _put_down_vehicle(aim: bool) -> void:
	var spot: Variant = null if GameState.on_shift else _find_vehicle_spot(aim)
	if spot == null:
		hud.deny(true)
		return
	Vehicle.spawn_from_item(inventory.get_selected().item, get_parent(), spot, _yaw)
	inventory.remove_selected()


func _find_vehicle_spot(aim: bool) -> Variant:
	var space := get_world_3d().direct_space_state
	if aim:
		var from := camera.global_position
		var query := PhysicsRayQueryParameters3D.create(from, from - camera.global_transform.basis.z * VEHICLE_PLACE_REACH, 1, [get_rid()])
		var hit := space.intersect_ray(query)
		if not hit.is_empty() and (hit.normal as Vector3).y > 0.7 and _has_room_for_vehicle(hit.position):
			return hit.position
	var forward := -Basis(Vector3.UP, _yaw).z
	var chest := global_position + Vector3.UP
	for distance: float in [0.95, 0.7, 0.45]:
		var over := chest + forward * distance
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, over, 1, [get_rid()])).is_empty():
			continue   # (a wall in between)
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(over, over + Vector3.DOWN * 1.6, 1, [get_rid()]))
		var spot: Vector3 = global_position + forward * distance + Vector3.UP * 0.05 if down.is_empty() else down.position
		if _has_room_for_vehicle(spot):
			return spot
	return null


func _has_room_for_vehicle(at: Vector3) -> bool:
	var ball := SphereShape3D.new()
	ball.radius = 0.25
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform = Transform3D(Basis(), at + Vector3.UP * 0.4)
	query.collision_mask = 1
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## True when the right mouse button may raise the guard: empty hands, on foot, nothing else going on.
func _can_guard() -> bool:
	return not frozen and not busy and not hud.phone.is_open and carried == null and vehicle == null and seat == null \
			and inventory.get_selected() == null and sleep_blend < 0.05 and faint_blend < 0.2


## Right mouse button pressed: start charging a throw of the selected item.
func _begin_throw_charge() -> void:
	var entry := inventory.get_selected()
	if entry != null and entry.kind == InventoryEntry.Kind.ITEM and carried == null:
		_charging_throw = true
		_throw_charge = 0.0


## While the right mouse button is held the throw charges (the bar under the crosshair
## fills and the item in your hand shakes); let go to throw the selected item along where
## you look. A quick tap is a soft toss.
func _update_throw(delta: float) -> void:
	if not _charging_throw:
		return
	var entry := inventory.get_selected()
	var can_throw := not frozen and not busy and not hud.phone.is_open and carried == null and entry != null and entry.kind == InventoryEntry.Kind.ITEM
	if not can_throw:  # the selection changed, or something froze us: cancel
		_charging_throw = false
		hud.set_throw_power(-1.0)
		return
	if Input.is_action_pressed("use_item"):
		_throw_charge = minf(_throw_charge + delta, THROW_CHARGE_SECONDS)
		hud.set_throw_power(_throw_charge / THROW_CHARGE_SECONDS)
	else:
		_throw_selected(_throw_charge / THROW_CHARGE_SECONDS)
		_charging_throw = false
		hud.set_throw_power(-1.0)


## Throws the selected item; `power` is 0 (a toss) to 1 (full charge).
func _throw_selected(power: float) -> void:
	if inventory.get_selected() != null and inventory.get_selected().is_vehicle() and GameState.on_shift:
		hud.deny(true)
		return
	var long := inventory.get_selected()
	if long != null and long.kind == InventoryEntry.Kind.ITEM and long.item.length > LONG_ITEM:
		var metres := long.item.length
		var fling := lerpf(THROW_MIN_SPEED, THROW_MAX_SPEED, clampf(power, 0.0, 1.0)) / (1.0 + 0.05 * metres)
		if _put_long_item(long.item, -camera.global_transform.basis.z * fling + Vector3.UP * (1.0 + fling * 0.2)):
			GameState.exert(THROW_ENERGY + metres + THROW_POWER_ENERGY * clampf(power, 0.0, 1.0))
		return
	var entry := inventory.remove_selected()
	if entry == null or entry.kind != InventoryEntry.Kind.ITEM:
		return
	GameState.exert(THROW_ENERGY + THROW_POWER_ENERGY * clampf(power, 0.0, 1.0))
	var forward := -camera.global_transform.basis.z
	var from := camera.global_position
	var origin := from + forward * 0.5
	# Not through a wall right in front of us.
	var query := PhysicsRayQueryParameters3D.create(from, origin)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		origin = hit.position - forward * 0.1
	var speed := lerpf(THROW_MIN_SPEED, THROW_MAX_SPEED, clampf(power, 0.0, 1.0))
	if entry.is_vehicle():   # (a thrown board is a plain tumbling object: it can land any way up, see WorldItem.turns_into_vehicle)
		var tossed := WorldItem.spawn_loose(entry.item, _drop_parent(), origin + Vector3.DOWN * 0.15,
				forward * speed * 0.6 + Vector3.UP * (1.0 + speed * 0.1) + Vector3(velocity.x, 0.0, velocity.z) * 0.5)
		tossed.turns_into_vehicle = true
		tossed.rotation.y = _yaw
		tossed.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-4, 4), randf_range(-9, 9))
		return
	var thrown := WorldItem.spawn_loose(entry.item, _drop_parent(), origin,
			forward * speed + Vector3.UP * speed * 0.12 + Vector3(velocity.x, 0.0, velocity.z) * 0.5)
	thrown.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))


## Use the selected hotbar entry on the box you are aiming at - or,
## if you aim at none, on the box in your hands. Items go into an open box; a
## bill gets attached to it (that box is then checked against the bill).
func use_selected_item() -> void:
	var entry := inventory.get_selected()
	var box := _use_target_box()
	if entry == null or box == null:
		return
	if box.use_entry(entry):
		inventory.remove_selected()


## Which way you look (radians about the up axis).
func get_look_yaw() -> float:
	return _yaw


## Turns to face this direction at once (yaw 0 = looking along -Z). The character creator turns you round with it.
func set_look_yaw(yaw: float) -> void:
	_yaw = yaw


## Turns the camera towards `point` over `seconds` (the caught scene). `await` it.
func look_at_point(point: Vector3, seconds: float = 0.9) -> void:
	var offset := point - head.global_position
	var target_yaw := atan2(-offset.x, -offset.z)
	var limit := deg_to_rad(max_pitch_degrees)
	var target_pitch := clampf(atan2(offset.y, Vector2(offset.x, offset.z).length()), -limit, limit)
	var start_yaw := _yaw
	var start_pitch := _pitch
	var turn := angle_difference(start_yaw, target_yaw)  # the short way round
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(func(t: float) -> void:
		_yaw = start_yaw + turn * t
		_pitch = lerpf(start_pitch, target_pitch, t), 0.0, 1.0, seconds)
	await tween.finished


## Puts the player where the save says (position, look direction, hotbar). Called once
## when the world starts after "Continue".
func apply_save_data(data: Dictionary) -> void:
	var p: Array = data.get("position", [])
	if p.size() == 3:
		teleport_to(Vector3(float(p[0]), float(p[1]), float(p[2])), float(data.get("yaw", 0.0)))
	var limit := deg_to_rad(max_pitch_degrees)
	_pitch = clampf(float(data.get("pitch", 0.0)), -limit, limit)
	var ids: Array = data.get("inventory", [])
	for i in mini(ids.size(), inventory.size()):
		var item := SaveGame.find_item(str(ids[i]))
		if item != null:
			inventory.slots[i] = InventoryEntry.make_item(item, null)
	inventory.select(clampi(int(data.get("selected", 0)), 0, inventory.size() - 1))
	for id: Variant in data.get("equipment", []):
		var worn := SaveGame.find_item(str(id))
		if worn != null and worn.equippable:
			inventory.wear(worn)
	inventory.changed.emit()
	hud.take_stock()   # (it was yours already: nothing "new" to list)
	_update_camera()


## B: stick a bill from the hotbar on the box you aim at, or on the box in your hands
## (the selected entry if it is a bill, otherwise the first bill in the hotbar - the hotbar
## itself is locked while you carry a box).
func attach_bill_to_box() -> void:
	var box := _use_target_box()
	if box == null:
		return
	if box.attached_order != null:
		hud.deny()   # (the bill is there to see)
		return
	var index := _bill_slot()
	if index == -1:
		hud.deny(true)
		return
	box.attach_order(inventory.slots[index].order)
	inventory.slots[index] = null
	inventory.changed.emit()


## The hotbar slot of the bill to attach: the selected one if it is a bill, else the first
## bill (-1 = none).
func _bill_slot() -> int:
	var selected := inventory.get_selected()
	if selected != null and selected.kind == InventoryEntry.Kind.BILL:
		return inventory.selected
	for i in inventory.size():
		var entry := inventory.slots[i]
		if entry != null and entry.kind == InventoryEntry.Kind.BILL:
			return i
	return -1


func _hotbar_locked_notice() -> void:
	hud.deny(true)   # (it is greyed out while your hands are full)


## R: take the last packed item out of the box you aim at (or carry) into your hotbar.
func take_item_from_box() -> void:
	var box := _use_target_box()
	if box == null:
		return
	if box.contents.is_empty():
		return
	if not box.is_open:
		hud.deny()   # (its flaps are shut)
		return
	if not inventory.has_room():
		hud.deny(true)
		return
	var item := box.take_last_item()
	if item != null:
		inventory.add(InventoryEntry.make_item(item, null))


## T: peel the bill off the box you aim at (or carry) - it goes to your hotbar, so you can
## stick it on another box.
func detach_bill_from_box() -> void:
	var box := _use_target_box()
	if box == null or box.attached_order == null:
		return
	if not inventory.has_room():
		hud.deny(true)
		return
	var order := box.detach_order()
	if order != null:
		inventory.add(InventoryEntry.make_bill(order))


## The player is much heavier than any item: walking into a loose item from the side
## pushes it along at our speed, in the direction we move - but never up or down, so
## you can still jump onto items and stand on them.
##
## The items touched are found with the body's OWN collision capsule (a shape query of the same shape,
## place and size, plus a 4 cm skin), so the pushing box and the hitbox are the same thing. Items on a
## shelf are frozen (thousands of free bodies would be too slow): the first time the body touches one it is
## woken up (`WorldItem.release`) and from then on behaves like any loose item.
## Returns true if something was pushed.
func _push_items(move_velocity: Vector3) -> bool:
	# The test shape IS the body's collision capsule (its real size and place, crouching included) with a
	# 4 cm skin: only an item that really touches the body is touched at all.
	var body_shape := $CollisionShape3D as CollisionShape3D
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body_shape.shape
	query.transform = body_shape.global_transform
	query.margin = 0.04
	query.exclude = [get_rid()]
	var pushing := Vector3(move_velocity.x, 0.0, move_velocity.z)
	var direction := pushing.normalized() if pushing.length() >= 0.1 else Vector3.ZERO
	var pushed := false
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 24):
		var item := hit.collider as WorldItem
		if item == null:
			continue
		if item.freeze:
			# An item on a shelf is frozen (thousands of free bodies would be too slow). Touching it with
			# the body wakes it up: from now on it is a normal physics object that can be pushed or fall.
			item.release()
		if direction == Vector3.ZERO:
			continue
		var offset := item.global_position - global_position
		offset.y = 0.0
		if offset.length() < 0.01 or direction.dot(offset.normalized()) < 0.3:
			continue  # not in front of us
		var top := item.global_position.y + WorldItem._collision_size(item.item).y
		if global_position.y >= top - 0.02:
			continue  # we are standing on it
		var current := Vector3(item.linear_velocity.x, 0.0, item.linear_velocity.z)
		item.apply_central_impulse((pushing - current) * item.mass)  # it takes our speed
		item.sleeping = false
		pushed = true
	return pushed


func _use_target_box() -> Box:
	if is_instance_valid(interactor.focused) and interactor.focused is Box:
		return interactor.focused as Box
	return carried


## The hints on the left side of the screen: every action that is possible right now,
## EXCEPT the one you are aiming at (that one is shown under the crosshair).
func _update_use_prompt() -> void:
	var entry := inventory.get_selected()
	var box := _use_target_box()
	var focus := interactor.focused
	var focus_usable: bool = is_instance_valid(focus) and focus.can_interact(self)
	var lines: PackedStringArray = []
	if is_instance_valid(ball_cam):
		_show_hints(PackedStringArray(["[Left click] Back"]))
		return
	if vehicle != null:
		_show_hints(vehicle.get_hints())
		return
	if seat != null:
		_show_hints(PackedStringArray(["[E] / [Space] Stand up"]))
		return
	if fishing.is_holding():
		_show_hints(fishing.get_hints())
		return
	if carried != null:
		# Boxes: the hotbar is locked. Left click puts the box down (unless you aim at
		# something you can use); B sticks a bill from the hotbar on it.
		if not focus_usable:
			lines.append("[Left click] Put the box down")
		if carried.attached_order == null and _bill_slot() != -1:
			lines.append("[B] Attach the bill")
	elif inventory.showing_equipment:
		var worn := inventory.equipment[inventory.equipment_selected]
		if worn != null and not focus_usable:
			lines.append("[Left click] Take off %s" % worn.item.display_name)
		lines.append("[Z] Back to the hotbar")
	elif entry != null:
		# Left click: into a box, or placed (unless you aim at something else to use).
		if entry.is_equippable():
			if not focus_usable or focus is Box:
				lines.append("[Left click] Wear")
			lines.append("[Z] Equipment")
		elif is_instance_valid(focus) and focus is Box:
			lines.append("[Left click] " + (focus as Box).get_use_hint(entry))
		elif item_action != null and item_action.wants_click():
			lines.append(item_action.get_hint())
		elif not focus_usable:
			lines.append("[Left click] Place")
		if entry.kind == InventoryEntry.Kind.ITEM:
			lines.append("[Hold right click] Throw (longer = harder)")
			if entry.item.edible and not (focus_usable and Interactor.action_for(focus) == &"activate"):
				lines.append("[E] %s (%s)" % ["Eat" if entry.item.meal_hours > 0.0 else "Use", entry.item.get_effect_text()])
		if carried == null:
			lines.append("[Q] Drop")
	if box != null:
		if carried == null and is_instance_valid(focus) and focus is Box and box.attached_order == null and _bill_slot() != -1:
			lines.append("[B] Attach the bill")
		for part in box.get_take_hint().split("   ", false):
			lines.append(part)
	if carried != null:
		lines.append("[F] " + ("Close the box" if carried.is_open else "Open the box"))
		if focus_usable:
			lines.append("[Q] Put the box down")
	_show_hints(lines)


func _show_hints(lines: PackedStringArray) -> void:
	var signature := "|".join(lines)
	if signature != _last_use_prompt:
		_last_use_prompt = signature
		hud.set_hints(lines)


## Q: a carried box goes on the floor in front of you. With free hands, the
## selected hotbar entry is put down instead: a bill lands on the floor, an item
## goes back on the shelf it came from. (Flat floor assumed for now.)
func put_down() -> void:
	var facing := Basis(Vector3.UP, _yaw)
	var spot := global_position - facing.z * drop_distance
	if vehicle != null:
		request_exit_vehicle()
		return
	if held != null:
		release_held().on_dropped(Transform3D(facing, spot))
		return
	var entry := inventory.get_selected()
	if entry == null:
		return
	if entry.is_vehicle():
		_put_down_vehicle(false)
		return
	if entry.kind == InventoryEntry.Kind.BILL:
		var bill := BILL_SCENE.instantiate() as Bill
		bill.order = entry.order
		bill.position = spot
		_drop_parent().add_child(bill)
		inventory.remove_selected()
	else:
		# An item is dropped as a real physics object: it falls, bounces and stays
		# where it lands (you can pick it up again, or use it as a stepping stone).
		var ahead := -facing.z
		if entry.item.length > LONG_ITEM:
			_put_long_item(entry.item, Vector3.ZERO)
			return
		WorldItem.spawn_loose(entry.item, _drop_parent(), global_position + ahead * 0.8 + Vector3.UP * 1.3, ahead * 1.5)
		inventory.remove_selected()


## Starts a timed action. For `seconds` you cannot walk; energy changes by
## `energy_rate` per second; `on_done` is called when it ends.
func start_activity(activity_name: StringName, seconds: float, energy_rate: float = 0.0,
		on_done: Callable = Callable()) -> void:
	if busy:
		return
	activity = activity_name
	_activity_left = seconds
	_activity_energy_rate = energy_rate
	_activity_done = on_done
	hud.phone.close()


## Stops an activity without finishing it (being carried out of the building).
func start_activity_cancel() -> void:
	if activity == &"eating":
		hud.set_throw_power(-1.0)  # (the progress bar)
	activity = &""
	_activity_done = Callable()


func _update_timers(delta: float) -> void:
	_eating_left = maxf(0.0, _eating_left - delta)
	if Vector2(velocity.x, velocity.z).length() < 0.2 and is_on_floor() and not busy:
		_idle_time += delta
	else:
		_idle_time = 0.0
	if busy:
		_activity_left -= delta
		if activity == &"eating":
			hud.set_throw_power(clampf(1.0 - _activity_left / EAT_SECONDS, 0.0, 1.0))  # the progress bar
		if _activity_energy_rate != 0.0:
			GameState.rest(_activity_energy_rate * delta)   # (a break takes the edge off)
		if _activity_left <= 0.0:
			var done := _activity_done
			activity = &""
			_activity_done = Callable()
			if done.is_valid():
				done.call()


## E: eat the selected edible item from the hotbar.
## Turns the head to look at a world point (a person you talk to) over `seconds`.
func look_toward(point: Vector3, seconds: float = 0.4) -> void:
	var eye := camera.global_position if camera != null else global_position + Vector3.UP * 1.6
	var to := point - eye
	var flat := Vector2(to.x, to.z).length()
	var want_yaw := atan2(-to.x, -to.z)
	var want_pitch := clampf(atan2(to.y, maxf(flat, 0.01)), -0.6, 0.6)
	var from_yaw := _yaw
	var from_pitch := _pitch
	var tween := create_tween()
	tween.tween_method(func(k: float) -> void:
		_yaw = lerp_angle(from_yaw, want_yaw, k)
		_pitch = lerpf(from_pitch, want_pitch, k), 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Turns the view a step towards `point` (call it every frame: it eases in, so a target that moves is followed).
func face_point(point: Vector3, delta: float, rate: float = 7.0) -> void:
	var eye := camera.global_position if camera != null else global_position + Vector3.UP * 1.6
	var to := point - eye
	var flat := Vector2(to.x, to.z).length()
	var k := 1.0 - exp(-rate * delta)
	_yaw = lerp_angle(_yaw, atan2(-to.x, -to.z), k)
	_pitch = lerpf(_pitch, clampf(atan2(to.y, maxf(flat, 0.01)), -0.6, 0.6), k)


func eat_selected() -> void:
	var entry := inventory.get_selected()
	if entry == null or entry.kind != InventoryEntry.Kind.ITEM or not entry.item.edible:
		return
	if busy or frozen or vehicle != null:
		return
	# You eat for EAT_SECONDS: no walking, the item is brought to your mouth and gets smaller,
	# and anyone watching can see it (the "no snacking" rule). The energy comes at the end.
	start_activity(&"eating", EAT_SECONDS, 0.0, _finish_eating)


func _finish_eating() -> void:
	hud.set_throw_power(-1.0)
	var entry := inventory.get_selected()
	if entry == null or entry.kind != InventoryEntry.Kind.ITEM or not entry.item.edible:
		return
	inventory.remove_selected()
	GameState.eat(entry.item)
	Cues.play(self, &"munch", -8.0, randf_range(0.92, 1.08))


## Is the player doing this right now? (Used to check the boss' rules - see RuleData.)
func has_condition(condition: StringName) -> bool:
	match condition:
		&"sprinting":
			return is_on_floor() and Input.is_action_pressed("sprint") \
					and Vector2(velocity.x, velocity.z).length() > walk_speed + 0.5 and vehicle == null
		&"jumping":
			return not is_on_floor()
		&"crouching":
			return _crouching
		&"eating":
			return activity == &"eating" or _eating_left > 0.0
		&"idle":
			return _idle_time > 6.0
		&"phone":
			return hud.phone.counts_as_phone_use()
		&"smoking":
			return activity == &"smoking"
		&"gambling":
			return activity == &"gambling"
	return false


## Things that are ALWAYS forbidden at work (a supervisor who sees one throws you out):
## the phone, smoking, gambling and snacking.
func get_core_violations() -> Array[StringName]:
	var found: Array[StringName] = []
	for kind: StringName in [&"phone", &"smoking", &"gambling", &"eating"]:
		if has_condition(kind):
			found.append(kind)
	return found


## The heavier the box in your hands, the slower you walk (also less sprint).
func get_carry_speed_factor() -> float:
	if carried == null:
		return 1.0
	return 1.0 / (1.0 + 0.04 * carried.get_weight())


# ------------------------------------------------------------------------------------------ vehicles
## Gets on / into a vehicle: you move to its seat (the vehicle stays where it is).
func enter_vehicle(target: Vehicle) -> void:
	if vehicle != null or target.rider != null or GameState.on_shift or frozen or throw_state != Throw.NONE:
		return
	if target.ai_driven:
		return   # (the town's traffic is not yours to take)
	Garage.on_driven(target)
	if held != null:
		hud.deny()
		return
	stand_up()
	_start_view_blend()
	vehicle = target
	if target is Bicycle:
		Stats.add(&"bike_rides")
	elif target is Skateboard:
		Stats.add(&"skate_rides")
	elif target is Car:
		Stats.add(&"car_drives")
		if target.vehicle_id == &"car_ambulance":
			Stats.add(&"ambulance_drives")
	_exit_wanted = false
	_charging_throw = false
	hud.set_throw_power(-1.0)
	punch.set_guard(false)
	inventory.show_equipment(false)
	if _crouching:
		_crouching = false
		_set_body_height(stand_height)
	_look_yaw = 0.0   # (the view swings round to where the vehicle points)
	_look_idle = 0.0
	_rear_view = false
	_backing_time = 0.0
	third_person = vehicle.chase_view
	_pitch = THIRD_PERSON_PITCH if third_person else RIDE_PITCH
	chase.reset()
	_felt_velocity = Vector3.ZERO
	vehicle.mount(self)
	_view_heading = vehicle.rotation.y
	_follow_ease = 1.0
	interactor.add_exception(vehicle)
	interactor.enabled = false   # (nothing out there can be used from a seat: no prompts, no names, no ray)
	_cancel_hold()
	body.top_level = true
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	body.begin_seated()
	body.prepare_ragdoll()
	_follow_vehicle()
	reset_physics_interpolation()
	hud.set_hotbar_visible(false)   # (hands on the handlebar)
	_apply_view_mode()
	_update_riding_frame(0.0)
	_update_camera()


# ------------------------------------------------------------------------------------------ sitting
## Sits you on a bench, where you aim along it. The body is posed like a rider's; you stay until you get up.
func sit_down(target: Seat) -> void:
	if seat != null or vehicle != null or throw_state != Throw.NONE or frozen or busy:
		return
	if held != null:
		hud.deny()
		return
	var aimed := interactor.get_collision_point() if interactor.is_colliding() else target.global_position
	_seat_place = target.get_place(aimed, global_position)
	_stand_spot = global_position
	_start_view_blend()
	Stats.add(&"sits")
	seat = target
	_charging_throw = false
	hud.set_throw_power(-1.0)
	punch.set_guard(false)
	inventory.show_equipment(false)
	if _crouching:
		_crouching = false
		_set_body_height(stand_height)
	_yaw = _seat_place.basis.get_euler().y
	_pitch = -0.12
	velocity = Vector3.ZERO
	global_position = _seat_place.origin
	rotation = Vector3(0.0, _yaw, 0.0)
	_set_solid(false)
	interactor.enabled = false
	_fill_seat_pose(target.seat_height)
	body.top_level = true
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	body.begin_seated()
	body.seat_on(_seat_place, _seat_pose)
	reset_physics_interpolation()
	hud.set_hotbar_visible(false)
	_update_camera()


## Gets up from the bench, back to where you stood.
func stand_up() -> void:
	if seat == null:
		return
	var look := _yaw
	_start_view_blend()
	seat = null
	_set_solid(true)
	_stand_at(_stand_spot, look)
	body.end_seated()
	interactor.enabled = true
	_eye = eye_height
	hud.set_hotbar_visible(true)
	_update_camera()


## Where you would be on your feet (for the save game).
func get_stand_spot() -> Vector3:
	return _stand_spot if seat != null else global_position


func _set_solid(solid: bool) -> void:
	for child in get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = not solid


## Sitting upright, hands on the thighs, feet on the floor. (The space is the bench place: -z ahead.)
func _fill_seat_pose(height: float) -> void:
	_seat_pose.hips = Vector3(0.0, height + 0.11, 0.0)
	_seat_pose.pelvis_lean = -0.15
	_seat_pose.spine_lean = 0.02
	_seat_pose.head_lean = 0.0
	_seat_pose.left_hand = Vector3(-0.14, height + 0.17, -0.26)
	_seat_pose.right_hand = Vector3(0.14, height + 0.17, -0.26)
	_seat_pose.left_foot = Vector3(-0.14, 0.09, -0.46)
	_seat_pose.right_foot = Vector3(0.14, 0.09, -0.43)
	_seat_pose.shoulder_shift = Vector3(0.05, -0.1, 0.12)
	_seat_pose.loose_hands = true
	_seat_pose.hand_top_up = 4.0   # (palms down on the thighs)


## One physics frame on the bench: a fresh press of a move key gets you up.
func _sit_frame(delta: float) -> void:
	_update_use_prompt()
	_update_timers(delta)
	if frozen or busy:
		return
	for action: String in ["move_forward", "move_back", "move_left", "move_right", "jump"]:
		if Input.is_action_just_pressed(action):
			stand_up()
			return


## Q: get off. When fast, the brakes go on first and you step off once slow.
func request_exit_vehicle() -> void:
	if vehicle == null:
		return
	if vehicle.instant_exit:
		_exit_at_once()
		return
	if absf(vehicle.speed) > 2.5:
		_exit_wanted = true
	elif not exit_vehicle():
		hud.deny()


## Cars: E / Q gets you out right now. Slow: you just step out (the car rolls on by itself). Fast (over
## `Vehicle.ragdoll_exit_speed`): you are thrown off in the car's direction as a ragdoll.
func _exit_at_once() -> void:
	var left := vehicle
	var momentum := left.velocity
	var speed := Vector3(momentum.x, 0.0, momentum.z).length()   # (how fast it REALLY moves now: after a crash that stopped it, it is ~0)
	if speed > left.ragdoll_exit_speed:
		var flat := Vector3(momentum.x, 0.0, momentum.z)
		var side := Vector3.UP.cross(flat.normalized()) * randf_range(-1.0, 1.0)
		throw_body(flat * 0.8 + side * 1.5 + Vector3.UP * (2.0 + speed * 0.08), Vector3(randf_range(-4.0, 4.0), randf_range(-3.0, 3.0), randf_range(-4.0, 4.0)))
		left.cast_off(self)
		return
	if not exit_vehicle():
		hud.deny()
		return
	if speed > 0.3:
		left.cast_off(self)   # (it rolls on and slows by itself instead of stopping dead)


## Gets off now. `forced` (knocked out, moved somewhere else...) works even without a free spot beside the vehicle.
## Returns false if there was no room.
func exit_vehicle(forced: bool = false) -> bool:
	if vehicle == null:
		return true
	var spot: Variant = vehicle.find_exit_spot(self)
	if spot == null:
		if not forced:
			return false
		spot = vehicle.global_position + Vector3.UP * 0.1
	_start_view_blend()
	var look := _view_heading + _look_yaw
	_leave_vehicle()
	_stand_at(spot, look)
	body.end_seated()
	_pitch = clampf(_pitch, -0.5, 0.5)
	_eye = eye_height
	_update_camera()
	return true


## You rode into a place you cannot ride (deep water...): off you come where you are, still moving, and the vehicle
## goes on without you. (No words about it: you see it roll on and sink.)
func bail_off_vehicle() -> void:
	if vehicle == null:
		return
	var left := vehicle
	var momentum := left.velocity
	var spot := left.global_position - left.get_forward() * 0.35 * signf(left.speed) + Vector3.UP * 0.05
	var look := _view_heading + _look_yaw
	_start_view_blend()
	_leave_vehicle()
	_stand_at(spot, look)
	body.end_seated()
	_pitch = clampf(_pitch, -0.5, 0.5)
	_eye = eye_height
	velocity = Vector3(momentum.x * 0.6, maxf(momentum.y, 0.0) + 1.4, momentum.z * 0.6)
	_stumble = 0.7
	left.cast_off(self)
	add_shake(0.35, 0.3)
	_update_camera()


## Lets go of the vehicle (the body is still where it sat).
func _leave_vehicle() -> void:
	var leaving := vehicle
	vehicle = null
	_exit_wanted = false
	interactor.remove_exception(leaving)
	leaving.dismount()
	interactor.enabled = true
	hud.set_hotbar_visible(true)


## Puts the player (and the body, back under it) on its feet at `spot`, facing `yaw`.
func _stand_at(spot: Vector3, yaw: float) -> void:
	_in_bed = false
	body.top_level = false
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	body.transform = Transform3D.IDENTITY
	body.first_person = true
	global_position = spot
	velocity = Vector3.ZERO
	_yaw = yaw
	rotation = Vector3(0.0, _yaw, 0.0)
	reset_physics_interpolation()


# ------------------------------------------------------------------------------------------ crashing
## Where the hand rests, from the eyes.
func get_hand_rest() -> Transform3D:
	return _hand_rest


## The golf drone takes off after a ball you just hit (`heading`: the way it was sent).
func watch_ball(ball: WorldItem, heading: Vector3) -> void:
	if is_instance_valid(ball_cam):
		return
	ball_cam = BallCam.new()
	ball_cam.player = self
	ball_cam.ball = ball
	ball_cam.heading = heading
	add_child(ball_cam)


## Where you look, up (+) or down (-), in radians.
func get_look_pitch() -> float:
	return _pitch


## The speed of your own legs over the ground (m/s).
func get_ground_speed() -> float:
	return _stride_speed


## A knock from a crash: costs health (never the last of it), shakes the view.
func hurt_in_crash(amount: float) -> void:
	var hurt := minf(amount, GameState.health - 1.0)
	if hurt > 0.0:
		GameState.damage(hurt)
	add_shake(clampf(amount * 0.09, 0.3, 1.6), 0.6)
	hud.flash_hurt(clampf(amount * 0.03, 0.15, 0.45), 0.5)


## Somebody punched you (an angry person, see Combatant): costs health (a raised guard halves it), shakes the view and a
## little red flash. At 0 you are knocked out and wake up in the clinic.
func take_punch(from: Vector3, amount: float, stance_damage: float = 0.0) -> void:
	if GameState.health <= 0.0:
		return
	var hurt := amount * (0.5 if punch != null and punch.guarding else 1.0)
	GameState.damage(hurt)
	add_shake(clampf(hurt * 0.07, 0.2, 0.8), 0.25)
	hud.flash_hurt(clampf(hurt * 0.04, 0.1, 0.35), 0.4)
	Stats.add(&"punches_taken")
	if GameState.health <= 0.0:
		GameState.knockout_health = 10.0
		GameState.knocked_out.emit("lost a fight")
	elif vehicle == null and stance.hit(stance_damage * (0.5 if punch != null and punch.guarding else 1.0)):
		var away := global_position - from
		away.y = 0.0
		throw_body(away.normalized() * 3.0 + Vector3.UP * 2.0)   # floored: you pick yourself up


## The vehicle hit something hard: `impact` is the speed into it, `launch` and `spin` how you leave the saddle.
func crash_off_vehicle(impact: float, launch: Vector3, spin: Vector3) -> void:
	# the knock costs nothing itself: what hurts is landing (see _check_thrown_landing)
	add_shake(clampf(impact * 0.08, 0.3, 1.4), 0.5)
	throw_body(launch, spin)


## Sends the player flying as a ragdoll (off a vehicle, or hit by something): `launch` in m/s, `spin` in rad/s. The
## camera watches from outside until the body comes to rest, then you get up and see through your eyes again.
func throw_body(launch: Vector3, spin: Vector3 = Vector3.ZERO) -> void:
	if throw_state == Throw.FLYING:
		return
	stand_up()
	_start_view_blend(0.35)
	chase.feel(-velocity)   # (you stop being where it was heading: the camera carries on that way for a moment)
	_felt_velocity = launch
	_throw_ignore = [get_rid()]
	if vehicle != null:
		var pose := vehicle.get_rider_pose()
		if pose != null:
			pose.shoulder_shift = Vector3.ZERO
		body.seat_on(vehicle.visual.global_transform, pose)
		_throw_ignore.append(vehicle.get_rid())
		_leave_vehicle()
	else:
		var standing := body.global_transform
		body.begin_seated()
		body.top_level = true
		body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		body.global_transform = standing
	throw_state = Throw.FLYING
	frozen = true
	_charging_throw = false
	_throw_time = 0.0
	_still_time = 0.0
	_throw_prev_speed = launch.length()
	_throw_hurt = 0.0
	_throw_hurt_wait = 0.0
	punch.set_guard(false)
	hud.phone.close()
	hud.set_throw_power(-1.0)
	body.first_person = false
	_throw_origin = global_position
	var flat := Vector3(launch.x, 0.0, launch.z)
	if flat.length() > 0.1:
		_yaw = atan2(-flat.x, -flat.z)
	_pitch = -0.35
	_returning = false
	_throw_focus = global_position + Vector3.UP * 1.0
	_aim_watch_camera(_yaw, _pitch, 1.0)
	body.throw_ragdoll(launch, spin, _throw_ignore, 1 | 8)


func _update_thrown_frame(delta: float) -> void:
	if throw_state == Throw.FLYING:
		_throw_focus = _throw_focus.lerp(body.get_ragdoll_position(), 1.0 - exp(-12.0 * delta))
		_aim_watch_camera(_yaw, _pitch, 1.0 - exp(-7.0 * delta))
	elif throw_state == Throw.GETTING_UP:
		_get_up_time += delta
		if not _returning:
			# Watch it climb up, swinging round behind its back.
			var follow := 1.0 - exp(-2.5 * delta)
			_watch_yaw = lerp_angle(_watch_yaw, _yaw, follow)
			_watch_pitch = lerpf(_watch_pitch, -0.3, follow)
			_throw_focus = _throw_focus.lerp(global_position + Vector3.UP * 0.8, 1.0 - exp(-4.0 * delta))
			_aim_watch_camera(_watch_yaw, _watch_pitch, 1.0 - exp(-7.0 * delta))
			if _get_up_time >= _get_up_total:
				_returning = true
				_start_view_blend(GET_UP_VIEW_SECONDS)
		else:
			body.first_person = _view_blend < 0.25   # (the head disappears once the camera is nearly inside it)
			if _get_up_time >= _get_up_total + GET_UP_VIEW_SECONDS:
				throw_state = Throw.NONE
				body.first_person = true
				frozen = false


## While thrown: the player node (zones, saving...) stays with the body; once it lies still, get up.
func _physics_thrown(delta: float) -> void:
	_update_use_prompt()
	if throw_state == Throw.GETTING_UP and _get_up_time <= GET_UP_BLEND + delta:
		global_position = _rise_from.lerp(_rise_to, smoothstep(0.0, GET_UP_BLEND, _get_up_time))
	if throw_state != Throw.FLYING:
		return
	_throw_time += delta
	var hips := body.get_ragdoll_position()
	velocity = body.get_ragdoll_velocity()
	_check_thrown_landing(velocity.length(), delta)
	_feel_motion(velocity, 0.5)   # (landing and bouncing off things jolt the camera too, less)
	global_position = hips + Vector3.DOWN * 0.9
	_still_time = _still_time + delta if _throw_time > 0.8 and velocity.length() < 0.7 else 0.0
	if _still_time > 0.5 or _throw_time > THROW_LONGEST or hips.y < -20.0:
		_get_up_from_throw()


## A thrown body that is stopped hard (the ground, a wall) takes the speed it lost as damage; it never takes the last health.
func _check_thrown_landing(speed_now: float, delta: float) -> void:
	_throw_hurt_wait -= delta
	var lost := _throw_prev_speed - speed_now
	_throw_prev_speed = speed_now
	if lost <= THROW_LANDING_SAFE or _throw_hurt_wait > 0.0 or _throw_time < 0.12 or _throw_hurt >= THROW_HURT_MAX:
		return
	var amount := minf(minf((lost - THROW_LANDING_SAFE) * THROW_LANDING_PER_SPEED, THROW_LANDING_MAX), THROW_HURT_MAX - _throw_hurt)
	_throw_hurt += amount
	_throw_hurt_wait = 0.3   # (one landing is a few frames of bouncing)
	hurt_in_crash(amount)


## On foot, down from a height: `speed_now` m/s into the ground.
func _check_foot_landing(speed_now: float) -> void:
	if speed_now > FALL_SAFE_SPEED:
		hurt_in_crash(minf((speed_now - FALL_SAFE_SPEED) * FALL_DAMAGE_PER_SPEED, FALL_DAMAGE_MAX))


## The outside camera: behind the body as seen along `yaw` / `pitch`, or from another angle when something is in the
## way (lying against a car or a wall). `ease` 0..1: how far it moves there this frame.
func _aim_watch_camera(yaw: float, pitch: float, ease: float) -> void:
	var pivot := _throw_focus + Vector3.UP * 0.45
	var best := Vector3.ZERO
	var best_room := -1.0
	for turn: Vector2 in THROW_CAMERA_ANGLES:
		var angle := Basis.from_euler(Vector3(clampf(pitch + turn.y, -1.35, 0.3), yaw + turn.x, 0.0))
		var arm := angle * Vector3(0.0, 0.0, THROW_CAMERA_DISTANCE)
		var room := ChaseCamera.room(get_world_3d().direct_space_state, pivot, arm, _throw_ignore)
		if room > best_room:
			best_room = room
			best = arm
		if room >= THROW_CAMERA_ROOM:
			break
	if ease >= 1.0:
		_watch_arm = best
	else:
		_watch_arm = _watch_arm.normalized().slerp(best.normalized(), ease) * THROW_CAMERA_DISTANCE
	var room_now := ChaseCamera.room(get_world_3d().direct_space_state, pivot, _watch_arm, _throw_ignore)
	_watch_distance = room_now if ease >= 1.0 else lerpf(_watch_distance, room_now, minf(ease * 2.0, 1.0))
	var at := pivot + _watch_arm.normalized() * _watch_distance
	_watch_view = Transform3D(Basis.looking_at(-_watch_arm.normalized()), at)


func _get_up_from_throw() -> void:
	var lying := body.capture_ragdoll_pose()
	var skeleton := body.skeleton
	var chest := skeleton.find_bone("Spine")
	var hips := lying[skeleton.find_bone("Hips")].origin
	var along := lying[skeleton.find_bone("Head")].origin - hips
	# which way the chest looks: up = on your back (you sit up facing your feet), down = on your front
	var turned := lying[chest].basis.orthonormalized() * skeleton.get_bone_global_rest(chest).basis.orthonormalized().inverse()
	var face := -along if (turned * Vector3.BACK).y > 0.0 else along
	face.y = 0.0
	var yaw := atan2(-face.x, -face.z) if face.length() > 0.05 else _yaw
	var spot := _find_stand_spot(hips)
	_watch_yaw = _yaw
	_watch_pitch = _pitch
	_returning = false
	_view_blend = 0.0
	body.stop_ragdoll()
	_stand_at(spot, yaw)
	body.first_person = false
	_get_up_total = body.get_up_from(lying, self, GET_UP_BLEND)
	# A standing_up clip starts you exactly where the body lies, which can be on a bench or against a wall: then you
	# slide over to the free spot while climbing up.
	_rise_from = global_position
	_rise_to = global_position if _has_room(global_position) else spot
	_yaw = rotation.y   # (a standing_up clip may have turned us)
	reset_physics_interpolation()
	_pitch = -0.15
	_eye = eye_height
	_get_up_time = 0.0
	throw_state = Throw.GETTING_UP
	_update_camera()


## Somewhere to stand near where the pelvis came to rest: on whatever is under it, not inside a wall. The nearest spot
## wins, but climbing up counts against it (rather beside a bench than on its backrest).
func _find_stand_spot(hips: Vector3) -> Vector3:
	if hips.y < -20.0:
		return _throw_origin + Vector3.UP * 0.1
	var space := get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.33
	capsule.height = 1.75
	var offsets: Array[Vector3] = [Vector3.ZERO]
	for reach: float in [0.55, 1.0, 1.5]:
		for k in 8:
			offsets.append(Vector3(reach, 0.0, 0.0).rotated(Vector3.UP, TAU * k / 8.0))
	var spots: Array[Vector3] = []
	var far: Array[float] = []
	for offset in offsets:
		var above := hips + offset + Vector3.UP * 0.4
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(above, above + Vector3.DOWN * 40.0, 1, _throw_ignore))
		if down.is_empty():
			continue
		var spot: Vector3 = down.position + Vector3.UP * 0.03
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(hips + Vector3.UP * 0.25, spot + Vector3.UP * 0.9, 1, _throw_ignore)).is_empty():
			continue   # (a wall in between)
		var room := PhysicsShapeQueryParameters3D.new()
		room.shape = capsule
		room.transform = Transform3D(Basis(), spot + Vector3.UP * 0.92)
		room.collision_mask = 1
		room.exclude = [get_rid()]
		if space.intersect_shape(room, 1).is_empty():
			spots.append(spot)
			far.append(offset.length())
	if spots.is_empty():
		return _throw_origin + Vector3.UP * 0.1
	var lowest := INF
	for spot in spots:
		if spot.y > hips.y - 1.2:   # (not off the edge of the roof you landed on)
			lowest = minf(lowest, spot.y)
	var chosen := spots[0]
	var chosen_cost := INF
	for i in spots.size():
		var cost := far[i] + 3.0 * maxf(0.0, spots[i].y - lowest) + (100.0 if spots[i].y <= hips.y - 1.2 else 0.0)
		if cost < chosen_cost:
			chosen_cost = cost
			chosen = spots[i]
	return chosen


## True if you can stand with your feet at `spot`: something to stand on and nothing in the way.
func _has_room(spot: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var ground := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 0.3, spot + Vector3.DOWN * 0.35, 1, _throw_ignore)
	if space.intersect_ray(ground).is_empty():
		return false
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.33
	capsule.height = 1.75
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = capsule
	room.transform = Transform3D(Basis(), spot + Vector3.UP * 0.92)
	room.collision_mask = 1
	room.exclude = [get_rid()]
	return space.intersect_shape(room, 1).is_empty()


## Ends a throw at once (moved somewhere else by something).
func _cancel_throw() -> void:
	if throw_state == Throw.NONE:
		return
	if throw_state == Throw.FLYING:
		body.stop_ragdoll()
	throw_state = Throw.NONE
	_stand_at(global_position, _yaw)
	body.end_seated()
	frozen = false


func _riding_input(event: InputEvent) -> void:
	if event.is_action_pressed("drop"):
		request_exit_vehicle()
	elif event.is_action_pressed("camera_view"):
		toggle_view()
	elif interactor.wants(event):
		interactor.try_interact()
	elif event.is_action_pressed("activate"):   # E with nothing to use: off you get
		request_exit_vehicle()


func toggle_view() -> void:
	if vehicle == null:
		return
	_start_view_blend()
	third_person = not third_person
	vehicle.chase_view = third_person
	chase.reset()
	_look_yaw = 0.0
	_rear_view = false
	_backing_time = 0.0
	_pitch = THIRD_PERSON_PITCH if third_person else RIDE_PITCH
	_apply_view_mode()
	_update_camera()


## From outside you see your whole body (and you cannot reach for things).
func _apply_view_mode() -> void:
	body.first_person = not third_person
	interactor.enabled = not third_person and vehicle == null


## One physics frame on a vehicle.
func _ride(delta: float) -> void:
	_update_use_prompt()
	_update_timers(delta)
	var able := not frozen and not busy
	# (two separate axes: pedalling and steering at once must not weaken either, as get_vector would)
	vehicle.throttle = Input.get_axis("move_back", "move_forward") if able else 0.0
	vehicle.steer_input = Input.get_axis("move_left", "move_right") if able else 0.0
	var fit := able and GameState.can_exert()   # (winded: you can still ride, steer and brake)
	vehicle.boost = fit and Input.is_action_pressed("sprint")
	vehicle.lift = fit and Input.is_action_pressed("wheelie")
	vehicle.jump_held = able and Input.is_action_pressed("jump") and (fit or vehicle.jump_held)
	vehicle.crouch_held = able and Input.is_action_pressed("crouch")
	if not able:
		vehicle.throttle = -1.0 if vehicle.speed > 0.05 else 0.0
	if _exit_wanted:
		vehicle.throttle = -1.0 if vehicle.speed > 0.05 else 0.0
		vehicle.boost = false
		vehicle.lift = false
		vehicle.jump_held = false
		vehicle.crouch_held = false
		if absf(vehicle.speed) <= 1.0:
			_exit_wanted = false
			request_exit_vehicle()
			if vehicle == null:
				return
	vehicle.simulate(delta)
	if vehicle == null:
		return   # (thrown off)
	if vehicle.get_no_ride_place() != &"":
		bail_off_vehicle()
		return
	_follow_vehicle()
	_feel_motion(vehicle.velocity)
	GameState.exert(vehicle.take_exertion())
	_push_items(velocity)


## The player's own body (used by zones, supervisors, doors...) goes where the vehicle is.
func _follow_vehicle() -> void:
	global_position = vehicle.global_position
	velocity = vehicle.velocity
	rotation = Vector3(0.0, vehicle.rotation.y, 0.0)
	_yaw = _view_heading + _look_yaw


## One rendered frame on a vehicle: move its parts, sit the body on it, and let the view swing back to the front.
func _update_riding_frame(delta: float) -> void:
	vehicle.animate(delta)
	var wanted := vehicle.get_view_follow_scale()
	_follow_ease = move_toward(_follow_ease, wanted, (FOLLOW_LOOSEN if wanted < _follow_ease else FOLLOW_TIGHTEN) * delta)
	var follow := (vehicle.chase_follow if third_person else vehicle.view_follow) * _follow_ease
	_view_heading = lerp_angle(_view_heading, vehicle.get_global_transform_interpolated().basis.get_euler().y,
			1.0 - exp(-follow * delta))
	var seat := vehicle.visual.get_global_transform_interpolated()
	var pose := vehicle.get_rider_pose()
	if pose != null:
		pose.shoulder_shift = Vector3.ZERO if third_person else vehicle.get_first_person_shoulders()
	body.seat_on(seat, pose)
	_look_idle += delta
	if third_person:
		_centre_chase_view(delta)
	elif _look_idle > 1.5 and absf(vehicle.speed) > 3.0:
		_look_yaw = move_toward(_look_yaw, 0.0, 1.2 * delta)


## Leave the mouse alone and the camera behind settles back where it belongs: behind you, or, while you are backing up,
## in front of you looking the way you go (as in GTA).
func _centre_chase_view(delta: float) -> void:
	if vehicle.speed < -REAR_VIEW_SPEED:
		_backing_time += delta
		_stopped_time = 0.0
		if _backing_time > REAR_VIEW_AFTER:
			_rear_view = true
	else:
		_backing_time = 0.0
		_stopped_time = _stopped_time + delta if absf(vehicle.speed) < 0.3 else 0.0
		if vehicle.speed > 0.5 or _stopped_time > REAR_VIEW_ENDS_STOPPED:
			_rear_view = false
	if _look_idle < (CENTRE_AFTER_ROLLING if absf(vehicle.speed) > 0.8 else CENTRE_AFTER_STILL):
		return
	var ease := 1.0 - exp(-CENTRE_RATE * delta)
	_look_yaw = wrapf(lerp_angle(_look_yaw, PI if _rear_view else 0.0, ease), -PI, PI)
	_pitch = lerpf(_pitch, THIRD_PERSON_PITCH, ease)


## Fans and conveyors call this every physics frame while the player is in them.
func add_wind(wind: Vector3) -> void:
	_wind_next += wind


## Pushes the player (a rotating barrier, a pendulum).
func knockback(impulse: Vector3) -> void:
	velocity += impulse


## Shakes the camera. With `seconds` > 0 the shake dies out in about that long.
func add_shake(amount: float, seconds: float = 0.0) -> void:
	shake = minf(3.0, shake + amount)
	shake_decay = shake / seconds if seconds > 0.0 else 0.6


## Falls over: the camera drops and tips onto its side (the player is frozen by the caller). `await` it.
func fall_over(seconds: float = 0.9) -> void:
	_cancel_throw()
	stand_up()
	exit_vehicle(true)
	faint_side = 1.0 if randf() < 0.5 else -1.0
	if _faint_tween != null:
		_faint_tween.kill()
	_faint_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_faint_tween.tween_property(self, "faint_blend", 1.0, seconds)
	await _faint_tween.finished


## Gets back up from lying (after waking). `await` it.
func get_up(seconds: float = 1.6) -> void:
	if _faint_tween != null:
		_faint_tween.kill()
	_faint_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_faint_tween.tween_property(self, "faint_blend", 0.0, seconds)
	await _faint_tween.finished


## Hot floor event: you may touch the burning floor for only 2 seconds in a row;
## standing on anything else (a shelf, a box, an item, a platform) resets the timer.
func _check_hot_floor(delta: float) -> void:
	if not hot_floor_active:
		return
	var on_hot_ground := false
	if is_on_floor():
		for i in get_slide_collision_count():
			var collision := get_slide_collision(i)
			if collision.get_normal().y > 0.7 and (collision.get_collider() as Node).is_in_group("hot_floor"):
				on_hot_ground = true
	if on_hot_ground:
		hot_floor_time = minf(hot_floor_time + delta, HOT_FLOOR_LIMIT)
	else:
		hot_floor_time = maxf(0.0, hot_floor_time - delta * (2.0 if is_on_floor() else 0.6))   # the feet cool down
	hud.set_heat(hot_floor_time / HOT_FLOOR_LIMIT)
	if on_hot_ground and hot_floor_time >= HOT_FLOOR_LIMIT:
		# Fully heated: the floor now burns you, point by point.
		GameState.damage(HOT_FLOOR_DAMAGE * delta)
		_burn_flash_timer -= delta
		if _burn_flash_timer <= 0.0:
			_burn_flash_timer = 0.55
			hud.flash_hurt(0.45, 0.5)
		if GameState.health <= 0.0:
			hot_floor_time = 0.0
			GameState.knockout_health = 8.0
			GameState.knocked_out.emit("burned your feet on the hot floor")


## Switches the hot-floor mechanic on or off (the event calls this).
func set_hot_floor(active: bool) -> void:
	hot_floor_active = active
	hot_floor_time = 0.0
	if not active:
		hud.set_heat(-1.0)


## What each effort costs (see GameState.exert). Flat-out sprinting empties a full bar in about 12 seconds.
const SPRINT_ENERGY := 8.0          # per second
const SPRINT_CARRY_ENERGY := 2.0    # ...more with a box in your arms
const CARRY_ENERGY := 1.5           # per second, just walking with one
const SWIM_ENERGY := 2.0
const JUMP_ENERGY := 8.0
const PUNCH_ENERGY := 4.0
const THROW_ENERGY := 2.0           # ...plus up to THROW_POWER_ENERGY for a full swing
const THROW_POWER_ENERGY := 8.0


func _use_energy(delta: float, moving: bool, sprinting: bool) -> void:
	var rate := 0.0
	if moving and swimming:
		rate = SPRINT_ENERGY if sprinting else SWIM_ENERGY
	elif moving and sprinting and not _crouching:
		rate = SPRINT_ENERGY + (SPRINT_CARRY_ENERGY if carried != null else 0.0)
	elif moving and carried != null:
		rate = CARRY_ENERGY
	GameState.exert(rate * delta)


## Puts the player somewhere else instantly (waking up after a knock-out, being thrown out).
func teleport_to(position: Vector3, yaw: float) -> void:
	_cancel_throw()
	stand_up()
	exit_vehicle(true)
	_view_blend = 0.0
	chase.reset()
	global_position = position
	velocity = Vector3.ZERO
	_yaw = yaw
	reset_physics_interpolation()
	_update_camera()


## Crouch while the key is held; stand back up only when there is room above.
## On the ground the upper body sinks towards the feet. In the AIR (as in Counter-Strike) the feet are
## pulled up to the body instead, so the camera does not drop: the body is moved up by the difference
## and the camera height changes with it; standing up in the air lets the feet down again.
func _update_crouch() -> void:
	var wants := Input.is_action_pressed("crouch") and vehicle == null and water_depth < 0.4
	var growth := stand_height - crouch_height
	if wants and not _crouching:
		_crouching = true
		_set_body_height(crouch_height)
		if not is_on_floor():
			global_position.y += growth
			_eye = _crouch_eye
			reset_physics_interpolation()
	elif not wants and _crouching:
		if not is_on_floor() and not test_move(global_transform, Vector3.DOWN * growth):
			# In the air with room below: the feet go back down, the head stays where it is.
			_crouching = false
			_set_body_height(stand_height)
			global_position.y -= growth
			_eye = eye_height
			reset_physics_interpolation()
		# Is there a ceiling in the way of growing back to full height?
		elif not test_move(global_transform, Vector3.UP * growth):
			_crouching = false
			_set_body_height(stand_height)


## Wet or dry: how deep you stand, whether you float, and the splashes and ripples you make.
func _update_water(delta: float) -> void:
	var before := water_depth
	water_depth = Water.depth_at(global_position)
	var was_swimming := swimming
	if swimming:
		swimming = water_depth > float_depth - 0.15
	else:
		swimming = water_depth > float_depth - 0.02
	if swimming and not was_swimming:
		Stats.add(&"swims")
	body.floating = swimming
	if water_depth > 0.15 and before <= 0.15:
		Water.splash(get_parent(), global_position, clampf(0.2 - velocity.y * 0.2, 0.2, 1.5))
	_ripple_wait -= delta
	if water_depth > 0.15 and _ripple_wait <= 0.0:
		var moving := Vector2(velocity.x, velocity.z).length() > 0.4
		if moving or swimming:
			Water.ripple(get_parent(), global_position, 1.0 if moving else 0.7, 1.2)
		_ripple_wait = 0.45 if moving else 1.3


## Swimming up to a bank and jumping: hauls you up onto it, if there is ground in front within reach of the water.
func _climb_out() -> void:
	var ahead := -global_basis.z
	ahead.y = 0.0
	ahead = ahead.normalized()
	var space := get_world_3d().direct_space_state
	for reach: float in [0.8, 1.2, 1.6]:
		var at := global_position + ahead * reach
		var query := PhysicsRayQueryParameters3D.create(Vector3(at.x, Water.level() + 2.2, at.z), Vector3(at.x, Water.level() + 0.1, at.z), 1, [get_rid()])
		var hit := space.intersect_ray(query)
		if hit.is_empty() or (hit.normal as Vector3).y < 0.7 or (hit.position as Vector3).y - Water.level() > CLIMB_REACH:
			continue
		var land: Vector3 = (hit.position as Vector3) + ahead * 0.35 + Vector3.UP * 0.05
		_climbing = true
		Water.splash(get_parent(), global_position, 0.3)
		var climb := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		climb.tween_property(self, "global_position", Vector3(global_position.x, land.y + 0.1, global_position.z), 0.45).set_trans(Tween.TRANS_SINE)
		climb.tween_property(self, "global_position", land, 0.3).set_trans(Tween.TRANS_SINE)
		climb.tween_callback(func() -> void: _climbing = false)
		return


## Resizes the collision capsule, keeping the feet where they are.
func _set_body_height(height: float) -> void:
	var collision := $CollisionShape3D as CollisionShape3D
	(collision.shape as CapsuleShape3D).height = height
	collision.position.y = height / 2.0


# `_physics_process` runs at a fixed rate (60 Hz default) - use it for anything
# involving physics bodies. `delta` is the time step in seconds.
func _physics_process(delta: float) -> void:
	if throw_state != Throw.NONE or vehicle != null:
		_own_velocity = Vector2.ZERO
		_stride_speed = 0.0
		body.stride_speed = 0.0
		if throw_state != Throw.NONE:
			_physics_thrown(delta)
		else:
			_ride(delta)
		return
	if seat != null:
		_sit_frame(delta)
		return
	# Turn the body to match where we look, so "forward" below follows the camera.
	rotation.y = _yaw
	_tick_hold(delta)
	_update_use_prompt()
	_update_water(delta)
	_update_crouch()

	# Gravity (in deep water: buoyancy instead)
	if swimming and not _climbing and not frozen and Input.is_action_just_pressed("jump"):
		_climb_out()
	if _climbing:
		velocity = Vector3.ZERO
		return
	if swimming:
		var bob := sin(Time.get_ticks_msec() / 1000.0 * 2.3) * 0.07
		velocity.y = move_toward(velocity.y, clampf((water_depth - float_depth) * 3.0, -1.2, 1.5) + bob, 30.0 * delta)
	elif not is_on_floor():
		velocity.y -= _gravity * gravity_factor * delta
	elif Input.is_action_just_pressed("jump") and not _crouching and not frozen and water_depth < 0.6 and GameState.can_exert():
		# v = sqrt(2 * g * h) launches us exactly `jump_height` metres up.
		velocity.y = sqrt(2.0 * _gravity * jump_height)
		GameState.exert(JUMP_ENERGY)

	# Input.get_vector turns four actions into a normalised 2D direction.
	# "move_forward" is the negative-Y end, matching Godot's -Z = forward.
	_update_timers(delta)
	var input_dir := Vector2.ZERO
	if not frozen and not busy:
		input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	# `transform.basis` rotates the local direction into world space, so
	# "forward" follows where the body is facing.
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	var sprinting := Input.is_action_pressed("sprint") and not frozen and not punch.guarding and GameState.can_exert()
	var speed := sprint_speed if sprinting else walk_speed
	if _crouching and is_on_floor():
		speed = walk_speed * crouch_speed_factor   # (crouched on the ground: slow. In the air the legs are only pulled up: no change in speed)
	if swimming:
		speed = swim_speed * (1.5 if sprinting else 1.0)
	elif water_depth > 0.25:   # wading: the water holds your legs, more the deeper
		speed = minf(speed, lerpf(sprint_speed, walk_speed, smoothstep(0.25, 0.6, water_depth)))
		speed *= lerpf(1.0, wade_speed_factor, smoothstep(0.35, float_depth, water_depth))
	speed *= get_carry_speed_factor()
	if item_action != null:
		speed *= item_action.speed_factor()   # (winding up, or standing over a golf ball)
	if punch.guarding:
		speed *= 0.5   # walking with your guard up is slow (and there is no sprinting)
	_use_energy(delta, input_dir != Vector2.ZERO, sprinting)
	var target := direction * speed
	# Stop faster than we start, so letting go of the keys halts you almost at once.
	var rate := acceleration if input_dir != Vector2.ZERO else deceleration
	if _stumble > 0.0:   # (just put off a moving vehicle: your legs need a moment to catch up)
		_stumble -= delta
		rate = minf(rate, STUMBLE_RATE)
	if friction_factor < 1.0:
		# A waxed floor: little grip, and a heavy box makes it even worse.
		rate *= friction_factor / (1.0 + 0.08 * (carried.get_weight() if carried != null else 0.0))
	_own_velocity = _own_velocity.move_toward(Vector2(target.x, target.z),
			(acceleration if input_dir != Vector2.ZERO else deceleration) * delta)
	# Wind (fans) and conveyors add to where we want to go; updrafts push upwards.
	_wind = _wind_next
	_wind_next = Vector3.ZERO
	target += Vector3(_wind.x, 0.0, _wind.z)
	var horizontal := Vector2(velocity.x, velocity.z).move_toward(
			Vector2(target.x, target.z), rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	velocity.y += _wind.y * delta

	var move_velocity := velocity  # (move_and_slide changes it when we bump into things)
	var height_before := global_position.y
	var was_on_floor := is_on_floor()
	move_and_slide()
	if is_on_floor() and not was_on_floor and vehicle == null and not swimming and throw_state == Throw.NONE:
		_check_foot_landing(-move_velocity.y)
	if _push_items(move_velocity) and was_on_floor and global_position.y > height_before:
		# Walking into a low item must push it, not lift us over it: undo the climb.
		global_position.y = height_before
		velocity.y = minf(velocity.y, 0.0)
	_update_stride()
	_check_hot_floor(delta)


## How fast the legs are going this tick (see `_own_velocity`). Walking into a wall they stop; just put off a moving
## vehicle they run off your momentum.
func _update_stride() -> void:
	_stride_speed = _own_velocity.length()
	var actual := Vector2(velocity.x, velocity.z).length()
	if _stumble > 0.0:
		_stride_speed = actual
	elif is_on_wall():
		_stride_speed = minf(_stride_speed, actual)
	body.stride_speed = _stride_speed
