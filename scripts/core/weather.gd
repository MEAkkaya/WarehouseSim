extends Node
## The weather, registered as an AUTOLOAD named "Weather" (after GameState, before Career).
##
## Every day is CLEAR, RAIN or FOG, for the whole day. The draw depends only on the day number, so a day keeps its weather after
## saving and loading. On top of that the weather can be set from code; the strongest wins:
##   1. a forced weather:   Weather.force(Weather.RAIN, 3.0)      # for 3 in-game hours (leave the hours out: until release())
##   2. a condition:        Weather.add_condition(&"curse", Weather.FOG, func() -> bool: return GameState.bank < 0)
##      (checked every in-game minute; the weather is on while the function returns true; the one added last wins)
##   3. the day's draw (DAILY_CHANCE).
## Forced weather is saved with the game. Conditions are code: whoever adds one adds it again after loading.
##
## `rain` and `fog` (0..1) fade towards the current weather; the sky, light and particles read those (DayNightCycle, WeatherView).

## The weather changed (`kind` is the new one).
signal changed(kind: StringName)

const CLEAR := &"clear"
const RAIN := &"rain"
const FOG := &"fog"
const KINDS: Array[StringName] = [CLEAR, RAIN, FOG]
## The share of days that get each weather (the rest are clear).
const DAILY_CHANCE := {RAIN: 0.10, FOG: 0.03}
const TITLES := {CLEAR: "Clear", RAIN: "Rain", FOG: "Fog"}
## Real seconds a change takes to fade in or out.
const FADE_SECONDS := 8.0

## The weather right now.
var current: StringName = CLEAR
## How much it is raining / how foggy it is, 0..1 (faded).
var rain: float = 0.0
var fog: float = 0.0
## How far indoors the camera is, 0..1 (set by WeatherView): fog is kept out of buildings.
var indoors: float = 0.0
## Lightning, 0..1: jumps up and dies away within half a second (set by Thunder; the sky, the lights and the flat read it).
var flash: float = 0.0
## Where the lightning stands, in degrees round the compass.
var flash_yaw: float = 0.0

var _forced: StringName = &""
var _forced_until: float = -1.0   ## total in-game hours; negative = until release()
var _conditions: Array[Dictionary] = []   ## {id, kind, check}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	GameState.day_started.connect(func(_day: int) -> void: refresh())
	GameState.time_changed.connect(refresh)
	refresh()
	snap()


func _process(delta: float) -> void:
	var step := delta / FADE_SECONDS
	rain = move_toward(rain, 1.0 if current == RAIN else 0.0, step)
	fog = move_toward(fog, 1.0 if current == FOG else 0.0, step)


## The weather the day `day` gets on its own (without forcing or conditions).
func daily_weather(day: int) -> StringName:
	_rng.seed = hash("weather %d" % day)   # (hashed: neighbouring days must not give neighbouring random numbers)
	var roll := _rng.randf()
	var edge := 0.0
	for kind: StringName in DAILY_CHANCE:
		edge += DAILY_CHANCE[kind] as float
		if roll < edge:
			return kind
	return CLEAR


## Sets the weather now, for `hours` in-game hours (negative: until release()).
func force(kind: StringName, hours: float = -1.0) -> void:
	if kind not in KINDS:
		push_warning("Weather: unknown weather '%s'" % kind)
		return
	_forced = kind
	_forced_until = GameState.get_total_hours() + hours if hours >= 0.0 else -1.0
	refresh()


## Ends a forced weather: back to the conditions and the day's draw.
func release() -> void:
	_forced = &""
	_forced_until = -1.0
	refresh()


func is_forced() -> bool:
	return _forced != &""


## `check` is a function returning bool: while it is true the weather is `kind`. Adding the same id again replaces it.
func add_condition(id: StringName, kind: StringName, check: Callable) -> void:
	remove_condition(id)
	_conditions.append({"id": id, "kind": kind, "check": check})
	refresh()


func remove_condition(id: StringName) -> void:
	for i in range(_conditions.size() - 1, -1, -1):
		if _conditions[i].id == id:
			_conditions.remove_at(i)
	refresh()


## Works out the current weather again (done automatically every in-game minute).
func refresh() -> void:
	var next := _decide()
	if next != current:
		current = next
		changed.emit(current)


## Skips the fade: used when a game is loaded or started.
func snap() -> void:
	rain = 1.0 if current == RAIN else 0.0
	fog = 1.0 if current == FOG else 0.0


func get_title() -> String:
	return TITLES[current]


func _decide() -> StringName:
	if _forced != &"":
		if _forced_until < 0.0 or GameState.get_total_hours() < _forced_until:
			return _forced
		_forced = &""
	for i in range(_conditions.size() - 1, -1, -1):
		var check: Callable = _conditions[i].check
		if check.is_valid() and check.call():
			return _conditions[i].kind
	return daily_weather(GameState.day)


# ---- New game and saving ----------------------------------------------------------------

## A fresh game: nothing forced, no conditions left over.
func reset() -> void:
	_forced = &""
	_forced_until = -1.0
	_conditions.clear()
	refresh()
	snap()


func get_save_data() -> Dictionary:
	return {"forced": String(_forced), "forced_until": _forced_until}


## Call after GameState.load_save_data() (the day's weather depends on the date).
func load_save_data(data: Dictionary) -> void:
	var kind := StringName(str(data.get("forced", "")))
	_forced = kind if kind in KINDS else &""
	_forced_until = float(data.get("forced_until", -1.0))
	refresh()
	snap()
