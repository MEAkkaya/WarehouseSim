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

const PARK_INSET := 0.81             ## a parked car's middle stands this far (m) beyond the road's edge: only its tyres are on the tarmac
const PARK_SAMPLES: Array[float] = [-7.2, -4.2, 0.0, 4.2, 7.2]   ## along the street (m): the pavement must run under all of these, ahead of the car and behind it
const PAVEMENT_Y := Vector2(0.14, 0.27)   ## the height of a pavement's top (0.177): lower is the ground, higher is something standing there
const TUNNEL_DEPTH := 44.0           ## how far into a tunnel (m) cars are made / driven before they are taken away: out of sight from the street
const DESPAWN_DISTANCE := 45.0       ## a finished car is removed only when the player is farther than this
const DESPAWN_BEHIND := 55.0         ## a car on its way is taken away when it is behind the camera and farther than this (out of sight)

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
		out.append_array(PackedVector2Array([spot + dir * TUNNEL_DEPTH, spot, spot - dir * 4.0]))
		out.append_array(kept)
	else:
		out.append_array(kept)
		out.append_array(PackedVector2Array([spot - dir * 4.0, spot, spot + dir * TUNNEL_DEPTH]))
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
		var goal := _pick_parking()
		if goal == Vector2.INF:
			return
		line = _with_tunnel(RoadNet.route(spot, goal), tunnel, true)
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
			var park := _pick_parking()
			if park == Vector2.INF:
				return
			line = RoadNet.route(start, park)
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
func _launch(centre_line: PackedVector2Array, kind: StringName, stop: bool, clear: float = 11.0) -> Car:
	if not _is_clear(Vector3(centre_line[0].x, 0.0, centre_line[0].y), clear):
		return null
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
	if stop and kind != &"truck":
		driver.park_shift = _pull_over(lane, offset)
	driver.start_heading()
	_trips.append({"car": car, "driver": driver, "kind": kind, "park_left": randf_range(20.0, 60.0), "age": 0.0})
	return car


## Somebody of the town drives to work or home (TownFolk, a "drive" leg): their car starts along `line` (the road, from where the clock
## says they are now) and parks at its end; the driver gets out there and walks to `door` (see _update_trips). `person` is TownFolk's
## index of them. Null when the place is not clear.
func commute(person: int, who: String, line: PackedVector2Array, door: Vector2) -> Car:
	if line.size() < 2:
		return null
	RoadNet.ensure()
	var car := _launch(line, &"commute", true, 3.5)   # (a car parked at the kerb is no reason to wait)
	if car != null:
		_trips[_trips.size() - 1]["who"] = {"person": person, "name": who, "door": door}
	return car


## The driver of a commuting car is out at the end of the drive (or gave up): they walk on to where they were going.
func _drop_commuter(trip: Dictionary, car: Car) -> void:
	if trip.get("dropped", false) or not trip.has("who"):
		return
	trip["dropped"] = true
	var folk := TownFolk.instance
	if folk != null:
		var door := car.global_position - car.get_forward().cross(Vector3.UP) * 1.7
		folk.commuter_arrived(trip.who.person, trip.who.name, Vector2(door.x, door.z), trip.who.door)


## A place to park: a straight stretch of street with a pavement under the car's place and ahead and behind it, on BOTH sides (a car does
## not know which side it will arrive on), and nothing standing there. INF when a few tries find none.
func _pick_parking() -> Vector2:
	var candidates := RoadNet.parking_candidates()
	if candidates.is_empty():
		return Vector2.INF
	for _try in 12:
		var c: Dictionary = candidates[randi() % candidates.size()]
		if parking_slot_ok(c.pos, c.dir, c.half, 1.0) and parking_slot_ok(c.pos, c.dir, c.half, -1.0):
			return c.pos
	return Vector2.INF


