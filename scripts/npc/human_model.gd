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
## Upper-body layer: clips that only move the arms (the guard stance, the jabs) play on a SECOND AnimationPlayer on top of the
## locomotion, so the legs keep walking while the fists are up. `set_guard(true)` raises the guard (the `guard` clip, held),
## `play_upper_action()` plays a jab over it (`upper_finished` fires at its end and the guard comes back).
##
## Seated (on a vehicle): `begin_seated()`, then `apply_seated_pose()` every frame (RiderIK, no clips), `end_seated()`.
##
## Ragdoll: `start_ragdoll()` turns the skeleton into physical bones (built the first time, from the bone rest pose) and the
## body flops; `stop_ragdoll()` goes back to animating. `throw_ragdoll()` sends it flying from the pose it is in;
## `capture_ragdoll_pose()` + `get_up_from()` bring it back onto its feet: the bones glide from where they lie into a
## crouch and stand up (or, if the library has a `standing_up` clip, into that clip's first frame and play it).

## Fires when an action clip played with play_action() has finished playing.
signal action_finished(clip: StringName)
## Fires when an upper-body clip played with play_upper_action() has finished.
signal upper_finished(clip: StringName)
## Fires after the body model was swapped for the other body type (`apply_look` with another `CharacterLook.body`):
## whatever was attached to the old skeleton is gone and must be attached again.
signal model_replaced

const LIBRARY := preload("res://assets/animations/human_animations.res")
const DEFAULT_MODEL := preload("res://assets/models/human_male.glb")
## The slimmer body (CharacterLook.body = female): same skeleton, meshes and atlas, so every clip and texture fits it.
const FEMALE_MODEL := preload("res://assets/models/human_female.glb")
## Physics layer of the ragdoll bones (they only collide with the world, layer 1).
const RAGDOLL_LAYER := 16
## Names of the mesh objects of a model split into parts: head and torso, and the arms (see `first_person`).
const UPPER_BODY_MESH := "upperbody"
const ARMS_MESH := "arms"
## Visual layer 4: where the parts of the body that are hidden in first person live (seen by mirror cameras only).
const MIRROR_LAYER := 1 << 3
## Seconds the arms take to rise into the guard and to come down again, and the names of those two generated clips.
const UPPER_FADE := 0.14
const FADE_IN := &"fade/fade_in"
const FADE_OUT := &"fade/fade_out"

@export var model_scene: PackedScene = DEFAULT_MODEL
## How tall the model should be (m). Only a check: export the model at this height (the physical bones are not scaled).
@export var model_height: float = 1.8
## Who this is: the skin and clothes come from CharacterRegistry (remembered and saved: the same person always looks the
## same). Empty = an id made from the node's path in the scene, so people placed in a scene keep their look too.
@export var character_id: StringName = &""
## Speed (m/s) at which the `walk` clip's feet do not slide, and the same for `run`.
@export var walk_stride_speed: float = 1.2
@export var run_stride_speed: float = 1.1
## The most the `run` clip is sped up (1.0 = its own speed). Above run_stride_speed x this the feet slide: the run clip is a long cycle,
## so a high sprint speed would play it frantically fast.
@export var run_max_playback: float = 2.0
## Speed (m/s) at which the `crouch_walk` clip's feet do not slide.
@export var crouch_stride_speed: float = 0.85
## Above this speed (m/s) the model runs instead of walking.
@export var run_from_speed: float = 2.4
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
## The skin and clothes worn now (see `apply_look`). Set it before the model enters the tree to skip the registry.
var look: CharacterLook = null
## The scene the current model was made from (to tell whether a new look needs the other body model).
var _scene_in_use: PackedScene = null

