class_name ShopSchedule
extends Node
## The opening hours of a shop: a child node of the building's scene (the building is this node's parent). Outside the hours the
## front door is locked (it says so once you have tried it, like any locked door: see SwingDoor) and whoever keeps the shop has gone
## home: they are not there, so there is nobody to talk to. At opening time the door unlocks and they are back. Whoever is
## inside when it is closing time can walk out (a locked door always opens from the inside) and the shop closes behind them.
## The clock is GameState's (weekday and hour); a shop with no schedule is always open (the clinic, the police and fire stations).
##
## Weekdays: 0 = Monday ... 6 = Sunday. `open_to` smaller than `open_from` means "until the small hours of the next day" (the pub).

@export var open_days: Array[int] = [0, 1, 2, 3, 4, 5]
@export var open_from: float = 9.0
@export var open_to: float = 18.0
## The shop door, from the building.
@export var door_path: NodePath = ^"Walls/FrontDoor"

var _hours: OpeningHours
var _door: SwingDoor = null
var _keepers: Array[Node3D] = []
var _open: bool = true
var _look_in: float = randf() * 0.5
var _held_open: bool = false


func _ready() -> void:
	add_to_group("shop_schedules")
	_hours = OpeningHours.make(open_days, open_from, open_to)
	var building := get_parent()
	_door = building.get_node_or_null(door_path) as SwingDoor
	for node in building.find_children("*", "", true, false):
		if node is Talker:
			_keepers.append(node as Node3D)
	if _door != null:
		_door.inside_point = (building as Node3D).global_position   # (the middle of the building is on the inside of its front door)
		_door.locked_text = "Closed, opens %s" % _hours.describe()
	_open = true
	_apply(_hours.is_open_now())
	set_process(true)


func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = 0.5
	if _held_open:
		return
	var want := _hours.is_open_now() or _keeper_waits()
	if want == _open:
		return
	if not want and _someone_inside():
		return   # (the door stays unlocked until they have left)
	_apply(want)


func is_open() -> bool:
	return _open


## A cutscene wants the keeper there whatever the hour (the opening of a new game, at 08:00, in the pharmacy that opens at 9).
## Let go again and the hours decide at once.
func hold_open(on: bool) -> void:
	_held_open = on
	_apply(true if on else _hours.is_open_now())


## A keeper who is not part of the building's scene (Mario stands in the world scene): he goes home with the others.
func adopt(keeper: Node3D) -> void:
	if keeper in _keepers:
		return
	_keepers.append(keeper)
	keeper.visible = _open
	keeper.process_mode = Node.PROCESS_MODE_INHERIT if _open else Node.PROCESS_MODE_DISABLED


func get_hours() -> OpeningHours:
	return _hours


## Opens or closes up: the door's lock and the keepers.
func _apply(open: bool) -> void:
	_open = open
	if _door != null:
		_door.locked = not open
		if not open:
			_door.set_open_even_locked(false)
	for keeper in _keepers:
		if is_instance_valid(keeper):
			keeper.visible = open
			keeper.process_mode = Node.PROCESS_MODE_INHERIT if open else Node.PROCESS_MODE_DISABLED


## A keeper who is still waiting for you (Mario, while you are out with a pizza or have your pay to come) keeps the shop open.
func _keeper_waits() -> bool:
	return _keepers.any(func(keeper: Node3D) -> bool: return is_instance_valid(keeper) and keeper.has_method(&"is_waiting") and keeper.call(&"is_waiting"))


## The player is in the shop (the middle side of the door, and near).
func _someone_inside() -> bool:
	var player := get_tree().get_first_node_in_group("players") as Node3D
	if player == null or _door == null:
		return false
	var building := get_parent() as Node3D
	return player.global_position.distance_to(building.global_position) < 13.0 and _door.is_inside(player.global_position)
