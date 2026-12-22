extends Node
## The Cool Kids event (autoload "CoolKids"): three summer days (see Calendar) on the farm field, with a skate platform, the
## guest skater John Eagle, two tournaments and a stall. This holds what is remembered between years: the moves learned, the
## prizes won. The place itself is built by CoolKidsSite.

signal changed

const THEME := &"coolkids"
## The moves John teaches, one each year the event comes, in this order (skateboard trick ids).
const LESSONS: Array[StringName] = [&"varial_flip", &"melon", &"coffin", &"jesus"]
## Which key throws each move once learned (input actions, the arrow keys).
const LESSON_ACTIONS: Array[StringName] = [&"trick_left", &"trick_right", &"trick_down", &"trick_up"]
## What a second (third...) win of the same tournament pays.
const REPEAT_PRIZE := 500

## How many of the moves you have learned, and the year of the last lesson.
var lessons: int = 0
var lesson_year: int = 0
## "skate" / "bmx" -> true: the big prize has been given.
var won: Dictionary = {}
var eagle_bike: bool = false
## The year the "we are in town" message was sent.
var announced_year: int = 0


func _ready() -> void:
	GameState.time_changed.connect(_announce)


func is_on() -> bool:
	return Calendar.has_theme(THEME)


func knows(move: StringName) -> bool:
	var at := LESSONS.find(move)
	return at >= 0 and at < lessons


func can_learn() -> bool:
	return lessons < LESSONS.size() and lesson_year != Calendar.get_year()


## This year's lesson: returns the move learned (&"" when there is none to give).
func learn() -> StringName:
	if not can_learn():
		return &""
	var move := LESSONS[lessons]
	lessons += 1
	lesson_year = Calendar.get_year()
	Stats.add(&"tricks_learned")
	changed.emit()
	return move


## A tournament won. True the first time (the prize), false after that (the money).
func win(kind: String) -> bool:
	var first := not won.has(kind)
	won[kind] = true
	if not first:
		GameState.add_money(REPEAT_PRIZE, "Cool Kids")
	Stats.add(&"tourneys_won")
	changed.emit()
	return first


func _announce() -> void:
	if not is_on() or announced_year == Calendar.get_year():
		return
	announced_year = Calendar.get_year()
	Messages.send(&"coolkids", "Cool Kids", "We're in town! The farm field, by the old skate park. Three days only.")


func get_save_data() -> Dictionary:
	return {"lessons": lessons, "lesson_year": lesson_year, "won": won.keys(), "eagle_bike": eagle_bike, "announced": announced_year}


func load_save_data(data: Dictionary) -> void:
	reset()
	lessons = clampi(int(data.get("lessons", 0)), 0, LESSONS.size())
	lesson_year = int(data.get("lesson_year", 0))
	for kind in data.get("won", []):
		won[str(kind)] = true
	eagle_bike = bool(data.get("eagle_bike", false))
	announced_year = int(data.get("announced", 0))


func reset() -> void:
	lessons = 0
	lesson_year = 0
	won.clear()
	eagle_bike = false
	announced_year = 0
