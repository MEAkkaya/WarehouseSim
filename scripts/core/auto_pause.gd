class_name AutoPause
extends Node
## Pauses the game while its window is not the one you are using (Alt+Tab, a click on another window) and goes on when you are back.
## A game you paused yourself (the phone's Pause app) stays paused. Made by SaveGame; only works while a world is being played
## (SaveGame.active): the menu does not mind, and a loading world finishes loading first.

## The window is not in front.
static var is_away: bool = false

var _mine: bool = false   # this pause is ours


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		is_away = true
		set_process(true)
		_pause()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		is_away = false
		set_process(false)
		if _mine:
			_mine = false
			get_tree().paused = false


## (still away: the world may have finished loading just now)
func _process(_delta: float) -> void:
	_pause()


func _pause() -> void:
	if not SaveGame.active or get_tree().paused or LoadingScreen.is_showing:
		return
	_mine = true
	get_tree().paused = true
