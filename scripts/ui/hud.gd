class_name PlayerHUD
extends CanvasLayer
## Per-player HUD. Each Player owns one, so a second player (split-screen/co-op)
## gets their own HUD instead of fighting over a global one.
## Health and energy bars, crosshair, interaction prompts, carried-box readout, the
## hotbar, the selected bill, the company announcement line, the pickup feed (bottom left) and the phone (bottom right).
## No text about what just happened: the world shows that (see Cues). `deny` is the wordless "that does not work".

@onready var prompt_label: Label = $Root/Prompt
@onready var carry_label: Label = $Root/CarryInfo
@onready var bill_panel: PanelContainer = $Root/BillPanel
@onready var bill_rows: VBoxContainer = $Root/BillPanel/Rows
@onready var toast_label: Label = $Root/Toast
@onready var status_label: Label = $Root/StatusInfo
@onready var phone: Phone = $Root/Phone
@onready var feed: PickupFeed = $Root/PickupFeed
## The speech bubble and the shop container of a conversation (made in code, see Talker).
var dialogue: DialogueBox
var shop_panel: ShopPanel
## The wardrobe at home, open.
var storage_panel: StoragePanel
## The campfire's: one place in, the Cook button, one place out.
var campfire_panel: CampfirePanel

const SLOT_SIZE := Vector2(92, 64)
const SLOT_GAP := 8
const MONEY_ICON := preload("res://assets/ui/feed/money.png")
const BILL_ICON := preload("res://assets/ui/feed/bill.png")

var _toast_id: int = 0
var _deny_tween: Tween = null
var _health_bar: ProgressBar
var _energy_bar: ProgressBar
## The "Tired" status, beside the energy bar.
const TIRED_ICON: Texture2D = preload("res://assets/icons/status/tired.svg")
var _tired_chip: Control
var _meal_slots: Array[Dictionary] = []
const BAR_PIXELS := 230.0
var _inventory: Inventory = null
var _slot_panels: Array[PanelContainer] = []
## Per slot: the picture of the item (a little 3D scene rendered once into a texture),
## the text shown for bills, and what the picture currently shows.
var _slot_thumbs: Array[TextureRect] = []
var _slot_viewports: Array[SubViewport] = []
var _slot_stages: Array[Node3D] = []
var _slot_bill_labels: Array[Label] = []
var _slot_items: Array[ItemData] = []
var _held_name: Label
const POPUP_WIDTH := 300.0
const POPUP_SECONDS := 6.0
var _popup: PanelContainer
var _popup_sender: Label
var _popup_text: Label
var _popup_left: float = 0.0
var _waiting_message: Dictionary = {}
var _stock: Dictionary = {}          # what was in the hotbar last: ItemData or Order -> how many
var _stock_check_due: bool = false
var _pictures: Dictionary = {}       # ItemData -> its little rendered picture, for the feed
static var _thumb_environment: Environment = null


func _ready() -> void:
	set_prompt("")
	carry_label.visible = false  # (the old line; the details are in the panel on the right)
	set_bill(null)
	toast_label.visible = false
	_build_vitals()
	_build_screen_effects()
	_build_fade()
	_build_quest_log()
	_build_conversation_ui()
	_build_throw_bar()
	_build_hold_bar()
	_build_hint_panel()
	_build_carry_panel()
	_build_message_popup()
	# Health, energy and the shift come from the global GameState.
	GameState.health_changed.connect(_refresh_status)
	GameState.energy_changed.connect(_refresh_status)
	GameState.multiplier_changed.connect(_refresh_status)
	GameState.shift_changed.connect(_on_shift_changed)
	GameState.payout_made.connect(_on_payout_made)
	GameState.money_moved.connect(func(amount: int, what: String) -> void: feed.add(MONEY_ICON, what, amount, true))
	GameState.announcement.connect(_show_announcement)
	_refresh_status()


## The health and energy bars (top left).
func _build_vitals() -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.position = Vector2(24, 24)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Root.add_child(column)
	_health_bar = _make_bar(column, "HP", Color(0.85, 0.2, 0.2))
	_energy_bar = _make_bar(column, "EN", Color(0.95, 0.8, 0.2))
	_tired_chip = _make_status(_energy_bar.get_parent(), TIRED_ICON, "Tired", Color(0.72, 0.7, 1.0))
	_tired_chip.visible = GameState.tired
	GameState.tired_changed.connect(_on_tired_changed)
	_build_meals(column)


