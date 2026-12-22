@tool
class_name NamePost
extends Node3D
## A street name post (assets/models/street/name_post.glb): the upper blade runs along local X and reads `street`,
## the lower one along local Z and reads `cross_street`. The lettering is on both sides.

@export var street: String = "High St"
@export var cross_street: String = "Green St"


func _ready() -> void:
	_letter(street, 2.62, 0.0)
	_letter(cross_street, 2.42, PI * 0.5)


func _letter(text: String, height: float, turn: float) -> void:
	for side: float in [0.0, PI]:
		var label := Label3D.new()
		label.text = text
		label.font = load("res://assets/fonts/LilitaOne-Regular.ttf") if ResourceLoader.exists("res://assets/fonts/LilitaOne-Regular.ttf") else null
		label.font_size = 52
		label.pixel_size = 0.0022
		label.outline_size = 0
		label.modulate = Color(0.96, 0.94, 0.86)
		label.double_sided = false
		label.visibility_range_end = 45.0
		label.basis = Basis(Vector3.UP, turn + side)
		label.position = Vector3(0.0, height, 0.0) + label.basis.z * 0.04
		add_child(label)
		if label.text.length() > 12:
			label.font_size = 42
