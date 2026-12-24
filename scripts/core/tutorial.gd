extends Node
## Autoload `Tutorial`: the first minutes of a new game, taught by DOING. A card in the top right asks for one thing (look around, walk,
## fetch the key from the wardrobe...); it goes away only when you have done it, and the next one comes. A 3D arrow (Navigation) shows
## where to go when the task is a place. The cards are plain text on purpose: this is the one place the game explains itself.
##
## The stages (a stage can have an OPTIONAL second card that never holds anything up):
##   look -> move -> key (wardrobe) -> unlock (the flat door; the key is used up) -> bike (get on the bicycle outside)
##   -> warehouse (+ optional: open the map). The warehouse gets NO arrow: finding it, and dropping your own pin on the map, is up to you.
## Saved with the game; an old save (no tutorial data) counts as finished, with a plain door (see HomeDoor).
## `Tutorial.hold(&"cinematic", true)` pauses it (the intro and the character creator do).

const KEY_ITEM := "apartment_key"
const POINT := &"tutorial"
const COLOR_ARROW := Color(0.45, 0.9, 0.5)

## The stages in order: each a list of step ids.
const STAGES: Array = [[&"look"], [&"move"], [&"key"], [&"unlock"], [&"bike"], [&"warehouse", &"map"]]
const OPTIONAL: Array[StringName] = [&"map"]
const TITLES := {
	&"look": "Look around",
	&"move": "Walk around",
	&"key": "Get your apartment key",
	&"unlock": "Unlock the door",
	&"bike": "Get on the bicycle",
	&"warehouse": "Go to the warehouse",
	&"map": "Open the map",
}
## What is shown as keys on the card: "@action" is read from the input map, anything else is shown as it is.
const CHIPS := {
	&"look": ["Mouse"],
	&"move": ["@move_forward", "@move_left", "@move_back", "@move_right"],
	&"key": ["@interact"],
	&"unlock": ["@interact"],
	&"bike": ["@interact"],
	&"map": ["@phone", "@map"],
}
const MOVE_ACTIONS: Array[StringName] = [&"move_forward", &"move_left", &"move_back", &"move_right"]
const LOOK_RADIANS := 1.6          ## how far you have to turn your head
const GOLD := Color(1.0, 0.82, 0.3)
const GREEN := Color(0.45, 0.9, 0.5)
const HOME := "Town/Buildings/Apartments/HomeApartment"

## The door of your flat is unlocked (it stays so). Old saves: yes.
var door_unlocked: bool = true
## Leaving the flat needs the key in your hotbar (a new game; old saves: no).
var needs_key: bool = false

var _stage: int = STAGES.size()
var _done: Dictionary = {}          ## the steps of this stage that are done
var _paused: Dictionary = {}
var _cards: Dictionary = {}         ## step id -> {panel, chips: {action: PanelContainer}}
var _built_stage: int = -1
var _next_card_in: float = 0.0
var _look_total: float = 0.0
var _last_look: Vector2 = Vector2.INF
var _moved: Dictionary = {}
var _map_opened: bool = false
var _phone: Phone = null

var _layer: CanvasLayer
var _column: VBoxContainer


