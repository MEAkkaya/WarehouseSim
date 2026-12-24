class_name MapPlaces
extends RefCounted
## The places the navigation app's map marks with ICONS (MapView draws them; there is no text on the map, a name shows
## when you point at an icon). Each entry is a name, an icon file (assets/icons/map/<icon>.svg, or a .png of the same name
## which wins: replace them whenever you like), a colour for the round badge behind it, the map zoom from which it shows
## (1 = already on the whole-town view) and where it is: `node` is the path of a node under the world (so the icon follows
## the building when you move it in the editor), `at` a fixed (x, z) spot.
## Earlier entries win when two icons would overlap, so the list goes from the most to the least important.

const CIVIC := Color(0.24, 0.5, 0.85)
const HEALTH := Color(0.86, 0.26, 0.3)
const FOOD := Color(0.9, 0.46, 0.2)
const SHOP := Color(0.88, 0.62, 0.15)
const LEISURE := Color(0.25, 0.62, 0.4)
const ROAD := Color(0.4, 0.46, 0.58)
const WORK := Color(0.95, 0.78, 0.2)
const HOME := Color(0.2, 0.72, 0.78)
const NIGHT := Color(0.6, 0.32, 0.82)
const FARM := Color(0.62, 0.46, 0.26)
const INDUSTRY := Color(0.5, 0.52, 0.58)

