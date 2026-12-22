class_name TourneyUI
extends CanvasLayer
## What a tournament puts on the screen: a clock at the top, a line under it (the score, or the gates taken) and, at the
## end, the table of everybody who took part.

## The table was closed.
signal closed

var _clock: Label
var _line: Label
var _hint: Label
var _table: Control = null


func _ready() -> void:
	layer = 20
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	column.offset_top = 14.0
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	_clock = _label(column, 52)
	_line = _label(column, 26)
	_hint = _label(column, 15)


static func _label(parent: Node, font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", 8)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func show_clock(text: String, line: String = "", hint: String = "", colour: Color = Color.WHITE) -> void:
	_clock.text = text
	_clock.modulate = colour
	_line.text = line
	_hint.text = hint


static func clock_text(seconds: float, tenths: bool = false) -> String:
	var whole := int(seconds)
	if tenths:
		return "%d:%02d.%d" % [whole / 60, whole % 60, int(seconds * 10.0) % 10]
	return "%d:%02d" % [whole / 60, whole % 60]


static func number(value: int) -> String:
	var text := str(value)
	var out := ""
	while text.length() > 3:
		out = "," + text.right(3) + out
		text = text.left(text.length() - 3)
	return text + out


## The final table: `rows` = [[name, result text, is you]] already in order, `prize` = what you won ("" = nothing).
func show_table(title: String, rows: Array, prize: String) -> void:
	_clock.text = ""
	_line.text = ""
	_hint.text = ""
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(holder)
	_table = holder
	var card := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.09, 0.18, 0.94)
	style.set_corner_radius_all(12)
	style.set_border_width_all(3)
	style.border_color = Color(0.96, 0.73, 0.2)
	style.set_content_margin_all(26)
	card.add_theme_stylebox_override("panel", style)
	holder.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.custom_minimum_size = Vector2(430, 0)
	card.add_child(column)
	_label(column, 32).text = title
	column.add_child(HSeparator.new())
	for i in rows.size():
		var row := HBoxContainer.new()
		column.add_child(row)
		var name_label := _label(row, 22)
		name_label.text = "%d.  %s" % [i + 1, rows[i][0]]
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var value := _label(row, 22)
		value.text = rows[i][1]
		if rows[i][2]:
			name_label.modulate = Color(1.0, 0.85, 0.3)
			value.modulate = Color(1.0, 0.85, 0.3)
	if prize != "":
		column.add_child(HSeparator.new())
		var won := _label(column, 24)
		won.text = prize
		won.modulate = Color(0.55, 1.0, 0.6)
	var done := Button.new()
	done.text = "Done"
	done.custom_minimum_size = Vector2(0, 44)
	done.pressed.connect(close_table)
	column.add_child(done)
	done.grab_focus()


func close_table() -> void:
	if _table == null:
		return
	_table.queue_free()
	_table = null
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if _table != null and event.is_action_pressed("activate"):
		get_viewport().set_input_as_handled()
		close_table()
