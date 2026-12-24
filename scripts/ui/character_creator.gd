class_name CharacterCreator
extends Control
## The character creator: one row per layer (texture < > and tint colours) and a body type, on a panel at the right.
##
## AT THE MIRROR (`open_overlay` with a mirror, used by the mirror and by the start of a new game): the world stays on screen.
## The camera leaves your eyes and glides to a shot from behind you, over the shoulder, so you see yourself and your
## reflection in the real mirror at home; every choice is on your body at once. Done (or Cancel) glides the camera back into
## your eyes and the game goes on from the same spot.
## Without a mirror it is the old stand-alone screen: a turning 3D preview of the person on the left (the real layered
## material, so what you see is what you get).
##
## Usage: `setup(look, can_cancel)`, then listen to `finished(look)` (Done) and `cancelled`. The creator never changes the
## look you hand in (it works on a copy).

## Done was pressed: the look that was made.
signal finished(look: CharacterLook)
## Cancel was pressed (or Esc): nothing was changed.
signal cancelled

const SCENE_PATH := "res://scenes/ui/character_creator.tscn"
## The rows: layer, title.
const ROWS: Array = [
	[&"skin", "Skin"], [&"face", "Face"], [&"hair", "Hair"], [&"shirt", "Shirt"], [&"pants", "Pants"], [&"shoes", "Shoes"]]
## The tabs on top of the panel: title, the layers of its page. (The Body tab also has the body type on top.)
const TABS: Array = [
	["Body", [&"skin", &"face"]], ["Hair", [&"hair"]], ["Top", [&"shirt"]], ["Bottom", [&"pants"]], ["Shoes", [&"shoes"]], ["Hats", []]]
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
## At the mirror: how far in front of the glass you stand at the start of a new game (m), and the camera shots (body and
## head: distance behind you, height, sideways offset, field of view, and the height it looks at).
const STAND_DISTANCE := 1.25
const SHOT_BACK := Vector2(2.3, 1.0)
const SHOT_HEIGHT := Vector2(1.5, 1.66)
const SHOT_SIDE := Vector2(0.9, 0.4)
const SHOT_FOV := Vector2(68.0, 44.0)
const SHOT_LOOK_Y := Vector2(0.95, 1.62)
## The camera aims this far to the right of you, so that you and the mirror sit on the left of the screen, away from the panel.
const SHOT_AIM_RIGHT := Vector2(1.15, 0.5)
## How fast a drag turns you (rad per pixel) and the A / D / arrow keys (rad/s).
const TURN_DRAG := 0.012
const TURN_KEYS := 2.2
## Seconds the camera takes to glide to the shot and back.
const GLIDE_SECONDS := 0.9
const PANEL_BG := Color(0.06, 0.07, 0.1, 0.86)

var _look: CharacterLook = CharacterLook.new()
var _initial: CharacterLook = null
var _can_cancel: bool = true
var _built: bool = false
## The creator that is open now (the loading screen waits for it at the start of a new game).
static var active: CharacterCreator = null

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
var _body_label: Label = null
var _hat_buttons: Dictionary = {}   # accessory id -> Button
var _tab_pages: Array[Control] = []

# At the mirror (null = the stand-alone screen).
var _stage_mirror: Mirror = null
var _stage_camera: Camera3D = null
var _stage_light: OmniLight3D = null
var _card: Control = null          # the panel (a click on it is not a drag to turn you)
var _turning: bool = false         # the mouse button is down in the open space: dragging turns you
var _turn_tween: Tween = null
var _stage_blend: float = 0.0      # 0 = your own eyes, 1 = the shot
var _leaving: bool = false         # Done / Cancel pressed: the camera is gliding back
var _hud_was_visible: bool = true

# Set by open_overlay: what to put back when the overlay closes.
var _overlay: CanvasLayer = null
var _player: Node = null
var _old_frozen: bool = false
var _old_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


