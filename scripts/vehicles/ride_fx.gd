class_name RideFx
extends Node3D
## Dust, sparks and wind for things you ride (a child of the vehicle). `puff` is a one-off cloud (a landing, a push, a
## skid starting), `set_dust` a trail that lasts while you slide, `set_sparks` the shower off a grind, `set_wind` the
## streaks of air that go past when you are really moving.

var _dust: CPUParticles3D = null
var _sparks: CPUParticles3D = null
var _glow: OmniLight3D = null
var _wind: CPUParticles3D = null
var _wind_material: StandardMaterial3D = null


func _ready() -> void:
	_dust = _make_dust()
	_dust.amount = 28
	_dust.lifetime = 0.55
	add_child(_dust)
	_sparks = CPUParticles3D.new()
	_sparks.emitting = false
	_sparks.amount = 54
	_sparks.lifetime = 0.34
	_sparks.local_coords = false
	_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_sparks.emission_sphere_radius = 0.05
	_sparks.spread = 34.0
	_sparks.initial_velocity_min = 1.4
	_sparks.initial_velocity_max = 4.2
	_sparks.gravity = Vector3(0.0, -11.0, 0.0)
	_sparks.particle_flag_align_y = true
	_sparks.scale_amount_min = 0.5
	_sparks.scale_amount_max = 1.2
	var streak := BoxMesh.new()
	streak.size = Vector3(0.012, 0.085, 0.012)
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color(1.0, 0.78, 0.3)
	hot.emission_enabled = true
	hot.emission = Color(1.0, 0.6, 0.15)
	hot.emission_energy_multiplier = 3.0
	streak.material = hot
	_sparks.mesh = streak
	add_child(_sparks)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.6, 0.2)
	_glow.omni_range = 1.8
	_glow.light_energy = 0.0
	_glow.visible = false
	add_child(_glow)
	_wind = CPUParticles3D.new()
	_wind.emitting = false
	_wind.amount = 22
	_wind.lifetime = 0.32
	_wind.local_coords = true        # (carried along with you, streaming back)
	_wind.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_wind.emission_ring_axis = Vector3.BACK
	_wind.emission_ring_radius = 2.4
	_wind.emission_ring_inner_radius = 1.25
	_wind.emission_ring_height = 2.0
	_wind.direction = Vector3.BACK
	_wind.spread = 0.0
	_wind.initial_velocity_min = 14.0
	_wind.initial_velocity_max = 20.0
	_wind.gravity = Vector3.ZERO
	_wind.position = Vector3(0.0, 1.35, -4.0)
	var thread := BoxMesh.new()
	thread.size = Vector3(0.006, 0.006, 0.7)
	_wind_material = StandardMaterial3D.new()
	_wind_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wind_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wind_material.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	thread.material = _wind_material
	_wind.mesh = thread
	_wind.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wind)


func _make_dust() -> CPUParticles3D:
	var dust := CPUParticles3D.new()
	dust.emitting = false
	dust.local_coords = false
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	dust.emission_sphere_radius = 0.1
	dust.direction = Vector3.UP
	dust.spread = 80.0
	dust.initial_velocity_min = 0.3
	dust.initial_velocity_max = 1.0
	dust.gravity = Vector3(0.0, -0.6, 0.0)
	dust.damping_min = 1.0
	dust.damping_max = 2.2
	dust.scale_amount_min = 0.6
	dust.scale_amount_max = 1.5
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(0.35, 1.0))
	grow.add_point(Vector2(1.0, 0.0))
	dust.scale_amount_curve = grow
	var ball := SphereMesh.new()
	ball.radius = 0.05
	ball.height = 0.1
	ball.radial_segments = 8
	ball.rings = 4
	var pale := StandardMaterial3D.new()
	pale.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pale.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pale.albedo_color = Color(0.82, 0.78, 0.7, 0.55)
	ball.material = pale
	dust.mesh = ball
	return dust


## A cloud at `at` (world). `strength` 0..1.
func puff(at: Vector3, strength: float = 0.5) -> void:
	var cloud := _make_dust()
	cloud.one_shot = true
	cloud.explosiveness = 0.95
	cloud.amount = int(lerpf(6.0, 26.0, clampf(strength, 0.0, 1.0)))
	cloud.lifetime = 0.5
	cloud.initial_velocity_max = 0.8 + 2.0 * strength
	cloud.direction = Vector3.UP
	cloud.flatness = 0.65
	cloud.top_level = true
	add_child(cloud)
	cloud.global_position = at + Vector3.UP * 0.05
	cloud.emitting = true
	get_tree().create_timer(1.0).timeout.connect(cloud.queue_free)


func set_dust(on: bool, at: Vector3 = Vector3.ZERO) -> void:
	if on:
		_dust.global_position = at + Vector3.UP * 0.04
	_dust.emitting = on


## `back` = the way the sparks fly.
func set_sparks(on: bool, at: Vector3 = Vector3.ZERO, back: Vector3 = Vector3.BACK) -> void:
	_sparks.emitting = on
	_glow.visible = on
	if on:
		_sparks.global_position = at
		_sparks.direction = (back + Vector3.UP * 0.7).normalized()
		_glow.global_position = at + Vector3.UP * 0.1
		_glow.light_energy = randf_range(0.5, 1.5)


## `strength` 0 (none) .. 1 (flat out).
func set_wind(strength: float) -> void:
	_wind.emitting = strength > 0.05
	_wind_material.albedo_color.a = 0.22 * strength


func stop() -> void:
	set_dust(false)
	set_sparks(false)
	set_wind(0.0)