## A status effect: a small dark plate with an icon and its name, right of the bar it works on.
func _make_status(parent: Node, icon: Texture2D, caption: String, tint: Color) -> Control:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.07, 0.8)
	style.set_corner_radius_all(5)
	style.content_margin_left = 6.0
	style.content_margin_right = 8.0
	panel.add_theme_stylebox_override("panel", style)
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	var picture := TextureRect.new()
	picture.texture = icon
	picture.modulate = tint
	picture.custom_minimum_size = Vector2(16, 16)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(picture)
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", tint)
	row.add_child(label)
	return panel


func _on_tired_changed(tired: bool) -> void:
	_tired_chip.visible = tired
	if tired:
		_throb(_energy_bar)


func _make_bar(parent: Control, caption: String, fill_color: Color) -> ProgressBar:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	var label := Label.new()
	label.text = caption
	label.custom_minimum_size = Vector2(28, 0)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	row.add_child(label)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(230, 18)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.05, 0.05, 0.07, 0.8)
	background.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("background", background)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("fill", fill)
	row.add_child(bar)
	return bar


var _fade: ColorRect
var _screen_effects: ColorRect
var _hurt_tween: Tween = null
var _was_exhausted: bool = false


## A black overlay over everything, for fading out when the player is knocked out.
func _build_fade() -> void:
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Root.add_child(_fade)


## The full-screen effects (assets/shaders/screen_effects.gdshader): the orange burn glow and the red
## hit flash. Below the black fade, above the game.
func _build_screen_effects() -> void:
	_screen_effects = ColorRect.new()
	_screen_effects.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen_effects.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = load("res://assets/shaders/screen_effects.gdshader")
	_screen_effects.material = material
	$Root.add_child(_screen_effects)


## The burning floor (Emergency Floor Heating event): `fraction` 0..1 is how hot you are (an orange,
## flickering glow round the screen); a negative number switches it off.
func set_heat(fraction: float) -> void:
	if _screen_effects != null:
		(_screen_effects.material as ShaderMaterial).set_shader_parameter("burn", maxf(fraction, 0.0))


## A red flash from the screen edges when something hits you (`strength` 0..1), fading out in `seconds`.
func flash_hurt(strength: float = 0.9, seconds: float = 0.9) -> void:
	if _screen_effects == null:
		return
	var material := _screen_effects.material as ShaderMaterial
	if _hurt_tween != null:
		_hurt_tween.kill()
	material.set_shader_parameter("hurt", strength)
	_hurt_tween = create_tween()
	_hurt_tween.tween_method(func(v: float) -> void: material.set_shader_parameter("hurt", v), strength, 0.0, seconds)


## Fades the screen to `alpha` (1 = black, 0 = clear). `await` it to wait.
func fade_to(alpha: float, seconds: float) -> void:
	feed.hold = alpha > 0.8   # (nothing to see on a black screen: the money rows wait)
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", alpha, seconds)
	await tween.finished


func _on_payout_made(amount: int, _multiplier: float) -> void:
	if amount > 0:
		Cues.play(self, &"coin", -9.0)


func _on_shift_changed(_on_shift: bool) -> void:
	_refresh_status()
	Cues.play(self, &"punch", -9.0)   # the time clock


