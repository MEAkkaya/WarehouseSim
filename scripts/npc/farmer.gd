class_name Farmer
extends Talker
## Emir, the old farmer: always asleep in his hammock by the lake on the barn side, his straw hat over his eyes and a stalk of
## wheat between his teeth. He is a Talker (scene `scenes/npc/talker.tscn` with this script) placed in `scenes/props/farmer_hammock.tscn`.
##
## ASLEEP: he lies on the cloth (the model is turned onto its back, the bones posed with the hands on his belly: no clip is
## played), snores now and then (`farmer_snore`, silent until the file exists) and breathes. You can talk to him and he mumbles
## in his sleep, or shake him awake. A punch wakes him at once (the blow still lands: he jumps up and fights like anybody).
## AWAKE: he stands beside the hammock, grumbling. A while after the player has left him alone he lies back down.
## His looks (drawn from the reference picture) are `tools/make_farmer_textures.py`: the textures named `npc_farmer*`.

## Where he stands when awake, and where he lies (the hammock's middle), in the parent's space.
@export var stand_spot: Vector3 = Vector3(-0.6, 0.0, 1.05)
## Seconds awake and left alone before he lies down again.
@export var nap_after: float = 25.0

## Lying on his back along the hammock (x), head to -x: the model turned face-up. Position of the model's feet, and height of
## his spine above the ground.
const LYING_BASIS := Vector3(PI / 2.0, -PI / 2.0, 0.0)
const LYING_FEET := Vector3(0.72, 0.76, 0.0)
const LYING_COLLIDER := Vector3(-0.17, 0.78, 0.0)
## The hat tipped forward over his eyes (the beard stays in view): the angle from upright and where it sits on the head.
const HAT_TIP_DEGREES := 40.0
const HAT_OVER_EYES := Vector3(0.0, 0.245, 0.035)
const SNORE_GAP := Vector2(3.4, 5.2)
## Closer than this (m) he breathes and snores (so nothing runs for him when you are far away).
const NEAR := 28.0
const TOSS_SECONDS := 1.4

enum State { ASLEEP, AWAKE, MOVING }

var state: State = State.ASLEEP
var _snore_in: float = 2.0
var _clock: float = 0.0
var _awake_for: float = 0.0
var _spine_rest: Quaternion = Quaternion.IDENTITY
var _stalk: BoneAttachment3D = null
var _move_tween: Tween = null
var _hat_rest := Transform3D.IDENTITY
var _shaken: bool = false


## The fighting side: a blow wakes him first (see `jolt_awake`).
class SleeperCombatant extends Combatant:
	var farmer: Node = null

	func take_hit(from: Vector3, damage: float, knockdown: bool = false, stance_damage: float = 0.0, push: float = 0.0) -> void:
		if farmer != null and farmer.has_method("jolt_awake"):
			farmer.call("jolt_awake")
		super(from, damage, knockdown, stance_damage, push)


func _make_combatant() -> Combatant:
	var fighter := SleeperCombatant.new()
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
	_attach_stalk()
	_fall_asleep(true)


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


# ---- the lying pose ---------------------------------------------------------------------------------------------------

## Poses the skeleton lying down: the idle stance with the arms folded over the belly and the head a little to one side.
func _pose_asleep() -> void:
	var skeleton := _model.skeleton
	_model.pose_on_back()
	var head := skeleton.find_bone("Head")
	skeleton.set_bone_pose_rotation(head, skeleton.get_bone_pose_rotation(head) * Quaternion(Vector3.UP, 0.3) * Quaternion(Vector3.FORWARD, 0.12))
	skeleton.force_update_all_bone_transforms()
	var spine := skeleton.find_bone("Spine")
	_spine_rest = skeleton.get_bone_pose_rotation(spine)
	# the hat over his face: its crown points where the face does (up, when he lies on his back)
	var hat := _model.hat_piece()
	if hat != null:
		_hat_rest = hat.transform
		hat.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(HAT_TIP_DEGREES)), HAT_OVER_EYES)


func _lying_transform() -> Transform3D:
	return Transform3D(Basis.from_euler(LYING_BASIS), LYING_FEET)


## Lies down in the hammock (`instant`: no walk to it, for the start).
func _fall_asleep(instant: bool) -> void:
	if _move_tween != null:
		_move_tween.kill()
	_pose_asleep()
	_set_collider(true)
	if instant:
		position = Vector3.ZERO
		rotation = Vector3.ZERO
		_model.transform = _lying_transform()
		state = State.ASLEEP
		_snore_in = randf_range(SNORE_GAP.x, SNORE_GAP.y)
		return
	state = State.MOVING
	var from := _model.transform
	var from_position := position
	var from_yaw := rotation.y
	var goal := _lying_transform()
	_move_tween = create_tween()
	_move_tween.tween_method(func(k: float) -> void:
		_model.transform = Transform3D(from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), k), from.origin.lerp(goal.origin, k))
		position = from_position.lerp(Vector3.ZERO, k)
		rotation.y = lerp_angle(from_yaw, 0.0, k), 0.0, 1.0, TOSS_SECONDS).set_trans(Tween.TRANS_SINE)
	_move_tween.finished.connect(func() -> void:
		state = State.ASLEEP
		_snore_in = 2.0)


