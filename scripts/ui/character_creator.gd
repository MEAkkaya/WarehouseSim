class_name CharacterCreator
extends Control
## The character creator: a turning 3D preview of the person on the left (the real layered material, so what you see is what
## you get), one row per layer on the right (texture < > and tint colours). Used full screen at the start of a new game
## (main_menu.gd) and as an overlay inside the running world (the mirror: `open_overlay`).
##
## Usage: `setup(look, can_cancel)`, then listen to `finished(look)` (Done) and `cancelled`. The creator never changes the
## look you hand in (it works on a copy).

## Done was pressed: the look that was made.
signal finished(look: CharacterLook)
## Cancel was pressed (or Esc): nothing was changed.
signal cancelled

const SCENE_PATH := "res://scenes/ui/character_creator.tscn"
## The rows, top to bottom: layer, title.
const ROWS: Array = [
	[&"skin", "Skin"], [&"face", "Face"], [&"hair", "Hair"], [&"shirt", "Shirt"], [&"pants", "Pants"], [&"shoes", "Shoes"]]
## Preview camera: the vertical field of view and the two framings (full body, head close-up).
const CAMERA_FOV := 30.0
const BODY_FOCUS := Vector3(0.0, 0.85, 0.0)
const BODY_DISTANCE := 4.2
const HEAD_FOCUS := Vector3(0.0, 1.68, 0.0)
const HEAD_DISTANCE := 1.2
## How fast the person turns by itself (rad/s), and how much a mouse drag turns it (rad per pixel).
const AUTO_TURN := 0.4
const DRAG_TURN := 0.012
const BACKDROP := Color(0.06, 0.07, 0.09)

var _look: CharacterLook = CharacterLook.new()
var _initial: CharacterLook = null
var _can_cancel: bool = true
var _built: bool = false

# The preview.
var _viewport: SubViewport = null
var _pivot: Node3D = null
var _model: HumanModel = null
var _camera: Camera3D = null
var _zoom: float = 0.0          # shown framing: 0 = full body, 1 = head
var _zoom_target: float = 0.0
var _dragging: bool = false

# The rows (layer -> the controls that show it).
var _name_labels: Dictionary = {}
var _prev_buttons: Dictionary = {}
var _next_buttons: Dictionary = {}
var _colour_rows: Dictionary = {}
var _swatches: Dictionary = {}   # layer -> Array of [Button, Color]
var _cancel_button: Button = null

# Set by open_overlay: what to put back when the overlay closes.
var _overlay: CanvasLayer = null
var _player: Node = null
var _old_frozen: bool = false
var _old_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


## Opens the creator in the running world (the mirror): it covers the screen, the player stands still meanwhile, and on
## Done the new look is remembered, shown on the player's body at once, and saved.
static func open_overlay(host: Node, can_cancel: bool = true) -> CharacterCreator:
	var creator := (load(SCENE_PATH) as PackedScene).instantiate() as CharacterCreator
	var layer := CanvasLayer.new()
	layer.layer = 50
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	creator._overlay = layer
	creator._old_mouse_mode = Input.mouse_mode
	creator._player = host.get_tree().get_first_node_in_group("players")
	if creator._player != null:
		creator._old_frozen = creator._player.frozen
		creator._player.frozen = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	creator.setup(CharacterRegistry.look_for(CharacterRegistry.PLAYER_ID), can_cancel)
	layer.add_child(creator)
	host.add_child(layer)
	return creator


func setup(initial: CharacterLook, can_cancel: bool) -> void:
	_initial = initial.duplicate_look()
	_initial.fill_missing()
	_look = _initial.duplicate_look()
	_can_cancel = can_cancel
	if _built:
		_cancel_button.visible = _can_cancel
		_show_look()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if _initial == null:
		setup(CharacterRegistry.look_for(CharacterRegistry.PLAYER_ID), true)
	_build_ui()
	_built = true
	_cancel_button.visible = _can_cancel
	_show_look()


func _exit_tree() -> void:
	# (closed in some other way than the buttons, e.g. the scene was changed: still give the player back)
	_restore_world()


# ------------------------------------------------------------------------------------------ building the screen
func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.09, 0.11, 0.16)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	margin.add_child(columns)
	_build_preview(columns)
	columns.add_child(_build_panel())


