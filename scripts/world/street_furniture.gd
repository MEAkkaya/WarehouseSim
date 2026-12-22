class_name StreetFurniture
extends Node3D
## City furniture along the roads, made from simple shapes (no models; see StreetFixtures):
##   - street lamps, alternating sides, with a lit panel and a pool of light at night,
##   - utility poles with cables hanging between them (only on roads that ask for it). The cables are solid to a
##     skateboard (GrindFinder), and a support wire slopes to the ground at the end of a line: the way up,
##   - road markings: a dashed centre line and painted parking bays (per road).
## It reads the roads from TownLayout (the TownRoad nodes of the scene, where each road has
## the switches `street_lamps`, `utility_poles`, `parking`, `center_line`) and keeps off
## crossing streets, the railway, lakes, buildings and props. TownBuilder creates it after
## the scenery. Everything is MultiMesh chunks (cheap), no collision except thin poles.

const G := TownLayout.GROUND_TOP
const CHUNK := 60.0
const LAMP_SPACING := 26.0
const POLE_SPACING := 34.0
## Distance from the edge of the road to the lamp (on the sidewalk, which is 2 m wide) / the pole
## (behind the sidewalk).
const LAMP_SET_BACK := 1.75
const POLE_SET_BACK := 2.7
const ANCHOR_MODEL := "res://assets/models/street/guy_anchor.glb"
const DASH_LENGTH := 2.4
const DASH_PERIOD := 6.0
const BAY_LENGTH := 6.0
const BAY_DEPTH := 2.2
const MARK_THICKNESS := 0.012
## The physics layer of the cables: only the skateboard looks there, so nothing else ever bumps into them.
const WIRE_LAYER := 1 << 6
## Half the thickness of a cable as drawn, and of its collision box.
const WIRE_HALF := 0.028
const WIRE_STEPS := 8
## How far along the line the support wire may reach to the ground (the longer, the gentler the climb).
const GUY_REACHES: Array[float] = [24.0, 20.0, 17.0, 14.0, 12.0]
const GUY_FOOT := 0.3   ## height of its anchor's eye

## Set by TownBuilder before `build()`.
var occupied: Array[Rect2] = []
var blockers: Array[Vector2] = []
var view_distance: float = 330.0

var _counts := {"lamp": 0, "pole": 0, "cable": 0, "guy": 0, "dash": 0, "bay": 0}
var _pool_nodes: Array[GeometryInstance3D] = []
var _poles: Array[Vector2] = []
## Where the utility poles stand (x, z): for whoever dresses them up afterwards.
var pole_spots: Array[Vector2] = []
var _night: float = -1.0
var _timer: float = 0.0
var _unit_box: BoxMesh = null


## Build time statistics, for the tests.
func get_counts() -> Dictionary:
	return _counts


func build() -> void:
	_poles.clear()
	for road in TownLayout.ROADS:
		if road.poles:
			_build_poles(road)
	var lamps: Array[Transform3D] = []
	for road in TownLayout.ROADS:
		if road.lamps:
			_collect_lamps(road, lamps)
	_counts.lamp = lamps.size()
	var lamp_holders := _multimesh("Lamps", StreetFixtures.lamp_mesh(), lamps, view_distance * 0.8, true)
	var pool_holders := _multimesh("LampLight", StreetFixtures.pool_mesh(), lamps, 140.0, false)
	_pool_nodes.append_array(pool_holders)
	_add_lamp_colliders(lamps, lamp_holders, pool_holders)
	_build_markings()
	_update_night(true)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.25
		_update_night(false)


## Lamps shine and the ground is lit between dusk and dawn.
func _update_night(force: bool) -> void:
	var night := 1.0 - smoothstep(-0.1, 0.35, GameState.get_sun_height())
	if not force and absf(night - _night) < 0.01:
		return
	_night = night
	StreetFixtures.set_night(night)
	for node in _pool_nodes:
		node.visible = night > 0.01


# ---- Places --------------------------------------------------------------------------

