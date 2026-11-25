class_name TerraceBlock
extends MeshInstance3D
## A piece of ground with a SLOPE STRUCTURE: flat, then a slope, then flat, then a slope. It is a
## rectangle (`size`, centred on the node) whose height follows `profile` along its local Z axis
## (a list of (z, height) pairs: the ground is flat where two neighbours have the same height and
## sloped where they differ). The two sides along Z taper down to the normal ground over
## `side_slope` metres, so the block melts into the town. Solid (a trimesh collider), no shadows
## cast, vertex-coloured grass: slopes are a little darker and earthier than the flat parts.
##
## Heights are metres above the town's ground (the node sits ON the ground: y = ground top).
## Use several blocks, or one block with a longer profile, for a bigger hillside. Houses stand
## on the flat parts (put the house's y at the profile height). Hide the joins with stairs, rocks,
## bushes and trees around the slopes (see scenes/buildings/american_suburb.tscn).
## Nothing grows on it by itself: TownBuilder treats it as a building (it keeps vegetation off).

## Width (x) and length (z) of the block, in metres.
@export var size: Vector2 = Vector2(47.4, 41.4)
## (z, height) pairs along the block, z measured from the middle (-size.y/2 .. +size.y/2), ascending.
## The first and last should be 0 (they meet the normal ground).
@export var profile: PackedVector2Array = PackedVector2Array([
		Vector2(-20.7, 0.0), Vector2(-19.0, 0.0), Vector2(-13.0, 1.6), Vector2(-9.0, 1.6),
		Vector2(-5.0, 0.9), Vector2(9.0, 0.9), Vector2(15.0, 0.0), Vector2(20.7, 0.0)])
## How far the sides slope down to the normal ground, in metres.
@export var side_slope: float = 1.7
## Lift above the ground so the block never flickers against it, in metres.
@export var lift: float = 0.012
## The colours of the flat parts and of the slopes (the same green as the town's ground).
@export var grass_color: Color = Color(0.36, 0.52, 0.32)
@export var slope_color: Color = Color(0.4, 0.5, 0.28)


func _ready() -> void:
	mesh = _build_mesh()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	TerrainDetail.apply_grass(material)
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var body := StaticBody3D.new()
	body.name = "Collision"
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	add_child(body)


## The height of the block at local (x, z), in metres above the ground (0 outside it).
func height_at(x: float, z: float) -> float:
	if absf(x) > size.x / 2.0 or absf(z) > size.y / 2.0 or profile.size() < 2:
		return 0.0
	var h := 0.0
	for i in profile.size() - 1:
		var a := profile[i]
		var b := profile[i + 1]
		if z >= a.x and z <= b.x:
			h = lerpf(a.y, b.y, (z - a.x) / maxf(b.x - a.x, 0.0001))
			break
	var edge := minf(size.x / 2.0 - absf(x), side_slope) / maxf(side_slope, 0.0001)
	return h * clampf(edge, 0.0, 1.0)


func _build_mesh() -> ArrayMesh:
	# the grid lines: the sides and where they taper, and every profile key in z
	var xs: Array[float] = [-size.x / 2.0, -size.x / 2.0 + side_slope, size.x / 2.0 - side_slope, size.x / 2.0]
	var zs: Array[float] = []
	for key in profile:
		zs.append(key.x)
	# a few extra lines across the long flat parts keep the colours and the shape even
	var extra: Array[float] = []
	for i in xs.size() - 1:
		var steps := int((xs[i + 1] - xs[i]) / 6.0)
		for k in range(1, steps + 1):
			extra.append(xs[i] + (xs[i + 1] - xs[i]) * k / (steps + 1))
	xs.append_array(extra)
	xs.sort()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for r in zs.size():
		for c in xs.size():
			var x := xs[c]
			var z := zs[r]
			var h := height_at(x, z)
			var step := 0.5
			var normal := Vector3(height_at(x - step, z) - height_at(x + step, z), 2.0 * step,
					height_at(x, z - step) - height_at(x, z + step)).normalized()
			vertices.append(Vector3(x, h + lift, z))
			normals.append(normal)
			var tilt := clampf((1.0 - normal.y) * 6.0, 0.0, 1.0)
			var tint := 0.94 + 0.12 * sin(x * 0.7) * cos(z * 0.5)
			# (vertex colours are read as linear, the exports are sRGB colours)
			colors.append((grass_color.lerp(slope_color, tilt) * tint).srgb_to_linear())
	var columns := xs.size()
	for r in zs.size() - 1:
		for c in columns - 1:
			var a := r * columns + c
			var b := a + 1
			var d := a + columns
			var e := d + 1
			# (clockwise seen from above: Godot's front side)
			indices.append_array([a, b, d, b, e, d])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var array_mesh := ArrayMesh.new()
	array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return array_mesh
