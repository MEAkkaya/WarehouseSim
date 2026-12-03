class_name Fishing
extends Node3D
## Fishing (a child of the player). Select the fishing rod in the hotbar and stand at the water (or wade in):
##   CHARGE  hold the left button: the power swings up and down, a ring shows where the float will land
##   CAST    let go: the rod whips forward and the float flies
##   WAIT    the float bobs; it may be nibbled (do nothing)
##   BITE    it is pulled under: click in time to hook it
##   FIGHT   the reel dial: the catch swims along the track, you steer the claw (and the rod) after it with A / D and hold
##           the button to reel. Reeling with the claw ON it is safe and charges a YANK (Space); reeling with the claw
##           off it strains the line until it snaps. Now and then it bolts. Slack for too long and it slips off
##   LAND    it flies out of the water into your hotbar
## Landing casts where bubbles rise, perfect casts and a streak of clean catches bring better things (FishingCatches).
## This node draws everything itself (rod, line, float, bubbles) and poses the player's arms (ArmIK); the screen part is
## FishingHud. Movement is held while the line is out; looking around is free.

enum State { OFF, READY, CHARGE, CAST, WAIT, BITE, FIGHT, LAND, RETRIEVE }
enum Pull { CALM, WARNING, PULLING }

const ROD_ID := &"fishing_rod"
const ROD_SCENE := preload("res://scenes/props/fishing_rod_view.tscn")
const BOBBER_SCENE := preload("res://scenes/props/bobber.tscn")
const BUBBLE_RADIUS := 1.7          ## a float landing this close to the bubbles counts
const WARNING_SECONDS := 0.55
const HUD_SCENE := preload("res://scenes/ui/fishing_hud.tscn")
const TAG_SCENE := preload("res://scenes/props/salvage_tag.tscn")

@export_group("Casting")
@export var min_cast: float = 3.5               ## metres with no power
@export var max_cast: float = 15.0              ## ...and with all of it
@export var charge_seconds: float = 0.85        ## empty to full (then back down again)
@export var perfect_from: float = 0.9           ## power at or above this is a perfect cast
@export_group("Biting")
@export var wait_min: float = 2.0
@export var wait_max: float = 6.5
@export var bite_window: float = 1.0            ## seconds to click once the float goes under
@export_group("Reeling")
@export var reel_speed: float = 2.0             ## metres of line per second (light catch)
@export var sweet_from: float = 0.4             ## tension in this band reels faster...
@export var sweet_to: float = 0.8               ## ...and counts towards a clean catch
@export var slack_seconds: float = 3.0          ## this long with a slack line and it slips off
@export var snap_grace: float = 0.55            ## seconds the line holds at full tension before it snaps
@export var spare_line: float = 8.0             ## it may drag out this much more before the line runs out
@export var show_catch_seconds: float = 2.8      ## how long a new catch is held up with its tag
@export_group("The reel dial")
@export var track_degrees: float = 105.0        ## the catch and the claw move between -this and +this (0 = straight away)
@export var claw_degrees: float = 29.0          ## the catch is held when this close to the middle of the claw
@export var claw_speed: float = 210.0           ## degrees per second with A / D
@export var charge_yank_seconds: float = 2.4    ## reeling with the claw on it this long fills the YANK
@export var yank_share: float = 0.2             ## how much of the whole line one yank pulls in
@export var daze_seconds: float = 1.2           ## the catch hangs still this long after a yank
@export_group("Holding (metres from the eyes: x right, y up, -z forward)")
@export var grip_position: Vector3 = Vector3(0.22, -0.31, -0.52)
@export var left_shoulder: Vector3 = Vector3(-0.06, -0.38, -0.2)
@export var right_shoulder: Vector3 = Vector3(0.34, -0.38, -0.2)
@export var rod_elevation_degrees: float = 34.0
@export var rod_yaw_degrees: float = 3.0        ## + = the tip points more to the left
@export var pitch_follow: float = 0.65          ## how much of your looking up and down the rod follows

var state: State = State.OFF
var streak: int = 0                 # clean catches in a row
var player: Player = null
var hud: FishingHud = null

var _rod: FishingRodView = null
var _bobber: Node3D = null
var _line: ImmediateMesh = null
var _ring: MeshInstance3D = null
var _ring_material: StandardMaterial3D = null
var _arms: ArmIK = null
var _time: float = 0.0              # since the state began
var _raise: float = 0.0             # 0..1 the rod coming up after you take it out
var _elevation: float = 0.0
var _side: float = 0.0              # rod swung to the side (rad, + = right)
var _roll: float = 0.0
var _bend: float = 0.0
var _reel_turns: float = 0.0
var _click_wait: float = 0.0
var _mouse_idle: float = 0.0
var _stand: Vector3                 # where you cast from

