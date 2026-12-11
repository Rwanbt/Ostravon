extends SceneTree
## Reproducible opt-in Walk seam capture (standalone, external output).
##
## Captures the Animation Lab's opt-in continuous Walk IK preview across the
## loop seam for the exact measured identities `neutral` and `tall_extreme`,
## with raw frames at the same recorded phases. The lab itself is only driven
## through its existing APIs; no runtime or shared file is modified.
##
## Usage:
##   godot --rendering-method forward_plus --path prototypes/fps-sandbox \
##     --script res://tools/human/animation/capture_walk_seam.gd \
##     -- --out=<absolute directory outside the project> \
##     [--drive=manual|lab-process]
##
## `manual` (default) disables the lab's _process and advances playback with
## explicit 1/60 s calls, so every frame is deterministic.
## `lab-process` keeps the lab's actual _process enabled and requires the engine
## fixed step, e.g. `--fixed-fps 60`; the tool verifies each observed frame
## delta against 1/60 s and fails if it is not fixed.
##
## Output: 32 PNGs (`<identity>-<step>-<raw|ik>.png`) and
## `walk-seam-manifest.json` (phases, times, corrections, foot bones, hashes,
## continuity summaries). Nothing is written inside the repository.

const LAB: PackedScene = preload("res://labs/animation_lab/animation_lab.tscn")
const WINDOW_SIZE := Vector2i(1280, 720)
const CAMERA_VIEW := "Left"
const CAMERA_TARGET := Vector3(0, 0.3, 0)
const CAMERA_DISTANCE := 1.8
const FOV_DEGREES := 43.0
const START_PHASE := 0.95
const STEP_SECONDS := 1.0 / 60.0
const STEP_COUNT := 8
const SETTLE_FRAMES := 8
const READY_TIMEOUT_FRAMES := 600
const FIXED_STEP_TOLERANCE_S := 0.0001
const DRIVE_MANUAL := "manual"
const DRIVE_LAB_PROCESS := "lab-process"
const IDENTITIES := [
	{"key": "neutral", "morphs": {}},
	{"key": "tall_extreme", "morphs": {"height": 1.0}},
]
const USAGE := "capture_walk_seam.gd -- --out=<absolute external directory> [--drive=manual|lab-process]"

var _output := ""
var _drive := DRIVE_MANUAL
var _lab: Node
var _retarget: Variant
var _appearance: Variant
var _skeleton: Skeleton3D
var _duration := 0.0
var _display_scale := 1.0
var _viewport_size := Vector2i.ZERO
var _shots: Array[Dictionary] = []
var _summaries: Array[Dictionary] = []
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _parse_arguments():
		return
	if not _validate_environment():
		return
	if not await _prepare_lab():
		return
	var method := RenderingServer.get_current_rendering_method()
	var walk_index := _find_clip("Walk")
	if walk_index <= 0:
		_fail("Animation Lab does not expose the Walk clip")
		return
	for identity: Dictionary in IDENTITIES:
		await _capture_identity(identity, walk_index)
	_write_manifest(method)
	var manifest_path := _output.path_join("walk-seam-manifest.json")
	print("WALK SEAM CAPTURE: %d shots, %d failures, drive=%s, %s, %s" % [
		_shots.size(), _failures, _drive, method,
		RenderingServer.get_video_adapter_name()])
	print("WALK SEAM MANIFEST: ", manifest_path)
	if _drive == DRIVE_LAB_PROCESS and _failures == 0:
		print("WALK SEAM FIXED STEP: verified at %.6f s per frame" % STEP_SECONDS)
	quit(0 if _failures == 0 else 1)


func _validate_environment() -> bool:
	if DisplayServer.get_name() == "headless":
		_fail("Walk seam capture requires a real renderer")
		return false
	var method := RenderingServer.get_current_rendering_method()
	if method != "forward_plus":
		_fail("Walk seam capture requires Forward+; got " + method)
		return false
	if DirAccess.make_dir_recursive_absolute(_output) != OK:
		_fail("Cannot create output directory")
		return false
	root.mode = Window.MODE_WINDOWED
	root.size = WINDOW_SIZE
	return true


