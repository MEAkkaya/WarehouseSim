class_name GolfShot
extends Node
## Rides along on a struck golf ball (child of its WorldItem) while it is fast: what it flies into feels it. Little health,
## a lot of STANCE damage and a good push: a full drive floors anybody, a putt only makes them look round. It dents cars
## and knocks over light props. Gone once the ball has slowed down.

const HARMLESS_SPEED := 6.0      ## m/s: slower than this it only rolls
const FULL_SPEED := 30.0
const BODY_RADIUS := 0.36        ## how close to a person's middle line counts
const BODY_HEIGHT := 1.8

var ignore: Array[RID] = []

var _hit: Dictionary = {}        ## who and what it has struck already


func _physics_process(delta: float) -> void:
	var ball := get_parent() as WorldItem
	var velocity := ball.linear_velocity
	var speed := velocity.length()
	if speed < HARMLESS_SPEED:
		queue_free()
		return
	var from := ball.global_position
	var to := from + velocity * delta * 1.3
	var strength := clampf((speed - HARMLESS_SPEED) / (FULL_SPEED - HARMLESS_SPEED), 0.0, 1.0)
	for node in get_tree().get_nodes_in_group("fighters"):
		var fighter := node as Node3D
		if fighter == null or _hit.has(fighter) or not fighter.can_be_hit():
			continue
		var feet := fighter.global_position
		var near := Geometry3D.get_closest_points_between_segments(from, to, feet, feet + Vector3.UP * BODY_HEIGHT)
		if near[0].distance_to(near[1]) > BODY_RADIUS:
			continue
		_hit[fighter] = true
		fighter.take_hit(from - velocity.normalized(), 2.0 + 6.0 * strength, false, 12.0 + 55.0 * strength, 2.0 + 7.0 * strength)
		Stats.add(&"golf_hits")
		Cues.play(ball, &"swing_hit", -6.0)
		ball.linear_velocity = -velocity * 0.12 + Vector3.UP * 1.5     # it bounces off them
		return
	var query := PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF & ~Combatant.PEOPLE_LAYER, ignore + [ball.get_rid()])
	var found := ball.get_world_3d().direct_space_state.intersect_ray(query)
	if found.is_empty() or _hit.has(found.collider_id):
		return
	_hit[found.collider_id] = true
	if Strike.object(found, velocity.normalized(), speed * 0.5, 1.0 + 3.0 * strength, 3.0):
		Cues.play(ball, &"swing_hit", -8.0)
