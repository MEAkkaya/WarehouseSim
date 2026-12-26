class_name WeatherView
extends Node3D
## What the weather looks like around the camera: falling rain with little splashes, and "am I indoors?" (so fog stays
## outside). Everything is made here in code, no textures. One node in world.tscn; the grey sky, the weak sun and the fog itself
## are DayNightCycle's work.
##
## The drops are GPU particles in a box above the camera. A height field (a picture of every roof and floor seen from above)
## stops them where they hit something, so it does not rain inside buildings or tunnels.

## The visual layer the rain is drawn on (so cameras like the map's can leave it out).
const LAYER := 11
const DROPS := 10000
const SPLASHES := 4000
const SPEED := 19.0
## Half the side of the square around the camera that it rains in.
const REACH := 17.0
## The drops start this far above the camera (and never lower than MIN_TOP: above the tallest roofs).
const ABOVE := 11.0
const MIN_TOP := 20.0
const FIELD_STEP := 6.0          ## the height field is re-centred in steps of this size
const INDOOR_CHECK := 0.15       ## seconds
## How a drop moves: it starts somewhere in the box, falls with a little wind, and when it lands it disappears and puts a splash
## ON the surface (a fast drop is already a bit below a thin roof when the hit is seen, so the splash is lifted back onto it).
const RAIN_PROCESS := """shader_type particles;
uniform float reach = 17.0;
uniform float speed = 19.0;

float rand(uint seed) {
	seed = (seed ^ 61u) ^ (seed >> 16u);
	seed *= 9u;
	seed = seed ^ (seed >> 4u);
	seed *= 668265261u;
	seed = seed ^ (seed >> 15u);
	return float(seed % 65536u) / 65535.0;
}

void start() {
	uint seed = NUMBER * 13u + RANDOM_SEED + uint(TIME * 977.0) * 7919u;
	vec3 at = EMISSION_TRANSFORM[3].xyz + vec3(rand(seed) - 0.5, (rand(seed + 1u) - 0.5) * 0.1, rand(seed + 2u) - 0.5) * vec3(reach * 2.0, 20.0, reach * 2.0);
	vec3 way = normalize(vec3(0.12, -1.0, 0.04));
	VELOCITY = way * speed * (0.9 + 0.2 * rand(seed + 3u));
	// the mesh's +y points the way it falls
	vec3 side = normalize(cross(way, vec3(0.0, 0.0, 1.0)));
	TRANSFORM = mat4(vec4(side, 0.0), vec4(way, 0.0), vec4(cross(side, way), 0.0), vec4(at, 1.0));
}

void process() {
	if (COLLIDED) {
		mat4 splash = mat4(1.0);
		splash[3].xyz = TRANSFORM[3].xyz + COLLISION_NORMAL * (COLLISION_DEPTH + 0.015);
		emit_subparticle(splash, vec3(0.0), vec4(0.0), vec4(0.0), FLAG_EMIT_POSITION);
		ACTIVE = false;
	}
}
"""

var _rain: GPUParticles3D
var _splashes: GPUParticles3D
var _field: GPUParticlesCollisionHeightField3D
var _drop_material: StandardMaterial3D
var _splash_material: ShaderMaterial
var _check_left: float = 0.0
var _under_roof: bool = false
var _nudge: float = 0.0


func _ready() -> void:
	_build_splashes()
	_build_rain()
	_field = GPUParticlesCollisionHeightField3D.new()
	_field.size = Vector3(48.0, 44.0, 48.0)
	_field.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_1024
	_field.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	add_child(_field)
	_set_raining(false)
	add_child(RainSound.new())
	add_child(OutdoorSounds.new())
	add_child(Thunder.new())


