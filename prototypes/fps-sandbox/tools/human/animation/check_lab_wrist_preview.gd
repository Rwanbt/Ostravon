extends SceneTree
## Focused lab check for the opt-in paused neutral wrist-marker preview.
## No contact, grip or anatomy claim is involved.

const LAB: PackedScene = preload("res://labs/animation_lab/animation_lab.tscn")
const WristMarkerPreview = preload("res://labs/animation_lab/wrist_marker_preview.gd")
const EPSILON := 0.00001

var checks: int = 0
var failures: int = 0
var _lab: Control
var _skeleton: Skeleton3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_lab = LAB.instantiate()
	root.add_child(_lab)
	await process_frame
	_lab.set_process(false)
	_expect(bool(_lab.ready_to_sample), "lab is ready")
	if not bool(_lab.ready_to_sample):
		_finish()
		return
	_skeleton = _lab.appearance.adaptive_rig.skeleton
	_check_hidden_default()
	var walk := _clip_index("Walk")
	_expect(walk > 0, "Walk clip is listed")
	if walk <= 0:
		_finish()
		return
	_lab.set_wrist_marker_controls_visible(true)
	_lab.select_clip(walk)
	_lab.scrub(0.25)
	_check_enable_and_restore()
	_check_scrub()
	_check_orientation_modes()
	_check_ui_swap()
	_check_playback_guard()
	_finish()


func _check_hidden_default() -> void:
	_expect(not _lab.wrist_marker_toggle.visible, "wrist marker control is hidden by default")
	_expect(not _lab.wrist_marker_status.visible, "wrist marker status is hidden by default")
	_expect(not _lab.wrist_mode_menu.visible, "wrist orientation control is hidden by default")
	_expect(_lab.wrist_mode_menu.selected == 0, "wrist orientation control defaults to global")
	_expect(not _lab.wrist_marker_preview_enabled(), "wrist marker preview is off by default")
	_expect(not _lab.wrist_marker_applied(), "no wrist marker pose is applied by default")
	_expect(not _lab.wrist_marker_markers_visible(), "markers are invisible by default")
	_expect(_lab.wrist_marker_marker_count() == 2, "two neutral markers exist")


func _check_enable_and_restore() -> void:
	var raw: RefCounted = _lab.appearance.pose_frame(0.0)
	_lab.set_wrist_marker_preview(true)
	_expect(_lab.wrist_marker_applied(), "wrist marker preview applies")
	_expect(_lab.wrist_marker_markers_visible(), "markers become visible")
	var result: Dictionary = _lab.wrist_marker_result()
	_expect(bool(result.get("ok", false)), "controller reports success")
	_expect(float(result.get("left_error_m", INF)) < EPSILON, "left hand reaches the marker")
	_expect(float(result.get("right_error_m", INF)) < EPSILON, "right hand reaches the marker")
	_expect(_hands_at_markers(), "published pose has both hands at their markers")
	_expect(_hands_orientation_preserved(raw), "sampled-clip wrist orientation is preserved")
	_expect(_non_arm_unchanged(raw, _lab.appearance.pose_frame(0.0)), "non-arm bones are unchanged")
	_expect(_lab.wrist_marker_status.text.contains("no contact"), "status makes no contact claim")
	_lab.set_wrist_marker_preview(false)
	_expect(not _lab.wrist_marker_applied(), "disable clears the preview")
	_expect(not _lab.wrist_marker_markers_visible(), "markers disappear on disable")
	_expect(_frames_close(raw, _lab.appearance.pose_frame(0.0)), "disable restores the raw pose")
	_expect(_hands_match_raw(raw), "both arms restore independently")


func _check_scrub() -> void:
	_lab.scrub(0.5)
	var raw: RefCounted = _lab.appearance.pose_frame(0.0)
	_lab.set_wrist_marker_preview(true)
	_expect(_lab.wrist_marker_applied(), "preview applies before scrub")
	_lab.scrub(0.75)
	_expect(_lab.wrist_marker_applied(), "preview remains applied after scrub")
	_expect(_hands_at_markers(), "scrubbed pose keeps both hands at markers")
	_lab.set_wrist_marker_preview(false)
	_lab.scrub(0.5)
	_expect(_frames_close(raw, _lab.appearance.pose_frame(0.0)),
		"scrubbed preview restores the same raw phase")