var _model: Node3D = null
var _upper: AnimationPlayer = null
var _guarding: bool = false
var _upper_clip: StringName = &""
enum UpperState { NONE, FADE_IN, GUARD, ACTION, FADE_OUT }
var _upper_state: UpperState = UpperState.NONE
var _fades: AnimationLibrary = null   # (this model's own generated fade clips)
var _upper_bones: Dictionary = {}   # the bones the upper-body clips have moved
var _meshes: Array[MeshInstance3D] = []
var _upper_body: MeshInstance3D = null   # the head + torso mesh, if the model is split into parts
var _arm_mesh: MeshInstance3D = null     # the arms mesh, likewise
var _hat: BoneAttachment3D = null         # what is worn on the head (HeadAccessories)
var _hat_id: StringName = &""
var _ignored: Array[RID] = []             # bodies the ragdoll passes through (the vehicle it was thrown off)
## Getting up from a ragdoll: the bone poses glide from `_up_from` to `_up_to` over `_up_length` seconds.
var _up_from: Array[Transform3D] = []
var _up_to: Array[Transform3D] = []
var _up_time: float = 0.0
var _up_length: float = 0.0
var _up_clip: StringName = &""
var _ragdoll: PhysicalBoneSimulator3D = null
var _bodies: Dictionary = {}
var _acting: bool = false
var _action_clip: StringName = &""
var _current: StringName = &""
var _last_position: Vector3 = Vector3.ZERO
var _speed: float = 0.0
var _air_time: float = 0.0
enum CrouchPhase { NONE, DOWN, HELD, UP }
var _crouch_phase: CrouchPhase = CrouchPhase.NONE
## While true the model crouches (crouch_down, then crouch_idle / crouch_walk; crouch_up when it goes false).
var crouching: bool = false
## False: the locomotion leaves the animation alone (a fighter lying on the floor).
var locomotion_enabled: bool = true
## Set by an owner that knows how fast its own LEGS are going (the player: from the keys, so a conveyor belt or a fan
## does not make it walk). Below 0 = take it from how fast the body moves.
var stride_speed: float = -1.0
## Floating in water: not on a floor, but not jumping either (until there is a swim clip, it idles or walks).
var floating: bool = false
## True: count as standing on the ground whatever the body says. For an owner that sets its position itself (it never calls
## move_and_slide, so `is_on_floor()` is never true and the model would hang in its jump pose).
var always_grounded: bool = false


func _ready() -> void:
	if character_id == &"":
		character_id = StringName("node:" + str(get_path()))
	if look == null:
		look = CharacterRegistry.look_for(character_id)
	_build_model()
	var low := INF
	var high := -INF
	for piece in _meshes:
		low = minf(low, piece.get_aabb().position.y)
		high = maxf(high, piece.get_aabb().end.y)
	var height := high - low
	if absf(height - model_height) > 0.15:
		push_warning("HumanModel: the model is %.2f m tall, expected %.2f m" % [height, model_height])
	_last_position = global_position
	_play(&"idle")
	animations.seek(randf() * animations.current_animation_length)


## Which scene this person wears: the female body for a look that has it, unless `model_scene` was changed from the default
## (a model set on purpose always wins).
func _scene_for(for_look: CharacterLook) -> PackedScene:
	if model_scene == DEFAULT_MODEL and for_look != null and for_look.body == &"female":
		return FEMALE_MODEL
	return model_scene


## Builds the body: the model, its meshes, the dressed material, and the two animation players. Also used to swap the
## body type later (see `apply_look`).
func _build_model() -> void:
	_scene_in_use = _scene_for(look)
	_model = _scene_in_use.instantiate() as Node3D
	add_child(_model)
	_model.rotation.y = PI   # the glb faces +Z, people here look along -Z
	skeleton = _model.find_child("GeneralSkeleton", true, false) as Skeleton3D
	_meshes.clear()
	_upper_body = null
	_arm_mesh = null
	_hat = null
	_hat_id = &""
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var piece := node as MeshInstance3D
		_meshes.append(piece)
		if piece.name == UPPER_BODY_MESH:
			_upper_body = piece
		elif piece.name == ARMS_MESH:
			_arm_mesh = piece
	_dress(false)
	_update_view_meshes()
	animations = AnimationPlayer.new()
	_model.add_child(animations)
	animations.root_node = animations.get_path_to(_model)
	animations.add_animation_library(&"", LIBRARY)
	animations.animation_finished.connect(_on_animation_finished)
	# (added after `animations`, so where both move the same bone, the upper-body layer wins)
	_upper = AnimationPlayer.new()
	_model.add_child(_upper)
	_upper.root_node = _upper.get_path_to(_model)
	_upper.add_animation_library(&"", LIBRARY)
	_fades = AnimationLibrary.new()
	_upper.add_animation_library(&"fade", _fades)
	_upper.animation_finished.connect(_on_upper_finished)


