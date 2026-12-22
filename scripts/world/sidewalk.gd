@tool
class_name Sidewalk
extends Path3D
## One sidewalk, as a node of the scene (Town/Sidewalks): a paved strip `width` wide along this Path3D, with a kerb stone on
## the side you choose. Two points make a straight slab; add points (Ctrl+click) for a bend. Move the node, or drag its
## points: the paving REPEATS along the line, it is never stretched, so one long piece is fine. The node sits at the TOP of the
## slab (y = 0.177 on the flat ground) with its points at y = 0.
##
## Only the mesh is built here (and, in the game, its collision); nothing is saved in the scene but the line and the settings.
## Keep it free of anything that needs the game (autoloads and so on): it runs in the editor.

enum Kerb { LEFT, RIGHT, BOTH, NONE }   # seen walking from the first point to the last

@export var width: float = 2.0:
	set(value):
		width = maxf(value, 0.3)
		_refresh()
@export var kerb: Kerb = Kerb.BOTH:
	set(value):
		kerb = value
		_refresh()
## Rounds off the corners between points (metres on each side of a point). 0 = sharp.
@export var smoothing: float = 0.0:
	set(value):
		smoothing = value
		_refresh()

## How far the sides reach down from the top (into the ground).
const DEPTH := 0.107
## The texture: the kerb stone is its left KERB_U, the rest is slabs, TILE_ACROSS metres to the whole width.
const KERB_WIDE := 0.25
const KERB_U := 0.125
const TILE_ACROSS := 2.0
const TILE_ALONG := 2.2
## Slabs in the texture, one after another, each a little different, so the repeat does not show.
const SLABS := 4

static var _material: StandardMaterial3D = null

var _holder: Node3D = null
var _built_scale := Vector3.ONE


func _ready() -> void:
	curve_changed.connect(_refresh)
	set_notify_transform(Engine.is_editor_hint())
	_refresh()


## Scaling the node in the editor makes it longer (or wider apart at the points) without stretching the paving.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and not global_basis.get_scale().is_equal_approx(_built_scale):
		_refresh()


func _refresh() -> void:
	if not is_node_ready():
		return
	if _holder != null:
		remove_child(_holder)
		_holder.queue_free()
		_holder = null
	if curve == null or curve.point_count < 2:
		return
	_built_scale = global_basis.get_scale()
	var line := PackedVector2Array()
	for i in curve.point_count:
		var p := curve.get_point_position(i) * _built_scale
		if line.is_empty() or line[line.size() - 1].distance_to(Vector2(p.x, p.z)) > 0.02:
			line.append(Vector2(p.x, p.z))
	if smoothing > 0.0:
		line = TownRoad.smooth_polyline(line, smoothing)
	if line.size() < 2:
		return
	var mesh := _build_mesh(line)
	_holder = Node3D.new()
	_holder.name = "Built"
	_holder.scale = Vector3.ONE / _built_scale
	add_child(_holder, false, Node.INTERNAL_MODE_BACK)   # not owned: never saved in the scene
	var view := MeshInstance3D.new()
	view.name = "Mesh"
	view.mesh = mesh
	view.material_override = _get_material()
	_holder.add_child(view)
	if Engine.is_editor_hint():
		return
	var body := StaticBody3D.new()
	body.name = "Body"
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	_holder.add_child(body)


