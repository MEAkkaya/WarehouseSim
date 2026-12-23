class_name RoadNet
extends RefCounted
## The drivable roads as a graph (built from TownLayout.ROADS), for the town's traffic, the ambulance and the people who walk
## along the roads. Roads meet where the end of one lies on another (a T-junction): that is where a path may change road.
## Farm tracks and the fishing track are left out (too narrow for traffic).

const JOIN_DISTANCE := 7.0
## A road whose name starts so is a roundabout: a closed ring, listed the way round it is driven (anticlockwise on the map).
const RING_PREFIX := "Roundabout"
## Radius of a turn at a junction, to the middle of the road (what a corner with a 6 m kerb radius drives like), and the most
## metres before and after the corner that its sweep may take. A roundabout's entry and exit take RING_TURN_REACH.
const TURN_RADIUS := 8.0
const TURN_REACH := 13.0
const RING_TURN_REACH := 6.0

## The graph; going the wrong way round a roundabout costs so much that only a route with no other way would do it.
class Streets extends AStar2D:
	var wrong: Dictionary = {}   # Vector2i(from, to)

	func _compute_cost(from_id: int, to_id: int) -> float:
		var cost := get_point_position(from_id).distance_to(get_point_position(to_id))
		return cost * 30.0 if wrong.has(Vector2i(from_id, to_id)) else cost

	func _estimate_cost(from_id: int, end_id: int) -> float:
		return get_point_position(from_id).distance_to(get_point_position(end_id))


static var _astar: Streets = null
static var _rings: Array[Vector3] = []   # x, z of a roundabout's middle, and its radius
static var _points: Array[Vector2] = []
static var _widths: Array[float] = []
static var _road_of: Array[String] = []
static var _built_for: int = -1


## Builds the graph once (again when the road list changed).
static func ensure() -> void:
	if _astar != null and _built_for == TownLayout.ROADS.size():
		return
	_astar = Streets.new()
	_rings.clear()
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
		var ring := name.begins_with(RING_PREFIX) and line.size() > 3
		var ids: Array[int] = []
		for i in (line.size() - 1 if ring else line.size()):   # (a ring's last point is its first again)
			ids.append(_add_point(line[i], road.width, name))
			if i > 0:
				_link(ids[i - 1], ids[i])
		if ring:
			_link(ids[ids.size() - 1], ids[0])
			var middle := Vector2.ZERO
			for id in ids:
				middle += _points[id] / ids.size()
			_rings.append(Vector3(middle.x, middle.y, middle.distance_to(_points[ids[0]])))
			ids.append(ids[0])
		lines.append({"name": name, "width": road.width, "ids": ids, "ring": ring})
	# every end of a road is joined to the nearest other road
	for line in lines:
		var ids: Array[int] = line.ids
		if line.ring:
			continue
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
			var near_a := best_at.distance_to(_points[a_id])
			var near_b := best_at.distance_to(_points[b_id])
			if minf(near_a, near_b) < 2.0:
				join = a_id if near_a <= near_b else b_id
			else:
				join = _add_point(best_at, best_other.width, best_other.name)
				_astar.disconnect_points(a_id, b_id)
				_link(a_id, join)
				_link(join, b_id)
				other_ids.insert(best_index + 1, join)
			_link(end, join)
	for line in lines:
		if line.ring:
			var ids: Array[int] = line.ids
			for i in ids.size() - 1:
				_astar.wrong[Vector2i(ids[i + 1], ids[i])] = true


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


## The centre line between two points that lie ON roads, starting and ending exactly there: the corner points beyond them
## are left out, so nothing has to run past its goal and double back.
static func route(from: Vector2, to: Vector2) -> PackedVector2Array:
	var line := find_path(from, to)
	# (where two roads meet end to end the graph has both points: as one, or the checks below miss the double back)
	for i in range(line.size() - 1, 0, -1):
		if line[i].distance_to(line[i - 1]) < 0.3:
			line.remove_at(i)
	if line.size() >= 2 and _lies_between(from, line[0], line[1]):
		line.remove_at(0)
	if line.size() >= 2 and _lies_between(to, line[line.size() - 1], line[line.size() - 2]):
		line.remove_at(line.size() - 1)
	if line.size() == 1 and (line[0] - from).dot(to - line[0]) < 0.0:
		line.remove_at(0)
	line.insert(0, from)
	line.append(to)
	return line


