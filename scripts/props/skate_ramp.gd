@tool
class_name SkateRamp
extends StaticBody3D
## A skate ramp made from a few numbers (a quarter pipe or a straight kicker), with its mesh and collision built when it
## loads, so you can move, turn and resize it in the editor. You ride UP it towards its local -z: the foot is at z = 0.
## With a `deck` there is a platform behind the top; the deck is a box, so its edge can be ground like any other
## (the metal coping marks it). `open_frame` makes it look knocked together: loose sheets on a timber frame you can see
## under, instead of a smooth closed block (what you ride and bump into is the same either way).

@export var curved: bool = true:              ## true: a quarter pipe, false: a flat kicker
	set(value):
		curved = value
		_rebuild()
@export var width: float = 4.0:
	set(value):
		width = value
		_rebuild()
@export var height: float = 1.1:
	set(value):
		height = value
		_rebuild()
## The angle at the top. Above the skateboard's `vert_angle_degrees` it sends you straight up and back down.
@export_range(10.0, 62.0) var lip_degrees: float = 56.0:
	set(value):
		lip_degrees = value
		_rebuild()
@export var deck: float = 1.2:                ## depth of the platform behind the top (0 = none)
	set(value):
		deck = value
		_rebuild()
@export var surface: Material:
	set(value):
		surface = value
		_rebuild()
@export var metal: Material:
	set(value):
		metal = value
		_rebuild()
@export_group("Home made")
@export var open_frame: bool = false:
	set(value):
		open_frame = value
		_rebuild()
@export var timber: Material:                 ## the frame under an open ramp
	set(value):
		timber = value
		_rebuild()
@export var patch: Material:                  ## every other sheet of an open ramp (none = all alike)
	set(value):
		patch = value
		_rebuild()
@export_group("")

const STEPS := 14
const SHEET_WIDTH := 1.15
const SHEET := 0.03            ## thickness of an open ramp's sheets
const POST := 0.07             ## ...and of its timbers

var _built: Array[Node] = []


func _ready() -> void:
	_rebuild()


## How far back from the foot the top is.
func get_length() -> float:
	var lip := deg_to_rad(lip_degrees)
	return height / (1.0 - cos(lip)) * sin(lip) if curved else height / tan(lip)


## The side view, from the foot (z = 0, y = 0) to the top: points as (z, y).
func get_profile() -> PackedVector2Array:
	var points := PackedVector2Array()
	var lip := deg_to_rad(lip_degrees)
	if not curved:
		return PackedVector2Array([Vector2.ZERO, Vector2(-get_length(), height)])
	var radius := height / (1.0 - cos(lip))
	for i in STEPS + 1:
		var a := lip * i / STEPS
		points.append(Vector2(-radius * sin(a), radius * (1.0 - cos(a))))
	return points


func _rebuild() -> void:
	if not is_inside_tree():
		return
	for node in _built:
		if is_instance_valid(node):
			node.free()
	_built.clear()
	var profile := get_profile()
	var half := width * 0.5
	var back := profile[profile.size() - 1]
	var faces: Array[PackedVector3Array] = []   # triangles, each with its outward side
	var normals: PackedVector3Array = []
	for i in profile.size() - 1:
		var a := profile[i]
		var b := profile[i + 1]
		var out := Vector3(0.0, -(b.x - a.x), b.y - a.y).normalized()
		if out.y < 0.0:
			out = -out
		_quad(faces, normals, Vector3(-half, a.y, a.x), Vector3(half, a.y, a.x), Vector3(half, b.y, b.x), Vector3(-half, b.y, b.x), out)
		for s: float in [-1.0, 1.0]:
			_quad(faces, normals, Vector3(s * half, 0.0, a.x), Vector3(s * half, a.y, a.x), Vector3(s * half, b.y, b.x),
					Vector3(s * half, 0.0, b.x), Vector3(s, 0.0, 0.0))
	_quad(faces, normals, Vector3(-half, 0.0, back.x), Vector3(half, 0.0, back.x), Vector3(half, back.y, back.x),
			Vector3(-half, back.y, back.x), Vector3(0.0, 0.0, -1.0))
	var solid := _triangles(faces)
	if open_frame:
		_build_sheets(profile)
		_build_frame(profile)
	else:
		_add_mesh(faces, normals, surface)
	var shape := CollisionShape3D.new()
	var trimesh := ConcavePolygonShape3D.new()
	trimesh.backface_collision = true
	trimesh.set_faces(solid)
	shape.shape = trimesh
	_keep(shape)
	if deck > 0.0:
		var at := Vector3(0.0, height * 0.5, back.x - deck * 0.5)
		_box(Vector3(width, height, deck), at, surface, not open_frame)
		if open_frame:
			_plank(Vector3(width, SHEET + 0.01, deck), Vector3(0.0, height - SHEET * 0.5 - 0.005, at.z), patch if patch != null else surface)
		var coping := MeshInstance3D.new()
		var pipe := CylinderMesh.new()
		pipe.top_radius = 0.03
		pipe.bottom_radius = 0.03
		pipe.height = width
		pipe.radial_segments = 10
		coping.mesh = pipe
		coping.material_override = metal
		coping.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.0, height - 0.012, back.x))
		_keep(coping)


