class_name Talker
extends Interactable
## A person you can talk to (E): a shopkeeper, a cook, a nurse, someone on the street. They look at you, greet you in a
## speech bubble (see DialogueBox) and then offer what they have: goods to buy (in a second container, see ShopPanel),
## some small talk, or nothing but a chat. Put the scene `scenes/npc/talker.tscn` in the world, face it the way the
## person should stand, and fill in the exports; nothing else is needed.
##
## What they sell is data: `goods` (ItemData, bought into the hotbar; `prices` overrides a price, 0 = the item's own)
## and/or the furniture catalogue (`sells_furniture`, which changes your flat, see HomeFurniture). Subclasses add their
## own answers by overriding `_extra_answers()` (the clinic nurse treats you).
##
## The model is dressed from the name (CharacterRegistry): the same person always looks the same.
##
## FACING: while you talk, the person turns to you (body, smoothly, and the head follows your eyes) and turns back
## to the way they stood when it is over. The bubble's look is `bubble_style` (a DialogueSkin name: standard, red, glitch).

@export var person_name: String = "Stranger"
## What they do ("cook", "clerk"): shown in the prompt.
@export var role: String = ""
@export var shirt: Color = Color(0.75, 0.75, 0.78)
@export var pants: Color = Color(0.2, 0.22, 0.3)
## What they say first (one click per line).
@export var greeting: PackedStringArray = ["Hello there."]
## Small talk: one of these, at random, when you ask how it is going.
@export var small_talk: PackedStringArray = []
@export var farewell: PackedStringArray = ["See you around."]
## The goods for sale (items) and their prices (same order; 0 or missing = the item's own price).
@export var goods: Array[ItemData] = []
@export var prices: PackedInt32Array = []
@export var sells_furniture: bool = false
## The name of the shop container ("Waffle Diner - menu").
@export var shop_title: String = "Shop"
## The words of the answers.
@export var shop_answer: String = "What have you got?"
## True: the shop container opens right after the greeting (the diner's menu) instead of waiting for the question.
@export var open_shop_right_away: bool = false
## A Stats counter to count one for per purchase here (&"diner_meals").
@export var buy_stat: StringName = &""
## How the speech bubble looks (DialogueSkin: "standard", "red", "glitch" or a file in data/dialogue_skins).
@export var bubble_style: StringName = &"standard"

## The axis of the head bone that points out of the face (BoneAxis: 4 = +Z, 5 = -Z, 2 = +Y).
const HEAD_FORWARD_AXIS := 4

var _model: HumanModel
var _turn_tween: Tween = null
var _blend_tween: Tween = null
var _talking_to: Player = null
var _rest_yaw: float = 0.0
var _head_look: LookAtModifier3D = null
var _head_target: Node3D = null
var _combatant: Combatant = null
## A subclass sets this from an answer that settles things (a job given): the conversation ends right after it, with no
## "anything else?".
var _end_conversation: bool = false


## (Before the model's own _ready, which dresses it.)
func _enter_tree() -> void:
	_model = $Model as HumanModel
	var id := StringName("npc:" + person_name)
	CharacterRegistry.ensure_uniform(id, shirt, pants)
	CharacterRegistry.set_body(id, CharacterLibrary.body_for_name(person_name))
	_model.character_id = id


func _ready() -> void:
	add_to_group("named")
	add_to_group("talkers")
	_rest_yaw = rotation.y
	_setup_head_look()
	# They can be punched like anybody: they fight back from where they stand (they never leave their post).
	_combatant = _make_combatant()
	_combatant.name = "Combatant"
	_combatant.mobile = false
	add_child(_combatant)


## The fighting side of this person. A subclass returns its own kind (the sleeping farmer wakes up before the blow lands).
func _make_combatant() -> Combatant:
	return Combatant.new()


## The head follows the player's eyes while talking: a LookAtModifier3D on the head bone, blended in and out with `influence`.
func _setup_head_look() -> void:
	if _model == null or _model.skeleton == null or _model.skeleton.find_bone("Head") < 0:
		return
	_head_target = Node3D.new()
	add_child(_head_target)
	_head_look = LookAtModifier3D.new()
	_head_look.bone_name = "Head"
	_head_look.set("forward_axis", HEAD_FORWARD_AXIS)
	_head_look.use_angle_limitation = true
	_head_look.symmetry_limitation = true
	_head_look.primary_limit_angle = deg_to_rad(70.0)
	_head_look.secondary_limit_angle = deg_to_rad(35.0)
	_head_look.influence = 0.0
	_model.skeleton.add_child(_head_look)
	_head_look.target_node = _head_look.get_path_to(_head_target)


## Where the eyes are (the speech bubble's other side looks here).
func get_eye_point() -> Vector3:
	var height := _model.eye_height() if _model != null and _model.skeleton != null else 1.6
	return global_position + Vector3(0.0, height, 0.0)


func _process(delta: float) -> void:
	if _talking_to == null:
		return
	var player := _talking_to
	if not is_instance_valid(player):
		_talking_to = null
		return
	var to := player.global_position - global_position
	to.y = 0.0
	if to.length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-7.0 * delta))   # (the model looks along -z)
	if _head_target != null:
		_head_target.global_position = player.camera.global_position if player.camera != null else player.global_position + Vector3(0.0, 1.6, 0.0)


func get_character_name() -> String:
	return person_name


