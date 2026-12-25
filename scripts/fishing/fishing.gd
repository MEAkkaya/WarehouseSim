class_name Fishing
extends Node3D
## Fishing (a child of the player), the way Minecraft does it. Select the fishing rod in the hotbar:
##   READY   click: the rod swings back and throws the float where you are looking
##   CAST    the float flies; it floats on water and just lies there on anything else
##   FLOAT   it bobs. After a while a shadow comes through the water towards it...
##   BITE    ...and pulls it under. Click now and the catch flies out into your hotbar
##   REEL    the line comes back (clicking at any other time brings it back empty)
## You can walk about with the line out; it comes in by itself if you go too far. There is no screen part: the float,
## the water, the rod (and your own sounds) say what is happening.
## This node draws everything itself (rod, line, float, shadow) and poses the player's arms (ArmIK).

enum State { OFF, READY, CAST, FLOAT, BITE, GROUND, REEL }

const ROD_ID := &"fishing_rod"   ## (the plain rod; every rod has `ItemData.rod_tier` 0 or more)
const ROD_SCENE := preload("res://scenes/props/fishing_rod_view.tscn")
const BOBBER_SCENE := preload("res://scenes/props/bobber.tscn")
const WIND_UP_SECONDS := 0.16      ## the rod goes back before the float leaves
const REEL_SECONDS := 0.32

@export_group("Casting")
@export var cast_speed: float = 12.0            ## m/s along where you look...
@export var cast_lift: float = 3.0              ## ...plus this much upwards
@export var float_gravity: float = 11.0
@export var line_length: float = 24.0           ## walk further than this from the float and it comes in
@export_group("Biting")
@export var wait_min: float = 4.0               ## seconds before something comes along
@export var wait_max: float = 13.0
@export var approach_min: float = 1.3           ## seconds the shadow takes to swim to the float
@export var approach_max: float = 2.4
@export var bite_window: float = 1.1            ## seconds to click once the float goes under
@export var rain_wait_factor: float = 0.7       ## in the rain they come sooner
@export_group("Holding (metres from the eyes: x right, y up, -z forward)")
@export var grip_position: Vector3 = Vector3(0.22, -0.31, -0.52)
@export var left_shoulder: Vector3 = Vector3(-0.06, -0.38, -0.2)
@export var right_shoulder: Vector3 = Vector3(0.34, -0.38, -0.2)
@export var rod_elevation_degrees: float = 34.0
@export var rod_yaw_degrees: float = 3.0        ## + = the tip points more to the left
@export var pitch_follow: float = 0.65          ## how much of your looking up and down the rod follows

var state: State = State.OFF
var player: Player = null

var _rod: FishingRodView = null
var _bobber: Node3D = null
var _line: ImmediateMesh = null
var _arms: ArmIK = null
var _shadow: MeshInstance3D = null
var _spray: CPUParticles3D = null
var _time: float = 0.0              # since the state began
var _raise: float = 0.0             # 0..1 the rod coming up after you take it out
var _elevation: float = 0.0
var _side: float = 0.0              # rod swung to the side (rad, + = right)
var _bend: float = 0.0
var _reel_turns: float = 0.0
var _click_wait: float = 0.0

# flying and floating
var _thrown: bool = false           # CAST: has the float left the rod yet
var _velocity: Vector3
var _spot: Vector3                  # where it floats / lies
# biting
var _wait_left: float = 0.0
var _approach: float = 0.0          # how long the shadow swims for
var _approach_from: Vector3
var _wake_wait: float = 0.0
var _catch: Dictionary = {}
# reeling
var _reel_from: Vector3
var _prize: Node3D = null
var _prize_from: Vector3
var _prize_seconds: float = 0.6
var _prize_length: float = 0.0      # of a fish, in metres (0 = something else)


