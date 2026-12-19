class_name CarZone
extends Area3D
## A box that the player walks into to "arrive" somewhere: the active car is then brought to that place (Garage.enter_building).
## Used for the player's flat. (The warehouse reports itself: WarehouseSite.)

@export var place: StringName = &"home"


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	body_entered.connect(func(body: Node3D) -> void:
		if body is Player:
			Garage.enter_building(place))