func _refresh_status(_unused1: Variant = null, _unused2: Variant = null) -> void:
	# The energy bar throbs once when you run low.
	var exhausted := GameState.winded
	if exhausted and not _was_exhausted:
		_throb(_energy_bar)
	_was_exhausted = exhausted
	# (the bars grow with what you eat, as far as the numbers do)
	_health_bar.custom_minimum_size.x = BAR_PIXELS * GameState.max_health / GameState.BASE_MAX_HEALTH
	_health_bar.max_value = GameState.max_health
	_health_bar.value = GameState.health
	_energy_bar.custom_minimum_size.x = BAR_PIXELS * GameState.max_energy / GameState.BASE_MAX_ENERGY
	_energy_bar.max_value = GameState.max_energy
	_energy_bar.value = GameState.energy
	(_energy_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = Color(0.55, 0.45, 0.2) if GameState.winded else Color(0.95, 0.8, 0.2)
	if GameState.on_shift:
		status_label.text = "ON SHIFT   x%.2f   unpaid $%s" % [
				GameState.multiplier, _money(GameState.get_pending_payout())]
	else:
		status_label.text = ""   # (nothing to say while off shift)


## 1234567 -> "1,234,567"
func _money(amount: int) -> String:
	var digits := str(amount)
	var out := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			out += ","
		out += digits[i]
	return out


var _hotbar_row: Control = null
var _equipment_row: Control = null   # takes the hotbar's place (Z)
var _hotbar_shown: bool = true


## The hotbar is greyed out while a box is in the hands (you cannot use it then).
func set_hotbar_locked(locked: bool) -> void:
	if _hotbar_row != null:
		_hotbar_row.modulate = Color(1, 1, 1, 0.35) if locked else Color.WHITE


## Hidden altogether while you ride (your hands are on the handlebar).
func is_hotbar_visible() -> bool:
	return _hotbar_row != null and _hotbar_shown


func set_hotbar_visible(shown: bool) -> void:
	_hotbar_shown = shown
	if _hotbar_row != null:
		_show_rows()
		_held_name.modulate.a = 1.0 if shown else 0.0   # (the name of the held thing goes with it)


## One of the two rows: the hotbar, or the equipment while that is shown.
func _show_rows() -> void:
	_hotbar_row.visible = _hotbar_shown and not _inventory.showing_equipment
	_equipment_row.visible = _hotbar_shown and _inventory.showing_equipment


## Builds the hotbar (bottom centre) for `inventory` and keeps it redrawn.
## The slots are made in code because their number is a setting on the Player.
## A slot shows the MODEL of its item (a small 3D picture), with the slot number in its
## bottom right corner, drawn last so it is always on top. The name of the item you are
## holding (the selected slot) is shown above the hotbar.
func bind_inventory(inventory: Inventory) -> void:
	_inventory = inventory
	_hotbar_row = _new_slot_row(inventory.size())
	for i in inventory.size():
		_add_slot(_hotbar_row, str(i + 1))
	_equipment_row = _new_slot_row(inventory.equipment.size())
	for i in inventory.equipment.size():
		_add_slot(_equipment_row, str(i + 1))
	_equipment_row.visible = false
	# The name of the item in your hand, just above the hotbar.
	_held_name = Label.new()
	_held_name.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_held_name.offset_left = -200.0
	_held_name.offset_right = 200.0
	_held_name.offset_top = -SLOT_SIZE.y - 48.0
	_held_name.offset_bottom = -SLOT_SIZE.y - 24.0
	_held_name.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_held_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_held_name.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_held_name.add_theme_font_size_override("font_size", 19)
	_held_name.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_held_name.add_theme_constant_override("outline_size", 6)
	_held_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_held_name.visible = false
	$Root.add_child(_held_name)
	inventory.changed.connect(_redraw_hotbar)
	inventory.changed.connect(_stock_changed)
	_redraw_hotbar()
	take_stock()


## A row of `count` slots at the bottom centre.
func _new_slot_row(count: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", SLOT_GAP)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Root.add_child(row)
	row.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	var width := count * SLOT_SIZE.x + (count - 1) * SLOT_GAP
	row.offset_left = -width / 2.0
	row.offset_right = width / 2.0
	row.offset_top = -SLOT_SIZE.y - 20.0
	row.offset_bottom = -20.0
	return row


func _add_slot(row: HBoxContainer, number_text: String) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = SLOT_SIZE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var content := Control.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.clip_contents = true
	panel.add_child(content)
	# 1. the picture of the item
	var thumb := TextureRect.new()
	thumb.set_anchors_preset(Control.PRESET_FULL_RECT)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb.visible = false
	content.add_child(thumb)
	var viewport := _new_picture_viewport(Vector2i(184, 128))
	thumb.add_child(viewport)
	var stage := _build_thumbnail_stage(viewport)
	thumb.texture = viewport.get_texture()
	# 2. what bills show (they have no model)
	var bill_label := Label.new()
	bill_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	bill_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bill_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bill_label.add_theme_font_size_override("font_size", 14)
	bill_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bill_label.visible = false
	content.add_child(bill_label)
	# 3. the slot number, last = on top of everything, bottom right
	var number := Label.new()
	number.text = number_text
	number.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	number.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	number.grow_vertical = Control.GROW_DIRECTION_BEGIN
	number.offset_left = -26.0
	number.offset_top = -24.0
	number.offset_right = -5.0
	number.offset_bottom = -1.0
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	number.add_theme_font_size_override("font_size", 17)
	number.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	number.add_theme_constant_override("outline_size", 6)
	number.z_index = 10
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(number)
	row.add_child(panel)
	_slot_panels.append(panel)
	_slot_thumbs.append(thumb)
	_slot_viewports.append(viewport)
	_slot_stages.append(stage)
	_slot_bill_labels.append(bill_label)
	_slot_items.append(null)


## Takes the hotbar as it is now for granted: nothing in it is listed as new (a loaded game).
func take_stock() -> void:
	_stock = _count_stock()


func _count_stock() -> Dictionary:
	var counted := {}
	for entry in _inventory.slots + _inventory.equipment:   # (putting something on is not losing it)
		if entry == null:
			continue
		var thing: Object = entry.order if entry.kind == InventoryEntry.Kind.BILL else entry.item
		counted[thing] = int(counted.get(thing, 0)) + 1
	return counted


## Looked at once the dust has settled (several slots may change in one go).
func _stock_changed() -> void:
	if not _stock_check_due:
		_stock_check_due = true
		_list_item_changes.call_deferred()


## What came into the hotbar or left it goes into the feed: whatever the cause (picked up, bought, eaten, dropped,
## packed, handed in...), because only the difference counts.
func _list_item_changes() -> void:
	_stock_check_due = false
	var now := _count_stock()
	var things := _stock.keys()
	for thing: Object in now:
		if not _stock.has(thing):
			things.append(thing)
	for thing: Object in things:
		var difference := int(now.get(thing, 0)) - int(_stock.get(thing, 0))
		if difference == 0:
			continue
		if thing is ItemData:
			feed.add(_item_picture(thing as ItemData), (thing as ItemData).display_name, difference)
		else:
			feed.add(BILL_ICON, "Bill #%d" % (thing as Order).number, difference)
	_stock = now


## Your three meals, under the bars: a picture and the hours it still works.
func _build_meals(parent: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	for i in GameState.MEAL_SLOTS:
		var panel := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.05, 0.05, 0.07, 0.6)
		style.set_corner_radius_all(6)
		panel.add_theme_stylebox_override("panel", style)
		panel.custom_minimum_size = Vector2(52, 52)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(panel)
		var picture := TextureRect.new()
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(picture)
		var left := Label.new()
		left.size_flags_horizontal = Control.SIZE_SHRINK_END
		left.size_flags_vertical = Control.SIZE_SHRINK_END
		left.add_theme_font_size_override("font_size", 13)
		left.add_theme_color_override("font_outline_color", Color.BLACK)
		left.add_theme_constant_override("outline_size", 5)
		panel.add_child(left)
		_meal_slots.append({"panel": panel, "picture": picture, "left": left})
	GameState.meals_changed.connect(_refresh_meals)
	GameState.time_changed.connect(_refresh_meals)
	_refresh_meals()


func _refresh_meals() -> void:
	for i in _meal_slots.size():
		var slot: Dictionary = _meal_slots[i]
		var meal: Dictionary = GameState.meals[i] if i < GameState.meals.size() else {}
		(slot.panel as Control).modulate.a = 1.0 if not meal.is_empty() else 0.35
		(slot.picture as TextureRect).texture = null if meal.is_empty() else _item_picture(meal.item as ItemData)
		var hours := 0.0 if meal.is_empty() else GameState.get_meal_hours_left(meal)
		(slot.left as Label).text = "" if meal.is_empty() else ("%dh" % ceili(hours) if hours >= 1.0 else "%dm" % ceili(hours * 60.0))


## A square picture of `item`, rendered once.
func _item_picture(item: ItemData) -> Texture2D:
	if item.base_item != null:
		item = item.base_item   # (a fish looks the same in a slot whatever its size)
	if not _pictures.has(item):
		var viewport := _new_picture_viewport(Vector2i(96, 96))
		add_child(viewport)
		_stand_on_stage(_build_thumbnail_stage(viewport), item)
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		_pictures[item] = viewport.get_texture()
	return _pictures[item]


func _new_picture_viewport(pixels: Vector2i) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = pixels
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	return viewport


## The little 3D scene behind one slot picture: a camera, two lights and an empty
## "stage" the item is put on. Returns the stage.
func _build_thumbnail_stage(viewport: SubViewport) -> Node3D:
	if _thumb_environment == null:
		_thumb_environment = Environment.new()
		_thumb_environment.background_mode = Environment.BG_CLEAR_COLOR
		_thumb_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_thumb_environment.ambient_light_color = Color(0.85, 0.87, 0.95)
		_thumb_environment.ambient_light_energy = 0.8
	var world_environment := WorldEnvironment.new()
	world_environment.environment = _thumb_environment
	viewport.add_child(world_environment)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.2
	camera.position = Vector3(0.0, 0.0, 3.0)
	viewport.add_child(camera)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40.0, 30.0, 0.0)
	light.light_energy = 1.2
	viewport.add_child(light)
	var stage := Node3D.new()
	viewport.add_child(stage)
	return stage


## Puts the picture of `item` into slot `i` (it is only drawn again when the item changes).
func _set_slot_model(i: int, item: ItemData) -> void:
	if _slot_items[i] == item:
		return
	_slot_items[i] = item
	for child in _slot_stages[i].get_children():
		child.queue_free()
	_slot_thumbs[i].visible = item != null
	if item == null:
		return
	_stand_on_stage(_slot_stages[i], item)
	_slot_viewports[i].render_target_update_mode = SubViewport.UPDATE_ONCE


## Puts the model of `item` on a picture stage, sized to fill it.
func _stand_on_stage(stage: Node3D, item: ItemData) -> void:
	var visual := item.create_visual()
	var turn := Basis.from_euler(item.picture_turn_degrees * (PI / 180.0))
	var bounds := Transform3D(turn) * item.measure_visual(visual)
	var longest := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	var fit := 1.0 / maxf(longest, 0.01)
	visual.basis = turn.scaled(Vector3.ONE * fit)
	visual.position = -bounds.get_center() * fit
	var pivot := Node3D.new()
	pivot.add_child(visual)
	pivot.rotation_degrees = Vector3(22.0, -35.0, 0.0)  # a three-quarter view from above
	stage.add_child(pivot)


func _redraw_hotbar() -> void:
	var count := _inventory.size()
	for i in count:
		_draw_slot(i, _inventory.slots[i], i == _inventory.selected, Color(0.6, 0.6, 0.65), "")
	for i in _inventory.equipment.size():   # (the equipment slots come after the hotbar's in the arrays)
		_draw_slot(count + i, _inventory.equipment[i], i == _inventory.equipment_selected, Color(0.4, 0.65, 0.9),
				String(Inventory.EQUIPMENT_SLOTS[i]).to_upper())
	_show_rows()
	# The name of what you hold, or of the equipment slot being looked at.
	if _inventory.showing_equipment:
		var worn := _inventory.equipment[_inventory.equipment_selected]
		_held_name.visible = true
		_held_name.text = "Equipment - " + (worn.get_label() if worn != null else "nothing worn")
		return
	var held := _inventory.get_selected()
	_held_name.visible = held != null
	if held != null:
		_held_name.text = held.get_label()


## `empty_text` is written in a slot that holds nothing (what goes there).
func _draw_slot(i: int, entry: InventoryEntry, chosen: bool, border: Color, empty_text: String) -> void:
	_set_slot_model(i, entry.item if entry != null and entry.kind == InventoryEntry.Kind.ITEM else null)
	var is_bill := entry != null and entry.kind == InventoryEntry.Kind.BILL
	_slot_bill_labels[i].visible = is_bill or (entry == null and empty_text != "")
	if is_bill:
		_slot_bill_labels[i].text = "BILL\n#%d" % entry.order.number
	elif entry == null:
		_slot_bill_labels[i].text = empty_text
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.1, 0.12, 0.75)
	style.set_border_width_all(4 if chosen else 1)
	style.border_color = Color(1.0, 0.85, 0.2) if chosen else border
	style.set_corner_radius_all(6)
	_slot_panels[i].add_theme_stylebox_override("panel", style)


