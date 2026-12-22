class_name Fx
extends RefCounted
## Small particle effects made in code (smoke, sparks, splinters, water...), so a new effect is a dictionary of numbers
## instead of a scene. `Fx.make(options)` returns a CPUParticles3D you add to the tree yourself (for something that
## keeps going, like smoke); `Fx.burst(parent, position, options)` fires it once and removes it afterwards.
##
## Options (all optional): amount, lifetime, one_shot, direction, spread (degrees), speed [min, max], gravity (Vector3),
## damping [min, max], radius (of the emission sphere), size (the particle's size in metres), size_random (0..1),
## color (Color; with `fade` it ends fully transparent), to_color (a second colour it changes into), shape
## (&"ball", &"chip", &"drop", &"leaf"), glow (bright, unaffected by light), grow (the particle swells as it ages),
## flat (0..1: flatten the burst into a disc, for dust).

## A puff's quad is this much bigger than `size`, since its edge fades to nothing.
const PUFF_GROW := 1.8

static var _soft: GradientTexture2D = null


## White in the middle, clear at the rim.
static func _soft_texture() -> GradientTexture2D:
	if _soft == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
		gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0.0)])
		_soft = GradientTexture2D.new()
		_soft.gradient = gradient
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 64
		_soft.height = 64
	return _soft


static func make(o: Dictionary) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var one_shot: bool = o.get("one_shot", true)
	p.amount = o.get("amount", 12)
	p.lifetime = o.get("lifetime", 1.0)
	p.one_shot = one_shot
	p.explosiveness = o.get("explosiveness", 0.92 if one_shot else 0.0)
	p.local_coords = false
	p.emitting = false
	p.direction = o.get("direction", Vector3.UP)
	p.spread = o.get("spread", 60.0)
	var speed: Array = o.get("speed", [1.0, 3.0])
	p.initial_velocity_min = speed[0]
	p.initial_velocity_max = speed[1]
	p.gravity = o.get("gravity", Vector3(0.0, -9.8, 0.0))
	var damping: Array = o.get("damping", [0.0, 0.0])
	p.damping_min = damping[0]
	p.damping_max = damping[1]
	p.flatness = o.get("flat", 0.0)
	var radius: float = o.get("radius", 0.0)
	if radius > 0.0:
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = radius
	var size: float = o.get("size", 0.1)
	var size_random: float = o.get("size_random", 0.4)
	p.scale_amount_min = 1.0 - size_random
	p.scale_amount_max = 1.0 + size_random * 0.5
	p.angular_velocity_min = -180.0
	p.angular_velocity_max = 180.0
	if o.get("grow", false):
		var curve := Curve.new()
		curve.add_point(Vector2(0.0, 0.35))
		curve.add_point(Vector2(1.0, 1.0))
		p.scale_amount_curve = curve
	var color: Color = o.get("color", Color(0.8, 0.8, 0.8, 1.0))
	var ramp := Gradient.new()
	ramp.set_color(0, color)
	var end_color: Color = o.get("to_color", color)
	end_color.a = 0.0 if o.get("fade", true) else end_color.a
	ramp.set_color(1, end_color)
	p.color_ramp = ramp
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if o.get("glow", false):
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	else:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if color.a < 0.95 else BaseMaterial3D.SHADING_MODE_PER_VERTEX
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shape: StringName = o.get("shape", &"ball")
	var mesh: Mesh
	match shape:
		&"chip":
			var box := BoxMesh.new()
			box.size = Vector3(size, size * 0.35, size * 0.7)
			mesh = box
			p.particle_flag_align_y = false
		&"drop":
			var box := BoxMesh.new()
			box.size = Vector3(size * 0.25, size, size * 0.25)
			mesh = box
			p.particle_flag_align_y = true
		&"leaf":
			var quad := QuadMesh.new()
			quad.size = Vector2(size, size * 0.7)
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
			mesh = quad
		_:
			if color.a < 0.95 or o.get("glow", false):
				# smoke, dust, fire: a soft round puff facing you (a see-through sphere reads as a hard-edged disc)
				var puff := QuadMesh.new()
				puff.size = Vector2(size, size) * PUFF_GROW
				material.albedo_texture = _soft_texture()
				material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
				material.billboard_keep_scale = true
				mesh = puff
				mesh.material = material
				p.mesh = mesh
				return p
			var ball := SphereMesh.new()
			ball.radius = size * 0.5
			ball.height = size
			ball.radial_segments = 12
			ball.rings = 6
			mesh = ball
	mesh.material = material
	p.mesh = mesh
	return p


## Fires `make(o)` once at `at` (world) under `parent` and removes it when the particles are gone.
static func burst(parent: Node, at: Vector3, o: Dictionary) -> CPUParticles3D:
	var p := make(o)
	p.top_level = true
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	var life: float = float(o.get("lifetime", 1.0)) + 0.6
	parent.get_tree().create_timer(life).timeout.connect(p.queue_free)
	return p


## A cloud of dust at the foot of something that was hit.
static func dust(parent: Node, at: Vector3, strength: float = 0.6) -> void:
	burst(parent, at + Vector3.UP * 0.1, {"amount": int(lerpf(6.0, 20.0, strength)), "lifetime": 0.9, "speed": [0.5, 1.5 + strength * 2.0],
		"spread": 80.0, "flat": 0.6, "gravity": Vector3(0.0, -0.3, 0.0), "damping": [1.0, 2.0], "size": 0.45, "grow": true,
		"color": Color(0.78, 0.74, 0.66, 0.34)})
