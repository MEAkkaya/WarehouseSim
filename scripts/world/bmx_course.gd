class_name BmxCourse
extends Node3D
## The BMX run's course, read from data/courses/bmx_course.json: the ramps, boards and blocks built over the town for the
## days of the event, and where the gates are. Edit it with the course editor (phone > DEV > BMX course editor), which
## writes the same file.
##
##   board: {"kind": "board", "a": [x, y, z], "b": [x, y, z], "width": w}   a plank from a to b, its top through both
##                                                                        (ground to roof = a ramp, roof to roof = a bridge)
##   block: {"kind": "block", "at": [x, y, z], "size": [x, y, z], "yaw": degrees}   "at" is the middle of its top
##   checkpoints: [[x, y, z], ...]                                         the middle of each gate

const FILE := "res://data/courses/bmx_course.json"
const BOARD := "res://assets/models/event/board.glb"
const BLOCK := "res://assets/models/event/block.glb"

var pieces: Array[Dictionary] = []
var checkpoints: Array[Vector3] = []
## The fastest rival's time (0 = worked out from the gates).
var best_seconds: float = 0.0

var _bodies: Array[StaticBody3D] = []


static func to_vector(list: Array) -> Vector3:
	return Vector3(float(list[0]), float(list[1]), float(list[2]))


static func to_list(point: Vector3) -> Array:
	return [snappedf(point.x, 0.01), snappedf(point.y, 0.01), snappedf(point.z, 0.01)]


func load_file() -> void:
	clear()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
	if not data is Dictionary:
		return
	best_seconds = float(data.get("best_seconds", 0.0))
	for point in data.get("checkpoints", []):
		checkpoints.append(to_vector(point))
	for piece in data.get("pieces", []):
		add_piece(piece)


func save_file() -> Error:
	DirAccess.make_dir_recursive_absolute(FILE.get_base_dir())
	var file := FileAccess.open(FILE, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var points: Array = []
	for point in checkpoints:
		points.append(to_list(point))
	var lines: PackedStringArray = []
	for piece in pieces:
		lines.append("\t\t" + JSON.stringify(piece))
	file.store_string('{\n\t"best_seconds": %s,\n\t"checkpoints": %s,\n\t"pieces": [\n%s\n\t]\n}\n' % [best_seconds, JSON.stringify(points), ",\n".join(lines)])
	return OK


func clear() -> void:
	for body in _bodies:
		body.queue_free()
	_bodies.clear()
	pieces.clear()
	checkpoints.clear()


func add_piece(piece: Dictionary) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	shape.shape = box
	var model: Node3D
	add_child(body)
	body.top_level = true
	if piece.get("kind", "") == "block":
		var size := to_vector(piece.size)
		body.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(piece.get("yaw", 0.0)))), to_vector(piece.at))
		box.size = size
		shape.position = Vector3(0.0, -size.y * 0.5, 0.0)
		model = (load(BLOCK) as PackedScene).instantiate() as Node3D
		model.scale = size
	else:
		var a := to_vector(piece.a)
		var b := to_vector(piece.b)
		var along := b - a
		var length := maxf(along.length(), 0.1)
		var width := float(piece.get("width", 1.6))
		var forward := along / length
		var side := forward.cross(Vector3.UP)
		side = Vector3.RIGHT if side.length() < 0.01 else side.normalized()
		# -z runs from a to b, y stands off the plank
		body.global_transform = Transform3D(Basis(side, side.cross(forward).normalized(), -forward), a)
		box.size = Vector3(width, 0.1, length)
		shape.position = Vector3(0.0, -0.05, -length * 0.5)
		model = (load(BOARD) as PackedScene).instantiate() as Node3D
		model.scale = Vector3(width, 1.0, length)
	body.add_child(shape)
	body.add_child(model)
	body.set_meta(&"piece", piece)
	pieces.append(piece)
	_bodies.append(body)
	return body


## The piece a body belongs to is taken away (the editor).
func remove_body(body: Node) -> bool:
	var at := _bodies.find(body as StaticBody3D)
	if at < 0:
		return false
	_bodies.remove_at(at)
	pieces.remove_at(at)
	body.queue_free()
	return true
