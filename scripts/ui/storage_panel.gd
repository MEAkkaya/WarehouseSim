class_name StoragePanel
extends Control
## The wardrobe at home, open: what is put away above, your hotbar below. Click something to move it across. Close with
## the button, Esc or E.

const PAPER := Color(0.97, 0.95, 0.88, 0.98)
const INK := Color(0.16, 0.14, 0.12)
const TILE := 72.0
const COLUMNS := 8

var is_open: bool = false

var _hud: PlayerHUD = null
var _player: Player = null
var _stored: GridContainer
var _hotbar: GridContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var node: Node = self
	while node != null and not node is PlayerHUD:
		node = node.get_parent()
	_hud = node as PlayerHUD
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := StyleBoxFlat.new()
	style.bg_color = PAPER
	style.set_corner_radius_all(18)
	style.set_border_width_all(3)
	style.border_color = Color(0.42, 0.34, 0.24)
	style.content_margin_left = 22.0
	style.content_margin_right = 22.0
	style.content_margin_top = 14.0
	style.content_margin_bottom = 16.0
	style.shadow_color = Color(0, 0, 0, 0.4)
	style.shadow_size = 12
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	_add_contents(column)
	column.add_child(_title("Hotbar", 20))
	_hotbar = _grid()
	column.add_child(_hotbar)
	var close := Button.new()
	close.text = "Close   (Esc)"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(0.0, 40.0)
	close.add_theme_font_size_override("font_size", 20)
	close.pressed.connect(close_panel)
	column.add_child(close)


## What stands above the hotbar. (CampfirePanel puts its two places and the button here.)
func _add_contents(column: VBoxContainer) -> void:
	column.add_child(_title("Wardrobe", 28))
	_stored = _grid()
	column.add_child(_stored)


func open(player: Player) -> void:
	if is_open:
		return
	is_open = true
	_player = player
	player.frozen = true
	player.hud.phone.close()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rebuild()


func close_panel() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(_player):
		_player.frozen = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Hotbar slot -> wardrobe.
func store(index: int) -> void:
	var entry := _player.inventory.slots[index]
	if not _storable(entry):
		return
	if not HomeStorage.put(entry.item):
		_hud.deny()
		return
	_player.inventory.remove_at(index)
	_rebuild()


## Wardrobe -> hotbar.
func take(index: int) -> void:
	if HomeStorage.get_item(index) == null:
		return
	if not _player.inventory.has_room():
		_hud.deny(true)
		return
	_player.inventory.add(InventoryEntry.make_item(HomeStorage.take(index), null))
	_rebuild()


func _storable(entry: InventoryEntry) -> bool:
	return entry != null and entry.kind == InventoryEntry.Kind.ITEM and not entry.item.no_storage


func _rebuild() -> void:
	_clear(_stored)
	_clear(_hotbar)
	for i in HomeStorage.SIZE:
		_stored.add_child(_tile(HomeStorage.get_item(i), take.bind(i), true))
	for i in _player.inventory.size():
		var entry := _player.inventory.slots[i]
		var item: ItemData = entry.item if entry != null and entry.kind == InventoryEntry.Kind.ITEM else null
		_hotbar.add_child(_tile(item, store.bind(i), _storable(entry)))


func _tile(item: ItemData, pressed: Callable, usable: bool) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(TILE, TILE)
	button.focus_mode = Control.FOCUS_NONE
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.22, 0.2, 0.18, 0.92 if item != null else 0.55)
		if state == "hover":
			box.bg_color = Color(0.36, 0.31, 0.24, 0.95)
		box.set_corner_radius_all(10)
		button.add_theme_stylebox_override(state, box)
	button.disabled = item == null or not usable
	if item != null:
		button.tooltip_text = item.display_name
		var picture := TextureRect.new()
		picture.texture = _hud.item_picture(item)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
		button.add_child(picture)
		button.pressed.connect(pressed)
	return button


func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return grid


func _title(text: String, pixels: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", INK)
	return label


func _clear(grid: GridContainer) -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()


## While it is open the keys are its own (no phone, no walking about).
func _input(event: InputEvent) -> void:
	if not is_open or not (event is InputEventKey or event is InputEventAction) or not event.is_pressed() or event.is_echo():
		return
	get_viewport().set_input_as_handled()
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("activate"):
		close_panel()
