class_name TownFolk
extends Node
## The people of the town: one for every house and a few for every apartment block. Each has a name, a home and a day.
##
## A person is only DATA until you come near: their day is a list of legs (walk from A to B along the roads, stay at C) with game
## times, so where they are at any moment is simply worked out from the clock. Only the few near the player get a real body
## (a WalkingNPC with the shared HumanModel) which is thrown away again when they are far. That keeps hundreds of walks free.
##
## Every morning each person decides their day: some stay home (`stay_home_chance`), some go to work in one of the shops
## (inside, unseen, until the afternoon), the rest do a few simple things: shopping, the park, the pier, the diner, the pub,
## a jog, a visit to a neighbour, church on Sunday. A car that hits a person throws them down (and the ambulance comes).

@export var flats_per_block: int = 6
@export var stay_home_chance: float = 0.25
@export var show_distance: float = 75.0
@export var max_visible: int = 24
@export var walk_speed: float = 1.35

const FIRST_NAMES: PackedStringArray = ["Ada", "Ben", "Cleo", "Dan", "Edda", "Finn", "Gus", "Hana", "Ivo", "Jun", "Kai", "Lena", "Milo",
		"Nia", "Otto", "Pia", "Quin", "Rhea", "Sol", "Tess", "Uma", "Vic", "Wes", "Xena", "Yuri", "Zed", "Abe", "Bea", "Cy", "Dot",
		"Eli", "Fay", "Gil", "Hugo", "Isla", "Jo", "Kit", "Lou", "Mae", "Ned"]
const LAST_NAMES: PackedStringArray = ["Archer", "Birch", "Cobb", "Dunn", "Ellis", "Frost", "Grey", "Hale", "Ives", "Jones", "Kemp", "Lowe",
		"Marsh", "Nash", "Oakes", "Pike", "Quill", "Reed", "Shaw", "Tate", "Vance", "Wick", "Yates", "Zane"]

## Where people go. `inside`: they go through a door and are not seen there. `spread`: outdoors they stand anywhere in this radius.
const PLACES: Array[Dictionary] = [
	{"id": "Bank", "kind": "work", "at": Vector2(-14.0, 102.0)},
	{"id": "Library", "kind": "shop", "at": Vector2(-13.0, 118.5)},
	{"id": "Pharmacy", "kind": "shop", "at": Vector2(11.0, 102.0)},
	{"id": "Bakery", "kind": "shop", "at": Vector2(11.0, 111.4)},
	{"id": "Barber", "kind": "shop", "at": Vector2(11.0, 120.0)},
	{"id": "Pub", "kind": "pub", "at": Vector2(13.1, 132.0)},
	{"id": "PostOffice", "kind": "work", "at": Vector2(12.5, 143.0)},
	{"id": "SportsShop", "kind": "shop", "at": Vector2(15.0, 77.5)},
	{"id": "Market", "kind": "shop", "at": Vector2(50.0, 75.0)},
	{"id": "Hardware", "kind": "shop", "at": Vector2(64.5, 75.0)},
	{"id": "Clinic", "kind": "work", "at": Vector2(15.3, 160.2)},
	{"id": "FishingShop", "kind": "work", "at": Vector2(176.0, 84.0)},
	{"id": "Church", "kind": "church", "at": Vector2(75.0, 72.0)},
	{"id": "Park", "kind": "park", "at": Vector2(51.0, 116.5), "spread": 9.0},
	{"id": "DogPark", "kind": "park", "at": Vector2(-46.0, 120.0), "spread": 8.0},
	{"id": "Pier", "kind": "pier", "at": Vector2(176.0, 95.0), "spread": 3.0},
	{"id": "Diner", "kind": "diner", "at": Vector2(102.7, 120.8)},
]

var _people: Array[Dictionary] = []
var _bodies: Dictionary = {}          # index -> WalkingNPC
var _planned_day: int = -1
var _strollers: Array[Dictionary] = []   # drivers who left their car: {body, stops, path, length, walked, wait, vanish}

static var instance: TownFolk = null
var _scene: PackedScene = preload("res://scenes/npc/walking_npc.tscn")
var _vehicles: Array = []
var _vehicle_wait: float = 0.0
var _hit_wait: Dictionary = {}


func _enter_tree() -> void:
	instance = self


func _exit_tree() -> void:
	if instance == self:
		instance = null


func _ready() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_make_people()