## Points every `spacing` metres along the line: {p, dir, normal} (normal = right-hand side).
func _along(points: PackedVector2Array, spacing: float, start: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var next := start
	var travelled := 0.0
	for e in points.size() - 1:
		var a := points[e]
		var length := a.distance_to(points[e + 1])
		if length < 0.001:
			continue
		var dir := (points[e + 1] - a) / length
		while next <= travelled + length:
			result.append({"p": a + dir * (next - travelled), "dir": dir, "normal": Vector2(-dir.y, dir.x)})
			next += spacing
		travelled += length
	return result


## Is `p` a place where something may stand next to `own` (not on the railway, a lake, in
## the warehouse yard, in another street's way...)? `clearance` = metres to keep from the
## edge of the other streets.
func _clear_of_world(p: Vector2, own: Dictionary, clearance: float) -> bool:
	if not TownLayout.BOUNDS.grow(-3.0).has_point(p):
		return false
	for index in [0, 1, 2]:
		if TownLayout.KEEP_OUT[index].has_point(p):
			return false
	if TownLayout.distance_to_polyline(p, TownLayout.RAIL) < TownLayout.RAIL_HALF_WIDTH + 1.5:
		return false
	for lake in TownLayout.LAKES:
		if TownLayout.lake_value(p, lake) < 1.12:
			return false
	for road in TownLayout.ROADS:
		if road != own and TownLayout.distance_to_polyline(p, road.points) < road.width / 2.0 + clearance:
			return false
	return true


## Like `_clear_of_world`, and also not inside a building or on a prop.
func _clear_of_things(p: Vector2, own: Dictionary, clearance: float) -> bool:
	if not _clear_of_world(p, own, clearance):
		return false
	for rect in occupied:
		if rect.grow(0.4).has_point(p):
			return false
	for blocker in blockers:
		if p.distance_to(blocker) < 1.5:
			return false
	return true


## The transform of something standing at `p` whose local +X points along `toward` (x, z).
func _stand(p: Vector2, toward: Vector2) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(-toward.y, toward.x)), Vector3(p.x, G, p.y))


# ---- Lamps -----------------------------------------------------------------------------

func _collect_lamps(road: Dictionary, lamps: Array[Transform3D]) -> void:
	var side := 1.0
	for spot in _along(road.points, LAMP_SPACING, LAMP_SPACING * 0.5):
		var normal: Vector2 = spot.normal
		var p: Vector2 = spot.p + normal * side * (road.width / 2.0 + LAMP_SET_BACK)
		if _clear_of_things(p, road, 2.5) and _far_from_poles(p):
			lamps.append(_stand(p, -normal * side))
		side = -side


func _far_from_poles(p: Vector2) -> bool:
	for pole in _poles:
		if pole.distance_to(p) < 3.0:
			return false
	return true


# ---- Utility poles and cables ------------------------------------------------------------

func _build_poles(road: Dictionary) -> void:
	var spots := _along(road.points, POLE_SPACING, POLE_SPACING * 0.5)
	# One side of the road for the whole line (the one with more room).
	var best_side := 1.0
	var best_count := -1
	for side: float in [1.0, -1.0]:
		var count := 0
		for spot in spots:
			var normal: Vector2 = spot.normal
			if _clear_of_things(spot.p + normal * side * (road.width / 2.0 + POLE_SET_BACK), road, 3.0):
				count += 1
		if count > best_count:
			best_count = count
			best_side = side
	# Poles come in unbroken runs (a pole that is blocked ends the run). A run of one pole would
	# stand there with no cable to anything, so only runs of two or more are built.
	var runs: Array[Array] = []
	var run: Array = []
	for spot in spots:
		var normal: Vector2 = spot.normal
		var p: Vector2 = spot.p + normal * best_side * (road.width / 2.0 + POLE_SET_BACK)
		if _clear_of_things(p, road, 3.0):
			run.append({"p": p, "pole": _stand(p, normal)})
		else:
			runs.append(run)
			run = []
	runs.append(run)
	var transforms: Array[Transform3D] = []
	var cables := PackedVector3Array()      # pairs of points (start, end), world space
	var guys := PackedVector3Array()        # pairs: (the top of an end pole, its anchor on the ground)
	for r in runs:
		if r.size() < 2:
			continue
		for k in r.size():
			var pole: Transform3D = r[k].pole
			transforms.append(pole)
			_poles.append(r[k].p)
			pole_spots.append(r[k].p)
			if k > 0:
				var previous: Transform3D = r[k - 1].pole
				for attach in StreetFixtures.POLE_ATTACH:
					cables.append(previous * attach)
					cables.append(pole * attach)
		# a support wire at whichever end of the run has room for one (both, when both do)
		for ends in [[r[0], r[1]], [r[r.size() - 1], r[r.size() - 2]]]:
			var guy := _guy_wire(ends[0], ends[1], road)
			if not guy.is_empty():
				guys.append_array(guy)
	if transforms.is_empty():
		return
	_counts.pole += transforms.size()
	_multimesh("Poles_%s" % road.name, StreetFixtures.pole_mesh(), transforms, view_distance * 0.8, true)
	_add_pole_colliders(transforms)
	_counts.cable += cables.size() / 2
	_add_cables(road.name, cables, guys)


