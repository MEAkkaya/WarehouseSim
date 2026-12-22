extends Node
## Saving and loading the game, registered as an AUTOLOAD named "SaveGame".
##
## ONE save slot (user://savegame.json) plus a BACKUP of the previous good save
## (user://savegame.bak). A save is written to a temp file first and only then replaces
## the real one, and the old file is copied to the backup only if it is still readable -
## so a crash while saving, or a damaged file, never costs more than the last few seconds.
## Loading falls back to the backup when the main file cannot be read.
##
## What is saved: the bank, health, energy, the date, the furniture you own, a ban,
## the Stats - and where you stand (position, which way you look), your hotbar and where
## your vehicles are.
##
## THE WAREHOUSE IS NOT SAVED. If you are inside it (clocked in, or in its lobby), you are
## saved as CLOCKED OUT: standing in front of the warehouse, with an empty hotbar (leaving
## drops everything anyway; only a vehicle in your pocket stays). Closing the game while inside asks first, then clocks you out
## (paying the shift as usual). A crash during a shift loses that shift's unpaid earnings.
##
## The game saves by itself: a second after money changes, when a shift ends, at midnight,
## every 30 seconds and when the window is closed - only while a game is running (`active`,
## set by the main menu), not while the main menu is showing.

const PATH := "user://savegame.json"
const BACKUP_PATH := "user://savegame.bak"
const TEMP_PATH := "user://savegame.tmp"
const VERSION := 1
## Bumped when buildings or roads move: an older save keeps your things but not the places you and the vehicles stood.
const LAYOUT := 2

## True while a game is running (set by the main menu when a game starts). While it is
## true the game window asks us before closing (see _notification).
var active: bool = false:
	set(value):
		active = value
		if is_inside_tree():
			get_tree().auto_accept_quit = not value

## True from "New Game" until the world has started: the player wakes up in front of the mirror at home and makes the
## character there (see CharacterCreator.begin_new_game).
var new_game: bool = false
## The player's saved position and hotbar, waiting for the Player node of the world scene
## to pick them up (Player._ready calls take_pending_player()).
var pending_player: Dictionary = {}
## Saved vehicle places ({id: [x, y, z, yaw]}), waiting for the vehicles of the world scene (Vehicle._ready).
var pending_vehicles: Dictionary = {}
## The vehicles you can pocket (the skateboard): [{item, at: [x, y, z, yaw]}] of those left in the world, waiting to be
## put there (see restore_item_vehicles). null = nothing to restore: they stay as the world scene has them.
var pending_item_vehicles: Variant = null

var _timer: Timer
var _quit_dialog: ConfirmationDialog = null


func _ready() -> void:
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = 1.0
	_timer.timeout.connect(save)
	add_child(_timer)
	var periodic := Timer.new()
	periodic.wait_time = 30.0
	periodic.autostart = true
	periodic.timeout.connect(save)
	add_child(periodic)
	GameState.bank_changed.connect(func(_b: int) -> void: _queue_save())
	GameState.day_started.connect(func(_d: int) -> void: _queue_save())
	GameState.shift_changed.connect(func(on: bool) -> void:
		if not on:
			_queue_save())
	get_tree().auto_accept_quit = not active


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST or not active:
		return
	if _in_warehouse():
		_ask_before_quitting()
	else:
		save()
		get_tree().quit()


func _queue_save() -> void:
	if active and _timer.is_stopped():
		_timer.start()


# ---- Closing the game inside the warehouse ---------------------------------------------

func _in_warehouse() -> bool:
	var site := get_tree().get_first_node_in_group("warehouse_site") as WarehouseSite
	return GameState.on_shift or (site != null and site.is_open())


func _ask_before_quitting() -> void:
	if _quit_dialog == null:
		_quit_dialog = ConfirmationDialog.new()
		_quit_dialog.title = "Leave the game?"
		_quit_dialog.dialog_text = "You are in the warehouse.\n\nIf you quit now you are saved as CLOCKED OUT " \
				+ "(your shift is paid), and when you load the game again you will appear in front of the warehouse."
		_quit_dialog.ok_button_text = "Clock out and quit"
		_quit_dialog.cancel_button_text = "Stay"
		_quit_dialog.confirmed.connect(_check_out_and_quit)
		add_child(_quit_dialog)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_quit_dialog.popup_centered()


func _check_out_and_quit() -> void:
	var player := get_tree().get_first_node_in_group("players") as Player
	if player != null:
		player.drop_everything()
	GameState.clock_out()  # pays the shift, like walking out would
	save()
	get_tree().quit()


