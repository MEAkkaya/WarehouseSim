class_name PickupFeed
extends VBoxContainer
## The "picked up" list at the bottom left of the screen (scenes/ui/pickup_feed.tscn; the phone has the bottom right):
## money and hotbar items coming and going, one row each - icon, name, count. A row stays a while, turns transparent and
## goes; they leave one after the other, oldest first. The same thing again while its row is still up adds to that row.
## Anything countable can be listed with `add`.

const ROW := preload("res://scenes/ui/pickup_row.tscn")

@export var stay_seconds: float = 4.0       ## how long a row is fully there
@export var fade_seconds: float = 0.9       ## turning transparent
@export var gap_seconds: float = 0.45       ## at least this long between two rows starting to leave
@export var max_rows: int = 6

## True while nothing can be seen (the screen is black): the rows wait.
var hold: bool = false

var _since_leave: float = 100.0


## `amount` is positive for received, negative for given away. With `is_money` it is written as dollars.
func add(icon: Texture2D, title: String, amount: int, is_money: bool = false) -> void:
	if amount == 0:
		return
	for row: PickupRow in get_rows():
		if row.leaving < 0.0 and row.title == title and row.money == is_money and signi(row.count) == signi(amount):
			row.grow(amount)
			move_child(row, -1)   # it is the newest again
			return
	var fresh := ROW.instantiate() as PickupRow
	add_child(fresh)
	fresh.setup(icon, title, amount, is_money)
	fresh.modulate.a = 0.0
	var rows := get_rows()
	for i in rows.size() - max_rows:   # too many: the oldest go at once
		remove_child(rows[i])
		rows[i].queue_free()


## Oldest (top) first.
func get_rows() -> Array[PickupRow]:
	var rows: Array[PickupRow] = []
	for child in get_children():
		var row := child as PickupRow
		if row != null and not row.is_queued_for_deletion():
			rows.append(row)
	return rows


func _process(delta: float) -> void:
	if hold:
		return
	_since_leave += delta
	for row: PickupRow in get_rows():
		row.age += delta
		row.born += delta
		row.animate(delta)
		if row.leaving < 0.0:
			row.modulate.a = clampf(row.born / 0.15, 0.0, 1.0)
			if row.age >= stay_seconds and _since_leave >= gap_seconds:
				row.leaving = 0.0
				_since_leave = 0.0
			continue
		row.leaving += delta
		row.modulate.a = 1.0 - clampf(row.leaving / fade_seconds, 0.0, 1.0)
		if row.leaving >= fade_seconds:
			# gone: its room closes up, so the rows above settle down gently
			row.custom_minimum_size.y = move_toward(row.custom_minimum_size.y, 0.0, delta * 260.0)
			if row.custom_minimum_size.y <= 0.0:
				row.queue_free()
