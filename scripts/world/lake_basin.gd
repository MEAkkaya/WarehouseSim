class_name LakeBasin
extends Node3D
## Digs the lakes: for every TownLake of the scene it builds, into a rectangular hole in the ground slab, the ground round
## the shore, a SHEER rocky bank (a cliff down into the water) and the lake bed, as one mesh with a collider. The water
## (assets/shaders/lake_water.gdshader) lies EDGE_DEPTH below the ground. Where the lake's sand disc (the `BeachSand` node
## of the scene) reaches the shore, the cliff gives way to a sandy slope you can walk into the water on; anywhere else you
## get out by jumping at the bank (Player climbs up). The TownLake node stays the handle you move, turn and scale in the
## editor; everything here follows it.

const G := TownLayout.GROUND_TOP
## How far the water surface lies below the ground.
const EDGE_DEPTH := 1.0
## Water under the surface right at the foot of the bank, and in the middle of the lake.
const SHORE_DEPTH := 1.5
const MAX_DEPTH := 3.2
## Points round the shore.
const SEGMENTS := 144
## How ragged the shore line is (metres in and out).
const RAGGED := 0.5
## Ground built round the shore, out to this far beyond the lake (the rest of the slab starts there).
const MARGIN := 4.0
## The sand patch lies a hair above the ground (as the sand disc did).
const SAND_LIFT := 0.02

## The bank from the top down, as [metres out from the shore line, height below the ground]: the rock cliff, with its
## ledges and overhangs, and the beach's slope. Same number of points, so one turns smoothly into the other.
const CLIFF: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(-0.06, 0.34), Vector2(0.16, 0.78), Vector2(-0.22, 1.22),
		Vector2(-0.05, 1.82), Vector2(-0.45, 2.5)]
const BEACH: Array[Vector2] = [Vector2(2.8, 0.0), Vector2(1.6, 0.34), Vector2(0.55, 0.78), Vector2(-0.4, 1.22),
		Vector2(-1.4, 1.82), Vector2(-2.6, 2.5)]

const GRASS := Color(0.36, 0.52, 0.32)
const SAND := Color(0.83, 0.77, 0.57)
const WET_SAND := Color(0.62, 0.55, 0.38)
const LIP := Color(0.3, 0.24, 0.16)
const ROCK: Array[Color] = [Color(0.3, 0.24, 0.16), Color(0.52, 0.49, 0.44), Color(0.43, 0.41, 0.38), Color(0.5, 0.45, 0.38),
		Color(0.33, 0.34, 0.33), Color(0.2, 0.24, 0.25)]
const BED_SHALLOW := Color(0.5, 0.45, 0.33)
const BED_DEEP := Color(0.07, 0.1, 0.12)

## One entry per lake: {name, center, radius, axis, has_sand, sand_center, sand_radius}.
var lakes: Array[Dictionary] = []

var _materials: Array[StandardMaterial3D] = []

enum Surface { GROUND, SAND_PATCH, ROCK_WALL }


## The triangles of one surface, being collected.
class Soup:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()


## The numbers of one lake. `sand` = the disc that marks the sand patch (or null).
static func describe(lake: TownLake, sand: MeshInstance3D) -> Dictionary:
	var info := {"name": String(lake.name), "center": lake.get_center(), "radius": lake.get_radius(), "axis": lake.get_axis(),
			"has_sand": sand != null, "sand_center": Vector2.ZERO, "sand_radius": Vector2.ONE}
	if sand != null:
		info["sand_center"] = Vector2(sand.global_position.x, sand.global_position.z)
		info["sand_radius"] = Vector2(sand.global_transform.basis.x.length(), sand.global_transform.basis.z.length())
	return info


## The surface of the water.
static func water_level() -> float:
	return G - EDGE_DEPTH


## The rectangle cut out of the ground for this lake (the lake, its ragged shore and its sand).
static func hole_rect(info: Dictionary) -> Rect2:
	var rect := TownLayout.lake_bounds(info).grow(MARGIN)
	if info.has_sand:
		var sand_center: Vector2 = info.sand_center
		var sand_radius: Vector2 = info.sand_radius
		rect = rect.merge(Rect2(sand_center - sand_radius, sand_radius * 2.0))
	return rect