func _build_mesh(line: PackedVector2Array) -> ArrayMesh:
	var count := line.size()
	# the sideways direction at each point (mitred at a bend) and how far along the line it is
	var sides := PackedVector2Array()
	var along := PackedFloat32Array()
	var total := 0.0
	for i in count:
		var d_in := (line[i] - line[i - 1]).normalized() if i > 0 else Vector2.ZERO
		var d_out := (line[i + 1] - line[i]).normalized() if i < count - 1 else Vector2.ZERO
		if d_in == Vector2.ZERO:
			d_in = d_out
		if d_out == Vector2.ZERO:
			d_out = d_in
		var mid := (d_in + d_out).normalized()
		var normal := Vector2(-mid.y, mid.x)   # points to the RIGHT of the way along
		sides.append(normal / maxf(0.4, normal.dot(Vector2(-d_in.y, d_in.x))))
		if i > 0:
			total += line[i].distance_to(line[i - 1])
		along.append(total / (TILE_ALONG * SLABS))
	# the bands across the top, left to right: [from, to, u_from, u_to]
	var half := width * 0.5
	var bands: Array = []
	var left := -half
	var right := half
	if kerb == Kerb.LEFT or kerb == Kerb.BOTH:
		bands.append([-half, -half + KERB_WIDE, 0.008, KERB_U])
		left += KERB_WIDE
	if kerb == Kerb.RIGHT or kerb == Kerb.BOTH:
		right -= KERB_WIDE
	var slab_run := (1.0 - KERB_U) * TILE_ACROSS
	var at := left
	while at < right - 0.001:
		var next := minf(at + slab_run, right)
		bands.append([at, next, KERB_U, KERB_U + (next - at) / TILE_ACROSS])
		at = next
	if kerb == Kerb.RIGHT or kerb == Kerb.BOTH:
		bands.append([right, half, KERB_U, 0.008])
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var tris := PackedInt32Array()
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
		var base := verts.size()
		verts.append_array(PackedVector3Array([a, b, c, d]))
		uvs.append_array(PackedVector2Array([ua, ub, uc, ud]))
		for k in 4:
			normals.append(n)
		for t: Array in [[0, 1, 2], [0, 2, 3]]:
			var pa := verts[base + t[0]]
			var pb := verts[base + t[1]]
			var pc := verts[base + t[2]]
			# (Godot's front faces are clockwise seen from the side they face)
			if (pb - pa).cross(pc - pa).dot(n) > 0.0:
				tris.append_array(PackedInt32Array([base + t[0], base + t[2], base + t[1]]))
			else:
				tris.append_array(PackedInt32Array([base + t[0], base + t[1], base + t[2]]))
	var point := func(i: int, off: float, y: float) -> Vector3:
		var p := line[i] + sides[i] * off
		return Vector3(p.x, y, p.y)
	for i in count - 1:
		for band: Array in bands:
			quad.call(point.call(i, band[0], 0.0), point.call(i, band[1], 0.0), point.call(i + 1, band[1], 0.0), point.call(i + 1, band[0], 0.0),
					Vector3.UP, Vector2(band[2], along[i]), Vector2(band[3], along[i]), Vector2(band[3], along[i + 1]), Vector2(band[2], along[i + 1]))
		for edge: float in [-half, half]:
			var out := (sides[i] + sides[i + 1]).normalized() * signf(edge)
			quad.call(point.call(i, edge, 0.0), point.call(i + 1, edge, 0.0), point.call(i + 1, edge, -DEPTH), point.call(i, edge, -DEPTH),
					Vector3(out.x, 0.0, out.y), Vector2(0.02, along[i]), Vector2(0.02, along[i + 1]), Vector2(0.06, along[i + 1]), Vector2(0.06, along[i]))
	for end: int in [0, count - 1]:
		var other: int = 1 if end == 0 else count - 2
		var out := (line[end] - line[other]).normalized()
		var across := width / TILE_ACROSS
		quad.call(point.call(end, -half, 0.0), point.call(end, half, 0.0), point.call(end, half, -DEPTH), point.call(end, -half, -DEPTH),
				Vector3(out.x, 0.0, out.y), Vector2(KERB_U, 0.0), Vector2(KERB_U + across, 0.0), Vector2(KERB_U + across, 0.02), Vector2(KERB_U, 0.02))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = tris
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _get_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.albedo_texture = _make_tile_texture()
		_material.roughness = 0.92
		_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return _material


## Worn paving: SLABS slabs in a row, warm grey, each its own shade, with dirt in blotches and in the joints, and a
## kerb stone at the left (x = 0).
static func _make_tile_texture() -> ImageTexture:
	var wide := 128
	var long := 128
	var image := Image.create(wide, long * SLABS, false, Image.FORMAT_RGB8)
	var noise := RandomNumberGenerator.new()
	noise.seed = 7
	var blots := FastNoiseLite.new()
	blots.seed = 11
	blots.frequency = 0.035
	var shades: Array[float] = [0.66, 0.62, 0.68, 0.635]
	for y in long * SLABS:
		var within := y % long
		for x in wide:
			var shade: float = shades[y / long] + noise.randf_range(-0.028, 0.028)
			shade -= maxf(0.0, blots.get_noise_2d(x, y)) * 0.16
			if within < 3 or x < 1:
				shade = 0.44 + noise.randf_range(-0.04, 0.04)   # the joint
			elif within < 6:
				shade += 0.035
			elif x < 14:
				shade = 0.58 + noise.randf_range(-0.03, 0.03) - maxf(0.0, blots.get_noise_2d(x, y)) * 0.1   # the kerb stone
			elif x < 16:
				shade = 0.46
			if noise.randf() < 0.012:
				shade -= 0.14
			image.set_pixel(x, y, Color(shade, shade * 0.977, shade * 0.94))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