func _prepare_lab() -> bool:
	_lab = LAB.instantiate()
	root.add_child(_lab)
	await process_frame
	if not await _wait_until_ready():
		return false
	_lab.set_process(_drive != DRIVE_MANUAL)
	if root.size != WINDOW_SIZE:
		_fail("Window is %s, expected %s" % [root.size, WINDOW_SIZE])
		return false
	_retarget = _lab.get("retarget")
	_appearance = _lab.get("appearance")
	_skeleton = _appearance.get("adaptive_rig").get("skeleton")
	_lab.call("set_reference_grid", true)
	_lab.call("set_blend_preview_enabled", false)
	_lab.call("set_idle_grounding", false)
	_lab.call("set_walk_vertical_controls_visible", true)
	var preview: Variant = _lab.get("preview")
	preview.call("frame", CAMERA_TARGET, CAMERA_DISTANCE, true)
	preview.call("view", CAMERA_VIEW)
	for frame: int in range(12):
		await process_frame
	_viewport_size = preview.get("viewport").size
	_display_scale = float(root.size.x) / float(root.content_scale_size.x)
	return true


func _parse_arguments() -> bool:
	var arguments := OS.get_cmdline_user_args()
	for argument: String in arguments:
		if argument == "--help":
			print(USAGE)
			quit(0)
			return false
		if argument.begins_with("--out="):
			_output = argument.trim_prefix("--out=")
		elif argument == "--drive=" + DRIVE_MANUAL:
			_drive = DRIVE_MANUAL
		elif argument == "--drive=" + DRIVE_LAB_PROCESS:
			_drive = DRIVE_LAB_PROCESS
		else:
			push_error("Unknown argument: " + argument)
			print(USAGE)
			quit(1)
			return false
	if _output.is_empty():
		push_error("Missing --out=<absolute external directory>")
		print(USAGE)
		quit(1)
		return false
	if not _output.is_absolute_path():
		push_error("--out must be an absolute path")
		quit(1)
		return false
	var project_root := ProjectSettings.globalize_path("res://").simplify_path() \
		.replace("\\", "/").to_lower()
	var output_path := _output.simplify_path().replace("\\", "/").to_lower()
	if output_path == project_root or output_path.begins_with(project_root + "/"):
		push_error("--out must be outside the project directory")
		quit(1)
		return false
	return true


func _capture_identity(identity: Dictionary, walk_index: int) -> void:
	_apply_identity(identity["morphs"])
	_lab.call("select_clip", walk_index)
	_lab.call("scrub", START_PHASE)
	_duration = float(_retarget.call("duration_seconds"))
	var identity_ref: Variant = _lab.get("identity")
	var current_morphs: Dictionary = identity_ref.get("morphs")
	var key := String(_lab.get("walk_vertical").call("calibration_key", current_morphs))
	if key != String(identity["key"]):
		push_error("Identity mismatch: expected %s, got %s" % [identity["key"], key])
		_failures += 1
		return
	_lab.call("set_walk_vertical_preview", true)
	if not bool(_lab.call("walk_vertical_applied")):
		push_error("Walk preview did not enable for " + identity["key"])
		_failures += 1
		return
	var play: CheckButton = _lab.get("play_toggle")
	var phase_slider: HSlider = _lab.get("phase")
	var ik_frames: Array[Dictionary] = []
	if _drive == DRIVE_MANUAL:
		await _capture_manual(identity["key"], play, phase_slider, ik_frames)
	else:
		await _capture_lab_process(identity["key"], play, phase_slider, ik_frames)
	play.button_pressed = false
	_lab.call("set_walk_vertical_preview", false)
	var raw_frames: Array[Dictionary] = []
	for frame: Dictionary in ik_frames:
		_lab.call("select_clip", walk_index)
		_lab.call("scrub", float(frame["phase"]))
		raw_frames.append(await _capture_with_settle("raw", identity["key"],
			int(frame["step"]), float(frame["phase"])))
	_summaries.append(_summarize(identity["key"], key, ik_frames, raw_frames))


func _capture_manual(identity_key: String, play: CheckButton, phase_slider: HSlider,
		ik_frames: Array[Dictionary]) -> void:
	play.button_pressed = true
	for step: int in range(STEP_COUNT):
		if step > 0:
			if not _advance_playback_manually(phase_slider):
				return
		var frame := await _capture_with_settle("ik", identity_key, step,
			_current_phase())
		ik_frames.append(frame)


