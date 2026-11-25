class_name Pendulum
extends Node3D
## A giant pendulum: a ball on a long arm swinging back and forth. Used for the
## wrecking balls of the demolition event (knock you out and leave you nearly dead) and, in
## KNOCK_BACK mode, as a harmless shove. The ball has no physics body: it is tested against the
## player's real hitbox (the capsule: a sphere-against-capsule test every physics frame).

enum Hit { KNOCK_OUT, KNOCK_BACK }

var arm_length: float = 6.5
var ball_radius: float = 1.0
## Largest swing angle (radians) and the time for a full swing there and back.
var amplitude: float = 0.9
var period: float = 4.2
var hit_mode: Hit = Hit.KNOCK_OUT
## Swing axis: rotation about Z swings along X, about X swings along Z.
var swing_about_z: bool = true
## Where in its swing the ball starts (radians of the swing's phase), so several balls do not move together.
var phase: float = 0.0
## Hit points you are left with after a knock-out hit.
var left_health: float = 5.0

var _time: float = 0.0
var _cooldown: float = 0.0
var _arm_pivot: Node3D
var _ball: Node3D


## Builds the arm and the ball. Call after setting the fields, before add_child.
func build() -> void:
	_arm_pivot = Node3D.new()
	add_child(_arm_pivot)
	var chain := MeshInstance3D.new()
	var chain_mesh := CylinderMesh.new()
	chain_mesh.top_radius = 0.06
	chain_mesh.bottom_radius = 0.06
	chain_mesh.height = arm_length
	chain.mesh = chain_mesh
	chain.position.y = -arm_length / 2.0
	_arm_pivot.add_child(chain)
	_ball = Node3D.new()
	_ball.position.y = -arm_length
	_arm_pivot.add_child(_ball)
	var ball_mesh_instance := MeshInstance3D.new()
	var ball_mesh := SphereMesh.new()
	ball_mesh.radius = ball_radius
	ball_mesh.height = ball_radius * 2.0
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.25, 0.25, 0.28)
	material.metallic = 0.6
	ball_mesh.material = material
	ball_mesh_instance.mesh = ball_mesh
	_ball.add_child(ball_mesh_instance)


func _physics_process(delta: float) -> void:
	_time += delta
	_cooldown = maxf(0.0, _cooldown - delta)
	var angle := amplitude * sin(_time * TAU / period + phase)
	if swing_about_z:
		_arm_pivot.rotation.z = angle
	else:
		_arm_pivot.rotation.x = angle
	if _cooldown > 0.0:
		return
	for node in get_tree().get_nodes_in_group("players"):
		var player := node as Player
		var away := _hit_direction(player)
		if away != Vector3.ZERO:
			_cooldown = 2.5
			_hit(player, away)


## Is the ball touching the player's hitbox? The hitbox is the capsule of the CharacterBody (its real
## size, crouching included). Returns the direction the player is pushed (flat, away from the ball), or
## Vector3.ZERO if there is no contact.
func _hit_direction(player: Player) -> Vector3:
	var shape := player.get_node("CollisionShape3D") as CollisionShape3D
	var capsule := shape.shape as CapsuleShape3D
	var bottom := player.global_position + Vector3.UP * capsule.radius
	var top := player.global_position + Vector3.UP * (capsule.height - capsule.radius)
	var axis := top - bottom
	var centre := _ball.global_position
	var along := clampf((centre - bottom).dot(axis) / maxf(axis.length_squared(), 0.0001), 0.0, 1.0)
	var nearest := bottom + axis * along
	var between := nearest - centre
	if between.length() > ball_radius + capsule.radius:
		return Vector3.ZERO
	between.y = 0.0
	if between.length() < 0.05:
		between = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	return between.normalized()


func _hit(player: Player, away: Vector3) -> void:
	if hit_mode == Hit.KNOCK_BACK:
		player.knockback(away * 12.0 + Vector3.UP * 3.0)
		return
	# The wrecking ball: you feel it. A violent shove, the screen shakes and flashes red, nearly all your
	# hit points go, and a moment later you are down.
	player.knockback(away * 16.0 + Vector3.UP * 5.0)
	player.add_shake(3.0, 0.9)
	player.hud.flash_hurt(1.0, 1.4)
	GameState.damage(maxf(GameState.health - left_health, 0.0))
	GameState.knockout_health = left_health
	await get_tree().create_timer(0.45).timeout
	GameState.knocked_out.emit("were hit by the wrecking ball")
