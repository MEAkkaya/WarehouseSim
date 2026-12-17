class_name ClinicNurse
extends Talker
## The nurse at the town clinic: besides a chat she treats you (the same as the reception desk: full health for the price).

@export var treatment_price: int = 25


func _extra_answers(player: Player, dialogue: DialogueBox) -> Array[Dictionary]:
	var answers: Array[Dictionary] = []
	answers.append({"text": "I need treatment. ($%d)" % treatment_price, "run": func() -> void: await _treat(player, dialogue)})
	return answers


func _treat(player: Player, dialogue: DialogueBox) -> void:
	if GameState.health >= GameState.max_health - 0.5:
		await dialogue.say(person_name, "You look perfectly healthy to me. Go and enjoy it.")
		return
	if not GameState.spend_money(treatment_price):
		player.hud.deny()
		await dialogue.say(person_name, "That is $%d, I am afraid. Come back when you have it." % treatment_price)
		return
	GameState.heal(GameState.max_health)
	Stats.add(&"treatments")
	Cues.play(self, &"good", -10.0)
	await dialogue.say(person_name, "There. Good as new. Try not to fall off anything today.")
