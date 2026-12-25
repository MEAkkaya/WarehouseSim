class_name IntroCinematic
extends Node
## The opening of a new game, before the mirror: you stand at the counter of the pharmacy. Nora says "You can use these when you are
## having a bad dream", the camera drops from her face to her hand, and she holds out a box of PHANTOSS. You blink, slowly, and
## wake up in your own bed. Then the character creator opens at the mirror (see CharacterCreator.begin_new_game).
##
## The loading screen stays up until `active` is set (the pharmacy is staged, the eyelids closed), so nothing is seen being built.
## The clock stands still, the HUD and the tutorial wait, and the shop is held open so Nora is there (it is 08:00, the pharmacy opens
## at 09:00). Nothing here is saved: it only runs for a brand new game.

static var active: IntroCinematic = null

const PHARMACY_PATH := "Town/Buildings/TownCentre/Pharmacy"
const NORA_PATH := "Interior/Pharmacist"
const BOX_SCENE := "res://assets/models/props/phantoss_box.glb"
## Where things are in the pharmacy's own space (the counter is at z 1.1, Nora behind it at z 0.15, the door at z +4).
const EYE_SPOT := Vector3(3.5, 1.62, 2.3)         ## the first shot: Nora's face, over the counter
const BOX_REST := Vector3(2.8, 0.98, 0.5)         ## the box, behind the counter
const BOX_OFFER := Vector3(3.0, 1.3, 1.0)       ## held out over the counter
const CLOSE_SPOT := Vector3(3.0, 1.42, 1.46)      ## the second shot: the hand and the box
const LINE := "You can use these when you are having a bad dream."
const BAR := 0.095                                 ## the letterbox bars: this fraction of the screen each
const LID := 0.54                                  ## each eyelid covers this fraction of the screen when shut

var _player: Player
var _pharmacy: Node3D
var _nora: Talker
var _camera: Camera3D
var _box: Node3D
var _layer: CanvasLayer
var _lid_top: ColorRect
var _lid_bottom: ColorRect
var _bar_top: ColorRect
var _bar_bottom: ColorRect
var _subtitle: Label
var _schedule: ShopSchedule
var _rest_bones: Dictionary = {}
var _hud_was_visible: bool = true
var _look_at: Vector3 = Vector3.ZERO
var _reach: float = 0.0


## A new game: the pharmacy, then the bed, then the mirror. Called by the Player when the world starts after "New Game".
static func begin_new_game(player: Player) -> void:
	var world := player.get_tree().current_scene
	var pharmacy := world.get_node_or_null(PHARMACY_PATH) as Node3D
	var nora := pharmacy.get_node_or_null(NORA_PATH) as Talker if pharmacy != null else null
	if nora == null or world.find_child("HomeApartment", true, false) == null:
		CharacterCreator.begin_new_game(player)
		return
	var node := IntroCinematic.new()
	world.add_child(node)
	node._run(player, pharmacy, nora)


func _run(player: Player, pharmacy: Node3D, nora: Talker) -> void:
	_player = player
	_pharmacy = pharmacy
	_nora = nora
	var tree := get_tree()
	await tree.physics_frame
	await tree.physics_frame
	# (the warehouse warm-up at the start takes the camera and the player: wait until it is over)
	var site := tree.get_first_node_in_group("warehouse_site") as WarehouseSite
	while site != null and is_instance_valid(site) and not site.warm_up_done:
		await tree.process_frame
	_stage()
	for i in 14:   # (the pharmacy's inside gets its look from where the player stands: let it appear)
		await tree.process_frame
	active = self
	await _lids(1.0, 1.6)
	await _say(LINE, 3.6)
	await _hand_over()
	await _wait(2.0)
	await _lids(0.0, 1.1)
	_to_bed()
	await _wait(0.9)
	await _wake()
	await _finish()


