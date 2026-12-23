@tool
class_name TownRoad
extends Path3D
## A road or a railway you can see and edit in the editor: a Path3D (drag its points in the
## 3D view, add points with Ctrl+click) that draws a flat strip along the line, `width`
## metres wide. Only the x/z of the points count (the strip lies on the ground: put the node
## at the ground's height, y = 0.09, with the points at y = 0).
##
## The game reads these nodes at start (TownLayout.scan): the neighbourhood's houses keep
## off them, the map draws them. (The sidewalks are nodes of their own: Town/Sidewalks, see Sidewalk.)
##
## The road is smooth: `smoothing` rounds every corner of the line with a curve (the points stay
## where you put them, only the corners are cut), and the surface is ONE flat strip mesh (no
## boxes, no seams). Sidewalks are separate nodes (Sidewalk).
##
## A `@tool` script, so the strip also shows in the editor. Keep it free of anything that
## needs the game (autoloads and so on).

enum Kind { ROAD, RAIL }

@export var kind: Kind = Kind.ROAD:
	set(value):
		kind = value
		_refresh()
## Width of the strip in metres (the ballast bed for a railway).
@export var width: float = 7.0:
	set(value):
		width = value
		_refresh()
## Tarmac lies this much higher than `lift` alone: a few millimetres above the grass let it show through at a distance.
const ASPHALT_RAISE := 0.03

## How far the road's top lies above the ground (so crossing roads do not flicker). Tarmac adds ASPHALT_RAISE.
@export var lift: float = 0.012:
	set(value):
		lift = value
		_refresh()

## A dirt track instead of tarmac: sandy colour with the cracked-mud normal map (the roads round the
## farms). Turn off the lamps / centre line for these.
@export var dirt: bool = false:
	set(value):
		dirt = value
		_refresh()

## How much of a corner is rounded off: the longest stretch (metres) on each side of a point that
## becomes part of the curve. Bigger = wider, softer bends (it never takes more than half of a
## segment). 0 = sharp corners.
@export var smoothing: float = 12.0:
	set(value):
		smoothing = value
		_refresh()
## Radius of the bends, to the middle of the road (metres): when set, every corner of the line is a real circular arc of this
## radius (cut short only when the next point is too close). Town streets want 15 or more, about what a 25 km/h street is
## built to. 0 = the softer `smoothing` curve instead.
@export var bend_radius: float = 0.0:
	set(value):
		bend_radius = value
		_refresh()
## Planting and street things keep a sidewalk's width clear beside this road (the sidewalks themselves are the Sidewalk nodes).
@export var sidewalks: bool = true

## What the game adds along this road (StreetFurniture; they show only in the game).
## Street lamps, alternating sides.
@export var street_lamps: bool = true
## Utility poles with cables between them (one side of the road).
@export var utility_poles: bool = false
## A dashed line down the middle.
@export var center_line: bool = true
## Steel guard rails along both sides (for a road without sidewalks, like the highway). RoadSide builds them.
@export var guard_rails: bool = false
## Painted parking bays at the edge of the road (left / right when walking along the road
## from its first point to its last).
@export_enum("None", "Left", "Right", "Both") var parking: int = 0

const ROAD_COLOR := Color(0.27, 0.27, 0.3)
## Road surfaces use the asphalt material and lie on visual layer 2, so the road decals
## (tire marks, cracks, manholes) land on the road only (see RoadBlock.ROAD_LAYER).
const ASPHALT: Material = preload("res://assets/materials/asphalt.tres")
const ROAD_LAYER := 2
const DIRT_COLOR := Color(0.74, 0.62, 0.42)
static var _dirt_material: StandardMaterial3D = null
const BALLAST_COLOR := Color(0.42, 0.4, 0.38)
const STEEL_COLOR := Color(0.12, 0.12, 0.14)

static var _unit_box: BoxMesh = null
static var _materials: Dictionary = {}

var _pieces: Node3D = null


func _ready() -> void:
	curve_changed.connect(_refresh)
	_refresh()


## The line in world x/z. A road returns its SMOOTHED centre line (what is drawn), a railway
## the points as they are.
func get_line() -> PackedVector2Array:
	var line := PackedVector2Array()
	if curve == null:
		return line
	for p in _local_line():
		var w := global_transform * Vector3(p.x, 0.0, p.y)
		line.append(Vector2(w.x, w.z))
	return line