func _build_rain() -> void:
	_drop_material = StandardMaterial3D.new()
	_drop_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_drop_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_drop_material.albedo_color = Color(0.75, 0.8, 0.9, 0.3)
	# drops right in front of the eyes would look like rods: fade them out
	_drop_material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	_drop_material.distance_fade_min_distance = 0.6
	_drop_material.distance_fade_max_distance = 4.0
	var shader := Shader.new()
	shader.code = RAIN_PROCESS
	var process := ShaderMaterial.new()
	process.shader = shader
	process.set_shader_parameter("reach", REACH)
	process.set_shader_parameter("speed", SPEED)
	_rain = _particles(DROPS, 1.5, process, _streak_mesh())
	_rain.fixed_fps = 60
	_rain.collision_base_size = 0.05
	_rain.sub_emitter = _rain.get_path_to(_splashes)


## A thin streak that ends AT the particle (its tail is behind it), so it never pokes through the surface it lands on.
func _streak_mesh() -> ArrayMesh:
	var box := BoxMesh.new()
	box.size = Vector3(0.008, 0.5, 0.008)
	var arrays := box.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		points[i].y -= 0.25   # (+y is the way it falls)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _drop_material)
	return mesh


## A ring that opens on the ground and fades.
func _build_splashes() -> void:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec4 tint : source_color = vec4(0.8, 0.85, 0.95, 0.5);
varying float age;
void vertex() {
	age = INSTANCE_CUSTOM.y;
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float ring = smoothstep(0.28, 0.0, abs(d - 0.25 - 0.65 * age));
	ALBEDO = tint.rgb;
	ALPHA = ring * tint.a * (1.0 - age);
}
"""
	_splash_material = ShaderMaterial.new()
	_splash_material.shader = shader
	var ring := PlaneMesh.new()
	ring.size = Vector2(0.17, 0.17)
	ring.material = _splash_material
	var process := ParticleProcessMaterial.new()
	process.gravity = Vector3.ZERO
	process.initial_velocity_min = 0.0
	process.initial_velocity_max = 0.0
	_splashes = _particles(SPLASHES, 0.28, process, ring)
	_splashes.emitting = false   # (only the drops that land make splashes)


func _particles(amount: int, lifetime: float, process: Material, mesh: Mesh) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = lifetime
	particles.local_coords = false   # the drops stay in the world while the emitter follows the camera
	particles.process_material = process
	particles.draw_pass_1 = mesh
	particles.layers = 1 << (LAYER - 1)
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-40.0, -45.0, -40.0), Vector3(80.0, 60.0, 80.0))
	particles.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(particles)
	return particles


func _set_raining(on: bool) -> void:
	_rain.emitting = on
	_rain.visible = on
	_splashes.visible = on
	_field.visible = on


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var at := camera.global_position
	_check_left -= delta
	if _check_left <= 0.0:
		_check_left = INDOOR_CHECK
		_under_roof = _is_under_roof(at)
	Weather.indoors = move_toward(Weather.indoors, 1.0 if _under_roof else 0.0, delta * 2.5)

	var raining := Weather.rain > 0.01
	if raining != _rain.visible:
		_set_raining(raining)
	if not raining:
		return
	_rain.amount_ratio = Weather.rain
	var top := maxf(at.y + ABOVE, MIN_TOP)
	_rain.global_position = Vector3(at.x, top, at.z)
	_splashes.global_position = Vector3(at.x, 0.0, at.z)
	# (the height field only redraws when it moves: a tiny nudge now and then picks up things that appeared since)
	_nudge += delta
	var wobble := 0.002 if fmod(_nudge, 2.0) < 1.0 else 0.0
	_field.global_position = Vector3(snappedf(at.x, FIELD_STEP), 17.0 + wobble, snappedf(at.z, FIELD_STEP))
	# unshaded drops have to be told when it is dark
	var day := maxf(smoothstep(-0.1, 0.35, GameState.get_sun_height()), Weather.flash)
	var colour := Color(0.2, 0.25, 0.36).lerp(Color(0.78, 0.83, 0.92), day)
	_drop_material.albedo_color = Color(colour, 0.32)
	_splash_material.set_shader_parameter("tint", Color(colour, 0.55))


## Is there a roof over this point?
func _is_under_roof(at: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.2, at + Vector3.UP * 30.0, 1)
	var player := get_tree().get_first_node_in_group("players") as Player
	if player != null:
		query.exclude = [player.get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()
