extends Node
## The calendar (autoload "Calendar"): four seasons of 30 days, so a year is 120 days, and the years are counted (a long
## save may play for many). The game starts on the 2nd day of spring, year 1. The weekday cycle (GameState) is separate:
## the 7-day week does not line up with the 30-day seasons, as in real life.
##
## SPECIAL TIMES (`HOLIDAYS`) switch themes on: `get_themes()` lists the ones active today (&"snow" all winter, &"christmas",
## &"valentine", &"halloween", &"festival"). `SeasonalDecor` (scripts/world/seasonal_decor.gd) dresses the town for them; add a
## line here and a case there for a new one.

signal changed

const DAYS_PER_SEASON := 30
const SEASONS: Array[String] = ["Spring", "Summer", "Autumn", "Winter"]
const DAYS_PER_YEAR := DAYS_PER_SEASON * 4
## GameState.day 1 is the 2nd day of spring.
const START_OFFSET := 1

## {id, name, season (0..3), from, to (days of that season, inclusive), theme, peak (the big day, shown in the calendar)}.
const HOLIDAYS: Array[Dictionary] = [
	{"id": "valentine", "name": "Valentine's Week", "season": 0, "from": 10, "to": 14, "theme": &"valentine", "peak": 14},
	{"id": "festival", "name": "Lake Festival", "season": 1, "from": 14, "to": 16, "theme": &"festival", "peak": 15},
	{"id": "coolkids", "name": "Cool Kids", "season": 1, "from": 22, "to": 24, "theme": &"coolkids", "peak": 22},
	{"id": "halloween", "name": "Halloween Week", "season": 2, "from": 24, "to": 30, "theme": &"halloween", "peak": 30},
	{"id": "winter", "name": "Winter", "season": 3, "from": 1, "to": 30, "theme": &"snow", "peak": 0},
	{"id": "christmas", "name": "Christmas Season", "season": 3, "from": 18, "to": 28, "theme": &"christmas", "peak": 25},
]

var _seen_day: int = -1


func _process(_delta: float) -> void:
	# (the day can jump on loading a save, so it is checked rather than waiting for a signal)
	if GameState.day != _seen_day:
		_seen_day = GameState.day
		changed.emit()


## 0-based day count since the first day of year 1, spring 1.
func get_day_index(day: int = -1) -> int:
	return (GameState.day if day < 0 else day) - 1 + START_OFFSET


func get_year(day: int = -1) -> int:
	return get_day_index(day) / DAYS_PER_YEAR + 1


func get_season(day: int = -1) -> int:
	return (get_day_index(day) % DAYS_PER_YEAR) / DAYS_PER_SEASON


func get_season_name(day: int = -1) -> String:
	return SEASONS[get_season(day)]


## 1..30
func get_day_of_season(day: int = -1) -> int:
	return get_day_index(day) % DAYS_PER_SEASON + 1


## "Spring 2, Year 1"
func get_date_text(day: int = -1) -> String:
	return "%s %d, Year %d" % [get_season_name(day), get_day_of_season(day), get_year(day)]


## The special times that are on today.
func get_holidays(day: int = -1) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var season := get_season(day)
	var in_season := get_day_of_season(day)
	for holiday in HOLIDAYS:
		if holiday.season == season and in_season >= holiday.from and in_season <= holiday.to:
			found.append(holiday)
	return found


## The theme ids that are active today.
func get_themes(day: int = -1) -> Array[StringName]:
	var themes: Array[StringName] = []
	for holiday in get_holidays(day):
		themes.append(holiday.theme)
	return themes


func has_theme(theme: StringName) -> bool:
	return theme in get_themes()


## The special times of a whole season (for the calendar page).
func get_season_holidays(season: int) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for holiday in HOLIDAYS:
		if holiday.season == season and holiday.peak > 0:
			found.append(holiday)
	return found
