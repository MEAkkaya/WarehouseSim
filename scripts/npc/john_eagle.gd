class_name JohnEagle
extends Talker
## The guest of the Cool Kids event: signs you up for the two tournaments and teaches one skateboard move a year.

var _after_talk: Callable = Callable()


func _enter_tree() -> void:
	super()
	var id := StringName("npc:" + person_name)
	CharacterRegistry.set_body(id, &"male")
	CharacterRegistry.look_for(id).accessory = &"helmet"


func interact(who: Node) -> void:
	await super(who)
	var next := _after_talk
	_after_talk = Callable()
	if next.is_valid():
		next.call()


func _extra_answers(player: Player, dialogue: DialogueBox) -> Array[Dictionary]:
	var answers: Array[Dictionary] = []
	if SkateTourney.active != null or BmxRace.active != null:
		return answers   # (one thing at a time)
	answers.append({"text": "Sign me up for the skate jam.", "run": func() -> void: await _sign_up(player, dialogue, "skate")})
	answers.append({"text": "Put me on the BMX run.", "run": func() -> void: await _sign_up(player, dialogue, "bmx")})
	answers.append({"text": "Teach me something.", "run": func() -> void: await _lesson(player, dialogue)})
	return answers


func _sign_up(player: Player, dialogue: DialogueBox, kind: String) -> void:
	await dialogue.say(person_name, "Two minutes. Make them count." if kind == "skate" else "Every gate, any order. Fastest one takes it.")
	_end_conversation = true
	var site := get_tree().get_first_node_in_group("cool_kids") as CoolKidsSite
	if kind == "skate":
		_after_talk = func() -> void: SkateTourney.start(site, player)
	else:
		_after_talk = func() -> void: BmxRace.start(site, player)


func _lesson(player: Player, dialogue: DialogueBox) -> void:
	if not CoolKids.can_learn():
		await dialogue.say(person_name, "You've got everything I can show you." if CoolKids.lessons >= CoolKids.LESSONS.size()
				else "One a year. Go and wear that one in.")
		return
	await dialogue.say(person_name, "Watch this.")
	_end_conversation = true
	var move := CoolKids.learn()
	var site := get_tree().get_first_node_in_group("cool_kids") as CoolKidsSite
	_after_talk = func() -> void: LessonShow.play(site, player, move)
