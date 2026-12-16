@tool
class_name TownSidewalks
extends Node3D
## The sidewalks of the whole town, made from the roads (Town/Roads): a 2 m wide strip with a kerb along
## both sides of every road that has `sidewalks` on. It replaces the 589 hand-placed tiles.
##
## How it works (all 2D, on the ground plan):
##   1. every road becomes a ribbon polygon (the smoothed centre line, `width` wide);
##   2. a sidewalk ribbon (road half width + `sidewalk_width`) minus the road's own ribbon leaves the two
##      bands beside it;
##   3. every OTHER road is cut out of the bands (so a side street interrupts the sidewalk of the main
##      street, no tile ever lies on a road), and a band never overlaps the bands made before it;
##   4. each remaining polygon becomes a small mesh: the top (8.7 cm above the ground, like the old
##      tiles) and a vertical kerb all round, plus a trimesh collider.
## A dead end gets a rounded end so the sidewalk wraps around it. Everything is rebuilt when the game
## starts (and with the "Rebuild" button in the editor), so moving a road moves its sidewalk.

## The node that holds the roads (TownRoad children).
@export var roads_path: NodePath = ^"../Roads"
## Width of the sidewalk strip beside the road.
@export var sidewalk_width: float = 2.0
## Height of the top above the ground (the kerb).
@export var height: float = 0.087
@export_tool_button("Rebuild the sidewalks") var _rebuild_button: Callable = rebuild

const GROUND := 0.09
## Pieces smaller than this (square metres) are dropped: slivers left over from the cutting.
const MIN_AREA := 0.15
## Metres of sidewalk per tile in the texture (across the strip, along the street).
const TILE_ACROSS := 2.0
const TILE_ALONG := 2.2

static var _material: StandardMaterial3D = null

var _holder: Node3D = null
var _dropped_holes := 0


func _ready() -> void:
	rebuild()


## Throws the old sidewalks away and builds them again from the roads.
func rebuild() -> void:
	if not is_node_ready():
		return
	if _holder != null:
		remove_child(_holder)
		_holder.queue_free()
	_holder = Node3D.new()
	_holder.name = "Pieces"
	add_child(_holder, false, Node.INTERNAL_MODE_BACK)   # never saved in the scene
	var roads := _collect_roads()
	if roads.is_empty():
		return
	_dropped_holes = 0
	# 1. the ribbon of every road (with round ends where the road ends in the open)
	var ribbons: Array = []
	for i in roads.size():
		var road: Dictionary = roads[i]
		var line: PackedVector2Array = road.line
		var polys := _ribbon(line, road.half, _is_free_end(line[0], i, roads), _is_free_end(line[line.size() - 1], i, roads))
		ribbons.append(_with_rects(polys))
	# 2 + 3. the bands, cut by the other roads and by each other
	var accepted: Array = []   # {poly, rect}
	for i in roads.size():
		var road: Dictionary = roads[i]
		if not road.walk:
			continue
		var line: PackedVector2Array = road.line
		var free_start := _is_free_end(line[0], i, roads)
		var free_end := _is_free_end(line[line.size() - 1], i, roads)
		var bands: Array = _ribbon(line, road.half + sidewalk_width, free_start, free_end)
		if free_start and free_end:
			# rounded at both ends the band would close into a ring (a polygon with a hole): cut it in
			# two halves across the middle of the road, each half is a simple "U"
			bands = _split_across(bands, line)
		var own_before := _dropped_holes
		# the road itself is cut out a little longer at a square end, so the bands beside it never touch
		# each other round the end (that would make a ring)
		var own_cut := _with_rects(_ribbon(_extend(line, not free_start, not free_end, 0.6), road.half, free_start, free_end))
		bands = _cut(bands, own_cut)
		if _dropped_holes > own_before:
			push_warning("TownSidewalks: %s: its own ribbon left a hole (free ends: %s %s)" % [road.name, free_start, free_end])
		for j in roads.size():
			if j != i:
				var before_holes := _dropped_holes
				bands = _cut(bands, ribbons[j])
				if _dropped_holes > before_holes:
					push_warning("TownSidewalks: %s: cutting road %s left a hole" % [road.name, roads[j].name])
		var holes_before := _dropped_holes
		bands = _cut(bands, accepted)
		if _dropped_holes > holes_before:
			push_warning("TownSidewalks: %s: its sidewalk closes round something (a hole was ignored)" % road.name)
		var cum := _cumulative(line)
		for band in bands:
			var poly := _clean(band)
			if poly.size() < 3 or _area(poly) < MIN_AREA:
				continue
			accepted.append({"poly": poly, "rect": _rect_of(poly)})
			_make_piece(poly, line, cum, road.half)
	if _dropped_holes > 0:
		push_warning("TownSidewalks: %d hole polygons were ignored" % _dropped_holes)


# ---- The roads -------------------------------------------------------------------------

func _collect_roads() -> Array:
	var result: Array = []
	var node := get_node_or_null(roads_path)
	if node == null:
		return result
	for child in node.get_children():
		var road := child as TownRoad
		if road == null or road.kind != TownRoad.Kind.ROAD or road.curve == null or road.curve.point_count < 2:
			continue
		var line := road.get_line()
		if line.size() < 2:
			continue
		result.append({"line": line, "half": road.width * 0.5, "walk": road.sidewalks and not road.dirt, "name": String(road.name)})
	return result