## Called by the player in its _ready.
func setup(p_player: Player) -> void:
	player = p_player
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_transform = Transform3D.IDENTITY
	_rod = ROD_SCENE.instantiate() as FishingRodView
	add_child(_rod)
	_bobber = BOBBER_SCENE.instantiate() as Node3D
	add_child(_bobber)
	var line_instance := MeshInstance3D.new()
	_line = ImmediateMesh.new()
	line_instance.mesh = _line
	var line_material := StandardMaterial3D.new()
	line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_material.albedo_color = Color(0.93, 0.95, 0.97)
	line_instance.material_override = line_material
	line_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line_instance)
	_make_water_effects()
	_attach_arms()
	player.body.model_replaced.connect(_attach_arms)   # (a new body type from the mirror: new skeleton, new arms)
	_hide_all()


## The arms that hold the rod are a child of the body's skeleton.
func _attach_arms() -> void:
	var was_active := _arms != null and _arms.active
	_arms = ArmIK.new()
	_arms.body = player.body
	_arms.active = was_active
	player.body.skeleton.add_child(_arms)


## The dark shape that swims up to the float, and the drops it throws up on the way.
func _make_water_effects() -> void:
	_shadow = MeshInstance3D.new()
	var oval := SphereMesh.new()
	oval.radius = 0.5
	oval.height = 1.0
	oval.radial_segments = 16
	oval.rings = 6
	_shadow.mesh = oval
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dark.albedo_color = Color(0.03, 0.09, 0.12, 0.55)
	_shadow.material_override = dark
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)
	_spray = CPUParticles3D.new()
	_spray.emitting = false
	_spray.amount = 36
	_spray.lifetime = 0.45
	_spray.local_coords = false
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_spray.emission_sphere_radius = 0.07
	_spray.direction = Vector3.UP
	_spray.spread = 40.0
	_spray.initial_velocity_min = 0.5
	_spray.initial_velocity_max = 1.4
	_spray.gravity = Vector3(0.0, -9.8, 0.0)
	_spray.scale_amount_min = 0.5
	_spray.scale_amount_max = 1.2
	var drop := BoxMesh.new()
	drop.size = Vector3.ONE * 0.028
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color(0.88, 0.96, 0.98)
	drop.material = white
	_spray.mesh = drop
	add_child(_spray)


# ------------------------------------------------------------------------------------------ what the player asks
func is_holding() -> bool:
	return state != State.OFF


## True while the float is away from the rod.
func is_line_out() -> bool:
	return state > State.READY


## Where the float is (only means something while the line is out).
func get_float_position() -> Vector3:
	return _bobber.global_position


func get_hints() -> PackedStringArray:
	match state:
		State.READY:
			return PackedStringArray(["[Left click] Cast", "[Q] Drop the rod"])
		State.CAST, State.GROUND:
			return PackedStringArray(["[Left click] Reel in"])
		State.FLOAT:
			return PackedStringArray(["Wait for the float to be pulled under", "[Left click] Reel in"])
		State.BITE:
			return PackedStringArray(["[Left click] Reel in!"])
	return PackedStringArray()


## Every input event of the player comes past here first. Returns true if fishing used it.
func handle_input(event: InputEvent) -> bool:
	if state == State.OFF:
		return false
	if event.is_action_pressed("interact"):   # left button
		return _clicked(true)
	if event.is_action_pressed("use_item"):   # right button does the same (and the rod is never thrown away)
		return _clicked(false)
	if event.is_action_pressed("drop") and is_line_out():
		_start_reel(false)
		return true
	return false


func _clicked(left: bool) -> bool:
	match state:
		State.READY:
			var focus := player.interactor.focused
			if left and is_instance_valid(focus) and focus.can_interact(player):
				return false   # (you aim at something to take or buy)
			if _click_wait > 0.0:
				return true
			if not player.inventory.has_room():
				player.hud.deny(true)
				return true
			_enter(State.CAST)
			_thrown = false
		State.CAST, State.GROUND, State.FLOAT:
			_start_reel(false)
		State.BITE:
			_start_reel(true)
	return true


