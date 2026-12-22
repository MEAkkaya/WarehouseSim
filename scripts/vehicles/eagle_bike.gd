class_name EagleBike
extends Bicycle
## The prize of the BMX run: a bicycle in gold with an eagle on the bars, faster than any other (see the numbers in its
## scene). It waits by the car park (CoolKidsSite).

const ORNAMENT := "res://assets/models/event/eagle_ornament.glb"


func _ready() -> void:
	super()
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.93, 0.66, 0.14)
	gold.metallic = 0.7
	gold.roughness = 0.3
	for node in $Visual/Model.find_children("*", "MeshInstance3D", true, false):
		var piece := node as MeshInstance3D
		for surface in piece.mesh.get_surface_count():
			var material := piece.mesh.surface_get_material(surface)
			if material != null and material.resource_name == "green":
				piece.set_surface_override_material(surface, gold)
	var bird := (load(ORNAMENT) as PackedScene).instantiate() as Node3D
	bird.position = Vector3(0.0, 1.1, -0.34)
	visual.add_child(bird)
