class_name FanZone
extends Area3D
## A big fan bolted to a WALL, blowing a column of air along its axis. The fan is mounted on a short arm
## and can point at any odd angle (not square to the wall, not level). While the player is inside the
## column they are pushed along `wind` (horizontal: extra walking speed, vertical: an upward acceleration -
## a fan tilted up can lift you off the floor). Loose items are blown around too, light ones most.

## The air's velocity, world space (the fan's axis times its strength).
var wind: Vector3 = Vector3(6, 0, 0)
var _blades: Node3D


## Builds the fan. `mount` = the point on the wall, `normal` = the wall's normal, `axis` = the way it blows
## (unit vector, away from the wall at a slant), `strength` m/s, `length` x `width` = the air column.
func build(mount: Vector3, normal: Vector3, axis: Vector3, strength: float, length: float, width: float) -> void:
	collision_layer = 0
	collision_mask = 3  # the world (items) and the player
	wind = axis * strength
	var pivot := mount + normal * 0.3
	var up := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	global_transform = Transform3D(Basis.looking_at(axis, up), pivot)   # local -Z = the way the air goes
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, width, length)
	shape.shape = box
	shape.position = Vector3(0.0, 0.0, -length / 2.0)
	add_child(shape)
	# The mounting arm from the wall to the fan (drawn in world space, it does not tilt with the fan).
	var arm := PropModel.add(self, "fan_arm")
	arm.top_level = true
	arm.global_transform = Transform3D(Basis.looking_at(normal, Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT), mount + normal * 0.15)
	# The housing round the blades.
	PropModel.add(self, "fan_frame")
	_blades = Node3D.new()
	add_child(_blades)
	PropModel.add(_blades, "fan_blades")


func _physics_process(delta: float) -> void:
	_blades.rotate_z(14.0 * delta)
	for body in get_overlapping_bodies():
		if body is Player:
			(body as Player).add_wind(wind)
		elif body is RigidBody3D and not (body as RigidBody3D).freeze:
			var rigid := body as RigidBody3D
			rigid.apply_central_force(wind * 2.0)  # (a force: light items accelerate more)
			rigid.sleeping = false
