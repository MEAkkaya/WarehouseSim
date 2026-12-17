class_name Breakable
extends Node
## Put this as a child of a street prop (a sign, a hydrant, a bench...) and a car that hits it hard enough breaks it: it
## flies or topples as a loose copy and the original comes back when you are far away (see Debris, Smashable).
##
## `kind` picks the behaviour (sign, lamp, light, hydrant, bench, bin, cone, bush: see Smashable.make). The parent is the
## whole prop: everything under it that is not solid is its look. The solid part is the shapes of `solid` (default: the
## child "Body"; for a prop that IS the body, like the bench, set it to ".").

@export var kind: StringName = &"generic"
@export var solid: NodePath = ^"Body"


func _ready() -> void:
	var root := get_parent() as Node3D
	if root == null:
		return
	var body := root if solid == NodePath(".") else root.get_node_or_null(solid)
	if body == null:
		return
	var thing := Smashable.make(kind)
	thing.origin = root.global_transform
	var shape_nodes: Array[Node] = []
	if body == root:
		for child in root.get_children():
			if child is CollisionShape3D:
				shape_nodes.append(child)
	else:
		shape_nodes = body.find_children("*", "CollisionShape3D", true, false)
	for shape_node in shape_nodes:
		thing.attach(shape_node as CollisionShape3D)
	thing.hide = func() -> void: root.visible = false
	thing.show = func() -> void: root.visible = true
	thing.prepare = func() -> void: _collect(thing, root, body)


## Gathers the look (every mesh that is not part of the solid body) and the shapes, relative to the prop's origin.
func _collect(thing: Smashable, root: Node3D, body: Node) -> void:
	thing.origin = root.global_transform
	var inverse := root.global_transform.affine_inverse()
	var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	for node in meshes:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null or (body != root and body.is_ancestor_of(mesh_instance)):
			continue
		thing.visuals.append({"mesh": mesh_instance.mesh, "xf": inverse * mesh_instance.global_transform, "material": mesh_instance.material_override})
	for shape_node in thing.collision_nodes:
		thing.shapes.append({"shape": shape_node.shape, "xf": inverse * shape_node.global_transform})
