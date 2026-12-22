class_name ChimneySmoke
extends Node3D
## Slow puffs of smoke for a chimney: put the node at the chimney's mouth. Not drawn past `distance`.

## Metres from the camera past which the smoke is left out.
@export var distance: float = 90.0
## Where the breeze carries it.
@export var wind: Vector3 = Vector3(0.18, 0.12, 0.08)


func _ready() -> void:
	var smoke := Fx.make({amount = 14, lifetime = 5.0, one_shot = false, spread = 10.0, speed = [0.35, 0.6], gravity = wind,
			radius = 0.08, size = 0.55, grow = true, color = Color(0.82, 0.8, 0.78, 0.42)})
	smoke.visibility_range_end = distance
	add_child(smoke)
	smoke.emitting = true