var _hint_box: VBoxContainer


## The control hints on the left side of the screen: small and half transparent, so they
## can stay up as long as they apply without being in the way.
func _build_hint_panel() -> void:
	_hint_box = VBoxContainer.new()
	_hint_box.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_hint_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_hint_box.offset_left = 24.0
	_hint_box.offset_right = 360.0
	_hint_box.offset_top = -110.0   # (a little above the middle: the pickup feed is below)
	_hint_box.offset_bottom = 10.0
	_hint_box.add_theme_constant_override("separation", 2)
	_hint_box.modulate = Color(1, 1, 1, 0.55)
	_hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Root.add_child(_hint_box)


## Shows these lines (e.g. "[Left click] Place Banana Bar") on the left; an empty list hides
## the panel.
func set_hints(lines: PackedStringArray) -> void:
	for child in _hint_box.get_children():
		_hint_box.remove_child(child)
		child.queue_free()
	for line in lines:
		var label := Label.new()
		label.text = line
		label.add_theme_font_size_override("font_size", 14)
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		label.add_theme_constant_override("outline_size", 4)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hint_box.add_child(label)


## The bill being read, as a paper panel above the hotbar. Each product is a
## row: "A3 : Water Bottle ______ 3" - the underscores are a leader line that
## fills the gap, so it is easy to see which count belongs to which name.
## Pass null to hide the panel.
func set_bill(order: Order) -> void:
	for child in bill_rows.get_children():
		bill_rows.remove_child(child)
		child.queue_free()
	bill_panel.visible = order != null
	if order == null:
		return
	bill_rows.add_child(_bill_label("ORDER #%d" % order.number))
	for line in order.lines:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.add_child(_bill_label("%s : %s" % [line.shelf_id, line.item.display_name]))
		# Far more underscores than will ever fit; clip_text cuts them at the
		# edge of the space the row leaves free.
		var leader := _bill_label("_".repeat(80))
		leader.clip_text = true
		leader.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		leader.modulate = Color(1, 1, 1, 0.55)
		row.add_child(leader)
		row.add_child(_bill_label(str(line.quantity)))
		bill_rows.add_child(row)
	if order.completed:
		bill_rows.add_child(_bill_label("- SHIPPED: %s -" % ("CORRECT" if order.correct else "WRONG")))