static func _lies_between(at: Vector2, a: Vector2, b: Vector2) -> bool:
	return at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b)) < 1.0


## True where three or more ways meet (at a point of the road graph).
static func is_junction(at: Vector2) -> bool:
	ensure()
	var id := _astar.get_closest_point(at)
	return id >= 0 and _points[id].distance_to(at) < 1.0 and _astar.get_point_connections(id).size() >= 3


## The stretches of road that come within `radius` of `at`, as [end, end, half width].
static func roads_near(at: Vector2, radius: float) -> Array:
	ensure()
	var out := []
	for id in _points.size():
		for other in _astar.get_point_connections(id):
			if other < id:
				continue
			if at.distance_to(Geometry2D.get_closest_point_to_segment(at, _points[id], _points[other])) < radius:
				out.append([_points[id], _points[other], _widths[id] * 0.5])
	return out


## The way to `to` that leaves the stretch ahead out: from where one is (`at`, facing `heading`) back to the last corner and
## round by other roads. Empty when there is no other way.
static func route_back(at: Vector2, heading: Vector2, to: Vector2) -> PackedVector2Array:
	ensure()
	var best := [-1, -1]
	var on := at
	var closest := INF
	for id in _points.size():
		for other in _astar.get_point_connections(id):
			if other < id:
				continue
			var point := Geometry2D.get_closest_point_to_segment(at, _points[id], _points[other])
			if at.distance_to(point) < closest:
				closest = at.distance_to(point)
				best = [id, other]
				on = point
	if best[0] < 0:
		return PackedVector2Array()
	var behind: int = best[0] if (_points[best[0]] - _points[best[1]]).dot(heading) < 0.0 else best[1]
	var ahead: int = best[1] if behind == best[0] else best[0]
	_astar.disconnect_points(behind, ahead)
	var ids := _astar.get_id_path(behind, _astar.get_closest_point(to))
	_astar.connect_points(behind, ahead)
	var line := PackedVector2Array()
	if ids.is_empty():
		return line
	line.append(on)
	for id in ids:
		if _points[id].distance_to(line[line.size() - 1]) > 2.0:
			line.append(_points[id])
	if to.distance_to(line[line.size() - 1]) > 2.0:
		line.append(to)
	return line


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


## A lane a car can steer: `line` kept to the right by `offset`, cut into metre steps with its corners rounded off (a car
## that only starts turning at a corner point swings wide past it).
static func lane(line: PackedVector2Array, offset: float) -> PackedVector2Array:
	var clean := PackedVector2Array()
	for i in line.size():
		if clean.is_empty() or line[i].distance_to(clean[clean.size() - 1]) > 1.0:
			clean.append(line[i])
		elif i == line.size() - 1:
			# the end stays exact, and takes the place of the point crowding it (a stub of a step would kink the lane)
			if clean.size() > 1:
				clean[clean.size() - 1] = line[i]
			else:
				clean.append(line[i])
	# where two roads are joined the way can poke past the corner and come back: cut those hooks off
	var n := 1
	while n < clean.size() - 1:
		var came := clean[n] - clean[n - 1]
		var goes := clean[n + 1] - clean[n]
		if came.normalized().dot(goes.normalized()) < -0.3 and minf(came.length(), goes.length()) < 4.0:
			clean.remove_at(n)
			n = maxi(1, n - 1)
		else:
			n += 1
	var side := shifted(_round_turns(clean), offset)
	if side.size() < 2:
		return side
	var steps := PackedVector2Array([side[0]])
	for i in range(1, side.size()):
		var count := maxi(1, ceili(side[i - 1].distance_to(side[i])))
		for k in range(1, count + 1):
			steps.append(side[i - 1].lerp(side[i], float(k) / count))
	for _pass in 2:
		var round_off := steps.duplicate()
		for i in range(1, steps.size() - 1):
			var reach := mini(3, mini(i, steps.size() - 1 - i))
			var sum := Vector2.ZERO
			for k in range(-reach, reach + 1):
				sum += steps[i + k]
			round_off[i] = sum / float(reach * 2 + 1)
		steps = round_off
	return steps


