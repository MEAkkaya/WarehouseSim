extends Node
## The cars the player owns (autoload "Garage") and the free "reset" of the town when you go home or to work.
##
## - Cars are bought at Vic's Autos (CarDealer, by the car park). A bought car appears in a free bay of the car park (the Autopark
##   markers under `Town/CarSpots` in world.tscn: see CarSpots).
## - The ACTIVE car is the owned one you drove last. Whenever you go into your flat or the warehouse (a CarZone / the lobby),
##   the active car is made whole again and waits in front of that building, and the town is tidied: smashed street props are put
##   back, loose debris and tyre marks go away (that frees memory too), burnt-out wrecks are made whole where they stood.
## - The same goes for bicycles: you start with the rusty one, the green one is bought at the sports shop and the Eagle bike
##   is the prize of the BMX run (CoolKidsSite keeps that one by the car park). The ACTIVE bicycle is the one you rode last: it waits
##   in front of your flat (the `HomeBike` marker, in the small park); the other registered bicycles stand in the `BikeBay` markers
##   by the car park.
## - So whenever you go into the flat or the warehouse the active car (on the pavement by your flat) and the active bicycle are
##   at home, the other cars and bicycles you own in the car park. A loaded game has them where you left them (Vehicle.from_save).
## - `last_used` is the vehicle you were on last, whoever owns it: the save keeps that one too (see SaveGame).
## - No fees anywhere: repairs are free, the point is only to have fun.

signal changed

## The cars for sale: name, scene, paint (the car's paint colour) and price.
const MODELS: Array[Dictionary] = [
	{"id": &"hatch_yellow", "name": "Hatchback (yellow)", "scene": "res://scenes/vehicles/car_hatch.tscn", "paint": Color(0.93, 0.75, 0.15), "price": 450},
	{"id": &"hatch_mint", "name": "Hatchback (mint)", "scene": "res://scenes/vehicles/car_hatch.tscn", "paint": Color(0.45, 0.78, 0.62), "price": 480},
	{"id": &"sedan_blue", "name": "Sedan (blue)", "scene": "res://scenes/vehicles/car_sedan.tscn", "paint": Color(0.20, 0.36, 0.55), "price": 950},
	{"id": &"sedan_black", "name": "Sedan (black)", "scene": "res://scenes/vehicles/car_sedan.tscn", "paint": Color(0.1, 0.1, 0.12), "price": 1050},
	{"id": &"suv_red", "name": "SUV (red)", "scene": "res://scenes/vehicles/car_suv.tscn", "paint": Color(0.60, 0.14, 0.12), "price": 1700},
	{"id": &"coupe_red", "name": "Sports coupe (crimson)", "scene": "res://scenes/vehicles/car_coupe.tscn", "paint": Color(0.72, 0.1, 0.12), "price": 3400},
]

## The bicycles: id, name and scene. `rusty` is yours from the start; the others are bought or won.
const BIKES: Array[Dictionary] = [
	{"id": &"rusty", "name": "Rusty bicycle", "scene": "res://scenes/props/bike_rusty.tscn"},
	{"id": &"green", "name": "Bicycle", "scene": "res://scenes/props/bike.tscn"},
]
## The Eagle bike (EagleBike): not made by the Garage, but it is one of the registered bicycles.
const EAGLE_ID := &"eagle"
const EAGLE_VEHICLE := &"eagle_bike"

## [{uid, model}] in the order they were bought.
var owned: Array[Dictionary] = []
var active_uid: int = -1
## Where the active car waits now: &"home", &"warehouse" or &"autopark".
var active_place: StringName = &"autopark"

## The ids of the bicycles you own (BIKES, and EAGLE_ID after the BMX run), and the one you rode last.
var bikes: Array[StringName] = [&"rusty"]
var active_bike: StringName = &"rusty"

## The vehicle the player got on last: theirs, a borrowed one or a stolen one (null = none, or it is gone).
var last_used: Vehicle = null

var _next_uid: int = 1
var _spots: Node3D = null
var _cars: Dictionary = {}   # uid -> Car
var _bikes: Dictionary = {}  # id -> Bicycle (the ones the Garage made)


# ---------------------------------------------------------------------------------------------------- the world
## The CarSpots node of a world calls this when it is ready: the owned cars are put in the world.
func attach(spots: Node3D) -> void:
	_spots = spots
	_cars.clear()
	_bikes.clear()
	for entry in owned:
		_spawn(entry, true)
	for id in bikes:
		_spawn_bike(id)
	changed.emit()


func get_model(id: StringName) -> Dictionary:
	for model in MODELS:
		if model.id == id:
			return model
	return {}


func is_owned_car(car: Vehicle) -> bool:
	return get_uid_of(car) >= 0


