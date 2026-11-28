class_name HumanModel
extends Node3D
## The visible body of a person on the NEW human rig (assets/models/human_male.glb for now): used by the player and by the
## Fighter dummies. Swap `model_scene` for your final stylised model later: all it needs is a Skeleton3D named
## "GeneralSkeleton" (the humanoid retarget in tools/set_bone_maps.gd makes that) and it is animated by the shared
## clips in assets/animations/human_animations.res.
##
## Animation: normally the model follows how it moves: `idle`, `walk` or `run` (sped up / slowed down so the feet do not slide).
## Anything else is an ACTION (a punch, a fall...): `play_action()` plays one clip, `action_finished` fires at its end,
## `end_action()` hands control back to the locomotion. If the parent is a CharacterBody3D its velocity is used to
## choose the clip, otherwise how far the model moved in the world.
##
## Ragdoll: `start_ragdoll()` turns the skeleton into physical bones (built the first time, from the bone rest pose) and the
## body flops; `stop_ragdoll()` goes back to animating.

## Fires when an action clip played with play_action() has finished playing.
signal action_finished(clip: StringName)

const LIBRARY := preload("res://assets/animations/human_animations.res")
const DEFAULT_MODEL := preload("res://assets/models/human_male.glb")
## Physics layer of the ragdoll bones (they only collide with the world, layer 1).
const RAGDOLL_LAYER := 16

@export var model_scene: PackedScene = DEFAULT_MODEL
## How tall the model should be (m). Only a check: export the model at this height (the physical bones are not scaled).
@export var model_height: float = 1.8
## The placeholder skin, used while the model has no material of its own.
@export var body_color: Color = Color(0.82, 0.68, 0.55)
## Speed (m/s) at which the `walk` clip's feet do not slide, and the same for `run`.
@export var walk_stride_speed: float = 1.3
@export var run_stride_speed: float = 4.0
## Above this speed (m/s) the model runs instead of walking.
@export var run_from_speed: float = 2.8
@export var blend_time: float = 0.18

## Per physical bone: [child bone (the capsule runs to it; "A|B|C" = the first of these that the skeleton has), radius, mass, swing span (deg), twist span (deg), length if there is no child].
const RAGDOLL := {
	"Hips": ["Spine", 0.15, 12.0, -1.0, 0.0, 0.0],
	"Spine": ["Chest|Neck|Head", 0.14, 5.0, 20.0, 15.0, 0.0],
	"Chest": ["Neck|Head", 0.16, 9.0, 25.0, 15.0, 0.0],
	"Head": ["", 0.1, 4.0, 40.0, 30.0, 0.2],
	"LeftUpperArm": ["LeftLowerArm", 0.05, 2.5, 80.0, 40.0, 0.0],
	"LeftLowerArm": ["LeftHand", 0.045, 1.5, 55.0, 20.0, 0.0],
	"LeftHand": ["", 0.04, 0.5, 40.0, 20.0, 0.1],
	"RightUpperArm": ["RightLowerArm", 0.05, 2.5, 80.0, 40.0, 0.0],
	"RightLowerArm": ["RightHand", 0.045, 1.5, 55.0, 20.0, 0.0],
	"RightHand": ["", 0.04, 0.5, 40.0, 20.0, 0.1],
	"LeftUpperLeg": ["LeftLowerLeg", 0.08, 7.0, 55.0, 20.0, 0.0],
	"LeftLowerLeg": ["LeftFoot", 0.06, 4.0, 55.0, 15.0, 0.0],
	"LeftFoot": ["LeftToes", 0.05, 1.2, 30.0, 10.0, 0.14],
	"RightUpperLeg": ["RightLowerLeg", 0.08, 7.0, 55.0, 20.0, 0.0],
	"RightLowerLeg": ["RightFoot", 0.06, 4.0, 55.0, 15.0, 0.0],
	"RightFoot": ["RightToes", 0.05, 1.2, 30.0, 10.0, 0.14],
}

var skeleton: Skeleton3D = null
var animations: AnimationPlayer = null

var _model: Node3D = null
var _mesh: MeshInstance3D = null
var _ragdoll: PhysicalBoneSimulator3D = null
var _bodies: Dictionary = {}
var _acting: bool = false
var _action_clip: StringName = &""
var _current: StringName = &""
var _last_position: Vector3 = Vector3.ZERO
var _speed: float = 0.0
var _air_time: float = 0.0
## While true the model crouches (`crouch_idle`; there is no crouch-walk clip yet, so it slides along when moving).
var crouching: bool = false
## False: the locomotion leaves the animation alone (a fighter lying on the floor).
var locomotion_enabled: bool = true


