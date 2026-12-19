class_name RoadNet
extends RefCounted
## The drivable roads as a graph (built from TownLayout.ROADS), for the town's traffic, the ambulance and the people who walk
## along the roads. Roads meet where the end of one lies on another (a T-junction): that is where a path may change road.
## Farm tracks and the fishing track are left out (too narrow for traffic).

const JOIN_DISTANCE := 7.0

static var _astar: AStar2D = null
static var _points: Array[Vector2] = []
static var _widths: Array[float] = []
static var _road_of: Array[String] = []
static var _built_for: int = -1


## Builds the graph once (again when the road list changed).
static func ensure() -> void:
	if _astar != null and _built_for == TownLayout.ROADS.size():
		return
	_astar = AStar2D.new()
	_points.clear()
	_widths.clear()
	_road_of.clear()
	_built_for = TownLayout.ROADS.size()
	var lines: Array[Dictionary] = []   # {name, width, ids: Array[int]}
	for road in TownLayout.ROADS:
		var name: String = road.name
		if name.begins_with("Farm") or name.begins_with("Fishing") or name.begins_with("Driveway") or name.begins_with("Footpath"):
			continue
		var line: PackedVector2Array = road.points
		var ids: Array[int] = []
		for i in line.size():
			ids.append(_add_point(line[i], road.width, name))
			if i > 0:
				_link(ids[i - 1], ids[i])
		lines.append({"name": name, "width": road.width, "ids": ids})
	# every end of a road is joined to the nearest other road
	for line in lines:
		var ids: Array[int] = line.ids
		for end in [ids[0], ids[ids.size() - 1]]:
			var here := _points[end]
			var best_distance := JOIN_DISTANCE
			var best_other: Dictionary = {}
			var best_at := Vector2.ZERO
			var best_index := -1
			for other in lines:
				if other == line:
					continue
				var other_ids: Array[int] = other.ids
				for i in other_ids.size() - 1:
					var a := _points[other_ids[i]]
					var b := _points[other_ids[i + 1]]
					var at := Geometry2D.get_closest_point_to_segment(here, a, b)
					var distance := here.distance_to(at)
					if distance < best_distance:
						best_distance = distance
						best_other = other
						best_at = at
						best_index = i
			if best_index < 0:
				continue
			var other_ids: Array[int] = best_other.ids
			var a_id := other_ids[best_index]
			var b_id := other_ids[best_index + 1]
			var join: int
			if best_at.distance_to(_points[a_id]) < 2.0:
				join = a_id
			elif best_at.distance_to(_points[b_id]) < 2.0:
				join = b_id
			else:
				join = _add_point(best_at, best_other.width, best_other.name)
				_astar.disconnect_points(a_id, b_id)
				_link(a_id, join)
				_link(join, b_id)
				other_ids.insert(best_index + 1, join)
			_link(end, join)


static func _add_point(at: Vector2, width: float, road_name: String) -> int:
	var id := _points.size()
	_points.append(at)
	_widths.append(width)
	_road_of.append(road_name)
	_astar.add_point(id, at)
	return id


static func _link(a: int, b: int) -> void:
	if a != b and not _astar.are_points_connected(a, b):
		_astar.connect_points(a, b)


## The id of the graph point nearest to `at`.
static func nearest_id(at: Vector2) -> int:
	ensure()
	return _astar.get_closest_point(at)


## The nearest point ON a road (not only a vertex) and how far it is.
static func nearest_on_road(at: Vector2) -> Dictionary:
	ensure()
	var best := {"point": at, "distance": INF, "width": 6.0}
	for id in _points.size():
		for other in _astar.get_point_connections(id):
			if other < id:
				continue
			var on := Geometry2D.get_closest_point_to_segment(at, _points[id], _points[other])
			var distance := at.distance_to(on)
			if distance < best.distance:
				best = {"point": on, "distance": distance, "width": _widths[id]}
	return best


## The centre line from near `from` to near `to` as points (x, z), or empty when no way.
static func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	ensure()
	var a := _astar.get_closest_point(from)
	var b := _astar.get_closest_point(to)
	var path := PackedVector2Array()
	if a < 0 or b < 0:
		return path
	for id in _astar.get_id_path(a, b):
		path.append(_points[id])
	return path


## The width of the road at the graph point nearest `at`.
static func width_at(at: Vector2) -> float:
	ensure()
	var id := _astar.get_closest_point(at)
	return _widths[id] if id >= 0 else 6.0


## `line` shifted to the right-hand side of its direction of travel by `offset` metres (traffic keeps right, people walk on the
## pavement: a bigger offset). Corners use the average of both sides' normals.
static func shifted(line: PackedVector2Array, offset: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in line.size():
		var before := (line[i] - line[i - 1]) if i > 0 else (line[i + 1] - line[i] if line.size() > 1 else Vector2.RIGHT)
		var after := (line[i + 1] - line[i]) if i < line.size() - 1 else before
		var heading := (before.normalized() + after.normalized())
		if heading.length() < 0.001:
			heading = before
		heading = heading.normalized()
		out.append(line[i] + Vector2(-heading.y, heading.x) * offset)
	return out


## A random point somewhere on the roads (not the main road when `local` is true), for a trip's start or end.
static func random_point(local: bool) -> Vector2:
	ensure()
	for _try in 20:
		var id := randi() % _points.size()
		if local and _road_of[id] == "MainRoad":
			continue
		return _points[id]
	return _points[0]