func _capture_lab_process(identity_key: String, play: CheckButton, phase_slider: HSlider,
		ik_frames: Array[Dictionary]) -> void:
	for frame: int in range(SETTLE_FRAMES):
		await process_frame
	await RenderingServer.frame_post_draw
	ik_frames.append(_capture_now("ik", identity_key, 0, _current_phase(), 0.0))
	play.button_pressed = true
	for step: int in range(1, STEP_COUNT):
		var previous_phase := _current_phase()
		await process_frame
		await RenderingServer.frame_post_draw
		var phase := _current_phase()
		var delta := phase - previous_phase
		if delta < 0.0:
			delta += 1.0
		var delta_seconds := delta * _duration
		var frame := _capture_now("ik", identity_key, step, phase, delta_seconds)
		ik_frames.append(frame)
		if absf(delta_seconds - STEP_SECONDS) > FIXED_STEP_TOLERANCE_S:
			push_error("Frame %d is not fixed-stepped: %.6f s (run with --fixed-fps 60)" % [
				step, delta_seconds])
			_failures += 1
		if not bool(_lab.call("walk_vertical_applied")):
			push_error("Walk preview dropped during playback at step %d" % step)
			_failures += 1
	phase_slider.set_value_no_signal(_current_phase())


func _advance_playback_manually(phase_slider: HSlider) -> bool:
	if not bool(_retarget.call("advance", STEP_SECONDS)):
		push_error("retarget.advance failed")
		_failures += 1
		return false
	var phase := _current_phase()
	phase_slider.set_value_no_signal(phase)
	if not bool(_lab.call("_apply_walk_vertical_at_current_time")):
		push_error("Playback correction failed")
		_failures += 1
		return false
	_appearance.call("publish_pose", STEP_SECONDS)
	return true


func _capture_with_settle(kind: String, identity_key: String, step: int,
		phase: float) -> Dictionary:
	for frame: int in range(SETTLE_FRAMES):
		await process_frame
	await RenderingServer.frame_post_draw
	return _capture_now(kind, identity_key, step, phase, STEP_SECONDS if step > 0 else 0.0)


func _capture_now(kind: String, identity_key: String, step: int, phase: float,
		frame_delta_s: float) -> Dictionary:
	var image: Image = root.get_texture().get_image()
	if image == null or image.is_empty():
		push_error("No rendered image at step %d" % step)
		_failures += 1
		return {}
	var stem := "%s-%02d-%s" % [identity_key, step, kind]
	var path := _output.path_join(stem + ".png")
	if image.save_png(path) != OK:
		push_error("Cannot save " + path)
		_failures += 1
		return {}
	var result: Dictionary = {}
	if kind == "ik":
		result = _lab.call("walk_vertical_result")
	var play: CheckButton = _lab.get("play_toggle")
	var shot := {
		"file": stem + ".png",
		"identity": identity_key,
		"step": step,
		"kind": kind,
		"phase": snappedf(phase, 0.000000001),
		"time_s": snappedf(phase * _duration, 0.000000001),
		"duration_s": snappedf(_duration, 0.000000001),
		"frame_delta_s": snappedf(frame_delta_s, 0.000000001),
		"drive": _drive,
		"ik_result": result if kind == "ik" else {},
		"ik_key": String(_lab.call("walk_vertical_key")) if kind == "ik" else "",
		"status": String(_lab.call("walk_vertical_status_text")),
		"playback": play.button_pressed,
		"foot_l": _bone_origin("foot_l"),
		"foot_r": _bone_origin("foot_r"),
		"pelvis": _bone_origin("pelvis"),
		"display_scale": snappedf(_display_scale, 0.000001),
		"render_viewport_size": [_viewport_size.x, _viewport_size.y],
		"pixels_per_metre": snappedf(float(_viewport_size.y) * _display_scale
			/ (2.0 * CAMERA_DISTANCE * tan(deg_to_rad(FOV_DEGREES * 0.5))), 0.001),
		"size": [image.get_width(), image.get_height()],
		"sha256": FileAccess.get_sha256(path),
	}
	_shots.append(shot)
	print("WALK SEAM ", stem, " phase=%.6f" % phase, " kind=", kind,
		" delta=%.6f" % frame_delta_s)
	return shot