## Throws the body away and builds it again for the other body type. Whatever the owner attached to the old skeleton is gone
## (`model_replaced` tells it to attach again); the pose starts over (idle).
func _swap_model(unique: bool) -> void:
	if _ragdoll_active():
		_dress(unique)   # (never in the middle of a fall: the old body wears the new clothes, the swap waits for the next change)
		return
	_model.queue_free()
	remove_child(_model)
	_ragdoll = null
	_bodies.clear()
	_upper_bones.clear()
	_acting = false
	_current = &""
	_upper_state = UpperState.NONE
	_guarding = false
	_build_model()
	_dress(unique)
	_play(&"idle")
	model_replaced.emit()


func _process(delta: float) -> void:
	if _up_length > 0.0:
		_update_get_up(delta)
		return
	if delta <= 0.0 or not locomotion_enabled or _ragdoll_active():
		return
	var parent_body := get_parent() as CharacterBody3D
	var on_floor := true
	if parent_body != null:
		_speed = stride_speed if stride_speed >= 0.0 else Vector2(parent_body.velocity.x, parent_body.velocity.z).length()
		on_floor = parent_body.is_on_floor() or floating or always_grounded
	else:
		_speed = (global_position - _last_position).length() / delta
	_last_position = global_position
	if _acting:
		return
	_air_time = 0.0 if on_floor else _air_time + delta
	if _update_crouch():
		return
	if _air_time > 0.15:
		# (the clip is the air part of the jump, 0.65 s; it holds its last pose until landing)
		if _current != &"jump_air":
			_play(&"jump_air", 0.8)
		return
	var next := _current
	if next == &"" or next == &"jump_air" or next == &"crouch_idle" or next == &"crouch_walk":
		next = &"idle"
	if next == &"idle" and _speed > 0.3:
		next = &"walk"
	elif next != &"idle" and _speed < 0.15:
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
		animations.speed_scale = clampf(_speed / run_stride_speed, 0.6, run_max_playback)


## The crouch: `crouch_down` once, then held as `crouch_idle` (standing still) or `crouch_walk` (moving, sped up / slowed down to
## the speed), then `crouch_up` once when `crouching` goes false. Returns true while the crouch is in charge of the animation.
func _update_crouch() -> bool:
	if crouching and (_crouch_phase == CrouchPhase.NONE or _crouch_phase == CrouchPhase.UP):
		_crouch_phase = CrouchPhase.DOWN if animations.has_animation(&"crouch_down") else CrouchPhase.HELD
		if _crouch_phase == CrouchPhase.DOWN:
			_play(&"crouch_down")
	elif not crouching and (_crouch_phase == CrouchPhase.DOWN or _crouch_phase == CrouchPhase.HELD):
		_crouch_phase = CrouchPhase.UP if animations.has_animation(&"crouch_up") else CrouchPhase.NONE
		if _crouch_phase == CrouchPhase.UP:
			_play(&"crouch_up")
		else:
			_current = &""
	match _crouch_phase:
		CrouchPhase.DOWN, CrouchPhase.UP:
			return true   # (animation_finished moves on to the next phase)
		CrouchPhase.HELD:
			var want := &"crouch_walk" if _speed > (0.15 if _current == &"crouch_walk" else 0.3) else &"crouch_idle"
			if want != _current:
				_play(want)
			if _current == &"crouch_walk":
				animations.speed_scale = clampf(_speed / crouch_stride_speed, 0.5, 2.6)
			return true
	return false


func _play(clip: StringName, speed: float = 1.0) -> void:
	if not animations.has_animation(clip):
		return
	_current = clip
	animations.speed_scale = speed
	animations.play(clip, blend_time)


