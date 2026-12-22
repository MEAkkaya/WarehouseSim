class_name BorderBoulders
extends Node3D
## Boulders along the edge of the playable area (TownLayout.BOUNDS), so the invisible walls look like something is in the
## way. The front row stands with its face ON the wall line (so you bump into the rock, not into air). Behind it the whole
## strip up to the foot of the hills is filled with boulders that grow from small to huge, so the front row looks like
## what has broken off them.
## They have no collision (the walls do that) and are drawn as MultiMeshes: one per model and side of the map. The two models are `boulders_single.glb` and `boulders_group.glb` (re-export over them to change the
## look; they have no material of their own, the stone is made here).
##
## Where a road, the railway, a tunnel, a lake or a building meets the edge, the line is left open.

const SINGLE := "res://assets/models/props/boulders_single.glb"
const GROUP := "res://assets/models/props/boulders_group.glb"

const FRONT_SCALE := Vector2(0.8, 1.5)   ## smallest and biggest in the front row (single boulders only: an even face)
const FRONT_SHAPES := 32              ## turns and sizes the front row picks from (measuring each face once keeps loading fast)
const OVERLAP := 0.35                 ## how much of its length the next boulder overlaps the last
const FACE := 0.1                     ## how far the front row's face is over the wall line (metres)
const FACE_HEIGHTS: Array[float] = [0.3, 0.8, 1.3, 1.8]   ## where the face is measured: knee to head
# ---- the fill behind the front row
const FILL_SMALL := 2.0               ## size (times the model) just behind the front row...
const FILL_HUGE := 6.0                ## ...and at the foot of the hills, or FILL_GROWS metres back
const FILL_GROWS := 22.0
const FILL_GROWS_LEAST := 7.0         ## (where the hills stand close, the huge ones start this far back)
const FILL_STEP := 3.5                ## metres along the line between tries
const FILL_BEHIND := 1.2              ## nothing of the fill comes closer to the line than this
const FILL_PACK := 0.55               ## how close two may stand (share of their radii added)
const FILL_SINK := 0.2                ## share of its height a boulder is bedded into the ground
const FILL_GROUP_CHANCE := 0.3
const FILL_DEPTH := 60.0              ## never further back than this
const FOOT_HEIGHT := 7.0              ## where the hills have risen this much, the fill has reached them
const FILL_CLIMB := 5.0               ## a boulder never sits higher up the hill than this (none stuck on a cliff face)
const CORNER := 45.0                  ## the north and south strips run this far past the corners
const CELL := 4.0                     ## how finely `taken` is described
const TUNNEL_CLEAR := 11.0
const SEED := 7411

var count: int = 0
## Cells (x, z divided by CELL) under a boulder of the fill: the hill forest plants no tree there.
var taken: Dictionary = {}

var _occupied: Array[Rect2] = []
var _random := RandomNumberGenerator.new()
var _road_boxes: Array[Rect2] = []   ## round each road of TownLayout.ROADS: most are nowhere near the edge
var _circles: Dictionary = {}        ## 16 m cell -> the fill's boulders there, as (x, z, radius)
var _faces := PackedVector3Array()   ## the single boulder's triangles


