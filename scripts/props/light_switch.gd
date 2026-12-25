class_name LightSwitch
extends Interactable
## A light switch on the wall of your flat: E turns the bulb on and off (HomeFlat does the light). Every switch works the same
## bulb, and their rockers follow each other. Front = +Z.

@export var rocker: Node3D

var _flat: HomeFlat = null


func _ready() -> void:
	var node := get_parent()
	while node != null and _flat == null:
		_flat = node.get_node_or_null("Daylight") as HomeFlat
		node = node.get_parent()
	if _flat != null:
		_flat.lamp_switched.connect(_show)
		_show.call_deferred(_flat.lamp_on)


func can_interact(_who: Node) -> bool:
	return _flat != null


func get_prompt(_who: Node) -> String:
	return "Turn the light off" if _flat.lamp_on else "Turn the light on"


func interact(who: Node) -> void:
	_flat.set_lamp(not _flat.lamp_on)
	Cues.at(self, &"switch", -6.0)
	super(who)


func _show(on: bool) -> void:
	if rocker != null:
		rocker.rotation.x = deg_to_rad(9.0 if on else -9.0)
