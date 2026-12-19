class_name DeliveryGuide
extends Node
## The screen part of a "get there in time" job (the pizza deliveries): the clock in the middle at the top with what the
## order pays if you handed it over this second, and a 3D arrow floating under it that turns towards the target like in
## the old driving games. The arrow points straight at the place, NOT along the roads.
## The job (PizzaCook) owns the numbers and calls `show_order`/`show_return`/`hide_guide`/`update_order`; this only draws.

const ARROW_SCENE := "res://assets/models/props/nav_arrow.glb"
const ARROW_OFFSET := Vector3(0.0, 0.72, -2.5)   ## where the arrow floats, in the camera's space (top middle, under the clock)
const ARROW_SCALE := 0.42
const ARROW_TILT := 55.0                          ## degrees: the arrow's top leans towards the viewer so it reads from the side

const COLOR_EARLY := Color(0.55, 1.0, 0.55)
const COLOR_LATE := Color(1.0, 0.4, 0.35)
const COLOR_ORDER := Color(1.0, 0.62, 0.15)
const COLOR_RETURN := Color(0.4, 0.9, 0.45)

var _layer: CanvasLayer
var _box: VBoxContainer
var _clock: Label
var _pay: Label
var _distance: Label
var _arrow: Node3D
var _arrow_fill: Array[StandardMaterial3D] = []
var _target: Vector3 = Vector3.ZERO
var _active: bool = false


func _ready() -> void:
	process_priority = 100                           # after the player has moved the camera this frame
	_build_screen()
	_build_arrow()
	hide_guide()


## An order is on: the target, the clock (seconds left, negative = late) and the pay if handed over now.
func show_order(target: Vector3) -> void:
	_target = target
	_set_active(true, COLOR_ORDER)


## Back to the pizzeria: only the arrow and the distance, no clock.
func show_return(target: Vector3) -> void:
	_target = target
	_set_active(true, COLOR_RETURN)
	_clock.visible = false
	_pay.visible = false


func hide_guide() -> void:
	_set_active(false, COLOR_ORDER)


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


func _set_active(on: bool, colour: Color) -> void:
	_active = on
	_layer.visible = on
	_arrow.visible = on
	for material in _arrow_fill:
		material.albedo_color = colour


func _process(_delta: float) -> void:
	if not _active:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var to_target := _target - camera.global_position
	var flat := Vector2(to_target.x, to_target.z)
	_distance.text = "%d m" % roundi(flat.length())
	if flat.length() < 0.5:
		return
	var yaw := atan2(-to_target.x, -to_target.z)
	var right := camera.global_basis.x.normalized()
	var pulse := 1.0 + 0.06 * sin(Time.get_ticks_msec() * 0.006)
	_arrow.global_position = camera.global_transform * ARROW_OFFSET
	_arrow.global_basis = (Basis(right, deg_to_rad(ARROW_TILT)) * Basis(Vector3.UP, yaw)).scaled(Vector3.ONE * ARROW_SCALE * pulse)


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
	_distance = _make_label(18)
	_distance.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))


func _make_label(size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", maxi(4, size / 6))
	_box.add_child(label)
	return label


## The arrow model drawn on top of everything (no depth test, no lighting), the face colour set by the job.
func _build_arrow() -> void:
	_arrow = (load(ARROW_SCENE) as PackedScene).instantiate() as Node3D
	_arrow.top_level = true
	add_child(_arrow)
	for node in _arrow.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for surface in mesh_node.mesh.get_surface_count():
			var source := mesh_node.mesh.surface_get_material(surface) as BaseMaterial3D
			var material := StandardMaterial3D.new()
			if source != null:
				material.albedo_color = source.albedo_color
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.no_depth_test = true
			material.render_priority = 20
			mesh_node.set_surface_override_material(surface, material)
			if source != null and String(source.resource_name).contains("fill"):
				_arrow_fill.append(material)