func _bill_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color(0.12, 0.1, 0.08))
	label.add_theme_font_size_override("font_size", 20)
	return label


var _throw_bar: ProgressBar
var _quest_log: PanelContainer
var _quest_rows: VBoxContainer


## The throw power bar under the crosshair (shown while the right mouse button is held).
func _build_throw_bar() -> void:
	_throw_bar = ProgressBar.new()
	_throw_bar.show_percentage = false
	_throw_bar.max_value = 1.0
	_throw_bar.set_anchors_preset(Control.PRESET_CENTER)
	_throw_bar.offset_left = -70.0
	_throw_bar.offset_right = 70.0
	_throw_bar.offset_top = 110.0
	_throw_bar.offset_bottom = 124.0
	_throw_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.55)
	back.set_corner_radius_all(3)
	_throw_bar.add_theme_stylebox_override("background", back)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.95, 0.7, 0.2)
	fill.set_corner_radius_all(3)
	_throw_bar.add_theme_stylebox_override("fill", fill)
	_throw_bar.visible = false
	$Root.add_child(_throw_bar)


var _hold_bar: ProgressBar


## The bar under the crosshair while you hold E (breaking into a car) or W (hot-wiring it).
func _build_hold_bar() -> void:
	_hold_bar = ProgressBar.new()
	_hold_bar.show_percentage = false
	_hold_bar.max_value = 1.0
	_hold_bar.set_anchors_preset(Control.PRESET_CENTER)
	_hold_bar.offset_left = -70.0
	_hold_bar.offset_right = 70.0
	_hold_bar.offset_top = 110.0
	_hold_bar.offset_bottom = 124.0
	_hold_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.55)
	back.set_corner_radius_all(3)
	_hold_bar.add_theme_stylebox_override("background", back)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.9, 0.9, 0.9)
	fill.set_corner_radius_all(3)
	_hold_bar.add_theme_stylebox_override("fill", fill)
	_hold_bar.visible = false
	$Root.add_child(_hold_bar)


