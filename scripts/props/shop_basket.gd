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


## The produce lies in a loose heap on the crate's tilted floor, a bit larger than life so it reads from a distance.
func _place_items() -> void:
	var count := maxi(display_count, 1)
	for i in count:
		var visual := item.create_visual()
		var col := i % 3
		var row := i / 3
		visual.scale = Vector3.ONE * 1.25
		visual.position = Vector3((col - 1) * 0.5 * basket_scale, 1.85 * basket_scale + row * 0.06, (-0.15 - 0.25 * row) * basket_scale + (col % 2) * 0.1 * basket_scale)
		visual.rotation.y = i * 1.7
		add_child(visual)
