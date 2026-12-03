class_name ArmIK
extends SkeletonModifier3D
## Puts the two hands of a humanoid skeleton where something wants them (round a fishing rod...), ON TOP of whatever
## clip is playing: the legs keep walking, only the arms are bent (RiderIK.hold). Add it as a child of the skeleton;
## `active` switches it on and off. All points and directions are in the space of the person's BODY node (x = right,
## y = up, -z = forward), so they stay put under physics interpolation.

var body: Node3D = null

var left_shoulder := Vector3.ZERO
var left_wrist := Vector3.ZERO
var left_fingers := Vector3.FORWARD
var left_top := Vector3.UP
var right_shoulder := Vector3.ZERO
var right_wrist := Vector3.ZERO
var right_fingers := Vector3.FORWARD
var right_top := Vector3.UP


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or body == null:
		return
	var to := (body.global_transform.affine_inverse() * skeleton.global_transform).affine_inverse()
	var forward := (to.basis * Vector3.FORWARD).normalized()
	var up := (to.basis * Vector3.UP).normalized()
	var right := (to.basis * Vector3.RIGHT).normalized()
	RiderIK.hold(skeleton, "Left", to * left_shoulder, to * left_wrist, -right - up * 0.8, forward,
			to.basis * left_fingers, to.basis * left_top)
	RiderIK.hold(skeleton, "Right", to * right_shoulder, to * right_wrist, right - up * 0.8, forward,
			to.basis * right_fingers, to.basis * right_top)
