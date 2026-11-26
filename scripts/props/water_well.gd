class_name WaterWell
extends Interactable
## The farm's well (scenes/props/water_well.tscn has the stones, the roof and the bucket): draw water and drink. A few points
## of energy, then it needs a minute to fill again.

const COOLDOWN := 60.0

var _ready_at: float = 0.0


func get_prompt(_who: Node) -> String:
	if Time.get_ticks_msec() / 1000.0 < _ready_at:
		return "The well - the bucket is still filling"
	return "Draw water and drink (+8 energy)"


func interact(who: Node) -> void:
	if Time.get_ticks_msec() / 1000.0 < _ready_at:
		GameState.notice.emit("The bucket is still filling.")
		return
	_ready_at = Time.get_ticks_msec() / 1000.0 + COOLDOWN
	GameState.restore_energy(8.0)
	GameState.notice.emit("Cold well water: +8 energy.")
	super(who)