## From the top of the pole at the end of a run, on in the same direction and down to the ground, if there is room.
## [top, foot] or nothing.
func _guy_wire(end: Dictionary, before: Dictionary, road: Dictionary) -> PackedVector3Array:
	var from: Vector2 = end.p
	var way: Vector2 = (from - (before.p as Vector2)).normalized()
	var top: Vector3 = (end.pole as Transform3D) * StreetFixtures.POLE_ATTACH[2]
	for reach in GUY_REACHES:
		var clear := true
		var along := 2.0
		while along <= reach + 0.1 and clear:
			var spot := from + way * along
			clear = _clear_of_things(spot, road, 1.2)
			along += 2.0
		if clear:
			var foot := from + way * reach
			return PackedVector3Array([top, Vector3(foot.x, G + GUY_FOOT, foot.y)])
	return PackedVector3Array()


## A thin solid pole each (shared shape), in one body per chunk.
func _add_pole_colliders(poles: Array[Transform3D]) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = 0.18
	shape.height = 4.0
	var bodies := {}
	for pole in poles:
		var key := Vector2i(floori(pole.origin.x / CHUNK), floori(pole.origin.z / CHUNK))
		if not bodies.has(key):
			var body := StaticBody3D.new()
			body.name = "PoleColliders_%d_%d" % [key.x, key.y]
			add_child(body)
			bodies[key] = body
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.position = pole.origin + Vector3(0, 2.0, 0)
		(bodies[key] as StaticBody3D).add_child(collision)


## A solid post in every street lamp. A car that hits one fast enough knocks it over (Debris, Smashable): the lamp and its
## pool of light disappear from the multimeshes and a loose copy topples; they come back when you are far away.
func _add_lamp_colliders(lamps: Array[Transform3D], holders: Array[GeometryInstance3D], pools: Array[GeometryInstance3D]) -> void:
	var post := CylinderShape3D.new()
	post.radius = 0.18
	post.height = 4.0
	var multimeshes := {}   # chunk key -> [lamp multimesh, pool multimesh]
	for holder in holders:
		multimeshes[holder.name] = [(holder as MultiMeshInstance3D).multimesh, null]
	for holder in pools:
		if multimeshes.has(holder.name):
			multimeshes[holder.name][1] = (holder as MultiMeshInstance3D).multimesh
	var next_index := {}
	var bodies := {}
	for lamp in lamps:
		var key := Vector2i(floori(lamp.origin.x / CHUNK), floori(lamp.origin.z / CHUNK))
		var chunk_name := "Chunk_%d_%d" % [key.x, key.y]
		var index: int = next_index.get(key, 0)
		next_index[key] = index + 1
		if not bodies.has(key):
			var body := StaticBody3D.new()
			body.name = "LampPosts_%d_%d" % [key.x, key.y]
			add_child(body)
			bodies[key] = body
		var collision := CollisionShape3D.new()
		collision.shape = post
		collision.position = lamp.origin + Vector3(0.0, 2.0, 0.0)
		(bodies[key] as StaticBody3D).add_child(collision)
		var thing := Smashable.make(&"lamp")
		thing.origin = lamp
		thing.attach(collision)
		var mms: Array = multimeshes.get(chunk_name, [null, null])
		var gone := Transform3D(Basis.from_scale(Vector3.ZERO), lamp.origin)
		thing.hide = func() -> void:
			for mm in mms:
				if mm != null:
					(mm as MultiMesh).set_instance_transform(index, gone)
		thing.show = func() -> void:
			for mm in mms:
				if mm != null:
					(mm as MultiMesh).set_instance_transform(index, lamp)
		thing.prepare = func() -> void:
			thing.visuals.append({"mesh": StreetFixtures.lamp_mesh(), "xf": Transform3D.IDENTITY, "material": null})
			thing.shapes.append({"shape": post, "xf": Transform3D(Basis.IDENTITY, Vector3(0.0, 2.0, 0.0))})


