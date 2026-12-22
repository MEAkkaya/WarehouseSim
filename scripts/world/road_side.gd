class_name RoadSide
extends Node3D
## What stands at the edges of the roads, so that none of them ends or runs on as bare asphalt:
##  - GUARD RAILS (a steel beam on posts, `guard_rail.glb`) along both sides of every road with `TownRoad.guard_rails` (the
##    highway has no sidewalks). Pieces are left out where another road joins, near the tunnels, the railway and the lakes. All of
##    them are one MultiMesh per model part, plus ONE trimesh collider, so the cars cannot leave the road through them.
##  - BARRIERS (a striped barricade with amber lamps, `road_barrier.glb`) across every road that ends in the open: a dead end that
##    is not a junction with another road, not inside the warehouse grounds, not at a tunnel (and not a dirt track or a Driveway).
## Everything is made when the game starts from the roads (TownLayout.ROADS), so moving a road moves its rails and barriers.

const RAIL_MODEL := "res://assets/models/props/guard_rail.glb"
const BARRIER_MODEL := "res://assets/models/props/road_barrier.glb"
## Length of one piece of rail (the model's length) and the gap between the edge of the road and the rail.
const PIECE := 4.0
const RAIL_GAP := 1.1
## A rail piece is left out when it is closer than this (plus the other road's half width) to another road that comes in ON THAT
## SIDE of its own road: a side street from the west does not open the rail on the east.
const JUNCTION_MARGIN := 3.6
const TUNNEL_CLEAR := 28.0
## No rail within this distance of a zebra crossing (a Crosswalk node, group "crossings").
const CROSSING_CLEAR := 11.0
## No rail within this distance of a building entrance (BuildingShell doors and Marker3D nodes in the group "entrances":
## put one wherever a way through is wanted, such as the run-up to the BMX storage ramp).
const ENTRANCE_CLEAR := 9.0
## Width one barrier covers.
const BARRIER_WIDTH := 3.1
const RAIL_HEIGHT := 0.87
## The model's rail: its posts start at the node (z 0) and the beam reaches this far towards the road. The solid box is exactly that.
const RAIL_THICK := 0.18
const VIEW_DISTANCE := 260.0

var _rail_pieces: int = 0
var _barriers: int = 0


func get_counts() -> String:
	return "%d rail pieces, %d barriers" % [_rail_pieces, _barriers]


func build() -> void:
	_build_rails()
	_build_barriers()


# ---- Guard rails -------------------------------------------------------------------------

func _build_rails() -> void:
	var pieces: Array[Transform3D] = []   # basis: x along the rail, z facing the road
	for i in TownLayout.ROADS.size():
		var road: Dictionary = TownLayout.ROADS[i]
		if not road.guard:
			continue
		var line: PackedVector2Array = road.points
		var length := _length(line)
		var station := 0.0
		while station + PIECE <= length:
			var middle := _point_at(line, station + PIECE * 0.5)
			var along: Vector2 = middle.tangent
			for side in [-1.0, 1.0]:
				var out: Vector2 = Vector2(-along.y, along.x) * side
				var spot: Vector2 = (middle.at as Vector2) + out * (float(road.width) * 0.5 + RAIL_GAP)
				if not _rail_allowed(spot, i, middle.at, out):
					continue
				var basis := Basis(Vector3(-out.y, 0.0, out.x), Vector3.UP, Vector3(-out.x, 0.0, -out.y))
				pieces.append(Transform3D(basis, Vector3(spot.x, TownLayout.GROUND_TOP, spot.y)))
			station += PIECE
	_rail_pieces = pieces.size()
	if pieces.is_empty():
		return
	for part in _model_parts(RAIL_MODEL):
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = part.mesh as Mesh
		multimesh.instance_count = pieces.size()
		for k in pieces.size():
			multimesh.set_instance_transform(k, pieces[k] * (part.local as Transform3D))
		var holder := MultiMeshInstance3D.new()
		holder.name = "Rails"
		holder.multimesh = multimesh
		holder.visibility_range_end = VIEW_DISTANCE
		holder.visibility_range_end_margin = 20.0
		holder.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(holder)
	var body := StaticBody3D.new()
	body.name = "RailCollision"
	# One box per piece, on the model (so it stops you at the metal from both sides). Boxes are also what the skateboard can
	# grind (GrindFinder), and pieces end to end carry a grind on from one to the next.
	var shape := BoxShape3D.new()
	shape.size = Vector3(PIECE + 0.06, RAIL_HEIGHT, RAIL_THICK)
	for piece: Transform3D in pieces:
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.transform = Transform3D(piece.basis, piece.origin + Vector3.UP * RAIL_HEIGHT * 0.5 + piece.basis.z * RAIL_THICK * 0.5)
		body.add_child(collision)
	add_child(body)


func _rail_allowed(spot: Vector2, own: int, middle: Vector2, out: Vector2) -> bool:
	if not TownLayout.BOUNDS.grow(-2.0).has_point(spot):
		return false
	for entrance in get_tree().get_nodes_in_group("entrances"):
		var door: Vector3 = (entrance as Node3D).global_position
		if spot.distance_to(Vector2(door.x, door.z)) < ENTRANCE_CLEAR:
			return false
	for crossing in get_tree().get_nodes_in_group("crossings"):
		var at: Vector3 = (crossing as Node3D).global_position
		if spot.distance_to(Vector2(at.x, at.z)) < CROSSING_CLEAR:
			return false
	for j in TownLayout.ROADS.size():
		if j == own:
			continue
		if _comes_in(spot, TownLayout.ROADS[j], float(TownLayout.ROADS[own].width) * 0.5, middle, out):
			return false
	for tunnel in TownLayout.TUNNELS:
		if spot.distance_to(tunnel.spot as Vector2) < TUNNEL_CLEAR:
			return false
	if not TownLayout.RAIL.is_empty() and TownLayout.distance_to_polyline(spot, TownLayout.RAIL) < TownLayout.RAIL_HALF_WIDTH + 4.0:
		return false
	for lake in TownLayout.LAKES:
		if TownLayout.lake_value(spot, lake) < 1.08:
			return false
	return true


