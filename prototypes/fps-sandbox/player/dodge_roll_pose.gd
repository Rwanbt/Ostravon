class_name DodgeRollPose
extends RefCounted
## Presentation-only tuck and dive extension for the dodge roll. The roll has no
## authored clip: this helper curls the mannequin into a ball so the somersault
## reads as a body rolling on the ground instead of a standing body spinning, and
## it stretches the same rig along the travel direction when the roll is a dive.
## The character visual owns the rotation and the grounded pivot height and calls
## apply() right after advancing the animation, so the pose lands on top of the
## animated one.
##
## Every aim is baked into a local target rotation measured from the neutral
## reference pose, then blended in local bone space. Building the target from the
## already-posed limb instead (the older global slerp) flipped the arc axis when a
## limb passed near-antiparallel to its aim: a calf could snap by more than 2 rad
## in one frame while the limb direction itself stayed continuous.
##
## Skeleton space is the mannequin's own: +Y toward the head, +Z out of the
## chest. Directions are absolute aims for the bone's child, applied parent
## first so each aim sees the already-aimed parent.

const MIN_WEIGHT: float = 0.001

## Dive extension targets in the frozen travel frame: +Z is the dive direction,
## +Y up and +X across it. A dive reaches head-first along the way it travels, so
## a backward or lateral dodge extends that way instead of always forward.
const EXTENSION_AIMS: Array[Dictionary] = [
	{"bone": &"spine_01", "child": &"spine_02", "direction": Vector3(0.0, 0.94, 0.34)},
	{"bone": &"spine_02", "child": &"spine_03", "direction": Vector3(0.0, 0.92, 0.40)},
	{"bone": &"spine_03", "child": &"neck_01", "direction": Vector3(0.0, 0.94, 0.35)},
	{"bone": &"neck_01", "child": &"Head", "direction": Vector3(0.0, 0.97, 0.24)},
	{"bone": &"thigh_l", "child": &"calf_l", "direction": Vector3(0.0, -0.93, -0.37)},
	{"bone": &"calf_l", "child": &"foot_l", "direction": Vector3(0.0, -0.97, -0.24)},
	{"bone": &"foot_l", "child": &"ball_l", "direction": Vector3(0.0, -0.30, -0.90)},
	{"bone": &"thigh_r", "child": &"calf_r", "direction": Vector3(0.0, -0.93, -0.37)},
	{"bone": &"calf_r", "child": &"foot_r", "direction": Vector3(0.0, -0.97, -0.24)},
	{"bone": &"foot_r", "child": &"ball_r", "direction": Vector3(0.0, -0.30, -0.90)},
	{"bone": &"upperarm_l", "child": &"lowerarm_l", "direction": Vector3(0.0, -0.30, 0.95)},
	{"bone": &"lowerarm_l", "child": &"hand_l", "direction": Vector3(0.0, -0.12, 0.99)},
	{"bone": &"hand_l", "child": &"middle_01_l", "direction": Vector3(0.0, -0.12, 0.99)},
	{"bone": &"upperarm_r", "child": &"lowerarm_r", "direction": Vector3(0.0, -0.30, 0.95)},
	{"bone": &"lowerarm_r", "child": &"hand_r", "direction": Vector3(0.0, -0.12, 0.99)},
	{"bone": &"hand_r", "child": &"middle_01_r", "direction": Vector3(0.0, -0.12, 0.99)},
]

## Sagittal tuck targets, from the hips to the head and down the legs.
const TUCK_AIMS: Array[Dictionary] = [
	{"bone": &"spine_01", "child": &"spine_02", "direction": Vector3(0.0, 0.82, 0.57)},
	{"bone": &"spine_02", "child": &"spine_03", "direction": Vector3(0.0, 0.48, 0.88)},
	{"bone": &"spine_03", "child": &"neck_01", "direction": Vector3(0.0, 0.22, 0.98)},
	{"bone": &"neck_01", "child": &"Head", "direction": Vector3(0.0, -0.20, 0.98)},
	{"bone": &"thigh_l", "child": &"calf_l", "direction": Vector3(0.0, 0.26, 0.97)},
	{"bone": &"calf_l", "child": &"foot_l", "direction": Vector3(0.0, 0.62, -0.78)},
	{"bone": &"foot_l", "child": &"ball_l", "direction": Vector3(0.0, -0.30, -0.95)},
	{"bone": &"thigh_r", "child": &"calf_r", "direction": Vector3(0.0, 0.26, 0.97)},
	{"bone": &"calf_r", "child": &"foot_r", "direction": Vector3(0.0, 0.62, -0.78)},
	{"bone": &"foot_r", "child": &"ball_r", "direction": Vector3(0.0, -0.30, -0.95)},
]

## Arm curl directions in skeleton space, mirrored by the rig's own side sign.
## The imported left shoulder is +X, so the inward component is -sign.
const UPPER_ARM_AIM := Vector3(-0.25, -0.75, 0.60)
const LOWER_ARM_AIM := Vector3(-0.25, -0.85, -0.45)


## @param weight           tuck amount, 0..1.
## @param extension_weight dive reach amount, 0..1; applied before the tuck so a
##                         dive extends first and then curls into the roll.
## @param reach            frozen travel direction in skeleton space (horizontal).
## @param reference        neutral global pose of the rig, one entry per bone.
##                         The aims are baked against this fixed pose, so no aim
##                         target depends on the limb's current direction.
## @param arm_weight       arm tuck amount; defaults to weight. The exit recovery
##                         keeps the arms folded after the legs release, so the
##                         hands cannot catch the floor while the feet are still up.
static func apply(rig: Skeleton3D, weight: float, extension_weight: float = 0.0,
		reach: Vector3 = Vector3.BACK, reference: Array[Transform3D] = [],
		arm_weight: float = -1.0) -> void:
	if rig == null:
		return
	if arm_weight < 0.0:
		arm_weight = weight
	if reference.is_empty():
		reference = capture_global_pose(rig)
	if extension_weight > MIN_WEIGHT:
		_apply_extension(rig, extension_weight, reach, reference)
	if weight > MIN_WEIGHT:
		_apply_targets(rig, reference, _body_tuck_targets(rig, reference), weight)
	if arm_weight > MIN_WEIGHT:
		_apply_targets(rig, reference, _arm_tuck_targets(rig, reference), arm_weight)


