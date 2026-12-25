extends Node
## The list of everything there is to do in the game, registered as an AUTOLOAD named "Achievements".
##
## It has two jobs. For the PLAYER the phone's Achievements app shows what they have tried and what is still
## left to try (it never lists a how-to, only a hint of what the thing is). For the DEVELOPER it is a checklist of
## what exists: an entry with `planned = true` is something the game does not do yet (the app shows it as "Coming soon").
##
## Almost every entry is driven by a counter in Stats: `Stats.add(&"bike_rides")` and the entry whose `stat` is
## `bike_rides` unlocks by itself once the counter reaches `need`. Anything that cannot be counted calls
## `Achievements.unlock(id)` directly. The events (earthquake...) get one entry each, built from data/events/,
## so a new event file adds its achievement without touching this script.
##
## To add one: add a line to `_define_all()` (group, id, title, text, stat) and call `Stats.add(stat)` where it happens.
## Nothing is shown on the HUD when one unlocks (the world shows things, see Cues): the phone's app icon gets a red dot
## and the entry carries a NEW tag until the app is opened.

## An entry was unlocked just now.
signal unlocked(id: StringName)
## Something changed that the Achievements app should redraw (an unlock, or the NEW tags being cleared).
signal changed

const GROUPS: Array[String] = ["Getting around", "Work", "Fighting", "Food and health", "Town life", "Fun and games"]

## Each entry: {id, group, title, text, stat (StringName or &""), need (float), planned (bool)}.
var entries: Array[Dictionary] = []
## id -> true for everything unlocked, and the ones whose NEW tag has not been seen yet.
var _unlocked: Dictionary = {}
var _new: Dictionary = {}
var _by_stat: Dictionary = {}


func _ready() -> void:
	_define_all()
	for entry in entries:
		if entry.stat != &"":
			if not _by_stat.has(entry.stat):
				_by_stat[entry.stat] = []
			_by_stat[entry.stat].append(entry)


func _add(group: String, id: StringName, title: String, text: String, stat: StringName = &"", need: float = 1.0, planned: bool = false) -> void:
	entries.append({"id": id, "group": group, "title": title, "text": text, "stat": stat, "need": need, "planned": planned})


func _define_all() -> void:
	var g := GROUPS
	# Getting around
	_add(g[0], &"drive_car", "Behind the wheel", "Drive a car.", &"car_drives")
	_add(g[0], &"drive_ambulance", "Sirens on", "Drive the ambulance.", &"ambulance_drives")
	_add(g[0], &"ride_bike", "Two wheels", "Ride a bicycle.", &"bike_rides")
	_add(g[0], &"bike_boost", "Pedal to the metal", "Ride a bicycle flat out.", &"bike_boosts")
	_add(g[0], &"ride_skate", "Board meeting", "Ride a skateboard.", &"skate_rides")
	_add(g[0], &"skate_ollie", "Pop it", "Jump with a skateboard.", &"ollies")
	_add(g[0], &"swim", "Sink or swim", "Wade into a lake.", &"swims")
	_add(g[0], &"sit", "Take a seat", "Sit down on a bench or a chair.", &"sits")
	_add(g[0], &"smash_10", "Road hazard", "Knock over ten things with a car.", &"props_smashed", 10.0)
	# Work
	_add(g[1], &"first_order", "First day on the job", "Pack an order correctly.", &"orders_correct")
	_add(g[1], &"orders_25", "Warehouse regular", "Pack 25 orders correctly.", &"orders_correct", 25.0)
	_add(g[1], &"wrong_order", "Close enough", "Pack an order wrong.", &"orders_wrong")
	_add(g[1], &"multiplier", "On a streak", "Push your pay multiplier to x2.", &"best_multiplier", 2.0)
	_add(g[1], &"best_employee", "Employee of the day", "Be the best employee of a day.", &"best_employee_days")
	_add(g[1], &"load_truck", "Heavy lifting", "Load a truck.", &"trucks_loaded")
	_add(g[1], &"caught", "Busted", "Get caught by a supervisor.", &"times_caught")
	_add(g[1], &"tired", "Running on fumes", "Stay up until you are tired.", &"times_tired")
	_add_event_entries()
	# Fighting
	_add(g[2], &"punch", "Hands up", "Punch someone.", &"punches_landed")
	_add(g[2], &"knockdown", "Heavy hitter", "Knock someone down.", &"knockdowns")
	_add(g[2], &"knockout", "Down for the count", "Win a fight.", &"fights_won")
	_add(g[2], &"bat", "Batter up", "Hurt someone with a baseball bat.", &"bat_hits")
	# Food and health
	_add(g[3], &"eat", "Bon appetit", "Eat something.", &"meals_eaten")
	_add(g[3], &"full_plate", "Well fed", "Have three meals working at the same time.", &"full_meals")
	_add(g[3], &"diner", "Order up", "Buy a meal at the Waffle Diner.", &"diner_meals")
	_add(g[3], &"bakery", "Fresh from the oven", "Buy something at the bakery.", &"bakery_buys")
	_add(g[3], &"medicine", "Doctor's orders", "Take medicine.", &"medicine_taken")
	_add(g[3], &"treated", "Patched up", "Get treated at the clinic.", &"treatments")
	_add(g[3], &"sleep", "Sweet dreams", "Sleep in your own bed.", &"nights_slept")
	# Town life
	_add(g[4], &"talk", "Small talk", "Talk to someone.", &"talks")
	_add(g[4], &"talk_10", "Local", "Have ten conversations.", &"talks", 10.0)
	_add(g[4], &"shop", "Retail therapy", "Buy something in a shop.", &"shop_purchases")
	_add(g[4], &"furniture", "Home improvement", "Buy a piece of furniture for your home.", &"furniture_bought")
	_add(g[4], &"furniture_5", "Interior designer", "Buy five pieces of furniture.", &"furniture_bought", 5.0)
	_add(g[4], &"glasses", "Four eyes", "Put on a pair of glasses.", &"glasses_worn")
	_add(g[4], &"atm", "Cash point", "Use the cash machine.", &"atm_uses")
	_add(g[4], &"fish", "Gone fishing", "Pull something out of a lake.", &"trash_fished")
	_add(g[4], &"recycle", "Clean-up crew", "Hand in something you fished out.", &"trash_handed_in")
	_add(g[4], &"real_fish", "The big one", "Catch a fish longer than two metres.", &"biggest_fish", 2.0)
	# Fun and games
	_add(g[5], &"cool_kid", "Cool kid", "Win a tournament at the Cool Kids event.", &"tourneys_won")
	_add(g[5], &"old_dog", "New tricks", "Learn every move the guest skater teaches.", &"tricks_learned", 4.0)
	_add(g[5], &"gamble", "Feeling lucky", "Place a bet.", &"gambles")
	_add(g[5], &"gamble_win", "Beginner's luck", "Win a bet.", &"gambled_won")
	_add(g[5], &"dance", "Cut a rug", "Dance.", &"", 1.0, true)
	_add(g[5], &"minigolf", "Hole in one", "Play minigolf.", &"", 1.0, true)