## Plays one clip (a punch, a fall...) over the locomotion until it ends or `end_action()` is called.
func play_action(clip: StringName, speed: float = 1.0, from: float = 0.0) -> void:
	if not animations.has_animation(clip):
		# (the clip is not made yet: do not freeze in action mode, just report it as finished after a moment)
		push_warning("HumanModel: no '%s' animation in the library yet" % clip)
		get_tree().create_timer(0.4 / maxf(speed, 0.1)).timeout.connect(func() -> void: action_finished.emit(clip))
		return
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
	if _crouch_phase == CrouchPhase.DOWN and clip == &"crouch_down":
		_crouch_phase = CrouchPhase.HELD
		_current = &""
	elif _crouch_phase == CrouchPhase.UP and clip == &"crouch_up":
		_crouch_phase = CrouchPhase.NONE
		_current = &""
	if _acting and clip == _action_clip:
		action_finished.emit(clip)


## Where the eyes are, as a height above the feet (from the head bone and the top of the mesh).
func eye_height() -> float:
	var head := skeleton.find_bone("Head")
	var head_y := skeleton.get_bone_global_rest(head).origin.y
	var top := -INF
	for piece in _meshes:
		top = maxf(top, piece.get_aabb().end.y)
	return head_y + (top - head_y) * 0.5


## First-person view of this body (the player). The model is split into the meshes "upperbody" (head + torso), "arms"
## and "lowerbody". Seen through its own eyes the upper body is never drawn (the camera never sits inside the head), and
## the arms are not drawn either while something is held (`holding_item`). What is not drawn still casts its shadow.
## "Not drawn" means: only on visual layer 4 (`MIRROR_LAYER`), which the player's own camera leaves out (Player sets its
## cull mask) but a mirror camera includes, so you see your whole body in a mirror. A model with a single mesh is not affected.
var first_person: bool = false:
	set(value):
		first_person = value
		_update_view_meshes()

## Something is held up in front of the camera: the box, a hotbar item, the fishing rod.
var holding_item: bool = false:
	set(value):
		if holding_item != value:
			holding_item = value
			_update_view_meshes()


func _update_view_meshes() -> void:
	_draw_or_shadow_only(_upper_body, first_person)
	_draw_or_shadow_only(_arm_mesh, first_person and holding_item)
	if _hat != null:
		for piece in _hat.find_children("*", "MeshInstance3D", true, false):
			_draw_or_shadow_only(piece as MeshInstance3D, first_person)


func _draw_or_shadow_only(piece: MeshInstance3D, shadow_only: bool) -> void:
	if piece != null:
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		# Hidden for the owner's camera = layer 4 only (it still casts its shadow); shown = layers 1 and 4.
		piece.layers = MIRROR_LAYER if shadow_only else (1 | MIRROR_LAYER)


## Dresses the body in this look (every mesh of the model shares one material: the layers of the shared UV atlas).
## `unique` = a material of its own that the caller changes later with `CharacterMaterials.apply` (a creator's preview).
## A look with the other body type swaps the model (see `_swap_model`).
func apply_look(new_look: CharacterLook, unique: bool = false) -> void:
	look = new_look
	if _model != null and _scene_for(look) != _scene_in_use:
		_swap_model(unique)
	else:
		_dress(unique)


func _dress(unique: bool) -> void:
	var material := CharacterMaterials.make_unique(look) if unique else CharacterMaterials.get_material(look)
	for piece in _meshes:
		piece.material_override = material
	_wear_hat()


## Puts on (or takes off) what the look wears on its head.
func _wear_hat() -> void:
	if skeleton == null or look.accessory == _hat_id:
		return
	if _hat != null:
		_hat.queue_free()
		_hat = null
	_hat_id = look.accessory
	_hat = HeadAccessories.attach(skeleton, _hat_id, look.body)
	_update_view_meshes()


## The model of what is worn on the head (to tip it over the eyes), or null.
func hat_piece() -> Node3D:
	return _hat.get_child(0) as Node3D if _hat != null and _hat.get_child_count() > 0 else null