## A turn at a junction is one sharp corner in the way. A car that only starts turning there swings wide, so the corner is
## swept like an arc of TURN_RADIUS: it starts before the corner and ends after it, the further the sharper the turn (less on
## a roundabout, or where the next corner is near).
static func _round_turns(line: PackedVector2Array) -> PackedVector2Array:
	var sharp: Array[int] = []
	var at_metre := PackedFloat32Array([0.0])
	for i in range(1, line.size()):
		at_metre.append(at_metre[i - 1] + line[i - 1].distance_to(line[i]))
	for i in range(1, line.size() - 1):
		if (line[i] - line[i - 1]).normalized().dot((line[i + 1] - line[i]).normalized()) < 0.8:
			sharp.append(i)
	if sharp.is_empty():
		return line
	var out := PackedVector2Array()
	var done := 0.0   # metres of the line already taken
	var next := 0
	for k in sharp.size():
		var i: int = sharp[k]
		var turn := absf((line[i] - line[i - 1]).angle_to(line[i + 1] - line[i]))
		var reach := clampf(TURN_RADIUS * tan(minf(turn, 2.4) * 0.5), 4.0, TURN_REACH)
		for ring in _rings:
			if absf(line[i].distance_to(Vector2(ring.x, ring.y)) - ring.z) < 1.0:
				reach = RING_TURN_REACH
		var back := at_metre[i] - (at_metre[sharp[k - 1]] if k > 0 else 0.0)
		var ahead := (at_metre[sharp[k + 1]] if k < sharp.size() - 1 else at_metre[line.size() - 1]) - at_metre[i]
		reach = minf(reach, minf(back * (0.5 if k > 0 else 1.0), ahead * (0.5 if k < sharp.size() - 1 else 1.0)))
		var from := at_metre[i] - reach
		var to := at_metre[i] + reach
		while next < line.size() and at_metre[next] < from:
			if at_metre[next] >= done:
				out.append(line[next])
			next += 1
		var a := _at_metre(line, at_metre, from)
		var b := _at_metre(line, at_metre, to)
		# leave along the way one came, arrive along the way one goes on
		var came := (a - _at_metre(line, at_metre, from - 1.0)).normalized()
		var goes := (_at_metre(line, at_metre, to + 1.0) - b).normalized()
		if came == Vector2.ZERO:
			came = (line[i] - a).normalized()
		if goes == Vector2.ZERO:
			goes = (b - line[i]).normalized()
		var pull := minf(a.distance_to(b) * 0.39, reach)
		var c1 := a + came * pull
		var c2 := b - goes * pull
		for s in 13:
			out.append(a.bezier_interpolate(c1, c2, b, s / 12.0))
		done = to + 0.01
	for i in range(next, line.size()):
		if at_metre[i] >= done:
			out.append(line[i])
	return out


static func _at_metre(line: PackedVector2Array, at_metre: PackedFloat32Array, metre: float) -> Vector2:
	for i in range(1, line.size()):
		if at_metre[i] >= metre:
			var length := at_metre[i] - at_metre[i - 1]
			return line[i - 1].lerp(line[i], clampf((metre - at_metre[i - 1]) / length, 0.0, 1.0)) if length > 0.0 else line[i]
	return line[line.size() - 1]


## A random point somewhere on the roads (not the main road when `local` is true), for a trip's start or end.
static func random_point(local: bool) -> Vector2:
	ensure()
	for _try in 20:
		var id := randi() % _points.size()
		if local and _road_of[id] == "MainRoad":
			continue
		return _points[id]
	return _points[0]
