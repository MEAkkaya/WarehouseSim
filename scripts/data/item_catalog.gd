class_name ItemCatalog
extends RefCounted
## Every ItemData in data/items, loaded ONCE and kept for the whole game. The warehouse is
## deleted every time you leave it, and with it every resource nobody else holds - so
## without this catalog all the item files and their models were read from disk again on
## every entry (that was a 30 ms hitch). Holding them here keeps them in memory.
## The world calls `get_all()` when it starts, so the first entry is as smooth as the rest.

static var _items: Array[ItemData] = []
static var _by_id: Dictionary = {}
static var _loaded: bool = false


static func get_all() -> Array[ItemData]:
	_load()
	return _items


static func find(id: String) -> ItemData:
	_load()
	if not _by_id.has(id) and FishSizes.MARK in id:
		var parts := id.split(FishSizes.MARK)
		var plain: ItemData = _by_id.get(parts[0])
		if plain != null and plain.sized and parts[1].is_valid_float():
			return sized(plain, parts[1].to_float())
	return _by_id.get(id)


## A fish `factor` times its ordinary size (made once, then kept: the same size is always the same object).
static func sized(item: ItemData, factor: float) -> ItemData:
	_load()
	var plain := item.base_item if item.base_item != null else item
	factor = FishSizes.clamp_factor(plain, factor)
	if factor <= 1.0:
		return _by_id.get(String(plain.id), plain)
	var made := FishSizes.make(plain, factor)
	if not _by_id.has(String(made.id)):
		_by_id[String(made.id)] = made
	return _by_id[String(made.id)]


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	for file in DirAccess.get_files_at("res://data/items/"):
		# Exported games list resources as "name.tres.remap".
		var name := file.trim_suffix(".remap")
		if name.ends_with(".tres"):
			var item := load("res://data/items/" + name) as ItemData
			if item != null:
				if item.sized:
					item = FishSizes.make(item, 1.0)
				_items.append(item)
				_by_id[String(item.id)] = item
