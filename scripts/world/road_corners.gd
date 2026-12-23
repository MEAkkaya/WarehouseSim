@tool
class_name RoadCorners
extends Node3D
## The rounded corners where roads meet, and the islands of the roundabouts. A real junction is not two strips laid over each
## other: the inside corners are swept with a kerb radius (`radius`), so a turning car has room. Here every junction of
## Town/Roads gets those corners filled with asphalt. A road whose name starts with "Roundabout" is a ring, and gets a low
## island with a kerb in its middle (no collision: a mini roundabout's island can be driven over).
##
## Everything is made from the road nodes, so it follows them: at game start, when the scene opens in the editor, and with the
## "Rebuild the corners" button after moving roads. Nothing built here is saved in the scene.

@export var roads_path: NodePath = ^"../Roads"
## Kerb radius of a street corner (metres). Residential streets are built with about 4.5 to 7.5.
@export var radius: float = 6.0
## The same where a driveway leaves a road.
@export var driveway_radius: float = 3.0
@export_tool_button("Rebuild the corners") var _rebuild_button: Callable = rebuild

const ASPHALT: Material = preload("res://assets/materials/asphalt.tres")
const RING_PREFIX := "Roundabout"
## Height of the asphalt above the ground: under the road strips, so they never flicker.
const HEIGHT := 0.121
## How far a corner piece reaches in under the roads beside it.
const UNDERLAP := 0.3
## How far from a junction its roads are looked at.
const REACH := 16.0

var _holder: Node3D = null


func _ready() -> void:
	rebuild.call_deferred()


func rebuild() -> void:
	if not is_inside_tree():
		return
	if _holder != null:
		remove_child(_holder)
		_holder.queue_free()
	_holder = Node3D.new()
	_holder.name = "Built"
	add_child(_holder, false, Node.INTERNAL_MODE_BACK)   # not owned: never saved in the scene
	var roads := _collect()
	var junctions := _junctions(roads)
	var vertices := PackedVector3Array()
	for junction: Dictionary in junctions:
		for piece in _corners(roads, junction.at, driveway_radius if junction.driveway else radius):
			# (grown so it reaches under the raised road strips: edge to edge, the grass showed through the seam)
			var grown := Geometry2D.offset_polygon(piece, UNDERLAP, Geometry2D.JOIN_MITER)
			var corner: PackedVector2Array = grown[0] if not grown.is_empty() else piece
			var triangles := Geometry2D.triangulate_polygon(corner)
			for t in range(0, triangles.size() - 2, 3):
				var a: Vector2 = corner[triangles[t]]
				var b: Vector2 = corner[triangles[t + 1]]
				var c: Vector2 = corner[triangles[t + 2]]
				if (b - a).cross(c - a) < 0.0:   # front faces are clockwise seen from above
					var swap := b
					b = c
					c = swap
				for p: Vector2 in [a, b, c]:
					vertices.append(Vector3(p.x, HEIGHT, p.y))
	if not vertices.is_empty():
		_add_surface(vertices)
	for road: Dictionary in roads:
		if road.ring:
			_add_island(road.centre, road.ring_radius - road.half)


func _collect() -> Array:
	var out: Array = []
	var node := get_node_or_null(roads_path)
	if node == null:
		return out
	for child in node.get_children():
		var road := child as TownRoad
		if road == null or road.kind != TownRoad.Kind.ROAD or road.dirt:
			continue
		var line := road.get_line()
		if line.size() < 2:
			continue
		var name_text := String(road.name)
		var entry := {"line": line, "half": road.width * 0.5, "ring": name_text.begins_with(RING_PREFIX) and line.size() > 3,
				"driveway": name_text.begins_with("Driveway") or name_text.begins_with("Footpath")}
		if entry.ring:
			var middle := Vector2.ZERO
			for i in line.size() - 1:
				middle += line[i] / (line.size() - 1)
			entry["centre"] = middle
			entry["ring_radius"] = middle.distance_to(line[0])
		if not name_text.begins_with("Footpath"):
			out.append(entry)
	return out


## Where one road's end lies on another road.
func _junctions(roads: Array) -> Array:
	var out: Array = []
	for road: Dictionary in roads:
		if road.ring:
			continue
		var line: PackedVector2Array = road.line
		for end: Vector2 in [line[0], line[line.size() - 1]]:
			for other: Dictionary in roads:
				if other == road or _distance(end, other.line) > float(other.half) + 0.5:
					continue
				var known := false
				for junction: Dictionary in out:
					if (junction.at as Vector2).distance_to(end) < 6.0:
						known = true
				if not known:
					out.append({"at": end, "driveway": road.driveway})
				break
	return out


