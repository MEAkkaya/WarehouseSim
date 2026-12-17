class_name Inventory
extends RefCounted
## A small hotbar: a fixed number of slots, one of which is selected.
## Small items and bills live here; boxes are too big and are carried in the
## hands instead (see Player.carried).
##
## Beside it are the EQUIPMENT slots, for what you wear: one per kind. Z shows them in place of the hotbar
## (`showing_equipment`); while they are shown your hands are empty (get_selected() is null).

## What can be worn. A new kind (a hat...) is one more name here and the same name in the item's `equip_slot`.
const EQUIPMENT_SLOTS: Array[StringName] = [&"glasses"]

## Emitted whenever slots or the selection change (the HUD redraws on this).
signal changed

var slots: Array[InventoryEntry] = []
var selected: int = 0
## What you wear, one entry (or null) for each of EQUIPMENT_SLOTS.
var equipment: Array[InventoryEntry] = []
var showing_equipment: bool = false
var equipment_selected: int = 0


func _init(size: int = 5) -> void:
	slots.resize(size)  # all null = all empty
	equipment.resize(EQUIPMENT_SLOTS.size())


func size() -> int:
	return slots.size()


func has_room() -> bool:
	return _first_free() != -1


func _first_free() -> int:
	for i in slots.size():
		if slots[i] == null:
			return i
	return -1


## Stores `entry` in the first free slot. Returns false if the hotbar is full.
func add(entry: InventoryEntry) -> bool:
	var index := _first_free()
	if index == -1:
		return false
	slots[index] = entry
	changed.emit()
	return true


## Empties every hotbar slot (what you wear stays on). `keep_own`: what is yours and not the job's (a vehicle in your
## pocket, something to wear) stays too.
func clear(keep_own: bool = false) -> void:
	for i in slots.size():
		if not (keep_own and slots[i] != null and slots[i].is_personal()):
			slots[i] = null
	changed.emit()


## The entry in the selected slot: what is in your hand. Null if empty, and while the equipment is shown.
func get_selected() -> InventoryEntry:
	return null if showing_equipment else slots[selected]


# ---- Equipment -----------------------------------------------------------------------
func show_equipment(shown: bool) -> void:
	if shown != showing_equipment:
		showing_equipment = shown
		changed.emit()


## Puts on what is in your hand; what you wore there before takes its place in the hotbar. False if it cannot be worn.
func equip_selected() -> bool:
	var entry := get_selected()
	if entry == null or not entry.is_equippable():
		return false
	var where := EQUIPMENT_SLOTS.find(entry.item.equip_slot)
	if where == -1:
		return false
	slots[selected] = equipment[where]
	equipment[where] = entry
	if entry.item.id == &"glasses":
		Stats.add(&"glasses_worn")
	changed.emit()
	return true


## Takes off what is in equipment slot `index`, into the hotbar. False if there is nothing there or no room.
func unequip(index: int) -> bool:
	var entry := equipment[index]
	if entry == null or not has_room():
		return false
	equipment[index] = null
	slots[_first_free()] = entry
	changed.emit()
	return true


## The item worn in the slot of that name, or null.
func get_worn(slot_name: StringName) -> ItemData:
	var where := EQUIPMENT_SLOTS.find(slot_name)
	return equipment[where].item if where != -1 and equipment[where] != null else null


## Puts `item` straight on (loading a save).
func wear(item: ItemData) -> void:
	var where := EQUIPMENT_SLOTS.find(item.equip_slot)
	if where != -1:
		equipment[where] = InventoryEntry.make_item(item, null)
		changed.emit()


## Empties slot `index`.
func remove_at(index: int) -> void:
	slots[index] = null
	changed.emit()


## Empties the selected slot and returns what was in it.
func remove_selected() -> InventoryEntry:
	if showing_equipment:
		return null
	var entry := slots[selected]
	slots[selected] = null
	changed.emit()
	return entry


## Number keys: the hotbar slot, or the equipment slot while those are shown.
func select(index: int) -> void:
	if showing_equipment:
		equipment_selected = clampi(index, 0, equipment.size() - 1)
		changed.emit()
		return
	index = clampi(index, 0, slots.size() - 1)
	if index != selected:
		selected = index
		changed.emit()


## Mouse wheel: step the selection, wrapping around.
func cycle(direction: int) -> void:
	if showing_equipment:
		select(posmod(equipment_selected + direction, equipment.size()))
		return
	select_wrapped(selected + direction)


func select_wrapped(index: int) -> void:
	selected = posmod(index, slots.size())
	changed.emit()
