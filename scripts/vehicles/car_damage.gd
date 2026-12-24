class_name CarDamage
extends Node
## What crashes do to a car (a child of the Car; the driver is never hurt by it): the CAR takes the damage.
##
## - HEALTH: every hard knock costs the car health (`hit`; smashed street props cost a little, `hit_prop`).
## - DENTS, like the old GTA games: where the car was hit, the panels of its model are pushed in and crumpled (the vertices of
##   the body, the glass and the lights move; the amount adds up and is capped). A hard knock at the front tears the HOOD off: it
##   flies away as a loose panel (Debris.throw_piece) and an open, dark engine bay is left.
## - SMOKE and FIRE as health drops: light smoke, thick smoke, black smoke and flames, and the engine loses power. At zero
##   health the car burns for FUSE_SECONDS and then EXPLODES: a fireball, flying debris, the driver is thrown out (a ragdoll,
##   and the explosion is the one thing that hurts them), and a charred wreck is left that cannot be driven. The wreck is put
##   right again (a whole car, same place) once the player is far away (REPAIR_DISTANCE).
##
## Everything is made in code from the model's own meshes, so every car (sedan, SUV, ambulance, police SUV) gets it.
## Sound hooks (silent until you add them, docs/SOUNDS.md): car_explosion, car_fire.

const FUSE_SECONDS := 5.0
const REPAIR_DISTANCE := 90.0
const BLAST_RADIUS := 12.0
const FIRE_SECONDS := 14.0
const SOOT := Color(0.07, 0.065, 0.06)
## The engine bay tub: its top sits this far below the hood line, and it reaches this far below the front box.
const TUB_BELOW_TOP := 0.14
const TUB_DEEPER := 0.1

@export var max_health: float = 100.0

var health: float = 100.0
var wrecked: bool = false
var hood_gone: bool = false

var _car: Car = null
var _chassis: Node3D = null
var _parts: Array[Dictionary] = []   # {node, xf, inverse, surfaces: [{arrays, prim, material, vertices (the originals), indices (the originals)}]}
var _captured: bool = false
var _paints: Array[Dictionary] = []   # {material, base}
var _front_box := AABB()
var _front_damage: float = 0.0
var _stage: int = -1
var _smoke: CPUParticles3D = null
var _fire: CPUParticles3D = null
var _glow: OmniLight3D = null
var _bay: MeshInstance3D = null
var _fuse: float = -1.0
var _wreck_time: float = 0.0
var _check: float = 0.0


func attach_to(car: Car, chassis: Node3D) -> void:
	_car = car
	_chassis = chassis
	health = max_health
	var front := car.get_node_or_null("CollisionFront") as CollisionShape3D
	if front != null and front.shape is BoxShape3D:
		var size := (front.shape as BoxShape3D).size
		_front_box = AABB(front.position - size * 0.5, size)
	else:
		_front_box = AABB(Vector3(-0.9, 0.4, -2.2), Vector3(1.8, 0.5, 1.3))


func get_front_box() -> AABB:
	return _front_box


## The car's own paint materials (they turn black with soot).
func register_paint(material: StandardMaterial3D) -> void:
	_paints.append({"material": material, "base": material.albedo_color})


## 1 = a healthy engine .. 0.55 = a smoking one.
func get_power() -> float:
	return 0.0 if wrecked else lerpf(0.55, 1.0, clampf(health / max_health / 0.4, 0.0, 1.0))


# ---------------------------------------------------------------------------------------------------- taking damage
## The car ran into a wall (or anything solid) at `impact` m/s: `point` and `normal` in the world.
func hit(point: Vector3, normal: Vector3, impact: float) -> void:
	if wrecked:
		return
	var strength := clampf((impact - 2.5) / 16.0, 0.0, 1.0)
	_take(maxf(impact - 3.0, 0.0) * 3.2)
	_dent(point, normal, strength)