func _check_orientation_modes() -> void:
	_lab.scrub(0.25)
	var raw: RefCounted = _lab.appearance.pose_frame(0.0)
	var raw_local := _hand_local_bases()
	_expect(_lab.wrist_marker.orientation_mode() == WristMarkerPreview.ORIENTATION_GLOBAL_PRESERVED,
		"global-preserved orientation is the default")
	_expect(not _lab.wrist_marker.set_orientation_mode(99), "unknown orientation mode is rejected")
	_expect(_lab.wrist_marker.orientation_mode() == WristMarkerPreview.ORIENTATION_GLOBAL_PRESERVED,
		"rejected mode does not change the default")
	_lab.set_wrist_marker_preview(true)
	_expect(_hands_orientation_preserved(raw), "default mode preserves global wrist orientation")
	_expect(_hands_at_markers(), "default mode preserves exact endpoints")
	_lab.set_wrist_marker_preview(false)
	_expect(_frames_close(raw, _lab.appearance.pose_frame(0.0)), "default mode restores raw exactly")
	_expect(_lab.wrist_marker.set_orientation_mode(WristMarkerPreview.ORIENTATION_SAMPLED_FOREARM_RELATIVE),
		"sampled forearm-relative mode is accepted")
	_lab.set_wrist_marker_preview(true)
	_expect(_lab.wrist_marker.orientation_mode() == WristMarkerPreview.ORIENTATION_SAMPLED_FOREARM_RELATIVE,
		"sampled mode is active")
	_expect(_hands_at_markers(), "sampled mode preserves exact endpoints")
	_expect(_hands_local_match(raw_local), "sampled mode restores the sampled forearm-relative local wrist")
	_expect(not _hands_orientation_preserved(raw), "sampled mode changes the global wrist orientation")
	_expect(_non_arm_unchanged(raw, _lab.appearance.pose_frame(0.0)), "sampled mode leaves non-arm bones unchanged")
	_lab.set_wrist_marker_preview(false)
	_expect(_frames_close(raw, _lab.appearance.pose_frame(0.0)), "sampled mode restores raw exactly")
	_expect(_lab.wrist_marker.set_orientation_mode(WristMarkerPreview.ORIENTATION_GLOBAL_PRESERVED),
		"global-preserved mode can be restored")
	_lab.set_wrist_marker_preview(true)
	_expect(_hands_orientation_preserved(raw), "restored default mode preserves global wrist orientation")
	_lab.set_wrist_marker_preview(false)


func _hand_local_bases() -> Dictionary:
	var bases := {}
	for side: String in ["left", "right"]:
		var hand := &"hand_l" if side == "left" else &"hand_r"
		bases[side] = _skeleton.get_bone_pose(_skeleton.find_bone(hand)).basis
	return bases


func _hands_local_match(raw_local: Dictionary) -> bool:
	for side: String in ["left", "right"]:
		var hand := &"hand_l" if side == "left" else &"hand_r"
		var actual: Basis = _skeleton.get_bone_pose(_skeleton.find_bone(hand)).basis
		var expected: Basis = raw_local[side]
		if actual.x.distance_to(expected.x) >= EPSILON:
			return false
		if actual.y.distance_to(expected.y) >= EPSILON:
			return false
		if actual.z.distance_to(expected.z) >= EPSILON:
			return false
	return true


func _check_ui_swap() -> void:
	_expect(_lab.wrist_mode_menu.visible, "wrist orientation control is visible with the preview")
	_lab.scrub(0.25)
	var raw: RefCounted = _lab.appearance.pose_frame(0.0)
	var raw_local := _hand_local_bases()
	_lab.set_wrist_marker_preview(true)
	_expect(_hands_orientation_preserved(raw), "UI starts with global-preserved orientation")
	_lab.wrist_mode_menu.select(1)
	_lab._on_wrist_orientation_mode_selected(1)
	_expect(_lab.wrist_marker_applied(), "mode swap while active keeps the preview applied")
	_expect(_lab.wrist_marker.orientation_mode() == WristMarkerPreview.ORIENTATION_SAMPLED_FOREARM_RELATIVE,
		"UI swap selects sampled forearm-relative mode")
	_expect(_hands_at_markers(), "UI swap preserves exact endpoints")
	_expect(_hands_local_match(raw_local), "UI swap restores sampled forearm-relative local wrists")
	_expect(not _hands_orientation_preserved(raw), "UI swap changes world wrist orientation")
	_expect(_non_arm_unchanged(raw, _lab.appearance.pose_frame(0.0)), "UI swap leaves non-arm bones unchanged")
	_lab.set_wrist_marker_preview(false)
	_expect(_frames_close(raw, _lab.appearance.pose_frame(0.0)), "UI swap restores raw exactly after off")
	_lab.set_wrist_marker_preview(true)
	_lab.wrist_mode_menu.select(0)
	_lab._on_wrist_orientation_mode_selected(0)
	_expect(_lab.wrist_marker_applied(), "swapping back while active keeps the preview applied")
	_expect(_hands_orientation_preserved(raw), "swapping back restores global wrist orientation")
	_expect(_hands_at_markers(), "swapping back preserves exact endpoints")
	_lab.set_wrist_marker_preview(false)
	_expect(_frames_close(raw, _lab.appearance.pose_frame(0.0)), "second swap restores raw exactly after off")
	_expect(_lab.wrist_mode_menu.selected == 0, "UI ends on the default global mode")


