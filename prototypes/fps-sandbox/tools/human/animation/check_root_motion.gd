extends SceneTree
## Standalone reproducible measurement of the canonical donor's root and pelvis
## tracks and loop displacement.
##
## Loads assets/characters/quaternius/mannequin-preview.glb directly (the donor, not
## the retargeted human), samples every animation at fixed phases, and reports:
##   - root bone tracks and actual root local motion;
##   - pelvis local translation, vertical bob amplitude and start/end loop displacement;
##   - whether the motion is root motion or periodic pelvis bob.
##
## No speed, world travel, distance-per-second or gameplay behaviour is inferred.
## Root motion and pelvis bob are deliberately reported separately. The tool is
## read-only and writes nothing inside the project.

const DONOR: PackedScene = preload("res://assets/characters/quaternius/mannequin-preview.glb")

const SCHEMA_VERSION := 1
const TOOL_NAME := "check_root_motion"
const SAMPLE_COUNT := 48
const REPORTING_FLOOR_M := 0.00001
const ROOT_TRANSLATION_FLOOR_M := 0.000001
const METRIC_SCOPE := "canonical donor root/pelvis tracks and loop displacement; no speed, world travel or gameplay inference"
const INTERPRETATION := "Root track count and world root displacement define clip root motion; pelvis world-space vertical oscillation with matching loop endpoints is periodic bob. Horizontal pelvis displacement is reported as measured in-place motion, not world travel or speed. A tiny root rotation range with zero root tracks is numerical pose noise, not authored motion."

var _skeleton: Skeleton3D
var _player: AnimationPlayer
var _donor: Node3D
var _options: Dictionary = {}
var _help_requested := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_options = _parse_options()
	if _options.is_empty():
		if not _help_requested:
			printerr("ROOT MOTION ERROR: invalid options")
			quit(1)
		return
	var started := Time.get_ticks_usec()
	_donor = DONOR.instantiate()
	root.add_child(_donor)
	var skeletons := _donor.find_children("*", "Skeleton3D", true, false)
	var players := _donor.find_children("*", "AnimationPlayer", true, false)
	if skeletons.size() != 1 or players.size() != 1:
		printerr("ROOT MOTION ERROR: donor must contain one Skeleton3D and one AnimationPlayer")
		quit(1)
		return
	_skeleton = skeletons[0] as Skeleton3D
	_player = players[0] as AnimationPlayer
	var root_index := _skeleton.find_bone("root")
	var pelvis_index := _skeleton.find_bone("pelvis")
	if root_index < 0 or pelvis_index < 0:
		printerr("ROOT MOTION ERROR: donor is missing root or pelvis bone")
		quit(1)
		return
	var clips := Array(_player.get_animation_list())
	clips.sort()
	var runs: Array = []
	for clip: String in clips:
		runs.append(_measure_clip(clip, root_index, pelvis_index))
	var summary := _summarize(runs)
	var report := {
		"schema_version": SCHEMA_VERSION,
		"tool": TOOL_NAME,
		"metric_scope": METRIC_SCOPE,
		"interpretation": INTERPRETATION,
		"donor": "res://assets/characters/quaternius/mannequin-preview.glb",
		"sample_count": SAMPLE_COUNT,
		"speed_inferred": false,
		"world_travel_inferred": false,
		"gameplay_changes": false,
		"reporting_thresholds": {
			"pelvis_vertical_floor_m": REPORTING_FLOOR_M,
			"root_translation_floor_m": ROOT_TRANSLATION_FLOOR_M,
			"note": "reporting floor only; not an acceptance criterion or a gameplay threshold",
		},
		"summary": summary,
		"clips": runs,
		"evidence_sha256": "",
		"elapsed_ms": (Time.get_ticks_usec() - started) / 1000,
	}
	report["evidence_sha256"] = _sha256({"summary": summary, "clips": runs})
	if not _emit(report):
		quit(1)
		return
	_donor.queue_free()
	quit(0)


func _parse_options() -> Dictionary:
	var options := {"out": ""}
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			options["out"] = argument.trim_prefix("--out=")
		elif argument == "--help":
			print("Usage: godot --headless --path <project> --script res://tools/human/animation/check_root_motion.gd -- [--out=file]")
			print("Measures the canonical donor root and pelvis tracks and loop displacement.")
			print("Reports root motion separately from periodic pelvis bob; infers no speed or world travel.")
			_help_requested = true
			quit(0)
			return {}
		else:
			printerr("ROOT MOTION ERROR: unknown option: ", argument)
			return {}
	return options


