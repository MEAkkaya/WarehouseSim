class_name Landscape
extends MeshInstance3D
## The scenery OUTSIDE the playable area: a sheer cliff wall round the whole town with a forested
## plateau on top (HillForest plants the trees), and mountain ranges further out in some
## directions (open, low rolling land in the others). The cliff is the town's sharp border: it
## starts a metre or two behind the invisible walls and rises about 30-50 m within a few metres,
## with a meandering lip and rock strata painted on the face. The tunnels are cut into it.
##
## The outline is NOT a clean square: the foot of the hills lies a different distance behind the border wall all the way
## round (`meadow_at`: from nothing up to `max_meadow` metres of open meadow, left alone near the tunnels, which are cut
## into the cliff), and the rise is steep in some places (a sheer cliff) and gentler in others (`cliff_width_at`: a rocky
## slope you can see from above). The vertex colours carry a little baked relief shading (a light from the north-west),
## so the hills read as hills in the top-down map as well.
##
## It is one generated mesh, built to be cheap:
##   - a RING of vertices round the border: closely spaced rows where the cliff is (so the face
##     is really steep), further and further apart out to the mountains (`reach`),
##   - quads that would be flat are skipped (the town's ground slab is already there), except the meadow between the
##     border wall and the hills, which has no slab and is drawn as a flat green skirt,
##   - no collision (the invisible border walls keep you inside), and no shadows.
## Distance fog melts the far peaks into the sky. Green near the town, dark green on the
## plateau, bare rock on the cliff face and high up, snow on the peaks.
##
## Replace it with a real model whenever you have one: delete the "Landscape" node
## (TownBuilder creates it) or tune the exports below.

## The terrain's zero height: a hair under the town's ground, so no flicker.
const BASE_Y := TownLayout.GROUND_TOP - 0.05
## Distances (metres beyond the border) of the rings of vertices: close together at the cliff.
const ROW_DISTANCES: Array[float] = [0.0, 0.75, 1.5, 2.25, 3.0, 3.75, 4.5, 5.25, 6.0, 6.75, 7.5, 8.25, 9.0, 10.0, 11.0,
		12.0, 14.0, 16.0, 18.0, 21.0, 24.0, 28.0, 32.0, 37.0, 43.0, 50.0, 58.0, 67.0, 77.0, 88.0, 100.0, 113.0, 127.0,
		142.0, 158.0, 175.0, 193.0, 212.0, 232.0, 253.0, 275.0, 298.0, 322.0, 347.0, 372.0]

## The playable area it surrounds (set by TownBuilder).
var inner: Rect2 = Rect2(-60, -95, 420, 395)
## How far the scenery reaches beyond the border, in metres (the crest of the ranges is
## about `ramp_distance` out; the rest is the short back slope that sinks out of sight).
@export var reach: float = 390.0
## Distance between the vertices along the border, in metres.
@export var edge_spacing: float = 4.0
## Height of the tallest peaks, in metres.
@export var max_height: float = 170.0
## Height of the low rolling hills where there are no mountains.
@export var valley_height: float = 12.0
## Distance beyond the border over which the land climbs from flat to full height.
@export var ramp_distance: float = 250.0
## Over the last metres of `reach` the land sinks below the ground (the hidden back side).
@export var back_slope: float = 110.0
@export var noise_seed: int = 11
@export_group("Cliff")
## Height of the plateau on top of the cliff (varies from 70% to 100% of this), in metres.
@export var cliff_height: float = 46.0
## Where the cliff face starts, metres beyond the border (it meanders by `cliff_jitter`)...
@export var cliff_start: float = 1.5
@export var cliff_jitter: float = 2.5
## ...and over how many metres it rises (smaller = steeper).
@export var cliff_width: float = 5.0
## The plateau falls away gently from this far behind the cliff to `plateau_end`.
@export var plateau_end: float = 170.0
@export_group("Outline")
## The most open meadow (metres) that can lie between the border wall and the foot of the hills.
@export var max_meadow: float = 42.0
## The widest rise of the cliff (metres): the gentlest rocky slopes.
@export var max_cliff_width: float = 42.0
## Strength of the baked relief shading (0 = none).
@export var relief_shading: float = 0.4

## The light the relief shading comes from (north-west and high).
const RELIEF_LIGHT := Vector3(-0.5, 0.7, -0.5)
## Height of the meadow skirt (the same as the ground slab's top).
const MEADOW_LIFT := 0.05

var _noise := FastNoiseLite.new()
var _cliff_noise := FastNoiseLite.new()
var _shape_noise := FastNoiseLite.new()


func _ready() -> void:
	_noise.seed = noise_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 4
	_noise.frequency = 0.0035
	_cliff_noise.seed = noise_seed + 5
	_cliff_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_cliff_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_cliff_noise.fractal_octaves = 3
	_cliff_noise.frequency = 0.012
	_shape_noise.seed = noise_seed + 23
	_shape_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_shape_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_shape_noise.fractal_octaves = 2
	_shape_noise.frequency = 0.0075
	mesh = _build_mesh()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	TerrainDetail.apply_rock(material)   # rocky bumps (strongest on the cliff faces)
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Distance from `p` to the playable rectangle (0 inside it).
func distance_outside(p: Vector2) -> float:
	var dx := maxf(maxf(inner.position.x - p.x, p.x - inner.end.x), 0.0)
	var dy := maxf(maxf(inner.position.y - p.y, p.y - inner.end.y), 0.0)
	return Vector2(dx, dy).length()