## @return the current global pose of every bone, in skeleton space. Used as the
## fixed reference the aims are measured from.
static func capture_global_pose(rig: Skeleton3D) -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	for index in rig.get_bone_count():
		poses.append(rig.get_bone_global_pose(index))
	return poses


static func _apply_extension(rig: Skeleton3D, weight: float, reach: Vector3,
		reference: Array[Transform3D]) -> void:
	var forward := Vector3(reach.x, 0.0, reach.z)
	if forward.length_squared() < 0.000001:
		forward = Vector3.BACK
	forward = forward.normalized()
	# Turn the travel frame into skeleton space once, so one aim table serves
	# every dodge direction.
	var frame := Basis(Vector3.UP.cross(forward), Vector3.UP, forward)
	var targets := {}
	for aim in EXTENSION_AIMS:
		_bake_aim(rig, reference, targets, aim.bone, aim.child, frame * aim.direction)
	_apply_targets(rig, reference, _local_targets(rig, reference, targets), weight)


static func _body_tuck_targets(rig: Skeleton3D, reference: Array[Transform3D]) -> Dictionary:
	var targets := {}
	for aim in TUCK_AIMS:
		_bake_aim(rig, reference, targets, aim.bone, aim.child, aim.direction)
	return _local_targets(rig, reference, targets)


static func _arm_tuck_targets(rig: Skeleton3D, reference: Array[Transform3D]) -> Dictionary:
	var targets := {}
	var chest := rig.find_bone(&"spine_03")
	if chest < 0 or chest >= reference.size():
		return {}
	var chest_x := reference[chest].origin.x
	for side in 2:
		var suffix := "_l" if side == 0 else "_r"
		var shoulder := rig.find_bone("upperarm" + suffix)
		if shoulder < 0 or shoulder >= reference.size():
			continue
		# The imported left shoulder is +X, so the sign comes from the neutral pose.
		var sign_x := signf(reference[shoulder].origin.x - chest_x)
		if is_zero_approx(sign_x):
			sign_x = 1.0
		var upper := Vector3(UPPER_ARM_AIM.x * sign_x, UPPER_ARM_AIM.y, UPPER_ARM_AIM.z)
		var lower := Vector3(LOWER_ARM_AIM.x * sign_x, LOWER_ARM_AIM.y, LOWER_ARM_AIM.z)
		_bake_aim(rig, reference, targets, "upperarm" + suffix, "lowerarm" + suffix, upper)
		_bake_aim(rig, reference, targets, "lowerarm" + suffix, "hand" + suffix, lower)
		# The hand follows the forearm so the fingers do not splay out of the ball.
		_bake_aim(rig, reference, targets, "hand" + suffix, "middle_01" + suffix, lower)
	return _local_targets(rig, reference, targets)


## Bakes one aim into a target global basis, keyed by bone index. The arc is
## measured from the neutral reference direction, never from the posed limb.
static func _bake_aim(rig: Skeleton3D, reference: Array[Transform3D], targets: Dictionary,
		bone: StringName, child: StringName, direction: Vector3) -> void:
	var index := rig.find_bone(bone)
	var next := rig.find_bone(child)
	if index < 0 or next < 0 or index >= reference.size() or next >= reference.size():
		return
	if direction.is_zero_approx():
		return
	var base := reference[index]
	var base_direction := reference[next].origin - base.origin
	if base_direction.is_zero_approx():
		return
	targets[index] = Basis(Quaternion(base_direction.normalized(), direction.normalized())) * base.basis


## Converts target global bases into local rotations relative to the target
## parent, so each bone can be blended independently of the live parent pose.
static func _local_targets(rig: Skeleton3D, reference: Array[Transform3D],
		globals: Dictionary) -> Dictionary:
	var locals := {}
	for index: int in globals:
		var parent := rig.get_bone_parent(index)
		var parent_basis: Basis = globals[parent] if globals.has(parent) \
			else (reference[parent].basis if parent >= 0 else Basis.IDENTITY)
		locals[index] = (parent_basis.inverse() * globals[index]).get_rotation_quaternion()
	return locals


## Applies a set of local targets. Instead of a direct slerp from the animated
## pose to the target (which flips when the two are near-antipodal), the blend
## walks through the neutral reference rotation: current -> reference -> target,
## both steps weighted. It is exact at weight 0 and 1 and has no branch cut.
static func _apply_targets(rig: Skeleton3D, reference: Array[Transform3D],
		targets: Dictionary, weight: float) -> void:
	for index: int in targets:
		var parent := rig.get_bone_parent(index)
		var reference_rotation: Quaternion = reference[index].basis.get_rotation_quaternion()
		if parent >= 0:
			reference_rotation = (reference[parent].basis.inverse()
				* reference[index].basis).get_rotation_quaternion()
		var current := rig.get_bone_pose_rotation(index)
		var to_reference := current.inverse() * reference_rotation
		var base := current * Quaternion.IDENTITY.slerp(to_reference, weight)
		var to_target: Quaternion = reference_rotation.inverse() * targets[index]
		rig.set_bone_pose_rotation(index, base * Quaternion.IDENTITY.slerp(to_target, weight))
