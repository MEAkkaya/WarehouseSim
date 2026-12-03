class_name ShopStand
extends Interactable
## A product on display in a shop: a small stand with a few of the product on top and a price tag. Click to
## buy ONE (it goes into your hotbar). Builds its own box, items and tag from `item`, so a shop is just a
## row of these. The stand's front is +z. Only off shift (the shops are for after work).

@export var item: ItemData
## Price in dollars (0 = the item's own `price`).
@export var price: int = 0
## How many of the product are shown on top.
@export var display_count: int = 4
@export var size: Vector3 = Vector3(0.9, 0.8, 0.5)
@export var color: Color = Color(0.62, 0.5, 0.36)


func _ready() -> void:
	_build_body()
	if item == null:
		return
	_place_items()
	ApartmentKit.label(self, "%s
$%d" % [item.display_name, _price()], _label_at(), 0.0028, Color(0.1, 0.1, 0.1))


## The stand's own body (a box); ShopBasket swaps it for the basket model.
func _build_body() -> void:
	ApartmentKit.body_box(self, size, color)


func _label_at() -> Vector3:
	return Vector3(0, size.y * 0.55, size.z / 2.0 + 0.02)


## A few of the product, standing on the stand (the item visuals have their feet at their own origin).
func _place_items() -> void:
	var step := minf(size.x / maxf(display_count, 1.0), 0.3)
	for i in display_count:
		var visual := item.create_visual()
		var bounds := item.measure_visual(visual)
		var tall := bounds.size.y > 1.0
		visual.position = Vector3((i - (display_count - 1) * 0.5) * step, size.y, 0.0)
		if tall:
			visual.rotation.x = -0.25   # a ladder, a rod: leaning on the wall
			visual.position.z = -size.z / 2.0 + 0.1
		add_child(visual)
		if tall:
			break


func _price() -> int:
	return price if price > 0 else item.price


## Handled over and over, so it stays on the left mouse button (see Interactor).
func get_use_action() -> StringName:
	return &"interact"


func can_interact(who: Node) -> bool:
	return item != null and not GameState.on_shift and not (who as Player).busy


func get_prompt(_who: Node) -> String:
	var text := "Buy %s - $%d" % [item.display_name, _price()]
	var extra: PackedStringArray = []
	if item.health_restore > 0.0:
		extra.append("+%d health" % roundi(item.health_restore))
	if item.energy_restore > 0.0:
		extra.append("+%d energy" % roundi(item.energy_restore))
	if not extra.is_empty():
		text += " (%s)" % ", ".join(extra)
	if GameState.bank < _price():
		text += " - you cannot afford it"
	return text


func interact(who: Node) -> void:
	var player := who as Player
	if not player.inventory.has_room():
		GameState.notice.emit("Your hotbar is full.")
		return
	if not GameState.spend_money(_price()):
		GameState.notice.emit("You cannot afford %s ($%d)." % [item.display_name, _price()])
		return
	player.inventory.add(InventoryEntry.make_item(item, null))
	Stats.add(&"shop_purchases")
	GameState.notice.emit("Bought %s for $%d." % [item.display_name, _price()])
	super(who)