## Cables hang between the attach points (pairs in `ends`) with some sag; the support wires (`guys`) run straight.
## One mesh for the look, and a narrow box along every stretch for the skateboard to ride.
func _add_cables(road_name: String, ends: PackedVector3Array, guys: PackedVector3Array) -> void:
	if ends.is_empty():
		return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	var body := StaticBody3D.new()
	body.name = "Wires_%s" % road_name
	body.collision_layer = WIRE_LAYER
	body.collision_mask = 0
	body.add_to_group("wires")
	add_child(body)
	for i in range(0, ends.size(), 2):
		var a := ends[i]
		var b := ends[i + 1]
		var sag := a.distance_to(b) * 0.03
		var previous := a
		for s in range(1, WIRE_STEPS + 1):
			var t := float(s) / WIRE_STEPS
			var point := a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
			_wire_piece(tool, body, previous, point)
			previous = point
	for i in range(0, guys.size(), 2):
		_wire_piece(tool, body, guys[i], guys[i + 1])
		_add_anchor(guys[i], guys[i + 1])
	_counts.guy += guys.size() / 2
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.05, 0.05, 0.06)
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var instance := MeshInstance3D.new()
	instance.name = "Cables_%s" % road_name
	instance.mesh = tool.commit()
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visibility_range_end = view_distance * 0.8
	add_child(instance)


## One straight stretch of wire: its sides in the mesh, and its box in the body.
func _wire_piece(tool: SurfaceTool, body: StaticBody3D, a: Vector3, b: Vector3) -> void:
	var along := (b - a).normalized()
	var flat := along.cross(Vector3.UP).normalized() * WIRE_HALF
	var up := flat.cross(along).normalized() * WIRE_HALF
	_quad(tool, a + up - flat, a + up + flat, b + up + flat, b + up - flat)
	_quad(tool, a - up - flat, a - up + flat, b - up + flat, b - up - flat)
	_quad(tool, a - flat - up, a - flat + up, b - flat + up, b - flat - up)
	_quad(tool, a + flat - up, a + flat + up, b + flat + up, b + flat - up)
	var shape := BoxShape3D.new()
	shape.size = Vector3(WIRE_HALF * 2.0, WIRE_HALF * 2.0, a.distance_to(b))
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.transform = Transform3D(Basis.looking_at(along), (a + b) * 0.5)
	body.add_child(collision)


## The anchor of a support wire, with the yellow guard over its foot (so you can spot the way up).
func _add_anchor(top: Vector3, foot: Vector3) -> void:
	var along := (top - foot).normalized()
	var flat := Vector3(along.x, 0.0, along.z).normalized()
	var anchor := (load(ANCHOR_MODEL) as PackedScene).instantiate() as Node3D
	anchor.transform = Transform3D(Basis(Vector3.UP, atan2(flat.x, flat.z)), Vector3(foot.x, G, foot.z))
	add_child(anchor)
	var sleeve := CylinderMesh.new()
	sleeve.top_radius = 0.055
	sleeve.bottom_radius = 0.055
	sleeve.height = 1.8
	sleeve.radial_segments = 8
	sleeve.rings = 1
	var yellow := StandardMaterial3D.new()
	yellow.albedo_color = Color(0.95, 0.74, 0.1)
	yellow.roughness = 0.6
	sleeve.material = yellow
	var guard := MeshInstance3D.new()
	guard.mesh = sleeve
	var y_axis := along
	var x_axis := y_axis.cross(Vector3.UP).normalized()
	guard.transform = Transform3D(Basis(x_axis, y_axis, x_axis.cross(y_axis)), foot + along * 1.0 + Vector3.DOWN * 0.06)
	guard.visibility_range_end = 120.0
	add_child(guard)
	for part in anchor.find_children("*", "GeometryInstance3D", true, false):
		(part as GeometryInstance3D).visibility_range_end = 120.0


