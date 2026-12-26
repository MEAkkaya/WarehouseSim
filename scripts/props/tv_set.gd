class_name TvSet
extends Interactable
## The TV you aim at: E turns its picture (TvScreen) on and off. Not saved: after loading it is on again, like the lamp.

@export var screen: TvScreen


func can_interact(_who: Node) -> bool:
	return screen != null


func get_prompt(_who: Node) -> String:
	return "Turn the TV off" if screen.on else "Turn the TV on"


func interact(who: Node) -> void:
	screen.set_on(not screen.on)
	Cues.at(self, &"tv_switch", -6.0)
	super(who)