## How far a hold has come (0..1); a negative value hides the bar.
func set_hold_progress(fraction: float) -> void:
	_hold_bar.visible = fraction >= 0.0
	_hold_bar.value = maxf(fraction, 0.0)


## How hard the throw is charged (0..1); a negative value hides the bar.
func set_throw_power(fraction: float) -> void:
	_throw_bar.visible = fraction >= 0.0
	_throw_bar.value = maxf(fraction, 0.0)


## The little card that slides in at the bottom right when a message arrives while the phone is away.
func _build_message_popup() -> void:
	_popup = PanelContainer.new()
	_popup.name = "MessagePopup"
	_popup.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_popup.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_popup.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_popup.offset_left = -POPUP_WIDTH - 24.0
	_popup.offset_right = -24.0
	_popup.offset_top = -24.0
	_popup.offset_bottom = -24.0
	_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.1, 0.15, 0.94)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(12.0)
	style.border_color = Color(0.25, 0.68, 0.32)
	style.border_width_left = 4
	_popup.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_popup.add_child(row)
	var icon := TextureRect.new()
	icon.texture = load("res://assets/icons/phone/messages.svg")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(30, 30)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	_popup_sender = Label.new()
	_popup_sender.add_theme_font_size_override("font_size", 16)
	_popup_sender.add_theme_color_override("font_color", Color(0.95, 0.8, 0.35))
	words.add_child(_popup_sender)
	_popup_text = Label.new()
	_popup_text.add_theme_font_size_override("font_size", 13)
	_popup_text.clip_text = true
	_popup_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(_popup_text)
	_popup.visible = false
	$Root.add_child(_popup)
	Messages.arrived.connect(func(message: Dictionary) -> void: _waiting_message = message)


