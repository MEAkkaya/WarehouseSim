class_name CharacterMaterials
extends RefCounted
## The material of a look: one ShaderMaterial (assets/shaders/character_layers.gdshader) per distinct look, shared by every
## person who looks the same.

const SHADER := preload("res://assets/shaders/character_layers.gdshader")

static var _cache: Dictionary = {}   # signature -> ShaderMaterial


static func get_material(look: CharacterLook) -> ShaderMaterial:
	var key := look.signature()
	if not _cache.has(key):
		var material := ShaderMaterial.new()
		material.shader = SHADER
		apply(material, look)
		_cache[key] = material
	return _cache[key]


## Writes a look into a material (a creator's preview changes one material over and over instead of making new ones).
static func apply(material: ShaderMaterial, look: CharacterLook) -> void:
	for layer in CharacterLook.LAYERS:
		material.set_shader_parameter("tex_" + String(layer), CharacterLibrary.texture(layer, look.get_texture(layer)))
		material.set_shader_parameter("tint_" + String(layer), look.get_color(layer))


## A material that belongs to one person (not shared), for a preview that changes while it is on screen.
static func make_unique(look: CharacterLook) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	apply(material, look)
	return material