## One person per house and a few per apartment block.
func _make_people() -> void:
	RoadNet.ensure()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7311
	var homes: Array[Vector2] = []
	var world := get_parent()
	var houses := world.get_node_or_null("Town/Buildings/Houses")
	if houses != null:
		for house in houses.get_children():
			homes.append(_door_of(house as Node3D, 7.0))
	var blocks := world.get_node_or_null("Town/Buildings/Apartments")
	if blocks != null:
		for block in blocks.get_children():
			for _flat in flats_per_block:
				homes.append(_door_of(block as Node3D, 11.0))
	var jobs: Array[Dictionary] = PLACES.filter(func(p: Dictionary) -> bool: return p.kind == "work" or p.kind == "shop" or p.kind == "pub")
	var worker_every := 4
	for i in homes.size():
		var person := {
			"name": "%s %s" % [FIRST_NAMES[rng.randi() % FIRST_NAMES.size()], LAST_NAMES[rng.randi() % LAST_NAMES.size()]],
			"home": homes[i], "job": jobs[(i / worker_every) % jobs.size()] if i % worker_every == 0 else {},
			"legs": [], "state_hidden": true, "seed": rng.randi(),
		}
		_people.append(person)


## The spot in front of a building: `out` metres from its middle towards the nearest road.
func _door_of(building: Node3D, out: float) -> Vector2:
	var centre := Vector2(building.global_position.x, building.global_position.z)
	var road: Dictionary = RoadNet.nearest_on_road(centre)
	var way: Vector2 = (road.point as Vector2) - centre
	return centre + (way.normalized() * minf(out, way.length()) if way.length() > 0.1 else Vector2(out, 0.0))


# ---------------------------------------------------------------------------------------------------- people on foot
## Somebody gets out of a car and walks: to each of `stops` ({to: Vector2, wait: seconds}) in turn. `vanish` says when they
## are taken away again: &"home" (at the last stop, they go in), &"unseen" (as soon as the player cannot see them: a passer-by
## on the way to the motel) or &"job" (at the last stop only: the ambulance crew).
func walk_off(who: String, from: Vector3, stops: Array, vanish: StringName) -> WalkingNPC:
	var body := _scene.instantiate() as WalkingNPC
	body.employee_name = who
	get_parent().add_child(body)
	body.global_position = Vector3(from.x, 0.1, from.z)
	var stroller := {"body": body, "stops": stops.duplicate(), "path": PackedVector2Array(), "length": 0.0, "walked": 0.0, "wait": 0.0, "vanish": vanish,
			"goal": Vector2(from.x, from.z)}
	body.got_back.connect(_resume_walk.bind(stroller))
	_next_stop(stroller, Vector2(from.x, from.z))
	_strollers.append(stroller)
	return body


func random_name() -> String:
	return "%s %s" % [FIRST_NAMES[randi() % FIRST_NAMES.size()], LAST_NAMES[randi() % LAST_NAMES.size()]]


## The front door of somebody's home.
func random_home() -> Vector2:
	return _people[randi() % _people.size()].home if not _people.is_empty() else motel_door()


func motel_door() -> Vector2:
	var motel := get_parent().get_node_or_null("Town/Buildings/FillTown/Motel1") as Node3D
	return _door_of(motel, 9.0) if motel != null else Vector2(117.9, 75.0)


func _next_stop(stroller: Dictionary, from: Vector2) -> void:
	var stop: Dictionary = stroller.stops.pop_front()
	stroller.goal = stop.to
	stroller.wait = float(stop.get("wait", 0.0))
	_set_path(stroller, from)


func _set_path(stroller: Dictionary, from: Vector2) -> void:
	var path := _walk_path(from, stroller.goal)
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	stroller.path = path
	stroller.length = length
	stroller.walked = 0.0


## Somebody who was knocked about carries on to where they were going, from where they stand now.
func _resume_walk(stroller: Dictionary) -> void:
	if not is_instance_valid(stroller.body):
		return
	var at := Vector2(stroller.body.global_position.x, stroller.body.global_position.z)
	if at.distance_to(stroller.goal) > 1.5:
		_set_path(stroller, at)