# ------------------------------------------------------------------------------------------ each frame
func _process(delta: float) -> void:
	if player == null:
		return
	if not _may_hold():
		if state != State.OFF:
			_put_away()
		return
	if state == State.OFF:
		_take_out()
	_time += delta
	_click_wait = maxf(0.0, _click_wait - delta)
	_raise = move_toward(_raise, 1.0, delta * 3.2)
	player.interactor.enabled = not is_line_out()
	match state:
		State.CAST:
			_update_cast(delta)
		State.FLOAT:
			_update_float(delta)
		State.BITE:
			_update_bite(delta)
		State.REEL:
			_update_reel(delta)
	if (state == State.FLOAT or state == State.BITE or state == State.GROUND) \
			and player.global_position.distance_to(_spot) > line_length:
		_start_reel(false)
	_pose(delta)
	_update_bobber(delta)
	_draw_line()


func _may_hold() -> bool:
	var entry := player.inventory.get_selected()
	return entry != null and entry.kind == InventoryEntry.Kind.ITEM and entry.item.rod_tier >= 0 \
			and player.carried == null and player.hands_in_view() and player.faint_blend < 0.05 \
			and not player.swimming and not player.busy


func _enter(next: State) -> void:
	state = next
	_time = 0.0


func _take_out() -> void:
	_enter(State.READY)
	_raise = 0.0
	_elevation = deg_to_rad(rod_elevation_degrees)
	_side = 0.0
	_bend = 0.0
	_rod.visible = true
	_bobber.visible = true
	_arms.active = true
	_pose(0.0)
	_bobber.global_position = _tip() + Vector3.DOWN * 0.45


## Switched away, got on a vehicle, fell in...: the line is gone. A catch already on its way is still yours.
func _put_away() -> void:
	if _prize != null:
		_give()
	_enter(State.OFF)
	player.interactor.enabled = true
	_hide_all()


func _hide_all() -> void:
	_rod.visible = false
	_bobber.visible = false
	_line.clear_surfaces()
	_arms.active = false
	_hide_wake()


func _ready_again() -> void:
	_click_wait = 0.2
	_hide_wake()
	_enter(State.READY)


func _sound(sound: StringName, volume: float = -8.0, pitch: float = 1.0) -> void:
	Cues.play(self, sound, volume, pitch)


# ---- casting ---------------------------------------------------------------------------------------------------
func _update_cast(delta: float) -> void:
	if not _thrown:
		if _time < WIND_UP_SECONDS:
			return
		_thrown = true
		_spot = _tip()
		_bobber.global_position = _spot
		_velocity = -player.camera.global_basis.z * cast_speed + Vector3.UP * cast_lift
		_sound(&"cast", -6.0, randf_range(0.95, 1.05))
		return
	_reel_turns -= delta * 3.5
	_velocity.y -= float_gravity * delta
	var from := _spot
	var to := from + _velocity * delta
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var reached: Vector3 = to if hit.is_empty() else hit.position
	var level := Water.level()
	if reached.y <= level and Water.is_water(Vector2(reached.x, reached.z)):
		_splash_down(Vector3(reached.x, level, reached.z))
	elif not hit.is_empty():
		var normal: Vector3 = hit.normal
		if normal.y > 0.6:   # it lands and stays
			_spot = reached + normal * 0.04
			_enter(State.GROUND)
			_sound(&"plop", -18.0, 1.6)
		else:   # off a wall or a post, and on it goes
			_spot = reached + normal * 0.03
			_velocity = _velocity.bounce(normal) * 0.25
	else:
		_spot = to
	if _time > 6.0 or _spot.y < level - 6.0:
		_start_reel(false)


func _splash_down(at: Vector3) -> void:
	_spot = at
	Water.splash(self, at, 0.25)
	_sound(&"plop")
	_enter(State.FLOAT)
	_begin_wait()


# ---- waiting and biting ----------------------------------------------------------------------------------------
func _begin_wait() -> void:
	_catch = FishingCatches.roll(_rod_tier(), 0.35 * Weather.rain)   # (known already: its shadow is as big as it is)
	_approach = randf_range(approach_min, approach_max)
	_wait_left = randf_range(wait_min, wait_max) * lerpf(1.0, rain_wait_factor, Weather.rain) + _approach
	_hide_wake()