## The material the body wears now.
func get_look_material() -> ShaderMaterial:
	return _meshes[0].material_override as ShaderMaterial if not _meshes.is_empty() else null


## The eye height (above the feet) while a clip is at its first frame, e.g. `crouch_idle` for the crouched camera.
func pose_eye_height(clip: StringName) -> float:
	if not animations.has_animation(clip):
		return eye_height() * 0.6   # (no such clip yet: a rough guess)
	var head := skeleton.find_bone("Head")
	var standing := skeleton.get_bone_global_rest(head).origin.y
	animations.play(clip, 0.0)
	animations.seek(0.0, true)
	skeleton.force_update_all_bone_transforms()
	var posed := skeleton.get_bone_global_pose(head).origin.y
	animations.stop()
	skeleton.reset_bone_poses()   # (a stopped clip leaves its pose behind)
	_current = &""                # (so the locomotion starts the right clip again)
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
	if not animations.has_animation(&"standing_up"):
		return
	var lying := _ground_pose()
	animations.play(&"standing_up", 0.0)
	animations.seek(0.0, true)
	var start := _ground_pose()
	var turn: float = lying[1] - start[1]
	var shift := Transform3D(Basis(), lying[0]) * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO) * Transform3D(Basis(), -start[0])
	actor.global_transform = shift * actor.global_transform


func play_stand_up(speed: float = 1.0) -> void:
	play_action(&"standing_up", speed)


# ------------------------------------------------------------------------------------------ upper-body layer
## Raises (true) or lowers (false) the guard. The arms fade up / down; a jab on its way finishes first.
func set_guard(on: bool) -> void:
	if on == _guarding:
		return
	_guarding = on
	match _upper_state:
		UpperState.NONE, UpperState.FADE_OUT:
			if on:
				_fade_upper_in()
		UpperState.FADE_IN, UpperState.GUARD:
			if not on:
				_fade_upper_out()


func is_guarding() -> bool:
	return _guarding


## Plays an arm clip (a jab) over the locomotion and the guard; `upper_finished` fires when it ends.
func play_upper_action(clip: StringName, speed: float = 1.0) -> void:
	if not _upper.has_animation(clip):
		# (the clip is not made yet: report it as finished after a moment, so the combat does not hang)
		push_warning("HumanModel: no '%s' animation in the library yet" % clip)
		get_tree().create_timer(0.4 / maxf(speed, 0.1)).timeout.connect(func() -> void: upper_finished.emit(clip))
		return
	_upper_state = UpperState.ACTION
	_play_upper_clip(clip, speed, 0.08)


func _play_upper_clip(clip: StringName, speed: float, blend: float) -> void:
	if not _upper.has_animation(clip):
		return
	_upper_clip = clip
	_upper.speed_scale = speed
	var animation := _upper.get_animation(clip)
	for t in animation.get_track_count():
		_upper_bones[str(animation.track_get_path(t)).get_slice(":", 1)] = true
	_upper.play(clip, blend)


## The arms move from the locomotion's pose to the first pose of the `guard` clip (a short generated clip).
func _fade_upper_in() -> void:
	var guard := _upper.get_animation(&"guard") if _upper.has_animation(&"guard") else null
	if guard == null:
		return
	var from := {}
	var to := {}
	for t in guard.get_track_count():
		if guard.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var bone_name := str(guard.track_get_path(t)).get_slice(":", 1)
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		_upper_bones[bone_name] = true
		from[bone_name] = skeleton.get_bone_pose_rotation(bone)
		to[bone_name] = guard.rotation_track_interpolate(t, 0.0)
	_upper_state = UpperState.FADE_IN
	_play_fade(FADE_IN, from, to)


## The arms move from where they are to where the locomotion wants them (found by letting it write its pose for an instant).
func _fade_upper_out() -> void:
	var from := {}
	for bone_name: String in _upper_bones:
		var bone := skeleton.find_bone(bone_name)
		if bone >= 0:
			from[bone_name] = skeleton.get_bone_pose_rotation(bone)
	_upper.stop()
	for bone_name: String in from:
		skeleton.reset_bone_pose(skeleton.find_bone(bone_name))
	animations.advance(0.0)
	var to := {}
	for bone_name: String in from:
		to[bone_name] = skeleton.get_bone_pose_rotation(skeleton.find_bone(bone_name))
	_upper_state = UpperState.FADE_OUT
	_play_fade(FADE_OUT, from, to)


