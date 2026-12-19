class_name ClinicNurse
extends Talker
## The nurse at the town clinic: besides a chat she treats you (the same as the reception desk: full health for the price).


func _extra_answers(player: Player, dialogue: DialogueBox) -> Array[Dictionary]:
	var answers: Array[Dictionary] = []
	answers.append({"text": "I need treatment. ($%d, a fifth of your money)" % GameState.get_treatment_price(), "run": func() -> void: await _treat(player, dialogue)})
	return answers


func _treat(player: Player, dialogue: DialogueBox) -> void:
	if GameState.health >= GameState.max_health - 0.5:
		await dialogue.say(person_name, "You look perfectly healthy to me. Go and enjoy it.")
		return
	var price := GameState.get_treatment_price()
	if price > 0 and not GameState.spend_money(price):
		player.hud.deny()
		return
	GameState.heal(GameState.max_health)
	Stats.add(&"treatments")
	Cues.play(self, &"good", -10.0)
	await dialogue.say(person_name, "There. Good as new. Try not to fall off anything today.")