## The nearest point of the border (the playable rectangle's edge) to `p`.
func _border_point(p: Vector2) -> Vector2:
	return p.clamp(inner.position, inner.end)


## 0 at a tunnel portal (the cliff must stand right behind it), 1 once you are 90 m along the border from one.
func _tunnel_free(q: Vector2) -> float:
	var nearest := INF
	for tunnel in TownLayout.TUNNELS:
		nearest = minf(nearest, q.distance_to(tunnel.spot as Vector2))
	return smoothstep(25.0, 90.0, nearest)


## Metres of open meadow between the border wall and the foot of the hills at the part of the border nearest to `p`.
func meadow_at(p: Vector2) -> float:
	var q := _border_point(p)
	var n := _shape_noise.get_noise_2d(q.x, q.y) * 0.5 + 0.5
	return max_meadow * smoothstep(0.42, 0.74, n) * _tunnel_free(q)


## How many metres the cliff takes to rise (small = sheer, large = a rocky slope), at the part of the border nearest to `p`.
func cliff_width_at(p: Vector2) -> float:
	var q := _border_point(p)
	var n := _shape_noise.get_noise_2d(q.x + 700.0, q.y - 300.0) * 0.5 + 0.5
	return lerpf(cliff_width, max_cliff_width, smoothstep(0.35, 0.75, n) * _tunnel_free(q))


## 0..1: is there a mountain range in this direction (seen from the middle of the town)?
func mountain_amount(x: float, z: float) -> float:
	var angle := atan2(z - inner.get_center().y, x - inner.get_center().x)
	var m := _noise.get_noise_2d(cos(angle) * 140.0 + 1000.0, sin(angle) * 140.0)
	return smoothstep(-0.3, 0.12, m)


## Terrain height above the town's ground at world (x, z). Negative = hidden below it.
func height_at(x: float, z: float) -> float:
	var at := Vector2(x, z)
	# d: metres beyond the FOOT of the hills (negative on the meadow between them and the border wall)
	var d := distance_outside(at) - meadow_at(at)
	var ramp := smoothstep(6.0, ramp_distance, d)
	var n := _noise.get_noise_2d(x, z) * 0.5 + 0.5            # 0..1
	var ridges := 1.0 - absf(_noise.get_noise_2d(x * 1.7 + 300.0, z * 1.7))  # sharp crests
	var peak := lerpf(valley_height, max_height, mountain_amount(x, z))
	var h := ramp * ramp * peak * (0.25 + 0.55 * n * n + 0.35 * ridges * n) + ramp * n * 5.0
	h = maxf(h, _cliff(x, z, d, cliff_width_at(at)))
	h = maxf(h, MEADOW_LIFT * (1.0 - smoothstep(0.0, 3.0, d)))   # (the meadow skirt lies level with the town's ground)
	# The back slope: past the crest the land sinks into the ground and is never drawn.
	var sink := smoothstep(reach - back_slope, reach, d)
	return h * (1.0 - sink) - sink * 4.0


## The cliff and the plateau on top of it: 0 at the border, then a steep face, then a plateau
## that rolls a little and falls away gently far behind the cliff.
func _cliff(x: float, z: float, d: float, width: float) -> float:
	var edge := cliff_start + _cliff_noise.get_noise_2d(x * 2.5, z * 2.5) * cliff_jitter   # the lip meanders
	var face := smoothstep(edge, edge + width, d)
	if face <= 0.0:
		return 0.0
	var n := _cliff_noise.get_noise_2d(x, z) * 0.5 + 0.5
	var top := cliff_height * (0.7 + 0.3 * n)
	var rolling := 1.0 + 0.12 * _noise.get_noise_2d(x * 3.0, z * 3.0)
	var back := 1.0 - smoothstep(plateau_end - 90.0, plateau_end, d)
	return top * rolling * face * back


func _color_at(height: float, slope: float, x: float, z: float) -> Color:
	var grass := Color(0.34, 0.52, 0.27)
	var forest := Color(0.16, 0.32, 0.18)
	var rock := Color(0.4, 0.36, 0.32)
	var snow := Color(0.93, 0.94, 0.96)
	var color := grass.lerp(forest, smoothstep(0.5, 7.0, height))
	# (bare rock from about 35 degrees up, in patches: a rocky hillside seen from above, not just a thin grey rim)
	var patchy := _cliff_noise.get_noise_2d(x * 0.9 + 40.0, z * 0.9 - 80.0) * 0.12
	var steep := smoothstep(0.2, 0.5, slope + patchy)
	# rock: horizontal strata, vertical streaks along the wall, darker at the foot
	var strata := 0.84 + 0.16 * sin(height * 2.1 + _cliff_noise.get_noise_2d(x * 4.0, z * 4.0) * 7.0)
	var streaks := 0.82 + 0.36 * (_cliff_noise.get_noise_2d(x * 1.6 + 70.0, z * 1.6) * 0.5 + 0.5)
	var foot := 0.7 + 0.3 * smoothstep(0.0, 14.0, height)
	var tone := strata * streaks * foot
	color = color.lerp(Color(rock.r * tone, rock.g * tone, rock.b * tone, 1.0), clampf(steep + smoothstep(70.0, 110.0, height), 0.0, 1.0))
	return color.lerp(snow, smoothstep(140.0, 175.0, height))


