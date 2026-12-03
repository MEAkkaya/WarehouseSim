class_name FishingCatches
extends RefCounted
## What the lakes give up. For now only trash: each line is an item in data/items (trash = true, its price is what the
## collection bin pays), how often it bites (`odds`, relative) and how hard it is to land (`heavy`, 0..1: heavier things
## reel in slower and drag harder). To add a catch: make the item and add a line here.

const TABLE: Array[Dictionary] = [
	{"id": "trash_tin_can", "odds": 22.0, "heavy": 0.1},
	{"id": "trash_soda_can", "odds": 22.0, "heavy": 0.05},
	{"id": "trash_bottle", "odds": 18.0, "heavy": 0.15},
	{"id": "trash_newspaper", "odds": 12.0, "heavy": 0.25},
	{"id": "trash_boot", "odds": 12.0, "heavy": 0.4},
	{"id": "trash_bag", "odds": 7.0, "heavy": 0.7},
	{"id": "trash_tyre", "odds": 5.0, "heavy": 0.95},
	{"id": "trash_battery", "odds": 3.5, "heavy": 0.85},
	{"id": "trash_duck", "odds": 3.0, "heavy": 0.1},
	{"id": "trash_phone", "odds": 2.0, "heavy": 0.2},
	{"id": "trash_watch", "odds": 0.6, "heavy": 0.35},
]


## Picks a catch. `luck` (0 = none) makes the things worth $4 or more bite more often.
static func roll(luck: float = 0.0) -> Dictionary:
	var odds: Array[float] = []
	var total := 0.0
	for line in TABLE:
		var item := ItemCatalog.find(line.id)
		var chance: float = line.odds if item != null else 0.0
		if item != null and item.price >= 4:
			chance *= 1.0 + luck
		odds.append(chance)
		total += chance
	var pick := randf() * total
	for i in TABLE.size():
		pick -= odds[i]
		if pick <= 0.0 and odds[i] > 0.0:
			return TABLE[i]
	return TABLE[0]


## The colour a catch is announced in: grey junk, green, blue, gold.
static func colour(item: ItemData) -> Color:
	if item.price >= 15:
		return Color(1.0, 0.8, 0.25)
	if item.price >= 5:
		return Color(0.45, 0.75, 1.0)
	if item.price >= 2:
		return Color(0.55, 0.92, 0.55)
	return Color(0.85, 0.85, 0.85)