func _ready() -> void:
	_model = model_scene.instantiate() as Node3D
	add_child(_model)
	_model.rotation.y = PI   # the glb faces +Z, people here look along -Z
	skeleton = _model.find_child("GeneralSkeleton", true, false) as Skeleton3D
	_mesh = _model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	if _mesh.mesh.surface_get_material(0) == null and _mesh.material_override == null:
		var skin := StandardMaterial3D.new()
		skin.albedo_color = body_color
		skin.roughness = 0.8
		_mesh.material_override = skin
	var height := _mesh.get_aabb().size.y
	if absf(height - model_height) > 0.15:
		push_warning("HumanModel: the model is %.2f m tall, expected %.2f m" % [height, model_height])
	animations = AnimationPlayer.new()
	_model.add_child(animations)
	animations.root_node = animations.get_path_to(_model)
	animations.add_animation_library(&"", LIBRARY)
	animations.animation_finished.connect(_on_animation_finished)
	_last_position = global_position
	_play(&"idle")
	animations.seek(randf() * animations.current_animation_length)


func _process(delta: float) -> void:
	if delta <= 0.0 or not locomotion_enabled or _ragdoll_active():
		return
	var parent_body := get_parent() as CharacterBody3D
	var on_floor := true
	if parent_body != null:
		_speed = Vector2(parent_body.velocity.x, parent_body.velocity.z).length()
		on_floor = parent_body.is_on_floor()
	else:
		_speed = (global_position - _last_position).length() / delta
	_last_position = global_position
	if _acting:
		return
	_air_time = 0.0 if on_floor else _air_time + delta
	if crouching:
		if _current != &"crouch_idle":
			_play(&"crouch_idle")
		return
	if _air_time > 0.15:
		# (the clip is the air part of the jump, 0.65 s; it holds its last pose until landing)
		if _current != &"jump_air":
			_play(&"jump_air", 0.8)
		return
	var next := _current
	if _current == &"jump_air" or _current == &"crouch_idle":
		next = &"idle"
	if _current == &"idle" and _speed > 0.3:
		next = &"walk"
	elif _current != &"idle" and _speed < 0.15:
		next = &"idle"
	if next == &"walk" and _speed > run_from_speed:
		next = &"run"
	elif next == &"run" and _speed < run_from_speed - 0.4:
		next = &"walk"
	if next != _current:
		_play(next)
	if _current == &"walk":
		animations.speed_scale = clampf(_speed / walk_stride_speed, 0.5, 2.0)
	elif _current == &"run":
		animations.speed_scale = clampf(_speed / run_stride_speed, 0.6, 2.0)


func _play(clip: StringName, speed: float = 1.0) -> void:
	if not animations.has_animation(clip):
		return
	_current = clip
	animations.speed_scale = speed
	animations.play(clip, blend_time)


## Plays one clip (a punch, a fall...) over the locomotion until it ends or `end_action()` is called.
func play_action(clip: StringName, speed: float = 1.0, from: float = 0.0) -> void:
	_acting = true
	_action_clip = clip
	_current = clip
	animations.speed_scale = speed
	animations.play(clip, 0.1)
	if from > 0.0:
		animations.seek(from, true)


## Hands the animation back to the locomotion (idle / walk / run).
func end_action() -> void:
	_acting = false
	_action_clip = &""
	_current = &""


func is_acting() -> bool:
	return _acting


func _on_animation_finished(clip: StringName) -> void:
	if _acting and clip == _action_clip:
		action_finished.emit(clip)


## Where the eyes are, as a height above the feet (from the head bone and the top of the mesh).
func eye_height() -> float:
	var head := skeleton.find_bone("Head")
	var head_y := skeleton.get_bone_global_rest(head).origin.y
	var top := _mesh.get_aabb().end.y
	return head_y + (top - head_y) * 0.5