## The car smashed a street prop: it costs a little, and leaves a small dent.
func hit_prop(point: Vector3, normal: Vector3, impact: float, cost: float) -> void:
	if wrecked:
		return
	_take(cost * clampf(impact / 10.0, 0.3, 1.5))
	_dent(point, normal, clampf(impact / 40.0, 0.05, 0.3))


func _take(amount: float) -> void:
	if amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	if health <= 0.0 and _fuse < 0.0 and not wrecked:
		_fuse = FUSE_SECONDS   # (it burns first, so there is time to get out)


# ---------------------------------------------------------------------------------------------------- the dents
## Keeps the model's meshes so they can be bent (each car gets its own copy of the meshes).
func _capture() -> void:
	if _captured:
		return
	_captured = true
	var steering := _chassis.get_node_or_null("SteeringWheel")
	var to_chassis := _chassis.global_transform.affine_inverse()
	for node in _chassis.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not mi.mesh is ArrayMesh or (steering != null and steering.is_ancestor_of(mi)):
			continue
		var source := mi.mesh as ArrayMesh
		var surfaces: Array[Dictionary] = []
		var own := ArrayMesh.new()
		for s in source.get_surface_count():
			var arrays := source.surface_get_arrays(s)
			var entry := {
				"arrays": arrays,
				"prim": source.surface_get_primitive_type(s),
				"material": source.surface_get_material(s),
				"vertices": (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate(),
				"indices": (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).duplicate() if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(),
			}
			surfaces.append(entry)
			own.add_surface_from_arrays(entry.prim, arrays)
			own.surface_set_material(s, entry.material)
		mi.mesh = own
		var xf := to_chassis * mi.global_transform
		_parts.append({"node": mi, "xf": xf, "inverse": xf.affine_inverse(), "surfaces": surfaces})


func _rebuild(part: Dictionary) -> void:
	var own := (part.node as MeshInstance3D).mesh as ArrayMesh
	own.clear_surfaces()
	var surfaces: Array = part.surfaces
	for s in surfaces.size():
		var entry: Dictionary = surfaces[s]
		own.add_surface_from_arrays(entry.prim, entry.arrays)
		own.surface_set_material(s, entry.material)


## Pushes the panels near `point` (world) in, along the direction the obstacle pushed (`normal`), crumpled by a hash of the
## vertex position, and bends the top ones (the hood, the roof) down a little. Never more than MAX_PUSH in total.
func _dent(point: Vector3, normal: Vector3, strength: float) -> void:
	if strength <= 0.02:
		return
	_capture()
	var local_point := _chassis.to_local(point)
	var push_dir := (_chassis.global_basis.inverse() * normal).normalized()
	var radius := lerpf(0.6, 1.25, strength)
	var depth := lerpf(0.07, 0.4, strength)
	var in_front := local_point.z < _front_box.position.z + _front_box.size.z * 0.5
	if in_front:
		_front_damage += strength * 55.0
	for part in _parts:
		var xf: Transform3D = part.xf
		var inverse: Transform3D = part.inverse
		var changed := false
		for entry: Dictionary in part.surfaces:
			var vertices: PackedVector3Array = (entry.arrays as Array)[Mesh.ARRAY_VERTEX]
			var originals: PackedVector3Array = entry.vertices
			for k in vertices.size():
				var v := xf * vertices[k]
				var d := v.distance_to(local_point)
				if d >= radius:
					continue
				var falloff := 1.0 - d / radius
				falloff *= falloff * (0.65 + 0.35 * _hash(v))
				var moved := v + push_dir * depth * falloff
				if v.y > 0.7:
					moved.y -= depth * 0.4 * falloff
				var away := xf * originals[k]
				var offset := moved - away
				if offset.length() > 0.5:
					moved = away + offset.normalized() * 0.5
				vertices[k] = inverse * moved
				changed = true
		if changed:
			_rebuild(part)
	if in_front and not hood_gone and _front_damage >= 30.0:
		_tear_off_hood(push_dir)


static func _hash(v: Vector3) -> float:
	return fposmod(sin(v.x * 127.1 + v.y * 311.7 + v.z * 74.7) * 43758.5453, 1.0)


## The hood panel (the upward-facing triangles of the body over the engine) comes off and flies; a dark engine bay shows.
func _tear_off_hood(push_dir: Vector3) -> void:
	hood_gone = true
	_capture()
	var top := _front_box.end.y
	var centre := _front_box.get_center()
	for part in _parts:
		if not (part.node as MeshInstance3D).name.to_lower().contains("body"):
			continue
		var xf: Transform3D = part.xf
		var surfaces: Array = part.surfaces
		for s in surfaces.size():
			var entry: Dictionary = surfaces[s]
			var arrays: Array = entry.arrays
			if arrays[Mesh.ARRAY_INDEX] == null:
				continue
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var keep := PackedInt32Array()
			var take := PackedInt32Array()
			var sum := Vector3.ZERO
			for t in range(0, indices.size(), 3):
				var a := xf * vertices[indices[t]]
				var b := xf * vertices[indices[t + 1]]
				var c := xf * vertices[indices[t + 2]]
				var middle := (a + b + c) / 3.0
				var up := absf((b - a).cross(c - a).normalized().y)
				var inside := absf(middle.x - centre.x) < _front_box.size.x * 0.42 \
						and middle.z > _front_box.position.z - 0.05 and middle.z < _front_box.end.z + 0.1 \
						and middle.y > top - 0.3 and up > 0.5
				if inside:
					take.append_array([indices[t], indices[t + 1], indices[t + 2]])
					sum += middle
				else:
					keep.append_array([indices[t], indices[t + 1], indices[t + 2]])
			if take.is_empty():
				continue
			var middle_of_panel := sum / float(take.size() / 3)
			# the panel as its own mesh, recentred on its middle so that it tumbles about itself
			var piece_arrays: Array = arrays.duplicate()
			var shifted := PackedVector3Array()
			var local_middle: Vector3 = (part.inverse as Transform3D) * middle_of_panel
			for vertex in vertices:
				shifted.append(vertex - local_middle)
			piece_arrays[Mesh.ARRAY_VERTEX] = shifted
			piece_arrays[Mesh.ARRAY_INDEX] = take
			var piece := ArrayMesh.new()
			piece.add_surface_from_arrays(entry.prim, piece_arrays)
			var material: Material = (part.node as MeshInstance3D).get_surface_override_material(s)
			if material == null:
				material = entry.material
			piece.surface_set_material(0, material)   # the piece has just the one surface
			var world := (part.node as MeshInstance3D).global_transform * Transform3D(Basis.IDENTITY, local_middle)
			var heading := -push_dir
			var launch := Vector3(heading.x, 0.0, heading.z).normalized() * 3.0 + Vector3.UP * 5.5 + _car.velocity * 0.6
			Debris.throw_piece(piece, world, launch, Vector3(randf_range(-5.0, 5.0), randf_range(-3.0, 3.0), randf_range(-5.0, 5.0)),
					Vector3(_front_box.size.x * 0.8, 0.06, _front_box.size.z * 0.9))
			arrays[Mesh.ARRAY_INDEX] = keep
			_rebuild(part)
	_show_engine_bay()


## The body has no inside (it is a single-sided shell), so with the hood gone you would look through the fenders at the world
## behind. The engine bay is a closed tub whose inside faces show (a box with flipped faces): every line of sight into the
## opening, from outside or from the seat, ends on a dark wall. An engine block sits in it.
func _show_engine_bay() -> void:
	if _bay == null:
		_bay = MeshInstance3D.new()
		var tub := BoxMesh.new()
		tub.size = Vector3(_front_box.size.x * 0.8, _front_box.size.y + TUB_DEEPER - TUB_BELOW_TOP, _front_box.size.z * 0.96)
		tub.flip_faces = true
		var dark := StandardMaterial3D.new()
		dark.albedo_color = Color(0.06, 0.06, 0.065)
		dark.roughness = 0.9
		tub.material = dark
		_bay.mesh = tub
		_bay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_chassis.add_child(_bay)
		var engine := MeshInstance3D.new()
		var block := BoxMesh.new()
		block.size = Vector3(_front_box.size.x * 0.5, 0.32, _front_box.size.z * 0.5)
		var metal := StandardMaterial3D.new()
		metal.albedo_color = Color(0.16, 0.16, 0.17)
		metal.roughness = 0.6
		metal.metallic = 0.4
		block.material = metal
		engine.mesh = block
		engine.position = Vector3(0.0, -(_bay.mesh as BoxMesh).size.y * 0.5 + 0.2, 0.0)
		_bay.add_child(engine)
	_bay.position = _front_box.get_center() + Vector3(0.0, (TUB_BELOW_TOP + TUB_DEEPER) * -0.5 + TUB_DEEPER, 0.0)
	_bay.visible = true


# ---------------------------------------------------------------------------------------------------- smoke, fire, explosion
func process(delta: float) -> void:
	if health >= max_health and not wrecked:
		return
	var f := health / max_health
	var stage := 0
	if wrecked:
		stage = 4
	elif f <= 0.15:
		stage = 3
	elif f <= 0.35:
		stage = 2
	elif f <= 0.6:
		stage = 1
	if stage != _stage:
		_set_stage(stage)
	if _glow != null and _glow.visible:
		_glow.light_energy = randf_range(0.8, 2.0)
	if _fuse >= 0.0:
		_fuse -= delta
		if _fuse < 0.0:
			explode()
	if wrecked:
		_wreck_time += delta
		if _fire != null and _wreck_time > FIRE_SECONDS:
			_stop_fire()
		_check -= delta
		if _check <= 0.0:
			_check = 1.0
			var watcher := _car.get_tree().get_first_node_in_group("players") as Node3D
			if _wreck_time > 25.0 and (watcher == null or watcher.global_position.distance_to(_car.global_position) > REPAIR_DISTANCE):
				repair()


func _engine_point() -> Vector3:
	return _front_box.get_center() + Vector3(0.0, _front_box.size.y * 0.5 + 0.1, 0.0)


func _set_stage(stage: int) -> void:
	_stage = stage
	_clear_emitters()
	if stage == 0:
		_set_soot(0.0)
		return
	var smoke := {"one_shot": false, "amount": 8, "lifetime": 1.8, "direction": Vector3.UP, "spread": 18.0, "speed": [0.7, 1.4],
			"gravity": Vector3(0.0, 0.5, 0.0), "size": 0.55, "grow": true, "radius": 0.15, "damping": [0.2, 0.5],
			"color": Color(0.88, 0.88, 0.88, 0.32)}
	match stage:
		2:
			smoke.amount = 16
			smoke.size = 0.7
			smoke.color = Color(0.4, 0.4, 0.4, 0.7)
		3:
			smoke.amount = 26
			smoke.size = 0.9
			smoke.speed = [1.0, 2.0]
			smoke.color = Color(0.08, 0.08, 0.08, 0.9)
		4:
			smoke.amount = 34
			smoke.size = 1.3
			smoke.speed = [1.4, 2.8]
			smoke.lifetime = 2.6
			smoke.radius = 0.5
			smoke.color = Color(0.05, 0.05, 0.05, 0.9)
	_smoke = Fx.make(smoke)
	_car.add_child(_smoke)
	_smoke.position = _engine_point() if stage < 4 else Vector3(0.0, 1.0, 0.0)
	_smoke.emitting = true
	if stage >= 3:
		_fire = Fx.make({"one_shot": false, "amount": 34, "lifetime": 0.7, "direction": Vector3.UP, "spread": 22.0, "speed": [1.4, 3.0],
				"gravity": Vector3(0.0, 1.8, 0.0), "size": 0.34, "radius": 0.3, "glow": true,
				"color": Color(1.0, 0.5, 0.08, 1.0), "to_color": Color(0.7, 0.05, 0.0, 0.0), "grow": false})
		_car.add_child(_fire)
		_fire.position = _engine_point() if stage < 4 else Vector3(0.0, 0.7, 0.0)
		_fire.emitting = true
		_glow = OmniLight3D.new()
		_glow.light_color = Color(1.0, 0.55, 0.2)
		_glow.omni_range = 7.0
		_glow.light_energy = 1.5
		_car.add_child(_glow)
		_glow.position = _fire.position + Vector3(0.0, 0.5, 0.0)
		Cues.at(_car, &"car_fire", -6.0)
	_set_soot(0.0 if stage < 2 else (0.35 if stage < 4 else 0.92))


func _clear_emitters() -> void:
	for emitter: Node in [_smoke, _fire, _glow]:
		if is_instance_valid(emitter):
			emitter.queue_free()
	_smoke = null
	_fire = null
	_glow = null


func _stop_fire() -> void:
	if is_instance_valid(_fire):
		_fire.emitting = false
		_fire.queue_free()
		_fire = null
	if is_instance_valid(_glow):
		_glow.queue_free()
		_glow = null
	if is_instance_valid(_smoke):
		_smoke.amount = 14
		_smoke.lifetime = 3.0


func _set_soot(amount: float) -> void:
	for paint in _paints:
		(paint.material as StandardMaterial3D).albedo_color = (paint.base as Color).lerp(SOOT, amount)


func explode() -> void:
	if wrecked:
		return
	wrecked = true
	_fuse = -1.0
	_wreck_time = 0.0
	Stats.add(&"cars_exploded")   # (the ambulance comes only if the blast takes somebody's last health: see WalkingNPC.blast)
	var at := _car.global_position + Vector3.UP * 0.9
	Fx.burst(_car, at, {"amount": 90, "lifetime": 1.1, "speed": [3.0, 9.0], "spread": 180.0, "size": 0.75, "radius": 0.5, "glow": true,
			"gravity": Vector3(0.0, 1.0, 0.0), "damping": [1.0, 2.0], "color": Color(1.0, 0.6, 0.12, 1.0), "to_color": Color(0.6, 0.05, 0.0, 0.0)})
	Fx.burst(_car, at, {"amount": 40, "lifetime": 3.4, "speed": [1.5, 6.0], "spread": 180.0, "size": 1.5, "radius": 0.6, "grow": true,
			"gravity": Vector3(0.0, 1.8, 0.0), "damping": [0.8, 1.6], "color": Color(0.06, 0.06, 0.06, 0.9)})
	Fx.burst(_car, at, {"amount": 40, "lifetime": 1.4, "speed": [5.0, 14.0], "spread": 180.0, "size": 0.12, "radius": 0.3, "shape": &"chip",
			"glow": true, "gravity": Vector3(0.0, -14.0, 0.0), "color": Color(1.0, 0.8, 0.4, 1.0), "to_color": Color(1.0, 0.3, 0.0, 0.0)})
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.7, 0.35)
	flash.omni_range = 16.0
	flash.light_energy = 8.0
	_car.get_tree().current_scene.add_child(flash)
	flash.global_position = at
	var fade := flash.create_tween()
	fade.tween_property(flash, "light_energy", 0.0, 0.7)
	fade.tween_callback(flash.queue_free)
	Cues.at(_car, &"car_explosion", 4.0)
	for part in _parts:
		if (part.node as MeshInstance3D).name.to_lower().contains("glass"):
			(part.node as MeshInstance3D).visible = false
	if not _captured:
		for node in _chassis.find_children("glass*", "MeshInstance3D", true, false):
			(node as Node3D).visible = false
	_car.hop(2.4, 0.5)   # (the blast lifts the wreck off the ground)
	_blast(at)
	_car.velocity = Vector3.ZERO
	_car.speed = 0.0
	_set_stage(4)


