class_name PizzaCook
extends Talker
## Mario at the pizzeria: gives the pizza delivery job. A bicycle waits in front of the place. You get an order (a person in town and
## a time that grows with the distance) and the pizza in its box. The BOX has to get there: put it down or throw it, and when it lies in
## front of the customer's door (the ring of the beacon: the `DeliverySpot` marker of the house's scene) it is delivered. Then
## go back to Mario: he pays you and has the next order.
##
## Pay: a base price from the distance. Every second LATE takes 1 % of the base price off; every second EARLY adds 1 % as a tip.
## What it comes to is fixed when the box lands. While an order is on, a DeliveryGuide shows the clock and what it pays right now.
## The job is saved with the game (get_save_data): the order you are out with, or the pay that still waits for you.

enum Stage { IDLE, DELIVERING, RETURNING }

const BIKE_SCENE := "res://scenes/props/bike.tscn"
const BIKE_ID := &"pizza_bike"
const BOX_ITEM := "res://data/items/pizza_box.tres"
## What he brings to your door when you call him (his pizza, in its box; not the BOX_ITEM of the job).
const HOME_ITEM := "res://data/items/pizza_order.tres"
const FAIL_SECONDS := 100.0    ## this long late the pay is down to nothing: the pizza is gone and the order is failed
const BIKE_SPEED := 5.2        ## the pace the time limit is worked out with (m/s), a bit under the real thing
const EXTRA_SECONDS := 25.0    ## time to get on the bike and find the door
const LAND_DISTANCE := 1.6      ## the box counts this close to the middle of the ring (which is 1.3 m wide)...
const LAND_HEIGHT := 1.0        ## ...and not more than this above or below it (on the canopy over the door is not at the door)
const LOOK_EVERY := 0.2         ## seconds between two looks for the box
const NEAREST := 60.0           ## how far away the customers live (m)
const FURTHEST := 330.0

@export var bike_spot_path: NodePath = ^"../PizzaBikeSpot"

## The contact you call to get him (see Phone._call).
var phone_id: StringName = &"mario"
var stage: Stage = Stage.IDLE
var _target: Vector3 = Vector3.ZERO    # in front of the customer's door
var _target_name: String = ""
var _base: int = 0
var _time_left: float = 0.0
var _bike: Vehicle = null
var _tick: float = 0.0
var _streak: int = 0
var _guide: DeliveryGuide = null
var _pay_now: int = 0
var _owed: int = 0             # delivered: what Mario has for you when you are back
var _look_in: float = 0.0
var _schedule: ShopSchedule = null
var _still_box: WorldItem = null    # lay still at the door at the last look


func _ready() -> void:
	super._ready()
	add_to_group("pizza_cook")
	add_to_group("phone_lines")
	_guide = DeliveryGuide.new()
	add_child(_guide)
	_join_the_pizzeria.call_deferred()
	_go_on_from_save()


## He stands in the world scene, not in the pizzeria's: the pizzeria's opening hours still send him home (see ShopSchedule).
func _join_the_pizzeria() -> void:
	var best: ShopSchedule = null
	var best_distance := 25.0
	for node in get_tree().get_nodes_in_group("shop_schedules"):
		var schedule := node as ShopSchedule
		var building := schedule.get_parent() as Node3D if schedule != null else null
		if building != null and building.global_position.distance_to(global_position) < best_distance:
			best_distance = building.global_position.distance_to(global_position)
			best = schedule
	if best != null:
		_schedule = best
		best.adopt(self)


## He does not close up while you are out with a pizza or have money to come (see ShopSchedule).
func is_waiting() -> bool:
	return stage == Stage.DELIVERING or _owed > 0


## The first time you talk he is after a driver, and gives you his number. Back from a delivery he pays you.
func _greet(player: Player, dialogue: DialogueBox) -> void:
	if _owed > 0:
		_pay_out()
		await dialogue.say(person_name, ["Good job, kid. Here's your money.", "Back already? This is yours.", "Another happy customer. Here you go."][_streak % 3])
		return
	if Contacts.has(&"mario"):
		await super._greet(player, dialogue)
		return
	await dialogue.say(person_name, "Hey, you got legs? I'm looking for a delivery driver.")
	if not dialogue.is_open:
		return
	await dialogue.say(person_name, "Here, take my number. When I need an extra hand, I'll get in touch.")
	Contacts.add(&"mario")


func _extra_answers(player: Player, dialogue: DialogueBox) -> Array[Dictionary]:
	var answers: Array[Dictionary] = []
	match stage:
		Stage.IDLE:
			answers.append({"text": "I'll deliver some pizzas.", "run": func() -> void: await _give_order(player, dialogue, true)})
		Stage.RETURNING:
			answers.append({"text": "Another order, please.", "run": func() -> void: await _give_order(player, dialogue, false)})
			answers.append({"text": "That's enough pizza for today.", "run": func() -> void: await _finish(player, dialogue, "Fair enough. Thanks for the legwork!")})
		Stage.DELIVERING:
			answers.append({"text": "Where was this one going?", "run": func() -> void: await dialogue.say(person_name, "%s, you have about %s left." % [_target_name, _clock(_time_left)])})
			answers.append({"text": "Forget this order.", "run": func() -> void: await _finish(player, dialogue, "No problem. I'll eat it myself.")})
	return answers


