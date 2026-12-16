@tool
class_name ApartmentFacade
extends Node3D
## Gives one apartment block its own wall colour, so the blocks round the park do not all look the same.
## The exterior itself is the `Shell` child (assets/models/buildings/apartment_shell.glb); this only repaints its
## "wall" material. Leave the colour fully transparent to keep the model's own cream.

@export var wall_color: Color = Color(0, 0, 0, 0):
	set(value):
		wall_color = value
		if is_inside_tree():
			_paint()


func _ready() -> void:
	_paint()


func _paint() -> void:
	var shell := get_node_or_null("Shell")
	if shell == null:
		return
	for node in shell.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		for i in mesh_instance.mesh.get_surface_count():
			var material := mesh_instance.mesh.surface_get_material(i) as StandardMaterial3D
			if material == null or not material.resource_name.ends_with("_wall"):
				continue
			var painted: StandardMaterial3D = null
			if wall_color.a > 0.0:
				painted = material.duplicate() as StandardMaterial3D
				painted.albedo_color = wall_color
			mesh_instance.set_surface_override_material(i, painted)