## The same for somebody living their day: the rest of the day starts from where they stand now. They walk on to where
## they were heading (or back to where they were), and what comes later moves back if that makes them late.
func _resume_day(index: int) -> void:
	var body: WalkingNPC = _bodies.get(index)
	if body == null:
		return
	var person := _people[index]
	var legs: Array = person.legs
	var now := _now()
	var at := Vector2(body.global_position.x, body.global_position.z)
	var k := 0
	while k < legs.size() and float(legs[k].t1) <= now:
		k += 1
	var goal: Vector2 = person.home
	var later: Array = legs.slice(k)
	var due := now   # when they would have been done walking
	if k < legs.size() and now >= float(legs[k].t0):
		var leg: Dictionary = legs[k]
		if leg.kind == "walk":
			goal = (leg.path as PackedVector2Array)[(leg.path as PackedVector2Array).size() - 1]
			due = leg.t1
			later = legs.slice(k + 1)
		else:
			goal = leg.at
	if at.distance_to(goal) <= 1.5:
		return
	var fresh: Array = legs.slice(0, k)
	var arrive := _walk_to(fresh, now - 0.0001, at, goal, walk_speed)
	if later.is_empty():
		fresh.append({"t0": arrive, "t1": arrive + 100.0, "kind": "stay", "at": goal, "inside": goal.distance_to(person.home) < 0.5})
	else:
		var first: Dictionary = (later[0] as Dictionary).duplicate()
		var late := maxf(0.0, arrive - (due if due > now else float(first.t0)))
		if first.kind == "stay" and first.at == goal:
			first.t0 = arrive   # (the stay they were in, or were walking to, starts when they get there)
			first.t1 = maxf(float(first.t1) + late, arrive + 0.05)
		else:
			first.t0 = maxf(float(first.t0) + late, arrive)
			first.t1 = maxf(float(first.t1) + late, float(first.t0) + 0.05)
		fresh.append(first)
		for i in range(1, later.size()):
			var next: Dictionary = (later[i] as Dictionary).duplicate()
			next.t0 = float(next.t0) + late
			next.t1 = float(next.t1) + late
			fresh.append(next)
	person.legs = fresh


func _move_strollers(delta: float, player: Node3D) -> void:
	var camera := get_viewport().get_camera_3d()
	for i in range(_strollers.size() - 1, -1, -1):
		var stroller := _strollers[i]
		if not is_instance_valid(stroller.body):
			_strollers.remove_at(i)
			continue
		var body: WalkingNPC = stroller.body
		if body.is_busy():
			continue
		var to := body.global_position - player.global_position
		var distance := to.length()
		var unseen := distance > 60.0 or (distance > 15.0 and camera != null and to.normalized().dot(-camera.global_basis.z) < 0.2)
		var arrived: bool = stroller.walked >= stroller.length
		var over: bool = arrived and (stroller.stops as Array).is_empty() and float(stroller.wait) <= 0.0
		var gone := false
		match stroller.vanish:
			&"unseen":
				gone = unseen
			&"home":
				gone = over or (unseen and distance > show_distance)
			&"job":
				gone = over or distance > 130.0
		if gone:
			body.queue_free()
			_strollers.remove_at(i)
			continue
		if arrived:
			stroller.wait = float(stroller.wait) - delta
			if stroller.wait <= 0.0 and not (stroller.stops as Array).is_empty():
				_next_stop(stroller, Vector2(body.global_position.x, body.global_position.z))
		elif not body.is_returning() and not body.is_fleeing():
			stroller.walked = float(stroller.walked) + walk_speed * 1.2 * delta
		var state := _along(stroller.path, minf(stroller.walked, stroller.length))
		var pos: Vector2 = state.pos
		body.follow_schedule(Vector3(pos.x, 0.1, pos.y), Vector2.ZERO if arrived else state.heading, delta)


# ---------------------------------------------------------------------------------------------------- the days
func _now() -> float:
	return GameState.day * 24.0 + GameState.hour


func _make_plans() -> void:
	_planned_day = GameState.day
	var weekday: int = GameState.weekday
	for index in _people.size():
		_plan_day(index, GameState.day, weekday)