## The last `_approach` seconds of the wait: a shadow comes through the water, throwing up drops.
func _update_float(delta: float) -> void:
	var before := _wait_left
	_wait_left -= delta
	if _wait_left > _approach:
		return
	if before > _approach:
		_approach_from = _pick_approach_start()
		_wake_wait = 0.0
	var way := _spot - _approach_from
	var left := clampf(_wait_left / _approach, 0.0, 1.0)
	var along := way.normalized()
	var weave := along.cross(Vector3.UP) * sin(left * 17.0) * 0.16 * left
	var at := _spot - way * left + weave
	at.y = Water.level()
	var shade := clampf((1.0 - left) * 5.0, 0.0, 1.0)
	_shadow.visible = true
	var long := maxf(0.5, _catch.length)
	_shadow.global_transform = Transform3D(
			Basis.looking_at(along, Vector3.UP).scaled_local(Vector3(0.36 * long, 0.02, 1.1 * long) * shade),
			at - along * (long - 0.5) * 0.5 + Vector3.UP * 0.006)
	_spray.global_position = at + along * 0.2 + Vector3.UP * 0.02
	_spray.emitting = true
	_wake_wait -= delta
	if _wake_wait <= 0.0:
		_wake_wait = 0.17
		Water.ripple(self, at, 0.3, 0.7)
	if _wait_left <= 0.0:
		_bite()


## Somewhere on the water two or three metres from the float.
func _pick_approach_start() -> Vector3:
	var turn := randf() * TAU
	for attempt in 10:
		var reach := randf_range(2.0, 3.2) if attempt < 6 else 1.0
		var at := _spot + Vector3(cos(turn), 0.0, sin(turn)) * reach
		if Water.is_water(Vector2(at.x, at.z)):
			return at
		turn += TAU * 0.31
	return _spot + Vector3(0.8, 0.0, 0.0)


func _hide_wake() -> void:
	_shadow.visible = false
	_spray.emitting = false


## The tier of the rod in your hands.
func _rod_tier() -> int:
	var entry := player.inventory.get_selected()
	if entry != null and entry.kind == InventoryEntry.Kind.ITEM:
		return maxi(entry.item.rod_tier, 0)
	return 0


func _bite() -> void:
	_hide_wake()
	_enter(State.BITE)
	Water.splash(self, _spot, 0.7 + minf(0.8, 0.1 * _catch.length))
	Water.ripple(self, _spot, 1.3, 0.9)
	_sound(&"bite", -5.0)
	player.add_shake(0.18, 0.2)


func _update_bite(delta: float) -> void:
	_wake_wait -= delta
	if _wake_wait <= 0.0:   # it thrashes down there
		_wake_wait = 0.26
		Water.splash(self, _bobber.global_position, 0.12)
	if _time >= bite_window:   # too slow: it lets go
		Water.ripple(self, _spot, 1.1, 1.2)
		_enter(State.FLOAT)
		_begin_wait()


# ---- reeling in ------------------------------------------------------------------------------------------------
func _start_reel(hooked: bool) -> void:
	_reel_from = _bobber.global_position
	_hide_wake()
	_enter(State.REEL)
	_sound(&"reel", -8.0, randf_range(0.95, 1.05))
	if not hooked:
		return
	var item := ItemCatalog.find(_catch.id)
	if item == null:
		return
	var heavy: float = _catch.heavy
	_prize_from = Vector3(_spot.x, Water.level(), _spot.z)
	_prize_seconds = 0.5 + 0.35 * heavy + _prize_from.distance_to(player.global_position) * 0.012
	var visual := item.create_visual()
	var bounds := item.measure_visual(visual)
	var longest := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	_prize_length = item.length
	_prize_seconds += minf(1.5, 0.12 * _prize_length)
	# A fish comes at its real size: you see what you have caught. Of the rest, big things shrink and a watch is blown up.
	var shown := 1.0 if _prize_length > 0.0 else clampf(0.4 / maxf(longest, 0.01), 0.35, 3.0)
	visual.scale = Vector3.ONE * shown
	visual.position = -bounds.get_center() * shown
	_prize = Node3D.new()
	_prize.add_child(visual)
	add_child(_prize)
	_prize.global_position = _prize_from
	Water.splash(self, _prize_from, 0.9 + minf(1.6, 0.2 * _prize_length))
	if _prize_length > 2.0:
		Water.ripple(self, _prize_from, _prize_length, 1.6)
	player.add_shake(0.15 + 0.3 * heavy, 0.25)