func can_interact(who: Node) -> bool:
	var player := who as Player
	return not player.busy and not player.frozen and not player.hud.dialogue.is_open and not _combatant.is_busy()


func get_prompt(_who: Node) -> String:
	return "Talk to %s%s" % [person_name, " (%s)" % role if role != "" else ""]


func interact(who: Node) -> void:
	super(who)
	var player := who as Player
	var dialogue := player.hud.dialogue
	_start_facing(player)
	dialogue.begin(self, player, bubble_style)
	Stats.add(&"talks")
	await _converse(player, dialogue)
	dialogue.end()
	_stop_facing()


## Starts turning to the player (body in _process, head by the modifier).
func _start_facing(player: Player) -> void:
	_rest_yaw = rotation.y if _talking_to == null else _rest_yaw
	_talking_to = player
	if _turn_tween != null:
		_turn_tween.kill()
	_blend_head(1.0, 0.4)


## The conversation is over: turn back to where they were standing.
func _stop_facing() -> void:
	_talking_to = null
	_blend_head(0.0, 0.5)
	var from := rotation.y
	_turn_tween = create_tween()
	_turn_tween.tween_method(func(k: float) -> void: rotation.y = lerp_angle(from, _rest_yaw, k), 0.0, 1.0, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _blend_head(influence: float, seconds: float) -> void:
	if _head_look == null:
		return
	if _blend_tween != null:
		_blend_tween.kill()
	_blend_tween = create_tween()
	_blend_tween.tween_property(_head_look, "influence", influence, seconds)


## The whole conversation: greeting, then the answers until the player says goodbye or walks away.
func _converse(player: Player, dialogue: DialogueBox) -> void:
	await _greet(player, dialogue)
	if not dialogue.is_open:
		return
	if open_shop_right_away and _has_shop():
		await _open_shop(player, dialogue)
		if not dialogue.is_open:
			return
	while dialogue.is_open:
		var answers: Array = []
		var actions: Array[Callable] = []
		if _has_shop():
			answers.append(shop_answer)
			actions.append(func() -> void: await _open_shop(player, dialogue))
		for extra in _extra_answers(player, dialogue):
			answers.append(extra.text)
			actions.append(extra.run)
		if not small_talk.is_empty():
			answers.append("How is it going?")
			actions.append(func() -> void: await dialogue.say(person_name, small_talk[randi() % small_talk.size()]))
		answers.append("Goodbye.")
		actions.append(Callable())
		var pick := await dialogue.ask(person_name, _prompt_line(), answers)
		if pick < 0 or not dialogue.is_open:
			return
		if not actions[pick].is_valid():
			for line in farewell:
				await dialogue.say(person_name, line)
				if not dialogue.is_open:
					return
			return
		await actions[pick].call()
		if _end_conversation:
			_end_conversation = false
			return


## The first thing said. For subclasses with something of their own to say.
func _greet(_player: Player, dialogue: DialogueBox) -> void:
	for line in greeting:
		await dialogue.say(person_name, line)
		if not dialogue.is_open:
			return


## What is said above the answers.
func _prompt_line() -> String:
	return "Anything else?"


## More answers: [{text, run (a Callable that may await)}]. For subclasses.
func _extra_answers(_player: Player, _dialogue: DialogueBox) -> Array[Dictionary]:
	return []


func _has_shop() -> bool:
	return not goods.is_empty() or sells_furniture


## Opens the second container with what is for sale (not while on shift: the shops are for after work).
func _open_shop(player: Player, dialogue: DialogueBox) -> void:
	if GameState.on_shift:
		await dialogue.say(person_name, "Shouldn't you be at work? Come back after your shift.")
		return
	dialogue.hide_bubble()
	await player.hud.shop_panel.open(shop_title, func() -> Array: return _shop_rows(player))
	dialogue.show_bubble()


func _shop_rows(player: Player) -> Array:
	var rows: Array = []
	if sells_furniture:
		for furniture in Career.get_furniture_pool():
			rows.append({"name": furniture.display_name, "text": furniture.get_description(), "price": furniture.price,
					"owned": Career.owns(furniture), "picture": player.hud.scene_picture(furniture.scene, furniture.tint),
					"buy": func() -> bool: return _buy_furniture(furniture)})
	for i in goods.size():
		var item := goods[i]
		var price: int = prices[i] if i < prices.size() and prices[i] > 0 else item.price
		rows.append({"name": item.display_name, "text": _item_text(item), "price": price, "item": item,
				"buy": func() -> bool: return _buy_item(player, item, price)})
	return rows


func _item_text(item: ItemData) -> String:
	var parts: PackedStringArray = []
	var effect := item.get_effect_text()
	if effect != "":
		parts.append(effect)
	return ", ".join(parts)


func _buy_item(player: Player, item: ItemData, price: int) -> bool:
	if not player.inventory.has_room():
		return false
	if not GameState.spend_money(price):
		return false
	player.inventory.add(InventoryEntry.make_item(item, null))
	Stats.add(&"shop_purchases")
	if buy_stat != &"":
		Stats.add(buy_stat)
	Cues.play(self, &"coin", -10.0)
	return true


func _buy_furniture(furniture: FurnitureData) -> bool:
	if not Career.buy_furniture(furniture):
		return false
	Stats.add(&"furniture_bought")
	Cues.play(self, &"coin", -8.0)
	return true