func _plan_day(index: int, day: int, weekday: int) -> void:
	var person := _people[index]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(person.seed) + day * 7919
	var legs: Array = []
	person.legs = legs
	var home: Vector2 = person.home
	var at := home
	var t := day * 24.0
	if rng.randf() < stay_home_chance:
		return
	var weekday_work: bool = weekday < 5 and not (person.job as Dictionary).is_empty()
	if weekday_work:
		t += rng.randf_range(7.2, 8.4)
		var job: Dictionary = person.job
		t = _walk_to(legs, t, at, job.at, walk_speed)
		at = job.at
		var until := day * 24.0 + rng.randf_range(16.3, 17.6)
		legs.append({"t0": t, "t1": until, "kind": "stay", "at": at, "inside": true})
		t = until
	# the things done today
	var count := rng.randi_range(0, 2) if weekday_work else rng.randi_range(1, 3)
	for _n in count:
		var kind := _pick_kind(rng, weekday, t - day * 24.0, weekday_work)
		var start := maxf(t, day * 24.0 + _window_start(kind, rng))
		if start - day * 24.0 > 22.0:
			break
		t = start
		match kind:
			"jog":
				var far := RoadNet.random_point(true)
				t = _walk_to(legs, t, at, far, 2.6)
				t = _walk_to(legs, t, far, home, 2.6)
				at = home
			"visit":
				var other := _people[rng.randi() % _people.size()]
				t = _walk_to(legs, t, at, other.home, walk_speed)
				var stay := rng.randf_range(0.6, 1.8)
				legs.append({"t0": t, "t1": t + stay, "kind": "stay", "at": other.home, "inside": true})
				t += stay
				at = other.home
			_:
				var place := _pick_place(kind, rng)
				var spot: Vector2 = place.at
				if place.has("spread"):
					spot += Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * float(place.spread)
				t = _walk_to(legs, t, at, spot, walk_speed)
				var stay := _dwell(kind, rng)
				legs.append({"t0": t, "t1": t + stay, "kind": "stay", "at": spot, "inside": kind in ["shop", "pub", "diner", "church", "work"]})
				t += stay
				at = spot
	if at.distance_to(home) > 3.0:
		_walk_to(legs, t, at, home, walk_speed)
		legs.append({"t0": legs[legs.size() - 1].t1, "t1": legs[legs.size() - 1].t1 + 100.0, "kind": "stay", "at": home, "inside": true})


func _pick_kind(rng: RandomNumberGenerator, weekday: int, hour: float, working: bool) -> String:
	if weekday == 6 and hour < 11.0 and rng.randf() < 0.45:
		return "church"
	var options: Array[Array] = [["shop", 30], ["park", 20], ["pier", 8], ["diner", 10], ["pub", 12], ["jog", 10], ["visit", 9]]
	if working:
		options = [["shop", 20], ["park", 12], ["diner", 10], ["pub", 22], ["jog", 8], ["visit", 8]]
	var total := 0
	for option in options:
		total += int(option[1])
	var roll := rng.randi() % total
	for option in options:
		roll -= int(option[1])
		if roll < 0:
			return String(option[0])
	return "shop"


func _window_start(kind: String, rng: RandomNumberGenerator) -> float:
	match kind:
		"pub":
			return rng.randf_range(18.0, 20.5)
		"diner":
			return rng.randf_range(11.5, 19.0)
		"jog":
			return rng.randf_range(6.3, 8.2) if rng.randf() < 0.5 else rng.randf_range(17.5, 19.5)
		"church":
			return rng.randf_range(9.0, 10.3)
		"pier":
			return rng.randf_range(6.5, 15.0)
	return rng.randf_range(9.0, 17.5)


func _dwell(kind: String, rng: RandomNumberGenerator) -> float:
	match kind:
		"shop":
			return rng.randf_range(0.2, 0.7)
		"park":
			return rng.randf_range(0.5, 2.0)
		"pier":
			return rng.randf_range(1.0, 3.0)
		"pub":
			return rng.randf_range(1.0, 2.5)
		"diner":
			return rng.randf_range(0.6, 1.5)
		"church":
			return 1.0
	return 0.5


func _pick_place(kind: String, rng: RandomNumberGenerator) -> Dictionary:
	var matching := PLACES.filter(func(p: Dictionary) -> bool: return p.kind == kind or (kind == "shop" and p.kind == "work" and p.id in ["Bank", "PostOffice"]))
	if matching.is_empty():
		matching = PLACES
	return matching[rng.randi() % matching.size()]


## Adds a walk from `from` to `to` to the legs, returns the time it ends.
func _walk_to(legs: Array, t: float, from: Vector2, to: Vector2, speed: float) -> float:
	var path := _walk_path(from, to)
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	var hours := length / speed * GameState.minutes_per_second / 60.0
	legs.append({"t0": t, "t1": t + hours, "kind": "walk", "path": path, "length": length})
	return t + hours


