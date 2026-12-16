@tool
class_name PropModel
extends RefCounted
## The Blender models of the objects that the game places from code (assets/models/baked/; built by
## RAW/WarehouseSim/blender_scripts/codeprops.py). Models stand on their own origin, front = +z.
##
## A material called "tint" in a model takes the colour given to `tint` (and "shade" a darker one), so that
## one model serves things that differ only in colour.

const DIR := "res://assets/models/baked/"

static var _tinted: Dictionary = {}


## Puts the model `slug` under `parent`.
static func add(parent: Node3D, slug: String, at: Vector3 = Vector3.ZERO) -> Node3D:
	var node := (load(DIR + slug + ".glb") as PackedScene).instantiate() as Node3D
	node.position = at
	parent.add_child(node)
	return node


## The model's mesh alone (for MultiMeshes).
static func mesh(slug: String) -> Mesh:
	var scene := (load(DIR + slug + ".glb") as PackedScene).instantiate()
	var found := scene.find_children("*", "MeshInstance3D", true, false)
	var out := (found[0] as MeshInstance3D).mesh
	scene.free()
	return out


static func tint(node: Node3D, color: Color) -> void:
	for found in node.find_children("*", "MeshInstance3D", true, false):
		var part := found as MeshInstance3D
		for i in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(i) as StandardMaterial3D
			var name := source.resource_name
			if not (name.begins_with("tint") or name.begins_with("shade")):
				continue
			var key := "%s %s" % [name, color.to_html()]
			if not _tinted.has(key):
				var material := source.duplicate() as StandardMaterial3D
				material.albedo_color = color.darkened(0.4) if name.begins_with("shade") else color
				_tinted[key] = material
			part.set_surface_override_material(i, _tinted[key])
