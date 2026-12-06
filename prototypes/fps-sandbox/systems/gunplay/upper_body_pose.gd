class_name GunplayUpperBodyPose
extends RefCounted

const POSES: Array[StringName] = [&"Pistol_Idle", &"Pistol_Aim_Neutral", &"Pistol_Shoot", &"Pistol_Reload"]
var _tree: AnimationTree
var _pose: StringName
var _blend: AnimationNodeBlend2
var _torso_paths: Array[NodePath] = []
var _arms_only := false


func setup(visual: CharacterVisual) -> bool:
	_tree = visual.get_node("AnimationTree") as AnimationTree
	var graph := _tree.tree_root as AnimationNodeBlendTree
	var player := visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if graph == null or player == null:
		return false
	for clip in POSES:
		if not player.has_animation(clip):
			return false
	var selector := AnimationNodeTransition.new()
	selector.input_count = POSES.size()
	selector.xfade_time = 0.08
	graph.add_node(&"PistolPose", selector)
	var blend := AnimationNodeBlend2.new()
	blend.filter_enabled = true
	_blend = blend
	var aim := player.get_animation(&"Pistol_Aim_Neutral")
	for track in aim.get_track_count():
		var path := aim.track_get_path(track)
		var bone := str(path).get_slice(":", 1)
		if _is_upper_body(bone):
			blend.set_filter_path(path, true)
			if not _is_arm(bone):
				_torso_paths.append(path)
	graph.add_node(&"PistolUpperBody", blend)
	for index in POSES.size():
		var clip := POSES[index]
		var node := AnimationNodeAnimation.new()
		node.animation = clip
		selector.set_input_name(index, str(clip))
		graph.add_node(clip, node)
		var rate := AnimationNodeTimeScale.new()
		var rate_name := StringName("PistolRate_" + str(clip))
		graph.add_node(rate_name, rate)
		if clip == &"Pistol_Shoot" or clip == &"Pistol_Reload":
			var seek_name := StringName("PistolSeek_" + str(clip))
			graph.add_node(seek_name, AnimationNodeTimeSeek.new())
			graph.connect_node(seek_name, 0, clip)
			graph.connect_node(rate_name, 0, seek_name)
		else:
			graph.connect_node(rate_name, 0, clip)
		graph.connect_node(&"PistolPose", index, rate_name)
	graph.disconnect_node(&"output", 0)
	graph.connect_node(&"PistolUpperBody", 0, &"Selector")
	graph.connect_node(&"PistolUpperBody", 1, &"PistolPose")
	graph.connect_node(&"output", 0, &"PistolUpperBody")
	update(0.0, POSES[0], 1.0)
	return true


func update(weight: float, clip: StringName, rate: float, action_time: float = -1.0,
		low_pose: float = 0.0) -> void:
	var arms_only := low_pose >= 0.34
	if arms_only != _arms_only:
		_arms_only = arms_only
		for path in _torso_paths:
			_blend.set_filter_path(path, not arms_only)
	# Pass through zero at the mask change so no spine track snaps into a new pose.
	var standing := 1.0 - smoothstep(0.0, 0.34, low_pose)
	var arms := 0.66 * smoothstep(0.34, 0.86, low_pose)
	_tree.set("parameters/PistolUpperBody/blend_amount", weight * (arms if arms_only else standing))
	if clip != _pose:
		_tree.set("parameters/PistolPose/transition_request", str(clip))
		_pose = clip
	_tree.set("parameters/PistolRate_%s/scale" % clip, rate)
	if action_time >= 0.0 and weight > 0.0:
		_tree.set("parameters/PistolSeek_%s/seek_request" % clip, action_time)


func _is_upper_body(bone: String) -> bool:
	return bone in ["spine_02", "spine_03", "neck_01", "Head"] or bone.begins_with("clavicle") or _is_arm(bone)


func _is_arm(bone: String) -> bool:
	for stem in ["upperarm", "lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky"]:
		if bone.begins_with(stem):
			return true
	return false
