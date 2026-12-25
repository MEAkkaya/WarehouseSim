class_name WallClock
extends Node3D
## A clock on the wall that shows the game's time. The hands jump once every in-game minute; every
## TICK_EVERY minutes it ticks (`clock_tick`), which you only hear while you are in the flat it hangs in. Front = +Z; the hands turn round the node's origin.

## In-game minutes between two ticks (a minute of the game is only a second or so: every one would get on your nerves).
const TICK_EVERY := 5

@export var hour_hand: Node3D
@export var minute_hand: Node3D
@export var tick_volume_db: float = 6.0

var _last_tick: int = 0


func _ready() -> void:
	GameState.time_changed.connect(_on_minute)
	_point()


func _point() -> void:
	var minutes := floorf(GameState.hour * 60.0)
	if minute_hand != null:
		minute_hand.rotation.z = -TAU * fmod(minutes, 60.0) / 60.0
	if hour_hand != null:
		hour_hand.rotation.z = -TAU * fmod(minutes, 720.0) / 720.0


func _on_minute() -> void:
	if not is_visible_in_tree():
		return
	_point()
	if floori(GameState.hour * 60.0) % TICK_EVERY != 0:
		return
	# (asleep the minutes fly by: one tick now and then is enough)
	if Time.get_ticks_msec() - _last_tick < 600:
		return
	var player := get_tree().get_first_node_in_group("players") as Node3D
	if player != null and HomeFlat.is_home(player.global_position, get_tree()):
		_last_tick = Time.get_ticks_msec()
		Cues.at(self, &"clock_tick", tick_volume_db)