## Opens the creator in the running world (the mirror): it covers the screen, the player stands still meanwhile, and on
## Done the new look is remembered, shown on the player's body at once, and saved.
static func open_overlay(host: Node, can_cancel: bool = true, mirror: Mirror = null) -> CharacterCreator:
	var creator := (load(SCENE_PATH) as PackedScene).instantiate() as CharacterCreator
	var layer := CanvasLayer.new()
	layer.layer = 50
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	creator._overlay = layer
	creator._old_mouse_mode = Input.mouse_mode
	creator._player = host.get_tree().get_first_node_in_group("players")
	if mirror != null and creator._player != null:
		creator._stage_mirror = mirror
	if creator._player != null:
		creator._old_frozen = creator._player.frozen
		creator._player.frozen = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	creator.setup(CharacterRegistry.look_for(CharacterRegistry.PLAYER_ID), can_cancel)
	layer.add_child(creator)
	host.add_child(layer)
	return creator


## A new game: you stand at home in front of the tall mirror (the one in the flat of `HomeApartment`), facing it, and make your
## character there; nothing can be cancelled. Called by the Player when the world starts after "New Game".
static func begin_new_game(player: Player) -> void:
	var world := player.get_tree().current_scene
	var home := world.find_child("HomeApartment", true, false)
	var mirror := home.find_child("MirrorTall", true, false) as Mirror if home != null else null
	if mirror == null:
		push_warning("CharacterCreator: no MirrorTall in HomeApartment, the new game starts without the creator")
		return
	await player.get_tree().physics_frame
	await player.get_tree().physics_frame
	# (the warehouse warm-up at the start takes the camera and the player: wait until it is over)
	var site := player.get_tree().get_first_node_in_group("warehouse_site")
	while site != null and is_instance_valid(site) and not site.warm_up_done:
		await player.get_tree().process_frame
	var glass := mirror.get_glass_centre()
	var normal := mirror.get_glass_normal()
	var spot := glass + normal * STAND_DISTANCE
	# the floor under that spot
	var query := PhysicsRayQueryParameters3D.create(Vector3(spot.x, mirror.global_position.y + 1.2, spot.z),
			Vector3(spot.x, mirror.global_position.y - 1.0, spot.z), 1)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	var floor_y: float = hit.position.y if not hit.is_empty() else mirror.global_position.y
	var away := glass - spot
	player.teleport_to(Vector3(spot.x, floor_y + 0.02, spot.z), atan2(-away.x, -away.z))
	open_overlay(world, false, mirror)


func setup(initial: CharacterLook, can_cancel: bool) -> void:
	_initial = initial.duplicate_look()
	_initial.fill_missing()
	_look = _initial.duplicate_look()
	_can_cancel = can_cancel
	if _built:
		_cancel_button.visible = _can_cancel
		_show_look()


func _ready() -> void:
	active = self
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if _initial == null:
		setup(CharacterRegistry.look_for(CharacterRegistry.PLAYER_ID), true)
	if _stage_mirror != null:
		_begin_stage()
	_build_ui()
	_built = true
	_cancel_button.visible = _can_cancel
	_show_look()


func _exit_tree() -> void:
	if active == self:
		active = null
	# (closed in some other way than the buttons, e.g. the scene was changed: still give the player back)
	_end_stage()
	_restore_world()