## The centre line in the node's own space (x, z), corners rounded for roads.
func _local_line() -> PackedVector2Array:
	var line := PackedVector2Array()
	if curve == null:
		return line
	for i in curve.point_count:
		var p := curve.get_point_position(i)
		line.append(Vector2(p.x, p.z))
	if kind == Kind.ROAD and bend_radius > 0.0:
		return arc_polyline(line, bend_radius)
	if kind == Kind.ROAD and smoothing > 0.0:
		return smooth_polyline(line, smoothing)
	return line


## Every inner corner of a polyline as a circular arc of `radius`, the straights touching it. A corner gets less when a
## neighbouring point is too close for the whole arc (half the way to it, the whole way to an end of the line).
static func arc_polyline(points: PackedVector2Array, radius: float) -> PackedVector2Array:
	var count := points.size()
	if count < 3 or radius <= 0.0:
		return points
	var out := PackedVector2Array([points[0]])
	for i in range(1, count - 1):
		var corner := points[i]
		var len_in := corner.distance_to(points[i - 1])
		var len_out := corner.distance_to(points[i + 1])
		if len_in < 0.01 or len_out < 0.01:
			continue
		var d_in := (corner - points[i - 1]) / len_in
		var d_out := (points[i + 1] - corner) / len_out
		var turn := d_in.angle_to(d_out)
		if absf(turn) < 0.03:
			out.append(corner)
			continue
		var t := minf(radius * tan(absf(turn) * 0.5), minf(len_in if i == 1 else len_in * 0.5, len_out if i == count - 2 else len_out * 0.5))
		var r := t / tan(absf(turn) * 0.5)
		var start := corner - d_in * t
		var centre := start + Vector2(-d_in.y, d_in.x) * signf(turn) * r
		var from := (start - centre).angle()
		var steps := maxi(2, ceili(absf(turn) / deg_to_rad(6.0)))
		for s in steps + 1:
			var point := centre + Vector2.from_angle(from + turn * float(s) / float(steps)) * r
			if point.distance_to(out[out.size() - 1]) > 0.15:
				out.append(point)
	if points[count - 1].distance_to(out[out.size() - 1]) > 0.15:
		out.append(points[count - 1])
	else:
		out[out.size() - 1] = points[count - 1]
	return out


## Rounds the corners of a polyline: every inner point P becomes a quadratic curve that starts
## `t` metres before P and ends `t` metres after it (t = `max_tangent`, at most half of each
## neighbouring segment, so the curves of two neighbours never overlap). The ends stay put.
static func smooth_polyline(points: PackedVector2Array, max_tangent: float) -> PackedVector2Array:
	var count := points.size()
	if count < 3 or max_tangent <= 0.0:
		return points
	var out := PackedVector2Array()
	out.append(points[0])
	for i in range(1, count - 1):
		var corner := points[i]
		var to_corner := corner - points[i - 1]
		var from_corner := points[i + 1] - corner
		var len_in := to_corner.length()
		var len_out := from_corner.length()
		if len_in < 0.01 or len_out < 0.01:
			continue
		var d_in := to_corner / len_in
		var d_out := from_corner / len_out
		var turn := acos(clampf(d_in.dot(d_out), -1.0, 1.0))
		if turn < 0.02:
			out.append(corner)
			continue
		var t := minf(max_tangent, minf(len_in, len_out) * 0.5)
		var start := corner - d_in * t
		var finish := corner + d_out * t
		var steps := clampi(int(ceil(turn / 0.17)), 2, 12)
		for s in steps + 1:
			var u := float(s) / float(steps)
			out.append(start * ((1.0 - u) * (1.0 - u)) + corner * (2.0 * (1.0 - u) * u) + finish * (u * u))
	out.append(points[count - 1])
	return out


func _refresh() -> void:
	if not is_node_ready():
		return
	if _pieces != null:
		remove_child(_pieces)
		_pieces.queue_free()
	_pieces = Node3D.new()
	_pieces.name = "Strip"
	add_child(_pieces, false, Node.INTERNAL_MODE_BACK)   # not owned: never saved in the scene
	if curve == null or curve.point_count < 2:
		return
	if kind == Kind.ROAD:
		_build_surface(_local_line())
		return
	for i in curve.point_count - 1:
		var a := curve.get_point_position(i)
		var b := curve.get_point_position(i + 1)
		var a2 := Vector2(a.x, a.z)
		var b2 := Vector2(b.x, b.z)
		var yaw := atan2(-(b2.y - a2.y), b2.x - a2.x)
		var middle := (a2 + b2) / 2.0
		var length := a2.distance_to(b2)
		var bed := length + 3.0
		_piece(Vector3(middle.x, 0.05 + float(i % 3) * 0.0006, middle.y), Vector3(bed, 0.3, width), yaw, BALLAST_COLOR)
		for side: float in [-0.72, 0.72]:
			var offset := Vector2(-sin(yaw), -cos(yaw)) * side
			_piece(Vector3(middle.x + offset.x, 0.28, middle.y + offset.y), Vector3(bed, 0.14, 0.14), yaw, STEEL_COLOR)


