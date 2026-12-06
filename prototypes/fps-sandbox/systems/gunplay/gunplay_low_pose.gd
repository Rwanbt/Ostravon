class_name GunplayLowPose
extends RefCounted

var weight: float = 0.0
var basis := Basis.IDENTITY
var _right: GunplaySupportHandPose
var _left: GunplaySupportHandPose
var _wrist: GunplayPrimaryHandPose
var _skeleton: Skeleton3D
var _prone: float = 0.0


func setup(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	_right = GunplaySupportHandPose.new()
	_right.name = "LowRightGripIK"
	_right.side = &"r"
	_skeleton.add_child(_right)
	_left = GunplaySupportHandPose.new()
	_left.name = "LowLeftGripIK"
	_skeleton.add_child(_left)
	_wrist = GunplayPrimaryHandPose.new()
	_wrist.name = "LowPrimaryWrist"
	_wrist.influence = 0.0
	_skeleton.add_child(_wrist)


func advance(delta: float, state: GunplayHandling.Stance, ready: bool, look: Vector3,
		floor_y: float, primary: Transform3D, support: Vector3) -> void:
	var prone := state == GunplayHandling.Stance.PRONE
	var low := ready and (prone or state == GunplayHandling.Stance.SLIDE)
	var blend := 1.0 - exp(-15.0 * delta)
	weight = lerpf(weight, float(low), blend)
	_prone = lerpf(_prone, float(prone), blend)
	if weight < 0.002 or not ready:
		_right.active = false
		_left.active = false
		_wrist.influence = 0.0
		return

	var shoulder_r := _bone_world(&"upperarm_r")
	var shoulder_l := _bone_world(&"upperarm_l")
	var shoulder_side := shoulder_r - shoulder_l
	shoulder_side.y = 0.0
	var level := Vector3(look.x, 0.0, look.z).normalized()
	var chest_heading := Vector3.UP.cross(shoulder_side).normalized()
	if not chest_heading.is_zero_approx():
		var yaw := chest_heading.signed_angle_to(level, Vector3.UP)
		level = chest_heading.rotated(Vector3.UP, clampf(yaw, -1.08, 1.08))
	var limit_down := lerpf(-0.49, -0.26, _prone)
	var limit_up := lerpf(0.65, 0.47, _prone)
	var pitch := clampf(asin(clampf(look.y, -1.0, 1.0)), limit_down, limit_up)
	basis = Basis.looking_at(level * cos(pitch) + Vector3.UP * sin(pitch))
	var side := basis.x
	var center := (shoulder_r + shoulder_l) * 0.5
	var mount := center + level * lerpf(0.40, 0.34, _prone) + side * 0.13
	mount.y = maxf(floor_y + lerpf(0.54, 0.18, _prone), center.y - lerpf(0.074, 0.08, _prone))
	var pose := Transform3D(basis, mount)
	_right.track(pose * primary.origin, _elbow_pole(shoulder_r, side, level, floor_y), weight)
	_left.track(pose * support, _elbow_pole(shoulder_l, -side, level, floor_y), weight)
	_wrist.target_basis = basis * primary.basis
	_wrist.influence = _right.influence


func _bone_world(bone: StringName) -> Vector3:
	return _skeleton.to_global(_skeleton.get_bone_global_pose(_skeleton.find_bone(bone)).origin)


func _elbow_pole(shoulder: Vector3, outward: Vector3, level: Vector3, floor_y: float) -> Vector3:
	var elbow := shoulder + outward * 0.32 - level * 0.07 - Vector3.UP * lerpf(0.26, 0.16, _prone)
	elbow.y = maxf(elbow.y, floor_y + 0.075)
	return elbow