# ------------------------------------------------------------------------------------------ building the screen
func _build_ui() -> void:
	if _stage_mirror != null:
		# the world stays visible: only a panel at the right
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var margin := MarginContainer.new()
		margin.set_anchors_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side in ["right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, 24)
		margin.add_theme_constant_override("margin_left", 24)
		add_child(margin)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_child(row)
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(gap)
		var card := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = PANEL_BG
		style.set_corner_radius_all(10)
		style.set_content_margin_all(20)
		card.add_theme_stylebox_override("panel", style)
		row.add_child(card)
		_card = card
		card.add_child(_build_panel())
		return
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
	title.add_theme_font_size_override("font_size", 32)
	panel.add_child(title)
	if _stage_mirror != null:
		var shots := HBoxContainer.new()
		shots.add_theme_constant_override("separation", 10)
		shots.add_child(_make_button("Full body", func() -> void: set_zoom(0.0)))
		shots.add_child(_make_button("Head", func() -> void: set_zoom(1.0)))
		# turn yourself round: front = you face the camera, back = you face the mirror (drag, A / D and the arrows do it freely)
		shots.add_child(_make_button("Front", func() -> void: face_camera(true)))
		shots.add_child(_make_button("Back", func() -> void: face_camera(false)))
		panel.add_child(shots)
	# One page per tab (only one is shown), in a scroll box so that even a small window can reach everything.
	var tabs := TabBar.new()
	tabs.tab_alignment = TabBar.ALIGNMENT_LEFT
	tabs.add_theme_font_size_override("font_size", 19)
	panel.add_child(tabs)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 120)
	panel.add_child(scroll)
	var pages := VBoxContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(pages)
	for tab: Array in TABS:
		tabs.add_tab(tab[0])
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 6)
		if tab[0] == "Body":
			page.add_child(_build_body_row())
		for layer: StringName in tab[1]:
			for row: Array in ROWS:
				if row[0] == layer:
					page.add_child(_build_row(layer, row[1]))
		if tab[0] == "Hats":
			page.add_child(_build_hat_page())
		page.visible = _tab_pages.is_empty()
		pages.add_child(page)
		_tab_pages.append(page)
	tabs.tab_changed.connect(show_tab)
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


## What can be worn on the head: a button each, greyed out until its achievement is unlocked.
func _build_hat_page() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var none := _make_button("None", func() -> void: wear(&""))
	none.toggle_mode = true
	none.custom_minimum_size = Vector2(0, 40)
	box.add_child(none)
	_hat_buttons = {&"": none}
	for item in HeadAccessories.LIST:
		if item.get("hidden", false):
			continue   # (somebody else's hat, like the farmer's)
		var open := HeadAccessories.is_unlocked(item.id)
		var title: String = item.name
		if not open:
			for entry in Achievements.entries:
				if entry.id == item.unlock:
					title = "%s  (locked: %s)" % [item.name, entry.title]
		var button := _make_button(title, wear.bind(item.id))
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(0, 40)
		button.disabled = not open
		box.add_child(button)
		_hat_buttons[item.id] = button
	return box


## Puts something on your head (&"" takes it off).
func wear(id: StringName) -> void:
	_look.accessory = id
	_show_look()


## The body type: < male / female >.
func _build_body_row() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	box.add_child(line)
	var label := Label.new()
	label.text = "Body"
	label.custom_minimum_size = Vector2(80, 0)
	label.add_theme_font_size_override("font_size", 20)
	line.add_child(label)
	var prev := _make_button("<", func() -> void: cycle_body(-1))
	prev.custom_minimum_size = Vector2(44, 36)
	line.add_child(prev)
	_body_label = Label.new()
	_body_label.custom_minimum_size = Vector2(180, 0)
	_body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(_body_label)
	var next := _make_button(">", func() -> void: cycle_body(1))
	next.custom_minimum_size = Vector2(44, 36)
	line.add_child(next)
	box.add_child(HSeparator.new())
	return box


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


## Shows one tab's page (its index in TABS).
func show_tab(index: int) -> void:
	for i in _tab_pages.size():
		_tab_pages[i].visible = i == index


## Steps the body type (+1 / -1, wrapping around).
func cycle_body(direction: int) -> void:
	var index := CharacterLook.BODIES.find(_look.body)
	_look.body = CharacterLook.BODIES[posmod(index + direction, CharacterLook.BODIES.size())]
	_show_look()


func set_color(layer: StringName, colour: Color) -> void:
	_look.set_color(layer, colour)
	_show_look()


