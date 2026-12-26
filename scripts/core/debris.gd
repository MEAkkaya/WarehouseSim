extends Node
## Smashed things (autoload "Debris"). When a car hits a sign, a lamp, a hydrant, a bench or a bush hard enough
## (see Smashable), `Debris.smash(thing, car_velocity, point)` hides the original, switches its solid shapes off and lets
## a loose copy of it fly as a RigidBody3D, with the effect that suits it (hydrants spout water, lamps spit sparks,
## benches splinter, bushes lose their leaves...).
##
## NOTHING IS KEPT: when the player is far from both the loose copy and the place it came from (RANGE), the copy is
## deleted and the original is put back, so the town is whole again by the time you return. Only MAX_ACTIVE things
## can be loose at once; the oldest goes back first. The loose copies live on their own physics layer ("debris": they hit the
## world, never the player, the car or each other) so a pile of signs cannot trap anybody.
##
## Sound hooks (Cues; silent until you add the files, see docs/SOUNDS.md): smash_metal, smash_wood, smash_leaves, smash_plastic.

const RANGE := 55.0
const MAX_ACTIVE := 36
const DEBRIS_LAYER := 1 << 5   # physics layer 6
const CHECK_SECONDS := 0.5

var _active: Array[Dictionary] = []   # {source: Smashable or null, body: RigidBody3D, age: float, extras: Array[Node], life: float}
var _timer: float = 0.0


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = CHECK_SECONDS
	var watcher: Variant = _watcher()
	for i in range(_active.size() - 1, -1, -1):
		var entry: Dictionary = _active[i]
		entry.age += CHECK_SECONDS
		# (checked before it gets a type: leaving for the main menu frees the loose copies with the world)
		if not is_instance_valid(entry.body):
			_finish(i)
			continue
		var body: RigidBody3D = entry.body
		var source: Smashable = entry.source
		var far := true
		if watcher != null:
			far = watcher.distance_to(body.global_position) > RANGE
			if source != null:
				far = far and watcher.distance_to(source.origin.origin) > RANGE
		if far or body.global_position.y < -20.0 or (entry.life > 0.0 and entry.age > entry.life):
			_finish(i)


## Puts every smashed prop back and removes all loose debris at once (going home or to work does this: see Garage).
func reset_all() -> void:
	for i in range(_active.size() - 1, -1, -1):
		_finish(i)


func _watcher() -> Variant:
	var player := get_tree().get_first_node_in_group("players") as Node3D
	if player != null:
		return player.global_position
	var camera := get_viewport().get_camera_3d()
	return camera.global_position if camera != null else null


## Breaks `thing` (a Smashable) hit by something moving at `velocity` (m/s) at the world point `at`.
func smash(thing: Smashable, velocity: Vector3, at: Vector3) -> void:
	if thing.broken:
		return
	thing.broken = true
	if thing.visuals.is_empty() and thing.prepare.is_valid():
		thing.prepare.call()
	if thing.hide.is_valid():
		thing.hide.call()
	for node in thing.collision_nodes:
		if is_instance_valid(node):
			node.set_deferred("disabled", true)
	var scene := get_tree().current_scene
	var body := RigidBody3D.new()
	body.mass = thing.mass
	body.collision_layer = DEBRIS_LAYER
	body.collision_mask = 1
	body.linear_damp = 0.12
	body.angular_damp = 0.5
	var surface := PhysicsMaterial.new()
	surface.bounce = 0.25
	surface.friction = 0.7
	body.physics_material_override = surface
	body.can_sleep = true
	for look in thing.visuals:
		var piece := MeshInstance3D.new()
		piece.mesh = look.mesh
		piece.transform = look.xf
		if look.material != null:
			piece.material_override = look.material
		body.add_child(piece)
	for form in thing.shapes:
		var solid := CollisionShape3D.new()
		solid.shape = form.shape
		solid.transform = form.xf
		body.add_child(solid)
	scene.add_child(body)
	body.global_transform = thing.origin
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed := flat.length()
	var heading := flat / speed if speed > 0.1 else Vector3.FORWARD
	if thing.tip:
		# a pole: it keeps its foot, leans over the way the car was going and falls
		body.linear_velocity = heading * speed * 0.25 + Vector3.UP * 0.5
		body.angular_velocity = Vector3.UP.cross(heading) * clampf(speed * 0.3, 1.2, 4.0)
	else:
		body.linear_velocity = heading * speed * 0.7 + Vector3.UP * (2.0 + speed * 0.25) + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
		body.angular_velocity = Vector3(randf_range(-6.0, 6.0), randf_range(-4.0, 4.0), randf_range(-6.0, 6.0))
	var entry := {"source": thing, "body": body, "age": 0.0, "extras": [], "life": 0.0}
	_active.append(entry)
	_effects(thing, entry, at, heading, speed)
	if _active.size() > MAX_ACTIVE:
		_finish(0)


## A loose piece of a vehicle (a hood panel...): flies, lies about for `life` seconds, then is gone.
func throw_piece(mesh: Mesh, xf: Transform3D, velocity: Vector3, spin: Vector3, box: Vector3, life: float = 25.0, material: Material = null) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = 12.0
	body.collision_layer = DEBRIS_LAYER
	body.collision_mask = 1
	body.linear_damp = 0.1
	body.angular_damp = 0.4
	var surface := PhysicsMaterial.new()
	surface.bounce = 0.3
	surface.friction = 0.6
	body.physics_material_override = surface
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	if material != null:
		piece.material_override = material
	body.add_child(piece)
	var solid := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box
	solid.shape = shape
	solid.position = Vector3(0.0, 0.0, 0.0)
	body.add_child(solid)
	get_tree().current_scene.add_child(body)
	body.global_transform = xf
	body.linear_velocity = velocity
	body.angular_velocity = spin
	_active.append({"source": null, "body": body, "age": 0.0, "extras": [], "life": life})
	return body