## The eye height (above the feet) while a clip is at its first frame, e.g. `crouch_idle` for the crouched camera.
func pose_eye_height(clip: StringName) -> float:
	var head := skeleton.find_bone("Head")
	var standing := skeleton.get_bone_global_rest(head).origin.y
	animations.play(clip, 0.0)
	animations.seek(0.0, true)
	skeleton.force_update_all_bone_transforms()
	var posed := skeleton.get_bone_global_pose(head).origin.y
	animations.stop()
	return eye_height() - standing + posed


## The model's hips on the ground and the direction head-from-hips (as a yaw), in world space: how a body lies on the floor.
func _ground_pose() -> Array:
	skeleton.force_update_all_bone_transforms()
	var hips := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Hips")).origin
	var head := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin
	var along := head - hips
	return [Vector3(hips.x, 0.0, hips.z), atan2(along.x, along.z)]


## The `knocked_down` clip ends lying somewhere behind where the body started, but `standing_up` begins at the origin.
## Before playing `standing_up`, move and turn `actor` (the node this model hangs under) so that the first frame of
## `standing_up` lies exactly where the body lies now.
func align_for_stand_up(actor: Node3D) -> void:
	var lying := _ground_pose()
	animations.play(&"standing_up", 0.0)
	animations.seek(0.0, true)
	var start := _ground_pose()
	var turn: float = lying[1] - start[1]
	var shift := Transform3D(Basis(), lying[0]) * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO) * Transform3D(Basis(), -start[0])
	actor.global_transform = shift * actor.global_transform


func play_stand_up(speed: float = 1.0) -> void:
	play_action(&"standing_up", speed)


# ------------------------------------------------------------------------------------------ ragdoll
func _ragdoll_active() -> bool:
	return _ragdoll != null and _ragdoll.is_simulating_physics()


## The body goes limp. `impulse` (world, kg m/s) is given to the whole body, for a hit.
func start_ragdoll(impulse: Vector3 = Vector3.ZERO) -> void:
	if _ragdoll == null:
		_build_ragdoll()
	animations.active = false
	_ragdoll.physical_bones_start_simulation()
	for body: PhysicalBone3D in _bodies.values():
		body.apply_central_impulse(impulse * body.mass / 40.0)


## Back to animating (the pose snaps to the animation).
func stop_ragdoll() -> void:
	if _ragdoll != null:
		_ragdoll.physical_bones_stop_simulation()
	animations.active = true
	_acting = false
	_current = &""


func _build_ragdoll() -> void:
	_ragdoll = PhysicalBoneSimulator3D.new()
	skeleton.add_child(_ragdoll)
	for bone_name: String in RAGDOLL:
		var spec: Array = RAGDOLL[bone_name]
		var index := skeleton.find_bone(bone_name)
		if index < 0:
			continue
		var rest := skeleton.get_bone_global_rest(index)
		# The capsule runs from this bone to its child (or a set length away from the parent).
		var direction := Vector3.UP
		var length: float = spec[5]
		var child := -1
		for candidate: String in String(spec[0]).split("|"):
			if child < 0 and candidate != "":
				child = skeleton.find_bone(candidate)
		if child >= 0:
			var along := skeleton.get_bone_global_rest(child).origin - rest.origin
			length = along.length()
			direction = along / maxf(length, 0.001)
		else:
			var parent := skeleton.get_bone_parent(index)
			direction = (rest.origin - skeleton.get_bone_global_rest(parent).origin).normalized()
		var local_direction := rest.basis.inverse() * direction
		var radius: float = spec[1]
		var body := PhysicalBone3D.new()
		body.bone_name = bone_name
		body.mass = spec[2]
		body.collision_layer = RAGDOLL_LAYER
		body.collision_mask = 1
		body.linear_damp = 0.4
		body.angular_damp = 2.0
		body.friction = 0.9
		# The body sits along the bone (its capsule's long axis = the bone direction); the joint is at the bone's start.
		body.body_offset = Transform3D(Basis(Quaternion(Vector3.UP, local_direction)), local_direction * length * 0.5)
		body.joint_offset = Transform3D(Basis(), Vector3(0.0, -length * 0.5, 0.0))
		if spec[3] < 0.0:
			body.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
		else:
			body.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
			body.set("joint_constraints/swing_span", spec[3])
			body.set("joint_constraints/twist_span", spec[4])
		_ragdoll.add_child(body)
		var shape := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = radius
		capsule.height = maxf(length + radius, radius * 2.0 + 0.02)
		shape.shape = capsule
		body.add_child(shape)
		_bodies[bone_name] = body
