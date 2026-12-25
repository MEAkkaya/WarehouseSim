class_name CampfirePanel
extends StoragePanel
## A campfire, open: one place for what goes on the grate, the Cook button (it fills up while it cooks), one place for what
## comes off it, and your hotbar below. Click something to move it across. The food stays on the fire if you walk away.

const FIRE := Color(0.86, 0.42, 0.14)

var _fire: Campfire = null
var _cook: Button = null
var _bar: ProgressBar = null
var _raw_holder: Control = null
var _done_holder: Control = null


func _add_contents(column: VBoxContainer) -> void:
	column.add_child(_title("Campfire", 28))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	column.add_child(row)
	_raw_holder = _holder(row)
	var middle := VBoxContainer.new()
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	middle.add_theme_constant_override("separation", 6)
	row.add_child(middle)
	_cook = Button.new()
	_cook.text = "Cook"
	_cook.focus_mode = Control.FOCUS_NONE
	_cook.custom_minimum_size = Vector2(130.0, 42.0)
	_cook.add_theme_font_size_override("font_size", 22)
	_cook.pressed.connect(func() -> void: _fire.start_cooking())
	middle.add_child(_cook)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.step = 0.001
	_bar.custom_minimum_size = Vector2(130.0, 10.0)
	var fill := StyleBoxFlat.new()
	fill.bg_color = FIRE
	fill.set_corner_radius_all(5)
	_bar.add_theme_stylebox_override("fill", fill)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.22, 0.2, 0.18, 0.4)
	back.set_corner_radius_all(5)
	_bar.add_theme_stylebox_override("background", back)
	middle.add_child(_bar)
	_done_holder = _holder(row)


func _holder(row: HBoxContainer) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(TILE, TILE)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(holder)
	return holder


func open_fire(fire: Campfire, player: Player) -> void:
	if is_open:
		return
	_fire = fire
	_fire.changed.connect(_rebuild)
	open(player)


func close_panel() -> void:
	if is_open and is_instance_valid(_fire):
		_fire.changed.disconnect(_rebuild)
	super()


func _process(_delta: float) -> void:
	if is_open and is_instance_valid(_fire):
		_bar.value = _fire.progress()


## Hotbar slot -> the grate.
func store(index: int) -> void:
	var entry := _player.inventory.slots[index]
	if not _storable(entry) or not _fire.put_on(entry.item):
		_hud.deny()
		return
	_player.inventory.remove_at(index)
	_rebuild()


## The grate or the plate (`index` 0 / 1) -> hotbar.
func take(index: int) -> void:
	if not _player.inventory.has_room():
		_hud.deny(true)
		return
	var item := _fire.take_raw() if index == 0 else _fire.take_done()
	if item != null:
		_player.inventory.add(InventoryEntry.make_item(item, null))
	_rebuild()


func _storable(entry: InventoryEntry) -> bool:
	return entry != null and entry.kind == InventoryEntry.Kind.ITEM and entry.item.cooks_into != &""


func _rebuild() -> void:
	for holder: Control in [_raw_holder, _done_holder]:
		for child in holder.get_children():
			holder.remove_child(child)
			child.queue_free()
	_raw_holder.add_child(_tile(_fire.raw(), take.bind(0), true))
	_done_holder.add_child(_tile(_fire.done(), take.bind(1), true))
	_cook.disabled = not _fire.can_cook()
	_clear(_hotbar)
	for i in _player.inventory.size():
		var entry := _player.inventory.slots[i]
		var item: ItemData = entry.item if entry != null and entry.kind == InventoryEntry.Kind.ITEM else null
		_hotbar.add_child(_tile(item, store.bind(i), _storable(entry)))