## The riding surface of an open ramp: sheets side by side, none quite level with the next.
func _build_sheets(profile: PackedVector2Array) -> void:
	var count := maxi(1, ceili(width / SHEET_WIDTH))
	var each := width / count
	for sheet in count:
		var left := -width * 0.5 + each * sheet + 0.004
		var right := left + each - 0.008
		var lift := Vector3(0.0, 0.003 * (sheet % 3) - 0.004, 0.0)
		var faces: Array[PackedVector3Array] = []
		var normals: PackedVector3Array = []
		for i in profile.size() - 1:
			var a := profile[i]
			var b := profile[i + 1]
			var out := Vector3(0.0, -(b.x - a.x), b.y - a.y).normalized()
			if out.y < 0.0:
				out = -out
			var under := -out * SHEET
			var la := Vector3(left, a.y, a.x) + lift
			var ra := Vector3(right, a.y, a.x) + lift
			var lb := Vector3(left, b.y, b.x) + lift
			var rb := Vector3(right, b.y, b.x) + lift
			if i == 0:
				under = Vector3(0.0, -0.004, 0.0)   # (the foot runs out into the ground)
			_quad(faces, normals, la, ra, rb, lb, out)
			_quad(faces, normals, la + under, ra + under, rb - out * SHEET, lb - out * SHEET, -out)
			_quad(faces, normals, la, lb, lb - out * SHEET, la + under, Vector3.LEFT)
			_quad(faces, normals, ra, rb, rb - out * SHEET, ra + under, Vector3.RIGHT)
		_add_mesh(faces, normals, patch if patch != null and sheet % 2 == 1 else surface)


## Posts under the sheets, rails along the posts and a brace across the back.
func _build_frame(profile: PackedVector2Array) -> void:
	var back := profile[profile.size() - 1]
	var rows: Array[Vector2] = []
	for i in range(1, profile.size()):
		if profile[i].y > 0.14 and (i == profile.size() - 1 or i % 4 == 0 or not curved):
			rows.append(profile[i] + Vector2(0.05, -SHEET - 0.02))
	if not curved:   # (a straight ramp is one sheet: props at the middle and near the top)
		rows = [profile[1] * 0.55 + Vector2(0.0, -SHEET - 0.02), profile[1] * 0.93 + Vector2(0.0, -SHEET - 0.02)]
	if deck > 0.0:
		rows.append(Vector2(back.x - deck + POST, height - SHEET - 0.03))
	var columns := maxi(2, ceili(width / 1.6) + 1)
	for column in columns:
		var x := lerpf(-width * 0.5 + POST, width * 0.5 - POST, float(column) / (columns - 1))
		for row in rows:
			if row.y > 0.05:
				_plank(Vector3(POST, row.y, POST), Vector3(x, row.y * 0.5, row.x), timber)
		for i in rows.size() - 1:
			_beam(Vector3(x, rows[i].y - 0.04, rows[i].x), Vector3(x, rows[i + 1].y - 0.04, rows[i + 1].x))
	for row in rows:
		if row.y > 0.2:
			_beam(Vector3(-width * 0.5 + POST, row.y - 0.07, row.x), Vector3(width * 0.5 - POST, row.y - 0.07, row.x))
	var rear: Vector2 = rows[rows.size() - 1]
	if rear.y > 0.3:
		_beam(Vector3(-width * 0.5 + POST, 0.07, rear.x - 0.03), Vector3(width * 0.5 - POST, rear.y - 0.12, rear.x - 0.03))


func _plank(size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = at
	_keep(mesh)


func _beam(from: Vector3, to: Vector3) -> void:
	var span := to - from
	if span.length() < 0.1:
		return
	var along := span.normalized()
	var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(span.length(), POST, POST * 0.6)
	mesh.mesh = box
	mesh.material_override = timber
	mesh.transform = Transform3D(Basis(along, side.cross(along).normalized(), side), (from + to) * 0.5)
	_keep(mesh)


func _triangles(faces: Array[PackedVector3Array]) -> PackedVector3Array:
	var all := PackedVector3Array()
	for face in faces:
		all.append_array(face)
	return all


func _add_mesh(faces: Array[PackedVector3Array], normals: PackedVector3Array, material: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in faces.size():
		for point in faces[i]:
			tool.set_normal(normals[i])
			tool.set_uv(Vector2(point.x, point.z - point.y))
			tool.add_vertex(point)
	var mesh := MeshInstance3D.new()
	mesh.mesh = tool.commit()
	mesh.material_override = material
	_keep(mesh)


## A solid box: what you bump into, with (`seen`) or without a mesh of its own.
func _box(size: Vector3, at: Vector3, material: Material, seen: bool = true) -> void:
	if seen:
		_plank(size, at, material)
	var shape := CollisionShape3D.new()
	var solid := BoxShape3D.new()
	solid.size = size
	shape.shape = solid
	shape.position = at
	_keep(shape)


## Added without an owner: built anew on every load, never saved into the scene.
func _keep(node: Node) -> void:
	add_child(node)
	_built.append(node)


## Two triangles a-b-c-d (round the edge), wound so that their front is on the `out` side.
func _quad(faces: Array[PackedVector3Array], normals: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		out: Vector3) -> void:
	for triangle: Array in [[a, b, c], [a, c, d]]:
		var p: Vector3 = triangle[0]
		var q: Vector3 = triangle[1]
		var r: Vector3 = triangle[2]
		var turn := (q - p).cross(r - p)
		if turn.length_squared() < 0.0000001:
			continue
		faces.append(PackedVector3Array([p, r, q]) if turn.dot(out) > 0.0 else PackedVector3Array([p, q, r]))
		normals.append(out)