## He is up: standing beside the hammock. `instant` is a blow (no time to get up).
func _wake_up(instant: bool) -> void:
	if state == State.AWAKE:
		return
	if _move_tween != null:
		_move_tween.kill()
	_awake_for = 0.0
	_model.end_seated()
	var hat := _model.hat_piece()
	if hat != null:
		hat.transform = _hat_rest
	_set_collider(false)
	var upright := Transform3D.IDENTITY
	if instant:
		_model.transform = upright
		position = stand_spot
		state = State.AWAKE
		return
	state = State.MOVING
	var from := _model.transform
	var from_position := position
	_move_tween = create_tween()
	_move_tween.tween_method(func(k: float) -> void:
		_model.transform = Transform3D(from.basis.get_rotation_quaternion().slerp(Quaternion.IDENTITY, k), from.origin.lerp(Vector3.ZERO, k))
		position = from_position.lerp(stand_spot, k), 0.0, 1.0, TOSS_SECONDS).set_trans(Tween.TRANS_SINE)
	_move_tween.finished.connect(func() -> void: state = State.AWAKE)


## Called by the combatant just before a blow lands.
func jolt_awake() -> void:
	if state != State.AWAKE:
		_wake_up(true)


## The collider: a capsule on its side along the cloth, or upright.
func _set_collider(lying: bool) -> void:
	var shape := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape == null:
		return
	if lying:
		shape.rotation = Vector3(0.0, 0.0, PI / 2.0)
		shape.position = LYING_COLLIDER
	else:
		shape.rotation = Vector3.ZERO
		shape.position = Vector3(0.0, 0.9, 0.0)


# ---- while time passes ---------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	super(delta)
	var player := get_tree().get_first_node_in_group("players") as Player
	var near := player != null and player.global_position.distance_to(global_position) < NEAR
	match state:
		State.ASLEEP:
			if not near:
				return
			_clock += delta
			var spine := _model.skeleton.find_bone("Spine")
			if spine >= 0:
				_model.skeleton.set_bone_pose_rotation(spine, _spine_rest * Quaternion(Vector3.RIGHT, sin(_clock * 1.7) * 0.014))
			_snore_in -= delta
			if _snore_in <= 0.0:
				_snore_in = randf_range(SNORE_GAP.x, SNORE_GAP.y)
				Cues.at(self, &"farmer_snore", -4.0, randf_range(0.95, 1.05))
		State.AWAKE:
			if _combatant.is_busy() or _talking_to != null or player == null:
				_awake_for = 0.0
				return
			if player.global_position.distance_to(global_position) < 8.0:
				_awake_for = minf(_awake_for, nap_after * 0.5)
				return
			_awake_for += delta
			if _awake_for >= nap_after:
				_fall_asleep(false)


# ---- talking -------------------------------------------------------------------------------------------------------------

## While he sleeps he does not turn to you, and his head does not follow your eyes.
func _start_facing(player: Player) -> void:
	if state == State.ASLEEP:
		return
	super(player)


func _stop_facing() -> void:
	if state == State.ASLEEP:
		_talking_to = null
		return
	super()


func _blend_head(influence: float, seconds: float) -> void:
	if state != State.ASLEEP:
		super(influence, seconds)


func _greet(_player: Player, dialogue: DialogueBox) -> void:
	if state == State.ASLEEP:
		var mumble := ["...zzz... not the north field, Dolores... it floods...", "...hm? ...no, the cows can wait...", "...zzz... five more minutes... zzz...",
				"...mmf... tell the goat... it is Sunday..."]
		await dialogue.say(person_name, mumble[randi() % mumble.size()])
		return
	await dialogue.say(person_name, "Mm? What? ...Can't a man have a nap in peace around here?")


func _prompt_line() -> String:
	return "Zzz..." if state == State.ASLEEP else "Well?"


func _extra_answers(_player: Player, dialogue: DialogueBox) -> Array[Dictionary]:
	if state == State.ASLEEP:
		return [{"text": "Shake his shoulder.", "run": func() -> void: await _shake_awake(dialogue)}]
	return [
		{"text": "Nice hammock.", "run": func() -> void:
			await dialogue.say(person_name, "Made it myself. The pole on the left leans. Don't tell it I said so.")},
		{"text": "What do you grow?", "run": func() -> void:
			await dialogue.say(person_name, "Wheat, mostly. Some corn. Worries, in bulk. The barn is full of all three.")},
		{"text": "Sorry. Go back to sleep.", "run": func() -> void:
			await dialogue.say(person_name, "Intended to.")
			_end_conversation = true
			_awake_for = nap_after - 1.5},
	]


func _shake_awake(dialogue: DialogueBox) -> void:
	_wake_up(false)
	await get_tree().create_timer(TOSS_SECONDS + 0.2).timeout
	if not dialogue.is_open:
		return
	await dialogue.say(person_name, "Hrrmph. Who... what... ah. You. What do you want, at this hour?")
	if _shaken:
		await dialogue.say(person_name, "This is the second time you have done that. I am keeping count.")
	_shaken = true
