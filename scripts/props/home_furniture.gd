class_name HomeFurniture
extends Node3D
## Puts the furniture you bought into your flat. The furniture store sells pieces (FurnitureData: `scene` and `slot`); this node
## has one Marker3D child per slot (named like the slot: Living, RugA, RugB, Corner, Kitchen, Reading, written
## in the editor with a capital letter and no underscore) and shows the owned pieces there. Move a marker in the
## editor to move the piece. The BED is special: it is the bed that stands in the flat already (`bed`, a HomeBed): the
## dearest bed you own replaces its model, tinted with the colour of the piece.
##
## It redraws whenever `Career.furniture_changed` fires (a purchase, loading a save, a new game).

## The node of the bed (a HomeBed).
@export var bed: NodePath
## A double bed is a little wider than the single one it replaces: the model is made this much narrower to fit the room.
@export var double_bed_fit: float = 0.85

var _placed: Array[Node] = []
var _bed_model: Node3D = null
var _bed_original_collision: Shape3D = null


func _ready() -> void:
	Career.furniture_changed.connect(refresh)
	refresh()


## Makes the flat match what is owned.
func refresh() -> void:
	for node in _placed:
		if is_instance_valid(node):
			node.queue_free()
	_placed.clear()
	var best_bed: FurnitureData = null
	for furniture in Career.owned_furniture:
		if furniture.scene == null:
			continue
		if furniture.slot == &"bed":
			if best_bed == null or furniture.price > best_bed.price:
				best_bed = furniture
		elif furniture.slot != &"":
			_place(furniture)
	_show_bed(best_bed)


## The piece in its marker.
func _place(furniture: FurnitureData) -> void:
	var marker := get_node_or_null(_marker_name(furniture.slot)) as Node3D
	if marker == null:
		return
	var root := furniture.scene.instantiate() as Node3D
	if root == null:
		return
	marker.add_child(root)
	tint_model(root, furniture.tint)
	if furniture.slot != &"rug_a" and furniture.slot != &"rug_b" and furniture.slot != &"kitchen" and not _has_body(root):
		_add_collision(root)
	_placed.append(root)


## "rug_a" -> "RugA".
func _marker_name(slot: StringName) -> String:
	var name := ""
	for part in String(slot).split("_"):
		name += part.capitalize()
	return name


## The bed in the flat gets the model (and size) of the best bed owned; none owned = your old single bed.
func _show_bed(furniture: FurnitureData) -> void:
	var home_bed := get_node_or_null(bed) as Node3D
	if home_bed == null:
		return
	var original := home_bed.get_node_or_null("Model") as Node3D
	var collision := home_bed.get_node_or_null("Collision") as CollisionShape3D
	if _bed_original_collision == null and collision != null:
		_bed_original_collision = collision.shape
	if _bed_model != null and is_instance_valid(_bed_model):
		_bed_model.queue_free()
		_bed_model = null
	if furniture == null:
		if original != null:
			original.visible = true
		if collision != null:
			collision.shape = _bed_original_collision
		return
	var scene_root := furniture.scene.instantiate() as Node3D
	var model := scene_root.get_node_or_null("Model") as Node3D
	if model == null:
		scene_root.queue_free()
		return
	scene_root.remove_child(model)
	scene_root.queue_free()
	model.scale.x *= double_bed_fit
	home_bed.add_child(model)
	tint_model(model, furniture.tint)
	_bed_model = model
	if original != null:
		original.visible = false
	if collision != null:
		var shape := BoxShape3D.new()
		var old := _bed_original_collision as BoxShape3D
		shape.size = Vector3(1.3, old.size.y if old != null else 0.84, old.size.z if old != null else 2.05)
		collision.shape = shape


## Multiplies the colours of every surface under `node`.
static func tint_model(node: Node, colour: Color) -> void:
	if colour == Color.WHITE:
		return
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		for i in mesh_instance.get_surface_override_material_count():
			var material := mesh_instance.get_active_material(i)
			if material is BaseMaterial3D:
				var copy := material.duplicate() as BaseMaterial3D
				copy.albedo_color *= colour
				mesh_instance.set_surface_override_material(i, copy)


func _has_body(node: Node) -> bool:
	return not node.find_children("*", "CollisionObject3D", true, false).is_empty() or node is CollisionObject3D


## A model without collision gets a box round it, so you cannot walk through a sofa.
func _add_collision(root: Node3D) -> void:
	var bounds := model_bounds(root, Transform3D.IDENTITY)
	if bounds.size == Vector3.ZERO:
		return
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = bounds.size
	shape.shape = box
	shape.position = bounds.get_center()
	body.add_child(shape)
	root.add_child(body)


static func model_bounds(node: Node3D, xf: Transform3D = Transform3D.IDENTITY) -> AABB:
	var result := AABB()
	var found := false
	var here := xf * node.transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		result = here * (node as MeshInstance3D).get_aabb()
		found = true
	for child in node.get_children():
		if child is Node3D:
			var inner := model_bounds(child, here)
			if inner.size != Vector3.ZERO:
				result = inner if not found else result.merge(inner)
				found = true
	return result
