class_name CharacterLook
extends RefCounted
## What one person looks like: for every LAYER of the shared 256x256 character atlas a texture (a name from
## CharacterLibrary) and a tint colour. The layers are painted over each other, bottom to top (see
## assets/shaders/character_layers.gdshader). Clothes are not extra models: a shirt is just a layer that only covers the
## torso and the upper arms of the atlas.

## Bottom to top. (Same order as in the shader.)
const LAYERS: Array[StringName] = [&"skin", &"face", &"hair", &"pants", &"shoes", &"shirt"]

## The body types (which model is worn). The first is the default (old saves have no body).
const BODIES: Array[StringName] = [&"male", &"female"]
## Odds that a person made at random (a townsperson, a stranger) has the female body.
const FEMALE_CHANCE := 0.5
## Textures a person made AT RANDOM with the female body never get (the creator still offers everything): layer -> names.
const FEMALE_SKIPS := {&"face": ["stubble"], &"hair": ["receding"]}

## Which body model this person wears (one of BODIES).
var body: StringName = &"male"
## Worn on the head (an id of HeadAccessories, "" = nothing).
var accessory: StringName = &""
## layer -> texture name ("" = nothing is painted for this layer).
var textures: Dictionary = {}
## layer -> tint Color (multiplied into the texture).
var colors: Dictionary = {}


func get_texture(layer: StringName) -> String:
	return String(textures.get(layer, ""))


func get_color(layer: StringName) -> Color:
	return colors.get(layer, Color.WHITE)


func set_texture(layer: StringName, texture_name: String) -> void:
	textures[layer] = texture_name


func set_color(layer: StringName, color: Color) -> void:
	colors[layer] = color


func duplicate_look() -> CharacterLook:
	var copy := CharacterLook.new()
	copy.body = body
	copy.accessory = accessory
	copy.textures = textures.duplicate()
	copy.colors = colors.duplicate()
	return copy


func equals(other: CharacterLook) -> bool:
	return other != null and signature() == other.signature()


## A text that is the same for two looks that look the same (the key of the material cache).
func signature() -> String:
	var parts: PackedStringArray = [String(body), String(accessory)]
	for layer in LAYERS:
		parts.append("%s=%s#%s" % [layer, get_texture(layer), get_color(layer).to_html(false)])
	return "|".join(parts)


func to_dict() -> Dictionary:
	var out := {"body": String(body), "accessory": String(accessory)}
	for layer in LAYERS:
		out[String(layer)] = {"tex": get_texture(layer), "color": get_color(layer).to_html(false)}
	return out


static func from_dict(data: Dictionary) -> CharacterLook:
	var look := CharacterLook.new()
	var saved_body := StringName(String(data.get("body", "male")))
	look.body = saved_body if saved_body in BODIES else BODIES[0]
	look.accessory = StringName(String(data.get("accessory", "")))
	for layer in LAYERS:
		var entry: Variant = data.get(String(layer))
		if entry is Dictionary:
			look.textures[layer] = String(entry.get("tex", ""))
			look.colors[layer] = Color.html(String(entry.get("color", "ffffff")))
	look.fill_missing()
	return look


## Every layer that has no value yet gets the library's first texture and a neutral colour (so an old save or a
## half-made look never breaks).
func fill_missing() -> void:
	for layer in LAYERS:
		if not textures.has(layer):
			var options := CharacterLibrary.options(layer)
			textures[layer] = "" if options.is_empty() else options[0]
		if not colors.has(layer):
			var palette := CharacterLibrary.palette(layer)
			colors[layer] = palette[0] if not palette.is_empty() else Color.WHITE


## A female body swaps the textures that random women never get (see FEMALE_SKIPS) for another one of the layer.
func avoid_female_skips(seed_value: int) -> void:
	for layer: StringName in FEMALE_SKIPS:
		if textures.get(layer, "") in FEMALE_SKIPS[layer]:
			var allowed: Array[String] = []
			for option in CharacterLibrary.options(layer, false):
				if not (option in FEMALE_SKIPS[layer]):
					allowed.append(option)
			if not allowed.is_empty():
				textures[layer] = allowed[absi(seed_value) % allowed.size()]


## A look picked at random from what the library has (the same `rng` seed always gives the same look).
static func make_random(rng: RandomNumberGenerator) -> CharacterLook:
	var look := CharacterLook.new()
	var rolls: Dictionary = {}
	for layer in LAYERS:
		var options := CharacterLibrary.options(layer, false)   # (random people are never bald or barefoot... and never naked)
		var palette := CharacterLibrary.palette(layer)
		rolls[layer] = rng.randi()
		look.textures[layer] = "" if options.is_empty() else options[rolls[layer] % options.size()]
		look.colors[layer] = Color.WHITE if palette.is_empty() else palette[rng.randi() % palette.size()]
	# (a person's skin and face belong together: the face is not tinted, skin tones are the skin tint)
	look.colors[&"face"] = Color.WHITE
	# The body is rolled after everything else, so the skin and clothes of a given seed are what they always were.
	if rng.randf() < FEMALE_CHANCE:
		look.body = &"female"
		look.avoid_female_skips(rolls[&"face"] + rolls[&"hair"])
	return look


## The look a person gets the first time they are met: random, but always the same for the same `id`.
static func make_for_id(id: String) -> CharacterLook:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("character:" + id)
	return make_random(rng)
