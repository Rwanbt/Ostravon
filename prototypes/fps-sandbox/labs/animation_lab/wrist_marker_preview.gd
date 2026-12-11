extends RefCounted
## Opt-in paused wrist marker preview. This controller owns two neutral
## abstract sphere markers and solves both existing two-link arm chains toward
## them. It makes no anatomy or hand-contact claim.
##
## The caller samples the raw pose first, then calls apply() and publishes the
## final pose once. restore() rewrites only the snapped arm-chain locals, so no
## other bone or node is touched.

const LimbIK := preload("res://systems/character/animation/human_limb_ik.gd")

const CHAINS := {
	"left": {"root": &"upperarm_l", "middle": &"lowerarm_l", "end": &"hand_l"},
	"right": {"root": &"upperarm_r", "middle": &"lowerarm_r", "end": &"hand_r"},
}
const TARGET_FRACTION := 0.6
const ORIENTATION_GLOBAL_PRESERVED := 0
const ORIENTATION_SAMPLED_FOREARM_RELATIVE := 1
const MARKER_RADIUS := 0.018
const MARKER_COLOR_LEFT := Color(0.30, 0.62, 1.0, 1.0)
const MARKER_COLOR_RIGHT := Color(1.0, 0.58, 0.25, 1.0)

var _stage: Node3D
var _skeleton: Skeleton3D
var _body: MeshInstance3D
var _markers := {"left": null, "right": null}
var _solvers := {"left": null, "right": null}
var _snapshot := {}
var _applied := false
var _last := {}
var _orientation_mode := ORIENTATION_GLOBAL_PRESERVED


func set_orientation_mode(mode: int) -> bool:
	if mode != ORIENTATION_GLOBAL_PRESERVED and mode != ORIENTATION_SAMPLED_FOREARM_RELATIVE:
		return false
	_orientation_mode = mode
	return true


func orientation_mode() -> int:
	return _orientation_mode


func setup(stage: Node3D, skeleton: Skeleton3D, body: MeshInstance3D) -> bool:
	if stage == null or skeleton == null or body == null:
		return false
	_stage = stage
	_skeleton = skeleton
	_body = body
	for side: String in ["left", "right"]:
		var chain: Dictionary = CHAINS[side]
		var ik: RefCounted = LimbIK.new()
		if not ik.bind(_skeleton, chain["root"], chain["middle"], chain["end"]):
			return false
		_solvers[side] = ik
		var marker := MeshInstance3D.new()
		marker.name = "WristMarker_" + side
		var sphere := SphereMesh.new()
		sphere.radius = MARKER_RADIUS
		sphere.height = MARKER_RADIUS * 2.0
		sphere.radial_segments = 12
		sphere.rings = 6
		marker.mesh = sphere
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		# The wrist origin is inside the skin; these diagnostic markers must remain visible.
		material.no_depth_test = true
		material.albedo_color = MARKER_COLOR_LEFT if side == "left" else MARKER_COLOR_RIGHT
		marker.material_override = material
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.visible = false
		_stage.add_child(marker)
		_markers[side] = marker
	return true


func apply() -> Dictionary:
	if _skeleton == null or _stage == null:
		return {"ok": false, "reason": "preview not set up"}
	var targets := _targets()
	if targets.is_empty():
		return {"ok": false, "reason": "targets unavailable"}
	var sampled_local := {}
	for side: String in ["left", "right"]:
		var hand := _skeleton.find_bone(CHAINS[side]["end"])
		sampled_local[side] = _skeleton.get_bone_pose(hand).basis
	_snapshot.clear()
	for side: String in ["left", "right"]:
		for bone: StringName in _chain_names(side):
			var index := _skeleton.find_bone(bone)
			_snapshot[index] = _skeleton.get_bone_pose(index)
	var results := {}
	for side: String in ["left", "right"]:
		var chain: Dictionary = CHAINS[side]
		var elbow := _skeleton.get_bone_global_pose(_skeleton.find_bone(chain["middle"])).origin
		var ik: RefCounted = _solvers[side]
		if not ik.solve(targets[side], elbow - _skeleton.get_bone_global_pose(_skeleton.find_bone(chain["root"])).origin):
			_restore_snapshot()
			return {"ok": false, "reason": "IK solve failed"}
		var hand := _skeleton.find_bone(chain["end"])
		if _orientation_mode == ORIENTATION_SAMPLED_FOREARM_RELATIVE:
			_skeleton.set_bone_pose_rotation(hand, (sampled_local[side] as Basis).get_rotation_quaternion())
			_skeleton.force_update_all_bone_transforms()
		var reached := _skeleton.get_bone_global_pose(hand).origin
		results[side] = reached.distance_to(targets[side])
		_update_marker(side, targets[side])
	_applied = true
	_last = {
		"ok": true,
		"left_error_m": results["left"],
		"right_error_m": results["right"],
		"orientation_mode": _orientation_mode,
	}
	return _last


func restore() -> void:
	_restore_snapshot()
	for side: String in ["left", "right"]:
		var marker: MeshInstance3D = _markers[side]
		if is_instance_valid(marker):
			marker.visible = false
	_applied = false
	_last = {}


func applied() -> bool:
	return _applied


func markers_visible() -> bool:
	for side: String in ["left", "right"]:
		var marker: MeshInstance3D = _markers[side]
		if not is_instance_valid(marker) or not marker.visible:
			return false
	return true


func marker_count() -> int:
	var count := 0
	for side: String in ["left", "right"]:
		if is_instance_valid(_markers[side]):
			count += 1
	return count


func marker_position(side: String) -> Vector3:
	var marker: MeshInstance3D = _markers.get(side)
	return marker.global_position if is_instance_valid(marker) else Vector3.ZERO


func last_result() -> Dictionary:
	return _last


func _targets() -> Dictionary:
	var targets := {}
	for side: String in ["left", "right"]:
		var chain: Dictionary = CHAINS[side]
		var shoulder := _skeleton.get_bone_global_pose(_skeleton.find_bone(chain["root"])).origin
		var hand := _skeleton.get_bone_global_pose(_skeleton.find_bone(chain["end"])).origin
		var reach := _reach(chain)
		if reach <= 0.0001:
			return {}
		targets[side] = shoulder + (hand - shoulder).normalized() * reach * TARGET_FRACTION
	return targets


func _reach(chain: Dictionary) -> float:
	var a := _skeleton.get_bone_global_pose(_skeleton.find_bone(chain["root"])).origin
	var b := _skeleton.get_bone_global_pose(_skeleton.find_bone(chain["middle"])).origin
	var c := _skeleton.get_bone_global_pose(_skeleton.find_bone(chain["end"])).origin
	return a.distance_to(b) + b.distance_to(c)


func _update_marker(side: String, target: Vector3) -> void:
	var marker: MeshInstance3D = _markers[side]
	if not is_instance_valid(marker):
		return
	marker.global_position = _skeleton.global_transform * target
	marker.visible = true


func _restore_snapshot() -> void:
	for index: int in _snapshot:
		_skeleton.set_bone_pose(index, _snapshot[index])
	if _skeleton != null:
		_skeleton.force_update_all_bone_transforms()
	_snapshot.clear()


func _chain_names(side: String) -> Array[StringName]:
	var chain: Dictionary = CHAINS[side]
	return [chain["root"], chain["middle"], chain["end"]]
