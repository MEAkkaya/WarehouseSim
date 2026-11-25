class_name TerrainDetail
extends RefCounted
## The normal maps (bump only, no colour) of the ground surfaces, mapped in WORLD space (triplanar):
## they need no UVs, cover the vertex-coloured terrain meshes and do not stretch on slopes.
##
##   GRASS   sparse_grass   the main grass: the town's ground, the fields, the terrace blocks, the lake banks
##   ROCK    rocky_terrain  the hills and cliff faces (Landscape)
##   GRAVEL  gravel_floor   the sand of the lake beaches
##   PATH    concrete_rock_path   pedestrian paths: the sidewalk tiles and the park paths
##   MUD     mud_cracked    the sandy dirt tracks round the farms (TownRoad.dirt)
##
## Scenes that set the same values by hand (world.tscn's ground and fields, the park path material) use the
## same textures and numbers.

const GRASS: Texture2D = preload("res://assets/textures/sparse_grass_nor_gl_1k.png")
## A soft colour mottling for the grass (dry and lush patches, tufts), so it is not one flat green.
const GRASS_ALBEDO: Texture2D = preload("res://assets/textures/grass_albedo.png")
const ROCK: Texture2D = preload("res://assets/textures/rocky_terrain_normalGL.png")
const GRAVEL: Texture2D = preload("res://assets/textures/gravel_floor_02_nor_gl_1k.png")
const PATH: Texture2D = preload("res://assets/textures/concrete_rock_path_nor_gl_1k.png")
const MUD: Texture2D = preload("res://assets/textures/mud_cracked_nor_gl_1k.png")

## Metres covered by one repeat of each texture, and how strong the bumps are.
const GRASS_TILE := 6.0
const GRASS_STRENGTH := 1.8
const ROCK_TILE := 9.0
const ROCK_STRENGTH := 1.0
const GRAVEL_TILE := 2.5
const GRAVEL_STRENGTH := 1.4
const PATH_TILE := 2.2
const PATH_STRENGTH := 1.0
const MUD_TILE := 3.2
const MUD_STRENGTH := 1.2


## Gives `material` a world-space normal map: `texture` repeating every `tile_metres`, at `strength`.
static func apply_texture(material: StandardMaterial3D, texture: Texture2D, tile_metres: float, strength: float) -> void:
	material.normal_enabled = true
	material.normal_texture = texture
	material.normal_scale = strength
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE / tile_metres
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


static func apply_grass(material: StandardMaterial3D) -> void:
	apply_texture(material, GRASS, GRASS_TILE, GRASS_STRENGTH)
	material.albedo_texture = GRASS_ALBEDO


static func apply_rock(material: StandardMaterial3D) -> void:
	apply_texture(material, ROCK, ROCK_TILE, ROCK_STRENGTH)


static func apply_gravel(material: StandardMaterial3D) -> void:
	apply_texture(material, GRAVEL, GRAVEL_TILE, GRAVEL_STRENGTH)


static func apply_path(material: StandardMaterial3D) -> void:
	apply_texture(material, PATH, PATH_TILE, PATH_STRENGTH)


static func apply_mud(material: StandardMaterial3D) -> void:
	apply_texture(material, MUD, MUD_TILE, MUD_STRENGTH)