## A message waits until the screen can show it (not while it is black, the HUD is off or the phone is out).
func _process(delta: float) -> void:
	_quest_log.visible = not Quests.quests.is_empty() and not phone.is_open   # (it would lie over the phone)
	if phone.is_open:
		_popup.visible = false
		_waiting_message = {}
		return
	if not _waiting_message.is_empty() and visible and _fade.color.a < 0.1:
		_show_message(_waiting_message)
		_waiting_message = {}
	if _popup.visible:
		_popup_left -= delta
		_popup.modulate.a = clampf(_popup_left / 0.6, 0.0, 1.0)
		if _popup_left <= 0.0:
			_popup.visible = false


func _show_message(message: Dictionary) -> void:
	_popup_sender.text = message.sender
	_popup_text.text = message.text
	_popup_left = POPUP_SECONDS
	_popup.visible = true
	_popup.modulate.a = 1.0
	create_tween().tween_method(func(t: float) -> void:
		_popup.offset_left = -POPUP_WIDTH - 24.0 + t
		_popup.offset_right = -24.0 + t, POPUP_WIDTH + 40.0, 0.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	Cues.play(self, &"message", -8.0)


## The quest log at the top right: a short list of the titles of your active quests
## (the phone's Quests app has the descriptions). Hidden while there is no quest.
## The speech bubble and the shop container: they are on top of the other HUD parts (the shop in front of the bubble).
func _build_conversation_ui() -> void:
	dialogue = DialogueBox.new()
	dialogue.name = "Dialogue"
	$Root.add_child(dialogue)
	shop_panel = ShopPanel.new()
	shop_panel.name = "ShopPanel"
	$Root.add_child(shop_panel)
	storage_panel = StoragePanel.new()
	storage_panel.name = "StoragePanel"
	$Root.add_child(storage_panel)
	campfire_panel = CampfirePanel.new()
	campfire_panel.name = "CampfirePanel"
	$Root.add_child(campfire_panel)


## A picture of a scene or model (a piece of furniture), tinted, rendered once.
func scene_picture(scene: PackedScene, tint: Color = Color.WHITE) -> Texture2D:
	var key := "%s|%s" % [scene.resource_path, tint]
	if not _pictures.has(key):
		var viewport := _new_picture_viewport(Vector2i(128, 128))
		add_child(viewport)
		var stage := _build_thumbnail_stage(viewport)
		var visual := scene.instantiate() as Node3D
		var bounds := HomeFurniture.model_bounds(visual)
		var fit := 1.0 / maxf(maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z)), 0.01)
		visual.scale = Vector3.ONE * fit
		visual.position = -bounds.get_center() * fit
		HomeFurniture.tint_model(visual, tint)
		var pivot := Node3D.new()
		pivot.add_child(visual)
		pivot.rotation_degrees = Vector3(22.0, -35.0, 0.0)
		stage.add_child(pivot)
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		_pictures[key] = viewport.get_texture()
	return _pictures[key]


## A square picture of an item (rendered once), for the shop container.
func item_picture(item: ItemData) -> Texture2D:
	return _item_picture(item)


func _build_quest_log() -> void:
	_quest_log = PanelContainer.new()
	_quest_log.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_quest_log.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_quest_log.offset_left = -300.0
	_quest_log.offset_right = -24.0
	_quest_log.offset_top = 24.0
	_quest_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.07, 0.6)
	style.border_color = Color(0.85, 0.68, 0.25, 0.9)
	style.border_width_left = 3
	style.set_corner_radius_all(4)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	_quest_log.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	_quest_log.add_child(column)
	var header := Label.new()
	header.text = "QUESTS"
	header.add_theme_font_size_override("font_size", 13)
	header.add_theme_color_override("font_color", Color(0.9, 0.75, 0.3))
	column.add_child(header)
	_quest_rows = VBoxContainer.new()
	_quest_rows.add_theme_constant_override("separation", 2)
	column.add_child(_quest_rows)
	$Root.add_child(_quest_log)
	Quests.changed.connect(_refresh_quest_log)
	Quests.quest_added.connect(_on_quest_added)
	_refresh_quest_log()


func _refresh_quest_log() -> void:
	for child in _quest_rows.get_children():
		_quest_rows.remove_child(child)
		child.queue_free()
	for quest in Quests.quests:
		var label := Label.new()
		label.text = quest.title
		label.add_theme_font_size_override("font_size", 18)
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		label.add_theme_constant_override("outline_size", 4)
		_quest_rows.add_child(label)
	_quest_log.visible = not Quests.quests.is_empty()


## A new quest: the log flashes gold for a moment.
func _on_quest_added(_id: StringName) -> void:
	pulse_quests()