func randomize_look() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var body := _look.body   # (Randomize keeps the body type: it is picked on its own row)
	var hat := _look.accessory
	_look = CharacterLook.make_random(rng)
	_look.body = body
	_look.accessory = hat
	_show_look()


func reset_look() -> void:
	_look = _initial.duplicate_look()
	_show_look()


func done() -> void:
	if _leaving:
		return
	var result := _look.duplicate_look()
	if _overlay != null:
		_commit_to_player(result)
	finished.emit(result)
	_close_or_glide_back()


func cancel() -> void:
	if not _can_cancel or _leaving:
		return
	if _stage_mirror != null and _player != null and _player.get("body") is HumanModel:
		(_player.body as HumanModel).apply_look(CharacterRegistry.look_for(CharacterRegistry.PLAYER_ID))   # (the old clothes back)
	cancelled.emit()
	_close_or_glide_back()


## At the mirror the panel goes and the camera glides back into your eyes first; elsewhere it closes at once.
func _close_or_glide_back() -> void:
	if _stage_mirror == null:
		_close_overlay()
		return
	_leaving = true
	for child in get_children():
		if child is Control:
			(child as Control).visible = false


## Shows the look everywhere: the preview's (or the player's own) body and every row.
func _show_look() -> void:
	if not _built:
		return
	if _stage_mirror != null:
		if _player != null and _player.get("body") is HumanModel:
			(_player.body as HumanModel).apply_look(_look, true)   # (a body of the other type is swapped in here)
	else:
		_model.apply_look(_look, true)   # (a body of the other type is swapped in here)
	_body_label.text = String(_look.body)
	for id: StringName in _hat_buttons:
		(_hat_buttons[id] as Button).set_pressed_no_signal(id == _look.accessory)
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
	if _stage_mirror != null:
		_update_stage(delta)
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


# ------------------------------------------------------------------------------------------ the camera at the mirror
## The camera leaves your eyes: you turn to the mirror, the HUD goes, a camera of its own takes over (where your eyes were).
func _begin_stage() -> void:
	_player.look_at_point(_stage_mirror.get_glass_centre(), 0.6)
	_stage_camera = Camera3D.new()
	_stage_camera.name = "MirrorShotCamera"
	_stage_camera.cull_mask = 0xFFFFF   # (everything, also the head and arms that your own eyes never draw)
	_player.get_parent().add_child(_stage_camera)
	_stage_camera.global_transform = _player.camera.global_transform
	_stage_camera.fov = _player.camera.fov
	_stage_camera.make_current()
	# A soft light in front of the glass, so your face is not black in the reflection (gone when you leave).
	_stage_light = OmniLight3D.new()
	_stage_light.light_energy = 1.1
	_stage_light.light_color = Color(1.0, 0.94, 0.84)
	_stage_light.omni_range = 3.6
	_stage_light.shadow_enabled = false
	_player.get_parent().add_child(_stage_light)
	_stage_light.global_position = _stage_mirror.get_glass_centre() + _stage_mirror.get_glass_normal() * 0.55 + Vector3.UP * 0.55
	_hud_was_visible = _player.hud.visible
	_player.hud.visible = false


func _end_stage() -> void:
	if _stage_camera == null:
		return
	if is_instance_valid(_player):
		_player.camera.make_current()
		_player.hud.visible = _hud_was_visible
	_stage_camera.queue_free()
	_stage_camera = null
	if _stage_light != null:
		_stage_light.queue_free()
		_stage_light = null


