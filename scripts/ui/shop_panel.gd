class_name ShopPanel
extends Control
## The second container of a conversation: a list of goods with a price and a Buy button each (the diner's menu, the
## furniture catalogue). It opens in front of the speech bubble (see DialogueBox) and `await open(...)` returns when it
## is closed with the Close button or Esc.
##
## The rows come from a function so the panel can redraw itself after a purchase:
##
##     await shop.open("Waffle Diner - menu", func() -> Array: return [
##         {"name": "Waffles", "text": "+30 health", "price": 9, "item": waffles, "buy": buy_function}, ...])
##
## A row: name, text (what it does), price, item (an ItemData: its little picture is shown) or picture (a Texture2D),
## owned (true = already yours: no button), buy (a Callable that does the buying and returns true if it worked; the
## money is the callable's business, so it can be paid in any way).

const PAPER := Color(0.97, 0.95, 0.88, 0.98)
const INK := Color(0.16, 0.14, 0.12)

var is_open: bool = false
var _hud: PlayerHUD = null
var _provider: Callable
var _panel: PanelContainer
var _title: Label
var _money: Label
var _rows: VBoxContainer
var _closed_value: int = 0
signal closed


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_hud = _find_hud()
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.custom_minimum_size = Vector2(680.0, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = PAPER
	style.set_corner_radius_all(18)
	style.set_border_width_all(3)
	style.border_color = Color(0.42, 0.34, 0.24)
	style.content_margin_left = 22.0
	style.content_margin_right = 22.0
	style.content_margin_top = 16.0
	style.content_margin_bottom = 16.0
	style.shadow_color = Color(0, 0, 0, 0.4)
	style.shadow_size = 12
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 28)
	_title.add_theme_color_override("font_color", INK)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_money = Label.new()
	_money.add_theme_font_size_override("font_size", 24)
	_money.add_theme_color_override("font_color", Color(0.2, 0.45, 0.2))
	head.add_child(_money)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, 380.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	scroll.add_child(_rows)
	var close := Button.new()
	close.text = "Close   (Esc)"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(0.0, 40.0)
	close.add_theme_font_size_override("font_size", 20)
	close.pressed.connect(close_panel)
	column.add_child(close)
	GameState.bank_changed.connect(func(_bank: int) -> void:
		if is_open:
			_rebuild())


## Shows the goods and returns when the panel is closed.
func open(title: String, provider: Callable) -> void:
	if is_open:
		return
	is_open = true
	_provider = provider
	_title.text = title
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rebuild()
	await closed


func close_panel() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	closed.emit()


func _rebuild() -> void:
	_money.text = "Bank: $%s" % _money_text(GameState.bank)
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for entry: Dictionary in _provider.call():
		_rows.add_child(_make_row(entry))


func _make_row(entry: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.92, 0.89, 0.8, 0.9)
	style.set_corner_radius_all(10)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	panel.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	var picture := TextureRect.new()
	picture.custom_minimum_size = Vector2(64.0, 64.0)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if entry.has("picture") and entry.picture != null:
		picture.texture = entry.picture
	elif entry.has("item") and entry.item != null and _hud != null:
		picture.texture = _hud.item_picture(entry.item as ItemData)
	row.add_child(picture)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(words)
	var name_label := Label.new()
	name_label.text = str(entry.get("name", "?"))
	name_label.add_theme_font_size_override("font_size", 22)
	name_label.add_theme_color_override("font_color", INK)
	words.add_child(name_label)
	var text_label := Label.new()
	text_label.text = str(entry.get("text", ""))
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.add_theme_font_size_override("font_size", 15)
	text_label.add_theme_color_override("font_color", Color(0.4, 0.36, 0.3))
	words.add_child(text_label)
	if entry.get("owned", false):
		var owned := Label.new()
		owned.text = "Owned"
		owned.add_theme_font_size_override("font_size", 20)
		owned.add_theme_color_override("font_color", Color(0.2, 0.45, 0.2))
		owned.custom_minimum_size = Vector2(120.0, 0.0)
		owned.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(owned)
		return panel
	var price: int = int(entry.get("price", 0))
	var button := Button.new()
	button.text = "Buy  $%s" % _money_text(price)
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(150.0, 44.0)
	button.add_theme_font_size_override("font_size", 20)
	button.disabled = GameState.bank < price
	button.pressed.connect(func() -> void: _buy(entry))
	row.add_child(button)
	return panel


func _buy(entry: Dictionary) -> void:
	var buy: Callable = entry.get("buy", Callable())
	var bought: bool = buy.is_valid() and bool(buy.call())
	if not bought and _hud != null:
		_hud.deny()
	if is_open:
		_rebuild()


func _input(event: InputEvent) -> void:
	if is_open and event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close_panel()


func _find_hud() -> PlayerHUD:
	var node: Node = self
	while node != null and not node is PlayerHUD:
		node = node.get_parent()
	return node as PlayerHUD


static func _money_text(amount: int) -> String:
	var digits := str(amount)
	var out := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			out += ","
		out += digits[i]
	return out
