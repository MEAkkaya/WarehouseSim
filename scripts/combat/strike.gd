class_name Strike
extends RefCounted
## What a blow can land on, shared by swung weapons (SwingAction) and a flying golf ball (GolfShot): people (the group
## "fighters"), cars (dented and worn down) and the light street props a car can smash (signs, bins, cones, bushes...).


## Everybody within `reach` metres and `cone` degrees of `forward` (level) from `origin`, at most `height` higher or lower.
static func people_in_arc(tree: SceneTree, origin: Vector3, forward: Vector3, reach: float, cone: float, height: float = 1.6) -> Array[Node3D]:
	var found: Array[Node3D] = []
	for node in tree.get_nodes_in_group("fighters"):
		var fighter := node as Node3D
		if fighter == null or not fighter.can_be_hit():
			continue
		var to := fighter.global_position - origin
		if absf(to.y) > height:
			continue
		to.y = 0.0
		var distance := to.length()
		if distance <= reach and (distance < 0.05 or rad_to_deg(forward.angle_to(to)) <= cone):
			found.append(fighter)
	return found


## A blow on a thing (not a person), `hit` being a ray hit. `force` (m/s) is how hard it lands: it decides the dent in a
## car and whether a prop gives way (only those a car breaks at `smash_limit` or slower). True = it did something.
static func object(hit: Dictionary, direction: Vector3, force: float, car_cost: float, smash_limit: float) -> bool:
	var collider: Object = hit.get("collider")
	if collider is Car:
		(collider as Car).take_blow(hit.position, hit.normal, force, car_cost)
		return true
	if not collider is CollisionObject3D:
		return false
	var body := collider as CollisionObject3D
	var owner_id := body.shape_find_owner(int(hit.get("shape", 0)))
	var shape_node := body.shape_owner_get_owner(owner_id) as Node
	if shape_node == null or not shape_node.has_meta(&"smash"):
		return false
	var thing := shape_node.get_meta(&"smash") as Smashable
	if thing == null or thing.broken or thing.min_speed > smash_limit or force < thing.min_speed:
		return false
	Debris.smash(thing, direction * force, hit.position)
	Stats.add(&"props_smashed")
	return true
