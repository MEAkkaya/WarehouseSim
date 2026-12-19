@tool
class_name BuildingShell
extends Node3D
## The solid part of a walk-in building, made from a few numbers: the four walls as thin boxes with a doorway cut into the front,
## a lintel over each doorway, a roof slab, and a few warm ceiling lights. So a building's collision is always its real walls (never one
## box over the whole thing) and you can walk in through the door.
##
## The local frame is the one of the Blender shells: the origin is the middle of the footprint on the floor, the FRONT is +z.
## Make the model with the same size, wall thickness and doors (see RAW/WarehouseSim/blender_scripts/interior.py).
## Everything is built when the scene loads (and in the editor when you change a number); nothing is saved in the scene.

## Outside size of the footprint (x = width, y = depth) in metres.
@export var size: Vector2 = Vector2(8.0, 8.0):
	set(value):
		size = value
		_queue_rebuild()
## Height of the walls (the underside of the ceiling).
@export var height: float = 3.4:
	set(value):
		height = value
		_queue_rebuild()
## Wall thickness.
@export var thickness: float = 0.3:
	set(value):
		thickness = value
		_queue_rebuild()
## The doorways in the front wall: x = middle (along the wall), y = width, z = height.
@export var doors: Array[Vector3] = [Vector3(0.0, 1.2, 2.2)]:
	set(value):
		doors = value
		_queue_rebuild()
## Doorways in the back wall (same meaning).
@export var back_doors: Array[Vector3] = []:
	set(value):
		back_doors = value
		_queue_rebuild()
## Thickness of the roof slab above the walls (0 = no roof collider, for buildings with an open top).
@export var roof_thickness: float = 0.3:
	set(value):
		roof_thickness = value
		_queue_rebuild()
## Warm ceiling lights (one per this many square metres; 0 = none).
@export var light_area: float = 28.0:
	set(value):
		light_area = value
		_queue_rebuild()
@export var light_color: Color = Color(1.0, 0.9, 0.72)
@export var light_energy: float = 0.9
## Height of the lamps above the floor (0 = just under the top of the walls). Set it when the ceiling is lower than the walls.
@export var light_height: float = 0.0:
	set(value):
		light_height = value
		_queue_rebuild()

var _pending: bool = false


func _ready() -> void:
	_rebuild()


func _queue_rebuild() -> void:
	if not is_inside_tree() or _pending:
		return
	_pending = true
	_rebuild.call_deferred()


func _rebuild() -> void:
	_pending = false
	for child in get_children():
		if child.has_meta("shell_part"):
			child.free()
	var body := StaticBody3D.new()
	body.name = "ShellBody"
	body.set_meta("shell_part", true)
	add_child(body)
	var w := size.x
	var d := size.y
	var t := thickness
	# back and side walls
	_back_or_front(body, -1.0, back_doors)
	_box(body, Vector3(t, height, d - 2.0 * t), Vector3(-w * 0.5 + t * 0.5, height * 0.5, 0.0))
	_box(body, Vector3(t, height, d - 2.0 * t), Vector3(w * 0.5 - t * 0.5, height * 0.5, 0.0))
	_back_or_front(body, 1.0, doors)
	if roof_thickness > 0.0:
		_box(body, Vector3(w, roof_thickness, d), Vector3(0.0, height + roof_thickness * 0.5, 0.0))
	if light_area > 0.0:
		_build_lights()
	# the front doors are 'entrances': RoadSide keeps its guard rails away from them
	for door in doors:
		var spot := Node3D.new()
		spot.name = "Entrance"
		spot.set_meta("shell_part", true)
		spot.position = Vector3(door.x, 0.0, size.y * 0.5)
		add_child(spot)
		spot.add_to_group("entrances")


## The front (side = +1) or back (-1) wall, in pieces between the doorways, with a lintel above each.
func _back_or_front(body: StaticBody3D, side: float, openings: Array[Vector3]) -> void:
	var w := size.x
	var z := side * (size.y * 0.5 - thickness * 0.5)
	var spans: Array[Vector2] = [Vector2(-w * 0.5, w * 0.5)]
	var sorted: Array[Vector3] = openings.duplicate()
	sorted.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x)
	for door in sorted:
		var a: float = door.x - door.y * 0.5
		var b: float = door.x + door.y * 0.5
		var last := spans.pop_back() as Vector2
		if a > last.x + 0.01:
			spans.append(Vector2(last.x, a))
		if last.y > b + 0.01:
			spans.append(Vector2(b, last.y))
		if door.z < height - 0.05:
			_box(body, Vector3(door.y, height - door.z, thickness), Vector3(door.x, door.z + (height - door.z) * 0.5, z))
	for span in spans:
		_box(body, Vector3(span.y - span.x, height, thickness), Vector3((span.x + span.y) * 0.5, height * 0.5, z))


func _box(body: StaticBody3D, box_size: Vector3, at: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = box_size
	shape.shape = box
	shape.position = at
	shape.set_meta("shell_part", true)
	body.add_child(shape)


func _build_lights() -> void:
	var lamp_y: float = (light_height if light_height > 0.0 else height) - 0.5
	var count := maxi(1, roundi(size.x * size.y / light_area))
	var columns := ceili(sqrt(float(count) * size.x / size.y))
	var rows := ceili(float(count) / float(columns))
	var holder := Node3D.new()
	holder.name = "ShellLights"
	holder.set_meta("shell_part", true)
	add_child(holder)
	for r in rows:
		for c in columns:
			var light := OmniLight3D.new()
			light.light_color = light_color
			light.light_energy = light_energy
			light.omni_range = maxf(size.x / float(columns), size.y / float(rows)) * 0.9 + 2.5
			light.shadow_enabled = false
			light.position = Vector3((float(c) + 0.5) / float(columns) * size.x - size.x * 0.5, lamp_y,
					(float(r) + 0.5) / float(rows) * size.y - size.y * 0.5)
			holder.add_child(light)