## `occupied`: rectangles (x, z) no boulder may cover (buildings, props and lakes: see TownBuilder).
func build(occupied: Array[Rect2], landscape: Landscape) -> void:
	_occupied = occupied
	_random.seed = SEED
	_road_boxes.clear()
	for road in TownLayout.ROADS:
		var points: PackedVector2Array = road.points
		var box := Rect2(points[0], Vector2.ZERO)
		for point in points:
			box = box.expand(point)
		_road_boxes.append(box.grow(float(road.width) * 0.5 + 1.0))
	var meshes: Array[Mesh] = [_mesh_of(SINGLE), _mesh_of(GROUP)]
	if meshes[0] == null or meshes[1] == null:
		push_warning("BorderBoulders: a boulder model is missing")
		return
	var corners: Array[PackedVector3Array] = [_points_of(meshes[0]), _points_of(meshes[1])]
	_faces = meshes[0].get_faces()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.47, 0.44, 0.4)
	material.vertex_color_use_as_albedo = true   # (each boulder's own shade, from the instance colour)
	material.roughness = 1.0
	TerrainDetail.apply_rock(material)
	var bounds := TownLayout.BOUNDS
	# [name, start corner, end corner, direction into the playable area]
	var sides := [
		["North", bounds.position, Vector2(bounds.end.x, bounds.position.y), Vector2(0.0, 1.0)],
		["South", Vector2(bounds.position.x, bounds.end.y), bounds.end, Vector2(0.0, -1.0)],
		["West", bounds.position, Vector2(bounds.position.x, bounds.end.y), Vector2(1.0, 0.0)],
		["East", Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(-1.0, 0.0)],
	]
	var shapes: Array[Dictionary] = []
	for i in FRONT_SHAPES:
		shapes.append(_front_shape())
	for side: Array in sides:
		var placed: Array = [[], []]   # per model: [transform, colour]
		_line(side[1], side[2], side[3], corners, shapes, placed)
		var extend := CORNER if (side[3] as Vector2).x == 0.0 else 0.0
		_fill(side[1], side[2], side[3], extend, corners, placed, landscape)
		for model in 2:
			_add_multimesh("%s%s" % [side[0], "Single" if model == 0 else "Group"], meshes[model], material, placed[model])


func _line(from: Vector2, to: Vector2, inward: Vector2, corners: Array[PackedVector3Array], shapes: Array[Dictionary],
		placed: Array) -> void:
	var direction := (to - from).normalized()
	var length := from.distance_to(to)
	var along := 0.0
	while along < length:
		var shape: Dictionary = shapes[_random.randi() % shapes.size()]
		var basis: Basis = shape.basis
		var extent := _extent(corners[0], basis, direction, inward)
		var width: float = float(extent.along_max) - float(extent.along_min)
		var reach: float = shape.reach[inward]
		var centre: Vector2 = from + direction * (along - float(extent.along_min)) - inward * (reach - FACE)
		if not _clear(centre, extent):
			along += 1.0
			continue
		_place(placed[0], centre, basis, _height(extent))
		along += maxf(width * (1.0 - OVERLAP), 1.0)


## The strip between the front row and the hills.
func _fill(from: Vector2, to: Vector2, inward: Vector2, extend: float, corners: Array[PackedVector3Array], placed: Array,
		landscape: Landscape) -> void:
	var direction := (to - from).normalized()
	var along := -extend
	while along < from.distance_to(to) + extend:
		var line := from + direction * along
		var foot := 2.0
		while foot < FILL_DEPTH and landscape.height_at(line.x - inward.x * foot, line.y - inward.y * foot) < FOOT_HEIGHT:
			foot += 2.0
		var depth := 2.0
		while depth < maxf(foot, FILL_GROWS_LEAST) + 3.0:
			var model := 1 if _random.randf() < FILL_GROUP_CHANCE else 0
			var size := lerpf(FILL_SMALL, FILL_HUGE, clampf(depth / clampf(foot, FILL_GROWS_LEAST, FILL_GROWS), 0.0, 1.0)) \
					* _random.randf_range(0.75, 1.25)
			if model == 1:
				size *= 0.55   # (the group model is some three times as wide)
			var basis := Basis(Vector3.UP, _random.randf() * TAU) * Basis.from_scale(
					Vector3(size, size * _random.randf_range(0.7, 1.15), size))
			var extent := _extent(corners[model], basis, direction, inward)
			var box: Rect2 = extent.box
			var radius := (box.size.x + box.size.y) * 0.25
			var back := maxf(depth + radius * 0.5, float(extent.inward_max) + FILL_BEHIND)
			var centre := line + direction * _random.randf_range(-0.5, 0.5) * radius - inward * back
			depth += maxf(radius, 1.5)
			if _crowded(centre, radius) or not _fill_clear(centre, radius):
				continue
			# on the ground at its lower side, bedded in
			var near := centre + inward * radius * 0.7
			var ground := clampf(minf(landscape.height_at(centre.x, centre.y), landscape.height_at(near.x, near.y)), 0.0, FILL_CLIMB)
			var tall := float(extent.highest) - float(extent.lowest)
			_place(placed[model], centre, basis, TownLayout.GROUND_TOP + ground - float(extent.lowest) - tall * FILL_SINK)
			_take(centre, radius)
		along += FILL_STEP