## One entry per event in data/events/ (the boss's special days): deliver an order while it is on.
func _add_event_entries() -> void:
	var folder := "res://data/events/"
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	var names := dir.get_files()
	names.sort()
	for file in names:
		var path := folder + file.trim_suffix(".remap")
		if not path.ends_with(".tres"):
			continue
		var event := load(path) as EventData
		if event != null:
			_add(GROUPS[1], StringName("event_" + String(event.id)), event.title,
					"Pack an order on a day with this event.", event_stat(event.id))


## The counter that counts orders packed on a day with this event.
static func event_stat(event_id: StringName) -> StringName:
	return StringName("event_orders_" + String(event_id))


## Stats calls this after every counter change.
func on_stat(key: StringName) -> void:
	if not _by_stat.has(key):
		return
	var value := Stats.get_value(key)
	for entry: Dictionary in _by_stat[key]:
		if value >= entry.need:
			unlock(entry.id)


## Unlocks an entry that is not driven by a counter (or that you want to give right now).
func unlock(id: StringName) -> void:
	if _unlocked.has(id):
		return
	_unlocked[id] = true
	_new[id] = true
	unlocked.emit(id)
	changed.emit()


func is_unlocked(id: StringName) -> bool:
	return _unlocked.has(id)


func is_new(id: StringName) -> bool:
	return _new.has(id)


func has_unseen() -> bool:
	return not _new.is_empty()


## The phone's app was opened: the NEW tags go away.
func mark_seen() -> void:
	if _new.is_empty():
		return
	_new.clear()
	changed.emit()


func get_unlocked_count() -> int:
	return _unlocked.size()


## How many entries the game can actually do today (the planned ones are not counted).
func get_available_count() -> int:
	return entries.filter(func(entry: Dictionary) -> bool: return not entry.planned).size()


## How far along an entry is, as "3 / 10" (empty for an entry that is simply done or not done).
func get_progress_text(entry: Dictionary) -> String:
	if entry.need <= 1.0 or entry.stat == &"" or is_unlocked(entry.id):
		return ""
	return "%d / %d" % [mini(int(Stats.get_value(entry.stat)), int(entry.need)), int(entry.need)]


func reset() -> void:
	_unlocked.clear()
	_new.clear()
	changed.emit()


func get_save_data() -> Dictionary:
	return {"unlocked": _unlocked.keys().map(func(id: StringName) -> String: return String(id)),
			"new": _new.keys().map(func(id: StringName) -> String: return String(id))}


## Call after Stats.load_save_data(): what the counters already reached counts too.
func load_save_data(data: Dictionary) -> void:
	_unlocked.clear()
	_new.clear()
	for id in data.get("unlocked", []):
		_unlocked[&"tired" if id == "pass_out" else StringName(id)] = true   # (older saves: "pass_out")
	for id in data.get("new", []):
		_new[StringName(id)] = true
	for key in _by_stat:
		on_stat(key)
	changed.emit()
