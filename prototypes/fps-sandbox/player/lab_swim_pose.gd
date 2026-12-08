class_name LabSwimPose
extends SkeletonModifier3D
## Original front-crawl presentation in the mannequin's skeleton space:
## +Y toward the head, +Z toward the chest (underwater in the swim envelope).
## An authored wrist path and analytic two-link IK keep the elbow outside
## the torso. No root motion or gameplay displacement is introduced.
## The source Quaternius breaststroke was deliberately not substituted for
## the alternating kick already approved during the lab's human recipe.

# Wrist offsets from each shoulder, in fractions of the full arm length.
# Ordered phases: reach, catch, pull, push, release, aerial recovery, entry.
# X is lateral OUTWARD; +Z is underwater; -Z is the recovery above water.
const PHASES := [0.0, 0.13, 0.32, 0.51, 0.62, 0.76, 0.91, 1.0]
const WRISTS := [
	Vector3(0.12, 0.94, 0.13),
	Vector3(0.25, 0.65, 0.52),
	Vector3(0.30, -0.05, 0.69),
	Vector3(0.20, -0.88, 0.29),
	Vector3(0.30, -0.80, -0.18),
	Vector3(0.46, -0.05, -0.54),
	Vector3(0.28, 0.65, -0.36),
	Vector3(0.12, 0.94, 0.13),
]
var stroke_speed := 1.0
var stroke_strength := 1.0
var _phase := 0.0
var _strength := 0.0

func _process_modification_with_delta(delta: float) -> void:
	_phase = fposmod(_phase + delta * stroke_speed, 1.0)
	_strength = move_toward(_strength, stroke_strength, delta * 4.0)
	apply_pose(get_skeleton(), _phase, _strength)

static func apply_pose(rig: Skeleton3D, phase: float, strength: float) -> void:
	for side in 2:
		var suffix := "_l" if side == 0 else "_r"
		var shoulder := rig.find_bone("upperarm" + suffix)
		var chest := rig.find_bone("spine_03")
		if shoulder < 0 or chest < 0:
			continue
		# The imported Quaternius left shoulder is +X, not -X. Derive
		# the sign from the actual pose, rather than assuming a rig convention.
		var sign_x := signf(rig.get_bone_global_pose(shoulder).origin.x - rig.get_bone_global_pose(chest).origin.x)
		var cycle := fposmod(phase + side * 0.5, 1.0)
		_stroke_arm(rig, suffix, sign_x, cycle, strength)
		var angle := TAU * cycle
		# Preserve the alternating hip/knee flutter kick, then extend the
		# ankle relative to the actual posed shin (not the standing foot).
		_aim(rig, "thigh" + suffix, "calf" + suffix,
			Vector3(0.04 * sign_x, -1.0, 0.15 * sin(angle * 2.0 + side * PI)))
		_aim(rig, "calf" + suffix, "foot" + suffix,
			Vector3(0.0, -1.0, 0.22 * cos(angle * 2.0 + side * PI) - 0.16))
		var shin := _position(rig, "foot" + suffix) - _position(rig, "calf" + suffix)
		_aim(rig, "foot" + suffix, "ball" + suffix,
			shin.normalized() + Vector3(0.0, 0.0, 0.22 + 0.08 * sin(angle * 2.0 + side * PI)))

static func _wrist(phase: float) -> Vector3:
	# A periodic Catmull-Rom curve avoids stops at each anatomical landmark.
	var index := 0
	while index < PHASES.size() - 2 and phase >= PHASES[index + 1]:
		index += 1
	var count := WRISTS.size() - 1
	var t: float = (phase - PHASES[index]) / (PHASES[index + 1] - PHASES[index])
	var p0: Vector3 = WRISTS[posmod(index - 1, count)]
	var p1: Vector3 = WRISTS[index]
	var p2: Vector3 = WRISTS[index + 1]
	var p3: Vector3 = WRISTS[posmod(index + 2, count)]
	var result := 0.5 * ((2.0 * p1) + (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t)
	result.x = maxf(result.x, 0.10)
	return result

static func _stroke_arm(rig: Skeleton3D, suffix: String, sign_x: float, phase: float, strength: float) -> void:
	var upper := "upperarm" + suffix
	var lower := "lowerarm" + suffix
	var hand := "hand" + suffix
	var shoulder := _position(rig, upper)
	var elbow := _position(rig, lower)
	var wrist := _position(rig, hand)
	var a := shoulder.distance_to(elbow)
	var b := elbow.distance_to(wrist)
	if minf(a, b) < 0.001:
		return
	# At rest use a restrained scull, not a shortened stroke through the body.
	var scull := Vector3(0.72, -0.30, 0.20 + 0.07 * sin(TAU * phase))
	var offset := scull.lerp(_wrist(phase), clampf(strength, 0.0, 1.0))
	offset.x *= sign_x
	var direction := offset.normalized()
	var distance := clampf(offset.length() * (a + b), absf(a - b) + 0.03, (a + b) * 0.985)
	# Outward, high elbow: the upper arm remains nearer the surface in
	# the catch, while the forearm presses water beneath the swimmer.
	var pole := Vector3(sign_x, 0.28, -0.55)
	var bend := (pole - direction * pole.dot(direction)).normalized()
	if bend.is_zero_approx():
		bend = Vector3.BACK
	var along := (a * a - b * b + distance * distance) / (2.0 * distance)
	var away := sqrt(maxf(0.0, a * a - along * along))
	var elbow_target := shoulder + direction * along + bend * away
	var wrist_target := shoulder + direction * distance
	_aim(rig, upper, lower, elbow_target - shoulder)
	_aim(rig, lower, hand, wrist_target - _position(rig, lower))
	var forearm := (_position(rig, hand) - _position(rig, lower)).normalized()
	_aim(rig, hand, "middle_01" + suffix, forearm)
	# Idle is authored with relaxed/closed fingers. The swimming hand
	# uses the open bind-pose fingers instead of pulling with a fist.
	for finger: String in ["index", "middle", "ring", "pinky", "thumb"]:
		for joint in range(1, 4):
			var bone := rig.find_bone("%s_%02d%s" % [finger, joint, suffix])
			if bone >= 0:
				rig.set_bone_pose_rotation(bone, rig.get_bone_rest(bone).basis.get_rotation_quaternion())

static func _position(rig: Skeleton3D, name: String) -> Vector3:
	var index := rig.find_bone(name)
	return rig.get_bone_global_pose(index).origin if index >= 0 else Vector3.ZERO

static func _aim(rig: Skeleton3D, name: String, child: String, direction: Vector3) -> void:
	var index := rig.find_bone(name)
	var next := rig.find_bone(child)
	if index < 0 or next < 0:
		return
	var pose := rig.get_bone_global_pose(index)
	var current := rig.get_bone_global_pose(next).origin - pose.origin
	if current.is_zero_approx() or direction.is_zero_approx():
		return
	pose.basis = Basis(Quaternion(current.normalized(), direction.normalized())) * pose.basis
	rig.set_bone_global_pose(index, pose)