func _give_order(player: Player, dialogue: DialogueBox, first: bool) -> void:
	if not player.inventory.has_room():
		await dialogue.say(person_name, "Your hands are full, kid.")
		return
	if not _pick_destination():
		await dialogue.say(person_name, "Nobody wants a pizza right now. Odd.")
		return
	_make_bike(player)
	player.inventory.add(InventoryEntry.make_item(load(BOX_ITEM) as ItemData, null))      # the closed pizza box
	stage = Stage.DELIVERING
	_guide.show_order(_target)
	if first:
		await dialogue.say(person_name, "Great! The bike out front is yours. Hot pizza, fast delivery.")
	await dialogue.say(person_name, "Order for %s. Make it quick." % _target_name)
	_update_quest()
	_end_conversation = true


## A person of the town and the time for the trip.
func _pick_destination() -> bool:
	var folk := get_tree().current_scene.get_node_or_null("TownFolk") as TownFolk
	var customer := folk.pick_customer(global_position, NEAREST, FURTHEST) if folk != null else {}
	if customer.is_empty():
		return false
	_target = _on_the_floor(customer.door)
	_target_name = customer.name
	var distance := _flat_distance(global_position, _target)
	_base = roundi(10.0 + distance * 0.1)
	_time_left = distance * 1.35 / BIKE_SPEED + EXTRA_SECONDS
	_pay_now = _pay_for(_time_left)
	return true


