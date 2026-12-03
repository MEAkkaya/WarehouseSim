class_name PickupRow
extends Control
## One row of the PickupFeed (scenes/ui/pickup_row.tscn: restyle it there): icon, name, count.

const GAIN := Color(0.55, 1.0, 0.55)
const LOSS := Color(1.0, 0.5, 0.42)

var title: String = ""
var count: int = 0
var money: bool = false
var age: float = 0.0           ## seconds since it appeared or last grew
var born: float = 0.0          ## seconds since it appeared
var leaving: float = -1.0      ## seconds into fading away (negative = staying)

var _bump: float = 0.0

@onready var _panel: Control = $Panel
@onready var _icon: TextureRect = $Panel/Box/Icon
@onready var _name: Label = $Panel/Box/Name
@onready var _count: Label = $Panel/Box/Count


func setup(icon: Texture2D, new_title: String, amount: int, is_money: bool) -> void:
	title = new_title
	count = amount
	money = is_money
	_icon.texture = icon
	_name.text = title
	_write()


## More of the same arrived while the row is still up.
func grow(amount: int) -> void:
	count += amount
	age = 0.0
	_bump = 1.0
	_write()


func _write() -> void:
	var digits := str(absi(count))
	var grouped := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			grouped += ","
		grouped += digits[i]
	_count.text = ("+" if count >= 0 else "-") + ("$" if money else "") + grouped
	_count.add_theme_color_override("font_color", GAIN if count >= 0 else LOSS)


## Slides in from the left edge, and kicks a little when its count grows.
func animate(delta: float) -> void:
	_bump = move_toward(_bump, 0.0, delta * 4.0)
	var arrive := 1.0 - clampf(born / 0.22, 0.0, 1.0)
	_panel.position.x = _bump * 8.0 - arrive * arrive * 70.0 if _bump > 0.0 or arrive > 0.0 else 0.0
	_count.pivot_offset = _count.size / 2.0
	_count.scale = Vector2.ONE * (1.0 + 0.25 * _bump)
