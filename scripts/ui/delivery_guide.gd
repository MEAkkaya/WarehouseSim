class_name DeliveryGuide
extends Node
## The screen part of a "get there in time" job (the pizza deliveries): the clock in the middle at the top with what the
## order pays if you handed it over this second. The 3D arrow under it is the game's shared one (see Navigation): this just
## gives it the job's target. The arrow points straight at the place, NOT along the roads.
## The job (PizzaCook) owns the numbers and calls `show_order`/`show_return`/`hide_guide`/`update_order`; this only draws.

const POINT := &"delivery"

const COLOR_EARLY := Color(0.55, 1.0, 0.55)
const COLOR_LATE := Color(1.0, 0.4, 0.35)
const COLOR_ORDER := Color(1.0, 0.62, 0.15)
const COLOR_RETURN := Color(0.4, 0.9, 0.45)

var _layer: CanvasLayer
var _box: VBoxContainer
var _clock: Label
var _pay: Label


func _ready() -> void:
	_build_screen()
	hide_guide()


func _exit_tree() -> void:
	Navigation.clear_point(POINT)


## An order is on: the target (in front of the customer's door: the ring of its beacon is where the pizza has to lie).
func show_order(target: Vector3) -> void:
	Navigation.set_point(POINT, target, Navigation.Importance.JOB, COLOR_ORDER, "Delivery", 0.4)
	_layer.visible = true


## Back to the pizzeria: the arrow, the distance and the money that waits there; no clock.
func show_return(target: Vector3, pay: int) -> void:
	Navigation.set_point(POINT, target, Navigation.Importance.JOB, COLOR_RETURN, "Pizzeria")
	_layer.visible = true
	_clock.visible = false
	_pay.visible = true
	_pay.text = "$%d" % pay
	_pay.add_theme_color_override("font_color", COLOR_EARLY)


func hide_guide() -> void:
	Navigation.clear_point(POINT)
	_layer.visible = false


## Every frame while an order is on.
func update_order(time_left: float, pay: int) -> void:
	_clock.visible = true
	_pay.visible = true
	var late := time_left < 0.0
	_clock.text = ("-" if late else "") + _clock_text(absf(time_left))
	_pay.text = "$%d" % pay
	var tint := COLOR_LATE if late else COLOR_EARLY
	_clock.add_theme_color_override("font_color", tint)
	_pay.add_theme_color_override("font_color", tint)


func _clock_text(seconds: float) -> String:
	var whole := maxi(0, int(seconds))
	return "%d:%02d" % [whole / 60, whole % 60]


# ---------------------------------------------------------------------------------------------------- building
func _build_screen() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 4
	add_child(_layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(root)
	_box = VBoxContainer.new()
	_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_box.offset_top = 18.0
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", -4)
	root.add_child(_box)
	_clock = _make_label(46)
	_pay = _make_label(30)


func _make_label(size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", maxi(4, size / 6))
	_box.add_child(label)
	return label