const LIST: Array[Dictionary] = [
	# the whole town
	# (on the map only on the days of the event)
	{"name": "Cool Kids event", "icon": "skate", "color": NIGHT, "zoom": 1.0, "at": Vector2(232.0, 68.0), "event": true},
	{"name": "Warehouse (work)", "icon": "warehouse", "color": WORK, "zoom": 1.0, "at": Vector2(0.0, 12.0)},
	{"name": "Your flat", "icon": "home", "color": HOME, "zoom": 1.0, "node": "Town/Buildings/Apartments/HomeApartment"},
	{"name": "Clinic", "icon": "clinic", "color": HEALTH, "zoom": 1.0, "node": "Town/Buildings/TownCentre/Clinic"},
	{"name": "Pizzeria (delivery job)", "icon": "pizza", "color": FOOD, "zoom": 1.0, "node": "Town/Props/Street/Big/Pizzeria1"},
	{"name": "Vic's Autos", "icon": "car", "color": ROAD, "zoom": 1.0, "node": "Town/CarSpots/CarDealer"},
	{"name": "Train station", "icon": "station", "color": ROAD, "zoom": 1.0, "node": "Town/Buildings/Station/StationHall"},
	{"name": "Gas station", "icon": "fuel", "color": ROAD, "zoom": 1.0, "node": "Town/Props/Street/Big/GasStation1"},
	{"name": "Bank", "icon": "bank", "color": CIVIC, "zoom": 1.0, "node": "Town/Buildings/TownCentre/Bank"},
	{"name": "Police station", "icon": "police", "color": CIVIC, "zoom": 1.0, "node": "Town/Buildings/PoliceStation"},
	{"name": "Waffle Diner", "icon": "diner", "color": FOOD, "zoom": 1.0, "node": "Town/Buildings/WaffleDiner"},
	{"name": "Theatre", "icon": "theatre", "color": NIGHT, "zoom": 1.0, "node": "Town/Props/Street/Big/TheatreFront1"},
	{"name": "Back room (gambling flat)", "icon": "dice", "color": NIGHT, "zoom": 1.0, "node": "Town/Buildings/Apartments/AptGamble"},
	{"name": "Fishing pier", "icon": "anchor", "color": LEISURE, "zoom": 1.0, "node": "Town/Buildings/TownCentre/Pier"},
	{"name": "Church", "icon": "church", "color": CIVIC, "zoom": 1.0, "node": "Town/Buildings/TownCentre/Church"},
	{"name": "Factory", "icon": "factory", "color": INDUSTRY, "zoom": 1.0, "node": "Town/Buildings/Industrial/Factory01"},
	{"name": "Farm", "icon": "barn", "color": FARM, "zoom": 1.0, "node": "Town/Buildings/Farms/Barn2"},
	{"name": "School", "icon": "school", "color": CIVIC, "zoom": 1.0, "node": "Town/Buildings/Fill/School1"},
	{"name": "Fire station", "icon": "fire", "color": HEALTH, "zoom": 1.0, "node": "Town/Buildings/Fill/FireStation1"},
	{"name": "Tunnel (north)", "icon": "tunnel", "color": ROAD, "zoom": 1.0, "node": "Town/Tunnels/TunnelNorth"},
	{"name": "Tunnel (west)", "icon": "tunnel", "color": ROAD, "zoom": 1.0, "node": "Town/Tunnels/TunnelWest"},
	# a closer look
	{"name": "Market", "icon": "shop", "color": SHOP, "zoom": 1.7, "node": "Town/Buildings/TownCentre/Market"},
	{"name": "Hardware store", "icon": "hammer", "color": SHOP, "zoom": 1.7, "node": "Town/Buildings/TownCentre/Hardware"},
	{"name": "Pharmacy", "icon": "pharmacy", "color": HEALTH, "zoom": 1.7, "node": "Town/Buildings/TownCentre/Pharmacy"},
	{"name": "Bakery", "icon": "bread", "color": FOOD, "zoom": 1.7, "node": "Town/Buildings/TownCentre/Bakery"},
	{"name": "Pub", "icon": "pub", "color": FOOD, "zoom": 1.7, "node": "Town/Buildings/TownCentre/Pub"},
	{"name": "Library", "icon": "library", "color": CIVIC, "zoom": 1.7, "node": "Town/Buildings/TownCentre/Library"},
	{"name": "Post office", "icon": "post", "color": CIVIC, "zoom": 1.7, "node": "Town/Buildings/TownCentre/PostOffice"},
	{"name": "Barber", "icon": "barber", "color": SHOP, "zoom": 1.7, "node": "Town/Buildings/TownCentre/Barber"},
	{"name": "Furniture store", "icon": "sofa", "color": SHOP, "zoom": 1.7, "node": "Town/Buildings/TownCentre/FurnitureStore"},
	{"name": "Sports shop", "icon": "ball", "color": SHOP, "zoom": 1.7, "node": "Town/Buildings/TownCentre/SportsShop"},
	{"name": "Fishing shop", "icon": "fish", "color": SHOP, "zoom": 1.7, "node": "Town/Buildings/TownCentre/FishingShop"},
	{"name": "Central park", "icon": "tree", "color": LEISURE, "zoom": 1.7, "node": "Town/Props/CentralPark"},
	{"name": "Dog park", "icon": "tree", "color": LEISURE, "zoom": 1.7, "node": "Town/Props/Park"},
	{"name": "Skate park", "icon": "skate", "color": LEISURE, "zoom": 1.7, "node": "Town/Props/FarmSkatePark"},
	{"name": "Beach", "icon": "umbrella", "color": LEISURE, "zoom": 1.7, "node": "Town/Lakes/BeachSand"},
	{"name": "Car park", "icon": "parking", "color": ROAD, "zoom": 1.7, "node": "Town/Props/ParkingLot"},
	{"name": "Motel", "icon": "bed", "color": SHOP, "zoom": 1.7, "node": "Town/Buildings/FillTown/Motel1"},
	{"name": "Auto repair", "icon": "wrench", "color": ROAD, "zoom": 1.7, "node": "Town/Buildings/FillTown/AutoRepair1"},
	{"name": "Starlit Curios", "icon": "crystal", "color": NIGHT, "zoom": 1.7, "node": "Town/Buildings/Outskirts/MysticShop"},
	{"name": "Cafe", "icon": "cafe", "color": FOOD, "zoom": 1.7, "node": "Town/Buildings/Fill/Cafe1"},
	{"name": "Corner shop", "icon": "shop", "color": SHOP, "zoom": 2.2, "node": "Town/Buildings/Fill/CornerShop1"},
	{"name": "Small library", "icon": "library", "color": CIVIC, "zoom": 2.2, "node": "Town/Buildings/Fill/LibrarySmall1"},
	{"name": "Small diner", "icon": "diner", "color": FOOD, "zoom": 2.2, "node": "Town/Buildings/FillTown/DinerSmall1"},
]


## The list with the positions worked out: [{name, icon, color, zoom, at (x, z)}]. Entries whose node is missing are left out.
static func resolve(world: Node) -> Array[Dictionary]:
	var places: Array[Dictionary] = []
	for entry in LIST:
		var at := Vector2.ZERO
		if entry.has("node"):
			var node := world.get_node_or_null(NodePath(entry.node)) as Node3D
			if node == null:
				continue
			at = Vector2(node.global_position.x, node.global_position.z)
		else:
			at = entry.at
		places.append({"name": entry.name, "icon": entry.icon, "color": entry.color, "zoom": entry.zoom, "at": at, "event": entry.get("event", false)})
	return places