func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 6
	add_child(_layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(root)
	_column = VBoxContainer.new()
	_column.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_column.offset_left = -340.0
	_column.offset_right = -22.0
	_column.offset_top = 22.0
	_column.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_theme_constant_override("separation", 8)
	root.add_child(_column)
	_layer.visible = false


# ------------------------------------------------------------------------------------------------ state
## A new game: the key is in the wardrobe, the door is locked until you use it, and the tutorial begins.
func start_new_game() -> void:
	reset()
	needs_key = true
	door_unlocked = false
	_stage = 0
	var key := ItemCatalog.find(KEY_ITEM)
	if key != null:
		HomeStorage.put(key)


## Nothing to teach (the state of a game without a tutorial: old saves).
func reset() -> void:
	needs_key = false
	door_unlocked = true
	_stage = STAGES.size()
	_done.clear()
	_moved.clear()
	_look_total = 0.0
	_last_look = Vector2.INF
	_map_opened = false
	_built_stage = -1
	_clear_cards()
	Navigation.clear_point(POINT)


func is_active() -> bool:
	return _stage < STAGES.size()


## Pauses the tutorial for a reason (the intro, the creator) and lets it go on when every reason is gone.
func hold(reason: StringName, on: bool) -> void:
	if on:
		_paused[reason] = true
	else:
		_paused.erase(reason)


func has_key(player: Player) -> bool:
	if player == null or player.inventory == null:
		return false
	for entry in player.inventory.slots:
		if entry != null and entry.kind == InventoryEntry.Kind.ITEM and String(entry.item.id) == KEY_ITEM:
			return true
	return false


func unlock_door() -> void:
	door_unlocked = true


## The key is used up by the lock: takes it out of the hotbar. False when you don't have it.
func use_key(player: Player) -> bool:
	if player == null or player.inventory == null:
		return false
	for i in player.inventory.slots.size():
		var entry := player.inventory.slots[i]
		if entry != null and entry.kind == InventoryEntry.Kind.ITEM and String(entry.item.id) == KEY_ITEM:
			player.inventory.remove_at(i)
			return true
	return false


func get_save_data() -> Dictionary:
	return {"stage": _stage, "needs_key": needs_key, "door": door_unlocked}


func load_save_data(data: Dictionary) -> void:
	reset()
	if data.is_empty():
		return
	needs_key = bool(data.get("needs_key", false))
	door_unlocked = bool(data.get("door", true))
	_stage = clampi(int(data.get("stage", STAGES.size())), 0, STAGES.size())


# ------------------------------------------------------------------------------------------------ every frame
func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("players") as Player
	var on := player != null and is_active() and _paused.is_empty() and CharacterCreator.active == null
	_layer.visible = on
	if not on:
		_last_look = Vector2.INF
		if Navigation.has_point(POINT):
			Navigation.clear_point(POINT)
		return
	_watch_phone(player)
	if _built_stage != _stage:
		_next_card_in -= delta
		if _next_card_in <= 0.0:
			_build_cards()
		return
	_track(player)
	for id: StringName in STAGES[_stage]:
		if not _done.has(id) and _check(id, player):
			_complete(id)
	_light_keys()
	_point_arrow()
	var needed := 0
	for id: StringName in STAGES[_stage]:
		if not OPTIONAL.has(id) and not _done.has(id):
			needed += 1
	if needed == 0:
		_next_stage()


func _track(player: Player) -> void:
	if player.frozen or player.busy:
		_last_look = Vector2.INF
		return
	var look := Vector2(player.rotation.y, player.head.rotation.x)
	if _last_look != Vector2.INF:
		var turned := (look - _last_look).abs()
		if turned.x < 0.6 and turned.y < 0.6:   # (a jump is a teleport or a cutscene, not you)
			_look_total += turned.x + turned.y
	_last_look = look
	for action in MOVE_ACTIONS:
		if Input.is_action_pressed(action):
			_moved[action] = true


func _check(id: StringName, player: Player) -> bool:
	match id:
		&"look":
			return _look_total >= LOOK_RADIANS
		&"move":
			return _moved.size() >= MOVE_ACTIONS.size()
		&"key":
			return has_key(player)
		&"unlock":
			return door_unlocked
		&"bike":
			return player.vehicle != null and Garage.get_bike_id_of(player.vehicle) != &""
		&"warehouse":
			var site := get_tree().get_first_node_in_group("warehouse_site") as WarehouseSite
			return site != null and site.interior != null
		&"map":
			return _map_opened
	return false


func _complete(id: StringName) -> void:
	_done[id] = true
	var card: Dictionary = _cards.get(id, {})
	if card.is_empty():
		return
	var panel: PanelContainer = card.panel
	var style := panel.get_theme_stylebox("panel") as StyleBoxFlat
	style.border_color = GREEN
	(card.title as Label).add_theme_color_override("font_color", GREEN)
	(card.title as Label).text = "✓  " + String(TITLES[id])
	Cues.play(self, &"tutorial_step", -8.0)
	var tween := create_tween()
	tween.tween_interval(1.1)
	tween.tween_property(panel, "modulate:a", 0.0, 0.4)
	tween.tween_callback(func() -> void:
		if is_instance_valid(panel):
			panel.visible = false)


func _next_stage() -> void:
	_stage += 1
	_done.clear()
	_next_card_in = 1.7     # (the last card fades out first)
	_map_opened = false
	if Navigation.has_point(POINT):
		Navigation.clear_point(POINT)
	if _stage >= STAGES.size():
		_clear_cards.call_deferred()


## The map opened (the phone tells us): only counts while the card is waiting for it.
func _watch_phone(player: Player) -> void:
	if _phone != null and is_instance_valid(_phone):
		return
	_phone = player.hud.phone if player.hud != null else null
	if _phone != null:
		_phone.map_opened.connect(func() -> void: _map_opened = true)


# ------------------------------------------------------------------------------------------------ the arrow
func _target(id: StringName) -> Variant:
	var node: Node3D = null
	match id:
		&"key":
			node = _node(HOME + "/Flat3/Furniture/Wardrobe") as Node3D
		&"unlock":
			node = _node(HOME + "/Doors/Flat3Door") as Node3D
		&"bike":
			node = Garage.get_active_bike()
		# (no arrow to the warehouse on purpose: open the map and drop your own pin)
	return null if node == null else node.global_position


func _point_arrow() -> void:
	for id: StringName in STAGES[_stage]:
		if _done.has(id):
			continue
		var at: Variant = _target(id)
		if at != null:
			if Navigation.get_point(POINT).get("at", Vector3.INF) != at:
				Navigation.set_point(POINT, at, Navigation.Importance.QUEST, COLOR_ARROW, "Tutorial")
			return
	if Navigation.has_point(POINT):
		Navigation.clear_point(POINT)


func _node(path: String) -> Node:
	var scene := get_tree().current_scene
	return scene.get_node_or_null(path) if scene != null else null


# ------------------------------------------------------------------------------------------------ the cards
func _clear_cards() -> void:
	for id in _cards:
		var panel: Control = _cards[id].panel
		if is_instance_valid(panel):
			panel.queue_free()
	_cards.clear()


func _build_cards() -> void:
	_clear_cards()
	_built_stage = _stage
	for id: StringName in STAGES[_stage]:
		_cards[id] = _make_card(id)


func _make_card(id: StringName) -> Dictionary:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.12, 0.88)
	style.set_corner_radius_all(9)
	style.border_width_left = 5
	style.border_color = GOLD
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 12.0
	panel.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)
	var head := _label("OPTIONAL" if OPTIONAL.has(id) else "TUTORIAL", 11, Color(1.0, 0.82, 0.3, 0.85))
	column.add_child(head)
	var title := _label(String(TITLES[id]), 21, Color.WHITE)
	column.add_child(title)
	var chips: Dictionary = {}
	if CHIPS.has(id):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		column.add_child(row)
		for chip: String in CHIPS[id]:
			var action := StringName(chip.substr(1)) if chip.begins_with("@") else &""
			var chip_panel := _chip(_key_name(action) if action != &"" else chip)
			row.add_child(chip_panel)
			if action != &"":
				chips[action] = chip_panel
	_column.add_child(panel)
	panel.modulate.a = 0.0
	create_tween().tween_property(panel, "modulate:a", 1.0, 0.35)
	return {"panel": panel, "title": title, "chips": chips}


func _label(text: String, size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	return label


func _chip(text: String) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.86, 0.87, 0.9)
	style.set_corner_radius_all(5)
	style.border_width_bottom = 3
	style.border_color = Color(0.5, 0.52, 0.58)
	style.content_margin_left = 9.0
	style.content_margin_right = 9.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	chip.add_theme_stylebox_override("panel", style)
	var label := _label(text, 15, Color(0.1, 0.1, 0.14))
	chip.add_child(label)
	return chip


## The movement keys light up as you press them.
func _light_keys() -> void:
	if not _cards.has(&"move"):
		return
	var chips: Dictionary = _cards[&"move"].chips
	for action: StringName in chips:
		var style := (chips[action] as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat
		style.bg_color = Color(0.55, 0.92, 0.6) if _moved.has(action) else Color(0.86, 0.87, 0.9)


## The name of the key bound to an action ("W", "Escape", "E").
func _key_name(action: StringName) -> String:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key := event as InputEventKey
			var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
			var name := OS.get_keycode_string(code)
			return "Esc" if name == "Escape" else name
	return String(action)
