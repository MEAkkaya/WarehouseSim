class_name CharacterRegistry
extends RefCounted
## Who looks like what. Every person (the player, every NPC, every dummy) has an id; the first time anybody asks, a look is
## made for that id (random but always the same for the same id) and it is REMEMBERED, and saved with the game, so people
## keep their skin and clothes for good even if the textures in the library change later. The player's id is
## `PLAYER_ID`; the character creator and the mirror change that one.

const PLAYER_ID := &"player"

static var _looks: Dictionary = {}   # id (String) -> CharacterLook


## The look of this person (made and remembered on first use).
static func look_for(id: StringName) -> CharacterLook:
	var key := String(id)
	if not _looks.has(key):
		_looks[key] = CharacterLook.make_for_id(key)
	return _looks[key]


## A person in a uniform: the first time, their look gets this shirt and these trousers (a supervisor's red shirt); after
## that they are remembered like everybody else.
static func ensure_uniform(id: StringName, shirt: Color, pants: Color) -> void:
	if has_look(id):
		return
	var look := CharacterLook.make_for_id(String(id))
	look.set_color(&"shirt", shirt)
	look.set_color(&"pants", pants)
	_looks[String(id)] = look


## Gives this person a body type (a look is made for them first if they have none): named people get the body that goes with
## their name (CharacterLibrary.body_for_name). The skin and clothes stay as they are.
static func set_body(id: StringName, body: StringName) -> void:
	var look := look_for(id)
	look.body = body
	if body == &"female":
		look.avoid_female_skips(hash(String(id)))


static func set_look(id: StringName, look: CharacterLook) -> void:
	_looks[String(id)] = look.duplicate_look()


static func has_look(id: StringName) -> bool:
	return _looks.has(String(id))


## A new game: nobody is remembered.
static func reset() -> void:
	_looks.clear()


static func get_save_data() -> Dictionary:
	var out := {}
	for key in _looks:
		out[key] = (_looks[key] as CharacterLook).to_dict()
	return out


static func load_save_data(data: Dictionary) -> void:
	_looks.clear()
	for key in data:
		if data[key] is Dictionary:
			_looks[String(key)] = CharacterLook.from_dict(data[key])