func pulse_quests() -> void:
	_quest_log.modulate = Color(1.6, 1.4, 0.7)
	create_tween().tween_property(_quest_log, "modulate", Color.WHITE, 1.2)


## "That does not work": a buzz, and if it is about the hotbar (full, locked, no bill in it) the slots shake red.
## The why is in the prompt, or plain to see.
func deny(hotbar: bool = false) -> void:
	Cues.play(self, &"deny", -10.0)
	if not hotbar or _hotbar_row == null:
		return
	if _deny_tween != null:
		_deny_tween.kill()
	var width := _slot_panels.size() * SLOT_SIZE.x + (_slot_panels.size() - 1) * SLOT_GAP
	_deny_tween = create_tween()
	_deny_tween.tween_method(func(t: float) -> void:
		var dx := sin(t * 28.0) * 9.0 * (1.0 - t)
		_hotbar_row.offset_left = -width / 2.0 + dx
		_hotbar_row.offset_right = width / 2.0 + dx
		for panel in _slot_panels:
			panel.modulate = Color(2.2, 0.6, 0.5).lerp(Color.WHITE, t), 0.0, 1.0, 0.45)


## A bar blinks bright a few times (to catch the eye without a word).
func _throb(bar: Control) -> void:
	var tween := bar.create_tween()
	for i in 3:
		tween.tween_property(bar, "modulate", Color(2.6, 0.8, 0.6), 0.18)
		tween.tween_property(bar, "modulate", Color.WHITE, 0.3)


## The company announcement, just above the hotbar (above the bill too, when one is open).
func _show_announcement(text: String, seconds: float = 5.0) -> void:
	_toast_id += 1
	var my_id := _toast_id
	toast_label.text = text
	var bottom := -(SLOT_SIZE.y + 60.0)
	if bill_panel.visible:
		bottom = -(118.0 + bill_panel.size.y + 10.0)
	toast_label.offset_bottom = bottom
	toast_label.visible = true
	await get_tree().create_timer(seconds).timeout
	if my_id == _toast_id:  # a newer one may have replaced it
		toast_label.visible = false


var _carry_box: VBoxContainer
var _sleep_label: Label


## The panel on the right side of the screen with the details of the box in your hands
## (half transparent, like the key hints on the left).
func _build_carry_panel() -> void:
	_carry_box = VBoxContainer.new()
	_carry_box.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_carry_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	_carry_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_carry_box.offset_left = -360.0
	_carry_box.offset_right = -24.0
	_carry_box.offset_top = -60.0
	_carry_box.offset_bottom = 60.0
	_carry_box.add_theme_constant_override("separation", 2)
	_carry_box.modulate = Color(1, 1, 1, 0.55)
	_carry_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Root.add_child(_carry_box)


## Shows the details of the carried box on the right; an empty list hides the panel.
func set_carry_lines(lines: PackedStringArray) -> void:
	for child in _carry_box.get_children():
		_carry_box.remove_child(child)
		child.queue_free()
	for i in lines.size():
		var label := Label.new()
		label.text = lines[i]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.add_theme_font_size_override("font_size", 15 if i == 0 else 14)
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		label.add_theme_constant_override("outline_size", 4)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_carry_box.add_child(label)


## The text shown while the player sleeps ("" hides it).
func set_sleep_text(text: String) -> void:
	if _sleep_label == null:
		if text.is_empty():
			return
		_sleep_label = Label.new()
		_sleep_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_sleep_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_sleep_label.offset_left = -300.0
		_sleep_label.offset_right = 300.0
		_sleep_label.offset_top = -150.0
		_sleep_label.offset_bottom = -90.0
		_sleep_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_sleep_label.add_theme_font_size_override("font_size", 20)
		_sleep_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		_sleep_label.add_theme_constant_override("outline_size", 6)
		_sleep_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		$Root.add_child(_sleep_label)
	_sleep_label.visible = not text.is_empty()
	_sleep_label.text = text


var _water_tint: ColorRect = null


## A blue wash while the camera is under water.
func set_underwater(under: bool) -> void:
	if _water_tint == null:
		if not under:
			return
		_water_tint = ColorRect.new()
		_water_tint.color = Color(0.05, 0.28, 0.36, 0.6)
		_water_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
		_water_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		$Root.add_child(_water_tint)
		$Root.move_child(_water_tint, 0)
	_water_tint.visible = under


## Called by the Player whenever the Interactor's prompt text changes.
func set_prompt(text: String) -> void:
	prompt_label.visible = not text.is_empty()
	prompt_label.text = text