## Builds lake `index` (mesh + collider) as a child of this node.
func build(index: int) -> void:
	var info := lakes[index]
	var rect := hole_rect(info)
	var center: Vector2 = info.center
	var random := RandomNumberGenerator.new()
	random.seed = hash(info.name)
	var noise := FastNoiseLite.new()
	noise.seed = random.seed & 0xffff
	noise.frequency = 1.0

	# The directions out from the middle: evenly round, plus the four corners of the hole so the ground fills it exactly.
	var angles: Array[float] = []
	for k in SEGMENTS:
		angles.append(TAU * k / SEGMENTS - PI)
	for corner: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		angles.append((corner - center).angle())
	angles.sort()

	var count := angles.size()
	var dirs := PackedVector2Array()
	var shore := PackedFloat32Array()   # how far out the shore line is in that direction
	var outer := PackedVector2Array()   # ...and the edge of the hole
	var beach := PackedFloat32Array()   # 0 = cliff, 1 = sand slope
	for angle: float in angles:
		var dir := Vector2(cos(angle), sin(angle))
		var axis: Vector2 = info.axis
		var radius: Vector2 = info.radius
		var reach := 1.0 / Vector2(dir.dot(axis) / radius.x, dir.dot(axis.orthogonal() * -1.0) / radius.y).length()
		var rough := noise.get_noise_2d(cos(angle) * 9.0, sin(angle) * 9.0) * 1.6 + random.randf_range(-0.25, 0.25)
		var at := reach + clampf(rough, -1.0, 1.0) * RAGGED
		dirs.append(dir)
		shore.append(at)
		outer.append(center + dir * _to_edge(center, dir, rect))
		beach.append(1.0 if info.has_sand and TownLayout.ellipse_value(center + dir * (reach + 1.0), info.sand_center, info.sand_radius) <= 1.0 else 0.0)
	# (the cliff turns into the beach over a few points, not in one step)
	for round_off in 6:
		var smoothed := beach.duplicate()
		for i in count:
			smoothed[i] = (beach[(i - 1 + count) % count] + beach[i] * 2.0 + beach[(i + 1) % count]) / 4.0
		beach = smoothed

	var soups: Array[Soup] = [Soup.new(), Soup.new(), Soup.new()]

	# the bank, ring by ring down
	var bank: Array = []
	for level in CLIFF.size():
		var ring := PackedVector3Array()
		for i in count:
			var step := CLIFF[level].lerp(BEACH[level], beach[i])
			var jag := random.randf_range(-0.14, 0.14) * (1.0 - beach[i]) if level > 0 else 0.0
			var p := center + dirs[i] * (shore[i] + step.x + jag)
			var lift := SAND_LIFT if level == 0 and _in_sand(p) else 0.0
			ring.append(Vector3(p.x, G - step.y + lift, p.y))
		bank.append(ring)
	for level in CLIFF.size() - 1:
		for i in count:
			var j := (i + 1) % count
			var a: Vector3 = bank[level][i]
			var b: Vector3 = bank[level][j]
			var c: Vector3 = bank[level + 1][j]
			var d: Vector3 = bank[level + 1][i]
			var sandy := beach[i] + beach[j] > 0.9
			var tint := random.randf_range(0.9, 1.1)
			var top: Color = (SAND if level < 2 else WET_SAND) if sandy else ROCK[level] * tint
			var bottom: Color = (SAND if level < 1 else WET_SAND) if sandy else ROCK[level + 1] * tint
			var surface: int = Surface.SAND_PATCH if sandy else Surface.ROCK_WALL
			var inward := Vector3(-dirs[i].x, 0.35, -dirs[i].y)
			_triangle(soups[surface], a, b, c, top, top, bottom, inward)
			_triangle(soups[surface], a, c, d, top, bottom, bottom, inward)

	# the ground from the top of the bank out to the edge of the hole (finer near the shore, for the sand's outline)
	var steps: Array[float] = [0.0, 0.04, 0.1, 0.18, 0.28, 0.4, 0.55, 0.75, 1.0]
	for s in steps.size() - 1:
		for i in count:
			var j := (i + 1) % count
			var rim_a: Vector3 = bank[0][i]
			var rim_b: Vector3 = bank[0][j]
			var from_a := Vector2(rim_a.x, rim_a.z)
			var from_b := Vector2(rim_b.x, rim_b.z)
			var a := _ground_point(from_a.lerp(outer[i], steps[s]))
			var b := _ground_point(from_b.lerp(outer[j], steps[s]))
			var c := _ground_point(from_b.lerp(outer[j], steps[s + 1]))
			var d := _ground_point(from_a.lerp(outer[i], steps[s + 1]))
			if s == 0:   # (the very edge is the cliff's own top: no crack between the two)
				a = rim_a
				b = rim_b
			for corners: Array in [[a, b, c], [a, c, d]]:
				var middle: Vector3 = (corners[0] + corners[1] + corners[2]) / 3.0
				var at := Vector2(middle.x, middle.z)
				if _in_other_lake(at, index):
					continue
				var sandy := _in_sand(at)
				var color := SAND if sandy else (LIP.lerp(GRASS, 0.55) if s == 0 else GRASS)
				_triangle(soups[Surface.SAND_PATCH if sandy else Surface.GROUND], corners[0], corners[1], corners[2], color, color, color, Vector3.UP)

	# the bed, from the foot of the bank to the middle
	var rings: Array[float] = [1.0, 0.86, 0.68, 0.48, 0.26, 0.0]
	var foot: PackedVector3Array = bank[CLIFF.size() - 1]
	var foot_depth := EDGE_DEPTH + SHORE_DEPTH
	for r in rings.size() - 1:
		for i in count:
			var j := (i + 1) % count
			var quad: Array[Vector3] = []
			var tones: Array[Color] = []
			for pair: Array in [[i, rings[r]], [j, rings[r]], [j, rings[r + 1]], [i, rings[r + 1]]]:
				var edge: Vector3 = foot[pair[0]]
				var scale: float = pair[1]
				var depth := lerpf(foot_depth, EDGE_DEPTH + MAX_DEPTH, 1.0 - scale * scale)
				quad.append(Vector3(center.x + (edge.x - center.x) * scale, G - depth, center.y + (edge.z - center.y) * scale))
				tones.append(BED_SHALLOW.lerp(BED_DEEP, smoothstep(0.0, 1.0, (1.0 - scale) * 1.6)))
			_triangle(soups[Surface.GROUND], quad[0], quad[1], quad[2], tones[0], tones[1], tones[2], Vector3.UP)
			if rings[r + 1] > 0.0:
				_triangle(soups[Surface.GROUND], quad[0], quad[2], quad[3], tones[0], tones[2], tones[3], Vector3.UP)

	var mesh := ArrayMesh.new()
	for s in 3:
		var soup := soups[s]
		if soup.points.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = soup.points
		arrays[Mesh.ARRAY_NORMAL] = soup.normals
		arrays[Mesh.ARRAY_COLOR] = soup.colors
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _material(s))
	var body := StaticBody3D.new()
	body.name = "Bed_%s" % info.name
	add_child(body)
	var instance := MeshInstance3D.new()
	instance.name = "Mesh"
	instance.mesh = mesh
	body.add_child(instance)
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	var shape := mesh.create_trimesh_shape()
	shape.backface_collision = true   # (a thin bank: solid from either side)
	collision.shape = shape
	body.add_child(collision)


