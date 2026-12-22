class_name LessonShow
extends Node3D
## John's lesson, a short scene: he rolls in front of you and does the move he is teaching, slowed down, with the name of
## the move and its key under him. The camera is its own; you get yours back when he has landed.

const BOARD := "res://scenes/props/eagle_skateboard.tscn"
const ROLL_IN := 1.0       ## seconds on the ground before the jump
const AIR := 1.7           ## in the air (slower than life)
const ROLL_OUT := 1.0
const PACE := 4.0          ## m/s along the ground

var _board: Skateboard = null
var _man: HumanModel = null
var _camera: Camera3D = null
var _title: CanvasLayer = null
var _player: Player = null
var _move: StringName = &""
var _time: float = 0.0
var _popped: bool = false
var _landed: bool = false
var _john: Node3D = null


static func play(site: CoolKidsSite, player: Player, move: StringName) -> LessonShow:
	var show := LessonShow.new()
	show._player = player
	show._move = move
	site.add_child(show)
	show.global_position = site.global_position
	return show


func _ready() -> void:
	var site := get_parent() as CoolKidsSite
	_player.exit_vehicle(true)
	_player.frozen = true
	_board = (load(BOARD) as PackedScene).instantiate() as Skateboard
	_board.from_item = true
	_board.transient = true
	_board.pocketable = false
	add_child(_board)
	_board.remove_from_group("vehicles")
	_board.collision_layer = 0
	_board.collision_mask = 0
	_man = HumanModel.new()
	_man.character_id = &"npc:John Eagle"
	add_child(_man)
	_man.top_level = true
	_man.begin_seated()
	_john = site.arena.get_node_or_null("JohnEagle") as Node3D if site.arena != null else null
	if _john != null:
		_john.visible = false
	_camera = Camera3D.new()
	_camera.fov = 48.0
	add_child(_camera)
	_camera.current = true
	_title = CanvasLayer.new()
	var label := Label.new()
	var at := CoolKids.LESSONS.find(_move)
	label.text = "%s   %s" % [SkateHud.KEY_SIGNS[CoolKids.LESSON_ACTIONS[at]], Skateboard.NAMES[_move]]
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.offset_bottom = -90.0
	label.offset_top = -150.0
	label.add_theme_font_size_override("font_size", 40)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", 10)
	_title.add_child(label)
	add_child(_title)
	_step(0.0)


func _process(delta: float) -> void:
	_time += delta
	_step(delta)
	if _time >= ROLL_IN + AIR + ROLL_OUT:
		_finish()


## Where the board is and what it is doing at this moment of the scene.
func _step(delta: float) -> void:
	var u := clampf((_time - ROLL_IN) / AIR, 0.0, 1.0)
	var lying := _move == &"coffin"   # (no jump: he lies down on it as it rolls)
	var in_air := not lying and _time > ROLL_IN and _time < ROLL_IN + AIR
	var height := 1.9 if _move == &"jesus" else 1.35
	# he travels east across the flat in front of the funbox, slower while he hangs in the air
	var along := -8.0 + PACE * minf(_time, ROLL_IN) + u * 4.0 + PACE * maxf(0.0, _time - ROLL_IN - AIR)
	_board.global_transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), global_position + Vector3(along, 0.0 if lying else 4.0 * height * u * (1.0 - u), 3.0))
	_board.state = Skateboard.State.AIR if in_air else Skateboard.State.ROLL
	_board.velocity = Vector3(0.0, (1.0 - 2.0 * u) * 4.0, 0.0) if in_air else Vector3.ZERO
	_board._pitch = clampf((1.0 - 2.0 * u) * 0.2, -0.2, 0.2) if in_air else 0.0
	var crouch := 0.25
	if _time < ROLL_IN:
		crouch = smoothstep(ROLL_IN - 0.5, ROLL_IN, _time)
	elif in_air:
		crouch = 0.0 if _move == &"jesus" else (0.9 if _move == &"melon" else 0.45)
	else:
		crouch = lerpf(0.9, 0.2, clampf((_time - ROLL_IN - AIR) / 0.5, 0.0, 1.0))
	_board._crouch = lerpf(_board._crouch, crouch, 1.0 - exp(-12.0 * delta))
	if lying:
		_board._coffin_blend = smoothstep(0.0, 0.3, u) * (1.0 - smoothstep(0.75, 1.0, u))
		_board._crouch = 0.25
	elif Skateboard.FLIPS.has(_move):
		_board.trick = _move
		_board._trick_at = clampf((u - 0.12) / 0.7, 0.0, 1.0) if in_air else 1.0
	else:
		_board.grab = _move if in_air else &""
		_board._grab_blend = smoothstep(0.08, 0.35, u) * (1.0 - smoothstep(0.75, 0.92, u)) if in_air else 0.0
	_board._apply_visual()
	_man.seat_on(_board.visual.global_transform, _board.get_rider_pose())
	if in_air and not _popped:
		_popped = true
		Cues.at(_board, &"deck_pop")
	if not lying and _time >= ROLL_IN + AIR and not _landed:
		_landed = true
		Cues.at(_board, &"deck_land")
	var focus := _board.global_position + Vector3(0.0, 0.95 - (0.55 if lying else 0.0) * _board._coffin_blend, 0.0)
	_camera.global_position = global_position + Vector3(-2.0 + along * 0.55, 1.5, 9.4)
	_camera.look_at(focus, Vector3.UP)


func _finish() -> void:
	set_process(false)
	if _john != null:
		_john.visible = true
	if is_instance_valid(_player):
		_player.camera.current = true
		_player.frozen = false
	queue_free()
