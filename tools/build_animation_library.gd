extends SceneTree
## Tool script (run with: godot --headless --script res://tools/build_animation_library.gd after set_bone_maps.gd + --import).
## Collects the retargeted clips in assets/animations (Mixamo *.fbx and your own *.glb, one clip per file) into ONE
## AnimationLibrary (res://assets/animations/human_animations.res) that every human model shares. The clip is named after the
## file (walk.fbx / walk.glb -> "walk"); when both exist the .glb wins (so your clip replaces the Mixamo one).
## Mixamo tracks for bones the models do not have (fingers, head-top) are dropped.

const LOOPING := ["idle", "walk", "run", "crouch_idle", "crouch_walk", "guard"]
## Clips that only move the arms (they play on HumanModel's upper-body layer): any other track in them is dropped, so they can
## never fight the legs/spine/hips of the locomotion.
const ARM_ONLY := ["guard", "jab_left", "jab_right"]
const ARM_BONES := ["LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand"]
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
		if clip_name in ARM_ONLY:
			for t in range(clip.get_track_count() - 1, -1, -1):
				if not str(clip.track_get_path(t)).get_slice(":", 1) in ARM_BONES:
					clip.remove_track(t)
		clip.loop_mode = Animation.LOOP_LINEAR if clip_name in LOOPING else Animation.LOOP_NONE
		if library.has_animation(clip_name):
			library.remove_animation(clip_name)
		library.add_animation(clip_name, clip)
		print("%s (%s): %.2fs, %d tracks" % [clip_name, f.get_extension(), clip.length, clip.get_track_count()])
		scene.free()
	# The crouched stance held (crouch_idle) = the last pose of crouch_down.
	if library.has_animation("crouch_down") and not library.has_animation("crouch_idle"):
		var down := library.get_animation("crouch_down")
		library.add_animation("crouch_idle", _hold_pose(down, down.length))
	if library.has_animation("jumping"):
		library.add_animation("jump_air", _jump_air(library.get_animation("jumping")))
	_complete_tracks(library)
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


## One pose of `source` (its position/rotation tracks at `time`) as a held, looping clip.
func _hold_pose(source: Animation, time: float) -> Animation:
	var clip := Animation.new()
	clip.length = 0.001
	clip.loop_mode = Animation.LOOP_LINEAR
	for t in source.get_track_count():
		var type := source.track_get_type(t)
		if type != Animation.TYPE_POSITION_3D and type != Animation.TYPE_ROTATION_3D:
			continue
		var track := clip.add_track(type)
		clip.track_set_path(track, source.track_get_path(t))
		if type == Animation.TYPE_POSITION_3D:
			clip.position_track_insert_key(track, 0.0, source.position_track_interpolate(t, time))
		else:
			clip.rotation_track_insert_key(track, 0.0, source.rotation_track_interpolate(t, time))
	return clip


## The import drops the tracks that never move, and an AnimationPlayer leaves a bone alone when the clip it plays has no track for
## it (a stopped / replaced clip does not put it back). So every full-body clip is given the tracks it lacks: the value of the idle
## clip if that has the track (the lowered arms, for the crouch clips that do not touch the arms), else the bone's rest pose.
## The arm-only clips (guard, jabs) are left alone: they play on their own layer.
func _complete_tracks(library: AnimationLibrary) -> void:
	var model := (load("res://assets/models/human_male.glb") as PackedScene).instantiate()
	var skeleton := model.find_child("GeneralSkeleton", true, false) as Skeleton3D
	var idle := library.get_animation("idle") if library.has_animation("idle") else null
	var wanted := {}   # "path|type" -> [path, type]
	for clip_name in library.get_animation_list():
		if clip_name in ARM_ONLY:
			continue
		var clip := library.get_animation(clip_name)
		for t in clip.get_track_count():
			var type := clip.track_get_type(t)
			wanted["%s|%d" % [clip.track_get_path(t), type]] = [clip.track_get_path(t), type]
	for clip_name in library.get_animation_list():
		if clip_name in ARM_ONLY:
			continue
		var clip := library.get_animation(clip_name)
		var added := 0
		for key: String in wanted:
			var path: NodePath = wanted[key][0]
			var type: int = wanted[key][1]
			if clip.find_track(path, type) >= 0:
				continue
			var value = null
			if idle != null and idle.find_track(path, type) >= 0:
				value = idle.track_get_key_value(idle.find_track(path, type), 0)
			else:
				var bone := skeleton.find_bone(str(path).get_slice(":", 1))
				if bone < 0:
					continue
				if type == Animation.TYPE_ROTATION_3D:
					value = skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
				elif type == Animation.TYPE_POSITION_3D:
					value = skeleton.get_bone_rest(bone).origin / skeleton.motion_scale
			if value == null:
				continue
			var track := clip.add_track(type)
			clip.track_set_path(track, path)
			clip.track_set_interpolation_type(track, Animation.INTERPOLATION_LINEAR)
			if type == Animation.TYPE_ROTATION_3D:
				clip.rotation_track_insert_key(track, 0.0, value)
			else:
				clip.position_track_insert_key(track, 0.0, value)
			added += 1
		if added > 0:
			print("%s: %d tracks added (now %d)" % [clip_name, added, clip.get_track_count()])
	model.free()