## (The preview is added to the tree first: the model sets itself up in _ready.)
func _build_preview(parent: Control) -> void:
	var column := VBoxContainer.new()
	parent.add_child(column)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	var container := SubViewportContainer.new()
	container.stretch = true
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.custom_minimum_size = Vector2(320, 360)
	container.mouse_filter = Control.MOUSE_FILTER_STOP
	container.mouse_default_cursor_shape = Control.CURSOR_DRAG
	container.gui_input.connect(_on_preview_input)
	column.add_child(container)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.handle_input_locally = false
	container.add_child(_viewport)
	# The room: a dark backdrop, a key light from the front left, a cooler fill from the right.
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = BACKDROP
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.58, 0.65)
	environment.ambient_light_energy = 0.55
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	_viewport.add_child(world_environment)
	var key := DirectionalLight3D.new()
	key.light_energy = 1.1
	key.light_color = Color(1.0, 0.95, 0.88)
	key.rotation_degrees = Vector3(-35.0, 35.0, 0.0)
	_viewport.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.45
	fill.light_color = Color(0.7, 0.8, 1.0)
	fill.rotation_degrees = Vector3(-15.0, -120.0, 0.0)
	_viewport.add_child(fill)
	# A low round stage under the feet.
	var stage := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.7
	disc.bottom_radius = 0.7
	disc.height = 0.04
	stage.mesh = disc
	stage.position.y = -0.02
	var stage_material := StandardMaterial3D.new()
	stage_material.albedo_color = Color(0.16, 0.17, 0.2)
	stage_material.roughness = 1.0
	stage.material_override = stage_material
	_viewport.add_child(stage)
	_pivot = Node3D.new()
	_pivot.rotation.y = PI   # (people look along -Z: turn the front to the camera)
	_viewport.add_child(_pivot)
	_model = HumanModel.new()
	_model.look = _look   # (so it does not ask the registry)
	_model.character_id = &"creator_preview"
	_pivot.add_child(_model)
	_model.apply_look(_look, true)   # a material of its own that changes while it is on screen
	_camera = Camera3D.new()
	_camera.fov = CAMERA_FOV
	_camera.current = true
	_viewport.add_child(_camera)
	_place_camera()
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 10)
	column.add_child(buttons)
	var body_button := _make_button("Full body", func() -> void: set_zoom(0.0))
	var head_button := _make_button("Head", func() -> void: set_zoom(1.0))
	buttons.add_child(body_button)
	buttons.add_child(head_button)


func _build_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.custom_minimum_size = Vector2(470, 0)
	panel.add_theme_constant_override("separation", 6)
	var title := Label.new()
	title.text = "Appearance"
	title.add_theme_font_size_override("font_size", 38)
	panel.add_child(title)
	panel.add_child(HSeparator.new())
	for row: Array in ROWS:
		panel.add_child(_build_row(row[0], row[1]))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(spacer)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	panel.add_child(actions)
	var randomize_button := _make_button("Randomize", randomize_look)
	var reset_button := _make_button("Reset", reset_look)
	_cancel_button = _make_button("Cancel", cancel)
	var done_button := _make_button("Done", done)
	for button: Button in [randomize_button, reset_button, _cancel_button, done_button]:
		button.custom_minimum_size = Vector2(0, 46)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(button)
	return panel


