extends Node
## The phone's message inbox, registered as an AUTOLOAD named "Messages". News from people, and every offer of a quest,
## lands here first: the HUD pops it up and the phone's Messages app lists it.
##
## Send one from anywhere with `Messages.send(&"ban", "The Boss", "...")` (the same id replaces the old one). Messages
## that arrive by themselves are resources in data/messages/ (see MessageData). A message with a quest is accepted
## (`accept`), which moves it to the quest log (Quests); a plain one is thrown away once seen (`dismiss`).

## The inbox changed (the phone redraws).
signal changed
## A message just came in (the HUD pops it up).
signal arrived(message: Dictionary)

const FOLDER := "res://data/messages/"
const SAVE_VERSION := 2    ## older saves hold the first trial messages, which are gone

## Newest last. Each: {id: StringName, sender: String, text: String, quest: Dictionary (empty = plain)}.
## A quest is {title, description, stat, count, reward, done}.
var inbox: Array[Dictionary] = []

var _scheduled: Array[MessageData] = []
var _sent: Dictionary = {}     ## ids of the scheduled messages that have arrived already
var _goals: Dictionary = {}    ## quest id -> {stat, target, reward, sender, done}: accepted and not finished


func _ready() -> void:
	for file in (DirAccess.get_files_at(FOLDER) if DirAccess.dir_exists_absolute(FOLDER) else PackedStringArray()):
		var path := file.trim_suffix(".remap")   # (exported games list resources as "name.tres.remap")
		if path.ends_with(".tres"):
			var data := load(FOLDER + path) as MessageData
			if data != null:
				_scheduled.append(data)
	_scheduled.sort_custom(func(a: MessageData, b: MessageData) -> bool:
		return a.from_day < b.from_day or (a.from_day == b.from_day and a.from_hour < b.from_hour))
	GameState.time_changed.connect(_deliver_due)
	Stats.counted.connect(_on_counted)


func send(id: StringName, sender: String, text: String, quest: Dictionary = {}) -> void:
	_remove(id)
	var message := {"id": id, "sender": sender, "text": text, "quest": quest}
	inbox.append(message)
	changed.emit()
	arrived.emit(message)


## Throws a message away (it has been seen, or what it said no longer holds).
func dismiss(id: StringName) -> void:
	if _remove(id):
		changed.emit()


## Takes up the quest a message offers: the message goes, the quest log gets it.
func accept(id: StringName) -> void:
	var message := get_message(id)
	if message.is_empty() or (message.quest as Dictionary).is_empty():
		return
	var quest: Dictionary = message.quest
	var quest_id := StringName("msg_%s" % id)
	if str(quest.get("stat", "")) != "":
		_goals[quest_id] = {"stat": str(quest.stat), "target": Stats.get_value(StringName(str(quest.stat))) + float(quest.get("count", 1)),
				"reward": int(quest.get("reward", 0)), "sender": message.sender, "done": str(quest.get("done", ""))}
	Quests.add(quest_id, str(quest.title), str(quest.get("description", "")))
	dismiss(id)


func get_message(id: StringName) -> Dictionary:
	for message in inbox:
		if message.id == id:
			return message
	return {}


func reset() -> void:
	inbox.clear()
	_sent.clear()
	_goals.clear()
	changed.emit()


func get_save_data() -> Dictionary:
	var messages: Array = []
	for message in inbox:
		messages.append({"id": String(message.id), "sender": message.sender, "text": message.text, "quest": message.quest})
	var goals := {}
	for id in _goals:
		goals[String(id)] = _goals[id]
	return {"version": SAVE_VERSION, "inbox": messages, "sent": _sent.keys().map(func(id: StringName) -> String: return String(id)), "goals": goals}


func load_save_data(data: Dictionary) -> void:
	inbox.clear()
	_sent.clear()
	_goals.clear()
	if not data.is_empty() and int(data.get("version", 1)) < SAVE_VERSION:
		Quests.complete(&"msg_mario_rush")
		Quests.complete(&"msg_finn_window")
		changed.emit()
		return
	for entry in data.get("inbox", []):
		inbox.append({"id": StringName(str(entry.get("id", ""))), "sender": str(entry.get("sender", "")),
				"text": str(entry.get("text", "")), "quest": entry.get("quest", {})})
	for id in data.get("sent", []):
		_sent[StringName(str(id))] = true
	var goals: Dictionary = data.get("goals", {})
	for id in goals:
		_goals[StringName(str(id))] = goals[id]
	changed.emit()


func _remove(id: StringName) -> bool:
	for i in inbox.size():
		if inbox[i].id == id:
			inbox.remove_at(i)
			return true
	return false


## Every in-game minute: the scheduled messages whose time has come.
func _deliver_due() -> void:
	for data in _scheduled:
		if _sent.has(data.id):
			continue
		if GameState.day < data.from_day or (GameState.day == data.from_day and GameState.hour < data.from_hour):
			continue
		_sent[data.id] = true
		var quest := {}
		if data.quest_title != "":
			quest = {"title": data.quest_title, "description": data.quest_description, "stat": String(data.goal_stat),
					"count": data.goal_count, "reward": data.reward, "done": data.done_text}
		send(data.id, data.sender, data.text, quest)


## Something was counted: is an accepted quest done with it?
func _on_counted(key: StringName) -> void:
	for id: StringName in _goals.keys():
		var goal: Dictionary = _goals[id]
		if StringName(str(goal.stat)) != key or Stats.get_value(key) < float(goal.target):
			continue
		_goals.erase(id)
		Quests.complete(id)
		if int(goal.reward) > 0:
			GameState.add_money(int(goal.reward), str(goal.sender))
		if str(goal.done) != "":
			send(StringName("%s_done" % id), str(goal.sender), str(goal.done))