# casting
var _charge: float = 0.0            # runs on; the power is its ping-pong
var _power: float = 0.0
var _perfect: bool = false
var _from: Vector3
var _target: Vector3
var _flight: float = 0.8
var _hot: bool = false              # the float landed in the bubbles
# waiting
var _wait_left: float = 0.0
var _nibbles: Array[float] = []     # at these values of _wait_left
var _nibble: float = 0.0
# fighting
var _catch: Dictionary = {}
var _bearing: Vector3               # flat, from you towards the float
var _near: float = 1.5              # the float's distance when the line is all in...
var _far: float = 8.0               # ...and when it was hooked
var _line_total: float = 6.0
var _line_left: float = 6.0
var _tension: float = 0.4
var _pull: Pull = Pull.CALM
var _pull_left: float = 1.0
var _pull_side: float = 1.0         # +1: it bolts to the right
var _fish: float = 0.0              # where the catch is on the dial (degrees)
var _claw: float = 0.0              # ...and the claw
var _wander_to: float = 0.0
var _wander_left: float = 0.0
var _bolt_to: float = 0.0           # where it is bolting to
var _yank_charge: float = 0.0       # 0..1
var _daze: float = 0.0
var _drift: float = 0.0
var _slack: float = 0.0
var _strain: float = 0.0            # how long it has been at breaking point
var _highest: float = 0.0
var _sweet_time: float = 0.0
var _fight_time: float = 0.0
# landing
var _prize: Node3D = null
var _prize_from: Vector3
var _clean: bool = false
var _tag: SalvageTag = null
# bubbles
var _bubbles: Node3D = null
var _bubbles_left: float = 0.0
var _bubbles_wait: float = 1.0
var _bubble_ripple: float = 0.0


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
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.38
	torus.outer_radius = 0.5
	torus.rings = 32
	torus.ring_segments = 3
	_ring.mesh = torus
	_ring.scale = Vector3(1.0, 0.1, 1.0)
	_ring_material = StandardMaterial3D.new()
	_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_material.no_depth_test = true
	_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring.material_override = _ring_material
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_arms = ArmIK.new()
	_arms.body = player.body
	_arms.active = false
	player.body.skeleton.add_child(_arms)
	hud = HUD_SCENE.instantiate() as FishingHud
	hud.fishing = self
	player.get_node("HUD/Root").add_child(hud)
	_hide_all()


# ------------------------------------------------------------------------------------------ what the player asks
func is_holding() -> bool:
	return state != State.OFF


## True while the line is out (or a cast is being wound up): no walking.
func locks_movement() -> bool:
	return state > State.READY


func get_power() -> float:
	return _power


func get_tension() -> float:
	return _tension


## 0 = just hooked, 1 = landed (below 0: it has dragged line out).
func get_progress() -> float:
	return 1.0 - _line_left / _line_total


func get_line_left() -> float:
	return _line_left


func get_pull() -> Pull:
	return _pull


func get_pull_side() -> float:
	return _pull_side


## Where the catch is on the dial, in degrees (0 = up, + = right).
func get_fish_angle() -> float:
	return _fish


func get_claw_angle() -> float:
	return _claw


func get_bolt_angle() -> float:
	return _bolt_to


## Is the claw on the catch?
func is_gripping() -> bool:
	return absf(_fish - _claw) <= claw_degrees


func get_yank_charge() -> float:
	return _yank_charge


func is_yank_ready() -> bool:
	return state == State.FIGHT and _yank_charge >= 1.0


func is_dazed() -> bool:
	return _daze > 0.0


## 1 = the bite has just started, 0 = too late.
func get_bite_left() -> float:
	return clampf(1.0 - _time / _bite_seconds(), 0.0, 1.0)


## How far the reel has been wound, in turns (backwards when line runs out).
func get_reel_turns() -> float:
	return _reel_turns


func get_fov_offset() -> float:
	if state != State.FIGHT:
		return 0.0
	return -9.0 if _pull == Pull.PULLING else -5.0


func get_hints() -> PackedStringArray:
	match state:
		State.READY:
			return PackedStringArray(["[Hold left click] Cast - let go to throw", "Bubbles on the water: better luck", "[Q] Drop the rod"])
		State.CHARGE:
			return PackedStringArray(["Let go to cast (gold = perfect)", "[Right click] Cancel"])
		State.CAST, State.WAIT:
			return PackedStringArray(["Wait until the float is pulled under", "[Left click] Reel in"])
		State.BITE:
			return PackedStringArray(["[Left click] Hook it!"])
		State.FIGHT:
			return PackedStringArray(["[Hold left click] Reel", "[A] [D] Keep the claw on the catch", "[Space] Yank when it is charged", "[Right click] Let it go"])
	return PackedStringArray()


## Every input event of the player comes past here first. Returns true if fishing used it.
func handle_input(event: InputEvent) -> bool:
	if state == State.OFF:
		return false
	if event is InputEventMouseMotion:
		_mouse_idle = 0.0
		return false
	if event.is_action_pressed("interact"):
		return _clicked()
	if event.is_action_pressed("jump") and state == State.FIGHT:
		_yank()
		return true
	if event.is_action_pressed("use_item"):    # right button: cancel (and the rod is never thrown)
		if state == State.CHARGE:
			_ready_again()
		elif state == State.CAST or state == State.WAIT or state == State.BITE:
			_reel_in()
		elif state == State.FIGHT:
			_lose()
		return true
	if event.is_action_pressed("drop") and locks_movement():
		_reel_in()
		return true
	var switching: bool = event is InputEventMouseButton and event.pressed \
			and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN)
	switching = switching or (event is InputEventKey and event.pressed and event.physical_keycode >= KEY_1 \
			and event.physical_keycode < KEY_1 + player.inventory.size())
	if switching:
		return false   # (another slot: the rod is put away, see _process)
	return locks_movement() and (event.is_action_pressed("activate") or event.is_action_pressed("attach_bill")
			or event.is_action_pressed("box_take_item") or event.is_action_pressed("box_detach_bill"))


