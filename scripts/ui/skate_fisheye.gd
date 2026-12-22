class_name SkateFisheye
extends CanvasLayer
## The better the run on the board, the more the view bulges: it grows with the combo's score up to `FULL_AT` points and
## stays there, then eases off when the combo is banked or lost. It sits under the HUD, so only the world bends.

const FULL_AT := 10000.0     ## combo points at which the effect is at its most
const MOST := 0.16           ## the strength then (the middle looks about 16% bigger)
const RISE := 0.22           ## strength a second, building up
const FALL := 0.3            ## ...and dying away

## The score to show: SkateHud keeps it up to date.
var points: float = 0.0
var strength: float = 0.0
var _view: ColorRect


func _init() -> void:
	layer = -1
	_view = ColorRect.new()
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/skate_fisheye.gdshader")
	_view.material = material
	add_child(_view)
	visible = false


func _process(delta: float) -> void:
	# (the square root, so the first tricks of a run already show)
	var wanted := MOST * sqrt(clampf(points / FULL_AT, 0.0, 1.0))
	strength = move_toward(strength, wanted, (RISE if wanted > strength else FALL) * delta)
	visible = strength > 0.002
	if visible:
		(_view.material as ShaderMaterial).set_shader_parameter(&"strength", strength)
