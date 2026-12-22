extends Node
## Autoload `HomeStorage`: what is put away in the wardrobe at home, as item ids in SIZE places. Saved with the game.

signal changed

const SIZE := 24

var slots: Array[String] = []


func _ready() -> void:
	reset()


func reset() -> void:
	slots.clear()
	slots.resize(SIZE)
	slots.fill("")
	changed.emit()


## Puts one away in the first free place. False = the wardrobe is full.
func put(item: ItemData) -> bool:
	var index := slots.find("")
	if index == -1:
		return false
	slots[index] = String(item.id)
	changed.emit()
	return true


## The item in place `index` (null = nothing there).
func get_item(index: int) -> ItemData:
	return null if slots[index].is_empty() else ItemCatalog.find(slots[index])


## Takes it out.
func take(index: int) -> ItemData:
	var item := get_item(index)
	if item != null:
		slots[index] = ""
		changed.emit()
	return item


func get_save_data() -> Array:
	return slots.duplicate()


func load_save_data(data: Array) -> void:
	reset()
	for i in mini(data.size(), SIZE):
		var id := str(data[i])
		if not id.is_empty() and ItemCatalog.find(id) != null:
			slots[i] = id
	changed.emit()
