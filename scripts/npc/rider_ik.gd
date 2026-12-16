class_name RiderIK
extends RefCounted
## Bends a humanoid skeleton ("GeneralSkeleton" bone names) into a RiderPose: the pelvis is put on the seat, the back is
## tipped forward and the arms and legs are solved (two-bone IK) so that the wrists and ankles reach their targets.
## No animation clips needed, so it works for any vehicle and any model on this skeleton.


## `to_skeleton` turns a point in the pose's space (the vehicle's visual node) into skeleton space. The skeleton itself
## must already stand turned by `pose.facing` (see HumanModel.seat_on).
static func apply(skeleton: Skeleton3D, to_skeleton: Transform3D, pose: RiderPose) -> void:
	var turned := to_skeleton.basis * Basis(Vector3.UP, pose.facing)
	var forward := (turned * Vector3.FORWARD).normalized()
	var up := (to_skeleton.basis * Vector3.UP).normalized()
	var right := (turned * Vector3.RIGHT).normalized()
	var tip := up.cross(forward).normalized()   # turning about this tips "up" towards "forward"
	skeleton.reset_bone_poses()
	var hips := skeleton.find_bone("Hips")
	if hips < 0:
		return
	var place := to_skeleton * pose.hips
	var parent := skeleton.get_bone_parent(hips)
	if parent >= 0:
		place = skeleton.get_bone_global_pose(parent).affine_inverse() * place
	skeleton.set_bone_pose_position(hips, place)
	_tip(skeleton, "Hips", tip, pose.pelvis_lean)
	_tip(skeleton, "Spine", tip, pose.spine_lean)
	_tip(skeleton, "Head", tip, pose.head_lean)
	if pose.head_turn != 0.0:
		var head := skeleton.find_bone("Head")
		if head >= 0:
			_set_global_basis(skeleton, head, Basis(up, pose.head_turn) * skeleton.get_bone_global_pose(head).basis.orthonormalized())
	if pose.torso_roll != 0.0:   # (turning about "backwards" tips towards the left)
		var back := -forward
		var spine := skeleton.find_bone("Spine")
		if spine >= 0:
			_set_global_basis(skeleton, spine, Basis(back, pose.torso_roll) * skeleton.get_bone_global_pose(spine).basis.orthonormalized())
	if pose.shoulder_shift != Vector3.ZERO:
		_shift(skeleton, "LeftShoulder", turned * (pose.shoulder_shift * Vector3(-1.0, 1.0, 1.0)))
		_shift(skeleton, "RightShoulder", turned * pose.shoulder_shift)
	# Elbows bend down, out and a little back; knees forward.
	_limb(skeleton, "LeftUpperArm", "LeftLowerArm", "LeftHand", to_skeleton * pose.left_hand, -right * 0.6 - up - forward * 0.2, -forward)
	_limb(skeleton, "RightUpperArm", "RightLowerArm", "RightHand", to_skeleton * pose.right_hand, right * 0.6 - up - forward * 0.2, -forward)
	_limb(skeleton, "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", to_skeleton * pose.left_foot, forward + up * 0.3 - right * 0.08, forward)
	_limb(skeleton, "RightUpperLeg", "RightLowerLeg", "RightFoot", to_skeleton * pose.right_foot, forward + up * 0.3 + right * 0.08, forward)
	# Hands point ahead and a little down, palms down: round the grips.
	if not pose.loose_hands:
		_point(skeleton, "LeftLowerArm", "LeftHand", forward - up * 0.35 + right * 0.1, up)
		_point(skeleton, "RightLowerArm", "RightHand", forward - up * 0.35 - right * 0.1, up)
	else:
		# hanging or out for balance: palms towards the body (the back of the hand faces away from it)
		_relax_hand(skeleton, "Left", up * pose.hand_top_up - right)
		_relax_hand(skeleton, "Right", up * pose.hand_top_up + right)
	_tip(skeleton, "LeftFoot", tip, pose.left_foot_pitch)
	_tip(skeleton, "RightFoot", tip, pose.right_foot_pitch)


## Lines a hand up with its forearm and rolls both so that the back of the hand faces `top`.
static func _relax_hand(skeleton: Skeleton3D, side: String, top: Vector3) -> void:
	var lower := skeleton.find_bone(side + "LowerArm")
	var hand := skeleton.find_bone(side + "Hand")
	if lower < 0 or hand < 0:
		return
	var along := skeleton.get_bone_global_pose(hand).origin - skeleton.get_bone_global_pose(lower).origin
	_point(skeleton, side + "UpperArm", side + "LowerArm", along, top)
	_point(skeleton, side + "LowerArm", side + "Hand", along, top)


