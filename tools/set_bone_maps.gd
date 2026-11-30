extends SceneTree
## Tool script (run with: godot --headless --script res://tools/set_bone_maps.gd, then --import).
## Writes the humanoid BoneMap into the import settings (.import files) of the character model(s) and every
## Mixamo clip in assets/animations, so that Godot retargets them all onto the same "GeneralSkeleton" bone names
## and one animation library fits every human model. Add new models/clips to MODELS / the animations folder
## and run it again. Clips are Mixamo .fbx files or your own .glb files (one clip per file, see docs/WORLD_BUILDING.md).

## Rigify metarig bone -> Godot humanoid bone (our models). Unlisted bones (breasts, pelvis.*, heels, extra neck
## bone) are not mapped: they just stay at their rest pose relative to their parent.
const RIGIFY := {
	"Hips": "spine", "Spine": "spine.001", "Chest": "spine.002", "UpperChest": "spine.003",
	"Neck": "spine.004", "Head": "spine.006",
	"LeftShoulder": "shoulder.L", "LeftUpperArm": "upper_arm.L", "LeftLowerArm": "forearm.L", "LeftHand": "hand.L",
	"RightShoulder": "shoulder.R", "RightUpperArm": "upper_arm.R", "RightLowerArm": "forearm.R", "RightHand": "hand.R",
	"LeftUpperLeg": "thigh.L", "LeftLowerLeg": "shin.L", "LeftFoot": "foot.L", "LeftToes": "toe.L",
	"RightUpperLeg": "thigh.R", "RightLowerLeg": "shin.R", "RightFoot": "foot.R", "RightToes": "toe.R",
}
## Mixamo bone -> humanoid bone (fingers are not mapped: the mannequin has none).
const MIXAMO := {
	"Hips": "mixamorig_Hips", "Spine": "mixamorig_Spine", "Chest": "mixamorig_Spine1", "UpperChest": "mixamorig_Spine2",
	"Neck": "mixamorig_Neck", "Head": "mixamorig_Head",
	"LeftShoulder": "mixamorig_LeftShoulder", "LeftUpperArm": "mixamorig_LeftArm", "LeftLowerArm": "mixamorig_LeftForeArm", "LeftHand": "mixamorig_LeftHand",
	"RightShoulder": "mixamorig_RightShoulder", "RightUpperArm": "mixamorig_RightArm", "RightLowerArm": "mixamorig_RightForeArm", "RightHand": "mixamorig_RightHand",
	"LeftUpperLeg": "mixamorig_LeftUpLeg", "LeftLowerLeg": "mixamorig_LeftLeg", "LeftFoot": "mixamorig_LeftFoot", "LeftToes": "mixamorig_LeftToeBase",
	"RightUpperLeg": "mixamorig_RightUpLeg", "RightLowerLeg": "mixamorig_RightLeg", "RightFoot": "mixamorig_RightFoot", "RightToes": "mixamorig_RightToeBase",
}
## Your own simple rig (assets/models/basichuman.glb): bone names are lower case with a .L / .R / .l suffix.
const BASIC := {
	"Hips": "hips", "Spine": "spine", "Chest": "chest", "Neck": "neck", "Head": "head",
	"LeftShoulder": "shoulder.L", "LeftUpperArm": "upperarm.l", "LeftLowerArm": "lowerarm.l", "LeftHand": "palm.L",
	"RightShoulder": "shoulder.r", "RightUpperArm": "upperarm.R", "RightLowerArm": "lowerarm.R", "RightHand": "palm.R",
	"LeftUpperLeg": "upperleg.L", "LeftLowerLeg": "lowerleg.L", "LeftFoot": "feet.L",
	"RightUpperLeg": "upperleg.R", "RightLowerLeg": "lowerleg.R", "RightFoot": "feet.R",
}
## assets/models/human_male.glb: no Chest / Neck (the head hangs straight off the Torso bone); the shoulders are needed (arms break without them).
const MALE := {
	"Hips": "Hip", "Spine": "Torso", "Head": "head",
	"LeftShoulder": "shoulder.L", "LeftUpperArm": "upperarm.L", "LeftLowerArm": "lowerarm.L", "LeftHand": "hand.L",
	"RightShoulder": "shoulder.R", "RightUpperArm": "upperarm.R", "RightLowerArm": "lowerarm.R", "RightHand": "hand.R",
	"LeftUpperLeg": "Thigh.L", "LeftLowerLeg": "shin.L", "LeftFoot": "feet.L",
	"RightUpperLeg": "Thigh.R", "RightLowerLeg": "shin.R", "RightFoot": "feet.R",
}
## Model -> [path of its Skeleton3D inside the scene, bone map].
const MODELS := {
	"res://assets/models/mannequin.glb": ["metarig/Skeleton3D", RIGIFY],
	"res://assets/models/basichuman.glb": ["Armature/Skeleton3D", BASIC],
	"res://assets/models/human_male.glb": ["Char/Skeleton3D", MALE],
}
## Import scale of a model (nodes/root_scale): the placeholder mannequin is 2.0 m tall, people here are 1.8 m.
## Extra importer options for a model's skeleton (see the Retarget panel of the Advanced Import Settings).
const EXTRA_OPTIONS := {
	"res://assets/models/mannequin.glb": {"retarget/rest_fixer/fix_silhouette/enable": true},
	"res://assets/models/basichuman.glb": {"retarget/rest_fixer/fix_silhouette/enable": true},
	"res://assets/models/human_male.glb": {"retarget/rest_fixer/fix_silhouette/enable": true},
}
const ROOT_SCALES := {"res://assets/models/mannequin.glb": 0.9, "res://assets/models/basichuman.glb": 0.92}


