class_name Farmer
extends Talker
## Emir, the old farmer: he sits in his folding chair on the lake's barn side, straw hat on and a stalk of wheat between his
## teeth, watching a float that never goes under (WaitingRod). He is a Talker (scene `scenes/npc/talker.tscn` with this script)
## placed in `scenes/props/farmer_camp.tscn`, at the chair's origin and facing the water (-z).
##
## SITTING: the bones are posed (RiderPose, no clip), he breathes and now and then looks along the shore. Talk to him and only
## his head turns. A punch gets him to his feet at once (the blow still lands: he fights like anybody).
## STANDING: beside the chair. A while after the player has left him alone he sits down again.
## His looks (drawn from the reference picture) are `tools/make_farmer_textures.py`: the textures named `npc_farmer*`.

## Where he stands when he is up, from the chair.
@export var stand_spot: Vector3 = Vector3(-0.75, 0.0, -0.1)
@export var seat_height: float = 0.42
## Seconds on his feet and left alone before he sits down again.
@export var sit_after: float = 20.0

## Closer than this (m) he breathes and looks about (so nothing runs for him when you are far away).
const NEAR := 32.0
const SIT_SECONDS := 1.1

enum State { SITTING, STANDING, MOVING }

var state: State = State.SITTING
var _pose := RiderPose.new()
var _clock: float = 0.0
var _up_for: float = 0.0
var _chair := Transform3D.IDENTITY
var _stalk: BoneAttachment3D = null
var _move_tween: Tween = null


## The fighting side: a blow gets him out of the chair first (see `jump_up`).
class SitterCombatant extends Combatant:
	var farmer: Node = null

	func take_hit(from: Vector3, damage: float, knockdown: bool = false, stance_damage: float = 0.0, push: float = 0.0) -> void:
		if farmer != null and farmer.has_method("jump_up"):
			farmer.call("jump_up")
		super(from, damage, knockdown, stance_damage, push)


func _make_combatant() -> Combatant:
	var fighter := SitterCombatant.new()
	fighter.farmer = self
	return fighter


## (Before the model's own _ready, which dresses it: this person's look is made here, always the same.)
func _enter_tree() -> void:
	super()
	var id := StringName("npc:" + person_name)
	var look := CharacterLook.new()
	look.body = &"male"
	look.accessory = &"straw"
	look.textures = {&"skin": "weathered", &"face": "npc_farmer", &"hair": "npc_farmer", &"pants": "npc_farmer_trousers",
			&"shoes": "boots", &"shirt": "npc_farmer_overalls"}
	look.colors = {&"skin": Color(0.80, 0.58, 0.42), &"face": Color.WHITE, &"hair": Color(0.36, 0.25, 0.16),
			&"pants": Color(0.28, 0.21, 0.16), &"shoes": Color(0.2, 0.14, 0.10), &"shirt": Color(0.50, 0.38, 0.25)}
	CharacterRegistry.set_look(id, look)


func _ready() -> void:
	super()
	_chair = transform
	_attach_stalk()
	_sit()


## The wheat in his mouth: a model hung on the head bone (origin = the end that is in his mouth).
func _attach_stalk() -> void:
	var skeleton := _model.skeleton
	if skeleton == null or skeleton.find_bone("Head") < 0:
		return
	_stalk = BoneAttachment3D.new()
	_stalk.bone_name = "Head"
	skeleton.add_child(_stalk)
	var piece := (load("res://assets/models/accessories/straw_stalk.glb") as PackedScene).instantiate() as Node3D
	piece.position = Vector3(0.012, 0.136, 0.088)
	_stalk.add_child(piece)


func get_prompt(_who: Node) -> String:
	return "Talk to %s" % person_name


func can_interact(who: Node) -> bool:
	return state != State.MOVING and super(who)


func get_eye_point() -> Vector3:
	return global_position + Vector3.UP * (seat_height + 0.75) if state == State.SITTING else super()


# ---- the chair ----------------------------------------------------------------------------------------------------------

