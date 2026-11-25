class_name SidewalkTile
extends StaticBody3D
## One sidewalk tile (sidewalk_tile.tscn / sidewalk_tile_ramp.tscn). All tiles share ONE material: light
## concrete with the concrete-rock-path normal map (TerrainDetail.PATH, mapped in world space so the
## stones run on from tile to tile). It is set here, so the .glb stays plain geometry.

static var _material: StandardMaterial3D = null


func _ready() -> void:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.albedo_color = Color(0.93, 0.93, 0.95)
		_material.roughness = 0.9
		TerrainDetail.apply_path(_material)
	for mesh: Node in find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_override = _material
