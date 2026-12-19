class_name RoadSigns
extends Node3D
## The traffic signs that follow from the roads themselves, made when the game starts (like RoadSide):
##  - a STOP sign on the right-hand side of every road that runs into another one (a T-junction), a few metres before it,
##    facing the drivers who come up to it;
##  - a ROAD CLOSED sign a little before every barrier that closes a dead end;
##  - a NO ENTRY sign where a one-way exit driveway (a road named Driveway...Out, like the gas station's) meets the road,
##    facing the drivers who would turn into it.
## Signs that depend on a place (no parking at the fire station, pedestrians at the school...) are TrafficSign nodes in
## world.tscn under Town/TrafficSigns.

## Roads that never get signs, and roads that do not count as a road to stop for (tracks and paths).
const SKIP_PREFIXES: PackedStringArray = ["Driveway", "Footpath", "Farm", "Fishing"]
## A road end counts as joining another road when it is this close to its edge.
const JOIN_MARGIN := 3.0
## A road ending next to the END of another one just continues it (no junction).
const CONTINUES_WITHIN := 8.0
const TUNNEL_CLEAR := 30.0
## How far behind the edge of the road that is joined the stop sign stands, and how far from the stem's centre line.
const STOP_BACK := 3.2
const SIDE_GAP := 1.0
## How far before the tip of a dead end the road-closed sign stands (the barrier is 1.3 m before the tip).
const CLOSED_BACK := 5.5
const MIN_SPACING := 10.0

## Footprints of the buildings (Rect2 in x, z): nothing is placed inside one.
var occupied: Array[Rect2] = []

var _stops: int = 0
var _closed: int = 0
var _others: int = 0
var _spots: Array[Vector2] = []


func get_counts() -> String:
	return "%d stop signs, %d road closed signs, %d others" % [_stops, _closed, _others]


func build() -> void:
	# Signs that stand in the world already (hand-placed): the generated ones keep away from them.
	for existing in get_tree().get_nodes_in_group("traffic_signs"):
		var placed := existing as Node3D
		if placed != null and placed.is_inside_tree():
			_spots.append(Vector2(placed.global_position.x, placed.global_position.z))
	for i in TownLayout.ROADS.size():
		var road: Dictionary = TownLayout.ROADS[i]
		if String(road.name).begins_with("Driveway") and String(road.name).ends_with("Out"):
			_no_entry_at_exit(i)
		if not _counts(road):
			continue
		var line: PackedVector2Array = road.points
		for end in 2:
			var tip := line[0] if end == 0 else line[line.size() - 1]
			var inward := _inward(line, end)
			if _joins(tip, i):
				_place(TrafficSign.Kind.STOP, tip, inward, float(road.width), _host_distance(tip, i) + STOP_BACK, true)
			elif RoadSide._end_is_free(tip, i):
				_place(TrafficSign.Kind.ROAD_CLOSED, tip, inward, float(road.width), CLOSED_BACK, false)


## The end of an exit driveway that is nearer to a road gets the NO ENTRY sign.
func _no_entry_at_exit(index: int) -> void:
	var road: Dictionary = TownLayout.ROADS[index]
	var line: PackedVector2Array = road.points
	var best_end := 0
	var best := INF
	for end in 2:
		var tip := line[0] if end == 0 else line[line.size() - 1]
		for j in TownLayout.ROADS.size():
			if j != index and _counts(TownLayout.ROADS[j]):
				var distance := TownLayout.distance_to_polyline(tip, TownLayout.ROADS[j].points)
				if distance < best:
					best = distance
					best_end = end
	var tip := line[0] if best_end == 0 else line[line.size() - 1]
	_place(TrafficSign.Kind.NO_ENTRY, tip, _inward(line, best_end), float(road.width), 2.5, false)


static func _counts(road: Dictionary) -> bool:
	if road.dirt:
		return false
	for prefix in SKIP_PREFIXES:
		if String(road.name).begins_with(prefix):
			return false
	return true


## The direction from the tip of a road into the road (a unit vector, measured 6 m along it).
static func _inward(line: PackedVector2Array, end: int) -> Vector2:
	var ordered := line if end == 0 else _reversed(line)
	var walked := 0.0
	for k in range(1, ordered.size()):
		walked += ordered[k - 1].distance_to(ordered[k])
		if walked >= 6.0 or k == ordered.size() - 1:
			return (ordered[k] - ordered[0]).normalized()
	return Vector2.RIGHT


static func _reversed(line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in range(line.size() - 1, -1, -1):
		out.append(line[k])
	return out


## Does the road `own` end on the side of another road (a T-junction, not a plain continuation, not at a tunnel or inside the
## warehouse grounds)?
func _joins(tip: Vector2, own: int) -> bool:
	for tunnel in TownLayout.TUNNELS:
		if tip.distance_to(tunnel.spot as Vector2) < TUNNEL_CLEAR:
			return false
	for keep in TownLayout.KEEP_OUT:
		if keep.has_point(tip):
			return false
	for j in TownLayout.ROADS.size():
		if j == own or not _counts(TownLayout.ROADS[j]):
			continue
		var other: Dictionary = TownLayout.ROADS[j]
		var points: PackedVector2Array = other.points
		if TownLayout.distance_to_polyline(tip, points) > float(other.width) * 0.5 + JOIN_MARGIN:
			continue
		if tip.distance_to(points[0]) < CONTINUES_WITHIN or tip.distance_to(points[points.size() - 1]) < CONTINUES_WITHIN:
			return false
		return true
	return false


## How far the tip is from the centre line of the road it joins, plus that road's half width.
func _host_distance(tip: Vector2, own: int) -> float:
	for j in TownLayout.ROADS.size():
		if j == own or not _counts(TownLayout.ROADS[j]):
			continue
		var other: Dictionary = TownLayout.ROADS[j]
		var distance := TownLayout.distance_to_polyline(tip, other.points)
		if distance <= float(other.width) * 0.5 + JOIN_MARGIN:
			return distance + float(other.width) * 0.5
	return 4.0


## Stands a sign `along` metres in from the tip on the drivers' right, its face towards them.
func _place(kind: TrafficSign.Kind, tip: Vector2, inward: Vector2, width: float, along: float, _joined: bool) -> void:
	var right := Vector2(inward.y, -inward.x)           # drivers come towards the tip: heading = -inward, their right = (inward.y, -inward.x)
	var spot := tip + inward * along + right * (width * 0.5 + SIDE_GAP)
	for taken in _spots:
		if taken.distance_to(spot) < MIN_SPACING:
			return
	for rect in occupied:
		if rect.grow(0.5).has_point(spot):
			return
	_spots.append(spot)
	var sign_node := TrafficSign.new()
	sign_node.kind = kind
	sign_node.name = ["Stop", "NoEntry", "NoParking", "Pedestrian", "RoadClosed"][mini(kind, 4)]
	add_child(sign_node, true)
	sign_node.global_position = Vector3(spot.x, TownLayout.GROUND_TOP, spot.y)
	sign_node.rotation.y = atan2(inward.x, inward.y)    # the face (+z) looks at the drivers: along `inward`
	if kind == TrafficSign.Kind.STOP:
		_stops += 1
	elif kind == TrafficSign.Kind.ROAD_CLOSED:
		_closed += 1
	else:
		_others += 1
