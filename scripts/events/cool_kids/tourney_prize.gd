class_name TourneyPrize
extends RefCounted
## What winning gives: the first win of each tournament its own prize, every later one money (CoolKids.win).

const DEVICE := "res://data/items/cosmic_platform.tres"


## Gives the prize for `kind` ("skate" / "bmx") and returns what to write under the table.
static func give(kind: String, player: Player, site: CoolKidsSite) -> String:
	if not CoolKids.win(kind):
		return "Prize: $%d" % CoolKids.REPEAT_PRIZE
	if kind == "bmx":
		CoolKids.eagle_bike = true
		Garage.register_eagle()
		site.bring_eagle_bike()
		return "Prize: the Eagle bike, waiting at the car park"
	var item := load(DEVICE) as ItemData
	if player.inventory.has_room():
		player.inventory.add(InventoryEntry.make_item(item, null))
		return "Prize: Cosmic Platform Device"
	HomeStorage.put(item)
	return "Prize: Cosmic Platform Device (in your wardrobe)"