func get_uid_of(car: Vehicle) -> int:
	for uid in _cars:
		if _cars[uid] == car:
			return uid
	return -1


## Buys a car for `model_id`: pays and puts it in a free bay. False when it cannot be.
func buy(model_id: StringName) -> bool:
	var model := get_model(model_id)
	if model.is_empty() or _spots == null or _free_bay() < 0:
		return false
	if not GameState.spend_money(model.price):
		return false
	var entry := {"uid": _next_uid, "model": model_id}
	_next_uid += 1
	owned.append(entry)
	_spawn(entry, false)
	Stats.add(&"cars_bought")
	changed.emit()
	return true


func has_free_bay() -> bool:
	return _spots != null and _free_bay() >= 0


## The player got into a car: if it is one of theirs it is now the active one.
func on_driven(car: Vehicle) -> void:
	last_used = car
	var uid := get_uid_of(car)
	if uid >= 0 and uid != active_uid:
		active_uid = uid
		active_place = &"home"
		changed.emit()
	var id := get_bike_id_of(car)
	if id != &"" and id != active_bike:
		active_bike = id
		changed.emit()


## The bicycle you ride (the one at your flat at the start), or null before the world has made it.
func get_active_bike() -> Bicycle:
	var bike: Bicycle = _bikes.get(active_bike)
	return bike if is_instance_valid(bike) else null


## The id of an owned bicycle, or &"".
func get_bike_id_of(vehicle: Vehicle) -> StringName:
	if vehicle == null:
		return &""
	if vehicle.vehicle_id == EAGLE_VEHICLE:
		return EAGLE_ID
	for id in _bikes:
		if _bikes[id] == vehicle:
			return id
	return &""


func owns_bike(id: StringName) -> bool:
	return id in bikes


## The sports shop sells you bicycle `id`: it stands outside the shop at `at`, and is yours from now on.
func deliver_bike(id: StringName, at: Transform3D) -> void:
	if owns_bike(id) or _bike_scene(id) == "":
		return
	bikes.append(id)
	var bike := _make_bike(id)
	if bike != null:
		bike.place_at(at)
	changed.emit()


## The BMX run is won: the Eagle bike is one of yours (CoolKidsSite puts it by the car park).
func register_eagle() -> void:
	if not owns_bike(EAGLE_ID):
		bikes.append(EAGLE_ID)
		changed.emit()


## The player went into the flat or the warehouse (`place` = &"home" / &"warehouse"): the active car and bicycle come to the
## door, whole, the others go back to the car park, and the town is tidied up.
func enter_building(place: StringName) -> void:
	GameState.refresh_world()
	if _spots == null:
		return
	Debris.reset_all()
	TyreMarks.clear_all(self)
	for vehicle in get_tree().get_nodes_in_group("vehicles"):
		var car := vehicle as Car
		if car != null and car.rider == null and car.is_wrecked():
			car.restore()
	var active: Car = _cars.get(active_uid)
	if active != null and is_instance_valid(active) and active.rider == null:
		var spot := _spots.get_node_or_null(NodePath(String(place).capitalize())) as Node3D
		if spot != null:
			active.restore()
			active.place_at(spot.global_transform)
			active_place = place
	for uid in _cars:
		var other: Car = _cars[uid]
		if uid != active_uid and is_instance_valid(other) and other.rider == null:
			_park_in_bay(other)
	_tidy_bikes()
	changed.emit()


# ---------------------------------------------------------------------------------------------------- spawning
func _spawn(entry: Dictionary, loading: bool) -> void:
	var model := get_model(entry.model)
	if model.is_empty() or _spots == null:
		return
	var car := (load(model.scene) as PackedScene).instantiate() as Car
	car.vehicle_id = StringName("owned_%d" % entry.uid)
	car.paint = model.paint
	var spot: Node3D = null
	if loading and entry.uid == active_uid:
		spot = _spots.get_node_or_null(NodePath(String(active_place if active_place != &"autopark" else &"home").capitalize())) as Node3D
	if spot == null:
		var bay := _free_bay()
		spot = _spots.get_node_or_null(NodePath("Autopark%d" % maxi(bay, 1))) as Node3D
	var parent := _spots.get_parent().get_node_or_null("Vehicles")
	if parent == null:
		parent = _spots.get_parent()
	parent.add_child(car)
	if spot != null and not car.from_save:
		car.global_transform = spot.global_transform
	_cars[entry.uid] = car


## A car that is not the active one goes back to a free bay of the car park (nothing happens if it stands in one).
func _park_in_bay(car: Car) -> void:
	for child in _spots.get_children():
		if String(child.name).begins_with("Autopark"):
			var spot := child as Node3D
			if spot != null and car.global_position.distance_to(spot.global_position) < 2.4:
				return
	var bay := _free_bay()
	var target := _spots.get_node_or_null(NodePath("Autopark%d" % bay)) as Node3D if bay > 0 else null
	if target != null:
		car.restore()
		car.place_at(target.global_transform)


