class_name ClinicDesk
extends Interactable
## The reception of the town clinic: pay for treatment and get all your health back. (Waking up here after
## fainting is free: see WarehouseSite and the "wake_spot" marker in the clinic.) Front = +z.

@export var price: int = 25
@export var size: Vector3 = Vector3(2.4, 1.05, 0.7)


func _ready() -> void:
	ApartmentKit.body_box(self, size, Color(0.86, 0.88, 0.9))
	ApartmentKit.box(self, Vector3(0.0, size.y + 0.02, 0.0), Vector3(size.x + 0.1, 0.04, size.z + 0.1), Color(0.35, 0.55, 0.62), false)
	ApartmentKit.label(self, "RECEPTION", Vector3(0.0, 1.6, size.z / 2.0), 0.006, Color(0.1, 0.35, 0.45), true)


func can_interact(who: Node) -> bool:
	return not (who as Player).busy


func get_prompt(_who: Node) -> String:
	if GameState.health >= GameState.max_health - 0.5:
		return "Reception: you are in perfect health"
	return "Get treated - $%d (full health)" % price


func interact(who: Node) -> void:
	if GameState.health >= GameState.max_health - 0.5:
		GameState.notice.emit("The nurse: \"You look fine to me.\"")
		return
	if not GameState.spend_money(price):
		GameState.notice.emit("The nurse: \"That will be $%d. Come back when you have it.\"" % price)
		return
	GameState.heal(GameState.max_health)
	GameState.notice.emit("Treated by the doctor for $%d. Full health." % price)
	super(who)
