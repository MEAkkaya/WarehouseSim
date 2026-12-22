class_name RockCliff
extends Node3D
## A cliff standing in the town (the nodes under `Town/Cliffs`): the model (child `Model`) and anything put on it. Move,
## turn or resize it in the editor and the rest follows. At start this gives the model its grass and rock, makes it solid
## (the exact shape, so a slope can be driven) and takes away the hand-placed trees that would grow through it. The
## TownBuilder keeps boulders and scattered trees and bushes out of it, and off the spots marked with a Marker3D child
## (`footprint_rects`): put markers along a way that has to stay open.

const GRASS_COLOR := Color(0.36, 0.52, 0.32)   ## the same as the town's ground
const ROCK_COLOR := Color(0.43, 0.37, 0.31)
const TREE_REACH := 1.6                        ## how close to the cliff a tree may stand (metres)
const CELL := 3.0                              ## how finely the footprint is described
const MARKER_CLEAR := 4.0                      ## half the side of the square kept clear at each marker

static var _grass: StandardMaterial3D = null
static var _rock: StandardMaterial3D = null

var _faces := PackedVector3Array()             ## the model's triangles in world space
var _bounds := Rect2()                         ## round all of them (x, z)


func _ready() -> void:
	var model := get_node_or_null("Model")
	if model == null:
		return
	_make_materials()
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		for surface in instance.mesh.get_surface_count():
			var own := instance.mesh.surface_get_material(surface)
			var is_grass := own != null and own.resource_name.begins_with("Grass")
			instance.set_surface_override_material(surface, _grass if is_grass else _rock)
		var to_world := instance.global_transform
		for point in instance.mesh.get_faces():
			_faces.append(to_world * point)
	if not _faces.is_empty():
		_bounds = Rect2(_flat(0), Vector2.ZERO)
		for i in _faces.size():
			_bounds = _bounds.expand(_flat(i))
	_make_solid()
	_clear_trees()


static func _make_materials() -> void:
	if _grass != null:
		return
	_grass = StandardMaterial3D.new()
	_grass.roughness = 1.0
	TerrainDetail.apply_grass(_grass)
	_grass.albedo_color = GRASS_COLOR
	_rock = StandardMaterial3D.new()
	_rock.albedo_color = ROCK_COLOR
	_rock.roughness = 1.0
	TerrainDetail.apply_rock(_rock)


## One static body with the model's own triangles. (Built in world space: a scaled collision shape does not behave.)
func _make_solid() -> void:
	var body := StaticBody3D.new()
	body.name = "Solid"
	body.top_level = true
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(_faces)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	body.global_transform = Transform3D.IDENTITY


func _clear_trees() -> void:
	var town: Node = get_parent()
	while town != null and town.name != &"Town":
		town = town.get_parent()
	var trees := town.get_node_or_null("Trees") if town != null else null
	if trees == null:
		return
	for node in trees.get_children():
		var tree := node as Node3D
		if tree != null and covers(Vector2(tree.global_position.x, tree.global_position.z), TREE_REACH):
			tree.queue_free()


## Is the cliff over (or within `reach` metres of) this spot (x, z)?
func covers(spot: Vector2, reach: float = 0.0) -> bool:
	if not _bounds.grow(reach).has_point(spot):
		return false
	var tries: Array[Vector2] = [Vector2.ZERO]
	if reach > 0.0:
		tries.append_array([Vector2(reach, 0), Vector2(-reach, 0), Vector2(0, reach), Vector2(0, -reach)])
	for offset in tries:
		var at := spot + offset
		for i in range(0, _faces.size(), 3):
			if Geometry2D.point_is_inside_triangle(at, _flat(i), _flat(i + 1), _flat(i + 2)):
				return true
	return false


## The ground it stands on, as rectangles (x, z): one per run of CELL-sized squares.
func footprint_rects() -> Array[Rect2]:
	var cells := {}   # row -> {column: true}
	for i in range(0, _faces.size(), 3):
		var a := _flat(i)
		var b := _flat(i + 1)
		var c := _flat(i + 2)
		var low := a.min(b).min(c)
		var high := a.max(b).max(c)
		for row in range(floori(low.y / CELL), floori(high.y / CELL) + 1):
			for column in range(floori(low.x / CELL), floori(high.x / CELL) + 1):
				var middle := (Vector2(column, row) + Vector2(0.5, 0.5)) * CELL
				if Geometry2D.point_is_inside_triangle(middle, a, b, c):
					if not cells.has(row):
						cells[row] = {}
					cells[row][column] = true
	var rects: Array[Rect2] = []
	for row: int in cells:
		var columns: Array = (cells[row] as Dictionary).keys()
		columns.sort()
		var from: int = columns[0]
		for k in columns.size():
			if k == columns.size() - 1 or columns[k + 1] != columns[k] + 1:
				rects.append(Rect2(from * CELL, row * CELL, (columns[k] - from + 1) * CELL, CELL))
				if k < columns.size() - 1:
					from = columns[k + 1]
	for child in get_children():
		if child is Marker3D:
			var at := Vector2((child as Marker3D).global_position.x, (child as Marker3D).global_position.z)
			rects.append(Rect2(at - Vector2.ONE * MARKER_CLEAR, Vector2.ONE * MARKER_CLEAR * 2.0))
	return rects


func _flat(i: int) -> Vector2:
	return Vector2(_faces[i].x, _faces[i].z)