## The blast: everything within BLAST_RADIUS is flung away from the middle, the more so the closer it is.
## Loose objects (items, debris) get an impulse, street props are smashed, other cars bounce and roll, people are thrown
## as ragdolls (the player too: the driver hurts, the one thing in a crash that does), see `Fighter.blast`, `WalkingNPC.blast`.
func _blast(at: Vector3) -> void:
	var space := _car.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = BLAST_RADIUS
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, at)
	query.collision_mask = 0xFFFFFFFF
	query.exclude = [_car.get_rid()]
	var done: Dictionary = {}
	for hit: Dictionary in space.intersect_shape(query, 600):
		var body := hit.collider as Node3D
		if body == null:
			continue
		var centre := body.global_position
		var away := centre - at
		away.y = 0.0
		away = away.normalized() if away.length() > 0.1 else Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
		var fall := clampf(1.0 - centre.distance_to(at) / BLAST_RADIUS, 0.15, 1.0)
		if body is CollisionObject3D:
			var owner_id := (body as CollisionObject3D).shape_find_owner(hit.shape)
			if owner_id >= 0:
				var shape_node := (body as CollisionObject3D).shape_owner_get_owner(owner_id)
				if shape_node != null and shape_node.has_meta(&"smash"):
					var thing := shape_node.get_meta(&"smash") as Smashable
					if not thing.broken and not done.has(thing):
						done[thing] = true
						Debris.smash(thing, away * 20.0 * fall + Vector3.UP * 6.0, thing.origin.origin)
					continue
		if done.has(body):
			continue
		done[body] = true
		if body is RigidBody3D:
			(body as RigidBody3D).apply_central_impulse((away * 9.0 * fall + Vector3.UP * 7.0 * fall) * (body as RigidBody3D).mass)
			(body as RigidBody3D).apply_torque_impulse(Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 2.0 * fall)
		elif body is Vehicle:
			(body as Vehicle).nudge(away * 9.0 * fall, 1.1 * fall)
		elif body is WalkingNPC:
			(body as WalkingNPC).blast(at, 85.0 * fall, [], Vector3.ZERO, 80.0 * fall)
		elif body.has_method(&"blast"):
			body.call(&"blast", at, 85.0 * fall)
	# the player: the driver is thrown out of the car, anyone else near is knocked about
	var player := _car.rider
	if player == null:
		var near := _car.get_tree().get_first_node_in_group("players") as Player
		if near != null and near.global_position.distance_to(at) < BLAST_RADIUS:
			player = near
	if player != null:
		var gap := player.global_position - at
		gap.y = 0.0
		var heading := gap.normalized() if gap.length() > 0.2 else Vector3.RIGHT
		var close := clampf(1.0 - player.global_position.distance_to(at) / BLAST_RADIUS, 0.3, 1.0)
		player.hurt_in_crash(5.0 * close)   # (the burn; the landing after the throw does the rest)
		player.throw_body(heading * 11.0 * close + Vector3.UP * (7.0 + 4.0 * close),
				Vector3(randf_range(-6.0, 6.0), randf_range(-4.0, 4.0), randf_range(-6.0, 6.0)))


## A whole car again (after a wreck, once nobody is looking).
func repair() -> void:
	for part in _parts:
		var surfaces: Array = part.surfaces
		for entry: Dictionary in surfaces:
			var arrays: Array = entry.arrays
			arrays[Mesh.ARRAY_VERTEX] = (entry.vertices as PackedVector3Array).duplicate()
			if (entry.indices as PackedInt32Array).size() > 0:
				arrays[Mesh.ARRAY_INDEX] = (entry.indices as PackedInt32Array).duplicate()
		_rebuild(part)
		(part.node as MeshInstance3D).visible = true
	for node in _chassis.find_children("glass*", "MeshInstance3D", true, false):
		(node as Node3D).visible = true
	if _bay != null:
		_bay.visible = false
	health = max_health
	wrecked = false
	hood_gone = false
	_front_damage = 0.0
	_fuse = -1.0
	_set_stage(0)
	_stage = -1