# ---------------------------------------------------------------------------------------------------- bicycles
func _bike_scene(id: StringName) -> String:
	for bike in BIKES:
		if bike.id == id:
			return bike.scene
	return ""


## Makes the bicycle `id` in the world (not placed yet).
func _make_bike(id: StringName) -> Bicycle:
	var path := _bike_scene(id)
	if path == "" or _spots == null:
		return null
	var bike := (load(path) as PackedScene).instantiate() as Bicycle
	bike.vehicle_id = StringName("owned_bike_%s" % id)
	var parent := _spots.get_parent().get_node_or_null("Vehicles")
	if parent == null:
		parent = _spots.get_parent()
	parent.add_child(bike)
	_bikes[id] = bike
	return bike


## At the start of a world: where the save says it was left, else the active bicycle in front of the flat and the others in the bays.
func _spawn_bike(id: StringName) -> void:
	if _bike_scene(id) == "" or _spots == null:
		return
	var bike := _make_bike(id)
	if bike != null and not bike.from_save:
		_put_bike(bike, id)


func _put_bike(bike: Vehicle, id: StringName) -> void:
	var spot := _bike_spot(id)
	if spot != null:
		bike.place_at(spot.global_transform)


## The marker a bicycle belongs on: the active one the HomeBike, the others "BikeBay<n>" (n = their place in `bikes`).
func _bike_spot(id: StringName) -> Node3D:
	if _spots == null:
		return null
	if id == active_bike:
		return _spots.get_node_or_null(^"HomeBike") as Node3D
	var n := 0
	for other in bikes:
		if other == EAGLE_ID or other == active_bike:
			continue
		n += 1
		if other == id:
			break
	return _spots.get_node_or_null(NodePath("BikeBay%d" % n)) as Node3D


## Going home: the active bicycle comes to the flat, the others (the ones the Garage made) go to their bays.
func _tidy_bikes() -> void:
	for id in _bikes:
		var bike: Bicycle = _bikes[id]
		if is_instance_valid(bike) and bike.rider == null:
			_put_bike(bike, id)
	if active_bike == EAGLE_ID:
		for vehicle in get_tree().get_nodes_in_group("vehicles"):
			var eagle := vehicle as Vehicle
			if eagle != null and eagle.vehicle_id == EAGLE_VEHICLE and eagle.rider == null:
				var home := _spots.get_node_or_null(^"HomeBike") as Node3D
				if home != null:
					eagle.place_at(home.global_transform)


## The number of a free bay (1-based; Autopark1...), or -1.
func _free_bay() -> int:
	var count := 0
	for child in _spots.get_children():
		if String(child.name).begins_with("Autopark"):
			count += 1
	for number in range(1, count + 1):
		var spot := _spots.get_node_or_null(NodePath("Autopark%d" % number)) as Node3D
		if spot == null:
			continue
		var taken := false
		for car: Car in _cars.values():
			if is_instance_valid(car) and car.global_position.distance_to(spot.global_position) < 2.4:
				taken = true
				break
		if not taken:
			for vehicle in get_tree().get_nodes_in_group("vehicles"):
				if (vehicle as Node3D).global_position.distance_to(spot.global_position) < 2.2:
					taken = true
					break
		if not taken:
			return number
	return -1


# ---------------------------------------------------------------------------------------------------- saving
func get_save_data() -> Dictionary:
	var list: Array = []
	for entry in owned:
		list.append({"uid": entry.uid, "model": String(entry.model)})
	var ids: Array = []
	for id in bikes:
		ids.append(String(id))
	return {"owned": list, "active": active_uid, "place": String(active_place), "next": _next_uid, "bikes": ids, "active_bike": String(active_bike)}


func load_save_data(data: Dictionary) -> void:
	owned.clear()
	for entry in data.get("owned", []):
		owned.append({"uid": int(entry.uid), "model": StringName(entry.model)})
	active_uid = int(data.get("active", -1))
	active_place = StringName(data.get("place", "autopark"))
	_next_uid = int(data.get("next", owned.size() + 1))
	bikes.clear()
	for id in data.get("bikes", ["rusty"]):
		bikes.append(StringName(id))
	if not &"rusty" in bikes:
		bikes.push_front(&"rusty")
	active_bike = StringName(data.get("active_bike", "rusty"))
	if not active_bike in bikes:
		active_bike = &"rusty"


func reset() -> void:
	owned.clear()
	active_uid = -1
	active_place = &"autopark"
	_next_uid = 1
	_cars.clear()
	_bikes.clear()
	last_used = null
	bikes = [&"rusty"]
	active_bike = &"rusty"
