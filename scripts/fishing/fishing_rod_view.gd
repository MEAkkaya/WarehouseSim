class_name FishingRodView
extends Node3D
## The rod in your hands (scenes/props/fishing_rod_view.tscn: the model plus a `Grip` marker, where the holding hand
## is). The two clips of the model are not "played": the rod is posed from them, so it can be bent by exactly as much
## as the line pulls and the reel turned exactly as fast as you wind.
##   `Bend` -> set_bend(0 = straight, 1 = the end of the clip, more = even further)
##   `reel` -> set_reel(turns of the crank; only its `coil` track is used)

const BEND_BONES: Array[String] = ["rod_3", "rod_4", "rod_5", "rod_6"]
## How far the top end of the rod reaches past its last bone (model metres).
const TIP_LENGTH := 0.41

@onready var _model: Node3D = $Model
@onready var _grip: Marker3D = $Grip

var _skeleton: Skeleton3D = null
var _bend_clip: Animation = null
var _reel_clip: Animation = null


func _ready() -> void:
	_skeleton = _model.find_child("Skeleton3D", true, false) as Skeleton3D
	var player := _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _skeleton == null or player == null:
		push_warning("FishingRodView: the rod model needs a skeleton and the clips 'Bend' and 'reel'")
		return
	_bend_clip = player.get_animation(&"Bend")
	_reel_clip = player.get_animation(&"reel")
	player.active = false
	set_bend(0.0)
	set_reel(0.0)


## The point the holding hand closes round, in this node's space.
func get_grip() -> Vector3:
	return _grip.position


func set_bend(amount: float) -> void:
	if _bend_clip == null:
		return
	for bone_name in BEND_BONES:
		var track := _track(_bend_clip, bone_name)
		var bone := _skeleton.find_bone(bone_name)
		if track < 0 or bone < 0:
			continue
		var straight := _bend_clip.rotation_track_interpolate(track, 0.0)
		var bent := _bend_clip.rotation_track_interpolate(track, _bend_clip.length)
		_skeleton.set_bone_pose_rotation(bone, straight.slerp(bent, clampf(amount, -0.6, 1.6)).normalized())


func set_reel(turns: float) -> void:
	if _reel_clip == null:
		return
	var track := _track(_reel_clip, "coil")
	var bone := _skeleton.find_bone("coil")
	if track >= 0 and bone >= 0:
		_skeleton.set_bone_pose_rotation(bone, _reel_clip.rotation_track_interpolate(track, fposmod(turns, 1.0) * _reel_clip.length))


func _track(clip: Animation, bone_name: String) -> int:
	return clip.find_track(NodePath("Armature/Skeleton3D:" + bone_name), Animation.TYPE_ROTATION_3D)


## A point on a bone, in this node's space.
func _on_bone(bone_name: String, offset: Vector3 = Vector3.ZERO) -> Vector3:
	var bone := _skeleton.find_bone(bone_name)
	if bone < 0:
		return Vector3.ZERO
	return global_transform.affine_inverse() * (_skeleton.global_transform * (_skeleton.get_bone_global_pose(bone) * offset))


## The knob of the crank (this node's space): the winding hand follows it.
func get_crank() -> Vector3:
	return _on_bone("handle")


func get_tip() -> Vector3:
	return _on_bone("rod_6", Vector3(0.0, TIP_LENGTH, 0.0))


## The way the line runs along the rod, from the reel to the tip (this node's space).
func get_line_guides() -> PackedVector3Array:
	var under := Vector3(0.035, 0.0, 0.0)   # (the model's +x side is the side the reel hangs on)
	return PackedVector3Array([_on_bone("coil"), _on_bone("rod_3", under), _on_bone("rod_4", under * 0.8),
			_on_bone("rod_5", under * 0.6), _on_bone("rod_6", under * 0.4), get_tip()])
