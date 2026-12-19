class_name PizzaCook
extends Talker
## Mario at the pizzeria: gives the pizza delivery job. A bicycle waits in front of the place. You get an order (a person in town and
## a time that grows with the distance); ride there before the time is up, then come back for the next one.
##
## Pay: a base price from the distance. Every second LATE takes 1 % of the base price off; every second EARLY adds 1 % as a tip.
## The beacon (a column of light) shows where the pizza goes; the quest log shows the time that is left.

enum Stage { IDLE, DELIVERING, RETURNING }

const BIKE_SCENE := "res://scenes/props/bike.tscn"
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


func _extra_answers(player: Player, dialogue: DialogueBox) -> Array[Dictionary]:
	var answers: Array[Dictionary] = []
	match stage:
		Stage.IDLE:
			answers.append({"text": "I'll deliver some pizzas.", "run": func() -> void: await _give_order(player, dialogue, true)})
		Stage.RETURNING:
			answers.append({"text": "Another order, please.", "run": func() -> void: await _give_order(player, dialogue, false)})
			answers.append({"text": "That's enough pizza for today.", "run": func() -> void: await _finish(dialogue, "Fair enough. Thanks for the legwork!")})
		Stage.DELIVERING:
			answers.append({"text": "Where was this one going?", "run": func() -> void: await dialogue.say(person_name, "%s, you have about %s left." % [_target_name, _clock(_time_left)])})
			answers.append({"text": "Forget this order.", "run": func() -> void: await _finish(dialogue, "No problem. I'll eat it myself.")})
	return answers


func _give_order(player: Player, dialogue: DialogueBox, first: bool) -> void:
	if not _pick_destination():
		await dialogue.say(person_name, "Nobody wants a pizza right now. Odd.")
		return
	_make_bike(player)
	stage = Stage.DELIVERING
	_set_beacon(Vector3(_target.x, 0.1, _target.y), Color(1.0, 0.62, 0.15))
	if first:
		await dialogue.say(person_name, "Great! The bike out front is yours. Hot pizza, fast delivery.")
	await dialogue.say(person_name, "Order for %s. You have %s. Every second late costs you 1%%, every second early is a 1%% tip." % [_target_name, _clock(_time_left)])
	_update_quest()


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


func _finish(dialogue: DialogueBox, line: String) -> void:
	stage = Stage.IDLE
	_clear_beacon()
	Quests.complete(&"pizza")
	await dialogue.say(person_name, line)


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
		if _tick <= 0.0:
			_tick = 1.0
			_update_quest()
		if at.distance_to(_target) < ARRIVE_DISTANCE and player.global_position.y < 3.0:
			_deliver()
	elif stage == Stage.RETURNING and at.distance_to(Vector2(global_position.x, global_position.z)) < 5.0:
		_clear_beacon()


## Handed over: the base price, minus 1 % per second late or plus 1 % per second early.
func _deliver() -> void:
	var percent := 1.0 + _time_left * 0.01       # (negative time = late)
	var pay := maxi(1, roundi(_base * maxf(percent, 0.0)))
	GameState.add_money(pay)
	Stats.add(&"pizzas_delivered")
	Cues.play(self, &"coin", -6.0)
	stage = Stage.RETURNING
	_streak += 1
	_set_beacon(global_position + global_transform.basis.z * 1.5, Color(0.4, 0.9, 0.45))
	Quests.add(&"pizza", "Back to the pizzeria", "Mario has another order for you.")


func _update_quest() -> void:
	var late := _time_left < 0.0
	Quests.add(&"pizza", "Pizza for %s" % _target_name, "%s%s  -  $%d" % ["LATE " if late else "", _clock(absf(_time_left)), roundi(_base * maxf(1.0 + _time_left * 0.01, 0.0))])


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