## A boulder of the fill may lean into a cliff, but not stand on a road, the railway or in a tunnel's way.
func _fill_clear(centre: Vector2, radius: float) -> bool:
	if _on_road(centre, radius + 1.0):
		return false
	if not TownLayout.RAIL.is_empty() and TownLayout.distance_to_polyline(centre, TownLayout.RAIL) < TownLayout.RAIL_HALF_WIDTH + radius:
		return false
	for tunnel in TownLayout.TUNNELS:
		var rel := centre - (tunnel.spot as Vector2)
		var ahead := rel.dot(tunnel.dir as Vector2)
		if ahead > -TUNNEL_CLEAR - radius and ahead < 45.0 and absf(rel.cross(tunnel.dir as Vector2)) < 14.0 + radius:
			return false
	for rect in _occupied:
		if rect.has_point(centre):
			return false
	return true


func _crowded(centre: Vector2, radius: float) -> bool:
	var home := Vector2i((centre / 16.0).floor())
	for x in range(home.x - 1, home.x + 2):
		for y in range(home.y - 1, home.y + 2):
			for other: Vector3 in _circles.get(Vector2i(x, y), []):
				if centre.distance_to(Vector2(other.x, other.y)) < (radius + other.z) * FILL_PACK:
					return true
	return false


func _take(centre: Vector2, radius: float) -> void:
	var home := Vector2i((centre / 16.0).floor())
	if not _circles.has(home):
		_circles[home] = []
	_circles[home].append(Vector3(centre.x, centre.y, radius))
	var reach := radius * 0.9
	for x in range(floori((centre.x - reach) / CELL), floori((centre.x + reach) / CELL) + 1):
		for y in range(floori((centre.y - reach) / CELL), floori((centre.y + reach) / CELL) + 1):
			if ((Vector2(x, y) + Vector2(0.5, 0.5)) * CELL).distance_to(centre) < reach:
				taken[Vector2i(x, y)] = true


## One turn and size of the single boulder, with how far its surface reaches towards each side of the compass.
func _front_shape() -> Dictionary:
	var basis := _random_basis(FRONT_SCALE)
	var lowest := INF
	for point in _faces:
		lowest = minf(lowest, (basis * point).y)
	var reach := {}
	for inward: Vector2 in [Vector2(0.0, 1.0), Vector2(0.0, -1.0), Vector2(1.0, 0.0), Vector2(-1.0, 0.0)]:
		reach[inward] = _face_reach(basis, inward, _height({"lowest": lowest}))
	return {"basis": basis, "reach": reach}


## How far towards `inward` the single boulder's surface reaches between knee and head height, when its
## centre is put down with `height` as its y.
func _face_reach(basis: Basis, inward: Vector2, height: float) -> float:
	var reach := -INF
	var turned := PackedVector3Array()
	turned.resize(_faces.size())
	for i in _faces.size():
		turned[i] = basis * _faces[i] + Vector3(0.0, height - TownLayout.GROUND_TOP, 0.0)
	for level: float in FACE_HEIGHTS:
		for triangle in range(0, turned.size(), 3):
			for edge in 3:
				var a := turned[triangle + edge]
				var b := turned[triangle + (edge + 1) % 3]
				if (a.y - level) * (b.y - level) <= 0.0 and not is_equal_approx(a.y, b.y):
					var cut := a.lerp(b, (level - a.y) / (b.y - a.y))
					reach = maxf(reach, cut.x * inward.x + cut.z * inward.y)
	return reach


