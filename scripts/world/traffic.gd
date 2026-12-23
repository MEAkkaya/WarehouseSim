class_name Traffic
extends Node
## The town's traffic and the ambulance. Cars are made a few at a time (fewer at night) and driven by a CarDriver along the road
## graph (RoadNet):
##   - from a tunnel into town, parking somewhere on a street, or
##   - from a street out through a tunnel, or
##   - from one place in town to another (they park, wait a while and are gone),
## and now and then a truck that uses the highway (the main road) from one tunnel to the other and never turns into the town.
## Only the part of town round the player has driving cars: they are made out of sight within SPAWN_FAR and removed when
## their trip is over or they are farther than active_radius, so their number (and their cost) stays small.
##
## A driver who is stuck for the third time gets out (CarDriver.abandoned) and walks: somebody on a trip within town goes
## home, through traffic walks to the motel, the ambulance crew go on to the scene and back to the clinic on foot.
##
## Traffic.call_ambulance(position) sends the ambulance from the clinic to wherever a car exploded or somebody was downed.

const CAR_SCENES: Array[Dictionary] = [
	{"scene": "res://scenes/vehicles/car_sedan.tscn", "paints": [Color(0.2, 0.36, 0.55), Color(0.85, 0.85, 0.82), Color(0.15, 0.15, 0.17), Color(0.45, 0.2, 0.2), Color(0.25, 0.45, 0.35)]},
	{"scene": "res://scenes/vehicles/car_hatch.tscn", "paints": [Color(0.93, 0.75, 0.15), Color(0.45, 0.78, 0.62), Color(0.85, 0.4, 0.2), Color(0.55, 0.62, 0.85)]},
	{"scene": "res://scenes/vehicles/car_suv.tscn", "paints": [Color(0.6, 0.14, 0.12), Color(0.12, 0.2, 0.32), Color(0.8, 0.8, 0.78), Color(0.18, 0.28, 0.2)]},
	{"scene": "res://scenes/vehicles/car_coupe.tscn", "paints": [Color(0.72, 0.1, 0.12), Color(0.9, 0.8, 0.1), Color(0.1, 0.1, 0.12)]},
]
const TRUCK_SCENE := "res://scenes/vehicles/car_truck.tscn"
const AMBULANCE_SCENE := "res://scenes/vehicles/car_ambulance.tscn"
const CLINIC_AT := Vector2(15.3, 160.2)
const MIN_SPAWN_DISTANCE := 60.0     ## new cars appear at least this far from the player (out of sight)
const SPAWN_FAR := 105.0             ## ... and no farther than this

const DESPAWN_DISTANCE := 45.0       ## a finished car is removed only when the player is farther than this

@export var max_cars: int = 7
## Beyond this (m) from the player nothing drives: the car is taken away.
@export var active_radius: float = 130.0

static var instance: Traffic = null

var _trips: Array[Dictionary] = []   # {car, driver, kind, park_left, age}
var _spawn_wait: float = 3.0
var _ambulance: Dictionary = {}
var _ambulance_cooldown: float = 0.0
var _scenes: Dictionary = {}


func _enter_tree() -> void:
	instance = self


func _exit_tree() -> void:
	if instance == self:
		instance = null


func _process(delta: float) -> void:
	_ambulance_cooldown -= delta
	_update_trips(delta)
	_update_ambulance(delta)
	_spawn_wait -= delta
	if _spawn_wait > 0.0:
		return
	_spawn_wait = randf_range(5.0, 12.0)
	var allowed := max_cars
	if GameState.hour < 6.0 or GameState.hour > 21.5:
		allowed = maxi(1, max_cars / 4)
	elif GameState.hour < 7.5 or GameState.hour > 19.5:
		allowed = maxi(2, max_cars / 2)
	if _trips.size() < allowed:
		_spawn_trip()


func _player() -> Player:
	return get_tree().get_first_node_in_group("players") as Player


func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path]


