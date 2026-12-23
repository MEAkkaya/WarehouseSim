class_name RustyBike
extends Bicycle
## The starter bicycle: an old, rusty frame that is slower than the green one (see the numbers in its scene). You own it from the
## first day; it waits in front of your flat until you ride something else (see Garage).


func _ready() -> void:
	super()
	var rust := StandardMaterial3D.new()
	rust.albedo_color = Color(1.0, 1.0, 1.0)
	rust.roughness = 0.95
	rust.metallic = 0.15
	rust.uv1_triplanar = true
	rust.uv1_scale = Vector3.ONE * 2.2
	# (patches of darker rust on the orange)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.07
	noise.fractal_octaves = 3
	var patches := NoiseTexture2D.new()
	patches.noise = noise
	patches.seamless = true
	patches.width = 128
	patches.height = 128
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0.5, 0.24, 0.1), Color(0.95, 0.58, 0.26)])
	patches.color_ramp = ramp
	rust.albedo_texture = patches
	var dull := StandardMaterial3D.new()
	dull.albedo_color = Color(0.4, 0.33, 0.28)
	dull.roughness = 0.9
	dull.metallic = 0.3
	for node in $Visual/Model.find_children("*", "MeshInstance3D", true, false):
		var piece := node as MeshInstance3D
		for surface in piece.mesh.get_surface_count():
			var material := piece.mesh.surface_get_material(surface)
			if material == null:
				continue
			if material.resource_name == "green":
				piece.set_surface_override_material(surface, rust)
			elif material.resource_name == "iron":
				piece.set_surface_override_material(surface, dull)
