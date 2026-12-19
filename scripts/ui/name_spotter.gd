class_name NameSpotter
extends Label
## The name of whoever you are looking at from close by. Nobody carries a floating name tag: aim the crosshair at a
## person (group "named") or an animal (group "animals") and it shows above the crosshair.
## A node can answer `get_character_name()`; without it the node's own name is used. Metadata `name_height` and
## `name_radius` say how tall and wide the thing you aim at is (the defaults fit a person).

const RANGE := 4.5        ## metres from the player
const HEIGHT := 1.75
const RADIUS := 0.38
const GROUPS: Array[StringName] = [&"named", &"animals"]


func _ready() -> void:
	visible = false


func _physics_process(_delta: float) -> void:
	var found := _spot()
	visible = not found.is_empty()
	text = found


func _spot() -> String:
	var camera := get_viewport().get_camera_3d()
	var player := get_tree().get_first_node_in_group("players") as CollisionObject3D
	if camera == null or player == null or player.get("vehicle") != null:
		return ""   # (from a seat in a car you read no names)
	var eye := camera.global_position
	var aim := -camera.global_basis.z
	var best: Node3D = null
	var best_along := INF
	for group in GROUPS:
		for node: Node in get_tree().get_nodes_in_group(group):
			var body := node as Node3D
			if body == null or not body.is_visible_in_tree():
				continue
			var feet := body.global_position
			if player.global_position.distance_to(feet) > RANGE:
				continue
			var top := feet + Vector3.UP * float(body.get_meta("name_height", HEIGHT))
			var closest := Geometry3D.get_closest_points_between_segments(eye, eye + aim * 20.0, feet + Vector3.UP * 0.15, top)
			if closest[0].distance_to(closest[1]) > float(body.get_meta("name_radius", RADIUS)):
				continue
			var along := eye.distance_to(closest[0])
			if along < best_along and _in_sight(eye, closest[1], body, player):
				best = body
				best_along = along
	if best == null:
		return ""
	return best.get_character_name() if best.has_method("get_character_name") else String(best.name)


## Nothing solid between the eye and `point` (their own body does not count).
func _in_sight(eye: Vector3, point: Vector3, body: Node3D, player: CollisionObject3D) -> bool:
	var query := PhysicsRayQueryParameters3D.create(eye, point, 1, [player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	var collider := hit.collider as Node
	return collider == body or body.is_ancestor_of(collider) or eye.distance_to(hit.position) > eye.distance_to(point) - 0.5