## Leaves to the main menu (the phone's Main Menu app): like quitting inside the warehouse, you
## are clocked out first (the shift is paid), then the game is saved.
func exit_to_main_menu() -> void:
	var player := get_tree().get_first_node_in_group("players") as Player
	if _in_warehouse():
		if player != null:
			player.drop_everything()
		GameState.clock_out()
	save()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")


# ---- Reading ---------------------------------------------------------------------------

func has_save() -> bool:
	return not _read().is_empty()


## A short description of the save for the menu ("Fri, $1,200"), or "" without a save.
func describe() -> String:
	var data := _read()
	if data.is_empty():
		return ""
	var game: Dictionary = data.get("game", {})
	var weekday := (int(game.get("day", 1)) - 1 + GameState.START_WEEKDAY) % 7
	return "%s, $%d" % [GameState.WEEKDAYS[weekday], int(game.get("bank", 0))]


## Starts from the file: call GameState.reset() first (the menu does). False = no
## usable save (neither the main file nor the backup).
func load_game() -> bool:
	var data := _read()
	if data.is_empty():
		return false
	GameState.load_save_data(data.get("game", {}))
	Weather.load_save_data(data.get("weather", {}))
	Career.load_save_data(data.get("career", {}))
	Stats.load_save_data(data.get("stats", {}))
	Achievements.load_save_data(data.get("achievements", {}))
	Garage.load_save_data(data.get("garage", {}))
	Quests.load_save_data(data.get("quests", []))
	Messages.load_save_data(data.get("messages", {}))
	Contacts.load_save_data(data.get("contacts", {}))
	CoolKids.load_save_data(data.get("coolkids", {}))
	HomeStorage.load_save_data(data.get("storage", []))
	CharacterRegistry.load_save_data(data.get("characters", {}))
	pending_player = data.get("player", {})
	pending_vehicles = data.get("vehicles", {})
	var pocketable: Variant = data.get("item_vehicles")
	if int(data.get("layout", 1)) < LAYOUT:
		pending_player.erase("position")
		pending_vehicles = {}
		pocketable = null
	pending_item_vehicles = pocketable if pocketable is Array else null
	return true


## The Player calls this when the world starts: is this a new game that still has to make its character? (once)
func take_new_game() -> bool:
	var was := new_game
	new_game = false
	return was


## The Player calls this when the world starts: its saved position and hotbar (once).
func take_pending_player() -> Dictionary:
	var data := pending_player
	pending_player = {}
	var at: Array = data.get("position", [])
	if at.size() == 3 and _in_the_warehouse_walls(float(at[0]), float(at[2])):
		data["position"] = [0.0, 0.1, 17.0]   # (saved before the building grew over that spot: stand at the door)
	return data


## Each vehicle calls this when the world starts: where it was left (once; [] = its place in the scene).
func take_pending_vehicle(id: StringName) -> Array:
	var data: Variant = pending_vehicles.get(String(id), [])
	pending_vehicles.erase(String(id))
	if data is Array and data.size() >= 3 and _in_the_warehouse_walls(float(data[0]), float(data[2])):
		return []   # (it would be inside the building: back to its place in the scene)
	return data if data is Array else []


func _in_the_warehouse_walls(x: float, z: float) -> bool:
	return WarehouseLayout.BUILDING.grow(0.5).has_point(Vector2(x, z))


## The Player asks for this once the world is ready: makes the pocketable vehicles the save lists. (The ones in the
## world scene took themselves away: see Vehicle._ready.)
func restore_item_vehicles(world: Node) -> void:
	if pending_item_vehicles == null or not is_instance_valid(world):
		return
	var list: Array = pending_item_vehicles
	pending_item_vehicles = null
	for saved: Dictionary in list:
		var item := find_item(str(saved.get("item", "")))
		var at: Array = saved.get("at", [])
		if item != null and item.vehicle_scene != "" and at.size() == 4:
			Vehicle.spawn_from_item(item, world, Vector3(float(at[0]), float(at[1]), float(at[2])), float(at[3]))


## The main file if it is readable, otherwise the backup, otherwise {}.
func _read() -> Dictionary:
	var data := _read_file(PATH)
	if data.is_empty():
		data = _read_file(BACKUP_PATH)
	return data


func _read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	# (A JSON instance reports a broken file as an error code instead of printing errors.)
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	var parsed: Variant = json.data
	if parsed is Dictionary and int(parsed.get("version", 0)) == VERSION \
			and parsed.get("game") is Dictionary and (parsed["game"] as Dictionary).has("bank"):
		return parsed
	return {}


