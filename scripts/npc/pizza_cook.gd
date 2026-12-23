class_name PizzaCook
extends Talker
## Mario at the pizzeria: gives the pizza delivery job. A bicycle waits in front of the place. You get an order (a person in town and
## a time that grows with the distance); ride there before the time is up, then come back for the next one.
##
## Pay: a base price from the distance. Every second LATE takes 1 % of the base price off; every second EARLY adds 1 % as a tip.
## The beacon (a column of light) shows where the pizza goes. While an order is on, a DeliveryGuide shows the clock and what
## it pays right now at the top of the screen, with a 3D arrow that points at the place.

enum Stage { IDLE, DELIVERING, RETURNING }

const BIKE_SCENE := "res://scenes/props/bike.tscn"
const BOX_ITEM := "res://data/items/pizza_box.tres"
const FAIL_SECONDS := 100.0    ## this long late the pay is down to nothing: the pizza is gone and the order is failed
const BIKE_SPEED := 5.2        ## the pace the time limit is worked out with (m/s), a bit under the real thing
const EXTRA_SECONDS := 25.0    ## time to get on the bike and find the door
const ARRIVE_DISTANCE := 3.4

@export var bike_spot_path: NodePath = ^"../PizzaBikeSpot"

var stage: Stage = Stage.IDLE
var _target: Vector2 = Vector2.ZERO
var _target_name: String = ""
var _base: int = 0
var _time_left: float = 0.0
var _beacon: Node3D = null
var _bike: Vehicle = null
var _tick: float = 0.0
var _streak: int = 0
var _guide: DeliveryGuide = null
var _pay_now: int = 0


func _ready() -> void:
	super._ready()
	_guide = DeliveryGuide.new()
	add_child(_guide)
	_join_the_pizzeria.call_deferred()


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
		best.adopt(self)


## The first time you talk he is after a driver, and gives you his number.
func _greet(player: Player, dialogue: DialogueBox) -> void:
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
	_set_beacon(Vector3(_target.x, 0.1, _target.y), Color(1.0, 0.62, 0.15))
	_guide.show_order(Vector3(_target.x, 0.0, _target.y))
	if first:
		await dialogue.say(person_name, "Great! The bike out front is yours. Hot pizza, fast delivery.")
	await dialogue.say(person_name, "Order for %s. Make it quick." % _target_name)
	_update_quest()
	_end_conversation = true


## A person of the town and the time for the trip.
func _pick_destination() -> bool:
	var folk := get_tree().current_scene.get_node_or_null("TownFolk") as TownFolk
	if folk == null or folk._people.is_empty():
		return false
	var here := Vector2(global_position.x, global_position.z)
	for _try in 40:
		var person: Dictionary = folk._people[randi() % folk._people.size()]
		var home: Vector2 = person.home
		var distance := here.distance_to(home)
		if distance < 60.0 or distance > 330.0:
			continue
		_target = home
		_target_name = person.name
		_base = roundi(10.0 + distance * 0.1)
		_time_left = distance * 1.35 / BIKE_SPEED + EXTRA_SECONDS
		_pay_now = _pay_for(_time_left)
		return true
	return false


## The bicycle in front of the pizzeria (a new one when the old one was left far away).
func _make_bike(player: Player) -> void:
	var spot := get_node_or_null(bike_spot_path) as Node3D
	if spot == null:
		return
	if is_instance_valid(_bike) and (_bike.global_position.distance_to(spot.global_position) < 40.0 or _bike.rider != null):
		return
	if is_instance_valid(_bike):
		_bike.queue_free()
	_bike = (load(BIKE_SCENE) as PackedScene).instantiate() as Vehicle
	_bike.transient = true
	_bike.vehicle_id = &"pizza_bike"
	get_tree().current_scene.add_child(_bike)
	_bike.global_transform = spot.global_transform


func _finish(player: Player, dialogue: DialogueBox, line: String) -> void:
	_end_order(player)
	await dialogue.say(person_name, line)
	_end_conversation = true


## The order is over (given up, failed or the last one done): the box leaves your hands, the guide and the beacon go.
func _end_order(player: Player) -> void:
	stage = Stage.IDLE
	_clear_beacon()
	_guide.hide_guide()
	_take_box(player)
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


# ---------------------------------------------------------------------------------------------------- the ride
func _process(delta: float) -> void:
	if stage == Stage.IDLE:
		return
	var player := get_tree().get_first_node_in_group("players") as Player
	if player == null:
		return
	var at := Vector2(player.global_position.x, player.global_position.z)
	if stage == Stage.DELIVERING:
		_time_left -= delta
		_tick -= delta
		if _tick <= 0.0:                          # the pay changes once a second (a whole second early / late)
			_tick = 1.0
			_pay_now = _pay_for(_time_left)
		_guide.update_order(_time_left, _pay_now)
		if _time_left <= -FAIL_SECONDS:                  # the pay is down to nothing: the pizza is gone
			_fail(player)
		elif at.distance_to(_target) < ARRIVE_DISTANCE and player.global_position.y < 3.0 and _box_slot(player) >= 0:
			_deliver(player)
	elif stage == Stage.RETURNING and at.distance_to(Vector2(global_position.x, global_position.z)) < 5.0:
		_clear_beacon()
		_guide.hide_guide()


## Handed over: the base price, minus 1 % per second late or plus 1 % per second early.
func _deliver(player: Player) -> void:
	_take_box(player)
	var pay := _pay_for(_time_left)
	GameState.add_money(pay)
	Stats.add(&"pizzas_delivered")
	Cues.play(self, &"coin", -6.0)
	stage = Stage.RETURNING
	_streak += 1
	_set_beacon(global_position + global_transform.basis.z * 1.5, Color(0.4, 0.9, 0.45))
	_guide.show_return(global_position)
	Quests.add(&"pizza", "Back to the pizzeria", "")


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


# ---------------------------------------------------------------------------------------------------- the beacon
func _set_beacon(at: Vector3, colour: Color) -> void:
	_clear_beacon()
	_beacon = Node3D.new()
	var column := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.7
	mesh.bottom_radius = 0.7
	mesh.height = 16.0
	mesh.radial_segments = 12
	column.mesh = mesh
	column.position.y = 8.0
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(colour.r, colour.g, colour.b, 0.28)
	material.emission_enabled = true
	material.emission = colour
	material.emission_energy_multiplier = 1.6
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	column.material_override = material
	column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beacon.add_child(column)
	get_tree().current_scene.add_child(_beacon)
	_beacon.global_position = at


func _clear_beacon() -> void:
	if is_instance_valid(_beacon):
		_beacon.queue_free()
	_beacon = null


func _exit_tree() -> void:
	_clear_beacon()