## The road path with a straight run through the tunnel added at its start (`entering`: cars come out of the tunnel) or at its
## end (they go in). The tunnel does not line up with the road to the metre, so the road's own points near the mouth are dropped.
func _with_tunnel(line: PackedVector2Array, tunnel: Dictionary, entering: bool) -> PackedVector2Array:
	var spot: Vector2 = tunnel.spot
	var dir: Vector2 = tunnel.dir
	var kept := PackedVector2Array()
	for point in line:
		if point.distance_to(spot) > 10.0:
			kept.append(point)
	var out := PackedVector2Array()
	if entering:
		out.append_array(PackedVector2Array([spot + dir * 14.0, spot, spot - dir * 4.0]))
		out.append_array(kept)
	else:
		out.append_array(kept)
		out.append_array(PackedVector2Array([spot - dir * 4.0, spot, spot + dir * 14.0]))
	return out


# ---------------------------------------------------------------------------------------------------- trips
func _spawn_trip() -> void:
	var player := _player()
	if player == null or TownLayout.TUNNELS.size() < 2:
		return
	RoadNet.ensure()
	var player_at := Vector2(player.global_position.x, player.global_position.z)
	var trucks := _trips.filter(func(t: Dictionary) -> bool: return t.kind == &"truck")
	if trucks.is_empty() and randf() < 0.05:
		_spawn_truck()
		return
	var roll := randf()
	var tunnels := TownLayout.TUNNELS
	var tunnel: Dictionary = tunnels[randi() % tunnels.size()]
	var spot: Vector2 = tunnel.spot
	var dir: Vector2 = tunnel.dir
	var line := PackedVector2Array()
	var kind := &"local"
	var stop := true
	if roll < 0.35:
		kind = &"in"
		var goal := RoadNet.random_point(true)
		line = _with_tunnel(RoadNet.find_path(spot, goal), tunnel, true)
	else:
		var start := RoadNet.random_point(true)
		for _try in 30:
			if _in_spawn_ring(start, player_at):
				break
			start = RoadNet.random_point(true)
		if not _in_spawn_ring(start, player_at):
			return
		if roll < 0.65:
			kind = &"out"
			stop = false
			var way := RoadNet.find_path(start, spot)
			way.insert(0, start)
			line = _with_tunnel(way, tunnel, false)
		else:
			var goal := RoadNet.random_point(true)
			line = RoadNet.find_path(start, goal)
			line.insert(0, start)
	if line.size() < 2:
		return
	var from_far := line[0].distance_to(player_at)
	if from_far < MIN_SPAWN_DISTANCE or from_far > active_radius - 10.0:
		return   # (a tunnel too near to be unseen, or too far to matter)
	_launch(line, kind, stop)


func _spawn_truck() -> void:
	var main: PackedVector2Array
	for road in TownLayout.ROADS:
		if road.name == "MainRoad":
			main = road.points
	if main.size() < 2:
		return
	var line := main.duplicate()
	if randf() < 0.5:
		line.reverse()
	var player := _player()
	var player_at := Vector2(player.global_position.x, player.global_position.z)
	var from_far := line[0].distance_to(player_at)
	if from_far < MIN_SPAWN_DISTANCE or from_far > active_radius:
		return
	var tunnel_end: Dictionary = {}
	for tunnel in TownLayout.TUNNELS:
		if (tunnel.spot as Vector2).distance_to(line[line.size() - 1]) < 8.0:
			tunnel_end = tunnel
	if not tunnel_end.is_empty():
		line = _with_tunnel(line, tunnel_end, false)
	var tunnel_start: Dictionary = {}
	for tunnel in TownLayout.TUNNELS:
		if (tunnel.spot as Vector2).distance_to(main[0] if line[0].distance_to(main[0]) < 1.0 else main[main.size() - 1]) < 8.0:
			tunnel_start = tunnel
	if not tunnel_start.is_empty():
		line = _with_tunnel(line, tunnel_start, true)
	_launch(line, &"truck", false)


func _in_spawn_ring(at: Vector2, player_at: Vector2) -> bool:
	var distance := at.distance_to(player_at)
	return distance >= MIN_SPAWN_DISTANCE and distance <= SPAWN_FAR