# ---- Writing ---------------------------------------------------------------------------

func save() -> void:
	if not active:
		return
	var data := {
		"version": VERSION,
		"layout": LAYOUT,
		"game": GameState.get_save_data(),
		"career": Career.get_save_data(),
		"weather": Weather.get_save_data(),
		"stats": Stats.get_save_data(),
		"achievements": Achievements.get_save_data(),
		"garage": Garage.get_save_data(),
		"quests": Quests.get_save_data(),
		"messages": Messages.get_save_data(),
		"contacts": Contacts.get_save_data(),
		"coolkids": CoolKids.get_save_data(),
		"storage": HomeStorage.get_save_data(),
		"characters": CharacterRegistry.get_save_data(),
	}
	var player_data := _get_player_data()
	if not player_data.is_empty():
		data["player"] = player_data
	var vehicles := {}
	var pocketable: Array = []
	for node in get_tree().get_nodes_in_group("vehicles"):
		var vehicle := node as Vehicle
		if vehicle.transient:
			continue
		if vehicle.item_id != &"":   # (these come and go: listed, not looked up by name)
			pocketable.append({"item": String(vehicle.item_id), "at": vehicle.get_save_data()})
		else:
			vehicles[String(vehicle.get_save_id())] = vehicle.get_save_data()
	data["vehicles"] = vehicles
	data["item_vehicles"] = pocketable
	_write(JSON.stringify(data, "\t"))


## Temp file first, then the old good file becomes the backup, then the temp file
## becomes the save.
func _write(text: String) -> void:
	var file := FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("SaveGame: could not write %s" % TEMP_PATH)
		return
	file.store_string(text)
	file.close()
	if not _read_file(TEMP_PATH).is_empty():  # never replace a save with a broken one
		if not _read_file(PATH).is_empty():
			DirAccess.copy_absolute(ProjectSettings.globalize_path(PATH), ProjectSettings.globalize_path(BACKUP_PATH))
		if FileAccess.file_exists(PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
		DirAccess.rename_absolute(ProjectSettings.globalize_path(TEMP_PATH), ProjectSettings.globalize_path(PATH))


func delete_save() -> void:
	for path in [PATH, BACKUP_PATH, TEMP_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


# ---- The player ------------------------------------------------------------------------

## Position, look direction and hotbar. Inside the warehouse: in front of its door, with
## nothing in the hotbar (see the top of this file). {} when there is no player (menu).
func _get_player_data() -> Dictionary:
	var player := get_tree().get_first_node_in_group("players") as Player
	if player == null:
		return {}
	var data := {}
	if _in_warehouse():
		var site := get_tree().get_first_node_in_group("warehouse_site") as WarehouseSite
		var front := site.wake_position if site != null else Vector3(0, 0.1, 17)
		data["position"] = [front.x, front.y, front.z]
		data["yaw"] = 0.0
		data["pitch"] = 0.0
		data["inventory"] = _hotbar_ids(player, true)
		data["selected"] = 0
		data["equipment"] = _equipment_ids(player)
		return data
	var stand := player.get_stand_spot()
	if player.vehicle != null:   # (riding: you load standing beside it)
		var beside: Variant = player.vehicle.find_exit_spot(player)
		stand = beside if beside != null else stand + Vector3.UP * 0.1
	data["position"] = [stand.x, stand.y, stand.z]
	data["yaw"] = player._yaw
	data["pitch"] = player._pitch
	data["inventory"] = _hotbar_ids(player, false)
	data["selected"] = player.inventory.selected
	data["equipment"] = _equipment_ids(player)
	return data


## What you wear, as item ids.
func _equipment_ids(player: Player) -> Array:
	var ids: Array = []
	for entry in player.inventory.equipment:
		if entry != null:
			ids.append(String(entry.item.id))
	return ids


## The hotbar as item ids; empty slots stay empty so the layout is kept. (Bills only exist at work.) `own_only`: just
## what is yours and not the job's (a vehicle in your pocket, something to wear).
func _hotbar_ids(player: Player, own_only: bool) -> Array:
	var ids: Array = []
	for entry in player.inventory.slots:
		var keep := entry != null and entry.kind == InventoryEntry.Kind.ITEM and (entry.is_personal() or not own_only)
		ids.append(String(entry.item.id) if keep else "")
	return ids


## The ItemData with this id (see ItemCatalog).
func find_item(id: String) -> ItemData:
	return ItemCatalog.find(id)