## The marker at the door, on what really lies there: some doors have a raised pavement in front of them.
func _on_the_floor(spot: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 0.35, spot + Vector3.DOWN, WorldItem.SOLID_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position if not hit.is_empty() else spot


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The bicycle in front of the pizzeria (a new one when the old one was left far away).
func _make_bike(player: Player) -> void:
	var spot := get_node_or_null(bike_spot_path) as Node3D
	if spot == null:
		return
	if not is_instance_valid(_bike):   # (the one the save put back where you left it: see SaveGame)
		for vehicle: Vehicle in get_tree().get_nodes_in_group("vehicles"):
			if vehicle.vehicle_id == BIKE_ID:
				_bike = vehicle
	if is_instance_valid(_bike) and (_bike.global_position.distance_to(spot.global_position) < 40.0 or _bike.rider != null):
		return
	if is_instance_valid(_bike):
		_bike.queue_free()
	_bike = (load(BIKE_SCENE) as PackedScene).instantiate() as Vehicle
	_bike.transient = true
	_bike.vehicle_id = BIKE_ID
	get_tree().current_scene.add_child(_bike)
	_bike.global_transform = spot.global_transform


func _finish(player: Player, dialogue: DialogueBox, line: String) -> void:
	_end_order(player)
	await dialogue.say(person_name, line)
	_end_conversation = true


## The order is over (given up, failed or the last one done): the box is gone, from your hands or from where it lies, and so are the guide and the beacon.
func _end_order(player: Player) -> void:
	stage = Stage.IDLE
	_guide.hide_guide()
	_take_box(player)
	for box in _loose_boxes():
		box.queue_free()
	Quests.complete(&"pizza")


## Where the pizza box is in the hotbar (-1 = not there).
func _box_slot(player: Player) -> int:
	for i in player.inventory.size():
		var entry := player.inventory.slots[i]
		if entry != null and entry.kind == InventoryEntry.Kind.ITEM and entry.item != null and entry.item.id == &"pizza_box":
			return i
	return -1


## Takes the box out of your hands; true if it was there.
func _take_box(player: Player) -> bool:
	var slot := _box_slot(player)
	if slot < 0:
		return false
	player.inventory.remove_at(slot)
	return true


## The pizza boxes that lie about in the town.
func _loose_boxes() -> Array[WorldItem]:
	var boxes: Array[WorldItem] = []
	for node in get_tree().get_nodes_in_group("world_items"):
		var thing := node as WorldItem
		if thing != null and thing.item != null and thing.item.id == &"pizza_box" and not thing.is_queued_for_deletion():
			boxes.append(thing)
	return boxes


# ---------------------------------------------------------------------------------------------------- on the phone
## You call him from the Contacts app: he takes an order, and the pizza is at your door at once (paid from the bank).
func take_call(player: Player) -> void:
	var dialogue := player.hud.dialogue
	dialogue.begin(null, player, bubble_style)
	await _phone_talk(dialogue)
	dialogue.end()


func _phone_talk(dialogue: DialogueBox) -> void:
	if _schedule != null and not _schedule.is_open():
		await dialogue.say(person_name, "Kid, the oven's cold. We open %s." % _schedule.get_hours().describe())
		return
	var pizza := load(HOME_ITEM) as ItemData
	var pick := await dialogue.ask(person_name, "Mario's! What can I get you?", ["One pizza, please. ($%d)" % pizza.price, "Nothing, wrong button."])
	if pick < 0:
		return
	if pick == 1:
		await dialogue.say(person_name, "Happens to the best of us.")
		return
	var spot := get_tree().get_first_node_in_group("home_doorstep") as Node3D
	if spot == null:
		return
	if not GameState.spend_money(pizza.price):
		await dialogue.say(person_name, "Your card says no, kid. Call me on payday.")
		return
	Stats.add(&"shop_purchases")
	_bring_home(pizza, spot)
	await dialogue.say(person_name, "Done. Open your door.")


## The pizza lies in front of your door, and somebody knocks.
func _bring_home(pizza: ItemData, spot: Node3D) -> void:
	var about := Vector3(randf_range(-0.05, 0.05), 0.0, randf_range(-0.05, 0.05))
	WorldItem.spawn_loose(pizza, get_tree().current_scene, spot.global_position + about)
	Cues.at(spot, &"door_knock", 4.0)


# ---------------------------------------------------------------------------------------------------- the ride
func _process(delta: float) -> void:
	if stage != Stage.DELIVERING:
		return
	var player := get_tree().get_first_node_in_group("players") as Player
	if player == null:
		return
	_time_left -= delta
	_tick -= delta
	if _tick <= 0.0:                          # the pay changes once a second (a whole second early / late)
		_tick = 1.0
		_pay_now = _pay_for(_time_left)
	_guide.update_order(_time_left, _pay_now)
	if _time_left <= -FAIL_SECONDS:                  # the pay is down to nothing: the pizza is gone
		_fail(player)
		return
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOK_EVERY
		_look_for_box()


## Does the box lie in front of the door? (still at two looks in a row: one that slides past does not count)
func _look_for_box() -> void:
	var before := _still_box
	_still_box = null
	for box in _loose_boxes():
		if box.linear_velocity.length() < 0.4 and _flat_distance(box.global_position, _target) <= LAND_DISTANCE \
				and absf(box.global_position.y - _target.y) <= LAND_HEIGHT:
			_still_box = box
			if box == before:
				_deliver(box)
			return


## It is there: what it pays is fixed (the base price, minus 1 % per second late or plus 1 % per second early), and waits at Mario's.
func _deliver(box: WorldItem) -> void:
	_still_box = null
	box.take_in()
	_owed = _pay_for(_time_left)
	Stats.add(&"pizzas_delivered")
	Cues.play(self, &"pizza_delivered", -6.0)
	stage = Stage.RETURNING
	_streak += 1
	_show_way_back()
	Quests.add(&"pizza", "Back to the pizzeria", "")


func _show_way_back() -> void:
	_guide.show_return(global_position + global_transform.basis.z * 1.5, _owed)


## Back at Mario's: he pays what you earned.
func _pay_out() -> void:
	GameState.add_money(_owed)
	Cues.play(self, &"coin", -6.0)
	_owed = 0
	_guide.hide_guide()
	Quests.complete(&"pizza")


## 100 seconds late: the box is taken out of your hands and the order is over (Mario has the next one when you come back).
func _fail(player: Player) -> void:
	_end_order(player)
	Cues.play(self, &"pizza_failed", -4.0)


## What the order pays handed over with `time_left` seconds on the clock: the base price, 1 % less per second late,
## 1 % more per second early (negative time = late).
func _pay_for(time_left: float) -> int:
	return maxi(1, roundi(_base * maxf(1.0 + int(time_left) * 0.01, 0.0)))


func _update_quest() -> void:
	Quests.add(&"pizza", "Pizza for %s" % _target_name, "")


func _clock(seconds: float) -> String:
	var whole := maxi(0, int(seconds))
	return "%d:%02d" % [whole / 60, whole % 60]


# ---------------------------------------------------------------------------------------------------- saving
## The order you are out with, or the pay that waits for you ({} = neither). The box itself is saved like any other thing.
func get_save_data() -> Dictionary:
	if not is_waiting():
		return {}
	return {"stage": int(stage), "at": [_target.x, _target.y, _target.z], "name": _target_name, "base": _base, "time": _time_left, "owed": _owed, "streak": _streak}


## A loaded game: on with the order it was saved in (once the world is there).
func _go_on_from_save() -> void:
	var data := SaveGame.take_pending_pizza()
	while get_tree().current_scene == null or not get_tree().current_scene.is_ancestor_of(self):
		await get_tree().process_frame
	await get_tree().process_frame
	var player := get_tree().get_first_node_in_group("players") as Player
	var at: Array = data.get("at", [])
	if at.size() != 3:
		if Quests.has(&"pizza") and player != null and stage == Stage.IDLE:   # (an order from a save that did not keep it)
			_end_order(player)
		return
	_target = Vector3(float(at[0]), float(at[1]), float(at[2]))
	_target_name = str(data.get("name", ""))
	_base = int(data.get("base", 10))
	_time_left = float(data.get("time", 0.0))
	_owed = int(data.get("owed", 0))
	_streak = int(data.get("streak", 0))
	if _owed > 0:
		stage = Stage.RETURNING
		_show_way_back()
	else:
		stage = Stage.DELIVERING
		_guide.show_order(_target)
