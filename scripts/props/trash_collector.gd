class_name TrashCollector
extends Interactable
## The trash collection by the fishing shop (scenes/props/trash_collector.tscn): it pays for the junk fished out of
## the lakes. Click it to hand in all the trash in your hotbar, or throw a piece into the bin. What an item is worth
## is its `price` (ItemData with `trash` on).

@onready var _mouth: Area3D = $Mouth


func _ready() -> void:
	_mouth.body_entered.connect(_dropped_in)


## The hotbar slots of `player` that hold trash.
func _trash_slots(player: Player) -> Array[int]:
	var found: Array[int] = []
	for i in player.inventory.size():
		var entry := player.inventory.slots[i]
		if entry != null and entry.kind == InventoryEntry.Kind.ITEM and entry.item.trash:
			found.append(i)
	return found


## Handled over and over, so it stays on the left mouse button (see Interactor).
func get_use_action() -> StringName:
	return &"interact"


func can_interact(who: Node) -> bool:
	return not (who as Player).busy


func get_prompt(who: Node) -> String:
	var player := who as Player
	var slots := _trash_slots(player)
	if slots.is_empty():
		return "Trash collection - bring what you fish out of the lake"
	var worth := 0
	for i in slots:
		worth += player.inventory.slots[i].item.price
	return "Hand in %s (+$%d)" % ["1 piece of trash" if slots.size() == 1 else "%d pieces of trash" % slots.size(), worth]


func interact(who: Node) -> void:
	var player := who as Player
	var slots := _trash_slots(player)
	if slots.is_empty():
		GameState.notice.emit("Nothing to hand in. The lake is full of it: get a rod at the fishing shop.")
		return
	var worth := 0
	var names: PackedStringArray = []
	for i in slots:
		var item := player.inventory.slots[i].item
		worth += item.price
		names.append(item.display_name)
		player.inventory.remove_at(i)
	_pay(worth, slots.size())
	GameState.notice.emit("Handed in %s: +$%d" % [", ".join(names), worth])
	super(who)


## Something fell into the bin: if it is trash it is paid for (anything else stays in there).
func _dropped_in(body: Node3D) -> void:
	var thing := body as WorldItem
	if thing == null or thing.item == null or not thing.item.trash or thing.is_queued_for_deletion():
		return
	_pay(thing.item.price, 1)
	GameState.notice.emit("%s in the bin: +$%d" % [thing.item.display_name, thing.item.price])
	thing.queue_free()


func _pay(amount: int, pieces: int) -> void:
	GameState.add_money(amount)
	Stats.add(&"trash_handed_in", pieces)
	Stats.add(&"trash_money", amount)
	FishingSounds.play(self, &"coin", -9.0)
	# the money floats up out of the bin
	var label := Label3D.new()
	label.text = "+$%d" % amount
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.006
	label.font_size = 64
	label.outline_size = 16
	label.modulate = Color(0.45, 1.0, 0.45)
	label.no_depth_test = true
	add_child(label)
	label.position = Vector3(randf_range(-0.2, 0.2), 1.15, 0.2)
	var tween := label.create_tween().set_parallel(true)
	tween.tween_property(label, "position:y", 1.9, 1.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 1.3).set_delay(0.3)
	tween.chain().tween_callback(label.queue_free)