## Leaning back, the arms on the rests, the feet out in front.
func _fill_pose() -> void:
	var breath := sin(_clock * 1.6)
	_pose.hips = Vector3(0.0, seat_height + 0.1, 0.03)
	_pose.pelvis_lean = -0.24
	_pose.spine_lean = -0.02 + 0.012 * breath
	_pose.head_lean = 0.12
	_pose.head_turn = 0.0 if _talking_to != null else 0.45 * smoothstep(0.72, 0.95, sin(_clock * 0.23)) - 0.4 * smoothstep(0.75, 0.95, sin(_clock * 0.17 + 2.0))
	_pose.left_hand = Vector3(-0.29, seat_height + 0.31, -0.2)
	_pose.right_hand = Vector3(0.29, seat_height + 0.31, -0.2)
	_pose.left_foot = Vector3(-0.15, 0.09, -0.56)
	_pose.right_foot = Vector3(0.17, 0.09, -0.47)
	_pose.loose_hands = true
	_pose.hand_top_up = 4.0


func _sit() -> void:
	state = State.SITTING
	transform = _chair
	_model.transform = Transform3D.IDENTITY
	_model.begin_seated()
	_set_collider(true)
	_fill_pose()
	_model.seat_on(global_transform, _pose)


## A blow: he is up before it lands.
func jump_up() -> void:
	if state == State.STANDING:
		return
	if _move_tween != null:
		_move_tween.kill()
	if state == State.SITTING:
		_model.end_seated()
	_model.transform = Transform3D.IDENTITY
	position = _chair * stand_spot
	_set_collider(false)
	_up_for = 0.0
	state = State.STANDING


## Back to the chair: a step sideways, then down.
func _go_and_sit() -> void:
	state = State.MOVING
	var from := transform
	_move_tween = create_tween()
	_move_tween.tween_method(func(k: float) -> void:
		position = from.origin.lerp(_chair.origin, k)
		rotation.y = lerp_angle(from.basis.get_euler().y, _chair.basis.get_euler().y, k), 0.0, 1.0, SIT_SECONDS).set_trans(Tween.TRANS_SINE)
	_move_tween.finished.connect(_sit)


func _set_collider(sitting: bool) -> void:
	var shape := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape == null:
		return
	# (its own shape: the one in talker.tscn belongs to everybody)
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.35 if sitting else 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, capsule.height / 2.0, 0.0)


# ---- while time passes ---------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("players") as Player
	if state == State.SITTING:
		if player == null or player.global_position.distance_to(global_position) > NEAR:
			return
		_clock += delta
		if _talking_to != null and _head_target != null and player.camera != null:
			_head_target.global_position = player.camera.global_position   # (only the head turns to you)
		_fill_pose()
		_model.apply_seated_pose(_pose)
		return
	super(delta)
	if state != State.STANDING or player == null:
		return
	if _combatant.is_busy() or _talking_to != null:
		_up_for = 0.0
		return
	_up_for += delta
	if _up_for >= sit_after:
		_go_and_sit()


# ---- talking -------------------------------------------------------------------------------------------------------------

func _stop_facing() -> void:
	if state == State.SITTING:
		_talking_to = null
		_blend_head(0.0, 0.5)
		return
	super()


func _greet(_player: Player, dialogue: DialogueBox) -> void:
	if state != State.SITTING:
		await dialogue.say(person_name, "You have scared the fish now. I hope you are proud.")
		return
	var lines := ["Shh. I nearly had one. In March.", "Mm. Sit, stand, do as you like. Just do it quietly.", "If you see that float move, you tell me. My eyes are not what they were.",
			"The secret of fishing is to not need the fish."]
	await dialogue.say(person_name, lines[randi() % lines.size()])


func _prompt_line() -> String:
	return "Well?"


func _extra_answers(_player: Player, dialogue: DialogueBox) -> Array[Dictionary]:
	return [
		{"text": "Any luck?", "run": func() -> void:
			await dialogue.say(person_name, "One boot. Left foot. Still, a man can dream of the right one.")},
		{"text": "How big do they get in here?", "run": func() -> void:
			await dialogue.say(person_name, "My uncle hooked one as long as a bus. Pulled him clean out of his trousers.")
			if dialogue.is_open:
				await dialogue.say(person_name, "We found the trousers.")},
		{"text": "Can I use your fire?", "run": func() -> void:
			await dialogue.say(person_name, "Go on. Put your fish on it, the raw ones are only good for slapping people.")
			if dialogue.is_open:
				await dialogue.say(person_name, "Mine will join it. Any year now.")},
		{"text": "What do you grow?", "run": func() -> void:
			await dialogue.say(person_name, "Wheat, mostly. Some corn. Worries, in bulk. The barn is full of all three.")},
	]