func _update_reel(delta: float) -> void:
	_reel_turns += delta * 4.0
	if _prize == null:
		if _time >= REEL_SECONDS:
			_ready_again()
		return
	var t := clampf(_time / _prize_seconds, 0.0, 1.0)
	var to := player.global_position + Vector3.UP * 0.95 \
			- Basis(Vector3.UP, player.get_look_yaw()) * Vector3(-0.1, 0.0, 0.45)
	var height := 0.9 + _prize_from.distance_to(to) * 0.14 + minf(4.0, _prize_length * 0.3)
	_prize.global_position = _prize_from.lerp(to, t) + Vector3.UP * sin(PI * t) * height
	if _prize_length <= 0.0:
		_prize.rotate_y(delta * 7.0)
		_prize.rotation.x += delta * 4.0
	else:
		_fly_fish(t, to)
	if t >= 1.0:
		_give()
		_ready_again()


## The fish leaps out nose first, wriggling, rolls over on its side at the top (so you see all of it) and comes down to
## you. It only gets smaller when it would run into your face.
func _fly_fish(t: float, to: Vector3) -> void:
	var way := to - _prize_from
	way.y = 0.0
	var steer := Basis.looking_at(way.normalized() if way.length() > 0.1 else Vector3.FORWARD, Vector3.UP)
	var slow := 1.0 + 0.25 * _prize_length
	var broadside := sin(PI * clampf(t * 1.15, 0.0, 1.0)) * 1.25
	var nose := lerpf(1.1, -0.7, t)
	_prize.global_basis = steer * Basis(Vector3.UP, broadside + sin(_time * 24.0 / slow) * 0.16) * Basis(Vector3.RIGHT, nose)
	var room := _prize.global_position.distance_to(player.camera.global_position) * 1.5
	_prize.scale = Vector3.ONE * clampf(room / _prize_length, minf(1.0, 0.3 / _prize_length), 1.0)


func _give() -> void:
	var item := ItemCatalog.find(_catch.id)
	if player.inventory.has_room():
		player.inventory.add(InventoryEntry.make_item(item, null))
	else:
		var forward := Basis(Vector3.UP, player.get_look_yaw()) * Vector3.FORWARD
		WorldItem.spawn_loose(item, player.get_parent(), player.global_position + forward * (0.8 + item.length * 0.6) + Vector3.UP)
	Stats.add(&"trash_fished")
	if item.length > 0.0:
		Stats.set_max(&"biggest_fish", item.length)
	_sound(&"catch", -6.0)
	_prize.queue_free()
	_prize = null


# ---- the rod, the arms, the float, the line --------------------------------------------------------------------
## The eyes, tipped only partly with the look: the rod and the hands are held in this.
func _hold_frame() -> Transform3D:
	var look := player.camera.global_basis.get_euler()
	return Transform3D(Basis.from_euler(Vector3(clampf(look.x * pitch_follow, -0.75, 0.5), look.y, 0.0)),
			player.camera.global_position)


func _tip() -> Vector3:
	return _rod.global_transform * _rod.get_tip()


## Is the rod drawn back behind your shoulder (the wind-up of a throw)?
func _winding_up() -> bool:
	return state == State.CAST and _time < WIND_UP_SECONDS