## Makes the car and starts it along `centre_line` (it is shifted to the right-hand lane).
func _launch(centre_line: PackedVector2Array, kind: StringName, stop: bool) -> void:
	if not _is_clear(Vector3(centre_line[0].x, 0.0, centre_line[0].y), 11.0):
		return
	var width := RoadNet.width_at(centre_line[mini(1, centre_line.size() - 1)])
	var offset := width * 0.22
	var lane := RoadNet.shifted(centre_line, offset)
	var car: Car
	var speed := 11.0
	if kind == &"truck":
		car = _scene(TRUCK_SCENE).instantiate() as Car
		speed = 15.0
	else:
		var pick: Dictionary = CAR_SCENES[randi() % CAR_SCENES.size()]
		car = _scene(pick.scene).instantiate() as Car
		car.paint = pick.paints[randi() % pick.paints.size()]
		speed = randf_range(9.0, 13.0)
	car.transient = true
	car.vehicle_id = StringName("traffic_%d" % Time.get_ticks_msec())
	add_child(car)
	_pass_border(car)
	car.global_position = Vector3(lane[0].x, 0.35, lane[0].y)
	var driver := _new_driver(car)
	driver.setup(car, centre_line, offset, speed, stop)
	driver.start_heading()
	_trips.append({"car": car, "driver": driver, "kind": kind, "park_left": randf_range(20.0, 60.0), "age": 0.0})


func _new_driver(car: Car) -> CarDriver:
	var driver := CarDriver.new()
	driver.name = "CarDriver"   # (others find it by this name, to queue behind)
	car.add_child(driver)
	driver.abandoned.connect(_on_abandoned.bind(car))
	return driver


## The driver gives up and gets out: the car stays where it is until nobody is near, the driver walks.
func _on_abandoned(car: Car) -> void:
	var folk := TownFolk.instance
	var door := car.global_position - car.get_forward().cross(Vector3.UP) * 1.7
	if not _ambulance.is_empty() and _ambulance.car == car:
		if folk != null:
			var scene: Vector2 = _ambulance.scene
			var stops := [{"to": scene, "wait": 12.0}, {"to": _ambulance.home, "wait": 0.0}]
			if _ambulance.stage == &"returning":
				stops = [stops[1]]
			folk.walk_off("Paramedic " + folk.random_name().get_slice(" ", 0), door, stops, &"job")
		_trips.append({"car": car, "driver": _ambulance.driver, "kind": &"left", "park_left": 30.0, "age": 0.0})
		_ambulance = {}
		return
	for trip in _trips:
		if trip.car != car:
			continue
		if folk != null:
			if trip.kind == &"local":
				folk.walk_off(folk.random_name(), door, [{"to": folk.random_home()}], &"home")
			else:
				folk.walk_off(folk.random_name(), door, [{"to": folk.motel_door()}], &"unseen")
		trip.kind = &"left"
		trip.park_left = 30.0
		return


## Traffic drives through the invisible walls round the map (the tunnels and the end of the main road lie right at them).
func _pass_border(car: Car) -> void:
	var walls := get_tree().current_scene.get_node_or_null("TownBuilder/WorldBorder/InvisibleWalls") as CollisionObject3D
	if walls != null:
		car.add_collision_exception_with(walls)


## True when no vehicle stands within `radius` metres of `at` (flat).
func _is_clear(at: Vector3, radius: float) -> bool:
	for vehicle in get_tree().get_nodes_in_group("vehicles"):
		var node := vehicle as Node3D
		var flat := Vector2(node.global_position.x - at.x, node.global_position.z - at.z)
		if flat.length() < radius:
			return false
	return true