func _clicked() -> bool:
	match state:
		State.READY:
			var focus := player.interactor.focused
			if is_instance_valid(focus) and focus.can_interact(player):
				return false   # (you aim at something to take or buy)
			if _click_wait > 0.0:
				return true
			if not player.inventory.has_room():
				player.hud.deny(true)
				return true
			_enter(State.CHARGE)
			_stand = player.global_position
			_charge = 0.0
			_power = 0.0
		State.WAIT:
			if _nibble > 0.0:
				_sound(&"warn", -12.0)   # too early: it was only nibbling
			_reel_in()
		State.CAST:
			_reel_in()
		State.BITE:
			_hook()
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
	if locks_movement() and not _may_go_on():
		_ready_again()
	_time += delta
	_click_wait = maxf(0.0, _click_wait - delta)
	_mouse_idle += delta
	_raise = move_toward(_raise, 1.0, delta * 3.2)
	player.interactor.enabled = not locks_movement()
	match state:
		State.CHARGE:
			_update_charge(delta)
		State.CAST:
			_update_cast()
		State.WAIT:
			_update_wait(delta)
		State.BITE:
			_update_bite()
		State.FIGHT:
			_update_fight(delta)
		State.LAND:
			_update_land(delta)
		State.RETRIEVE:
			_reel_turns += delta * 3.0
			if _time >= 0.35:
				_ready_again()
	_pose(delta)
	_update_bobber(delta)
	_draw_line()
	_update_bubbles(delta)


func _may_hold() -> bool:
	var entry := player.inventory.get_selected()
	return entry != null and entry.kind == InventoryEntry.Kind.ITEM and entry.item.id == ROD_ID \
			and player.carried == null and player.vehicle == null and player.throw_state == Player.Throw.NONE \
			and player.sleep_blend < 0.05 and player.faint_blend < 0.05 and not player.swimming and not player.busy


func _may_go_on() -> bool:
	return not player.frozen and not player.hud.phone.is_open and player.global_position.distance_to(_stand) < 2.0


func _enter(next: State) -> void:
	state = next
	_time = 0.0


func _take_out() -> void:
	_enter(State.READY)
	_raise = 0.0
	_elevation = deg_to_rad(rod_elevation_degrees)
	_side = 0.0
	_roll = 0.0
	_bend = 0.0
	_rod.visible = true
	_bobber.visible = true
	_arms.active = true
	hud.visible = true
	_pose(0.0)
	_bobber.global_position = _tip() + Vector3.DOWN * 0.45


func _put_away() -> void:
	_drop_prize()
	_enter(State.OFF)
	player.interactor.enabled = true
	_hide_all()


func _hide_all() -> void:
	_rod.visible = false
	_bobber.visible = false
	_ring.visible = false
	_line.clear_surfaces()
	_arms.active = false
	hud.visible = false
	hud.clear()
	_remove_bubbles()


func _ready_again() -> void:
	_drop_prize()
	_ring.visible = false
	_pull = Pull.CALM
	_click_wait = 0.25
	_enter(State.READY)


## The line comes back empty.
func _reel_in() -> void:
	_from = _bobber.global_position
	_pull = Pull.CALM
	_ring.visible = false
	_enter(State.RETRIEVE)
	_sound(&"reel")


func _sound(sound: StringName, volume: float = -8.0, pitch: float = 1.0) -> void:
	FishingSounds.play(self, sound, volume, pitch)


# ---- casting ---------------------------------------------------------------------------------------------------
func _forward() -> Vector3:
	var yaw := player.get_look_yaw()
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func _aim(power: float) -> Vector3:
	var spot := player.global_position + _forward() * lerpf(min_cast, max_cast, power)
	spot.y = Water.level()
	return spot


## "" if the float can be thrown to `spot`, else why not.
func _cast_problem(spot: Vector3) -> String:
	if player.global_position.y < Water.level() - 1.0:
		return "You are in too deep to cast."
	if not Water.is_water(Vector2(spot.x, spot.z), 0.02):
		return "That would land on dry ground. Aim at the water."
	var space := get_world_3d().direct_space_state
	var start := player.camera.global_position
	var arc := _arc_height(start, spot)
	var last := start
	for i in range(1, 9):
		var t := i / 8.0
		var point := start.lerp(spot, t) + Vector3.UP * sin(PI * t) * arc
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(last, point, 1, [player.get_rid()]))
		if not hit.is_empty() and (hit.position as Vector3).distance_to(spot) > 0.6:
			return "Something is in the way."
		last = point
	return ""


func _arc_height(from: Vector3, to: Vector3) -> float:
	return 0.5 + Vector2(to.x - from.x, to.z - from.z).length() * 0.13


