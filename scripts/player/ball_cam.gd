class_name BallCam
extends Node
## The golf drone: with it in your hotbar, the view leaves your eyes when you hit a ball and follows it until it lies still,
## or until you press a button (click, E, Space, Esc). Meanwhile you stand where you are.

const BACK := 1.7                ## metres behind the ball...
const HEIGHT := 0.75             ## ...and above it
const LAUNCH_SECONDS := 0.7      ## it pulls away from your eyes over about this long
const REST_SPEED := 0.35         ## m/s: slower than this the ball counts as still...
const REST_SECONDS := 0.6        ## ...and after this long it has stopped
const LINGER_SECONDS := 0.9      ## a last look before coming back
const LONGEST := 25.0
const CANCEL: Array[StringName] = [&"interact", &"use_item", &"activate", &"jump", &"drop", &"ui_cancel"]

var player: Player = null
var ball: WorldItem = null
var heading: Vector3 = Vector3.FORWARD    ## the way the ball was sent

var _camera: Camera3D = null
var _offset: Vector3 = Vector3.ZERO
var _time: float = 0.0
var _still: float = 0.0
var _health: float = 0.0
var _was_frozen: bool = false
var _done: bool = false


func _ready() -> void:
	var eyes := player.camera
	_camera = Camera3D.new()
	_camera.top_level = true
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.fov = eyes.fov
	_camera.near = eyes.near
	_camera.far = eyes.far
	_camera.attributes = eyes.attributes
	add_child(_camera)
	_camera.global_transform = eyes.get_global_transform_interpolated()
	_offset = _camera.global_position - ball.global_position
	_camera.make_current()
	_health = GameState.health
	_was_frozen = player.frozen
	player.frozen = true
	player.interactor.enabled = false
	_show_crosshair(false)


func _process(delta: float) -> void:
	if _done:
		return
	# (somebody hits you, the phone comes out, the ball is picked up or gone: back to yourself)
	if not is_instance_valid(ball) or player.hud.phone.is_open or player.throw_state != Player.Throw.NONE \
			or GameState.health < _health - 0.5:
		stop()
		return
	_time += delta
	var at := ball.get_global_transform_interpolated().origin
	var velocity := ball.linear_velocity
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() > 2.0:
		heading = heading.lerp(flat.normalized(), 1.0 - exp(-3.0 * delta)).normalized()
	var wanted := -heading * BACK + Vector3.UP * HEIGHT
	_offset = _offset.lerp(wanted, 1.0 - exp(-(3.5 if _time < LAUNCH_SECONDS else 7.0) * delta))
	var from := at + Vector3.UP * 0.3
	var spot := at + _offset
	var query := PhysicsRayQueryParameters3D.create(from, spot, 1, [player.get_rid(), ball.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():   # (not through walls and hillsides)
		spot = hit.position + (from - (hit.position as Vector3)).normalized() * 0.25
	_camera.global_position = spot
	var aim := at + Vector3.UP * 0.15
	if spot.distance_to(aim) > 0.1:
		_camera.look_at(aim)
	_still = _still + delta if velocity.length() < REST_SPEED or ball.sleeping else 0.0
	if _still > REST_SECONDS + LINGER_SECONDS or _time > LONGEST or at.y < -30.0:
		stop()


## Every press is the drone's while it flies: the cancel buttons bring you back, the rest do nothing. No looking round.
func _input(event: InputEvent) -> void:
	if _done:
		return
	if event is InputEventMouseMotion:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadMotion or not event.is_pressed() or event.is_echo():
		return
	for action in CANCEL:
		if event.is_action_pressed(action):
			stop()
			break
	get_viewport().set_input_as_handled()


func stop() -> void:
	if _done:
		return
	_done = true
	player.camera.make_current()
	player.frozen = _was_frozen
	player.interactor.enabled = not player.third_person and player.vehicle == null
	player.ball_cam = null
	_show_crosshair(true)
	queue_free()


func _show_crosshair(shown: bool) -> void:
	var crosshair := player.hud.get_node_or_null("Root/Crosshair") as CanvasItem
	if crosshair != null:
		crosshair.visible = shown