func _summarize(identity_key: String, key: String, ik_frames: Array[Dictionary],
		raw_frames: Array[Dictionary]) -> Dictionary:
	var scan := _scan_continuity(ik_frames)
	if _drive == DRIVE_LAB_PROCESS and not scan["fixed_step_verified"]:
		_failures += 1
	print("WALK SEAM SUMMARY ", identity_key, " key=", key, " seam_step=", scan["seam_step"],
		" fixed_step=", scan["fixed_step_verified"],
		" max_delta_error=%.8f" % scan["max_delta_error"],
		" seam_corr=", scan["seam_correction"], " max_corr=", scan["max_correction"],
		" clamped=", scan["clamped"], " failed=", scan["failed"])
	return {
		"identity": identity_key,
		"calibration_key": key,
		"seam_step": scan["seam_step"],
		"seam_correction_delta_m": scan["seam_correction"],
		"max_non_seam_correction_step_m": scan["max_correction"],
		"seam_foot_origin_delta_m": snappedf(scan["seam_foot_step"], 0.000001),
		"max_non_seam_foot_origin_delta_m": snappedf(scan["max_foot_step"], 0.000001),
		"fixed_step_verified": scan["fixed_step_verified"],
		"max_frame_delta_error_s": snappedf(scan["max_delta_error"], 0.000001),
		"clamped_samples_total": scan["clamped"],
		"failed_samples_total": scan["failed"],
		"raw_phase_matches": _phases_match(ik_frames, raw_frames),
	}


func _scan_continuity(ik_frames: Array[Dictionary]) -> Dictionary:
	var max_correction_step := {"left": 0.0, "right": 0.0}
	var seam_correction := {"left": 0.0, "right": 0.0}
	var max_foot_step := 0.0
	var seam_foot_step := 0.0
	var seam_step := -1
	var fixed_step_verified := true
	var max_delta_error := 0.0
	var previous: Dictionary = {}
	for frame: Dictionary in ik_frames:
		if frame.is_empty():
			continue
		if not previous.is_empty():
			var wrapped := float(frame["phase"]) < float(previous["phase"])
			if wrapped and seam_step < 0:
				seam_step = int(frame["step"])
			var current_result: Dictionary = frame["ik_result"]
			var previous_result: Dictionary = previous["ik_result"]
			for side: String in ["left", "right"]:
				var delta := absf(float(current_result.get(side + "_m", 0.0))
					- float(previous_result.get(side + "_m", 0.0)))
				if wrapped:
					seam_correction[side] = maxf(seam_correction[side], delta)
				else:
					max_correction_step[side] = maxf(max_correction_step[side], delta)
			var foot_delta := _array_distance(frame["foot_l"], previous["foot_l"])
			if wrapped:
				seam_foot_step = maxf(seam_foot_step, foot_delta)
			else:
				max_foot_step = maxf(max_foot_step, foot_delta)
			if int(frame["step"]) > 0:
				var delta_error := absf(float(frame["frame_delta_s"]) - STEP_SECONDS)
				max_delta_error = maxf(max_delta_error, delta_error)
				fixed_step_verified = fixed_step_verified and delta_error <= FIXED_STEP_TOLERANCE_S
		previous = frame
	var totals := _count_samples(ik_frames)
	return {
		"seam_step": seam_step,
		"seam_correction": seam_correction,
		"max_correction": max_correction_step,
		"seam_foot_step": seam_foot_step,
		"max_foot_step": max_foot_step,
		"fixed_step_verified": fixed_step_verified,
		"max_delta_error": max_delta_error,
		"clamped": totals["clamped"],
		"failed": totals["failed"],
	}


func _count_samples(ik_frames: Array[Dictionary]) -> Dictionary:
	var clamped := 0
	var failed := 0
	for frame: Dictionary in ik_frames:
		if frame.is_empty():
			continue
		var result: Dictionary = frame["ik_result"]
		clamped += int(result.get("clamped_samples", 0))
		failed += int(result.get("failed_samples", 0))
	return {"clamped": clamped, "failed": failed}