func _update_charge(delta: float) -> void:
	_charge += delta / charge_seconds
	_power = pingpong(_charge, 1.0)
	var spot := _aim(_power)
	var good := _cast_problem(spot).is_empty()
	_ring.visible = true
	_ring.global_position = spot + Vector3.UP * 0.04
	var colour := Color(1.0, 0.3, 0.25, 0.75)
	if good:
		colour = Color(1.0, 0.82, 0.2, 0.95) if _in_bubbles(spot) else Color(0.6, 1.0, 0.65, 0.8)
	_ring_material.albedo_color = colour
	if _time > 0.05 and not Input.is_action_pressed("interact"):
		_cast()


func _cast() -> void:
	_ring.visible = false
	var spot := _aim(_power)
	var problem := _cast_problem(spot)
	if not problem.is_empty():
		player.hud.deny()   # (the ring on the ground was red)
		_ready_again()
		return
	_perfect = _power >= perfect_from
	_target = spot
	_stand = player.global_position
	_from = _tip()
	_flight = 0.45 + lerpf(min_cast, max_cast, _power) * 0.04
	_enter(State.CAST)
	_sound(&"cast", -6.0, 1.15 if _perfect else 1.0)
	if _perfect:
		_sound(&"ready", -10.0)


func _update_cast() -> void:
	_reel_turns -= get_process_delta_time() * 3.5 * float(_time < _flight)
	if _time < _flight:
		return
	_bobber.global_position = _target
	Water.splash(self, _target, 0.25)
	_sound(&"plop")
	_hot = _in_bubbles(_target)
	if _hot:   # the water answers: rings spread where it landed among the bubbles
		Water.ripple(self, _target, 0.9, 1.0)
		Water.ripple(self, _target, 1.5, 1.4)
		_sound(&"ready", -16.0, 1.5)
	_begin_wait()


# ---- waiting and biting ----------------------------------------------------------------------------------------
func _begin_wait() -> void:
	_enter(State.WAIT)
	_wait_left = randf_range(wait_min, wait_max) * (0.5 if _hot else 1.0) * (0.75 if _perfect else 1.0) \
			* lerpf(1.0, 0.75, Weather.rain)
	_nibbles.clear()
	var at := _wait_left - randf_range(0.8, 1.8)
	while at > 0.7 and _nibbles.size() < 3:
		if randf() < 0.6:
			_nibbles.append(at)
		at -= randf_range(0.9, 1.7)
	_nibble = 0.0


func _update_wait(delta: float) -> void:
	_wait_left -= delta
	_nibble = maxf(0.0, _nibble - delta)
	if not _nibbles.is_empty() and _wait_left <= _nibbles[0]:
		_nibbles.pop_front()
		_nibble = 0.35
		Water.ripple(self, _bobber.global_position, 0.35, 0.7)
		_sound(&"nibble", -12.0, randf_range(0.9, 1.15))
	if _wait_left <= 0.0:
		_bite()


func _bite() -> void:
	var luck := (1.0 if _hot else 0.0) + (0.35 if _perfect else 0.0) + 0.2 * streak
	_catch = FishingCatches.roll(luck)
	_enter(State.BITE)
	Water.splash(self, _bobber.global_position, 0.45)
	_sound(&"bite", -5.0)


func _update_bite() -> void:
	if _time < _bite_seconds():
		return
	Water.ripple(self, _bobber.global_position, 1.2, 1.2)   # it got away
	_sound(&"lost", -12.0)
	_begin_wait()


func _bite_seconds() -> float:
	return bite_window + (0.2 if _perfect else 0.0)


# ---- the fight -------------------------------------------------------------------------------------------------
func _hook() -> void:
	var offset := _bobber.global_position - player.global_position
	offset.y = 0.0
	_far = maxf(offset.length(), 2.0)
	_bearing = offset.normalized()
	# How close the float can come: the edge of the water on the way to you.
	var near := _far
	while near > 1.2:
		var spot := player.global_position + _bearing * (near - 0.25)
		if not Water.is_water(Vector2(spot.x, spot.z)):
			break
		near -= 0.25
	_near = minf(near + 0.15, _far - 0.5)
	_line_total = clampf(_far - _near, 4.5, 20.0)
	_line_left = _line_total
	_tension = 0.45
	_pull = Pull.CALM
	_pull_left = randf_range(0.9, 1.5)
	_claw = 0.0
	_fish = randf_range(-18.0, 18.0)
	_wander_to = _fish
	_wander_left = 0.4
	_bolt_to = _fish
	_yank_charge = 0.0
	_daze = 0.0
	_drift = 0.0
	_slack = 0.0
	_strain = 0.0
	_highest = 0.0
	_sweet_time = 0.0
	_fight_time = 0.0
	_enter(State.FIGHT)
	Water.splash(self, _bobber.global_position, 0.7)
	_sound(&"surge", -8.0, 1.2)
	player.add_shake(0.3, 0.3)


