class_name VisionEffect
extends CanvasLayer
## What the world looks like through whatever you are wearing: one full screen rectangle with a canvas shader that
## reads the finished picture of the world and draws it again. It sits on a layer UNDER the HUD (layer 1), so the HUD,
## the phone and the menus stay as they are.

var _picture: ColorRect


func _init() -> void:
	layer = -1
	_picture = ColorRect.new()
	_picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	visible = false


## The material to see the world through (null = with your own eyes).
func show_effect(material: Material) -> void:
	_picture.material = material
	visible = material != null


## The material in use (null = none).
func current() -> Material:
	return _picture.material if visible else null
