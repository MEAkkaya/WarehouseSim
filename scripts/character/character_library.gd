class_name CharacterLibrary
extends RefCounted
## The skin and clothes you can choose from. Every LAYER (CharacterLook.LAYERS) has a folder
## `assets/textures/character/<layer>/` with 256x256 PNGs that use the one shared UV atlas
## (assets/textures/character/uv_template.png shows where each body part is): put a new PNG in the folder and it is
## offered in the character creator and given to people at random. The texture's name is its file name without ".png".
## A layer's PNG has alpha: what it does not cover shows the layers under it.

const FOLDER := "res://assets/textures/character/"
const SIZE := 256

## Layers that can also be left empty in the creator (bald, barefoot). The others always have a texture.
const OPTIONAL_LAYERS: Array[StringName] = [&"hair", &"shoes"]

## The tint colours offered for each layer (the textures are drawn light, so the tint makes the colour).
const SKIN_TONES: Array[Color] = [
	Color("f6d5bd"), Color("ecc09d"), Color("d9a37a"), Color("c08a5c"), Color("a46e45"), Color("84522f"), Color("623a20"), Color("e6e0d8")]
const HAIR_COLORS: Array[Color] = [
	Color("1b1512"), Color("3a2517"), Color("5c3b1f"), Color("8a5a2b"), Color("c79a53"), Color("d8d3c8"), Color("8a2d1b"), Color("3d4f66")]
const CLOTH_COLORS: Array[Color] = [
	Color("e8e4da"), Color("2b2b30"), Color("6e7480"), Color("b0382e"), Color("d98a2b"), Color("d8c34a"), Color("5d8a45"),
	Color("2f6a5a"), Color("3c6fa8"), Color("24407a"), Color("7a4a8c"), Color("a85a7a"), Color("6b4a32"), Color("8a8260")]
const SHOE_COLORS: Array[Color] = [
	Color("e8e4da"), Color("1d1d20"), Color("5c4030"), Color("8a2d1b"), Color("2f4f8a"), Color("b8b8b8")]

## First names that get the female body (everybody else the male one): town folk are named from a list, the shopkeepers by hand.
## Any word of a name counts, so "Nurse Odile" and "Coach Dee" work.
const FEMALE_NAMES: PackedStringArray = ["Ada", "Cleo", "Edda", "Hana", "Lena", "Nia", "Pia", "Rhea", "Tess", "Uma", "Xena", "Bea",
		"Dot", "Fay", "Isla", "Jo", "Mae", "Wren", "Rosa", "Patty", "Nora", "Marge", "Ines", "Edith", "Odile", "Dee", "Odalys", "Madame"]

## The first names of the town's people (TownFolk, the paramedics, the passers-by), the common ones in the USA and England in the 2000s and 2010s;
## a person gets the body of the list their first name is in.
const TOWN_FEMALE_FIRST: PackedStringArray = ["Emma", "Olivia", "Sophia", "Isabella", "Ava", "Mia", "Emily", "Abigail", "Madison", "Charlotte",
		"Harper", "Sarah", "Amelia", "Evelyn", "Hannah", "Chloe", "Grace", "Lily", "Megan", "Jessica", "Ashley", "Samantha", "Lauren", "Rachel",
		"Amy", "Lucy", "Ella", "Holly", "Jasmine", "Natalie", "Brittany", "Kayla", "Victoria", "Zoe", "Alice", "Georgia", "Katie", "Molly",
		"Daisy", "Poppy"]
const TOWN_MALE_FIRST: PackedStringArray = ["Jacob", "Michael", "Ethan", "Joshua", "Daniel", "Matthew", "Noah", "Liam", "Mason", "William",
		"James", "Logan", "Ryan", "Tyler", "Jack", "Harry", "Oliver", "Thomas", "George", "Charlie", "Callum", "Connor", "Jordan", "Dylan",
		"Nathan", "Aaron", "Luke", "Adam", "Brandon", "Kyle", "Joe", "Sam", "Ben", "Alex", "Josh", "Jake", "Max", "Leo", "Owen", "Elliot"]