func _pose(delta: float) -> void:
	var frame := _hold_frame()
	var elevation := deg_to_rad(rod_elevation_degrees)
	var side := 0.0
	var bend := 0.0
	var grip := grip_position
	var speed := 12.0
	var clock := Time.get_ticks_msec() / 1000.0
	var walk := clampf(Vector2(player.velocity.x, player.velocity.z).length() / 4.5, 0.0, 1.0)
	grip += Vector3(sin(clock * 6.0) * 0.012, absf(cos(clock * 6.0)) * 0.015, 0.0) * walk
	grip.y += sin(clock * 1.7) * 0.004
	match state:
		State.CAST:
			if _time < WIND_UP_SECONDS:   # back...
				elevation = deg_to_rad(108.0)
				side = 0.3
				grip += Vector3(0.05, 0.08, 0.09)
				bend = -0.25
				speed = 18.0
			elif _time < WIND_UP_SECONDS + 0.18:   # ...and the whip
				elevation = deg_to_rad(2.0)
				bend = 0.75
				speed = 28.0
			else:
				elevation = deg_to_rad(24.0)
				speed = 7.0
		State.FLOAT, State.GROUND:
			elevation = deg_to_rad(24.0)
			bend = 0.05
		State.BITE:
			elevation = deg_to_rad(20.0)
			bend = 0.7 + sin(clock * 34.0) * 0.22
			grip += Vector3(sin(clock * 47.0), cos(clock * 39.0), 0.0) * 0.006
		State.REEL:
			var pull := sin(PI * clampf(_time / 0.5, 0.0, 1.0))
			var heavy: float = _catch.heavy if _prize != null else 0.0
			elevation = deg_to_rad(rod_elevation_degrees + 46.0 * pull)
			grip += Vector3(0.02, 0.05, 0.06) * pull
			bend = (0.35 + (0.5 + heavy * 0.7 if _prize != null else 0.0)) * pull
			speed = 18.0
	# With the line out the rod points after the float.
	if is_line_out() and not _winding_up():
		var to := _bobber.global_position - frame.origin
		side -= clampf(angle_difference(frame.basis.get_euler().y, atan2(-to.x, -to.z)), -0.6, 0.6) * 0.7
	var blend := 1.0 if delta <= 0.0 else 1.0 - exp(-speed * delta)
	_elevation = lerpf(_elevation, elevation, blend)
	_side = lerpf(_side, side, blend)
	_bend = lerpf(_bend, bend, 1.0 if delta <= 0.0 else 1.0 - exp(-16.0 * delta))
	var low := 1.0 - smoothstep(0.0, 1.0, _raise)   # just taken out: it comes up from below
	grip += Vector3(0.05, -0.4, 0.0) * low
	var tilt := _elevation - low * 0.8
	var along := Vector3(0.0, sin(tilt), -cos(tilt))              # the rod, grip to tip
	var under := Vector3(0.0, -cos(tilt), -sin(tilt))             # the side the reel and the line hang on
	var turn := Basis(Vector3.UP, deg_to_rad(rod_yaw_degrees) - _side)
	var rod_basis := turn * Basis(under, along, under.cross(along))
	_rod.global_transform = frame * Transform3D(rod_basis, grip) * Transform3D(Basis(), -_rod.get_grip())
	_rod.set_bend(_bend)
	_rod.set_reel(_reel_turns)
	_pose_arms(frame, grip, turn * along, turn * under)


## The left hand holds the rod just under the reel, the right one winds (or, throwing, holds the butt).
func _pose_arms(frame: Transform3D, grip: Vector3, along: Vector3, under: Vector3) -> void:
	var to_body := player.body.get_global_transform_interpolated().affine_inverse()
	var across := under.cross(along).normalized()    # towards the crank (your right)
	var winding := _rod.global_transform * _rod.get_crank()
	var crank := frame.affine_inverse() * winding
	var right_wrist := crank + across * 0.05 - along * 0.05 - under * 0.01
	var right_fingers := along * 0.8 - across * 0.45
	if state == State.CAST and _time < WIND_UP_SECONDS + 0.18:
		right_wrist = grip - along * 0.2 + across * 0.075 - under * 0.01
		right_fingers = -across + along * 0.3
	_arms.left_shoulder = to_body * (frame * left_shoulder)
	_arms.right_shoulder = to_body * (frame * right_shoulder)
	_arms.left_wrist = to_body * (frame * (grip - across * 0.06 - along * 0.035 + under * 0.015))
	_arms.right_wrist = to_body * (frame * right_wrist)
	var directions := to_body.basis * frame.basis
	_arms.left_fingers = directions * (across * 0.8 + along * 0.5)
	_arms.left_top = directions * (-across * 0.8 - under * 0.6)
	_arms.right_fingers = directions * right_fingers
	_arms.right_top = directions * (across * 0.8 - under * 0.6)