func _update_fight(delta: float) -> void:
	var heavy: float = _catch.heavy
	var reeling := Input.is_action_pressed("interact")
	_fight_time += delta
	_claw = clampf(_claw + Input.get_axis("move_left", "move_right") * claw_speed * delta, -track_degrees, track_degrees)
	_move_catch(delta, heavy)
	var dazed := is_dazed()
	var pulling := _pull == Pull.PULLING
	var held := is_gripping()
	# The tension drifts towards what you are doing.
	var wanted := 0.0
	var rate := 1.0
	if reeling:
		if dazed:
			wanted = 0.55
			rate = 1.2
		elif held:
			wanted = 0.78 if pulling else 0.6 + 0.16 * heavy
			rate = 0.6 if pulling else 0.8
		else:
			wanted = 1.3 if pulling else 1.1
			rate = 0.6 + 0.25 * heavy if pulling else 0.32 + 0.14 * heavy
	elif pulling:
		wanted = 0.4 if held else 0.62
	if wanted < _tension:
		rate = 1.2
	_tension = clampf(move_toward(_tension, wanted, rate * delta), 0.0, 1.0)
	_highest = maxf(_highest, _tension)
	var sweet := _tension >= sweet_from and _tension <= sweet_to
	if sweet:
		_sweet_time += delta
	if reeling:
		var speed := reel_speed * (1.0 - 0.4 * heavy) * (1.3 if sweet else 0.85)
		if pulling:
			speed *= 0.45 if held else 0.0
		elif not held and not dazed:
			speed *= 0.1
		_line_left -= speed * delta
		var before := floorf(_reel_turns * 5.0)
		_reel_turns += delta * (2.4 if speed > 0.0 else 0.4)
		if floorf(_reel_turns * 5.0) != before:
			_sound(&"reel", -14.0, 0.8 + _tension * 0.7)
		# Reeling with the claw on it winds up the yank.
		var was_ready := _yank_charge >= 1.0
		if held and not dazed:
			_yank_charge = minf(1.0, _yank_charge + delta * (1.5 if pulling else 1.0) / charge_yank_seconds)
			if _yank_charge >= 1.0 and not was_ready:
				_sound(&"ready", -9.0)
		elif not held and not was_ready:
			_yank_charge = maxf(0.0, _yank_charge - delta * 0.2)
	if pulling and not held:
		_line_left += (0.7 + heavy) * delta
		_reel_turns -= delta * 1.2
	_slack = _slack + delta if _tension < 0.08 and not reeling else maxf(0.0, _slack - delta * 0.5)
	_drift = move_toward(_drift, sin(deg_to_rad(_fish)), delta * 3.0)
	# The view turns gently after the line while the mouse rests.
	if _mouse_idle > 0.8:
		player.nudge_look_yaw(atan2(-_bearing.x, -_bearing.z), 1.0 - exp(-1.5 * delta))
	_strain = _strain + delta if _tension >= 0.995 else maxf(0.0, _strain - delta * 2.0)
	if _strain >= snap_grace:
		_sound(&"snap", -4.0)
		player.add_shake(0.6, 0.35)
		_lose()   # snapped
	elif _slack >= slack_seconds:
		_sound(&"plop", -8.0, 0.7)
		_lose()   # slack: it slipped off
	elif _line_left > _line_total + spare_line:
		_sound(&"snap", -4.0)
		_lose()   # it took all the line
	elif _line_left <= 0.0:
		_land()


## The catch on the dial: it wanders, now and then shows where it is about to go, and bolts there.
func _move_catch(delta: float, heavy: float) -> void:
	if _daze > 0.0:
		_daze -= delta
		return
	_pull_left -= delta
	if _pull_left <= 0.0:
		match _pull:
			Pull.CALM:
				_pull = Pull.WARNING
				_pull_left = WARNING_SECONDS
				var way := 1.0 if randf() < 0.5 else -1.0
				var jump := randf_range(55.0, 115.0)
				if absf(_fish + way * jump) > track_degrees:
					way = -way
				_bolt_to = clampf(_fish + way * jump, -track_degrees, track_degrees)
				_pull_side = way
				_sound(&"warn", -10.0)
			Pull.WARNING:
				_pull = Pull.PULLING
				_pull_left = randf_range(0.8, 1.4) + heavy * 0.4
				_sound(&"surge", -7.0)
				Water.splash(self, _bobber.global_position, 0.6)
				player.add_shake(0.25 + heavy * 0.3, 0.4)
			Pull.PULLING:
				_pull = Pull.CALM
				_pull_left = randf_range(1.0, 2.2) - heavy * 0.4
				_wander_to = _fish
				_wander_left = 0.3
	match _pull:
		Pull.CALM:
			_wander_left -= delta
			if _wander_left <= 0.0:
				_wander_left = randf_range(0.5, 1.3)
				_wander_to = clampf(_fish + randf_range(-50.0, 50.0), -track_degrees, track_degrees)
			_fish = move_toward(_fish, _wander_to, lerpf(28.0, 55.0, heavy) * delta)
		Pull.PULLING:
			_fish = move_toward(_fish, _bolt_to, lerpf(120.0, 165.0, heavy) * delta)