## Plays a generated clip that turns the bones from the poses `from` to `to` (bone name -> Quaternion).
func _play_fade(clip_name: StringName, from: Dictionary, to: Dictionary) -> void:
	var clip := Animation.new()
	clip.length = UPPER_FADE
	for bone_name: String in to:
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track, NodePath("%GeneralSkeleton:" + bone_name))
		clip.rotation_track_insert_key(track, 0.0, from[bone_name])
		clip.rotation_track_insert_key(track, UPPER_FADE, to[bone_name])
	var short_name := String(clip_name).get_slice("/", 1)
	if _fades.has_animation(short_name):
		_fades.remove_animation(short_name)
	_fades.add_animation(short_name, clip)
	_upper_clip = clip_name
	_upper.speed_scale = 1.0
	_upper.play(clip_name)


func _stop_upper() -> void:
	_upper_state = UpperState.NONE
	_upper_clip = &""
	_upper.stop()
	# (a stopped AnimationPlayer leaves the bones as they were: put the arm bones back to rest, the locomotion
	# clips write their own pose over it again on the next frame)
	for bone_name: String in _upper_bones:
		var bone := skeleton.find_bone(bone_name)
		if bone >= 0:
			skeleton.reset_bone_pose(bone)


func _on_upper_finished(clip: StringName) -> void:
	match _upper_state:
		UpperState.FADE_IN:
			if clip == FADE_IN:
				_upper_state = UpperState.GUARD
				_play_upper_clip(&"guard", 1.0, 0.0)
		UpperState.ACTION:
			if clip == _upper_clip:
				upper_finished.emit(clip)
				if _guarding:
					_upper_state = UpperState.GUARD
					_play_upper_clip(&"guard", 1.0, 0.1)
				else:
					_fade_upper_out()
		UpperState.FADE_OUT:
			if clip == FADE_OUT:
				_stop_upper()


# ------------------------------------------------------------------------------------------ seated
## Stops the clips: from now on apply_seated_pose() decides where every bone goes.
func begin_seated() -> void:
	_guarding = false
	_stop_upper()
	locomotion_enabled = false
	crouching = false
	_crouch_phase = CrouchPhase.NONE
	_acting = false
	animations.stop()
	animations.active = false
	skeleton.reset_bone_poses()


## Puts this body on a vehicle: `place` is the vehicle's visual node, the pose is given in its space.
func seat_on(place: Transform3D, pose: RiderPose) -> void:
	global_transform = place * Transform3D(Basis(Vector3.UP, pose.facing if pose != null else 0.0), Vector3.ZERO)
	if pose != null:
		apply_seated_pose(pose)


## The pose is given in the vehicle's space (this node sits on the vehicle, turned by pose.facing: see seat_on).
func apply_seated_pose(pose: RiderPose) -> void:
	var vehicle_space := global_transform * Transform3D(Basis(Vector3.UP, -pose.facing), Vector3.ZERO)
	RiderIK.apply(skeleton, skeleton.global_transform.affine_inverse() * vehicle_space, pose)


## Lying on the back: the bones of the idle stance with both hands on the belly. No clip plays from here on, so whoever calls
## this turns the model face-up itself (see LYING_ON_BACK); `end_seated()` puts it back on its feet.
func pose_on_back() -> void:
	begin_seated()
	animations.active = true
	animations.play(&"idle")
	animations.seek(0.0, true)
	animations.stop(true)
	animations.active = false
	skeleton.force_update_all_bone_transforms()
	# both forearms across the belly: the upper arm aims at the elbow, the forearm at the hand
	for side: String in ["Left", "Right"]:
		var s := 1.0 if side == "Left" else -1.0
		aim_bone(side + "UpperArm", side + "LowerArm", Vector3(0.21 * s, 1.25, 0.03))
		aim_bone(side + "LowerArm", side + "Hand", Vector3(0.04 * s, 1.12, 0.14))


