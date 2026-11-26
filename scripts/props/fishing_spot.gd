class_name FishingSpot
extends Interactable
## The end of the fishing pier. With a fishing rod in your hotbar you can fish: stand there for a few
## seconds (you can look around) and you catch a fish (perch or trout) that you can eat for energy and a
## little health. Without a rod it tells you where to buy one.

const FISH: Array[String] = ["perch", "perch", "trout"]
const FISHING_SECONDS := 7.0

@export var size: Vector3 = Vector3(1.0, 0.3, 0.4)


func _ready() -> void:
	# A bucket and a post to mark the spot (the pier itself is solid already).
	ApartmentKit.body_box(self, Vector3(0.45, 0.4, 0.45), Color(0.3, 0.45, 0.6))


func _has_rod(player: Player) -> bool:
	for slot in player.inventory.slots:
		var entry := slot as InventoryEntry
		if entry != null and entry.kind == InventoryEntry.Kind.ITEM and entry.item.id == &"fishing_rod":
			return true
	return false


func can_interact(who: Node) -> bool:
	return not (who as Player).busy


func get_prompt(who: Node) -> String:
	if not _has_rod(who as Player):
		return "Fishing spot - you need a fishing rod (the shop next to the lake)"
	return "Fish here"


func interact(who: Node) -> void:
	var player := who as Player
	if not _has_rod(player):
		GameState.notice.emit("You need a fishing rod. The fishing shop is by the lake.")
		return
	GameState.notice.emit("You cast your line...")
	player.start_activity(&"fishing", FISHING_SECONDS, 0.0, func() -> void: _catch(player))
	super(who)


func _catch(player: Player) -> void:
	var fish := ItemCatalog.find(FISH[randi() % FISH.size()])
	if fish == null:
		return
	if player.inventory.has_room():
		player.inventory.add(InventoryEntry.make_item(fish, null))
		GameState.notice.emit("You caught a %s!" % fish.display_name.to_lower())
	else:
		GameState.notice.emit("You caught a %s, but your hotbar is full - it got away." % fish.display_name.to_lower())
