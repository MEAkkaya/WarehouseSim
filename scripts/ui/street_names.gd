class_name StreetNames
extends RefCounted
## The names of the streets, for the phone's map (and for explaining where things are). A street is named after the place on it
## (the nearest map place within reach of the road, the more important ones first: "Pizzeria Street", "Clinic Street"); a street with
## no place on it gets a number ("1st Street", "2nd Street"...), counted in the alphabetical order of the road nodes' names, so the
## numbers stay the same until roads are added or removed. Each place names at most one street and each street takes one place.
## Nothing is stored: it is worked out from TownLayout.ROADS and MapPlaces whenever the map is made.

const REACH := 30.0                 ## a place this close to the road's edge (m) can name it
const SKIP_ROADS: PackedStringArray = ["Driveway", "Footpath", "Farm", "Fishing", "Railway"]
## Places that make no street name ("Tunnel (north) Street", "Your flat Street").
const SKIP_PLACES: PackedStringArray = ["Tunnel", "Your flat", "Back room", "Cool Kids", "Car park", "Beach"]
const FIXED: Dictionary = {"MainRoad": "Highway", "Roundabout": "Roundabout"}


## {road node name: street name} for the roads of the town; `places` is MapPlaces.resolve.
static func build(places: Array[Dictionary]) -> Dictionary:
	var roads: Array[Dictionary] = []
	for road in TownLayout.ROADS:
		var skip := false
		for prefix in SKIP_ROADS:
			if String(road.name).begins_with(prefix):
				skip = true
		if not skip:
			roads.append(road)
	var names: Dictionary = {}
	for road in roads:
		if FIXED.has(road.name):
			names[road.name] = FIXED[road.name]
	# every (road, place) pair that is close enough, the nearest first (the more important place wins a tie)
	var pairs: Array[Dictionary] = []
	for r in roads.size():
		var road: Dictionary = roads[r]
		if names.has(road.name):
			continue
		for p in places.size():
			var place: Dictionary = places[p]
			if _skipped(String(place.name)):
				continue
			var away := TownLayout.distance_to_polyline(place.at as Vector2, road.points) - float(road.width) * 0.5
			if away < REACH:
				pairs.append({"road": r, "place": p, "score": away + p * 0.35})
	pairs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score < b.score)
	var used_places := {}
	for pair in pairs:
		var road: Dictionary = roads[pair.road]
		if names.has(road.name) or used_places.has(pair.place):
			continue
		used_places[pair.place] = true
		names[road.name] = "%s %s" % [_short(String(places[pair.place].name)), _kind(String(road.name))]
	# the rest are numbered
	var unnamed: Array[String] = []
	for road in roads:
		if not names.has(road.name):
			unnamed.append(String(road.name))
	unnamed.sort()
	for i in unnamed.size():
		names[unnamed[i]] = "%s Street" % _ordinal(i + 1)
	return names


static func _skipped(place_name: String) -> bool:
	for word in SKIP_PLACES:
		if place_name.begins_with(word):
			return true
	return false


## "Pizzeria (delivery job)" -> "Pizzeria".
static func _short(place_name: String) -> String:
	var cut := place_name.find(" (")
	var words := (place_name if cut < 0 else place_name.substr(0, cut)).split(" ")
	for i in words.size():
		words[i] = words[i].capitalize() if words[i] == words[i].to_lower() else words[i]   # ("Small diner" -> "Small Diner", "Vic's" stays)
	return " ".join(words)


## What the road node's name says it is ("TerraceRoad" -> Road, "MapleLane" -> Lane), else Street.
static func _kind(road_name: String) -> String:
	for kind in ["Road", "Lane", "Court"]:
		if road_name.ends_with(kind):
			return kind
	return "Street"


static func _ordinal(n: int) -> String:
	var tail := n % 100
	if tail >= 11 and tail <= 13:
		return "%dth" % n
	match n % 10:
		1: return "%dst" % n
		2: return "%dnd" % n
		3: return "%drd" % n
	return "%dth" % n