func _phases_match(ik_frames: Array[Dictionary], raw_frames: Array[Dictionary]) -> bool:
	if ik_frames.size() != raw_frames.size():
		return false
	for index: int in ik_frames.size():
		if absf(float(ik_frames[index]["phase"]) - float(raw_frames[index]["phase"])) > 0.000000001:
			return false
	return true


func _apply_identity(morphs: Dictionary) -> void:
	_lab.call("_reset_morphs")
	var sliders: Dictionary = _lab.get("morph_controls")
	for parameter: String in morphs:
		(sliders[parameter] as HSlider).value = float(morphs[parameter])


func _current_phase() -> float:
	var time_now := float(_retarget.call("time_seconds"))
	return clampf(time_now / maxf(_duration, 0.001), 0.0, 1.0)


func _bone_origin(bone: String) -> Array:
	var index := _skeleton.find_bone(bone)
	if index < 0:
		return []
	var origin := _skeleton.get_bone_global_pose(index).origin
	return [snappedf(origin.x, 0.000001), snappedf(origin.y, 0.000001),
		snappedf(origin.z, 0.000001)]


func _array_distance(a: Array, b: Array) -> float:
	if a.size() != 3 or b.size() != 3:
		return 0.0
	return Vector3(a[0], a[1], a[2]).distance_to(Vector3(b[0], b[1], b[2]))


func _wait_until_ready() -> bool:
	for frame: int in range(READY_TIMEOUT_FRAMES):
		await process_frame
		if bool(_lab.get("ready_to_sample")):
			return true
	_fail("Animation Lab did not become ready")
	return false


func _find_clip(clip: String) -> int:
	var menu: OptionButton = _lab.get("clip_menu") as OptionButton
	for index: int in range(menu.item_count):
		if menu.get_item_text(index) == clip:
			return index
	return -1


func _write_manifest(method: String) -> void:
	var manifest := {
		"tool": "res://tools/human/animation/capture_walk_seam.gd",
		"scene": "res://labs/animation_lab/animation_lab.tscn",
		"godot": String(Engine.get_version_info().get("string", "")),
		"rendering_method": method,
		"video_adapter": RenderingServer.get_video_adapter_name(),
		"window_size": [WINDOW_SIZE.x, WINDOW_SIZE.y],
		"render_viewport_size": [_viewport_size.x, _viewport_size.y],
		"display_scale": snappedf(_display_scale, 0.000001),
		"drive": _drive,
		"lab_process_disabled": _drive == DRIVE_MANUAL,
		"fixed_step_seconds": STEP_SECONDS,
		"fixed_step_tolerance_s": FIXED_STEP_TOLERANCE_S,
		"camera": {
			"view": CAMERA_VIEW,
			"target": [CAMERA_TARGET.x, CAMERA_TARGET.y, CAMERA_TARGET.z],
			"distance": CAMERA_DISTANCE,
			"fov_degrees": FOV_DEGREES,
			"pixels_per_metre": snappedf(float(_viewport_size.y) * _display_scale
				/ (2.0 * CAMERA_DISTANCE * tan(deg_to_rad(FOV_DEGREES * 0.5))), 0.001),
		},
		"reference_grid_visible": true,
		"walk_duration_s": snappedf(_duration, 0.000001),
		"start_phase": START_PHASE,
		"step_count": STEP_COUNT,
		"identities": IDENTITIES,
		"playback_path": "retarget.advance + lab _apply_walk_vertical_at_current_time + appearance.publish_pose (manual) or the lab's own _process at a fixed engine step (lab-process)",
		"limitations": "opt-in lab preview only; neutral and tall_extreme exact morphologies; one lower-body Left camera and one 1/60 s step; no ground collision, XZ correction, root motion or gameplay; raw frames are scrubbed at the recorded phases; vertical ankle IK only, so the corrected foot (including swing) can lift; no contact or acceptance claim.",
		"continuity_summaries": _summaries,
		"shots": _shots,
	}
	var file := FileAccess.open(_output.path_join("walk-seam-manifest.json"), FileAccess.WRITE)
	if file == null:
		_fail("Cannot write manifest")
		return
	file.store_string(JSON.stringify(manifest, "\t") + "\n")


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
