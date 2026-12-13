extends RefCounted
## Local animation-lab prop preview. Existing game asset markers are authored
## in mannequin wrist convention; adapt that orientation to the fitted rest
## frame. No gameplay mount, muzzle provider, finger contact or firing logic.
const Calibration = preload("res://systems/character/animation/human_equipment_calibration.gd")
const LimbIK = preload("res://systems/character/animation/human_limb_ik.gd")
const Avatar = preload("res://systems/character/human_preview_avatar.gd")
const ASSETS: Array[PackedScene] = [
	preload("res://systems/gunplay/pistol_viewmodel.tscn"),
	preload("res://systems/gunplay/p90_viewmodel.tscn"),
	preload("res://systems/gunplay/sniper_preview_viewmodel.tscn")
]
var node: Node3D
var report: Dictionary = {}
var _primary: Transform3D
var _secondary: Transform3D
var _has_secondary: bool = false

func select(parent: Node3D,index: int) -> bool:
	clear()
	if not is_instance_valid(parent) or index<0 or index>=ASSETS.size():
		return false
	node = ASSETS[index].instantiate() as Node3D
	parent.add_child(node)
	node.hide()
	var primary: Variant = Calibration.anchor_from_marker(node,node.get_node_or_null("PrimaryGrip") as Marker3D)
	var secondary: Variant = Calibration.anchor_from_marker(node,node.get_node_or_null("SupportGrip") as Marker3D)
	if primary==null:
		clear()
		return false
	_primary = primary
	_has_secondary = secondary!=null
	_secondary = secondary if _has_secondary else Transform3D.IDENTITY
	return true

func update(avatar: Avatar, support_ik: bool = false) -> bool:
	report = {}
	if not is_instance_valid(node) or not is_instance_valid(avatar) or not avatar.ready_to_sample or not avatar.equipment_sockets.is_valid():
		if is_instance_valid(node):
			node.hide()
		return false
	var right: Transform3D = avatar.equipment_sockets.world_transform(&"hand_r")
	var left: Transform3D = avatar.equipment_sockets.world_transform(&"hand_l")
	var donor: Skeleton3D = avatar.retarget._source
	var fitted: Skeleton3D = avatar.skeleton
	var di: int = donor.find_bone("hand_r")
	var ti: int = fitted.find_bone("hand_r")
	if di<0 or ti<0:
		node.hide()
		return false
	# Match HumanRetarget's rest-frame convention, not a guessed Euler offset.
	var r: Basis = fitted.get_bone_global_rest(ti).basis.orthonormalized()
	var d: Basis = donor.get_bone_global_rest(di).basis.orthonormalized()
	var alignment := Basis(Quaternion(r.y,d.y))
	right.basis = (right.basis*(alignment*r).inverse()*d).orthonormalized()
	var fit: Dictionary = Calibration.fit(right,_primary,_secondary if _has_secondary else null,left if _has_secondary else null)
	if fit.is_empty():
		node.hide()
		return false
	var before: float = fit.get("secondary_position_error_m",0.0)
	var solved: bool = false
	var reason: String = "disabled"
	if support_ik and _has_secondary:
		var ik := LimbIK.new()
		reason = "chain_invalid"
		if ik.bind(fitted,&"upperarm_l",&"lowerarm_l",&"hand_l"):
			var chain: Array[int] = [ik.root_bone(),ik.middle_bone(),ik.end_bone()]
			var saved: Array[Transform3D] = []
			for bone: int in chain:
				saved.append(fitted.get_bone_pose(bone))
			var target: Vector3 = fitted.to_local(fit.secondary_target.origin)
			var shoulder: Vector3 = fitted.get_bone_global_pose(chain[0]).origin
			var elbow: Vector3 = fitted.get_bone_global_pose(chain[1]).origin
			# The IK is a positional contact experiment; refuse unreachable
			# targets rather than permanently distorting an authored pose.
			reason = "unreachable"
			if ik.solve(target,elbow-shoulder) and not ik.last_clamped and ik.last_reached_position.distance_to(target)<=0.001:
				if avatar.publish_pose():
					left = avatar.equipment_sockets.world_transform(&"hand_l")
					var after: Dictionary = Calibration.fit(right,_primary,_secondary,left)
					if not after.is_empty() and after.secondary_position_error_m<=0.001:
						fit = after
						solved = true
						reason = "position_contact"
			if not solved:
				for i: int in chain.size():
					fitted.set_bone_pose(chain[i],saved[i])
				fitted.force_update_all_bone_transforms()
				avatar.publish_pose()
	node.global_transform = fit.asset_transform
	node.show()
	report = {"primary_error_m":fit.primary_position_error_m,"primary_angle_rad":fit.primary_angle_error_rad,
		"support_before_m":before,"support_error_m":fit.get("secondary_position_error_m",0.0),
		"support_angle_rad":fit.get("secondary_angle_error_rad",0.0),"has_support":_has_secondary,
		"ik_applied":solved,"ik_reason":reason}
	return true

func clear() -> void:
	if is_instance_valid(node):
		node.free()
	node = null
	report = {}
