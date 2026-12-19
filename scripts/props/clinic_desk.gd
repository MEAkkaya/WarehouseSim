class_name ClinicDesk
extends Interactable
## The reception of the town clinic: pay for treatment and get all your health back. (Waking up here after
## fainting is free: see WarehouseSite and the "wake_spot" marker in the clinic.) Front = +z.

@export var size: Vector3 = Vector3(2.4, 1.05, 0.7)


func _ready() -> void:
	ApartmentKit.body_shape(self, size)
	PropModel.add(self, "clinic_desk").scale = size / Vector3(2.4, 1.05, 0.7)
	SignModel.add(self, "reception", Vector3(0.0, 1.6, size.z / 2.0))
	SignModel.post(self, Vector3(0.0, 1.44, size.z / 2.0), 1.44 - size.y - 0.04)   # the post stands on the counter top


func can_interact(who: Node) -> bool:
	return not (who as Player).busy


func get_prompt(_who: Node) -> String:
	if GameState.health >= GameState.max_health - 0.5:
		return "Reception: you are in perfect health"
	return "Get treated - $%d (a fifth of your money, full health)" % GameState.get_treatment_price()


func interact(who: Node) -> void:
	var player := who as Player
	if GameState.health >= GameState.max_health - 0.5:
		Cues.say(self, "\"You look fine to me.\"", 1.9)
		return
	var price := GameState.get_treatment_price()
	if price > 0 and not GameState.spend_money(price):
		player.hud.deny()
		return
	GameState.heal(GameState.max_health)
	Stats.add(&"treatments")
	Cues.play(self, &"good", -10.0)
	super(who)