## One flat-shaded triangle whose front looks along `facing`.
func _triangle(soup: Soup, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, facing: Vector3) -> void:
	var cross := (b - a).cross(c - a)
	if cross.length_squared() < 0.000001:
		return
	# (Godot's front faces are clockwise: their right-hand normal points away from the viewer)
	if cross.dot(facing) > 0.0:
		var swap := b
		b = c
		c = swap
		var tone := cb
		cb = cc
		cc = tone
		cross = -cross
	var normal := -cross.normalized()
	soup.points.append_array(PackedVector3Array([a, b, c]))
	soup.normals.append_array(PackedVector3Array([normal, normal, normal]))
	soup.colors.append_array(PackedColorArray([ca, cb, cc]))


## How far from `from` along `dir` the edge of `rect` is.
static func _to_edge(from: Vector2, dir: Vector2, rect: Rect2) -> float:
	var best := INF
	if absf(dir.x) > 0.0001:
		best = minf(best, ((rect.end.x if dir.x > 0.0 else rect.position.x) - from.x) / dir.x)
	if absf(dir.y) > 0.0001:
		best = minf(best, ((rect.end.y if dir.y > 0.0 else rect.position.y) - from.y) / dir.y)
	return best


func _ground_point(p: Vector2) -> Vector3:
	return Vector3(p.x, G + (SAND_LIFT if _in_sand(p) else 0.0), p.y)


func _in_sand(p: Vector2) -> bool:
	for info in lakes:
		if info.has_sand and TownLayout.ellipse_value(p, info.sand_center, info.sand_radius) <= 1.0:
			return true
	return false


## (Two lakes close together: one's flat ground must not roof over the other's water.)
func _in_other_lake(p: Vector2, own: int) -> bool:
	for k in lakes.size():
		if k != own and TownLayout.lake_value(p, lakes[k]) < 1.02:
			return true
	return false


func _material(surface: int) -> StandardMaterial3D:
	if _materials.is_empty():
		for s in 3:
			var material := StandardMaterial3D.new()
			material.vertex_color_use_as_albedo = true
			material.vertex_color_is_srgb = true
			material.roughness = 1.0
			if s == Surface.GROUND:
				TerrainDetail.apply_grass(material)
			else:
				TerrainDetail.apply_gravel(material)
			_materials.append(material)
	return _materials[surface]