static func _distance(at: Vector2, line: PackedVector2Array) -> float:
	var best := INF
	for i in line.size() - 1:
		best = minf(best, at.distance_to(Geometry2D.get_closest_point_to_segment(at, line[i], line[i + 1])))
	return best


## The pieces to add at a junction: the roads near it are laid together, swelled by the kerb radius and shrunk back by it
## (that rounds every inside corner and leaves all else as it was), and what is new is kept.
func _corners(roads: Array, at: Vector2, kerb: float) -> Array:
	var around := _circle(at, REACH, 32)
	var shapes: Array = []
	for road: Dictionary in roads:
		if _distance(at, road.line) > float(road.half) + 8.0:
			continue
		if road.ring:
			shapes.append(_circle(road.centre, float(road.ring_radius) + float(road.half), 48))
			continue
		for part in Geometry2D.intersect_polyline_with_polygon(road.line, around):
			if part.size() < 2:
				continue
			for polygon in Geometry2D.offset_polyline(part, road.half, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
				if not Geometry2D.is_polygon_clockwise(polygon):
					shapes.append(polygon)
	var out: Array = []
	for ground: PackedVector2Array in _united(shapes):
		for swelled in Geometry2D.offset_polygon(ground, kerb, Geometry2D.JOIN_ROUND):
			if Geometry2D.is_polygon_clockwise(swelled):
				continue
			for shrunk in Geometry2D.offset_polygon(swelled, -kerb, Geometry2D.JOIN_ROUND):
				if Geometry2D.is_polygon_clockwise(shrunk):
					continue
				for piece in Geometry2D.clip_polygons(shrunk, ground):
					if piece.size() < 3 or Geometry2D.is_polygon_clockwise(piece):
						continue
					var middle := Vector2.ZERO
					for p: Vector2 in piece:
						middle += p / piece.size()
					if middle.distance_to(at) < 13.0 and _area(piece) > 0.4:
						out.append(piece)
	return out


static func _united(shapes: Array) -> Array:
	var done: Array = []
	for shape: PackedVector2Array in shapes:
		var grown := shape
		var rest: Array = []
		for other: PackedVector2Array in done:
			var outers: Array = []
			for part in Geometry2D.merge_polygons(grown, other):
				if not Geometry2D.is_polygon_clockwise(part):
					outers.append(part)
			if outers.size() == 1:
				grown = outers[0]
			else:
				rest.append(other)
		rest.append(grown)
		done = rest
	return done


static func _circle(centre: Vector2, size: float, points: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points:
		out.append(centre + Vector2.from_angle(TAU * i / points) * size)
	return out


static func _area(polygon: PackedVector2Array) -> float:
	var sum := 0.0
	for i in polygon.size():
		sum += polygon[i].cross(polygon[(i + 1) % polygon.size()])
	return absf(sum) * 0.5


func _add_surface(vertices: PackedVector3Array) -> void:
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	for v in vertices:
		normals.append(Vector3.UP)
		uvs.append(Vector2(v.x, v.z) * 0.25)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var view := MeshInstance3D.new()
	view.name = "Corners"
	view.mesh = mesh
	view.material_override = ASPHALT
	view.layers = TownRoad.ROAD_LAYER
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holder.add_child(view)


func _add_island(centre: Vector2, size: float) -> void:
	var kerb := TorusMesh.new()
	kerb.inner_radius = size - 0.45
	kerb.outer_radius = size - 0.05
	kerb.rings = 48
	kerb.ring_segments = 8
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.66, 0.65, 0.62)
	stone.roughness = 0.95
	_add_part("Kerb", kerb, stone, Vector3(centre.x, HEIGHT + 0.02, centre.y), Vector3(1.0, 0.6, 1.0))
	var soil := CylinderMesh.new()
	soil.top_radius = size - 0.6
	soil.bottom_radius = size - 0.35
	soil.height = 0.1
	soil.radial_segments = 48
	soil.rings = 0
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.3, 0.45, 0.2)
	grass.roughness = 1.0
	_add_part("Grass", soil, grass, Vector3(centre.x, HEIGHT + 0.05, centre.y), Vector3.ONE)


func _add_part(part_name: String, mesh: Mesh, material: Material, at: Vector3, stretch: Vector3) -> void:
	var view := MeshInstance3D.new()
	view.name = part_name
	view.mesh = mesh
	view.material_override = material
	view.position = at
	view.scale = stretch
	_holder.add_child(view)
