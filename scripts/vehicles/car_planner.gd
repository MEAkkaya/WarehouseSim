class_name CarPlanner
extends RefCounted
## A* for a car: finds a way from where it stands to a spot, facing the right way, using only moves a car can make (short
## arcs forwards and backwards). Used when a CarDriver is stuck or has left the road. What is solid is asked of the physics
## as the search goes (one small box per grid cell, remembered). Roads are cheap, anything else costs more.

const STEP := 2.0           ## length of one move (m)
const RADIUS := 4.6         ## turning radius it plans with (the cars manage about 4)
const CELL := 0.6
const LIMIT := 1200         ## states looked at before it settles for the best so far
const RANGE := 32.0         ## it does not look further than this from the start
const SOLID_MASK := 0b110011
## Points of a car's outline, along it and across it (m).
const ALONG: Array[float] = [-2.0, -0.7, 0.7, 2.0]
const ACROSS: Array[float] = [-0.85, 0.85]

var _space: PhysicsDirectSpaceState3D = null
var _query: PhysicsShapeQueryParameters3D = null
var _cells: Dictionary = {}
var _start_cells: Dictionary = {}   # what the car is already touching
var _roads: Array = []
var _heap: Array = []               # [score, node]


## The moves as [{pos: Vector2, gear: 1.0 or -1.0}], or empty when there is no way. `heading` is the way to face at the end
## (zero: any). With `whole` only a way that gets all the way there counts.
static func plan(car: Car, goal: Vector2, heading: Vector2, whole: bool = false) -> Array[Dictionary]:
	return CarPlanner.new()._search(car, goal, heading, whole)


func _search(car: Car, goal: Vector2, heading: Vector2, whole: bool) -> Array[Dictionary]:
	var start := Vector2(car.global_position.x, car.global_position.z)
	var nose := car.get_forward()
	var facing := Vector2(nose.x, nose.z).normalized()
	_space = car.get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	box.size = Vector3(CELL, 1.0, CELL)
	_query = PhysicsShapeQueryParameters3D.new()
	_query.shape = box
	_query.collision_mask = SOLID_MASK
	_query.exclude = [car.get_rid()]
	var walls := car.get_tree().current_scene.get_node_or_null("TownBuilder/WorldBorder/InvisibleWalls") as CollisionObject3D
	if walls != null:
		_query.exclude.append(walls.get_rid())   # (the invisible walls are for the player: cars drive through them)
	_roads = RoadNet.roads_near(start, RANGE + 8.0)
	for point in _outline(start, facing):
		var cell := _cell_of(point)
		if _solid(cell):
			_start_cells[cell] = true

	var root := {"pos": start, "dir": facing, "gear": 1.0, "cost": 0.0, "from": {}}
	_push(_guess(start, facing, goal, heading), root)
	var seen := {}
	var best := root
	var best_guess := _guess(start, facing, goal, heading)
	var looked := 0
	while not _heap.is_empty() and looked < LIMIT:
		var node: Dictionary = _pop()
		var key := _key(node.pos, node.dir, node.gear)
		if seen.has(key):
			continue
		seen[key] = true
		looked += 1
		var pos: Vector2 = node.pos
		var dir: Vector2 = node.dir
		if pos.distance_to(goal) < 2.2 and (heading == Vector2.ZERO or dir.dot(heading) > 0.75):
			return _trace(node)
		var guess := _guess(pos, dir, goal, heading)
		if guess < best_guess:
			best_guess = guess
			best = node
		for gear in [1.0, -1.0]:
			for steer in [0.0, -1.0, 1.0]:
				var swing: float = steer * gear * STEP / RADIUS
				var next_dir := dir.rotated(swing)
				var next: Vector2 = pos + dir.rotated(swing * 0.5) * gear * STEP
				if next.distance_to(start) > RANGE or seen.has(_key(next, next_dir, gear)):
					continue
				if not _fits(next, next_dir, next.distance_to(start) < 2.5):
					continue
				var cost: float = node.cost + STEP * (1.0 if gear > 0.0 else 1.6) + absf(steer) * 0.15
				if gear != float(node.gear) and not (node.from as Dictionary).is_empty():
					cost += 2.5
				if not _on_road(next):
					cost += STEP * 1.5
				var child := {"pos": next, "dir": next_dir, "gear": gear, "cost": cost, "from": node}
				_push(cost + _guess(next, next_dir, goal, heading), child)
	# no way all the here: take the part that gets clearly closer
	if not whole and best_guess < _guess(start, facing, goal, heading) - 4.0:
		return _trace(best)
	return []


func _guess(pos: Vector2, dir: Vector2, goal: Vector2, heading: Vector2) -> float:
	var turn := 0.0 if heading == Vector2.ZERO else (1.0 - dir.dot(heading)) * 3.0
	return pos.distance_to(goal) + turn


func _key(pos: Vector2, dir: Vector2, gear: float) -> Vector4i:
	return Vector4i(roundi(pos.x / 1.1), roundi(pos.y / 1.1), posmod(roundi(dir.angle() / (TAU / 16.0)), 16), 1 if gear > 0.0 else 0)


func _trace(node: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	while not (node.from as Dictionary).is_empty():
		out.append({"pos": node.pos, "gear": node.gear})
		node = node.from
	out.reverse()
	return out


func _outline(pos: Vector2, dir: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var right := Vector2(-dir.y, dir.x)
	for along in ALONG:
		for across in ACROSS:
			out.append(pos + dir * along + right * across)
	return out


func _fits(pos: Vector2, dir: Vector2, near_start: bool) -> bool:
	for point in _outline(pos, dir):
		var cell := _cell_of(point)
		if near_start and _start_cells.has(cell):
			continue
		if _solid(cell):
			return false
	return true


func _cell_of(point: Vector2) -> Vector2i:
	return Vector2i(roundi(point.x / CELL), roundi(point.y / CELL))


func _solid(cell: Vector2i) -> bool:
	if not _cells.has(cell):
		_query.transform = Transform3D(Basis.IDENTITY, Vector3(cell.x * CELL, 0.88, cell.y * CELL))
		var found := false
		for hit in _space.intersect_shape(_query, 6):
			var thing: Object = hit.collider
			if not (thing is RigidBody3D or thing is Player):   # (debris gives way; people are honked at)
				found = true
				break
		_cells[cell] = found
	return _cells[cell]


func _on_road(point: Vector2) -> bool:
	for road in _roads:
		if point.distance_to(Geometry2D.get_closest_point_to_segment(point, road[0], road[1])) < road[2]:
			return true
	return false


# ------------------------------------------------------------------------------------------ the queue (a binary heap)
func _push(score: float, node: Dictionary) -> void:
	_heap.append([score, node])
	var i := _heap.size() - 1
	while i > 0:
		var parent := (i - 1) / 2
		if _heap[parent][0] <= _heap[i][0]:
			break
		var held: Array = _heap[parent]
		_heap[parent] = _heap[i]
		_heap[i] = held
		i = parent


func _pop() -> Dictionary:
	var top: Dictionary = _heap[0][1]
	var last: Array = _heap.pop_back()
	if _heap.is_empty():
		return top
	_heap[0] = last
	var i := 0
	while true:
		var smallest := i
		for child in [i * 2 + 1, i * 2 + 2]:
			if child < _heap.size() and _heap[child][0] < _heap[smallest][0]:
				smallest = child
		if smallest == i:
			break
		var held: Array = _heap[smallest]
		_heap[smallest] = _heap[i]
		_heap[i] = held
		i = smallest
	return top
