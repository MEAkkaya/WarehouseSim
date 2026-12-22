class_name NearOnly
extends Node3D
## A holder for detail that only matters close by (a shop's fittings, posters, wear): everything drawn under it is
## left out once the camera is further than `distance` from it. Costs nothing per frame.

## Metres from the camera to the thing itself.
@export var distance: float = 32.0
## Metres of slack before it pops in or out again.
@export var slack: float = 2.0
## Off for things under a roof: the sun cannot reach them, so drawing their shadows is wasted work.
@export var casts_shadows: bool = true


func _ready() -> void:
	# (after the children: shop stands have put out their goods and tags by now)
	for node in find_children("*", "GeometryInstance3D", true, false):
		var drawn := node as GeometryInstance3D
		drawn.visibility_range_end = distance
		drawn.visibility_range_end_margin = slack
		if not casts_shadows:
			drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