# ---- The mesh -----------------------------------------------------------------------------

## The columns of the ring: {base (a point on the border), normal (pointing away from the town)}.
func _ring_columns() -> Array[Dictionary]:
	var columns: Array[Dictionary] = []
	var x0 := inner.position.x
	var z0 := inner.position.y
	var x1 := inner.end.x
	var z1 := inner.end.y
	var corner_steps := 8
	# clockwise from the north-west corner: north edge, NE corner, east edge, SE corner...
	var edges := [
		[Vector2(x0, z0), Vector2(x1, z0), Vector2(0, -1)],
		[Vector2(x1, z0), Vector2(x1, z1), Vector2(1, 0)],
		[Vector2(x1, z1), Vector2(x0, z1), Vector2(0, 1)],
		[Vector2(x0, z1), Vector2(x0, z0), Vector2(-1, 0)],
	]
	for k in 4:
		var a: Vector2 = edges[k][0]
		var b: Vector2 = edges[k][1]
		var normal: Vector2 = edges[k][2]
		var count := maxi(1, roundi(a.distance_to(b) / edge_spacing))
		for i in count:
			columns.append({"base": a.lerp(b, float(i) / count), "normal": normal})
		# the corner at `b`: the normal turns to the next edge's normal
		var next_normal: Vector2 = edges[(k + 1) % 4][2]
		var from_angle := normal.angle()
		var to_angle := next_normal.angle()
		var delta := wrapf(to_angle - from_angle, -PI, PI)
		for s in range(0, corner_steps):
			columns.append({"base": b, "normal": Vector2.from_angle(from_angle + delta * float(s) / corner_steps)})
	return columns


func _build_mesh() -> ArrayMesh:
	var columns := _ring_columns()
	var column_count := columns.size()
	var row_count := ROW_DISTANCES.size() + 2   # (two extra rows span the meadow, the rest start at the foot of the hills)
	var heights := PackedFloat32Array()
	heights.resize(column_count * row_count)
	var points: Array[Vector2] = []
	points.resize(column_count * row_count)
	var row_distance := PackedFloat32Array()   # the distance of every vertex from the border
	row_distance.resize(column_count * row_count)
	for c in column_count:
		var meadow := meadow_at(columns[c].base as Vector2)
		for r in row_count:
			var away := 0.0 if r == 0 else (meadow * 0.5 if r == 1 else meadow + ROW_DISTANCES[r - 2])
			var p: Vector2 = (columns[c].base as Vector2) + (columns[c].normal as Vector2) * away
			points[c * row_count + r] = p
			row_distance[c * row_count + r] = away
			heights[c * row_count + r] = height_at(p.x, p.y)
	# Only the vertices of quads that are actually drawn become part of the mesh.
	var used := {}
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for c in column_count:
		var next := (c + 1) % column_count
		for r in row_count - 1:
			var corner_ids := [c * row_count + r, next * row_count + r, c * row_count + r + 1, next * row_count + r + 1]
			var highest := -INF
			for id: int in corner_ids:
				highest = maxf(highest, heights[id])
			# (the meadow is flat but has no slab under it: drawn; a quad squeezed to nothing by a zero meadow: not)
			var in_meadow: bool = r < 2 and row_distance[corner_ids[2]] - row_distance[corner_ids[0]] > 0.01
			if highest < 0.3 and not in_meadow:
				continue  # flat or sunk: nothing to see
			for id: int in corner_ids:
				if not used.has(id):
					used[id] = vertices.size()
					var p := points[id]
					var d := distance_outside(p)
					var step := 1.0 if d < 14.0 else 4.0
					var normal := Vector3(height_at(p.x - step, p.y) - height_at(p.x + step, p.y), 2.0 * step,
							height_at(p.x, p.y - step) - height_at(p.x, p.y + step)).normalized()
					vertices.append(Vector3(p.x, BASE_Y + heights[id], p.y))
					normals.append(normal)
					var color := _color_at(heights[id], 1.0 - normal.y, p.x, p.y)
					var light := RELIEF_LIGHT.normalized()
					var shade := clampf(1.0 + relief_shading * (normal.dot(light) - light.y), 0.6, 1.25)
					colors.append(Color(color.r * shade, color.g * shade, color.b * shade, 1.0))
			# (clockwise seen from above: Godot's front side)
			indices.append_array([used[corner_ids[0]], used[corner_ids[2]], used[corner_ids[1]],
					used[corner_ids[1]], used[corner_ids[2]], used[corner_ids[3]]])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var array_mesh := ArrayMesh.new()
	if not vertices.is_empty():
		array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return array_mesh
