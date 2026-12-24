class_name MysticOwner
extends Talker
## Madame Odalys of Starlit Curios: the town's fortune teller. Everybody knows the cards, the herbs and the "magical" curios are a
## hoax, she most of all, and none of it is for sale: you go in to talk. She reads your cards (three, at random: what was, what is,
## what will be, all of it as vague as a horoscope), brags about the herbs and the cabinet, and winks about it all.
## The story that goes with her comes later: `_story_answers()` is where it will hang its questions.

## The deck: [name, what she says it means]. Every meaning is true of everybody, which is the trick.
const CARDS: Array[Array] = [
	["The Fool", "A new start. Or the same mistake in a new hat."],
	["The Magician", "You have everything you need. Probably in your other pocket."],
	["The High Priestess", "There is something you know and are not saying. Don't look at me, I only read it off the card."],
	["The Empress", "Abundance! Of what, the cards don't say. Be ready for anything, including soup."],
	["The Emperor", "Someone in charge wants something from you. Paperwork, most likely."],
	["The Lovers", "A choice of the heart. Take the one with the better snacks."],
	["The Chariot", "Travel! Short trips count. The bus counts."],
	["Strength", "You are stronger than you think. Lift with your knees."],
	["The Hermit", "Time alone brings answers. And quiet. Mostly quiet."],
	["Wheel of Fortune", "What goes up comes down, and the other way round. It is a wheel, dear."],
	["Justice", "Everything evens out in the end. Not today, but in the end."],
	["The Hanged Man", "See it from a different side. Try the ceiling."],
	["Death", "Don't make that face. It only means change. Or Tuesday."],
	["Temperance", "Moderation in all things. Except pizza, the cards were not clear on pizza."],
	["The Devil", "A habit has you by the collar. You know the one."],
	["The Tower", "Something falls down and you were right all along. Nobody will thank you."],
	["The Star", "Hope. Look up now and then, it is free."],
	["The Moon", "Things are not what they seem. Also, it is dark, mind the step."],
	["The Sun", "Warmth, success, a good day for washing. Hang it outside."],
	["Judgement", "A call you have been avoiding. Answer it. Or let it ring, I am not your mother."],
	["The World", "Completion. You have finished something. Maybe the cards. Fine, a sandwich."],
]
const POSITIONS: Array[String] = ["Behind you", "Around you", "Ahead of you"]

## How many readings she has given today (she gets bored of the question, at the third).
var _readings: int = 0
var _met: bool = false


func _greet(player: Player, dialogue: DialogueBox) -> void:
	if _met:
		await super._greet(player, dialogue)
		return
	_met = true
	await dialogue.say(person_name, "Ah! The cards said somebody would come in. They say that every day, but this time it is you.")
	if not dialogue.is_open:
		return
	await dialogue.say(person_name, "Sit, sit. Nothing here is for sale, so you can relax. Everything here is only for looking at, and for believing in.")


func _prompt_line() -> String:
	return "What shall it be?"


func _extra_answers(player: Player, dialogue: DialogueBox) -> Array[Dictionary]:
	var answers: Array[Dictionary] = [
		{"text": "Read my cards.", "run": func() -> void: await _read_cards(dialogue)},
		{"text": "What are all these herbs?", "run": func() -> void: await _herbs(dialogue)},
		{"text": "What is in the cabinet?", "run": func() -> void: await _cabinet(dialogue)},
		{"text": "Is any of this real?", "run": func() -> void: await _is_it_real(dialogue)},
	]
	answers.append_array(_story_answers(player, dialogue))
	return answers


## For the story that comes later (more answers, added when something has happened).
func _story_answers(_player: Player, _dialogue: DialogueBox) -> Array[Dictionary]:
	return []


func _read_cards(dialogue: DialogueBox) -> void:
	_readings += 1
	if _readings == 3:
		await dialogue.say(person_name, "A third reading. The cards are getting tired, dear, and so is my wrist. One more, then.")
	elif _readings > 3 and _readings % 2 == 0:
		await dialogue.say(person_name, "Again? The cards will say the same thing in different words. They always do.")
	else:
		await dialogue.say(person_name, "Hush now. Let me shuffle... one, two... the cards are warm today, that's good.")
	if not dialogue.is_open:
		return
	var deck := CARDS.duplicate()
	deck.shuffle()
	for i in 3:
		var card: Array = deck[i]
		await dialogue.say(person_name, "%s: %s. %s" % [POSITIONS[i], card[0], card[1]])
		if not dialogue.is_open:
			return
	var endings: PackedStringArray = [
		"There. All of it was meant for you. Or for the next person, the cards are not good with names.",
		"A fine reading. You have a great deal ahead of you. I would say more, but the kettle is on.",
		"That is what the cards say. What you do about it is up to you, which is how it always was.",
		"Remarkable. Three cards and not one of them wrong. They never are.",
	]
	await dialogue.say(person_name, endings[randi() % endings.size()])


func _herbs(dialogue: DialogueBox) -> void:
	var lines: PackedStringArray = [
		"Dried moonwort. Cures bad luck, bad moods and, I am told, wet socks. Picked under a full moon.",
		"That is nightshade tea, ahem, no, no, it is lavender. Lavender! I mix up the jars. Never drink anything from the top shelf.",
		"Dragon's breath pepper. It is a pepper. I bought it from the market on Saturday, but the dragon is very proud of it.",
		"Those bundles keep away evil spirits. In ten years, not one evil spirit has got in. I think they work.",
		"Wormwood, sage, a bit of thyme, and a lot of whatever was on offer. All of it is excellent in a stew.",
	]
	await dialogue.say(person_name, lines[randi() % lines.size()])


func _cabinet(dialogue: DialogueBox) -> void:
	var lines: PackedStringArray = [
		"The crystal ball sees the future! Mostly the next ten minutes, and mostly my own kitchen. The mask keeps the wearer safe from curses. Nobody has been cursed so far, so it is working.",
		"The snow globe? A tiny village that gets a blizzard whenever you shake it. A great comfort in the summer. The skull is plastic, don't tell the customers.",
		"A jar of morning dew, collected at dawn, by me, from the garden hose. A bottle of luck. Not for sale, dear, I am too attached to it.",
		"Bone charms, a lucky hand of wax, a bottle of bottled sunshine. Mostly decoration. The cabinet itself is genuine and from a very good flea market.",
	]
	await dialogue.say(person_name, lines[randi() % lines.size()])


func _is_it_real(dialogue: DialogueBox) -> void:
	await dialogue.say(person_name, "Real? Dear, everything here is as real as you want it to be. Ask the cat. The cat does not believe in any of it either.")
	if not dialogue.is_open:
		return
	await dialogue.say(person_name, "(She lowers her voice.) Between us, the herbs are for the stew and the cards are for the company. People come to be listened to. I listen. The rest is theatre.")
	if not dialogue.is_open:
		return
	await dialogue.say(person_name, "But do not tell anyone. I have a reputation. The reputation is the only thing in here that is not made of cardboard.")
