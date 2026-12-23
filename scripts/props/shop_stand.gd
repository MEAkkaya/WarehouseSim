class_name ShopStand
extends Interactable
## A product on display in a shop: a small stand with a few of the product on top and a price tag. Click to
## buy ONE (it goes into your hotbar). Builds its own box, items and tag from `item`, so a shop is just a
## row of these. The stand's front is +z. Only off shift (the shops are for after work).
## Something too big for a pocket (ItemData.delivered, the bicycle) is stood outside instead, at `delivery`.

## Places in a row for what is delivered, and the metres between them.
const DELIVERY_PLACES := 4
const DELIVERY_GAP := 0.8

@export var item: ItemData
## Price in dollars (0 = the item's own `price`).
@export var price: int = 0
## How many of the product are shown on top.
@export var display_count: int = 4
@export var size: Vector3 = Vector3(0.9, 0.8, 0.5)
@export var color: Color = Color(0.62, 0.5, 0.36)
## How the goods are turned on the stand (zero = as they are; tall ones then lean back by themselves).
@export var display_turn_degrees: Vector3 = Vector3.ZERO
## A model to show instead of the plain counter (a rack, a cabinet, a plinth...), made to fit `size`, with
## its origin where this node's is.
@export var fixture: PackedScene
## Off when the fixture already shows the goods (the bat rack, the skateboard wall).
@export var show_goods: bool = true
## Height of the solid box you aim at, for fixtures taller than the height the goods stand at (0 = `size.y`).
@export var hit_height: float = 0.0
## Where the price tag goes (zero = on the front of the box).
@export var tag_at: Vector3 = Vector3.ZERO
## Size of the price tag's lettering (metres per font pixel).
@export var tag_pixel_size: float = 0.0028
## Where a `delivered` item is put down: a node outside the shop (its nose is the node's -z, the row goes along +x).
@export var delivery: NodePath

var _price_tag: Label3D


func _ready() -> void:
	_build_body()
	if item == null:
		return
	if show_goods:
		_place_items()
	_price_tag = ApartmentKit.label(self, "%s
$%d" % [item.display_name, _price()], _label_at(), tag_pixel_size, Color(0.1, 0.1, 0.1))


## The stand's own body (a counter); ShopBasket swaps it for the basket model.
func _build_body() -> void:
	ApartmentKit.body_shape(self, Vector3(size.x, maxf(size.y, hit_height), size.z))
	if fixture != null:
		add_child(fixture.instantiate())
		return
	var node := PropModel.add(self, "shop_stand")   # made 1 x 1 x 1
	node.scale = size
	PropModel.tint(node, color)


func _label_at() -> Vector3:
	if tag_at != Vector3.ZERO:
		return tag_at
	return Vector3(0, size.y * 0.55, size.z / 2.0 + 0.02)


## A few of the product, standing on the stand (the item visuals have their feet at their own origin).
func _place_items() -> void:
	var turn := display_turn_degrees
	if item.delivered:
		turn = Vector3(0.0, 90.0, 0.0)   # a bicycle is shown from the side
	# How wide one is as it stands: the goods must not run into each other, so wide ones are spread
	# further apart and fewer of them are put out.
	var sample := item.create_visual()
	var turned_sample := Transform3D(Basis.from_euler(turn * (PI / 180.0))) * item.measure_visual(sample)
	sample.free()
	var room := turned_sample.size.x + 0.02
	var count := clampi(floori(size.x / room), 1, maxi(display_count, 1))
	var step := minf(size.x / count, maxf(0.3, room))
	for i in count:
		var visual := item.create_visual()
		var bounds := item.measure_visual(visual)
		if turn != Vector3.ZERO:
			var basis := Basis.from_euler(turn * (PI / 180.0))
			var turned := Transform3D(basis) * bounds
			visual.basis = basis
			visual.position = Vector3((i - (count - 1) * 0.5) * step - turned.get_center().x,
					size.y - turned.position.y, -turned.get_center().z)
			add_child(visual)
			if item.delivered:
				# (the bicycle itself is what you aim at and click, not only the low stand under it)
				var shape := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = turned.size
				shape.shape = box
				shape.position = Vector3(0.0, size.y + turned.size.y / 2.0, 0.0)
				add_child(shape)
			continue
		var tall := bounds.size.y > 1.0
		visual.position = Vector3((i - (count - 1) * 0.5) * step, size.y, 0.0)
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
	if not item.get_effect_text().is_empty():
		extra.append(item.get_effect_text())
	if item.delivered:
		extra.append("left outside the shop")
	if not extra.is_empty():
		text += " (%s)" % ", ".join(extra)
	if GameState.bank < _price():
		text += " - you cannot afford it"
	return text


func interact(who: Node) -> void:
	var player := who as Player
	var spot: Variant = _delivery_spot() if item.delivered else null
	if item.garage_bike != &"" and Garage.owns_bike(item.garage_bike):
		player.hud.deny(false)   # (you have that bicycle already)
		Cues.shake(_price_tag)
		return
	# (no room: a full hotbar, or every place outside already has a vehicle standing on it)
	if (item.delivered and spot == null) or (not item.delivered and not player.inventory.has_room()):
		player.hud.deny(not item.delivered)
		Cues.shake(_price_tag)
		return
	if not GameState.spend_money(_price()):
		player.hud.deny()
		Cues.shake(_price_tag)
		return
	if item.delivered:
		var at: Transform3D = spot
		if item.garage_bike != &"":
			Garage.deliver_bike(item.garage_bike, at)
		else:
			Vehicle.spawn_from_item(item, player.get_parent(), at.origin, at.basis.get_euler().y)
	else:
		player.inventory.add(InventoryEntry.make_item(item, null))
	Stats.add(&"shop_purchases")
	Cues.play(self, &"coin", -10.0)
	super(who)


## The first place outside with no vehicle on it (a Transform3D), or null.
func _delivery_spot() -> Variant:
	var marker := get_node_or_null(delivery) as Node3D
	if marker == null:
		return null
	for i in DELIVERY_PLACES:
		var at := marker.global_transform.translated_local(Vector3(i * DELIVERY_GAP, 0.0, 0.0))
		var taken := get_tree().get_nodes_in_group("vehicles").any(
				func(node: Node) -> bool: return (node as Node3D).global_position.distance_to(at.origin) < DELIVERY_GAP * 0.8)
		if not taken:
			return at
	return null