## By the pavement: out to the nearest road, along the roads (the right-hand pavement), and in again.
func _walk_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a: Dictionary = RoadNet.nearest_on_road(from)
	var b: Dictionary = RoadNet.nearest_on_road(to)
	var road := RoadNet.route(a.point, b.point)   # (not by way of the nearest road points: that doubled back)
	var side := float(a.width) * 0.5 + 1.3
	var out := PackedVector2Array([from])
	if road.size() >= 2:
		var kerb := RoadNet.shifted(road, side)
		out.append_array(kerb)
	out.append(to)
	return out


# ---------------------------------------------------------------------------------------------------- the clock
## Where `person` is now: {pos, heading, hidden}.
func _where(person: Dictionary, now: float) -> Dictionary:
	var legs: Array = person.legs
	for leg in legs:
		if now < leg.t0:
			break
		if now < leg.t1:
			if leg.kind == "stay":
				return {"pos": leg.at, "heading": Vector2.ZERO, "hidden": leg.inside}
			var span: float = leg.t1 - leg.t0
			var along: float = (now - leg.t0) / maxf(span, 0.0001) * leg.length
			return _along(leg.path, along)
	return {"pos": person.home, "heading": Vector2.ZERO, "hidden": true}


func _along(path: PackedVector2Array, distance: float) -> Dictionary:
	for i in range(1, path.size()):
		var segment := path[i - 1].distance_to(path[i])
		if distance <= segment or i == path.size() - 1:
			var f := clampf(distance / maxf(segment, 0.001), 0.0, 1.0)
			return {"pos": path[i - 1].lerp(path[i], f), "heading": (path[i] - path[i - 1]).normalized(), "hidden": false}
		distance -= segment
	return {"pos": path[path.size() - 1], "heading": Vector2.ZERO, "hidden": false}


func _process(delta: float) -> void:
	if _people.is_empty():
		return
	if _planned_day != GameState.day:
		_make_plans()
	var player := get_tree().get_first_node_in_group("players") as Node3D
	if player == null:
		return
	var now := _now()
	var player_at := Vector2(player.global_position.x, player.global_position.z)
	var created := 0
	for index in _people.size():
		var state := _where(_people[index], now)
		var pos: Vector2 = state.pos
		var near: bool = not state.hidden and pos.distance_to(player_at) < show_distance
		var body: WalkingNPC = _bodies.get(index)
		if not near:
			if body != null and not body.is_busy():
				body.queue_free()
				_bodies.erase(index)
			continue
		if body == null:
			if created > 0 or _bodies.size() >= max_visible:
				continue
			body = _scene.instantiate() as WalkingNPC
			body.employee_name = _people[index].name
			get_parent().add_child(body)
			body.global_position = Vector3(pos.x, 0.1, pos.y)
			body.got_back.connect(_resume_day.bind(index))
			_bodies[index] = body
			created += 1
		body.follow_schedule(Vector3(pos.x, 0.1, pos.y), state.heading, delta)   # (a person in a fight is left alone)
	_move_strollers(delta, player)
	_hit_by_cars(delta)


## How fast a person hit by `car` leaves it: with its speed ahead of it, up, and a little to the side they were nearest to,
## so they slide off the nose instead of riding on it.
func _thrown_by(car: Vehicle, body: Node3D) -> Vector3:
	var heading := car.get_forward() * car.speed
	var right := car.get_forward().cross(Vector3.UP)
	var rel := body.global_position - car.global_position
	var side := -1.0 if rel.dot(right) < 0.0 else 1.0
	return heading * 0.95 + right * side * 2.5 + Vector3.UP * clampf(1.8 + absf(car.speed) * 0.15, 2.5, 4.5)


## A moving car that touches a person throws them down. The ambulance comes.
func _hit_by_cars(delta: float) -> void:
	_vehicle_wait -= delta
	if _vehicle_wait > 0.0:
		return
	_vehicle_wait = 0.1
	_vehicles = get_tree().get_nodes_in_group("vehicles")
	var bodies: Array = _bodies.values()
	for stroller in _strollers:
		if is_instance_valid(stroller.body):
			bodies.append(stroller.body)
	for body: WalkingNPC in bodies:
		if body._blasted or body._combatant.down:
			continue
		for vehicle in _vehicles:
			var car := vehicle as Vehicle
			if car == null or absf(car.speed) < 3.5:
				continue
			if car.strikes(body.global_position, 0.3, 0.1):   # (its own size: a bicycle is far narrower than a car)
				body.blast(car.global_position, clampf(absf(car.speed) * 0.9, 4.0, 14.0), [car.get_rid()], _thrown_by(car, body))
				Stats.add(&"pedestrians_hit")
				Traffic.call_ambulance(body.global_position)
				break