## Can a car stand beside the road at `pos` (the road's middle, `dir` along it, `half` the road's half width) on the `side` (1: right
## of `dir`, -1: left)? There must be a pavement under the place and 4 and 7 m ahead and behind it (so never at a corner, a driveway or
## where the pavement ends), and a car-sized box there must be free of trees, lamps and other cars. `exclude`: a body to ignore.
func parking_slot_ok(pos: Vector2, dir: Vector2, half: float, side: float, exclude: Array[RID] = [], need_pavement: bool = true) -> bool:
	var space: PhysicsDirectSpaceState3D = get_viewport().world_3d.direct_space_state
	var right := Vector2(-dir.y, dir.x) * side
	for along in (PARK_SAMPLES if need_pavement else ([] as Array[float])):
		var p: Vector2 = pos + dir * along + right * (half + 1.0)
		var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x, 1.2, p.y), Vector3(p.x, -1.0, p.y))
		ray.exclude = exclude
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or hit.position.y < PAVEMENT_Y.x or hit.position.y > PAVEMENT_Y.y:
			return false
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.5, 0.9, 5.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1
	query.exclude = exclude
	var middle: Vector2 = pos + right * (half + PARK_INSET)
	query.transform = Transform3D(Basis.looking_at(Vector3(dir.x, 0.0, dir.y)), Vector3(middle.x, 0.95, middle.y))
	return space.intersect_shape(query, 1).is_empty()


## How far to the right of its lane a car that parks at the end of `lane` pulls over: to where only its tyres are on the road (0 when
## the place is not free after all: it stops in the lane).
func _pull_over(lane: PackedVector2Array, offset: float) -> float:
	if lane.size() < 2:
		return 0.0
	var end := lane[lane.size() - 1]
	var way := (end - lane[lane.size() - 2]).normalized()
	if way == Vector2.ZERO:
		return 0.0
	var half := RoadNet.width_at(end) * 0.5
	var middle := end - Vector2(-way.y, way.x) * offset   # (the road's middle, from the lane)
	if not parking_slot_ok(middle, way, half, 1.0):
		return 0.0
	return half + PARK_INSET - offset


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
			if trip.has("who"):
				_drop_commuter(trip, car)
			elif trip.kind == &"local":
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
		if car == Garage.last_used and driver.done:
			_trips.remove_at(i)   # (the player took it: it is not the traffic's any more, it stays where they leave it)
			continue
		trip.age += delta
		var far := player == null or car.global_position.distance_to(player.global_position) > DESPAWN_DISTANCE
		var gone := false
		if car.is_wrecked() and car.rider == null:
			trip.park_left -= delta * 0.2   # (a wreck stays a good while)
			gone = trip.park_left <= 0.0 and far
		elif driver.done:
			_drop_commuter(trip, car)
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
		elif car.rider == null and not car.is_in_group(&"sirens") and _out_of_sight(car.global_position):
			gone = true   # (nobody can see it: no reason to keep driving it)
		if gone:
			car.queue_free()
			_trips.remove_at(i)


## Behind the camera and farther than DESPAWN_BEHIND: a car there is not seen, so it is not kept.
func _out_of_sight(at: Vector3) -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return false
	var to := at - camera.global_position
	to.y = 0.0
	var distance := to.length()
	if distance < DESPAWN_BEHIND:
		return false
	var look := Vector3(-camera.global_basis.z.x, 0.0, -camera.global_basis.z.z).normalized()
	return to.normalized().dot(look) < -0.1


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
	set_siren(car, true)   # (on its way to a scene: siren on, and everybody else gets out of its way)
	_ambulance = {"car": car, "driver": driver, "stage": &"going", "wait": 0.0, "home": start, "scene": goal, "age": 0.0}
	_ambulance_cooldown = 60.0


## The ambulance's siren: a looping sound from the car (`ambulance_siren`), and while it is on the car is in the group "sirens":
## the other drivers pull over for those (CarDriver._scan_sirens).
static func set_siren(car: Car, on: bool) -> void:
	var voice := car.get_node_or_null("Siren") as AudioStreamPlayer3D
	if on == car.is_in_group(&"sirens"):
		return
	if on:
		car.add_to_group(&"sirens")
		var stream := Cues.fetch(&"ambulance_siren")
		if stream != null:
			var loop := stream.duplicate() as AudioStream
			if "loop" in loop:
				loop.set("loop", true)
			voice = AudioStreamPlayer3D.new()
			voice.name = "Siren"
			voice.stream = loop
			voice.unit_size = 16.0
			voice.max_distance = 260.0
			voice.volume_db = 2.0
			car.add_child(voice)
			voice.play()
	else:
		car.remove_from_group(&"sirens")
		if voice != null:
			voice.queue_free()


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
		set_siren(car, false)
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
		set_siren(car, false)   # (at the scene: the road is not held up any longer)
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