## Space with a full charge: a big heave that takes in a chunk of line and leaves the catch dazed.
func _yank() -> void:
	if not is_yank_ready():
		return
	_yank_charge = 0.0
	_line_left -= maxf(0.8, _line_total * yank_share)
	_tension = minf(_tension, 0.55)
	_strain = 0.0
	_daze = daze_seconds
	_pull = Pull.CALM
	_pull_left = randf_range(0.7, 1.3)
	_wander_to = _fish
	_wander_left = 0.2
	_reel_turns += 1.5
	_bend = 1.6
	hud.yanked()
	Water.splash(self, _bobber.global_position, 0.9)
	_sound(&"yank", -4.0)
	player.add_shake(0.5, 0.3)
	if _line_left <= 0.0:
		_land()


func _lose() -> void:
	streak = 0
	_sound(&"lost", -10.0)
	Water.splash(self, _bobber.global_position, 0.35)
	_reel_in()


# ---- landing ---------------------------------------------------------------------------------------------------
func _land() -> void:
	var item := ItemCatalog.find(_catch.id)
	_pull = Pull.CALM
	_clean = _highest < 0.93 and _sweet_time > _fight_time * 0.45
	streak = mini(streak + 1, 5) if _clean else 0
	_enter(State.LAND)
	_prize_from = _bobber.global_position
	var visual := item.create_visual()
	var bounds := item.measure_visual(visual)
	var longest := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	var shown := clampf(0.26 / maxf(longest, 0.01), 0.3, 3.0)   # big things shrink, a watch is blown up
	visual.scale = Vector3.ONE * shown
	visual.position = -bounds.get_center() * shown
	_prize = Node3D.new()
	_prize.add_child(visual)
	add_child(_prize)
	_prize.global_position = _prize_from
	Water.splash(self, _prize_from, 0.8)
	_sound(&"catch", -6.0)


func _update_land(delta: float) -> void:
	if _prize == null:
		_ready_again()
		return
	var view := player.camera.global_transform
	var show_at := view * Vector3(0.14, -0.02, -0.8)
	var t := clampf(_time / 0.75, 0.0, 1.0)
	var arc := Vector3.UP * sin(PI * t) * 1.3
	_prize.global_position = _prize_from.lerp(show_at, smoothstep(0.0, 1.0, t)) + arc
	_prize.rotate_y(delta * (9.0 - 6.5 * t))
	_prize.rotation.x = sin(_time * 3.0) * 0.25
	if _time >= 0.75:
		if _tag == null:   # its tag drops into view under it
			_tag = TAG_SCENE.instantiate() as SalvageTag
			add_child(_tag)
			_tag.fill(ItemCatalog.find(_catch.id), streak)
			if _clean:
				Cues.play(self, &"good", -10.0)
		_tag.hang(view * Vector3(0.05, -0.22, -0.76), view.basis, delta)
	if _time >= show_catch_seconds:
		_give()


func _give() -> void:
	var item := ItemCatalog.find(_catch.id)
	if player.inventory.has_room():
		player.inventory.add(InventoryEntry.make_item(item, null))
	else:
		WorldItem.spawn_loose(item, player.get_parent(), player.global_position + _forward() * 0.8 + Vector3.UP)
	Stats.add(&"trash_fished")
	_drop_prize()
	_ready_again()


func _drop_prize() -> void:
	if _prize != null:
		_prize.queue_free()
		_prize = null
	if _tag != null:
		_tag.queue_free()
		_tag = null


# ---- the rod, the arms, the float, the line --------------------------------------------------------------------
## The eyes, tipped only partly with the look: the rod and the hands are held in this.
func _hold_frame() -> Transform3D:
	var look := player.camera.global_basis.get_euler()
	return Transform3D(Basis.from_euler(Vector3(clampf(look.x * pitch_follow, -0.75, 0.5), look.y, 0.0)),
			player.camera.global_position)


func _tip() -> Vector3:
	return _rod.global_transform * _rod.get_tip()