## Turns `bone` so that the line to its `child` bone points at `target` (in skeleton space).
func aim_bone(bone: String, child: String, target: Vector3) -> void:
	var b := skeleton.find_bone(bone)
	var c := skeleton.find_bone(child)
	if b < 0 or c < 0:
		return
	var here := skeleton.get_bone_global_pose(b)
	var along := (skeleton.get_bone_global_pose(c).origin - here.origin).normalized()
	var want := (target - here.origin).normalized()
	var turned := Basis(Quaternion(along, want)) * here.basis
	var parent_basis := skeleton.get_bone_global_pose(skeleton.get_bone_parent(b)).basis
	skeleton.set_bone_pose_rotation(b, (parent_basis.inverse() * turned).get_rotation_quaternion())
	skeleton.force_update_all_bone_transforms()


func end_seated() -> void:
	skeleton.reset_bone_poses()
	animations.active = true
	locomotion_enabled = true
	_current = &""
	_play(&"idle")


# ------------------------------------------------------------------------------------------ thrown
## Builds the physical bones ahead of time (so a throw can start in the very frame of the crash).
func prepare_ragdoll() -> void:
	if _ragdoll == null:
		_build_ragdoll()


## The body goes limp in the pose it is in and flies off: `launch` (m/s) for all of it, `spin` (rad/s, world axis) around
## the hips. It collides with `mask` and passes through the bodies in `ignore`.
func throw_ragdoll(launch: Vector3, spin: Vector3, ignore: Array[RID], mask: int) -> void:
	prepare_ragdoll()
	_up_length = 0.0
	locomotion_enabled = false
	animations.active = false
	_upper.active = false
	skeleton.force_update_all_bone_transforms()
	_ignored = ignore
	for body: PhysicalBone3D in _bodies.values():
		body.collision_mask = mask
		for other in ignore:
			PhysicsServer3D.body_add_collision_exception(body.get_rid(), other)
	_ragdoll.physical_bones_start_simulation()
	var centre := (_bodies["Hips"] as PhysicalBone3D).global_position
	for body: PhysicalBone3D in _bodies.values():
		body.linear_velocity = launch + spin.cross(body.global_position - centre)
		body.angular_velocity = spin


## Where the ragdoll's pelvis is (world), and how fast it moves.
func get_ragdoll_position() -> Vector3:
	return (_bodies["Hips"] as PhysicalBone3D).global_position


func get_ragdoll_velocity() -> Vector3:
	return (_bodies["Hips"] as PhysicalBone3D).linear_velocity


## Every bone's place in the world as the ragdoll lies now. (Read from the physical bones: outside the skeleton's own
## update it does not report the simulated pose.)
func capture_ragdoll_pose() -> Array[Transform3D]:
	var pose: Array[Transform3D] = []
	for bone in skeleton.get_bone_count():
		var body := _bodies.get(skeleton.get_bone_name(bone)) as PhysicalBone3D
		var parent := skeleton.get_bone_parent(bone)
		if body != null:
			pose.append(body.global_transform * body.body_offset.affine_inverse())
		elif parent >= 0:
			pose.append(pose[parent] * skeleton.get_bone_pose(bone))   # (parents come before children)
		else:
			pose.append(skeleton.global_transform * skeleton.get_bone_pose(bone))
	return pose


