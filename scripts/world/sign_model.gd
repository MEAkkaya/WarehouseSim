class_name SignModel
extends RefCounted
## Named signs are Blender models in assets/models/signs/ (built by RAW/WarehouseSim/blender_scripts/signs.py).
## A sign's back is at its origin, its front faces +Z, and the origin is the middle of the board.

const DIR := "res://assets/models/signs/"


static func exists(slug: String) -> bool:
	return ResourceLoader.exists(DIR + slug + ".glb")


## Adds the sign `slug` to `parent` at `at` (local), turned `yaw` radians about the vertical.
static func add(parent: Node3D, slug: String, at: Vector3, yaw: float = 0.0) -> Node3D:
	var sign_node := (load(DIR + slug + ".glb") as PackedScene).instantiate() as Node3D
	sign_node.position = at
	sign_node.rotation.y = yaw
	parent.add_child(sign_node)
	return sign_node


## A thin post from `top` (local to `parent`) down `length` metres, to stand a small plate on a counter or a machine.
static func post(parent: Node3D, top: Vector3, length: float) -> void:
	if length < 0.02:
		return
	var node := add(parent, "sign_post", top)
	node.scale = Vector3(1.0, length, 1.0)