func _pose(delta: float) -> void:
	var frame := _hold_frame()
	var elevation := deg_to_rad(rod_elevation_degrees)
	var side := 0.0
	var roll := 0.0
	var bend := 0.0
	var grip := grip_position
	var speed := 12.0
	var clock := Time.get_ticks_msec() / 1000.0
	var walk := clampf(Vector2(player.velocity.x, player.velocity.z).length() / 4.5, 0.0, 1.0)
	grip += Vector3(sin(clock * 6.0) * 0.012, absf(cos(clock * 6.0)) * 0.015, 0.0) * walk
	grip.y += sin(clock * 1.7) * 0.004
	match state:
		State.CHARGE:
			elevation = deg_to_rad(lerpf(rod_elevation_degrees, 96.0, _power))
			side = 0.4 * _power
			grip += Vector3(0.05, 0.07, 0.08) * _power
			bend = -0.15 * _power
			if _power >= perfect_from:
				grip += Vector3(sin(clock * 70.0), cos(clock * 83.0), 0.0) * 0.004
		State.CAST:
			if _time < 0.16:   # the whip
				elevation = deg_to_rad(4.0)
				bend = 0.7
				speed = 28.0
			else:
				elevation = deg_to_rad(24.0)
				speed = 7.0
		State.WAIT:
			elevation = deg_to_rad(24.0)
			bend = 0.05 + (0.18 if _nibble > 0.0 else 0.0)
		State.BITE:
			elevation = deg_to_rad(23.0)
			bend = 0.45 + sin(clock * 34.0) * 0.2
		State.FIGHT:
			elevation = deg_to_rad(40.0 + 16.0 * _tension)
			var lean := sin(deg_to_rad(_claw))      # the rod follows the claw
			roll = lean * 0.45
			side = lean * 0.22
			bend = 0.15 + _tension * 1.15
			if _pull == Pull.PULLING:
				bend += sin(clock * 31.0) * 0.1
				grip += Vector3(sin(clock * 47.0), cos(clock * 39.0), 0.0) * 0.006
			if _tension > sweet_to:
				grip += Vector3(sin(clock * 61.0), cos(clock * 73.0), 0.0) * 0.012 * (_tension - sweet_to) / (1.0 - sweet_to)
		State.LAND:
			elevation = deg_to_rad(66.0)
			bend = 0.5 * maxf(0.0, 1.0 - _time * 2.0)
	# With the line out the rod points after the float.
	if state >= State.CAST:
		var to := _bobber.global_position - frame.origin
		side -= clampf(angle_difference(frame.basis.get_euler().y, atan2(-to.x, -to.z)), -0.6, 0.6) * 0.7
	var blend := 1.0 if delta <= 0.0 else 1.0 - exp(-speed * delta)
	_elevation = lerpf(_elevation, elevation, blend)
	_side = lerpf(_side, side, blend)
	_roll = lerpf(_roll, roll, blend)
	_bend = lerpf(_bend, bend, 1.0 if delta <= 0.0 else 1.0 - exp(-16.0 * delta))
	var low := 1.0 - smoothstep(0.0, 1.0, _raise)   # just taken out: it comes up from below
	grip += Vector3(0.05, -0.4, 0.0) * low
	var tilt := _elevation - low * 0.8
	var along := Vector3(0.0, sin(tilt), -cos(tilt))              # the rod, grip to tip
	var under := Vector3(0.0, -cos(tilt), -sin(tilt))             # the side the reel and the line hang on
	var turn := Basis(Vector3.UP, deg_to_rad(rod_yaw_degrees) - _side) * Basis(Vector3.FORWARD, _roll)
	var rod_basis := turn * Basis(under, along, under.cross(along))
	_rod.global_transform = frame * Transform3D(rod_basis, grip) * Transform3D(Basis(), -_rod.get_grip())
	_rod.set_bend(_bend)
	_rod.set_reel(_reel_turns)
	_pose_arms(frame, grip, turn * along, turn * under)


## The left hand holds the rod just under the reel, the right one winds (or, winding up a cast, holds the butt).
func _pose_arms(frame: Transform3D, grip: Vector3, along: Vector3, under: Vector3) -> void:
	var to_body := player.body.get_global_transform_interpolated().affine_inverse()
	var across := under.cross(along).normalized()    # towards the crank (your right)
	var winding := _rod.global_transform * _rod.get_crank()
	var crank := frame.affine_inverse() * winding
	var right_wrist := crank + across * 0.05 - along * 0.05 - under * 0.01
	var right_fingers := along * 0.8 - across * 0.45
	if state == State.CHARGE or (state == State.CAST and _time < 0.16):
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
	_bobber.visible = state != State.LAND
	var at := _bobber.global_position
	var tilt := Vector3.ZERO
	match state:
		State.READY, State.CHARGE:   # dangling from the tip
			var hang := _tip() + Vector3(sin(clock * 2.4) * 0.025, -0.42, 0.0)
			at = at.lerp(hang, 1.0 - exp(-14.0 * delta)) if at.distance_to(hang) < 1.5 else hang
		State.CAST:
			var t := clampf(_time / _flight, 0.0, 1.0)
			at = _from.lerp(_target, t) + Vector3.UP * sin(PI * t) * _arc_height(_from, _target)
			tilt = Vector3(t * 14.0, 0.0, 0.0)
		State.WAIT:
			var dip := 0.055 if _nibble > 0.0 and fmod(_nibble, 0.18) > 0.07 else 0.0
			at = Vector3(_target.x + sin(clock * 0.5) * 0.06, level + 0.015 + sin(clock * 2.2) * 0.012 - dip, _target.z + cos(clock * 0.37) * 0.06)
			tilt = Vector3(sin(clock * 1.6) * 0.08, 0.0, cos(clock * 1.3) * 0.08)
		State.BITE:
			at = Vector3(at.x + sin(clock * 40.0) * delta * 0.5, level - 0.075 + sin(clock * 23.0) * 0.02, at.z + cos(clock * 33.0) * delta * 0.5)
			tilt = Vector3(sin(clock * 26.0) * 0.5, 0.0, cos(clock * 19.0) * 0.5)
			if fmod(_time, 0.28) < delta:
				Water.ripple(self, at, 0.55, 0.7)
		State.FIGHT:
			var out := lerpf(_near, _far, _line_left / _line_total)
			var across := _bearing.cross(Vector3.UP).normalized()    # to your right
			var base := player.global_position + _bearing * maxf(out, 1.0)
			var swung := base + across * (_drift * 2.0 + sin(clock * 7.0) * 0.12)
			if not Water.is_water(Vector2(swung.x, swung.z)):
				swung = base
			var wanted := Vector3(swung.x, level - (0.07 if _pull == Pull.PULLING else 0.015) + sin(clock * 15.0) * 0.02, swung.z)
			at = at.lerp(wanted, 1.0 - exp(-9.0 * delta))
			tilt = Vector3(sin(clock * 11.0) * 0.35, 0.0, -_drift * 0.8)
			if _pull != Pull.CALM and fmod(_time, 0.16) < delta:
				Water.ripple(self, at, 0.5, 0.6)
				if _pull == Pull.PULLING:
					Water.splash(self, at, 0.2)
		State.RETRIEVE:
			var t := clampf(_time / 0.35, 0.0, 1.0)
			at = _from.lerp(_tip() + Vector3.DOWN * 0.42, t) + Vector3.UP * sin(PI * t) * 0.6
	_bobber.global_position = at
	_bobber.rotation = tilt
	# Arcade readability: the float is drawn bigger the further out it is (and smaller while it dangles by your face).
	var dangling := state == State.READY or state == State.CHARGE
	_bobber.scale = Vector3.ONE * (0.7 if dangling else clampf(at.distance_to(player.camera.global_position) / 4.0, 1.0, 2.6))