## Call after stop_ragdoll(), with the model already standing where the person should end up. With a `standing_up` clip
## `actor` (the node this model hangs under) is moved and turned so that the clip starts where the body lies.
## Returns how many seconds it takes until the person is on their feet.
func get_up_from(lying: Array[Transform3D], actor: Node3D, blend: float) -> float:
	_up_clip = &"standing_up" if animations.has_animation(&"standing_up") else &"crouch_idle"
	locomotion_enabled = false
	_crouch_phase = CrouchPhase.NONE
	crouching = false
	_acting = false
	animations.active = true
	skeleton.reset_bone_poses()
	animations.play(_up_clip, 0.0)
	animations.seek(0.0, true)
	skeleton.force_update_all_bone_transforms()
	_up_to.clear()
	for bone in skeleton.get_bone_count():
		_up_to.append(skeleton.get_bone_pose(bone))
	if _up_clip == &"standing_up":
		var hips := lying[skeleton.find_bone("Hips")].origin
		var along := lying[skeleton.find_bone("Head")].origin - hips
		var start := _ground_pose()
		var turn: float = atan2(along.x, along.z) - start[1]
		var shift := Transform3D(Basis(), Vector3(hips.x, actor.global_position.y, hips.z)) * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO) \
				* Transform3D(Basis(), -Vector3(start[0].x, actor.global_position.y, start[0].z))
		actor.global_transform = shift * actor.global_transform
	animations.stop()
	animations.active = false
	_up_from.clear()
	for bone in skeleton.get_bone_count():
		var parent := skeleton.get_bone_parent(bone)
		var above := lying[parent] if parent >= 0 else skeleton.global_transform
		_up_from.append(above.affine_inverse() * lying[bone])
	_up_time = 0.0
	_up_length = maxf(blend, 0.05)
	_apply_get_up(0.0)
	var after := &"standing_up" if _up_clip == &"standing_up" else &"crouch_up"
	return _up_length + (animations.get_animation(after).length if animations.has_animation(after) else 0.2)


func _update_get_up(delta: float) -> void:
	_up_time += delta
	_apply_get_up(smoothstep(0.0, 1.0, _up_time / _up_length))
	if _up_time < _up_length:
		return
	_up_length = 0.0
	animations.active = true
	locomotion_enabled = true
	if _up_clip == &"standing_up":
		play_stand_up()
		action_finished.connect(func(_clip: StringName) -> void: end_action(), CONNECT_ONE_SHOT)
	else:
		# (crouched now: the locomotion plays crouch_up and then stands)
		_current = &""
		animations.play(&"crouch_idle", 0.0)
		_crouch_phase = CrouchPhase.HELD


func _apply_get_up(k: float) -> void:
	for bone in skeleton.get_bone_count():
		var from := _up_from[bone]
		var to := _up_to[bone]
		skeleton.set_bone_pose_position(bone, from.origin.lerp(to.origin, k))
		skeleton.set_bone_pose_rotation(bone, from.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), k))


# ------------------------------------------------------------------------------------------ ragdoll
func _ragdoll_active() -> bool:
	return _ragdoll != null and _ragdoll.is_simulating_physics()


## True while the body is a ragdoll.
func is_limp() -> bool:
	return _ragdoll_active()


## The body goes limp. `impulse` (world, kg m/s) is given to the whole body, for a hit.
func start_ragdoll(impulse: Vector3 = Vector3.ZERO, ignore: Array[RID] = []) -> void:
	if _ragdoll == null:
		_build_ragdoll()
	if _up_length > 0.0:   # (floored again while still getting up)
		_up_length = 0.0
		locomotion_enabled = true
	animations.active = false
	_upper.active = false
	_ignored = ignore   # (a car that hit them: the body flies over it instead of being carried inside it)
	for body: PhysicalBone3D in _bodies.values():
		for other in ignore:
			PhysicsServer3D.body_add_collision_exception(body.get_rid(), other)
	_ragdoll.physical_bones_start_simulation()
	for body: PhysicalBone3D in _bodies.values():
		body.apply_central_impulse(impulse * body.mass / 40.0)


## Adds `velocity` (m/s) to every bone of the ragdoll that is lying / flying now.
func add_ragdoll_velocity(velocity: Vector3) -> void:
	for body: PhysicalBone3D in _bodies.values():
		body.linear_velocity += velocity


## Back to animating (the pose snaps to the animation).
func stop_ragdoll() -> void:
	if _ragdoll != null:
		_ragdoll.physical_bones_stop_simulation()
		for body: PhysicalBone3D in _bodies.values():
			body.collision_mask = 1
			for other in _ignored:
				PhysicsServer3D.body_remove_collision_exception(body.get_rid(), other)
	_ignored = []
	animations.active = true
	_upper.active = true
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