func _update_bobber(delta: float) -> void:
	var level := Water.level()
	var clock := Time.get_ticks_msec() / 1000.0
	var at := _bobber.global_position
	var tilt := Vector3.ZERO
	var dangling := state == State.READY or _winding_up()
	if dangling:   # swinging from the tip
		var hang := _tip() + Vector3(sin(clock * 2.4) * 0.025, -0.42, 0.0)
		at = at.lerp(hang, 1.0 - exp(-14.0 * delta)) if at.distance_to(hang) < 1.5 else hang
	match state:
		State.CAST:
			if _thrown:
				at = _spot
				tilt = Vector3(_time * 18.0, 0.0, 0.0)
		State.FLOAT:
			var settle := -0.1 * exp(-_time * 4.0) * cos(_time * 15.0)   # it has just plopped in
			var twitch := 0.0
			if _shadow.visible and _wait_left < _approach * 0.3:
				twitch = absf(sin(clock * 19.0)) * 0.02   # something is sniffing at it
			at = Vector3(_spot.x + sin(clock * 0.5) * 0.05, level + 0.015 + sin(clock * 2.2) * 0.012 + settle - twitch,
					_spot.z + cos(clock * 0.37) * 0.05)
			tilt = Vector3(sin(clock * 1.6) * 0.08, 0.0, cos(clock * 1.3) * 0.08)
		State.BITE:
			var under := smoothstep(0.0, 0.09, _time)   # yanked under
			at = Vector3(_spot.x + sin(clock * 13.0) * 0.07, level + 0.015 - under * (0.14 + sin(clock * 21.0) * 0.025),
					_spot.z + cos(clock * 11.0) * 0.07)
			tilt = Vector3(sin(clock * 26.0) * 0.5, 0.0, cos(clock * 19.0) * 0.5)
		State.GROUND:
			at = _spot
			tilt = Vector3(0.0, 0.0, 1.35)
		State.REEL:
			var t := clampf(_time / REEL_SECONDS, 0.0, 1.0)
			at = _reel_from.lerp(_tip() + Vector3.DOWN * 0.42, t) + Vector3.UP * sin(PI * t) * 0.6
	_bobber.global_position = at
	_bobber.rotation = tilt
	# Arcade readability: the float is drawn bigger the further out it is (and smaller while it dangles by your face).
	_bobber.scale = Vector3.ONE * (0.7 if dangling else clampf(at.distance_to(player.camera.global_position) / 4.0, 1.0, 2.8))


func _draw_line() -> void:
	_line.clear_surfaces()
	_line.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for point in _rod.get_line_guides():
		_line.surface_add_vertex(_rod.global_transform * point)
	var tip := _tip()
	var end := _bobber.global_position + _bobber.global_basis.y * 0.07
	if _prize != null:
		end = _prize.global_position
	var sag := 0.0
	match state:
		State.CAST:
			sag = 0.2
		State.FLOAT:
			sag = 0.25
		State.GROUND:
			sag = 0.3
	for i in range(1, 17):
		var t := i / 16.0
		var point := tip.lerp(end, t) + Vector3.DOWN * sin(PI * t) * sag
		if Water.is_water(Vector2(point.x, point.z)):
			point.y = maxf(point.y, minf(Water.level() + 0.012, end.y))
		_line.surface_add_vertex(point)
	_line.surface_end()
