extends SceneTree
## Tool script (run with: godot --headless --script res://tools/build_animation_library.gd after set_bone_maps.gd + --import).
## Collects the retargeted clips in assets/animations (Mixamo *.fbx and your own *.glb, one clip per file) into ONE
## AnimationLibrary (res://assets/animations/human_animations.res) that every human model shares. The clip is named after the
## file (walk.fbx / walk.glb -> "walk"); when both exist the .glb wins (so your clip replaces the Mixamo one).
## Mixamo tracks for bones the models do not have (fingers, head-top) are dropped.

const LOOPING := ["idle", "walk", "run", "crouch_idle", "guard"]
const OUT := "res://assets/animations/human_animations.res"


func _init() -> void:
	var library := AnimationLibrary.new()
	var dir := DirAccess.open("res://assets/animations")
	var files := Array(dir.get_files()).filter(func(f: String) -> bool: return f.ends_with(".fbx") or f.ends_with(".glb"))
	files.sort_custom(func(a: String, b: String) -> bool:
		return a.get_extension() < b.get_extension() if a.get_basename() == b.get_basename() else a < b)   # (.fbx first, so a .glb replaces it)
	for f: String in files:
		var scene := (load("res://assets/animations/" + f) as PackedScene).instantiate()
		var player := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if player == null or player.get_animation_list().is_empty():
			push_warning("%s has no animation, skipped" % f)
			scene.free()
			continue
		var clip_name := f.get_basename()
		# (a glb can carry several actions: take the one named like the file, ignoring case and "walk" / "walking"; else the first)
		var source_name: StringName = player.get_animation_list()[0]
		var matched := false
		for candidate: String in player.get_animation_list():
			var lower := candidate.to_lower()
			if lower == clip_name or lower.begins_with(clip_name) or clip_name.begins_with(lower):
				source_name = StringName(candidate)
				matched = true
				break
		if player.get_animation_list().size() > 1:
			push_warning("%s holds %d animations (%s): using '%s'%s. Export only the active action to avoid this." % [
				f, player.get_animation_list().size(), ", ".join(player.get_animation_list()), source_name, "" if matched else " (no name matches the file)"])
		var clip := player.get_animation(source_name).duplicate() as Animation
		for t in range(clip.get_track_count() - 1, -1, -1):
			if str(clip.track_get_path(t)).contains(":mixamorig"):
				clip.remove_track(t)
		clip.loop_mode = Animation.LOOP_LINEAR if clip_name in LOOPING else Animation.LOOP_NONE
		if library.has_animation(clip_name):
			library.remove_animation(clip_name)
		library.add_animation(clip_name, clip)
		print("%s (%s): %.2fs, %d tracks" % [clip_name, f.get_extension(), clip.length, clip.get_track_count()])
		scene.free()
	if library.has_animation("jumping"):
		library.add_animation("jump_air", _jump_air(library.get_animation("jumping")))
	ResourceSaver.save(library, OUT)
	print("saved ", OUT)
	quit()


## The air part of `jumping` (take-off to landing) with the hips kept at standing height: the physics jump already lifts the
## body, the clip's own rise (hips +0.5 m, feet +1 m) would be added on top. The legs still tuck as in the clip.
const JUMP_FROM := 0.5
const JUMP_TO := 1.15

func _jump_air(source: Animation) -> Animation:
	var clip := Animation.new()
	clip.length = JUMP_TO - JUMP_FROM
	clip.loop_mode = Animation.LOOP_NONE
	for t in source.get_track_count():
		var type := source.track_get_type(t)
		if type != Animation.TYPE_POSITION_3D and type != Animation.TYPE_ROTATION_3D:
			continue
		var track := clip.add_track(type)
		clip.track_set_path(track, source.track_get_path(t))
		var is_hips := type == Animation.TYPE_POSITION_3D and str(source.track_get_path(t)).ends_with(":Hips")
		var hips_y := 0.0
		if is_hips:
			hips_y = (source.position_track_interpolate(t, JUMP_FROM) as Vector3).y
		var times := [JUMP_FROM]
		for k in source.track_get_key_count(t):
			var time := source.track_get_key_time(t, k)
			if time > JUMP_FROM and time < JUMP_TO:
				times.append(time)
		times.append(JUMP_TO)
		for time: float in times:
			if type == Animation.TYPE_POSITION_3D:
				var value: Vector3 = source.position_track_interpolate(t, time)
				if is_hips:
					value.y = hips_y
				clip.position_track_insert_key(track, time - JUMP_FROM, value)
			else:
				clip.rotation_track_insert_key(track, time - JUMP_FROM, source.rotation_track_interpolate(t, time))
	return clip