const TOWN_LAST: PackedStringArray = ["Smith", "Johnson", "Williams", "Brown", "Jones", "Miller", "Davis", "Wilson", "Taylor", "Anderson",
		"Thomas", "Moore", "Martin", "Jackson", "Thompson", "White", "Harris", "Clark", "Lewis", "Robinson", "Walker", "Young", "Allen", "King",
		"Wright", "Scott", "Green", "Baker", "Adams", "Hall", "Turner", "Hill", "Cooper", "Evans", "Edwards", "Morgan", "Bell", "Murphy",
		"Bailey", "Cook"]

## A name for somebody of the town: a first name from the female or male list and a surname.
static func random_town_name(rng: RandomNumberGenerator = null) -> String:
	var roll := rng.randi() if rng != null else randi()
	var female := roll % 2 == 0
	var firsts := TOWN_FEMALE_FIRST if female else TOWN_MALE_FIRST
	var first := firsts[(rng.randi() if rng != null else randi()) % firsts.size()]
	return "%s %s" % [first, TOWN_LAST[(rng.randi() if rng != null else randi()) % TOWN_LAST.size()]]


static var _options: Dictionary = {}    # layer -> Array[String]
static var _textures: Dictionary = {}   # "layer/name" -> Texture2D
static var _flat: Dictionary = {}       # "solid" or "clear" -> Texture2D


## The body type that goes with a person's name (see FEMALE_NAMES).
static func body_for_name(person_name: String) -> StringName:
	for word in person_name.split(" ", false):
		if word in FEMALE_NAMES or word in TOWN_FEMALE_FIRST:
			return &"female"
	return &"male"


## The texture names of a layer, sorted. With `with_none` (the creator) the optional layers start with "" (= none).
static func options(layer: StringName, with_none: bool = true) -> Array[String]:
	if not _options.has(layer):
		_options[layer] = _scan(layer)
	var names: Array[String] = []
	names.assign(_options[layer])
	if with_none and layer in OPTIONAL_LAYERS:
		names.push_front("")
	return names


## The tint colours of a layer.
static func palette(layer: StringName) -> Array[Color]:
	match layer:
		&"skin":
			return SKIN_TONES
		&"hair":
			return HAIR_COLORS
		&"pants", &"shirt":
			return CLOTH_COLORS
		&"shoes":
			return SHOE_COLORS
	return [Color.WHITE]


## The texture of a layer. A missing one (no such file, or "" for none) is a flat white square for the skin layer (the
## tint is then the skin colour) and a fully transparent square for every other layer.
static func texture(layer: StringName, texture_name: String) -> Texture2D:
	if texture_name != "":
		var key := "%s/%s" % [layer, texture_name]
		if not _textures.has(key):
			var path := "%s%s/%s.png" % [FOLDER, layer, texture_name]
			_textures[key] = load(path) as Texture2D if ResourceLoader.exists(path) else null
		if _textures[key] != null:
			return _textures[key]
	return _flat_texture(layer == &"skin")


## Forgets what was scanned (after files were added while the game runs: the dev tools / tests).
static func rescan() -> void:
	_options.clear()
	_textures.clear()


static func _scan(layer: StringName) -> Array[String]:
	var found: Array[String] = []
	var dir := DirAccess.open(FOLDER + String(layer))
	if dir == null:
		return found
	for file in dir.get_files():
		# (an exported game lists "name.png.import" / "name.png.remap" instead of the png)
		var stem := file.trim_suffix(".import").trim_suffix(".remap")
		# ("npc_..." textures are drawn for one particular person: the farmer. Not offered, not handed out at random.)
		if stem.ends_with(".png") and not stem.begins_with("npc_") and not found.has(stem.get_basename()):
			found.append(stem.get_basename())
	found.sort()
	return found


static func _flat_texture(solid: bool) -> Texture2D:
	var key := "solid" if solid else "clear"
	if not _flat.has(key):
		var image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		image.fill(Color.WHITE if solid else Color(1, 1, 1, 0))
		_flat[key] = ImageTexture.create_from_image(image)
	return _flat[key]