func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for corner in [a, b, c, a, c, d]:
		tool.add_vertex(corner)


# ---- Road markings -----------------------------------------------------------------------

func _build_markings() -> void:
	var dashes: Array[Transform3D] = []
	var bays: Array[Transform3D] = []
	for road in TownLayout.ROADS:
		var y: float = G + road.lift + MARK_THICKNESS * 0.5 + 0.012
		var half: float = road.width / 2.0
		if road.center_line:
			for spot in _along(road.points, DASH_PERIOD, DASH_PERIOD * 0.5):
				var p: Vector2 = spot.p
				if _clear_of_world(p, road, 1.0):
					dashes.append(_strip(p, spot.dir, DASH_LENGTH, 0.14, y))
		if road.parking != 0:
			var sides: Array[float] = []
			if road.parking == 1 or road.parking == 3:
				sides.append(-1.0)
			if road.parking == 2 or road.parking == 3:
				sides.append(1.0)
			for spot in _along(road.points, BAY_LENGTH, BAY_LENGTH * 0.5):
				for side in sides:
					_bay(road, spot, side, half, y, bays)
	_counts.dash = dashes.size()
	_counts.bay = bays.size()
	_strips("CenterLine", dashes, Color(0.92, 0.9, 0.8))
	_strips("ParkingBays", bays, Color(0.95, 0.95, 0.95))


## One parking bay mark: the line that separates two bays, and the line along the road.
func _bay(road: Dictionary, spot: Dictionary, side: float, half: float, y: float, bays: Array[Transform3D]) -> void:
	var normal: Vector2 = spot.normal
	var dir: Vector2 = spot.dir
	var middle: Vector2 = spot.p
	# (no bays near the streets that cross, and none where the line itself is not clear)
	if not _clear_of_world(middle + normal * side * (half - BAY_DEPTH * 0.5), road, 3.5):
		return
	bays.append(_strip(middle + normal * side * (half - BAY_DEPTH * 0.5), normal, BAY_DEPTH, 0.12, y))
	bays.append(_strip(middle + normal * side * (half - BAY_DEPTH) + dir * (BAY_LENGTH * 0.5), dir, BAY_LENGTH - 0.15, 0.12, y))


## A flat box of `length` (along `dir`) x `width`, centred at `p`.
func _strip(p: Vector2, dir: Vector2, length: float, width: float, y: float) -> Transform3D:
	var basis := Basis(Vector3.UP, atan2(-dir.y, dir.x)).scaled_local(Vector3(length, MARK_THICKNESS, width))
	return Transform3D(basis, Vector3(p.x, y, p.y))


func _strips(group_name: String, transforms: Array[Transform3D], color: Color) -> void:
	if transforms.is_empty():
		return
	if _unit_box == null:
		_unit_box = BoxMesh.new()
		_unit_box.size = Vector3.ONE
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	var mesh := _unit_box.duplicate() as BoxMesh
	mesh.material = material
	_multimesh(group_name, mesh, transforms, 160.0, false)


# ---- MultiMesh chunks -----------------------------------------------------------------------

## Draws `transforms` copies of `mesh`, as MultiMesh chunks hidden when far away.
func _multimesh(group_name: String, mesh: Mesh, transforms: Array[Transform3D], visible_range: float,
		shadows: bool) -> Array[GeometryInstance3D]:
	var made: Array[GeometryInstance3D] = []
	if transforms.is_empty():
		return made
	var chunks := {}
	for t in transforms:
		var key := Vector2i(floori(t.origin.x / CHUNK), floori(t.origin.z / CHUNK))
		if not chunks.has(key):
			chunks[key] = []
		chunks[key].append(t)
	var group := Node3D.new()
	group.name = group_name
	add_child(group)
	for key in chunks:
		var list: Array = chunks[key]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mesh
		multimesh.instance_count = list.size()
		for i in list.size():
			multimesh.set_instance_transform(i, list[i])
		var holder := MultiMeshInstance3D.new()
		holder.name = "Chunk_%d_%d" % [key.x, key.y]
		holder.multimesh = multimesh
		holder.visibility_range_end = visible_range
		holder.visibility_range_end_margin = 15.0
		holder.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if not shadows:
			holder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.add_child(holder)
		made.append(holder)
	return made