## Does `other` come close to the rail at `spot` from this side of the road (`out` points to the side, from `middle` on the
## road's centre line)? Only the parts of it beyond our own kerb on that side count.
static func _comes_in(spot: Vector2, other: Dictionary, own_half: float, middle: Vector2, out: Vector2) -> bool:
	var points: PackedVector2Array = other.points
	var reach := float(other.width) * 0.5 + JUNCTION_MARGIN
	if TownLayout.distance_to_polyline(spot, points) >= reach:
		return false
	for k in points.size() - 1:
		var length := points[k].distance_to(points[k + 1])
		var steps := maxi(1, ceili(length))
		for s in steps + 1:
			var at := points[k].lerp(points[k + 1], float(s) / steps)
			if at.distance_to(spot) < reach and (at - middle).dot(out) > own_half + 0.2:
				return true
	return false


# ---- Barriers ----------------------------------------------------------------------------

func _build_barriers() -> void:
	var scene := load(BARRIER_MODEL) as PackedScene
	if scene == null:
		return
	for i in TownLayout.ROADS.size():
		var road: Dictionary = TownLayout.ROADS[i]
		if road.dirt or String(road.name).begins_with("Driveway"):
			continue
		var line: PackedVector2Array = road.points
		for end in 2:
			var tip := line[0] if end == 0 else line[line.size() - 1]
			var inner: Vector2 = _point_at(line, minf(4.0, _length(line) * 0.5) if end == 0 else maxf(_length(line) - 4.0, _length(line) * 0.5)).at
			var out: Vector2 = (tip - inner).normalized()
			if not _end_is_free(tip, i):
				continue
			var count := ceili((float(road.width) + 0.6) / BARRIER_WIDTH)
			var across: Vector2 = Vector2(-out.y, out.x)
			for k in count:
				var offset := (float(k) - (count - 1) * 0.5) * BARRIER_WIDTH
				var spot: Vector2 = tip - out * 1.3 + across * offset
				var barrier := scene.instantiate() as Node3D
				barrier.name = "Barrier"
				add_child(barrier)
				# (the model's front, +z, faces the traffic coming along the road: opposite to `out`)
				barrier.global_transform = Transform3D(Basis(Vector3(-out.y, 0.0, out.x), Vector3.UP, Vector3(-out.x, 0.0, -out.y)),
						Vector3(spot.x, TownLayout.GROUND_TOP, spot.y))
				_add_barrier_collision(barrier)
				_barriers += 1


## A road end that nothing joins: not on another road, not in the warehouse grounds, not at a tunnel.
static func _end_is_free(tip: Vector2, own: int) -> bool:
	for j in TownLayout.ROADS.size():
		if j != own:
			var other: Dictionary = TownLayout.ROADS[j]
			if TownLayout.distance_to_polyline(tip, other.points) < float(other.width) * 0.5 + 1.5:
				return false
	for tunnel in TownLayout.TUNNELS:
		if tip.distance_to(tunnel.spot as Vector2) < 14.0:
			return false
	for keep in TownLayout.KEEP_OUT:
		if keep.has_point(tip):
			return false
	return TownLayout.BOUNDS.grow(-3.0).has_point(tip)


func _add_barrier_collision(barrier: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "Body"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(BARRIER_WIDTH, 1.1, 0.5)
	shape.shape = box
	shape.position = Vector3(0.0, 0.55, 0.0)
	body.add_child(shape)
	barrier.add_child(body)
	var breakable := Breakable.new()   # (a car at speed breaks it: see Smashable `barrier`)
	breakable.kind = &"barrier"
	barrier.add_child(breakable)


# ---- Helpers -----------------------------------------------------------------------------

static func _length(line: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, line.size()):
		total += line[i - 1].distance_to(line[i])
	return total


## The point `distance` metres along the line and the direction of the line there.
static func _point_at(line: PackedVector2Array, distance: float) -> Dictionary:
	var left := maxf(distance, 0.0)
	for i in range(1, line.size()):
		var segment := line[i - 1].distance_to(line[i])
		if left <= segment or i == line.size() - 1:
			var direction := (line[i] - line[i - 1]).normalized()
			return {"at": line[i - 1] + direction * minf(left, segment), "tangent": direction}
		left -= segment
	return {"at": line[0], "tangent": Vector2.RIGHT}


## The meshes of a model with their transforms inside it: [{mesh, local}].
static func _model_parts(path: String) -> Array[Dictionary]:
	var parts: Array[Dictionary] = []
	var scene := load(path) as PackedScene
	if scene == null:
		return parts
	var root := scene.instantiate() as Node3D
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		var local := Transform3D.IDENTITY
		var walker: Node = mesh_instance
		while walker != root:
			local = (walker as Node3D).transform * local
			walker = walker.get_parent()
		parts.append({"mesh": mesh_instance.mesh, "local": local})
	root.free()
	return parts
