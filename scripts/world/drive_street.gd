@tool
class_name DriveStreet
extends Node3D
## A street as the TRAFFIC sees it: a chain of nodes (the Marker3D children, in order). The cars, the ambulance and the people who
## walk along the roads find their way along these, from one node to the next in a straight line: they are not tied to the road
## meshes, so a street can run across grass, a field or a forest, wherever you put nodes. Move a road, and move its nodes.
##
## To edit: drag the nodes in the 3D view; add one with Ctrl+D on a node (its place in the chain is its place in the tree, drag it up
## or down in the scene dock). The orange line shows the chain. The end of a street joins the nearest other street within
## `join_distance` (a T-junction): that is where a car may change street. Nothing here is drawn in the game.
## Only the x/z of the nodes count; keep them a bit above the ground (y 0.3) so they are easy to click.
##
## A name that starts with "Roundabout" (or `ring`) is a closed ring driven anticlockwise on the map, in the order of its nodes.

## How wide the road is for the cars on it: they keep to a lane 22% of it to the right of the line.
@export var width: float = 6.5
## Cars may park beside it (only where the pavement runs on both sides and the place is free: see Traffic.parking_slot_ok).
@export var sidewalk: bool = true
## A closed loop: the last node joins the first.
@export var ring: bool = false
## The two ends of this street join the nearest other street if it is this close (m): a long jump joins two streets across a field.
@export var join_distance: float = 7.0

var _line: MeshInstance3D = null
var _last_hash: int = 0


## The chain as x/z points (a ring comes back to its first point).
func get_line() -> PackedVector2Array:
	var line := PackedVector2Array()
	for node in get_children():
		var marker := node as Node3D
		if marker != null:
			line.append(Vector2(marker.global_position.x, marker.global_position.z))
	if is_ring() and line.size() > 2:
		line.append(line[0])
	return line


func is_ring() -> bool:
	return ring or String(name).begins_with("Roundabout")


func _ready() -> void:
	if Engine.is_editor_hint():
		_line = MeshInstance3D.new()
		_line.name = "ChainLine"
		_line.mesh = ImmediateMesh.new()
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(1.0, 0.55, 0.1)
		material.no_depth_test = true
		_line.material_override = material
		add_child(_line, false, Node.INTERNAL_MODE_FRONT)   # (internal: never saved with the scene)
		set_process(true)
	else:
		set_process(false)


func _process(_delta: float) -> void:
	if _line == null:
		return
	var points: Array[Vector3] = []
	var h := 0
	for node in get_children():
		var marker := node as Node3D
		if marker != null and marker != _line:
			points.append(marker.global_position)
			h = hash([h, marker.global_position])
	if is_ring() and points.size() > 2:
		points.append(points[0])
	if h == _last_hash:
		return
	_last_hash = h
	var mesh := _line.mesh as ImmediateMesh
	mesh.clear_surfaces()
	if points.size() < 2:
		return
	mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for p in points:
		mesh.surface_add_vertex(_line.to_local(p))
	mesh.surface_end()
