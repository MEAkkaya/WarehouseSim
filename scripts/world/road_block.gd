@tool
class_name RoadBlock
extends Node3D
## One chainable piece of road (a straight, a corner, a curve). Every piece is a flat strip
## `ROAD_WIDTH` metres wide whose start edge lies on local z = 0 (its middle at
## `start_point`) and whose road runs towards -Z. At the far end the road leaves through
## the middle of the end edge, `end_point`, turned by `end_turn_degrees` (positive = to the
## left, negative = to the right). Because every end is exactly as wide as every start, any
## end fits any start flush: place the next piece with `snap_after(previous)`.
##
## `mirrored` flips the piece sideways (a right corner becomes a left corner) without
## needing a second model.
##
## The asphalt material is applied to the model from here, so the .glb files stay plain
## geometry (no material, no texture baking).

const ROAD_WIDTH := 6.0
const ASPHALT: Material = preload("res://assets/materials/asphalt.tres")

## Middle of the start edge, in the piece's own space (before mirroring).
@export var start_point := Vector3(3.0, 0.0, 0.0)
## Middle of the end edge (before mirroring).
@export var end_point := Vector3(3.0, 0.0, -6.0)
## How far the road turns between start and end, in degrees (positive = left).
@export var end_turn_degrees: float = 0.0
@export var mirrored: bool = false:
	set(value):
		mirrored = value
		_rebuild()
## The Material every mesh of the piece gets. Leave empty for the shared asphalt.
@export var material: Material = null:
	set(value):
		material = value
		_rebuild()

@export_tool_button("Snap to previous piece") var _snap_button: Callable = _snap_to_previous_sibling


## The road surface lies on this visual layer (layer 2), so road decals (tire marks, cracks,
## manholes: cull mask = 2) paint the road only, never the grass, the sidewalks or the people.
const ROAD_LAYER := 2

static var _mirror_cache: Dictionary = {}

var _view: Node3D = null


func _ready() -> void:
	_rebuild()


## Where the road enters the piece, as a transform in the piece's own space: the origin is the
## middle of the start edge, and -Z points into the piece (the way the traffic goes).
func start_transform() -> Transform3D:
	return Transform3D(Basis.IDENTITY, _mirror_point(start_point))


## Where the road leaves the piece, in the piece's own space: -Z points out of the piece.
func end_transform() -> Transform3D:
	var turn := -end_turn_degrees if mirrored else end_turn_degrees
	return Transform3D(Basis(Vector3.UP, deg_to_rad(turn)), _mirror_point(end_point))


## Moves this piece so its start sits exactly on the end of `previous` (and points the same way).
## Keeps this piece's own scale; use `mirrored` to flip it.
func snap_after(previous: RoadBlock) -> void:
	var wanted := previous.global_transform * previous.end_transform()
	var own := start_transform()
	var placed := wanted * own.affine_inverse()
	global_position = placed.origin
	global_basis = placed.basis


func _mirror_point(p: Vector3) -> Vector3:
	return Vector3(-p.x, p.y, p.z) if mirrored else p


## The .glb in the child "Model" only supplies the geometry. What you see is a copy the script
## builds (a hidden helper node, never saved in the scene): that way the mesh can be mirrored,
## given the asphalt and put on the road layer without changing the model or the scene file.
func _rebuild() -> void:
	if not is_node_ready():
		return
	if _view != null:
		remove_child(_view)
		_view.free()
		_view = null
	var model := get_node_or_null("Model") as Node3D
	if model == null:
		return
	model.visible = false
	_view = Node3D.new()
	_view.name = "Surface"
	add_child(_view, false, Node.INTERNAL_MODE_BACK)
	for found: Node in model.find_children("*", "MeshInstance3D", true, false):
		var source := found as MeshInstance3D
		var copy := MeshInstance3D.new()
		copy.mesh = _mirrored(source.mesh) if mirrored else source.mesh
		copy.transform = _relative_transform(source, self)
		copy.material_override = material if material != null else ASPHALT
		copy.layers = ROAD_LAYER
		copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_view.add_child(copy)


static func _relative_transform(node: Node3D, up_to: Node) -> Transform3D:
	var result := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != up_to:
		result = (current as Node3D).transform * result
		current = current.get_parent()
	return result


## The mesh flipped sideways (x -> -x) with the triangle order reversed, so it still faces up.
static func _mirrored(source: Mesh) -> Mesh:
	if _mirror_cache.has(source):
		return _mirror_cache[source]
	var result := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in vertices.size():
			vertices[i].x = -vertices[i].x
		arrays[Mesh.ARRAY_VERTEX] = vertices
		if arrays[Mesh.ARRAY_NORMAL] != null:
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for i in normals.size():
				normals[i].x = -normals[i].x
			arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = null
		if arrays[Mesh.ARRAY_INDEX] != null:
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for i in range(0, indices.size() - 2, 3):
				var swap := indices[i + 1]
				indices[i + 1] = indices[i + 2]
				indices[i + 2] = swap
			arrays[Mesh.ARRAY_INDEX] = indices
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mirror_cache[source] = result
	return result


func _snap_to_previous_sibling() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var previous: RoadBlock = null
	for i in range(get_index() - 1, -1, -1):
		previous = parent.get_child(i) as RoadBlock
		if previous != null:
			break
	if previous != null:
		snap_after(previous)
