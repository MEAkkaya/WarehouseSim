class_name Water
extends RefCounted
## The water of the lakes, for anything that gets wet: where it is, how deep something stands in it, and the splash
## and ripple effects. The lakes themselves come from TownLayout.LAKES (filled when the town loads) and LakeBasin.


## Height of the water surface.
static func level() -> float:
	return LakeBasin.water_level()


## Is there water at this spot on the map (x, z)? `margin` keeps away from the shore (0.05 = 5% of the radius).
static func is_water(point: Vector2, margin: float = 0.0) -> bool:
	for lake in TownLayout.LAKES:
		if TownLayout.ellipse_value(point, lake.center, lake.radius) < 1.0 - margin:
			return true
	return false


## How far below the surface `position` is, in metres (0 = dry).
static func depth_at(position: Vector3) -> float:
	var below := level() - position.y
	if below <= 0.0 or not is_water(Vector2(position.x, position.z)):
		return 0.0
	return below


## Drops flying up from the surface at (x, z) of `at`. `strength` 0.2 (a plop) to 1.5 (someone falling in).
static func splash(parent: Node, at: Vector3, strength: float = 0.6) -> void:
	var drops := CPUParticles3D.new()
	drops.one_shot = true
	drops.explosiveness = 0.95
	drops.amount = int(lerpf(10.0, 46.0, clampf(strength, 0.0, 1.0)))
	drops.lifetime = 0.75
	drops.local_coords = false
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	drops.emission_sphere_radius = 0.05 + 0.15 * strength
	drops.direction = Vector3.UP
	drops.spread = 38.0
	drops.initial_velocity_min = 0.8 + strength
	drops.initial_velocity_max = 1.6 + 2.6 * strength
	drops.gravity = Vector3(0.0, -9.8, 0.0)
	drops.scale_amount_min = 0.5
	drops.scale_amount_max = 1.3
	var drop := BoxMesh.new()
	drop.size = Vector3.ONE * 0.035
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color(0.85, 0.94, 0.97)
	drop.material = white
	drops.mesh = drop
	parent.add_child(drops)
	drops.global_position = Vector3(at.x, level() + 0.02, at.z)
	drops.emitting = true
	drops.get_tree().create_timer(1.4).timeout.connect(drops.queue_free)
	ripple(parent, at, 0.4 + strength, 1.1)


## A ring that spreads on the surface and fades.
static func ripple(parent: Node, at: Vector3, size: float = 0.6, seconds: float = 1.1) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 3
	ring.mesh = torus
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.9, 0.97, 1.0, 0.55)
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ring)
	ring.global_position = Vector3(at.x, level() + 0.015, at.z)
	ring.scale = Vector3(0.06, 0.06, 0.06)
	var tween := ring.create_tween().set_parallel(true)
	tween.tween_property(ring, "scale", Vector3(size, 0.06, size), seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, seconds)
	tween.chain().tween_callback(ring.queue_free)
