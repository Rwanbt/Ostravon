extends SceneTree
## Reproducible Forward+ baseline capture for the Animation Lab.
##
## Requires a real renderer, an isolated user data directory and
## OSTRAVON_HUMAN_CAPTURE_DIR pointing at an absolute writable directory.
## Every clip is sampled at fixed phases and fixed camera views, and each
## rendered image is fingerprinted so two runs can be compared byte for byte.
## Robotic frame pacing does not affect the result: nothing time-based drives
## the poses (playback is paused), and the capture waits a fixed frame count.
##
## Example:
##   godot --rendering-method forward_plus --script res://tools/human/animation/capture_animation_lab.gd

const LAB: PackedScene = preload("res://labs/animation_lab/animation_lab.tscn")
const SCENE_PATH := "res://labs/animation_lab/animation_lab.tscn"
const OUTPUT_VARIABLE := "OSTRAVON_HUMAN_CAPTURE_DIR"
const GRID_ARGUMENT := "--reference-grid"
const WINDOW_SIZE := Vector2i(1280, 720)
const SETTLE_FRAMES := 8
const READY_TIMEOUT_FRAMES := 600
## Loop endpoints are identical, so mid-phases expose a distinct pose.
const PHASES: Array[float] = [0.25, 0.75]
const SIDE_VIEW_PHASE := 0.5

var _lab: Node
var _output := ""
var _shots: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Animation Lab capture requires a real renderer")
		quit(1)
		return
	var rendering_method := RenderingServer.get_current_rendering_method()
	if rendering_method != "forward_plus":
		push_error("Animation Lab capture requires Forward+; got " + rendering_method)
		quit(1)
		return
	_output = OS.get_environment(OUTPUT_VARIABLE)
	if not _output.is_absolute_path():
		push_error(OUTPUT_VARIABLE + " must be an absolute capture directory")
		quit(1)
		return
	var directory_error := DirAccess.make_dir_recursive_absolute(_output)
	if directory_error != OK:
		push_error("Cannot create capture directory: " + error_string(directory_error))
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = WINDOW_SIZE
	_lab = LAB.instantiate()
	root.add_child(_lab)
	await process_frame
	if not await _wait_until_ready():
		quit(1)
		return
	_lab.call("set_reference_grid", OS.get_cmdline_user_args().has(GRID_ARGUMENT))
	if root.size != WINDOW_SIZE:
		push_error("Window is %s, expected %s" % [root.size, WINDOW_SIZE])
		quit(1)
		return
	var failed := 0
	failed += await _capture_rest()
	for index: int in range(1, _clip_menu().item_count):
		failed += await _capture_clip(index)
	var manifest_error := _write_manifest(rendering_method)
	if manifest_error != OK:
		push_error("Cannot write capture manifest: " + error_string(manifest_error))
		failed += 1
	print("ANIMATION CAPTURE: %d shots, %d failures, %s, %s" % [
		_shots.size(), failed, rendering_method, RenderingServer.get_video_adapter_name()])
	quit(0 if failed == 0 else 1)


func _wait_until_ready() -> bool:
	for frame: int in range(READY_TIMEOUT_FRAMES):
		await process_frame
		if bool(_lab.get("ready_to_sample")):
			return true
	var status := _lab.get("status") as Label
	push_error("Animation Lab did not become ready: " + (status.text if status != null else "no status"))
	return false


func _capture_rest() -> int:
	_lab.call("select_clip", 0)
	var failed := 0
	await _set_view("Front")
	if not await _capture("rest@0.00-front", "rest", 0.0, 0.0, 0.0, "Front"):
		failed += 1
	await _set_view("Left")
	if not await _capture("rest@0.00-left", "rest", 0.0, 0.0, 0.0, "Left"):
		failed += 1
	return failed


func _capture_clip(index: int) -> int:
	var clip := _clip_menu().get_item_text(index)
	_lab.call("select_clip", index)
	var retarget: Variant = _lab.get("retarget")
	if StringName(retarget.call("selected_clip")) != StringName(clip):
		push_error("Cannot select animation clip " + clip)
		return 1
	var failed := 0
	await _set_view("Front")
	for phase: float in PHASES:
		_lab.call("scrub", phase)
		var time_seconds := float(retarget.call("time_seconds"))
		var duration_seconds := float(retarget.call("duration_seconds"))
		if not await _capture("%s@%.2f-front" % [_safe_stem(clip), phase], clip, phase,
				time_seconds, duration_seconds, "Front"):
			failed += 1
	await _set_view("Left")
	_lab.call("scrub", SIDE_VIEW_PHASE)
	if not await _capture("%s@%.2f-left" % [_safe_stem(clip), SIDE_VIEW_PHASE], clip,
			SIDE_VIEW_PHASE, float(retarget.call("time_seconds")),
			float(retarget.call("duration_seconds")), "Left"):
		failed += 1
	return failed


func _capture(file_stem: String, clip: String, phase: float, time_seconds: float,
		duration_seconds: float, view_name: String) -> bool:
	for frame: int in range(SETTLE_FRAMES):
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image == null or image.is_empty():
		push_error("No rendered image for " + file_stem)
		return false
	var path := _output.path_join(file_stem + ".png")
	var result := image.save_png(path)
	if result != OK:
		push_error("Cannot save " + path + ": " + error_string(result))
		return false
	var digest := FileAccess.get_sha256(path)
	if digest.is_empty():
		push_error("Cannot fingerprint " + path)
		return false
	print("CAPTURE ", file_stem, ".png ", image.get_size(), " sha256=", digest)
	_shots.append({
		"file": file_stem + ".png",
		"clip": clip,
		"phase": phase,
		"time_seconds": snappedf(time_seconds, 0.000001),
		"duration_seconds": snappedf(duration_seconds, 0.000001),
		"view": view_name,
		"size": [image.get_width(), image.get_height()],
		"sha256": digest,
	})
	return true


func _set_view(view_name: String) -> void:
	var preview: Variant = _lab.get("preview")
	preview.call("view", view_name)


func _clip_menu() -> OptionButton:
	return _lab.get("clip_menu") as OptionButton


func _safe_stem(clip: String) -> String:
	var stem := clip.strip_edges()
	for character: String in ["<", ">", ":", "\"", "/", "\\", "|", "?", "*", " "]:
		stem = stem.replace(character, "_")
	return stem


func _write_manifest(rendering_method: String) -> Error:
	var manifest := {
		"tool": "res://tools/human/animation/capture_animation_lab.gd",
		"scene": SCENE_PATH,
		"godot": String(Engine.get_version_info().get("string", "")),
		"rendering_method": rendering_method,
		"video_adapter": RenderingServer.get_video_adapter_name(),
		"display_server": DisplayServer.get_name(),
		"window_size": [WINDOW_SIZE.x, WINDOW_SIZE.y],
		"capture_settle_frames": SETTLE_FRAMES,
		"reference_grid": bool(_lab.call("reference_grid_visible")),
		"shots": _shots,
	}
	var file := FileAccess.open(_output.path_join("capture-manifest.json"), FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(manifest, "\t") + "\n")
	return OK