func _init() -> void:
	for path in MODELS:
		_write(path, MODELS[path][0], MODELS[path][1])
	var dir := DirAccess.open("res://assets/animations")
	for f in dir.get_files():
		var path := "res://assets/animations/" + f
		if f.ends_with(".fbx"):
			_write(path, "Skeleton3D", _mixamo_mapping(path))
		elif f.ends_with(".glb"):
			# Your own clips (exported from Blender on the human_male armature, with the mesh so that the file has a Skeleton3D):
			# same bone map and importer options as the model itself.
			var skeleton_path := _skeleton_path(path)
			if skeleton_path == "":
				push_warning("%s has no Skeleton3D: export the clip with the mesh and the armature selected" % path)
				continue
			_write(path, skeleton_path, MALE, EXTRA_OPTIONS["res://assets/models/human_male.glb"])
	quit()


## The node path of the Skeleton3D inside an imported glb ("" if it has none).
func _skeleton_path(path: String) -> String:
	var scene := (load(path) as PackedScene).instantiate()
	var found := scene.find_children("*", "Skeleton3D", true, false)
	var result := "" if found.is_empty() else str(scene.get_path_to(found[0]))
	scene.free()
	# (once the bone map has been applied the skeleton is called GeneralSkeleton, but the import settings are keyed by the
	# name it has in the file: "Skeleton3D")
	if result.get_file() == "GeneralSkeleton":
		result = result.get_base_dir().path_join("Skeleton3D")
	return result


## The Mixamo mapping with the bone prefix this file uses ("mixamorig_" or "mixamorig1_": Mixamo numbers the rig when the same
## character was rigged more than once). The names are text inside the FBX (searched as hex: the file has NUL bytes).
func _mixamo_mapping(path: String) -> Dictionary:
	var prefix := "mixamorig1_" if FileAccess.get_file_as_bytes(path).hex_encode().contains("6d6978616d6f72696731".to_lower()) else "mixamorig_"
	var mapping := {}
	for humanoid in MIXAMO:
		mapping[humanoid] = String(MIXAMO[humanoid]).replace("mixamorig_", prefix)
	return mapping


func _write(source: String, skeleton_path: String, mapping: Dictionary, options: Dictionary = {}) -> void:
	var bone_map := BoneMap.new()
	bone_map.profile = SkeletonProfileHumanoid.new()
	for humanoid in mapping:
		bone_map.set_skeleton_bone_name(humanoid, mapping[humanoid])
	var skeleton_options := {"retarget/bone_map": bone_map}
	skeleton_options.merge(EXTRA_OPTIONS.get(source, options))
	var subresources := {"nodes": {"PATH:" + skeleton_path: skeleton_options}}
	var import_path := source + ".import"
	# An FBX that is already mapped (the editor / import has rewritten the file): leave it alone, rewriting it makes the FBX import fail.
	# (the glb models are always rewritten, so a changed option here takes effect.)
	var existing := FileAccess.get_file_as_string(import_path)
	if source.ends_with(".fbx") and existing.contains("retarget/bone_map") and existing.contains("&\"" + String(mapping["Hips"]) + "\""):
		return
	var lines := FileAccess.get_file_as_string(import_path).split("\n")
	var result := PackedStringArray()
	var i := 0
	while i < lines.size():
		var line := lines[i]
		if line.begins_with("fbx/importer="):
			line = "fbx/importer=0"   # ufbx (built in); FBX2glTF needs an external program
		if line.begins_with("nodes/root_scale=") and ROOT_SCALES.has(source):
			line = "nodes/root_scale=%s" % ROOT_SCALES[source]
		if line.begins_with("_subresources="):
			# (the editor may write this value over several lines: skip all of them, up to the closing brace)
			var depth := line.count("{") - line.count("}")
			while depth > 0 and i + 1 < lines.size():
				i += 1
				depth += lines[i].count("{") - lines[i].count("}")
			line = "_subresources=" + var_to_str(subresources).replace("\n", "")
		result.append(line)
		i += 1
	var file := FileAccess.open(import_path, FileAccess.WRITE)
	file.store_string("\n".join(result))
	file.close()
	print("bone map written: ", import_path)
