class_name GrindFinder
extends RefCounted
## Finds something to grind: the top edge of ANY box-shaped static thing nearby (a rail, a ledge, a bench, a low wall,
## the coping of a ramp...). Nothing has to be marked: if it is a StaticBody3D with a BoxShape3D, stands clear of the
## ground beside it and runs roughly the way you are going, you can grind it.
## A top narrower than NARROW is a rail (you ride its middle), otherwise each of its four edges counts.
## Power cables (bodies in the group "wires", on their own layer) are rails however high they hang.

const MIN_RISE := 0.16       ## an edge must stand at least this high above the ground beside it (curbs do not count)
const MAX_RISE := 1.4        ## ...and no higher than this (roofs, tall walls)
const MIN_LENGTH := 0.7
const NARROW := 0.24
const MAX_SLOPE := 0.65      ## how steep the edge may run (the y part of its direction)
const ONTO := 0.33           ## this far in over a wide top, the edge is not what you are after
const BESIDE := 0.22         ## how far out from the edge the ground beside it is felt for
const MASK := 1 | StreetFurniture.WIRE_LAYER   ## the world, and the power cables


class Edge:
	var a: Vector3
	var b: Vector3
	## Flat unit vector pointing away from the thing (ZERO for a rail: both sides are open).
	var side: Vector3
	var body: Object
	var wire: bool = false   ## a power cable

	func direction() -> Vector3:
		return (b - a).normalized()


## What `pick` found: the edge, the point on it beside you, and which way along it you would go (+1 from a to b).
class Hit:
	var edge: Edge
	var point: Vector3
	var way: float
	var left: float      ## metres of edge still ahead
	var distance: float  ## flat distance from you to the point


## Every edge of every box near `centre`.
static func gather(world: World3D, centre: Vector3, radius: float, skip: Array[RID]) -> Array[Edge]:
	var found: Array[Edge] = []
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis(), centre)
	query.collision_mask = MASK
	query.exclude = skip
	for result in world.direct_space_state.intersect_shape(query, 48):
		var body := result.collider as StaticBody3D
		if body == null:
			continue
		var owner_id := body.shape_find_owner(int(result.shape))
		var box := body.shape_owner_get_shape(owner_id, 0) as BoxShape3D
		if box == null:
			continue
		_add_box(found, body, body.global_transform * body.shape_owner_get_transform(owner_id), box.size * 0.5)
	return found


static func _add_box(into: Array[Edge], body: Object, place: Transform3D, half: Vector3) -> void:
	if place.basis.y.normalized().y < 0.75:
		return   # (lying on its side)
	var width := place.basis.x.length() * half.x * 2.0
	var depth := place.basis.z.length() * half.z * 2.0
	if width < NARROW:
		_add_edge(into, body, place * Vector3(0.0, half.y, -half.z), place * Vector3(0.0, half.y, half.z), Vector3.ZERO)
		return
	if depth < NARROW:
		_add_edge(into, body, place * Vector3(-half.x, half.y, 0.0), place * Vector3(half.x, half.y, 0.0), Vector3.ZERO)
		return
	var out_x := _flat(place.basis.x)
	var out_z := _flat(place.basis.z)
	for s: float in [-1.0, 1.0]:
		_add_edge(into, body, place * Vector3(s * half.x, half.y, -half.z), place * Vector3(s * half.x, half.y, half.z), out_x * s)
		_add_edge(into, body, place * Vector3(-half.x, half.y, s * half.z), place * Vector3(half.x, half.y, s * half.z), out_z * s)


static func _add_edge(into: Array[Edge], body: Object, a: Vector3, b: Vector3, side: Vector3) -> void:
	if a.distance_to(b) < MIN_LENGTH or absf((b - a).normalized().y) > MAX_SLOPE:
		return
	var edge := Edge.new()
	edge.a = a
	edge.b = b
	edge.side = side
	edge.body = body
	edge.wire = (body as Node).is_in_group("wires")
	into.append(edge)


## The best edge for someone whose board is at `feet`, going `travel` (flat, unit): within `reach` metres sideways,
## no more than `below` under or `above` over the feet, and within `angle` radians of the way you are going.
static func pick(world: World3D, edges: Array[Edge], feet: Vector3, travel: Vector3, reach: float, below: float,
		above: float, angle: float, skip: Array[RID]) -> Hit:
	var candidates: Array[Hit] = []
	var scores: Array[float] = []
	for edge in edges:
		var span := edge.b - edge.a
		var flat_span := Vector3(span.x, 0.0, span.z)
		var alignment := flat_span.normalized().dot(travel)
		if absf(alignment) < cos(angle):
			continue
		var way := signf(alignment)
		var t := clampf(Vector3(feet.x - edge.a.x, 0.0, feet.z - edge.a.z).dot(flat_span) / flat_span.length_squared(), 0.0, 1.0)
		var point := edge.a + span * t
		var distance := Vector2(point.x - feet.x, point.z - feet.z).length()
		if distance > reach:
			continue
		var left := ((1.0 - t) if way > 0.0 else t) * span.length()
		if left < 0.35:
			continue
		var rise := point.y - feet.y
		if rise < -below or rise > above:
			continue
		if edge.side != Vector3.ZERO and (feet - point).dot(edge.side) < -ONTO:
			continue   # (well over the top of something wide: you are landing ON it, not on its edge)
		var hit := Hit.new()
		hit.edge = edge
		hit.point = point
		hit.way = way
		hit.left = left
		hit.distance = distance
		candidates.append(hit)
		scores.append(distance + absf(rise) * 0.7)
	while not candidates.is_empty():
		var best := 0
		for i in candidates.size():
			if scores[i] < scores[best]:
				best = i
		if is_open(world, candidates[best].edge, candidates[best].point, skip):
			return candidates[best]
		candidates.remove_at(best)
		scores.remove_at(best)
	return null


## Really an edge you could ride: nothing on top of it and the ground beside it clearly lower (and not water).
static func is_open(world: World3D, edge: Edge, point: Vector3, skip: Array[RID]) -> bool:
	var space := world.direct_space_state
	var along := _flat(edge.b - edge.a)
	var sides: Array[Vector3] = []
	if edge.side == Vector3.ZERO:
		var across := Vector3(-along.z, 0.0, along.x)
		sides = [across, -across]
	else:
		sides = [edge.side]
	var above := PhysicsPointQueryParameters3D.new()
	above.collision_mask = 1
	above.exclude = skip
	above.position = point - edge.side * 0.08 + Vector3.UP * 0.12
	if not space.intersect_point(above, 1).is_empty():
		return false
	if edge.wire:
		return true   # (up in the air: there is no ground beside it to measure from)
	for out in sides:
		var beside := point + out * BESIDE
		above.position = beside + Vector3.UP * 0.1
		if not space.intersect_point(above, 1).is_empty():
			continue
		if Water.is_water(Vector2(beside.x, beside.z), 0.0):
			continue
		var down := PhysicsRayQueryParameters3D.create(beside + Vector3.UP * 0.3, beside + Vector3.DOWN * (MAX_RISE + 0.3), 1, skip)
		var ground := space.intersect_ray(down)
		if ground.is_empty():
			continue
		var rise: float = point.y - (ground.position as Vector3).y
		if rise >= MIN_RISE and rise <= MAX_RISE:
			return true
	return false


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()