## The shot: over your shoulder, looking at you and the mirror. `zoom` 0 = full body, 1 = the head.
func _shot(zoom: float) -> Transform3D:
	var glass := _stage_mirror.get_glass_centre()
	var feet: Vector3 = _player.global_position
	var to_mirror := Vector3(glass.x - feet.x, 0.0, glass.z - feet.z).normalized()
	var side := to_mirror.cross(Vector3.UP)
	var head: Vector3 = feet + Vector3.UP * 1.5
	var at: Vector3 = feet + Vector3.UP * lerpf(SHOT_HEIGHT.x, SHOT_HEIGHT.y, zoom) - to_mirror * lerpf(SHOT_BACK.x, SHOT_BACK.y, zoom) \
			+ side * lerpf(SHOT_SIDE.x, SHOT_SIDE.y, zoom)
	# walls and furniture behind you: come closer instead of looking through them
	var skip: Array[RID] = [_player.get_rid()]
	var query := PhysicsRayQueryParameters3D.create(head, at, 1, skip)
	var hit: Dictionary = (_player.get_world_3d() as World3D).direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		at = hit.position + (head - hit.position).normalized() * 0.12
	var look_y := lerpf(SHOT_LOOK_Y.x, SHOT_LOOK_Y.y, zoom)
	var target := Vector3(feet.x, feet.y + look_y, feet.z) + to_mirror * 0.9 + side * lerpf(SHOT_AIM_RIGHT.x, SHOT_AIM_RIGHT.y, zoom)
	return Transform3D(Basis.looking_at(target - at, Vector3.UP), at)


## The yaw that makes you look at the mirror (the camera is behind you, so you show it your back).
func _mirror_yaw() -> float:
	var glass := _stage_mirror.get_glass_centre()
	var feet: Vector3 = _player.global_position
	return atan2(-(glass.x - feet.x), -(glass.z - feet.z))


## Turns you to face the camera (true: the camera sees your front, the mirror your back) or the mirror (false).
func face_camera(front: bool) -> void:
	if _stage_mirror == null or _player == null:
		return
	var from: float = _player.get_look_yaw()
	var to := _mirror_yaw() + (PI if front else 0.0)
	var turn := angle_difference(from, to)
	if _turn_tween != null and _turn_tween.is_valid():
		_turn_tween.kill()
	_turn_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_turn_tween.tween_method(func(t: float) -> void: _player.set_look_yaw(from + turn * t), 0.0, 1.0, 0.5)


func _turn_by(angle: float) -> void:
	if _turn_tween != null and _turn_tween.is_valid():
		_turn_tween.kill()
	_player.set_look_yaw(wrapf(float(_player.get_look_yaw()) + angle, -PI, PI))


func _update_stage(delta: float) -> void:
	if not _leaving:
		var keys := float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)) - float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT))
		if keys != 0.0:
			_turn_by(keys * TURN_KEYS * delta)
	_zoom = lerpf(_zoom, _zoom_target, 1.0 - exp(-6.0 * delta))
	_stage_blend = move_toward(_stage_blend, 0.0 if _leaving else 1.0, delta / GLIDE_SECONDS)
	var eased := smoothstep(0.0, 1.0, _stage_blend)
	var shot := _shot(_zoom)
	_stage_camera.global_transform = _player.camera.global_transform.interpolate_with(shot, eased)
	_stage_camera.fov = lerpf(_player.camera.fov, lerpf(SHOT_FOV.x, SHOT_FOV.y, _zoom), eased)
	if _leaving and _stage_blend <= 0.0:
		_end_stage()
		_close_overlay()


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


## At the mirror: a drag in the open space (not on the panel) turns you round, the wheel moves the shot in and out.
func _unhandled_input(event: InputEvent) -> void:
	if _stage_mirror == null or _leaving:
		return
	var button := event as InputEventMouseButton
	if button == null:
		return
	if button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
		_turning = true
	elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
		set_zoom(_zoom_target + 0.2)
	elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		set_zoom(_zoom_target - 0.2)


func _input(event: InputEvent) -> void:
	if _turning:
		if event is InputEventMouseMotion:
			_turn_by((event as InputEventMouseMotion).relative.x * TURN_DRAG)   # (the surface you see follows the mouse)
		elif event is InputEventMouseButton and not (event as InputEventMouseButton).pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_turning = false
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