func _update_trips(delta: float) -> void:
	var player := _player()
	for i in range(_trips.size() - 1, -1, -1):
		var trip := _trips[i]
		if not is_instance_valid(trip.car):
			_trips.remove_at(i)
			continue
		var car: Car = trip.car
		var driver: CarDriver = trip.driver
		trip.age += delta
		var far := player == null or car.global_position.distance_to(player.global_position) > DESPAWN_DISTANCE
		var gone := false
		if car.is_wrecked() and car.rider == null:
			trip.park_left -= delta * 0.2   # (a wreck stays a good while)
			gone = trip.park_left <= 0.0 and far
		elif driver.done:
			if trip.kind == &"out" or trip.kind == &"truck":
				gone = true   # (it drove into the tunnel)
			else:
				if car.ai_driven:
					car.ai_driven = false   # parked: lights out
					car.throttle = 0.0
				trip.park_left -= delta
				gone = trip.park_left <= 0.0 and far
		elif trip.age > 420.0:
			gone = far
		if car.rider == null and player != null and car.global_position.distance_to(player.global_position) > active_radius:
			gone = true
		if gone:
			car.queue_free()
			_trips.remove_at(i)


# ---------------------------------------------------------------------------------------------------- the ambulance
## Sends the ambulance from the clinic to `at` (a car exploded, somebody was downed). One at a time, not too often.
static func call_ambulance(at: Vector3) -> void:
	if instance != null:
		instance._send_ambulance(at)


func _send_ambulance(at: Vector3) -> void:
	if not _ambulance.is_empty() or _ambulance_cooldown > 0.0:
		return
	RoadNet.ensure()
	var start: Vector2 = RoadNet.nearest_on_road(CLINIC_AT).point
	var goal: Vector2 = RoadNet.nearest_on_road(Vector2(at.x, at.z)).point
	var line := RoadNet.route(start, goal)
	if line.size() < 2 or not _is_clear(Vector3(start.x, 0.0, start.y), 6.0):
		return
	var offset := RoadNet.width_at(start) * 0.2
	var lane := RoadNet.shifted(line, offset)
	var car := _scene(AMBULANCE_SCENE).instantiate() as Car
	car.transient = true
	car.vehicle_id = &"ambulance_call"
	add_child(car)
	car.global_position = Vector3(lane[0].x, 0.35, lane[0].y)
	var driver := _new_driver(car)
	driver.setup(car, line, offset, 17.0, true)
	driver.start_heading()
	_ambulance = {"car": car, "driver": driver, "stage": &"going", "wait": 0.0, "home": start, "scene": goal, "age": 0.0}
	_ambulance_cooldown = 60.0


func _update_ambulance(delta: float) -> void:
	if _ambulance.is_empty():
		return
	var car: Car = _ambulance.car
	if not is_instance_valid(car):
		_ambulance = {}
		return
	var driver: CarDriver = _ambulance.driver
	if car.is_wrecked():
		# the wreck is cleared like any other car's, once nobody is near
		_trips.append({"car": car, "driver": driver, "kind": &"wreck", "park_left": 30.0, "age": 0.0})
		_ambulance = {}
		return
	# a trip that drags on is dropped (out of sight), so the next call still gets an ambulance; going home it is not needed
	_ambulance.age += delta
	var watched := _player()
	var away := 0.0 if watched == null else car.global_position.distance_to(watched.global_position)
	if (_ambulance.age > 180.0 and away > DESPAWN_DISTANCE) or (_ambulance.stage == &"returning" and away > active_radius):
		car.queue_free()
		_ambulance = {}
		return
	if _ambulance.stage == &"going" and driver.done:
		_ambulance.stage = &"waiting"
		_ambulance.wait = 22.0
		car.throttle = 0.0
	elif _ambulance.stage == &"waiting":
		car.simulate(delta)   # (keeps its lights going and brakes on)
		_ambulance.wait -= delta
		if _ambulance.wait <= 0.0:
			var back := RoadNet.route(_ambulance.scene, _ambulance.home)
			car.remove_child(driver)
			driver.queue_free()
			var next := _new_driver(car)
			next.setup(car, back, RoadNet.width_at(_ambulance.home) * 0.2, 15.0, true)
			next.turn_to_path()
			_ambulance.driver = next
			_ambulance.stage = &"returning"
	elif _ambulance.stage == &"returning" and driver.done:
		var player := _player()
		if player == null or car.global_position.distance_to(player.global_position) > 20.0:
			car.queue_free()
			_ambulance = {}