func _draw_line() -> void:
	_line.clear_surfaces()
	_line.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for point in _rod.get_line_guides():
		_line.surface_add_vertex(_rod.global_transform * point)
	var tip := _tip()
	var end := _bobber.global_position + _bobber.global_basis.y * 0.07
	if state == State.LAND and _prize != null:
		end = _prize.global_position
	var sag := 0.0
	match state:
		State.WAIT:
			sag = 0.22
		State.BITE:
			sag = 0.15
		State.FIGHT:
			sag = 0.55 * maxf(0.0, 1.0 - _tension * 1.8)
		State.CAST:
			sag = 0.2
	for i in range(1, 17):
		var t := i / 16.0
		var point := tip.lerp(end, t) + Vector3.DOWN * sin(PI * t) * sag
		if Water.is_water(Vector2(point.x, point.z)):
			point.y = maxf(point.y, minf(Water.level() + 0.012, end.y))
		_line.surface_add_vertex(point)
	_line.surface_end()


# ---- bubbles ---------------------------------------------------------------------------------------------------
func _in_bubbles(spot: Vector3) -> bool:
	return _bubbles != null and Vector2(spot.x - _bubbles.global_position.x, spot.z - _bubbles.global_position.z).length() < BUBBLE_RADIUS


func _update_bubbles(delta: float) -> void:
	if _bubbles != null:
		_bubbles_left -= delta
		_bubble_ripple -= delta
		if _bubble_ripple <= 0.0:
			_bubble_ripple = randf_range(0.35, 0.8)
			Water.ripple(self, _bubbles.global_position + Vector3(randf_range(-0.6, 0.6), 0.0, randf_range(-0.6, 0.6)), randf_range(0.2, 0.45), 0.9)
		var far := _bubbles.global_position.distance_to(player.global_position) > max_cast + 5.0
		if (_bubbles_left <= 0.0 or far) and (state == State.READY or state == State.CHARGE):
			_remove_bubbles()
		return
	_bubbles_wait -= delta
	if _bubbles_wait > 0.0 or state != State.READY:
		return
	_bubbles_wait = 1.0
	for attempt in 8:
		var yaw := player.get_look_yaw() + randf_range(-0.9, 0.9)
		var spot := player.global_position + Vector3(-sin(yaw), 0.0, -cos(yaw)) * randf_range(min_cast + 1.5, max_cast - 2.0)
		if Water.is_water(Vector2(spot.x, spot.z), 0.06):
			place_bubbles(spot)
			return


## A patch of rising bubbles at (x, z) of `spot`.
func place_bubbles(spot: Vector3) -> void:
	_remove_bubbles()
	var bubbles := CPUParticles3D.new()
	bubbles.amount = 22
	bubbles.lifetime = 0.9
	bubbles.local_coords = false
	bubbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	bubbles.emission_box_extents = Vector3(0.55, 0.01, 0.55)
	bubbles.direction = Vector3.UP
	bubbles.spread = 5.0
	bubbles.initial_velocity_min = 0.05
	bubbles.initial_velocity_max = 0.22
	bubbles.gravity = Vector3.ZERO
	bubbles.scale_amount_min = 0.4
	bubbles.scale_amount_max = 1.2
	var ball := SphereMesh.new()
	ball.radius = 0.035
	ball.height = 0.07
	ball.radial_segments = 8
	ball.rings = 4
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color(0.95, 1.0, 1.0)
	ball.material = white
	bubbles.mesh = ball
	add_child(bubbles)
	bubbles.global_position = Vector3(spot.x, Water.level() + 0.01, spot.z)
	_bubbles = bubbles
	_bubbles_left = randf_range(20.0, 35.0)


func _remove_bubbles() -> void:
	if _bubbles != null:
		_bubbles.queue_free()
		_bubbles = null
	_bubbles_wait = randf_range(1.0, 4.0)