func _measure_clip(clip: String, root_index: int, pelvis_index: int) -> Dictionary:
	var animation: Animation = _player.get_animation(clip)
	var duration: float = animation.length
	var loop_mode := animation.loop_mode
	var looped := loop_mode != Animation.LOOP_NONE
	var tracks := _audit_tracks(animation)
	_player.play(clip)
	_player.pause()
	var root_rest := _skeleton.get_bone_global_rest(root_index)
	var pelvis_rest := _skeleton.get_bone_global_rest(pelvis_index)
	var skeleton_world := _skeleton.global_transform
	var root_rest_world := skeleton_world * root_rest.origin
	var pelvis_rest_world := skeleton_world * pelvis_rest.origin
	var root_positions: Array[Vector3] = []
	var root_rotations: Array[Quaternion] = []
	var pelvis_positions: Array[Vector3] = []
	for index: int in SAMPLE_COUNT:
		var phase := float(index) / float(SAMPLE_COUNT - 1)
		_player.seek(phase * duration, true)
		_skeleton.force_update_all_bone_transforms()
		var root_pose := _skeleton.get_bone_pose(root_index)
		var root_global := _skeleton.get_bone_global_pose(root_index)
		var pelvis_global := _skeleton.get_bone_global_pose(pelvis_index)
		root_positions.append(skeleton_world * root_global.origin)
		root_rotations.append(root_pose.basis.get_rotation_quaternion())
		pelvis_positions.append(skeleton_world * pelvis_global.origin)
	var root_metrics := _translation_metrics(root_positions, root_rest_world)
	root_metrics["rotation_range_deg"] = _rotation_range_deg(root_rotations)
	var pelvis_metrics := _translation_metrics(pelvis_positions, pelvis_rest_world)
	pelvis_metrics["bob_amplitude_m"] = float(pelvis_metrics["vertical_range_m"])
	pelvis_metrics["position_track_key_count"] = int(tracks["pelvis"]["position_keys"])
	var root_motion_present := int(tracks["root"]["track_count"]) > 0 \
		or float(root_metrics["range_m"]) > ROOT_TRANSLATION_FLOOR_M
	var pelvis_translation_present := int(tracks["pelvis"]["position_keys"]) > 0 \
		or float(pelvis_metrics["range_m"]) > REPORTING_FLOOR_M
	var pelvis_periodic_bob := looped and pelvis_translation_present \
		and float(pelvis_metrics["vertical_range_m"]) > REPORTING_FLOOR_M \
		and float(pelvis_metrics["start_end_vertical_m"]) <= REPORTING_FLOOR_M
	var horizontal_loop_displacement := looped \
		and float(pelvis_metrics["start_end_horizontal_m"]) > REPORTING_FLOOR_M
	var horizontal_start_end_displacement := float(pelvis_metrics["start_end_horizontal_m"]) > REPORTING_FLOOR_M
	return {
		"clip": clip,
		"duration_s": duration,
		"loop_mode": _loop_mode_name(loop_mode),
		"looped": looped,
		"sample_count": SAMPLE_COUNT,
		"tracks": tracks,
		"root": {
			"rest_origin": _vec(root_rest_world),
			"track_count": int(tracks["root"]["track_count"]),
			"range_m": float(root_metrics["range_m"]),
			"net_m": float(root_metrics["net_m"]),
			"horizontal_net_m": float(root_metrics["horizontal_net_m"]),
			"vertical_range_m": float(root_metrics["vertical_range_m"]),
			"rotation_range_deg": float(root_metrics["rotation_range_deg"]),
		},
		"pelvis": {
			"rest_origin": _vec(pelvis_rest_world),
			"position_track_count": int(tracks["pelvis"]["position_count"]),
			"position_track_key_count": int(tracks["pelvis"]["position_keys"]),
			"range_m": float(pelvis_metrics["range_m"]),
			"net_m": float(pelvis_metrics["net_m"]),
			"horizontal_net_m": float(pelvis_metrics["horizontal_net_m"]),
			"vertical_range_m": float(pelvis_metrics["vertical_range_m"]),
			"start_end_distance_m": float(pelvis_metrics["start_end_distance_m"]),
			"start_end_horizontal_m": float(pelvis_metrics["start_end_horizontal_m"]),
			"start_end_vertical_m": float(pelvis_metrics["start_end_vertical_m"]),
			"bob_amplitude_m": float(pelvis_metrics["bob_amplitude_m"]),
			"min_y_m": float(pelvis_metrics["min_y_m"]),
			"max_y_m": float(pelvis_metrics["max_y_m"]),
		},
		"classification": {
			"root_motion_present": root_motion_present,
			"pelvis_translation_present": pelvis_translation_present,
			"pelvis_periodic_bob": pelvis_periodic_bob,
			"horizontal_loop_displacement": horizontal_loop_displacement,
			"horizontal_start_end_displacement": horizontal_start_end_displacement,
			"root_motion_is_pelvis_bob": not root_motion_present and pelvis_periodic_bob,
		},
	}


