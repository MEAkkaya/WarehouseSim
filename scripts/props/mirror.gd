class_name Mirror
extends Interactable
## A wall mirror you can look into (and use: it opens the character creator). Front = +Z, origin = the wall contact point.
##
## The reflection is a real planar reflection, kept cheap: a SubViewport sharing the world and a Camera3D in it. The camera
## stands where the player's eye is reflected across the glass plane and looks through the glass rectangle with an
## off-axis frustum whose NEAR plane is the glass itself, so nothing behind the wall is drawn (assets/shaders/mirror.gdshader
## then shows the texture flipped left-right). The viewport only renders while the player is close, in front of the mirror,
## looking towards it and not behind a wall; otherwise nothing extra is drawn.
## The player sees their own body because the parts hidden in first person sit on visual layer 4 (HumanModel.MIRROR_LAYER),
## which the player's camera leaves out and this camera includes.

## Visual layer 12: the mirror's own frame and glass. The mirror camera leaves it out (the frame is in front of the glass plane).
const OWN_LAYER := 1 << 11
const SHADER := preload("res://assets/shaders/mirror.gdshader")
## Never rendered in the reflection: the rain drops follow the player's camera.
const SKIPPED_LAYERS := (1 << (WeatherView.LAYER - 1)) | OWN_LAYER

## Only while the eye is closer than this (m) is the reflection updated.
@export var view_range: float = 7.0
## How far the reflection sees behind the glass plane (m).
@export var far_distance: float = 30.0
## Resolution of the reflection texture: pixels per metre of glass (about 256 wide for a 0.8 m mirror).
@export var pixels_per_metre: float = 320.0
## Where the glass sits: the model's mesh nodes.
@export var glass_name: StringName = &"glass"
@export var frame_name: StringName = &"frame"
## Off = just a pane of glass on the wall: no reflection is drawn and you cannot use it.
@export var works: bool = true

@onready var _viewport: SubViewport = $Reflection
@onready var _camera: Camera3D = $Reflection/Camera
var _glass: MeshInstance3D = null
var _glass_centre: Vector3 = Vector3.ZERO   # in the glass node's own space
var _glass_size: Vector2 = Vector2.ONE      # width, height in metres
var _world_environment: WorldEnvironment = null
var _environment: Environment = null
var _active: bool = false
## Debug/test: render every frame whatever the player does.
var always_on: bool = false


func _ready() -> void:
	process_priority = 1000   # after the player has placed its camera this frame
	_glass = find_child(String(glass_name), true, false) as MeshInstance3D
	var frame := find_child(String(frame_name), true, false) as MeshInstance3D
	if not works:
		set_process(false)
		if _glass != null:
			var pane := StandardMaterial3D.new()
			pane.albedo_color = Color(0.6, 0.68, 0.7)
			pane.roughness = 0.35
			_glass.material_override = pane
		return
	if _glass == null:
		push_warning("Mirror: no '%s' mesh in %s" % [glass_name, get_path()])
		set_process(false)
		return
	# The model's frame has a back plate in the very plane of the glass: bring the glass a little forward.
	_glass.global_position += global_basis.z.normalized() * 0.004
	_glass.layers = OWN_LAYER
	if frame != null:
		frame.layers = OWN_LAYER
	var box := _glass.get_aabb()
	_glass_centre = box.get_center()
	_glass_size = Vector2(box.size.x * _glass.global_basis.x.length(), box.size.y * _glass.global_basis.y.length())
	# The reflection texture keeps the pane's proportions.
	_viewport.size = Vector2i(maxi(16, roundi(_glass_size.x * pixels_per_metre)), maxi(16, roundi(_glass_size.y * pixels_per_metre)))
	_viewport.own_world_3d = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.gui_disable_input = true
	_viewport.positional_shadow_atlas_size = 1024
	_viewport.mesh_lod_threshold = 3.0
	_viewport.physics_object_picking = false
	_camera.projection = Camera3D.PROJECTION_FRUSTUM
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.cull_mask = 0xFFFFF & ~SKIPPED_LAYERS
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.current = true
	_world_environment = get_tree().current_scene.find_child("WorldEnvironment", true, false) as WorldEnvironment if get_tree().current_scene != null else null
	_make_environment()
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("reflection_tex", _viewport.get_texture())
	_glass.material_override = material