func _random_basis(sizes: Vector2) -> Basis:
	var wide := _random.randf_range(sizes.x, sizes.y)
	var scale_by := Vector3(wide, wide * _random.randf_range(0.7, 1.1), wide)
	return Basis(Vector3.UP, _random.randf() * TAU) * Basis.from_scale(scale_by)


## How far a turned and scaled boulder reaches: along the line, towards the playable side, downwards, and its box on the ground.
func _extent(points: PackedVector3Array, basis: Basis, direction: Vector2, inward: Vector2) -> Dictionary:
	var along_min := INF
	var along_max := -INF
	var inward_max := -INF
	var lowest := INF
	var highest := -INF
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for point in points:
		var turned := basis * point
		var flat := Vector2(turned.x, turned.z)
		along_min = minf(along_min, flat.dot(direction))
		along_max = maxf(along_max, flat.dot(direction))
		inward_max = maxf(inward_max, flat.dot(inward))
		lowest = minf(lowest, turned.y)
		highest = maxf(highest, turned.y)
		low = low.min(flat)
		high = high.max(flat)
	return {"along_min": along_min, "along_max": along_max, "inward_max": inward_max, "lowest": lowest, "highest": highest, "box": Rect2(low, high - low)}


## Nothing that has to stay open or visible is where this boulder would stand.
func _clear(centre: Vector2, extent: Dictionary) -> bool:
	var box: Rect2 = extent.box
	var reach := maxf(box.size.x, box.size.y) * 0.5
	if _on_road(centre, reach + 0.5):
		return false
	if not TownLayout.RAIL.is_empty() and TownLayout.distance_to_polyline(centre, TownLayout.RAIL) < TownLayout.RAIL_HALF_WIDTH + reach:
		return false
	for tunnel in TownLayout.TUNNELS:
		if centre.distance_to(tunnel.spot as Vector2) < TUNNEL_CLEAR + reach:
			return false
	for rect in _occupied:
		if rect.has_point(centre):   # (it may lean against a cliff or a wall beside it, not stand in it)
			return false
	return true


## The y of a boulder's origin: bedded a little into the ground.
func _height(extent: Dictionary) -> float:
	return TownLayout.GROUND_TOP - float(extent.lowest) - 0.15


## Within `margin` of a road's side?
func _on_road(spot: Vector2, margin: float) -> bool:
	for i in _road_boxes.size():
		if _road_boxes[i].grow(margin).has_point(spot) and TownLayout.distance_to_polyline(spot, TownLayout.ROADS[i].points) \
				< float(TownLayout.ROADS[i].width) * 0.5 + margin:
			return true
	return false


func _place(into: Array, centre: Vector2, basis: Basis, height: float) -> void:
	var shade := _random.randf_range(0.82, 1.12)
	into.append([Transform3D(basis, Vector3(centre.x, height, centre.y)), Color(shade, shade, shade * _random.randf_range(0.95, 1.02))])
	count += 1


func _add_multimesh(node_name: String, mesh: Mesh, material: Material, placed: Array) -> void:
	if placed.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = placed.size()
	for i in placed.size():
		multimesh.set_instance_transform(i, placed[i][0])
		multimesh.set_instance_color(i, placed[i][1])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = material
	add_child(instance)


## The first mesh in a model file.
static func _mesh_of(path: String) -> Mesh:
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var model := scene.instantiate()
	var found: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		found.append(model)
	var mesh: Mesh = (found[0] as MeshInstance3D).mesh if not found.is_empty() else null
	model.free()
	return mesh


static func _points_of(mesh: Mesh) -> PackedVector3Array:
	var seen := {}   # (a flat-shaded mesh repeats every corner several times: each place once is enough to measure it)
	for surface in mesh.get_surface_count():
		for point: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			seen[point.snappedf(0.01)] = true
	return PackedVector3Array(seen.keys())