## Removes entry `i`: the loose copy goes, the original comes back.
func _finish(i: int) -> void:
	var entry: Dictionary = _active[i]
	_active.remove_at(i)
	# (only a closing world takes the loose copy away before us: then the original is gone too and there is nothing to put back)
	var world_gone := not is_instance_valid(entry.body)
	if not world_gone:
		(entry.body as Node).queue_free()
	for extra: Node in entry.extras:
		if is_instance_valid(extra):
			extra.queue_free()
	var thing: Smashable = entry.source
	if thing == null or world_gone:
		return
	if thing.show.is_valid():
		thing.show.call()
	for node in thing.collision_nodes:
		if is_instance_valid(node):
			node.set_deferred("disabled", false)
	thing.broken = false


# ---------------------------------------------------------------------------------------- how each kind breaks
func _effects(thing: Smashable, entry: Dictionary, at: Vector3, heading: Vector3, speed: float) -> void:
	var foot := thing.origin.origin
	var strength := clampf(speed / 14.0, 0.3, 1.0)
	Fx.dust(self, foot, strength)
	var sound := &"smash_metal"
	match thing.kind:
		&"hydrant":
			_geyser(entry, foot)
			Fx.burst(self, foot + Vector3.UP * 0.5, {"amount": 26, "lifetime": 0.8, "speed": [2.0, 5.0], "spread": 70.0, "size": 0.12,
				"color": Color(0.75, 0.88, 1.0, 0.9), "shape": &"drop", "gravity": Vector3(0.0, -10.0, 0.0)})
		&"lamp", &"light":
			Fx.burst(self, foot + Vector3.UP * 0.4, {"amount": 22, "lifetime": 0.5, "speed": [2.0, 6.0], "spread": 80.0, "size": 0.09,
				"color": Color(1.0, 0.8, 0.35), "shape": &"drop", "glow": true, "gravity": Vector3(0.0, -12.0, 0.0)})
			if thing.kind == &"lamp":
				Fx.burst(self, foot + Vector3.UP * 3.0, {"amount": 14, "lifetime": 0.9, "speed": [1.0, 3.0], "spread": 180.0, "size": 0.08,
					"color": Color(0.85, 0.95, 1.0, 0.9), "shape": &"chip"})
		&"sign":
			Fx.burst(self, foot + Vector3.UP * 0.6, {"amount": 10, "lifetime": 0.6, "speed": [1.0, 3.5], "spread": 90.0, "size": 0.07,
				"color": Color(0.8, 0.8, 0.85), "shape": &"chip"})
		&"bench":
			sound = &"smash_wood"
			Fx.burst(self, foot + Vector3.UP * 0.5, {"amount": 22, "lifetime": 1.0, "speed": [1.5, 5.0], "spread": 90.0, "size": 0.14,
				"color": Color(0.55, 0.38, 0.22, 1.0), "shape": &"chip", "fade": false})
		&"bin":
			sound = &"smash_plastic"
			Fx.burst(self, foot + Vector3.UP * 0.5, {"amount": 14, "lifetime": 0.9, "speed": [1.5, 4.0], "spread": 90.0, "size": 0.1,
				"color": Color(0.42, 0.44, 0.46, 1.0), "shape": &"chip", "fade": false})
		&"cone":
			sound = &"smash_plastic"
			Fx.burst(self, foot + Vector3.UP * 0.3, {"amount": 8, "lifetime": 0.7, "speed": [1.0, 3.0], "spread": 80.0, "size": 0.09,
				"color": Color(1.0, 0.45, 0.1, 1.0), "shape": &"chip", "fade": false})
		&"bush":
			sound = &"smash_leaves"
			Fx.burst(self, foot + Vector3.UP * 0.5, {"amount": 30, "lifetime": 1.3, "speed": [1.0, 4.0], "spread": 100.0, "size": 0.16,
				"color": Color(0.3, 0.55, 0.2, 1.0), "to_color": Color(0.45, 0.5, 0.15, 1.0), "shape": &"leaf",
				"gravity": Vector3(0.0, -2.2, 0.0), "damping": [0.4, 1.0], "fade": false})
		_:
			pass
	Cues.at(entry.body, sound, clampf(speed - 12.0, -8.0, 2.0))


## A hydrant's water jet: shoots up and rains down for a few seconds, then stops (the loose copy is gone by then or not: it is
## its own node, so it goes back with the hydrant).
func _geyser(entry: Dictionary, foot: Vector3) -> void:
	var jet := Fx.make({"amount": 70, "lifetime": 1.1, "one_shot": false, "direction": Vector3.UP, "spread": 9.0, "speed": [7.0, 10.0],
		"size": 0.14, "color": Color(0.8, 0.9, 1.0, 0.75), "shape": &"drop", "gravity": Vector3(0.0, -13.0, 0.0), "radius": 0.05})
	jet.top_level = true
	add_child(jet)
	jet.global_position = foot + Vector3.UP * 0.5
	jet.emitting = true
	entry.extras.append(jet)
	get_tree().create_timer(7.0).timeout.connect(func() -> void:
		if is_instance_valid(jet):
			jet.emitting = false)