func _check_playback_guard() -> void:
	_lab.scrub(0.3)
	_lab.set_wrist_marker_preview(true)
	_expect(_lab.wrist_marker_applied(), "preview applies before playback")
	_lab.play_toggle.set_pressed_no_signal(true)
	_lab._on_play_toggled(true)
	_expect(not _lab.wrist_marker_applied(), "playback removes the paused wrist preview")
	_expect(not _lab.wrist_marker_markers_visible(), "playback hides the markers")
	_lab.play_toggle.set_pressed_no_signal(false)
	_lab._on_play_toggled(false)


func _hands_at_markers() -> bool:
	for side: String in ["left", "right"]:
		var hand := &"hand_l" if side == "left" else &"hand_r"
		var index := _skeleton.find_bone(hand)
		var hand_position := _skeleton.get_bone_global_pose(index).origin
		if hand_position.distance_to(_lab.wrist_marker_marker_position(side)) >= EPSILON:
			return false
	return true


func _hands_orientation_preserved(raw: RefCounted) -> bool:
	var current: RefCounted = _lab.appearance.pose_frame(0.0)
	for side: String in ["left", "right"]:
		var hand := &"hand_l" if side == "left" else &"hand_r"
		var before: Basis = (raw.pose[hand] as Transform3D).basis
		var after: Basis = (current.pose[hand] as Transform3D).basis
		if before.x.distance_to(after.x) >= EPSILON:
			return false
		if before.y.distance_to(after.y) >= EPSILON:
			return false
		if before.z.distance_to(after.z) >= EPSILON:
			return false
	return true


func _hands_match_raw(raw: RefCounted) -> bool:
	for side: String in ["left", "right"]:
		var hand := &"hand_l" if side == "left" else &"hand_r"
		var expected: Transform3D = raw.pose[hand]
		var actual: Transform3D = _lab.appearance.pose_frame(0.0).pose[hand]
		if not actual.is_equal_approx(expected):
			return false
	return true


func _non_arm_unchanged(before: RefCounted, after: RefCounted) -> bool:
	for bone: int in _skeleton.get_bone_count():
		if _under_arm(bone):
			continue
		var name: StringName = _skeleton.get_bone_name(bone)
		var expected: Transform3D = before.pose[name]
		var actual: Transform3D = after.pose[name]
		if not actual.is_equal_approx(expected):
			return false
	return true


func _under_arm(bone: int) -> bool:
	for side: String in ["left", "right"]:
		var root := _skeleton.find_bone(&"upperarm_l" if side == "left" else &"upperarm_r")
		var current := bone
		while current >= 0:
			if current == root:
				return true
			current = _skeleton.get_bone_parent(current)
	return false


func _frames_close(first: RefCounted, second: RefCounted) -> bool:
	if first.pose.size() != second.pose.size():
		return false
	for name: StringName in first.pose:
		if not second.pose.has(name):
			return false
		if not (first.pose[name] as Transform3D).is_equal_approx(second.pose[name]):
			return false
	return first.body_world_transform.is_equal_approx(second.body_world_transform)


func _clip_index(clip_name: String) -> int:
	for index: int in _lab.clip_menu.item_count:
		if _lab.clip_menu.get_item_text(index) == clip_name:
			return index
	return -1


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: ", message)


func _finish() -> void:
	print("Lab wrist marker preview: %d passed, %d failed" % [checks - failures, failures])
	quit(0 if failures == 0 else 1)
