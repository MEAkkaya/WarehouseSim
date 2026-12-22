extends Node
## The phone's contacts, registered as an AUTOLOAD named "Contacts". Nobody is in it at the start: a person gives you
## their number at a chosen moment in a conversation (`Contacts.add(&"mario")`, see PizzaCook). Who there can be is in
## data/contacts/ (ContactData). Some of them text you (through Messages) when you have not helped them for a while.

## A contact was added or looked at (the phone redraws).
signal changed

const FOLDER := "res://data/contacts/"

var _people: Dictionary = {}   ## id -> ContactData: everybody there is
var _known: Dictionary = {}    ## id -> {due: the day they write next, new: not looked at yet}; in the order they were met


func _ready() -> void:
	for file in DirAccess.get_files_at(FOLDER):
		var path := file.trim_suffix(".remap")   # (exported games list resources as "name.tres.remap")
		if path.ends_with(".tres"):
			var data := load(FOLDER + path) as ContactData
			if data != null:
				_people[data.id] = data
	GameState.time_changed.connect(_remind_due)
	Stats.counted.connect(_on_counted)


## Their number goes into the phone (nothing happens if it is there already).
func add(id: StringName) -> void:
	if _known.has(id) or not _people.has(id):
		return
	_known[id] = {"due": _next_due(_people[id]), "new": true}
	changed.emit()


func has(id: StringName) -> bool:
	return _known.has(id)


## Everybody whose number you have.
func get_known() -> Array[ContactData]:
	var list: Array[ContactData] = []
	for id: StringName in _known:
		if _people.has(id):
			list.append(_people[id])
	return list


func has_new() -> bool:
	return _known.values().any(func(entry: Dictionary) -> bool: return entry.new)


func mark_seen() -> void:
	if not has_new():
		return
	for entry: Dictionary in _known.values():
		entry.new = false
	changed.emit()


func reset() -> void:
	_known.clear()
	changed.emit()


func get_save_data() -> Dictionary:
	var data := {}
	for id: StringName in _known:
		data[String(id)] = _known[id]
	return data


func load_save_data(data: Dictionary) -> void:
	_known.clear()
	for id in data:
		_known[StringName(str(id))] = {"due": int(data[id].get("due", 1)), "new": bool(data[id].get("new", false))}
	changed.emit()


func _next_due(person: ContactData) -> int:
	return GameState.day + randi_range(person.reminder_min_days, person.reminder_max_days)


static func _reminder_id(id: StringName) -> StringName:
	return StringName("remind_%s" % id)


## Every in-game minute: somebody who has not heard from you in days writes.
func _remind_due() -> void:
	for id: StringName in _known:
		var person := _people.get(id) as ContactData
		if person == null or person.reminder_stat == &"":
			continue
		var due: int = _known[id].due
		if GameState.day < due or (GameState.day == due and GameState.hour < person.reminder_hour):
			continue
		_known[id].due = _next_due(person)
		Messages.send(_reminder_id(id), person.person_name, person.reminder_text)


## You helped them: the count of days starts again, and their reminder is out of date.
func _on_counted(key: StringName) -> void:
	for id: StringName in _known:
		var person := _people.get(id) as ContactData
		if person != null and person.reminder_stat == key:
			_known[id].due = _next_due(person)
			Messages.dismiss(_reminder_id(id))
