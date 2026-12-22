class_name CourseEditor
extends CanvasLayer
## DEVELOPMENT ONLY (delete with scripts/dev/ before publishing). Builds the BMX run: fly round the town and place the
## ramps, boards, blocks and gates of the course; every change is written to data/courses/bmx_course.json at once.
## Opened from the phone's DEV app. Works on any day (it builds the course by itself when the event is not on).
##
##   W A S D, Space / Ctrl    fly (Shift = fast), mouse to look
##   1 ramp   2 thin board   3 block   4 gate
##   Left click               place (a ramp or board takes two clicks: where it starts, where it ends)
##   Right click              take away what you aim at (or forget the first click)
##   Z / X                    narrower / wider (block: smaller / bigger),   C / V: lower / taller block,   T: turn block
##   G                        lift the next point by half a metre,   B: lower it
##   Enter                    leave the editor

const KINDS: Array[String] = ["ramp", "thin board", "block", "gate"]
const REACH := 90.0

var course: BmxCourse = null
var _own_course: bool = false
var _player: Player = null
var _camera: Camera3D = null
var _info: Label = null
var _marker: MeshInstance3D = null
var _rings: Array[Node3D] = []
var _yaw: float = 0.0
var _pitch: float = 0.0
var _kind: int = 0
var _start: Variant = null        ## the first end of a ramp / board
var _width: Array[float] = [2.2, 0.6]
var _block := Vector3(3.0, 1.0, 3.0)
var _turn: float = 0.0
var _lift: float = 0.0


static func open(player: Player) -> CourseEditor:
	var editor := CourseEditor.new()
	editor._player = player
	player.get_tree().current_scene.add_child(editor)
	return editor


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	var site := get_tree().get_first_node_in_group("cool_kids") as CoolKidsSite
	course = site.course if site != null else null
	if course == null:
		_own_course = true
		course = BmxCourse.new()
		get_tree().current_scene.add_child(course)
		course.load_file()
	_player.exit_vehicle(true)
	_player.frozen = true
	_player.hud.phone.close()
	_player.hud.phone.locked = true
	_player.hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_camera = Camera3D.new()
	_camera.fov = 75.0
	add_child(_camera)
	var from := _player.camera.global_transform
	_camera.global_transform = from
	_yaw = from.basis.get_euler().y
	_pitch = from.basis.get_euler().x
	_camera.current = true
	_info = Label.new()
	_info.position = Vector2(16, 12)
	_info.add_theme_font_size_override("font_size", 17)
	_info.add_theme_color_override("font_outline_color", Color.BLACK)
	_info.add_theme_constant_override("outline_size", 6)
	add_child(_info)
	var cross := Label.new()
	cross.text = "+"
	cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	add_child(cross)
	_marker = MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.15
	ball.height = 0.3
	_marker.mesh = ball
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1.0, 0.3, 0.9)
	material.no_depth_test = true
	_marker.material_override = material
	add_child(_marker)
	_show_gates()


func _show_gates() -> void:
	for ring in _rings:
		ring.queue_free()
	_rings.clear()
	for point in course.checkpoints:
		var ring := (load(BmxRace.GATE) as PackedScene).instantiate() as Node3D
		add_child(ring)
		ring.global_position = point
		_rings.append(ring)


func _process(delta: float) -> void:
	var move := Vector3.ZERO
	var keys := {KEY_W: Vector3.FORWARD, KEY_S: Vector3.BACK, KEY_A: Vector3.LEFT, KEY_D: Vector3.RIGHT}
	for key: Key in keys:
		if Input.is_physical_key_pressed(key):
			move += keys[key]
	_camera.global_basis = Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
	var step := _camera.global_basis * move
	step.y += float(Input.is_physical_key_pressed(KEY_SPACE)) - float(Input.is_physical_key_pressed(KEY_CTRL))
	_camera.global_position += step * delta * (32.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 10.0)
	var hit := _aim()
	_marker.visible = not hit.is_empty()
	if not hit.is_empty():
		_marker.global_position = hit.position + Vector3.UP * _lift
	var size := "width %.1f" % _width[_kind] if _kind < 2 else ("size %.1f x %.1f x %.1f, turned %d" % [_block.x, _block.y, _block.z, int(_turn)] if _kind == 2 else "")
	_info.text = "BMX COURSE EDITOR   [1] ramp  [2] thin board  [3] block  [4] gate\nNow: %s  %s   lift %.1f %s\nGates %d, pieces %d\nLMB place   RMB remove   Z/X width   C/V height   T turn   G/B lift   Enter leave" % [
			KINDS[_kind], size, _lift, "(now click the end)" if _start != null else "", course.checkpoints.size(), course.pieces.size()]


func _aim() -> Dictionary:
	var from := _camera.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from - _camera.global_basis.z * REACH, 1)
	return _camera.get_world_3d().direct_space_state.intersect_ray(query)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_yaw -= event.relative.x * 0.003
		_pitch = clampf(_pitch - event.relative.y * 0.003, -1.5, 1.5)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			place()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			remove()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1, KEY_2, KEY_3, KEY_4:
				_kind = event.physical_keycode - KEY_1
				_start = null
			KEY_Z: _resize(-0.2, 0.0)
			KEY_X: _resize(0.2, 0.0)
			KEY_C: _resize(0.0, -0.25)
			KEY_V: _resize(0.0, 0.25)
			KEY_T: _turn = fmod(_turn + 15.0, 360.0)
			KEY_G: _lift += 0.5
			KEY_B: _lift -= 0.5
			KEY_ENTER, KEY_KP_ENTER: close()
	else:
		return
	get_viewport().set_input_as_handled()


func _resize(across: float, tall: float) -> void:
	if _kind < 2:
		_width[_kind] = clampf(_width[_kind] + across, 0.3, 6.0)
	elif _kind == 2:
		_block.x = clampf(_block.x + across * 2.0, 0.6, 12.0)
		_block.z = clampf(_block.z + across * 2.0, 0.6, 12.0)
		_block.y = clampf(_block.y + tall, 0.25, 12.0)


func place() -> void:
	var hit := _aim()
	if hit.is_empty():
		return
	var point: Vector3 = hit.position + Vector3.UP * _lift
	if _kind == 3:
		course.checkpoints.append(point + Vector3.UP * 0.9)
		_show_gates()
	elif _kind == 2:
		course.add_piece({"kind": "block", "at": BmxCourse.to_list(point + Vector3.UP * _block.y), "size": BmxCourse.to_list(_block), "yaw": _turn})
	elif _start == null:
		_start = point + Vector3.UP * 0.03
		return
	else:
		course.add_piece({"kind": "board", "a": BmxCourse.to_list(_start), "b": BmxCourse.to_list(point + Vector3.UP * 0.03), "width": snappedf(_width[_kind], 0.1)})
		_start = null
	course.save_file()


func remove() -> void:
	if _start != null:
		_start = null
		return
	# a gate near the line of sight first (rings have no solid body), else the piece looked at
	var from := _camera.global_position
	var forward := -_camera.global_basis.z
	for i in course.checkpoints.size():
		var to: Vector3 = course.checkpoints[i] - from
		if to.length() < REACH and forward.angle_to(to) < atan2(1.3, to.length()):
			course.checkpoints.remove_at(i)
			_show_gates()
			course.save_file()
			return
	var hit := _aim()
	if not hit.is_empty() and course.remove_body(hit.collider):
		course.save_file()


func close() -> void:
	if _own_course:
		course.queue_free()
	_player.camera.current = true
	_player.hud.visible = true
	_player.hud.phone.locked = false
	_player.frozen = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	queue_free()
