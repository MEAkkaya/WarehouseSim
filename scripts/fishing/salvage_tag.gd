class_name SalvageTag
extends Node3D
## The paper tag on a fresh catch (scenes/props/salvage_tag.tscn): what it is, what the trash collection pays for it, and
## a star for each clean catch in a row. It is a thing in the world that Fishing holds up under the catch - nothing about
## the catch is written on the screen. The paper is assets/ui/fishing/tag.png.

var _age: float = 0.0


func fill(item: ItemData, stars: int) -> void:
	var title := $Name as Label3D
	title.text = item.display_name
	title.font_size = 92 if item.display_name.length() < 18 else 68
	($Price as Label3D).text = "$%d" % item.price
	for i in $Stars.get_child_count():
		var star := $Stars.get_child(i) as Sprite3D
		star.visible = i < stars
		# the row stays centred however many there are
		star.position.x = (i - (stars - 1) / 2.0) * 0.032


## Hangs it at `at`, facing the eye (`view` = the camera's basis); it swings to rest from its string.
func hang(at: Vector3, view: Basis, delta: float) -> void:
	_age += delta
	var swing := 0.35 * exp(-_age * 2.4) * sin(_age * 11.0)
	var pop := clampf(_age / 0.2, 0.0, 1.0)
	global_transform = Transform3D(view * Basis(Vector3.BACK, swing), at)
	scale = Vector3.ONE * (0.4 + 0.6 * pop + 0.12 * sin(PI * pop))
