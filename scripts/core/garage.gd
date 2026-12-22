extends Node
## The cars the player owns (autoload "Garage") and the free "reset" of the town when you go home or to work.
##
## - Cars are bought at Vic's Autos (CarDealer, by the car park). A bought car appears in a free bay of the car park (the Autopark
##   markers under `Town/CarSpots` in world.tscn: see CarSpots).
## - The ACTIVE car is the owned one you drove last. Whenever you go into your flat or the warehouse (a CarZone / the lobby),
##   the active car is made whole again and waits in front of that building, and the town is tidied: smashed street props are put
##   back, loose debris and tyre marks go away (that frees memory too), burnt-out wrecks are made whole where they stood.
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

## [{uid, model}] in the order they were bought.
var owned: Array[Dictionary] = []
var active_uid: int = -1
## Where the active car waits now: &"home", &"warehouse" or &"autopark".
var active_place: StringName = &"autopark"

var _next_uid: int = 1
var _spots: Node3D = null
var _cars: Dictionary = {}   # uid -> Car


# ---------------------------------------------------------------------------------------------------- the world
## The CarSpots node of a world calls this when it is ready: the owned cars are put in the world.
func attach(spots: Node3D) -> void:
	_spots = spots
	_cars.clear()
	for entry in owned:
		_spawn(entry, true)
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
	var uid := get_uid_of(car)
	if uid >= 0 and uid != active_uid:
		active_uid = uid
		active_place = &"autopark"
		changed.emit()


## The player went into the flat or the warehouse (`place` = &"home" / &"warehouse"): the active car comes to the door, whole, and
## the town is tidied up.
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
	if loading and entry.uid == active_uid and active_place != &"autopark":
		spot = _spots.get_node_or_null(NodePath(String(active_place).capitalize())) as Node3D
	if spot == null:
		var bay := _free_bay()
		spot = _spots.get_node_or_null(NodePath("Autopark%d" % maxi(bay, 1))) as Node3D
	var parent := _spots.get_parent().get_node_or_null("Vehicles")
	if parent == null:
		parent = _spots.get_parent()
	parent.add_child(car)
	if spot != null:
		car.global_transform = spot.global_transform
	_cars[entry.uid] = car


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
	return {"owned": list, "active": active_uid, "place": String(active_place), "next": _next_uid}


func load_save_data(data: Dictionary) -> void:
	owned.clear()
	for entry in data.get("owned", []):
		owned.append({"uid": int(entry.uid), "model": StringName(entry.model)})
	active_uid = int(data.get("active", -1))
	active_place = StringName(data.get("place", "autopark"))
	_next_uid = int(data.get("next", owned.size() + 1))


func reset() -> void:
	owned.clear()
	active_uid = -1
	active_place = &"autopark"
	_next_uid = 1
	_cars.clear()