# ------------------------------------------------------------------------------------------------ staging
func _stage() -> void:
	GameState.clock_running = false
	Tutorial.hold(&"intro", true)
	Navigation.set_arrow_hidden(&"intro", true)
	_player.frozen = true
	_hud_was_visible = _player.hud.visible
	_player.hud.visible = false
	_schedule = _pharmacy.get_node_or_null("Schedule") as ShopSchedule
	if _schedule != null:
		_schedule.hold_open(true)
	# you stand at the counter, facing Nora (the building's -z is the way in to the counter)
	var forward := -_pharmacy.global_basis.z
	_player.teleport_to(_pharmacy.to_global(Vector3(3.0, 0.02, 3.2)), atan2(-forward.x, -forward.z))
	_layer = CanvasLayer.new()
	_layer.layer = 60
	add_child(_layer)
	_bar_top = _rect(Color.BLACK)
	_bar_bottom = _rect(Color.BLACK)
	_subtitle = Label.new()
	_subtitle.set_anchors_preset(Control.PRESET_FULL_RECT)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_subtitle.offset_bottom = -70.0
	_subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle.add_theme_font_size_override("font_size", 30)
	_subtitle.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_subtitle.add_theme_constant_override("outline_size", 8)
	_subtitle.modulate.a = 0.0
	_layer.add_child(_subtitle)
	_lid_top = _rect(Color.BLACK)
	_lid_bottom = _rect(Color.BLACK)
	_set_lids(0.0)   # (the eyes are shut until the loading screen is gone)
	_set_bars(1.0)
	_camera = Camera3D.new()
	_camera.cull_mask = _player.camera.cull_mask
	_camera.fov = 58.0
	_nora.get_parent().get_parent().add_child(_camera)   # (anywhere in the world will do)
	_look_at = _nora.get_eye_point()
	_camera.global_position = _pharmacy.to_global(EYE_SPOT)
	_camera.look_at(_look_at)
	_camera.make_current()
	# her head follows the lens
	var head_target: Node3D = _nora._head_target
	if head_target != null:
		head_target.global_position = _camera.global_position
		_nora._blend_head(1.0, 0.8)
	# the box, in her hand (made now, shown when she lifts it)
	_box = (load(BOX_SCENE) as PackedScene).instantiate() as Node3D
	_box.top_level = true
	_box.visible = false
	add_child(_box)


func _rect(colour: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = colour
	rect.set_anchors_preset(Control.PRESET_TOP_WIDE)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(rect)
	return rect


## `open`: 1 = both eyes open, 0 = shut.
func _set_lids(open: float) -> void:
	var height := get_viewport().get_visible_rect().size.y
	var cover := (1.0 - open) * LID * height
	_lid_top.anchor_bottom = 0.0
	_lid_top.position = Vector2(0.0, 0.0)
	_lid_top.size = Vector2(get_viewport().get_visible_rect().size.x, cover)
	_lid_bottom.size = Vector2(get_viewport().get_visible_rect().size.x, cover)
	_lid_bottom.position = Vector2(0.0, height - cover)


## `amount`: 0 = no bars, 1 = full letterbox.
func _set_bars(amount: float) -> void:
	var size := get_viewport().get_visible_rect().size
	var bar := BAR * size.y * amount
	_bar_top.size = Vector2(size.x, bar)
	_bar_top.position = Vector2.ZERO
	_bar_bottom.size = Vector2(size.x, bar)
	_bar_bottom.position = Vector2(0.0, size.y - bar)


func _lids(to: float, seconds: float) -> void:
	var from := 1.0 - _lid_top.size.y / (LID * get_viewport().get_visible_rect().size.y)
	if seconds <= 0.0:
		_set_lids(to)
		return
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(_set_lids, from, to, seconds)
	await tween.finished


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Nora says a line: the words come one letter at a time with her voice, then stay for the rest of `hold`.
func _say(text: String, hold: float) -> void:
	_subtitle.text = text
	_subtitle.visible_characters = 0
	_subtitle.modulate.a = 1.0
	var voice := SpeechVoice.new()
	add_child(voice)
	voice.start(_nora.person_name)
	var shown := 0.0
	while _subtitle.visible_characters < text.length():
		await get_tree().process_frame
		shown += get_process_delta_time() * DialogueBox.LETTERS_PER_SECOND
		for i in range(_subtitle.visible_characters, mini(int(shown), text.length())):
			_subtitle.visible_characters = i + 1
			voice.letter(text, i)
	hold = maxf(1.2, hold - shown / DialogueBox.LETTERS_PER_SECOND)
	var tween := create_tween()
	tween.tween_interval(hold)
	tween.tween_property(_subtitle, "modulate:a", 0.0, 0.35)
	await tween.finished


# ------------------------------------------------------------------------------------------------ the hand-over
## The camera drops to her hand while she holds out the box.
func _hand_over() -> void:
	var model := _nora.get_node("Model") as HumanModel
	var skeleton := model.skeleton
	for bone in ["RightUpperArm", "RightLowerArm", "RightHand"]:
		var index := skeleton.find_bone(bone)
		if index >= 0:
			_rest_bones[bone] = skeleton.get_bone_pose_rotation(index)
	model.animations.pause()
	var hand_from := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("RightHand")).origin
	var box_from := hand_from + Vector3(0.0, 0.03, 0.0)
	var box_to := _pharmacy.to_global(BOX_OFFER)
	var cam_from := _camera.global_position
	var cam_to := _pharmacy.to_global(CLOSE_SPOT)
	var look_from := _look_at
	var look_to := box_to
	_box.visible = true
	Cues.play(self, &"intro_handover", -6.0)
	var move := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	move.tween_method(func(k: float) -> void:
		var box_pos := box_from.lerp(box_to, k) + Vector3(0.0, sin(k * PI) * 0.06, 0.0)
		_box.global_position = box_pos
		_box.look_at(_camera.global_position, Vector3.UP, true)
		_camera.global_position = cam_from.lerp(cam_to, k)
		_camera.look_at(look_from.lerp(look_to, k))
		_camera.fov = lerpf(58.0, 42.0, k)
		_reach_for(skeleton, box_pos)
		var head_target: Node3D = _nora._head_target
		if head_target != null:
			head_target.global_position = _camera.global_position, 0.0, 1.0, 2.0)
	await move.finished


