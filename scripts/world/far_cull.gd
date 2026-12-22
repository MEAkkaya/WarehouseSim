class_name FarCull
extends Node3D
## A holder for many small hand-placed things (street dressing): past `distance` metres their meshes are not drawn.

@export var distance: float = 90.0


func _ready() -> void:
	for node in find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		if geometry.visibility_range_end <= 0.0:
			geometry.visibility_range_end = distance