func can_interact(who: Node) -> bool:
	return works and not ("frozen" in who and who.frozen)


func interact(who: Node) -> void:
	super(who)
	CharacterCreator.open_overlay(get_tree().current_scene, true, self)


## The middle of the glass in the world, and the way it faces (out of the wall): where the creator's camera looks.
func get_glass_centre() -> Vector3:
	return _glass.global_transform * _glass_centre if _glass != null else global_position + Vector3.UP * 0.85


func get_glass_normal() -> Vector3:
	return global_basis.z.normalized()


func _process(_delta: float) -> void:
	var eye := get_viewport().get_camera_3d()
	var want := eye != null and _place_camera(eye)
	if want != _active:
		_active = want
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if want else SubViewport.UPDATE_DISABLED


## Puts the mirror camera where the eye is reflected and sets its frustum to the glass. False = nothing to see (too far,
## behind the mirror, looking away, behind a wall).
func _place_camera(eye: Camera3D) -> bool:
	var glass_xf := _glass.global_transform
	var centre := glass_xf * _glass_centre
	var normal := glass_xf.basis.z.normalized()
	var up := glass_xf.basis.y.normalized()
	var eye_pos := eye.global_position
	var depth := (eye_pos - centre).dot(normal)   # how far in front of the glass
	if not always_on:
		if depth < 0.03 or eye_pos.distance_to(centre) > view_range:
			return false
		if (-eye.global_basis.z).dot((centre - eye_pos).normalized()) < 0.2:
			return false
		if not _glass_in_sight(eye_pos, centre, normal, up):
			return false
	# The camera behind the glass (the eye reflected), looking along the glass normal: its right is the glass's left.
	var back := -normal
	var basis := Basis(up.cross(back).normalized(), up, back)
	_camera.global_transform = Transform3D(basis, eye_pos - 2.0 * depth * normal)
	var near := maxf(0.02, depth)
	var local := _camera.global_transform.affine_inverse() * centre   # the glass centre as the camera sees it: z = -depth
	_camera.set_frustum(_glass_size.y, Vector2(local.x, local.y), near, near + far_distance)
	_sync_environment()
	return true


## Is any of five points of the glass free of walls from the eye?
func _glass_in_sight(eye_pos: Vector3, centre: Vector3, normal: Vector3, up: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var right := up.cross(normal)
	var exclude: Array[RID] = []
	for player in get_tree().get_nodes_in_group("players"):
		if player is CollisionObject3D:
			exclude.append((player as CollisionObject3D).get_rid())
	for offset: Vector2 in [Vector2.ZERO, Vector2(-0.3, 0.3), Vector2(0.3, 0.3), Vector2(-0.3, -0.3), Vector2(0.3, -0.3)]:
		var target := centre + right * (offset.x * _glass_size.x) + up * (offset.y * _glass_size.y) + normal * 0.06
		var query := PhysicsRayQueryParameters3D.create(eye_pos, target, 0xFFFFFFFF, exclude)
		if space.intersect_ray(query).is_empty():
			return true
	return false


## The reflection is drawn with a copy of the world's environment: no ambient occlusion or glow (each viewport would pay for
## them again), global illumination only as the graphics setting has it (and with fewer cascades: it is only a small pane),
## and linear tone mapping (the main view tone maps the glass once more).
func _make_environment() -> void:
	if _world_environment == null or _world_environment.environment == null:
		return
	_environment = _world_environment.environment.duplicate() as Environment
	_environment.sdfgi_cascades = 2
	_environment.ssao_enabled = false
	_environment.ssil_enabled = false
	_environment.ssr_enabled = false
	_environment.glow_enabled = false
	_environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_environment.tonemap_exposure = 1.0
	_camera.environment = _environment


## The day/night cycle and the weather change these on the world's environment all the time.
func _sync_environment() -> void:
	if _environment == null:
		return
	var world := _world_environment.environment
	_environment.ambient_light_energy = world.ambient_light_energy
	_environment.ambient_light_color = world.ambient_light_color
	_environment.fog_light_color = world.fog_light_color
	_environment.fog_density = world.fog_density
	_environment.fog_sky_affect = world.fog_sky_affect
	_environment.fog_enabled = world.fog_enabled
	_environment.sdfgi_enabled = world.sdfgi_enabled   # (the graphics settings switch it)
	_environment.background_color = world.background_color