## The height of the road's top above the ground.
func surface_lift() -> float:
	return lift if dirt else lift + ASPHALT_RAISE


## The road surface: ONE flat strip (top face only) along the smoothed line at height `surface_lift()`, with a
## round cap at both ends (an end that lies inside another road is hidden by it). No box sides, so
## roads of different `lift` lie over each other without seams or dark lines.
func _build_surface(line: PackedVector2Array) -> void:
	var count := line.size()
	if count < 2:
		return
	var half := width * 0.5
	var top := surface_lift()
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in count:
		var d_in := Vector2.ZERO
		var d_out := Vector2.ZERO
		if i > 0:
			d_in = (line[i] - line[i - 1]).normalized()
		if i < count - 1:
			d_out = (line[i + 1] - line[i]).normalized()
		if d_in == Vector2.ZERO:
			d_in = d_out
		if d_out == Vector2.ZERO:
			d_out = d_in
		var side := (d_in + d_out).normalized()
		var normal := Vector2(-side.y, side.x)
		var stretch := 1.0 / maxf(0.4, normal.dot(Vector2(-d_in.y, d_in.x)))   # widen the inside of a bend
		left.append(line[i] + normal * half * stretch)
		right.append(line[i] - normal * half * stretch)
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in count:
		verts.append(Vector3(left[i].x, top, left[i].y))
		verts.append(Vector3(right[i].x, top, right[i].y))
	for i in count - 1:
		var l0 := i * 2
		var r0 := i * 2 + 1
		var l1 := i * 2 + 2
		var r1 := i * 2 + 3
		_add_triangle(verts, indices, l0, r0, l1)
		_add_triangle(verts, indices, r0, r1, l1)
	for end in 2:
		var centre := line[0] if end == 0 else line[count - 1]
		var outward := (line[0] - line[1]).normalized() if end == 0 else (line[count - 1] - line[count - 2]).normalized()
		var first := verts.size()
		verts.append(Vector3(centre.x, top, centre.y))
		var steps := 8
		for s in steps + 1:
			var angle := -PI * 0.5 + PI * float(s) / float(steps)
			var dir := outward.rotated(angle)
			verts.append(Vector3(centre.x + dir.x * half, top, centre.y + dir.y * half))
		for s in steps:
			_add_triangle(verts, indices, first, first + 1 + s, first + 2 + s)
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	for v in verts:
		normals.append(Vector3.UP)
		uvs.append(Vector2(v.x, v.z) * 0.25)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var view := MeshInstance3D.new()
	view.name = "Surface"
	view.mesh = mesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if dirt:
		view.material_override = _get_dirt_material()
	else:
		view.material_override = ASPHALT
		view.layers = ROAD_LAYER
	_pieces.add_child(view)


## Adds a triangle that faces UP (Godot's front faces are clockwise), whatever order the corners come in.
static func _add_triangle(verts: PackedVector3Array, indices: PackedInt32Array, a: int, b: int, c: int) -> void:
	if Plane(verts[a], verts[b], verts[c]).normal.y < 0.0:
		var swap := b
		b = c
		c = swap
	indices.append(a)
	indices.append(b)
	indices.append(c)


## A box of the railway (ballast bed, rails).
func _piece(at: Vector3, size: Vector3, yaw: float, color: Color) -> void:
	if _unit_box == null:
		_unit_box = BoxMesh.new()
		_unit_box.size = Vector3.ONE
	if not _materials.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		_materials[color] = material
	var piece := MeshInstance3D.new()
	piece.mesh = _unit_box
	piece.material_override = _materials[color]
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.scale = size
	piece.position = at
	piece.rotation.y = yaw
	_pieces.add_child(piece)


static func _get_dirt_material() -> StandardMaterial3D:
	if _dirt_material == null:
		_dirt_material = StandardMaterial3D.new()
		_dirt_material.albedo_color = DIRT_COLOR
		_dirt_material.roughness = 1.0
		TerrainDetail.apply_mud(_dirt_material)
	return _dirt_material
