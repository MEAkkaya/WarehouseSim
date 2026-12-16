class_name ShopBasket
extends ShopStand
## A grocery basket full of one product (the market's shelves): the same "click to buy one" as a ShopStand,
## but drawn as the grocery_basket model (an open crate on legs, open side facing +z) with the produce heaped in it.

## Scale of the basket model (native size about 2 x 3.3 x 3.3 m): 0.27 gives a basket about 0.55 m wide.
@export var basket_scale: float = 0.27

const MODEL := preload("res://assets/models/grocery_basket.glb")


func _build_body() -> void:
	# The model's lowest point (the legs) is at y = -0.7045 native: lift it so the legs stand on the floor.
	var model := MODEL.instantiate() as Node3D
	model.scale = Vector3.ONE * basket_scale
	model.position = Vector3(0, 0.7045 * basket_scale, 0)
	add_child(model)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 2.5, 3.0) * basket_scale
	shape.shape = box
	shape.position = Vector3(0, 1.25 * basket_scale, -0.3 * basket_scale)
	add_child(shape)


func _label_at() -> Vector3:
	return Vector3(0, 1.1 * basket_scale, 1.4 * basket_scale)


## The produce lies in rows on the crate's floor, which slopes up at 45 degrees towards the back, a bit larger
## than life so it reads from a distance. Every piece stands clear of the wood and of its neighbours: big
## produce is shown a little smaller, and what does not fit on the floor goes in a second layer on top.
func _place_items() -> void:
	const GAP := 0.008
	var sample := item.create_visual()
	var native := item.measure_visual(sample).size
	sample.free()
	# The crate's floor in the basket's native units: 1.9 wide, its front end at z = 0.36 and y = 1.23
	# at the front, rising as far as z = -1.0.
	var goods_scale := minf(1.25, 0.75 * basket_scale / native.x)
	var goods := native * goods_scale
	var columns := clampi(floori(1.6 * basket_scale / (goods.x + GAP)), 1, 4)
	var rows := clampi(floori(1.3 * basket_scale / (goods.z + GAP)), 1, 3)
	var count := mini(maxi(display_count, 1), columns * rows * 2)
	for i in count:
		var visual := item.create_visual()
		var column := i % columns
		var row := (i / columns) % rows
		var layer := i / (columns * rows)
		var z := 0.34 * basket_scale - goods.z / 2.0 - row * (goods.z + GAP)
		# (the floor is highest under the back edge of the piece)
		var floor_y := 1.596 * basket_scale - (z - goods.z / 2.0)
		visual.scale = Vector3.ONE * goods_scale
		visual.position = Vector3((column - (columns - 1) * 0.5) * (goods.x + GAP),
				floor_y + 0.004 + layer * (goods.y + GAP), z)
		add_child(visual)