func _audit_tracks(animation: Animation) -> Dictionary:
	var root := {"track_count": 0, "position_count": 0, "rotation_count": 0, "scale_count": 0}
	var pelvis := {"track_count": 0, "position_count": 0, "rotation_count": 0, "scale_count": 0, "position_keys": 0}
	for track_index: int in animation.get_track_count():
		var bone := _track_bone(animation.track_get_path(track_index))
		var target := {}
		if bone == "root":
			target = root
		elif bone == "pelvis":
			target = pelvis
		else:
			continue
		target["track_count"] = int(target["track_count"]) + 1
		var type := animation.track_get_type(track_index)
		if type == Animation.TYPE_POSITION_3D:
			target["position_count"] = int(target["position_count"]) + 1
			if bone == "pelvis":
				target["position_keys"] = int(target["position_keys"]) + animation.track_get_key_count(track_index)
		elif type == Animation.TYPE_ROTATION_3D:
			target["rotation_count"] = int(target["rotation_count"]) + 1
		elif type == Animation.TYPE_SCALE_3D:
			target["scale_count"] = int(target["scale_count"]) + 1
	return {"root": root, "pelvis": pelvis}


func _track_bone(path: NodePath) -> String:
	if path.get_subname_count() > 0:
		return String(path.get_subname(path.get_subname_count() - 1))
	if path.get_name_count() > 0:
		return String(path.get_name(path.get_name_count() - 1))
	return ""


func _translation_metrics(points: Array[Vector3], rest_origin: Vector3) -> Dictionary:
	if points.is_empty():
		return {
			"range_m": 0.0, "net_m": 0.0, "horizontal_net_m": 0.0,
			"vertical_range_m": 0.0, "start_end_distance_m": 0.0,
			"start_end_horizontal_m": 0.0, "start_end_vertical_m": 0.0,
			"min_y_m": rest_origin.y, "max_y_m": rest_origin.y,
		}
	var first := points[0]
	var last := points[points.size() - 1]
	var minimum_y := INF
	var maximum_y := -INF
	var range := 0.0
	for point: Vector3 in points:
		minimum_y = minf(minimum_y, point.y)
		maximum_y = maxf(maximum_y, point.y)
		range = maxf(range, first.distance_to(point))
	var net := last - first
	var horizontal_net := Vector2(net.x, net.z).length()
	var start_end_horizontal := Vector2(net.x, net.z).length()
	return {
		"range_m": range,
		"net_m": net.length(),
		"horizontal_net_m": horizontal_net,
		"vertical_range_m": maximum_y - minimum_y,
		"start_end_distance_m": first.distance_to(last),
		"start_end_horizontal_m": start_end_horizontal,
		"start_end_vertical_m": absf(last.y - first.y),
		"min_y_m": minimum_y,
		"max_y_m": maximum_y,
	}


func _rotation_range_deg(rotations: Array[Quaternion]) -> float:
	if rotations.is_empty():
		return 0.0
	var first := rotations[0]
	var maximum := 0.0
	for rotation: Quaternion in rotations:
		var dot := clampf(absf(first.dot(rotation)), 0.0, 1.0)
		maximum = maxf(maximum, rad_to_deg(2.0 * acos(dot)))
	return maximum


