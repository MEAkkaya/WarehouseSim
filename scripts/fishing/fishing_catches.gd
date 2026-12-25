class_name FishingCatches
extends RefCounted
## What the lakes give up: four TIERS (common, rare, epic, legendary), each with ONE fish and ONE piece of trash.
## Both are items in data/items with `trash = true` (the collection bin by the fishing shop pays their `price`).
## `heavy` (0..1): heavier things come up slower and bend the rod more.
## The tier is rolled first (`TIER_ODDS`), then fish or trash 50:50. A better rod (`ItemData.rod_tier`, 0..3) nudges the odds:
## each rod step makes common a bit rarer and the other tiers likelier (`ROD_SHIFT`: legendary x1.5 per step).

const TIERS: Array[StringName] = [&"common", &"rare", &"epic", &"legendary"]
const TIER_ODDS: Array[float] = [64.0, 25.0, 9.0, 2.0]
const ROD_SHIFT: Array[float] = [-0.07, 0.12, 0.25, 0.5]
const TITLES := {&"common": "Common", &"rare": "Rare", &"epic": "Epic", &"legendary": "Legendary"}
const TABLE: Array[Dictionary] = [
	{"tier": 0, "id": "fish_perch", "heavy": 0.2},
	{"tier": 0, "id": "trash_tin_can", "heavy": 0.1},
	{"tier": 1, "id": "fish_trout", "heavy": 0.35},
	{"tier": 1, "id": "trash_boot", "heavy": 0.4},
	{"tier": 2, "id": "fish_carp", "heavy": 0.6},
	{"tier": 2, "id": "trash_phone", "heavy": 0.25},
	{"tier": 3, "id": "fish_koi", "heavy": 0.8},
	{"tier": 3, "id": "trash_watch", "heavy": 0.35},
]


## The chance of each tier (they add up to 1) with a rod of `rod_tier`; `luck` (rain) adds a little to the rarer ones.
static func get_tier_chances(rod_tier: int = 0, luck: float = 0.0) -> Array[float]:
	var weights: Array[float] = []
	var total := 0.0
	for i in TIERS.size():
		var weight := TIER_ODDS[i] * (1.0 + ROD_SHIFT[i] * float(rod_tier))
		if i > 0:
			weight *= 1.0 + luck
		weights.append(maxf(weight, 0.0))
		total += weights[i]
	for i in weights.size():
		weights[i] /= total
	return weights


## Picks a catch: {tier, id (with its size, see FishSizes), heavy, length (m, 0 = not a fish)}.
static func roll(rod_tier: int = 0, luck: float = 0.0) -> Dictionary:
	var chances := get_tier_chances(rod_tier, luck)
	var pick := randf()
	var tier := 0
	for i in chances.size():
		pick -= chances[i]
		if pick <= 0.0:
			tier = i
			break
	var fish := randf() < 0.5
	var matches: Array[Dictionary] = []
	for line in TABLE:
		if line.tier == tier:
			matches.append(line)
	var chosen := matches[0] if fish else matches[1]
	if ItemCatalog.find(chosen.id) == null:
		chosen = matches[1 - (0 if fish else 1)]
	var caught := chosen.duplicate()
	var item := ItemCatalog.find(caught.id)
	caught["length"] = 0.0
	if item != null and item.sized:
		item = ItemCatalog.sized(item, FishSizes.roll(item))
		caught["id"] = String(item.id)
		caught["length"] = item.length
		caught["heavy"] = clampf(caught.heavy + 0.12 * log(item.size_factor) / log(2.0), 0.0, 1.0)
	return caught