## Does the road really end at `point` (not inside another road)?
func _is_free_end(point: Vector2, own: int, roads: Array) -> bool:
	for j in roads.size():
		if j == own:
			continue
		var other: Dictionary = roads[j]
		if _distance_to_line(point, other.line) < other.half + 0.3:
			return false
	return true


static func _distance_to_line(p: Vector2, line: PackedVector2Array) -> float:
	var best := INF
	for i in line.size() - 1:
		var a := line[i]
		var ab := line[i + 1] - a
		var length_squared := ab.length_squared()
		var t := 0.0 if length_squared < 0.000001 else clampf((p - a).dot(ab) / length_squared, 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


# ---- 2D geometry -----------------------------------------------------------------------

## The ribbon of a line, `radius` to each side: square-cut ends, plus a round cap at a free end.
func _ribbon(line: PackedVector2Array, radius: float, cap_start: bool, cap_end: bool) -> Array:
	var polys: Array = []
	for p in Geometry2D.offset_polyline(line, radius, Geometry2D.JOIN_ROUND, Geometry2D.END_BUTT):
		if not Geometry2D.is_polygon_clockwise(p):
			polys.append(p)
	if polys.is_empty():
		return polys
	for cap in [[cap_start, line[0]], [cap_end, line[line.size() - 1]]]:
		if not cap[0]:
			continue
		var merged := Geometry2D.merge_polygons(polys[0], _circle(cap[1], radius))
		var next: Array = []
		for q in merged:
			if not Geometry2D.is_polygon_clockwise(q):
				next.append(q)
		if not next.is_empty():
			next.append_array(polys.slice(1))
			polys = next
	return polys


static func _circle(centre: Vector2, radius: float) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for i in 24:
		var a := TAU * float(i) / 24.0
		poly.append(centre + Vector2(cos(a), sin(a)) * radius)
	return poly


func _with_rects(polys: Array) -> Array:
	var result: Array = []
	for p in polys:
		result.append({"poly": p, "rect": _rect_of(p)})
	return result


static func _rect_of(poly: PackedVector2Array) -> Rect2:
	var low := poly[0]
	var high := poly[0]
	for p in poly:
		low = Vector2(minf(low.x, p.x), minf(low.y, p.y))
		high = Vector2(maxf(high.x, p.x), maxf(high.y, p.y))
	return Rect2(low, high - low)


static func _area(poly: PackedVector2Array) -> float:
	var sum := 0.0
	for i in poly.size():
		sum += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(sum) * 0.5


## The line with its first / last segment made `extra` metres longer.
static func _extend(line: PackedVector2Array, at_start: bool, at_end: bool, extra: float) -> PackedVector2Array:
	var out := line.duplicate()
	if at_start:
		out.insert(0, line[0] + (line[0] - line[1]).normalized() * extra)
	if at_end:
		var n := line.size()
		out.append(line[n - 1] + (line[n - 1] - line[n - 2]).normalized() * extra)
	return out


## Cuts the polygons in two along a line across the middle of `line` (a straight cut, square to the road).
func _split_across(polys: Array, line: PackedVector2Array) -> Array:
	var total := 0.0
	for i in range(1, line.size()):
		total += line[i].distance_to(line[i - 1])
	var walked := 0.0
	var middle := line[0]
	var direction := Vector2.RIGHT
	for i in range(1, line.size()):
		var step := line[i].distance_to(line[i - 1])
		if walked + step >= total * 0.5 and step > 0.0:
			direction = (line[i] - line[i - 1]) / step
			middle = line[i - 1] + direction * (total * 0.5 - walked)
			break
		walked += step
	var side := Vector2(-direction.y, direction.x)
	var reach := 600.0
	var before := PackedVector2Array([middle + side * reach, middle - side * reach,
			middle - side * reach - direction * reach, middle + side * reach - direction * reach])
	var after := PackedVector2Array([middle + side * reach, middle + side * reach + direction * reach,
			middle - side * reach + direction * reach, middle - side * reach])
	var result: Array = []
	for p in polys:
		for half in [before, after]:
			for q in Geometry2D.intersect_polygons(p, half):
				if not Geometry2D.is_polygon_clockwise(q):
					result.append(q)
	return result


## `polys` minus every polygon in `clips` ({poly, rect}); holes in the result are ignored.
func _cut(polys: Array, clips: Array) -> Array:
	for clip in clips:
		var next: Array = []
		for p in polys:
			if not _rect_of(p).intersects(clip.rect):
				next.append(p)
				continue
			for q in Geometry2D.clip_polygons(p, clip.poly):
				if Geometry2D.is_polygon_clockwise(q):
					_dropped_holes += 1
				else:
					next.append(q)
		polys = next
	return polys


## Without points that lie on top of each other (the triangulation does not like them).
static func _clean(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in poly:
		if out.is_empty() or out[out.size() - 1].distance_to(p) > 0.005:
			out.append(p)
	if out.size() > 1 and out[0].distance_to(out[out.size() - 1]) <= 0.005:
		out.remove_at(out.size() - 1)
	return out


static func _cumulative(line: PackedVector2Array) -> PackedFloat32Array:
	var cum := PackedFloat32Array()
	var total := 0.0
	cum.append(0.0)
	for i in range(1, line.size()):
		total += line[i].distance_to(line[i - 1])
		cum.append(total)
	return cum


## Where `p` lies relative to the road: x = distance from the road's edge (metres, 0 at the
## kerb), y = metres along the road.
static func _road_uv(p: Vector2, line: PackedVector2Array, cum: PackedFloat32Array, half: float) -> Vector2:
	var best := INF
	var along := 0.0
	for i in line.size() - 1:
		var a := line[i]
		var ab := line[i + 1] - a
		var length_squared := ab.length_squared()
		var t := 0.0 if length_squared < 0.000001 else clampf((p - a).dot(ab) / length_squared, 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best:
			best = d
			along = cum[i] + sqrt(length_squared) * t
	return Vector2(best - half, along)


# ---- The meshes ------------------------------------------------------------------------

func _make_piece(poly: PackedVector2Array, line: PackedVector2Array, cum: PackedFloat32Array, half: float) -> void:
	# the top: ear clipping, or (for an awkward outline) a split into convex pieces
	var corners := PackedVector2Array()
	var indices := Geometry2D.triangulate_polygon(poly)
	if not indices.is_empty():
		for k in indices:
			corners.append(poly[k])
	else:
		for convex in Geometry2D.decompose_polygon_in_convex(poly):
			for k in range(1, convex.size() - 1):
				corners.append(convex[0])
				corners.append(convex[k])
				corners.append(convex[k + 1])
	if corners.is_empty():
		push_warning("TownSidewalks: a piece (%d points, %.1f m2 at %s) could not be triangulated" % [poly.size(), _area(poly), poly[0]])
		return
	var top := GROUND + height
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var tris := PackedInt32Array()
	for p in corners:
		verts.append(Vector3(p.x, top, p.y))
		normals.append(Vector3.UP)
		var uv := _road_uv(p, line, cum, half)
		uvs.append(Vector2(uv.x / TILE_ACROSS, uv.y / TILE_ALONG))
	for k in range(0, corners.size(), 3):
		_add_triangle(verts, tris, k, k + 1, k + 2, Vector3.UP)
	# the kerb all round: which side of an edge is the outside? Test it once on the first edge
	var first_dir := (poly[1] - poly[0]).normalized()
	var probe := Vector2(first_dir.y, -first_dir.x)
	var out_sign := -1.0 if Geometry2D.is_point_in_polygon((poly[0] + poly[1]) * 0.5 + probe * 0.02, poly) else 1.0
	var bottom := GROUND - 0.02
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var dir := b - a
		if dir.length() < 0.001:
			continue
		dir = dir.normalized()
		var n2 := Vector2(dir.y, -dir.x) * out_sign
		var n := Vector3(n2.x, 0.0, n2.y)
		var base := verts.size()
		var ua := _road_uv(a, line, cum, half).y / TILE_ALONG
		var ub := _road_uv(b, line, cum, half).y / TILE_ALONG
		verts.append(Vector3(a.x, top, a.y))
		verts.append(Vector3(b.x, top, b.y))
		verts.append(Vector3(b.x, bottom, b.y))
		verts.append(Vector3(a.x, bottom, a.y))
		for c in 4:
			normals.append(n)
		uvs.append(Vector2(0.02, ua))
		uvs.append(Vector2(0.02, ub))
		uvs.append(Vector2(0.06, ub))
		uvs.append(Vector2(0.06, ua))
		_add_triangle(verts, tris, base, base + 1, base + 2, n)
		_add_triangle(verts, tris, base, base + 2, base + 3, n)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = tris
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _get_material())
	var body := StaticBody3D.new()
	body.name = "Piece"
	var view := MeshInstance3D.new()
	view.mesh = mesh
	body.add_child(view)
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	_holder.add_child(body)


## Adds the triangle so that its front face (clockwise) looks along `facing`.
static func _add_triangle(verts: PackedVector3Array, tris: PackedInt32Array, a: int, b: int, c: int, facing: Vector3) -> void:
	if Plane(verts[a], verts[b], verts[c]).normal.dot(facing) < 0.0:
		var swap := b
		b = c
		c = swap
	tris.append(a)
	tris.append(b)
	tris.append(c)


static func _get_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.albedo_texture = _make_tile_texture()
		_material.roughness = 0.92
		_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return _material


## One slab of paving: light concrete with darker joints along two sides and a soft speckle.
static func _make_tile_texture() -> ImageTexture:
	var size := 64
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	var noise := RandomNumberGenerator.new()
	noise.seed = 7
	for y in size:
		for x in size:
			var shade := 0.92 + noise.randf_range(-0.025, 0.025)
			if x < 2 or y < 2:
				shade = 0.74
			elif x < 4 or y < 4:
				shade = 0.97
			image.set_pixel(x, y, Color(shade, shade, shade * 1.02))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