func _summarize(clips: Array) -> Dictionary:
	var root_motion: Array[String] = []
	var pelvis_translation: Array[String] = []
	var pelvis_bob: Array[String] = []
	var horizontal_displacement: Array[String] = []
	var horizontal_start_end: Array[String] = []
	var looped_count := 0
	var root_track_count := 0
	var max_bob := 0.0
	var max_bob_clip := ""
	var max_looped_bob := 0.0
	var max_looped_bob_clip := ""
	var max_horizontal := 0.0
	var max_horizontal_clip := ""
	var max_start_end_horizontal := 0.0
	var max_start_end_horizontal_clip := ""
	var max_start_end_vertical := 0.0
	var max_start_end_vertical_clip := ""
	var max_range := 0.0
	var max_range_clip := ""
	for clip: Dictionary in clips:
		var classification: Dictionary = clip["classification"]
		var name := String(clip["clip"])
		if bool(clip["looped"]):
			looped_count += 1
		if int(clip["tracks"]["root"]["track_count"]) > 0:
			root_track_count += 1
		if bool(classification["root_motion_present"]):
			root_motion.append(name)
		if bool(classification["pelvis_translation_present"]):
			pelvis_translation.append(name)
		if bool(classification["pelvis_periodic_bob"]):
			pelvis_bob.append(name)
		if bool(classification["horizontal_loop_displacement"]):
			horizontal_displacement.append(name)
		if bool(classification["horizontal_start_end_displacement"]):
			horizontal_start_end.append(name)
		var bob := float(clip["pelvis"]["bob_amplitude_m"])
		if bob > max_bob:
			max_bob = bob
			max_bob_clip = name
		if bool(clip["looped"]) and bob > max_looped_bob:
			max_looped_bob = bob
			max_looped_bob_clip = name
		var horizontal := float(clip["pelvis"]["horizontal_net_m"])
		if horizontal > max_horizontal:
			max_horizontal = horizontal
			max_horizontal_clip = name
		var start_end_horizontal := float(clip["pelvis"]["start_end_horizontal_m"])
		if start_end_horizontal > max_start_end_horizontal:
			max_start_end_horizontal = start_end_horizontal
			max_start_end_horizontal_clip = name
		var start_end_vertical := float(clip["pelvis"]["start_end_vertical_m"])
		if start_end_vertical > max_start_end_vertical:
			max_start_end_vertical = start_end_vertical
			max_start_end_vertical_clip = name
		var range_all := float(clip["pelvis"]["range_m"])
		if range_all > max_range:
			max_range = range_all
			max_range_clip = name
	return {
		"clip_count": clips.size(),
		"looped_clip_count": looped_count,
		"non_looped_clip_count": clips.size() - looped_count,
		"root_bone_track_clip_count": root_track_count,
		"root_tracked_motion_clips": root_motion,
		"pelvis_translation_clips": pelvis_translation,
		"pelvis_periodic_bob_clips": pelvis_bob,
		"clips_with_horizontal_loop_displacement": horizontal_displacement,
		"clips_with_horizontal_start_end_displacement": horizontal_start_end,
		"max_pelvis_bob_amplitude_m": max_bob,
		"max_pelvis_bob_clip": max_bob_clip,
		"max_looped_pelvis_bob_amplitude_m": max_looped_bob,
		"max_looped_pelvis_bob_clip": max_looped_bob_clip,
		"max_pelvis_horizontal_net_m": max_horizontal,
		"max_pelvis_horizontal_net_clip": max_horizontal_clip,
		"max_pelvis_start_end_horizontal_m": max_start_end_horizontal,
		"max_pelvis_start_end_horizontal_clip": max_start_end_horizontal_clip,
		"max_pelvis_start_end_vertical_m": max_start_end_vertical,
		"max_pelvis_start_end_vertical_clip": max_start_end_vertical_clip,
		"max_pelvis_range_all_m": max_range,
		"max_pelvis_range_all_clip": max_range_clip,
		"reporting_floor_m": REPORTING_FLOOR_M,
		"root_translation_floor_m": ROOT_TRANSLATION_FLOOR_M,
		"speed_inferred": false,
		"world_travel_inferred": false,
		"gameplay_changes": false,
	}


func _loop_mode_name(mode: int) -> String:
	match mode:
		Animation.LOOP_NONE:
			return "none"
		Animation.LOOP_LINEAR:
			return "linear"
		Animation.LOOP_PINGPONG:
			return "pingpong"
		_:
			return "unknown"


func _vec(value: Vector3) -> Array:
	return [value.x, value.y, value.z]


func _emit(report: Dictionary) -> bool:
	var text := JSON.stringify(report, "\t")
	var out_path: String = _options["out"]
	if out_path.is_empty():
		print("ROOT_MOTION_JSON_BEGIN")
		print(text)
		print("ROOT_MOTION_JSON_END")
	else:
		var directory := out_path.get_base_dir()
		if not directory.is_empty():
			DirAccess.make_dir_recursive_absolute(directory)
		var file := FileAccess.open(out_path, FileAccess.WRITE)
		if file == null:
			printerr("ROOT MOTION ERROR: cannot write output: ", out_path)
			return false
		file.store_string(text)
		file.close()
	print("ROOT_MOTION_OK clips=%d root_motion_clips=%d pelvis_bob_clips=%d hash=%s" % [
		report["summary"]["clip_count"], report["summary"]["root_tracked_motion_clips"].size(),
		report["summary"]["pelvis_periodic_bob_clips"].size(), report["evidence_sha256"]])
	return true


func _sha256(value: Variant) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(JSON.stringify(value).to_utf8_buffer())
	return context.finish().hex_encode()