func _build_row(layer: StringName, title: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	box.add_child(line)
	var label := Label.new()
	label.text = title
	label.custom_minimum_size = Vector2(80, 0)
	label.add_theme_font_size_override("font_size", 20)
	line.add_child(label)
	var prev := _make_button("<", func() -> void: cycle_texture(layer, -1))
	prev.custom_minimum_size = Vector2(44, 36)
	line.add_child(prev)
	var name_label := Label.new()
	name_label.custom_minimum_size = Vector2(180, 0)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.clip_text = true
	line.add_child(name_label)
	var next := _make_button(">", func() -> void: cycle_texture(layer, 1))
	next.custom_minimum_size = Vector2(44, 36)
	line.add_child(next)
	_name_labels[layer] = name_label
	_prev_buttons[layer] = prev
	_next_buttons[layer] = next
	var palette := CharacterLibrary.palette(layer)
	var colours := HFlowContainer.new()
	colours.add_theme_constant_override("h_separation", 5)
	colours.add_theme_constant_override("v_separation", 5)
	colours.visible = palette.size() > 1
	box.add_child(colours)
	_colour_rows[layer] = colours
	var swatches: Array = []
	for colour in palette:
		var swatch := Button.new()
		swatch.custom_minimum_size = Vector2(28, 28)
		swatch.focus_mode = Control.FOCUS_NONE
		swatch.tooltip_text = "#" + colour.to_html(false)
		for state in ["normal", "hover", "pressed"]:
			swatch.add_theme_stylebox_override(state, _swatch_style(colour, false, state == "hover"))
		swatch.pressed.connect(set_color.bind(layer, colour))
		colours.add_child(swatch)
		swatches.append([swatch, colour])
	_swatches[layer] = swatches
	box.add_child(HSeparator.new())
	return box


func _swatch_style(colour: Color, selected: bool, hovered: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = colour
	var width := 4 if selected else 2
	style.set_border_width_all(width)
	if selected:
		style.border_color = Color.WHITE
	else:
		style.border_color = Color(0.75, 0.78, 0.85) if hovered else Color(0.0, 0.0, 0.0, 0.55)
	style.set_corner_radius_all(3)
	return style


func _make_button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(on_pressed)
	return button


# ------------------------------------------------------------------------------------------ the look
## The look as it is now (a copy).
func get_look() -> CharacterLook:
	return _look.duplicate_look()


## Steps a layer's texture through the library list (`direction` +1 / -1, wrapping around).
func cycle_texture(layer: StringName, direction: int) -> void:
	var options := CharacterLibrary.options(layer)
	if options.size() <= 1:
		return
	var index := options.find(_look.get_texture(layer))
	if index < 0:
		index = 0 if direction > 0 else options.size() - 1
	else:
		index = posmod(index + direction, options.size())
	_look.set_texture(layer, options[index])
	_show_look()


func set_color(layer: StringName, colour: Color) -> void:
	_look.set_color(layer, colour)
	_show_look()


func randomize_look() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_look = CharacterLook.make_random(rng)
	_show_look()


func reset_look() -> void:
	_look = _initial.duplicate_look()
	_show_look()


func done() -> void:
	var result := _look.duplicate_look()
	if _overlay != null:
		_commit_to_player(result)
	finished.emit(result)
	_close_overlay()


func cancel() -> void:
	if not _can_cancel:
		return
	cancelled.emit()
	_close_overlay()


## Shows the look everywhere: the preview's material and every row.
func _show_look() -> void:
	if not _built:
		return
	var material := _model.get_look_material()
	if material != null:
		CharacterMaterials.apply(material, _look)
	for row: Array in ROWS:
		var layer: StringName = row[0]
		var options := CharacterLibrary.options(layer)
		var texture_name := _look.get_texture(layer)
		(_name_labels[layer] as Label).text = texture_name if texture_name != "" else "none"
		(_prev_buttons[layer] as Button).disabled = options.size() <= 1
		(_next_buttons[layer] as Button).disabled = options.size() <= 1
		var current := _look.get_color(layer).to_html(false)
		for entry: Array in _swatches[layer]:
			var swatch: Button = entry[0]
			var colour: Color = entry[1]
			var selected := colour.to_html(false) == current
			swatch.add_theme_stylebox_override("normal", _swatch_style(colour, selected))
			swatch.add_theme_stylebox_override("hover", _swatch_style(colour, selected, true))
			swatch.add_theme_stylebox_override("pressed", _swatch_style(colour, selected))


# ------------------------------------------------------------------------------------------ the preview
func set_zoom(value: float) -> void:
	_zoom_target = clampf(value, 0.0, 1.0)


func _process(delta: float) -> void:
	if not _built:
		return
	if not _dragging:
		_pivot.rotation.y += AUTO_TURN * delta
	_zoom = lerpf(_zoom, _zoom_target, 1.0 - exp(-9.0 * delta))
	_place_camera()


func _place_camera() -> void:
	var focus := BODY_FOCUS.lerp(HEAD_FOCUS, _zoom)
	var distance := BODY_DISTANCE * pow(HEAD_DISTANCE / BODY_DISTANCE, _zoom)
	_camera.position = focus + Vector3(0.0, 0.0, distance)
	_camera.look_at(focus)


func _on_preview_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null:
		return
	if button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
		_dragging = true
	elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
		set_zoom(_zoom_target + 0.2)
	elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		set_zoom(_zoom_target - 0.2)


func _input(event: InputEvent) -> void:
	# (while dragging, the mouse may leave the preview: the turn goes on until the button is let go)
	if _dragging:
		if event is InputEventMouseMotion:
			_pivot.rotation.y += (event as InputEventMouseMotion).relative.x * DRAG_TURN
		elif event is InputEventMouseButton and not (event as InputEventMouseButton).pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_dragging = false
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()   # (the phone must not open under the creator)
		cancel()


# ------------------------------------------------------------------------------------------ overlay in the world
## The new look becomes the player's: remembered, shown on the body at once, saved.
func _commit_to_player(look: CharacterLook) -> void:
	CharacterRegistry.set_look(CharacterRegistry.PLAYER_ID, look)
	if _player != null and _player.get("body") is HumanModel:
		(_player.body as HumanModel).apply_look(CharacterRegistry.look_for(CharacterRegistry.PLAYER_ID))
	SaveGame.save()


func _restore_world() -> void:
	if _overlay == null or _overlay.has_meta("restored"):
		return
	_overlay.set_meta("restored", true)
	if _player != null and is_instance_valid(_player):
		_player.frozen = _old_frozen
	Input.mouse_mode = _old_mouse_mode


func _close_overlay() -> void:
	if _overlay == null:
		return
	_restore_world()
	_overlay.queue_free()