## Her right arm to where the box is (the shoulder-to-elbow bone points a little below it, the forearm straight at it).
func _reach_for(skeleton: Skeleton3D, world_point: Vector3) -> void:
	var local := skeleton.global_transform.affine_inverse() * world_point
	var upper := skeleton.find_bone("RightUpperArm")
	if upper < 0:
		return
	var shoulder := skeleton.get_bone_global_pose(upper).origin
	var elbow_guess := shoulder + (local - shoulder).normalized() * 0.28 + Vector3(0.0, -0.1, 0.0)
	_aim(skeleton, "RightUpperArm", "RightLowerArm", elbow_guess)
	_aim(skeleton, "RightLowerArm", "RightHand", local)


func _aim(skeleton: Skeleton3D, bone: String, child: String, target: Vector3) -> void:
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


# ------------------------------------------------------------------------------------------------ the bed
## Out of the pharmacy, into your own bed: the same camera as when you lie down to sleep.
func _to_bed() -> void:
	# Nora's arm goes back to how it was, and she goes on with her day
	var model := _nora.get_node("Model") as HumanModel
	for bone: String in _rest_bones:
		model.skeleton.set_bone_pose_rotation(model.skeleton.find_bone(bone), _rest_bones[bone])
	model.animations.play(model.animations.current_animation if model.animations.current_animation != &"" else model.animations.assigned_animation)
	_nora._blend_head(0.0, 0.1)
	_box.visible = false
	_set_bars(0.0)
	var home := get_tree().current_scene.find_child("HomeApartment", true, false)
	var bed := home.find_child("Bed", true, false) as HomeBed
	var side := bed.global_position + bed.global_basis * Vector3(1.15, 0.02, -0.4)
	var to_bed := bed.global_position - side
	_player.teleport_to(side, atan2(-to_bed.x, -to_bed.z))
	_player.lie_down(bed.lying_place())
	_player.sleep_blend = 1.0
	_player.camera.make_current()
	_camera.queue_free()
	_camera = null


## Eyes open a crack, shut, open wider, shut, open: then you sit up and stand.
func _wake() -> void:
	await _lids(0.3, 0.7)
	await _wait(0.15)
	await _lids(0.0, 0.3)
	await _wait(0.35)
	await _lids(0.65, 0.6)
	await _wait(0.1)
	await _lids(0.05, 0.25)
	await _wait(0.25)
	await _lids(1.0, 0.9)
	await _wait(0.6)
	var up := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	up.tween_property(_player, "sleep_blend", 0.0, 1.8)
	await up.finished
	_player.rise()


func _finish() -> void:
	_player.frozen = false
	_player.hud.visible = _hud_was_visible
	if _schedule != null:
		_schedule.hold_open(false)
	GameState.clock_running = true
	active = null
	await CharacterCreator.begin_new_game(_player)
	Tutorial.hold(&"intro", false)
	Navigation.set_arrow_hidden(&"intro", false)
	queue_free()
