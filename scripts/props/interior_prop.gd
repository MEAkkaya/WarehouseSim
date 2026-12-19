@tool
class_name InteriorProp
extends StaticBody3D
## A piece of furniture or equipment inside a building: a Blender model standing on the floor with ONE simple box collider fitted to it.
## The node's origin is on the floor under the middle of the prop; the model is moved so its lowest point touches the floor and its
## middle is over the origin. `scale_factor` resizes the model (a few of the old furniture models are huge). Turn the node (yaw) to face it.

@export_file("*.glb", "*.tscn") var model_path: String = "":
	set(value):
		model_path = value
		_rebuild()
## Size of the model.
@export var scale_factor: float = 1.0:
	set(value):
		scale_factor = value
		_rebuild()
## Turn the collider off (small things you walk over or through, like a rug).
@export var solid: bool = true:
	set(value):
		solid = value
		_rebuild()
## Shrinks the collider on x/z (1 = the whole box); chairs and plants are easier to pass with a bit less.
@export_range(0.3, 1.0) var collider_fit: float = 1.0:
	set(value):
		collider_fit = value
		_rebuild()
## Lifts the model (a lamp or clock hung on a wall).
@export var lift: float = 0.0:
	set(value):
		lift = value
		_rebuild()


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	for child in get_children():
		if child.has_meta("prop_part"):
			child.free()
	if model_path == "":
		return
	var scene := load(model_path) as PackedScene
	if scene == null:
		return
	var model := scene.instantiate() as Node3D
	model.set_meta("prop_part", true)
	model.scale = Vector3.ONE * scale_factor
	add_child(model)
	var box := AABB()
	var first := true
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var part: AABB = model.global_transform.affine_inverse() * mesh_instance.global_transform * mesh_instance.get_aabb()
		box = part if first else box.merge(part)
		first = false
	if first:
		return
	# standing on the floor, middle over the origin
	var centre := box.get_center() * scale_factor
	model.position = Vector3(-centre.x, -box.position.y * scale_factor + lift, -centre.z)
	if solid:
		var shape := CollisionShape3D.new()
		var collider := BoxShape3D.new()
		collider.size = Vector3(box.size.x * scale_factor * collider_fit, box.size.y * scale_factor, box.size.z * scale_factor * collider_fit)
		shape.shape = collider
		shape.position = Vector3(0.0, collider.size.y * 0.5 + lift, 0.0)
		shape.set_meta("prop_part", true)
		add_child(shape)