## One arm alone, for anything that holds something (see ArmIK): the shoulder is moved so that the upper arm starts at
## `shoulder`, the wrist reaches for `wrist` with the elbow towards `elbow`, the fingers point along `fingers` and the
## back of the hand faces `top`. All in skeleton space; `forward` is the way the person faces.
static func hold(skeleton: Skeleton3D, side: String, shoulder: Vector3, wrist: Vector3, elbow: Vector3, forward: Vector3,
		fingers: Vector3, top: Vector3) -> void:
	var upper := skeleton.find_bone(side + "UpperArm")
	if upper < 0:
		return
	_shift(skeleton, side + "Shoulder", shoulder - skeleton.get_bone_global_pose(upper).origin)
	_limb(skeleton, side + "UpperArm", side + "LowerArm", side + "Hand", wrist, elbow, -forward)
	_point(skeleton, side + "LowerArm", side + "Hand", fingers, top)


## Moves a bone (and everything below it) by `offset`, in skeleton space.
static func _shift(skeleton: Skeleton3D, bone_name: String, offset: Vector3) -> void:
	var bone := skeleton.find_bone(bone_name)
	if bone < 0:
		return
	var parent := skeleton.get_bone_parent(bone)
	var above := skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis()
	skeleton.set_bone_pose_position(bone, skeleton.get_bone_pose_position(bone) + above.inverse() * offset)


## Turns an end bone (a hand) so it points along `direction`, its rest top side towards `top`. Its rest direction is
## taken to be the same as its parent's (the model's arm is straight as it stands).
static func _point(skeleton: Skeleton3D, parent_name: String, bone_name: String, direction: Vector3, top: Vector3) -> void:
	var bone := skeleton.find_bone(bone_name)
	var parent := skeleton.find_bone(parent_name)
	if bone < 0 or parent < 0:
		return
	var rest := skeleton.get_bone_global_rest(bone)
	var rest_direction := rest.origin - skeleton.get_bone_global_rest(parent).origin
	_aim(skeleton, bone, rest.basis, rest_direction, Vector3.UP, direction, top)


## Sets a bone to its rest orientation (in skeleton space) tipped forward by `angle`, whatever its parents do.
static func _tip(skeleton: Skeleton3D, bone_name: String, axis: Vector3, angle: float) -> void:
	var bone := skeleton.find_bone(bone_name)
	if bone >= 0:
		_set_global_basis(skeleton, bone, Basis(axis, angle) * skeleton.get_bone_global_rest(bone).basis.orthonormalized())


static func _set_global_basis(skeleton: Skeleton3D, bone: int, basis: Basis) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var above := skeleton.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis()
	skeleton.set_bone_pose_rotation(bone, (above.inverse() * basis).orthonormalized().get_rotation_quaternion())


## Two bones (upper, lower) bent so that `end` lands on `target`; the middle joint points towards `pole`.
## `rest_pole` is the way that joint bends on the model as it stands.
static func _limb(skeleton: Skeleton3D, upper_name: String, lower_name: String, end_name: String, target: Vector3,
		pole: Vector3, rest_pole: Vector3) -> void:
	var upper := skeleton.find_bone(upper_name)
	var lower := skeleton.find_bone(lower_name)
	var end := skeleton.find_bone(end_name)
	if upper < 0 or lower < 0 or end < 0:
		return
	var rest_upper := skeleton.get_bone_global_rest(upper)
	var rest_lower := skeleton.get_bone_global_rest(lower)
	var rest_end := skeleton.get_bone_global_rest(end)
	var a := rest_upper.origin.distance_to(rest_lower.origin)
	var b := rest_lower.origin.distance_to(rest_end.origin)
	var start := skeleton.get_bone_global_pose(upper).origin
	var reach := target - start
	var distance := clampf(reach.length(), absf(a - b) + 0.001, a + b - 0.001)
	var along := reach.normalized()
	var side := pole - along * pole.dot(along)
	if side.length() < 0.001:
		side = _any_side(along)
	side = side.normalized()
	var angle := acos(clampf((a * a + distance * distance - b * b) / (2.0 * a * distance), -1.0, 1.0))
	var middle := start + (along * cos(angle) + side * sin(angle)) * a
	var finish := start + along * distance
	_aim(skeleton, upper, rest_upper.basis, rest_lower.origin - rest_upper.origin, rest_pole, middle - start, side)
	_aim(skeleton, lower, rest_lower.basis, rest_end.origin - rest_lower.origin, rest_pole, finish - middle, side)


## Turns a bone from its rest direction (with its rest bend side) to a new direction and bend side.
static func _aim(skeleton: Skeleton3D, bone: int, rest_basis: Basis, rest_direction: Vector3, rest_pole: Vector3,
		direction: Vector3, pole: Vector3) -> void:
	var turn := _frame(direction, pole) * _frame(rest_direction, rest_pole).inverse()
	_set_global_basis(skeleton, bone, turn * rest_basis.orthonormalized())


## Some direction at right angles to `v`.
static func _any_side(v: Vector3) -> Vector3:
	return v.cross(Vector3.RIGHT if absf(v.x) < 0.9 else Vector3.UP)


static func _frame(direction: Vector3, pole: Vector3) -> Basis:
	var y := direction.normalized()
	var z := pole - y * pole.dot(y)
	z = _any_side(y) if z.length() < 0.001 else z
	z = z.normalized()
	return Basis(y.cross(z), y, z)
