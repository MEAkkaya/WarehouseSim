@tool
class_name TrafficSign
extends Node3D
## One traffic sign on its pole, taken from `assets/models/props/trafficsigns.glb` (nine signs side by side in that file): pick the
## `kind` and put the node where the pole stands (the origin is the foot of the pole, on the ground). The face looks along +Z: turn
## the node so that +Z points at the drivers it is for. A car that hits it hard enough breaks it (Breakable, kind "sign").
## Made in code on purpose: one script, nine looks, no scene per sign.

enum Kind { STOP, NO_ENTRY, NO_PARKING, PEDESTRIAN, ROAD_CLOSED, GO_AHEAD, GO_LEFT, GO_RIGHT, TURN_LEFT_OR_RIGHT }

const MODEL := "res://assets/models/props/trafficsigns.glb"
## The node of each kind inside the model.
const NODE_NAMES := {
	Kind.STOP: "stop", Kind.NO_ENTRY: "no entry", Kind.NO_PARKING: "no parking", Kind.PEDESTRIAN: "pedestrian",
	Kind.ROAD_CLOSED: "road closed", Kind.GO_AHEAD: "go ahead", Kind.GO_LEFT: "go left", Kind.GO_RIGHT: "go right",
	Kind.TURN_LEFT_OR_RIGHT: "turn left or right",
}
const POLE_SIZE := 0.12

@export var kind: Kind = Kind.STOP


## (Before the children's _ready, so the solid body exists when the Breakable looks for it.)
func _enter_tree() -> void:
	if has_node("Model"):
		return
	var info := _template(kind)
	if info.is_empty():
		return
	var sign_node := (info.node as Node3D).duplicate() as Node3D
	sign_node.name = "Model"
	sign_node.position = -(info.foot as Vector3)
	var box: AABB = info.box
	add_child(sign_node)
	add_to_group("traffic_signs")
	if Engine.is_editor_hint():
		return
	var height := box.size.y
	var body := StaticBody3D.new()
	body.name = "Body"
	var shape := CollisionShape3D.new()
	var pole := BoxShape3D.new()
	pole.size = Vector3(POLE_SIZE, height, POLE_SIZE)
	shape.shape = pole
	shape.position = Vector3(0.0, height * 0.5, 0.0)
	body.add_child(shape)
	add_child(body)
	var breakable := Breakable.new()
	breakable.kind = &"sign"
	add_child(breakable)


## Each kind is cut out of the model once and the signs are copies of that (the model holds all nine signs and a lot of
## texture: taking it apart for every sign made the town's start-up half a second slower). {node, box, foot}.
static var _templates: Dictionary = {}


static func _template(of_kind: Kind) -> Dictionary:
	if _templates.has(of_kind):
		return _templates[of_kind]
	var scene := load(MODEL) as PackedScene
	if scene == null:
		return {}
	var source := scene.instantiate() as Node3D
	var wanted := String(NODE_NAMES[of_kind])
	var sign_node: Node3D = null
	for child in source.get_children():
		if String(child.name) == wanted:
			sign_node = child as Node3D
	if sign_node == null:
		source.free()
		return {}
	source.remove_child(sign_node)
	source.free()
	# The foot of the pole in the middle of the node's origin, whatever the signs' positions and turns in the model file (the
	# signs are drawn lying flat and stood up by a 90 degree turn, so the bounds are taken AFTER that turn).
	var box := Transform3D(sign_node.basis, Vector3.ZERO) * _local_box(sign_node)
	var foot := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	var info := {"node": sign_node, "box": box, "foot": foot}
	_templates[of_kind] = info
	return info


## The bounds of the meshes of a node, in the node's own space (the node itself may be the mesh).
static func _local_box(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	var meshes: Array[Node] = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for found in meshes:
		var mesh_instance := found as MeshInstance3D
		var xf := Transform3D.IDENTITY
		var walker: Node = mesh_instance
		while walker != null and walker != node:
			xf = (walker as Node3D).transform * xf
			walker = walker.get_parent()
		var part := xf * mesh_instance.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box
