extends SceneTree
## Reproducible Forward+ capture of the Animation Lab wrist preview in the two
## exposed orientation modes (raw / global-preserved / sampled forearm-relative).
## Drives the actual lab UI (`wrist_mode_menu.item_selected`) and existing public
## lab APIs; no lab, shared or gameplay file is modified.
##
## Usage:
##   godot --rendering-method forward_plus --path prototypes/fps-sandbox \
##     --script res://tools/human/animation/capture_wrist_modes.gd \
##     -- --out=<absolute directory outside the project>
##
## Output: wrist-mode-raw.png, wrist-mode-global.png,
## wrist-mode-forearm_relative.png and wrist-modes-manifest.json.

const LAB: PackedScene = preload("res://labs/animation_lab/animation_lab.tscn")
const OUTPUT_VARIABLE := "OSTRAVON_WRIST_MODES_DIR"
const CLIP := "Idle"
const CLIP_PHASE := 0.5
const WINDOW_SIZE := Vector2i(1280, 720)
const CAMERA_TARGET := Vector3(0, 1.18, 0)
const CAMERA_DISTANCE := 1.35
const CAMERA_YAW_DEGREES := -35.0
const FOV_DEGREES := 43.0
const SETTLE_FRAMES := 10
const READY_TIMEOUT_FRAMES := 600
const EPSILON := 0.0001
const MODE_GLOBAL := 0
const MODE_FOREARM_RELATIVE := 1
const MODE_TEXTS := ["Global wrist orientation", "Sampled forearm-relative"]
const CHAINS := {
	"left": {"root": &"upperarm_l", "middle": &"lowerarm_l", "end": &"hand_l"},
	"right": {"root": &"upperarm_r", "middle": &"lowerarm_r", "end": &"hand_r"},
}

var _output := ""
var _lab: Node
var _retarget: Variant
var _appearance: Variant
var _skeleton: Skeleton3D
var _wrist: Variant
var _menu: OptionButton
var _display_scale := 1.0
var _viewport_size := Vector2i.ZERO
var _shots := {}
var _verification := {}
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _parse_arguments():
		return
	if DisplayServer.get_name() == "headless":
		_fail("Wrist mode capture requires a real renderer")
		return
	var method := RenderingServer.get_current_rendering_method()
	if method != "forward_plus":
		_fail("Wrist mode capture requires Forward+; got " + method)
		return
	if DirAccess.make_dir_recursive_absolute(_output) != OK:
		_fail("Cannot create output directory")
		return
	root.mode = Window.MODE_WINDOWED
	root.size = WINDOW_SIZE
	_lab = LAB.instantiate()
	root.add_child(_lab)
	await process_frame
	if not await _wait_until_ready():
		return
	_lab.set_process(false)
	_retarget = _lab.get("retarget")
	_appearance = _lab.get("appearance")
	_skeleton = _appearance.get("adaptive_rig").get("skeleton")
	_wrist = _lab.get("wrist_marker")
	_menu = _lab.get("wrist_mode_menu") as OptionButton
	if not _validate_ui():
		return
	_lab.call("set_wrist_marker_controls_visible", true)
	var preview: Variant = _lab.get("preview")
	preview.call("view", "Front")
	preview.set("yaw", deg_to_rad(CAMERA_YAW_DEGREES))
	preview.call("frame", CAMERA_TARGET, CAMERA_DISTANCE, false)
	for frame: int in range(12):
		await process_frame
	_viewport_size = preview.get("viewport").size
	_display_scale = float(root.size.x) / float(root.content_scale_size.x)
	var clip_index := _find_clip(CLIP)
	if clip_index <= 0:
		_fail("Clip not found: " + CLIP)
		return
	_lab.call("select_clip", clip_index)
	_lab.call("scrub", CLIP_PHASE)
	if not _select_wrist_mode(MODE_GLOBAL):
		return
	_shots["raw"] = await _capture("raw", -1)
	_lab.call("set_wrist_marker_preview", true)
	if not bool(_lab.call("wrist_marker_applied")):
		_fail("Wrist markers did not apply in global mode")
		return
	_shots["global"] = await _capture("global", MODE_GLOBAL)
	if not _select_wrist_mode(MODE_FOREARM_RELATIVE):
		return
	if not bool(_lab.call("wrist_marker_applied")):
		_fail("Wrist markers did not reapply after switching mode")
		return
	_shots["forearm_relative"] = await _capture("forearm_relative", MODE_FOREARM_RELATIVE)
	_verify()
	_write_manifest(method, clip_index)
	print("WRIST MODES CAPTURE: %d failures, modes=%s, markers=%s, %s" % [
		_failures, _shots.keys(), bool(_lab.call("wrist_marker_markers_visible")),
		RenderingServer.get_video_adapter_name()])
	quit(0 if _failures == 0 else 1)


func _parse_arguments() -> bool:
	for argument: String in OS.get_cmdline_user_args():
		if argument == "--help":
			print("capture_wrist_modes.gd -- --out=<absolute external directory>")
			quit(0)
			return false
		if argument.begins_with("--out="):
			_output = argument.trim_prefix("--out=")
		else:
			push_error("Unknown argument: " + argument)
			quit(1)
			return false
	if _output.is_empty():
		push_error("Missing --out=<absolute external directory>")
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


func _validate_ui() -> bool:
	if _menu == null or _menu.item_count != MODE_TEXTS.size():
		_fail("Lab wrist mode menu is missing or has the wrong item count")
		return false
	for index: int in range(MODE_TEXTS.size()):
		if _menu.get_item_text(index) != MODE_TEXTS[index]:
			_fail("Unexpected wrist mode item %d: %s" % [index, _menu.get_item_text(index)])
			return false
	return true


## Drives the actual OptionButton signal; the lab handler sets the controller
## mode and reapplies an active preview.
func _select_wrist_mode(index: int) -> bool:
	_menu.selected = index
	_menu.item_selected.emit(index)
	var controller_mode := int(_wrist.call("orientation_mode"))
	if _menu.selected != index or controller_mode != index:
		push_error("Wrist mode UI did not select index %d" % index)
		_failures += 1
		return false
	if _menu.get_item_text(index) != MODE_TEXTS[index]:
		push_error("Wrist mode label mismatch at index %d" % index)
		_failures += 1
		return false
	return true


func _capture(kind: String, mode: int) -> Dictionary:
	for frame: int in range(SETTLE_FRAMES):
		await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image == null or image.is_empty():
		push_error("No rendered image for " + kind)
		_failures += 1
		return {}
	var path := _output.path_join("wrist-mode-%s.png" % kind)
	if image.save_png(path) != OK:
		push_error("Cannot save " + path)
		_failures += 1
		return {}
	var shot := {
		"file": "wrist-mode-%s.png" % kind,
		"kind": kind,
		"mode": mode,
		"ui_mode_index": _menu.selected,
		"ui_mode_text": _menu.get_item_text(_menu.selected),
		"ui_mode_items": _menu_items(),
		"controller_orientation_mode": int(_wrist.call("orientation_mode")),
		"result": _lab.call("wrist_marker_result"),
		"applied": bool(_lab.call("wrist_marker_applied")),
		"markers_visible": bool(_lab.call("wrist_marker_markers_visible")),
		"status": String(_lab.get("wrist_marker_status").text),
		"markers": {},
		"joints": {},
		"marker_pixel_counts": _marker_pixel_counts(image),
		"size": [image.get_width(), image.get_height()],
		"sha256": FileAccess.get_sha256(path),
		"display_scale": snappedf(_display_scale, 0.000001),
		"render_viewport_size": [_viewport_size.x, _viewport_size.y],
		"pixels_per_metre": snappedf(float(_viewport_size.y) * _display_scale
			/ (2.0 * CAMERA_DISTANCE * tan(deg_to_rad(FOV_DEGREES * 0.5))), 0.001),
	}
	for side: String in ["left", "right"]:
		var chain: Dictionary = CHAINS[side]
		var root_index := _skeleton.find_bone(chain["root"])
		var middle_index := _skeleton.find_bone(chain["middle"])
		var end_index := _skeleton.find_bone(chain["end"])
		var root_pose := _skeleton.get_bone_global_pose(root_index)
		var middle_pose := _skeleton.get_bone_global_pose(middle_index)
		var end_pose := _skeleton.get_bone_global_pose(end_index)
		var hand_local_pose := _skeleton.get_bone_pose(end_index)
		shot["joints"][side] = {
			"shoulder": _vector(root_pose.origin),
			"elbow": _vector(middle_pose.origin),
			"wrist": _vector(end_pose.origin),
			"hand_global_quaternion": _quaternion(end_pose.basis),
			"hand_local_quaternion": _quaternion(hand_local_pose.basis),
			"forearm_global_quaternion": _quaternion(middle_pose.basis),
			"wrist_axis_angle_deg": snappedf(
				_wrist_axis_angle(middle_pose.basis, end_pose.basis), 0.001),
			"wrist_forearm_basis_deg": snappedf(
				_relative_angle(middle_pose.basis, end_pose.basis), 0.001),
		}
		if mode >= 0:
			var marker: Variant = _lab.call("wrist_marker_marker_position", side)
			if marker is Vector3:
				shot["markers"][side] = _vector(marker)
				shot["joints"][side]["marker_error_m"] = snappedf(
					end_pose.origin.distance_to(marker), 0.000001)
	print("WRIST MODE ", kind, " ui=", shot["ui_mode_text"], " markers=",
		shot["markers_visible"], " status=", shot["status"])
	return shot


func _verify() -> void:
	var raw: Dictionary = _shots["raw"]
	var global_mode: Dictionary = _shots["global"]
	var relative: Dictionary = _shots["forearm_relative"]
	var result := {
		"raw_ui_mode": raw["ui_mode_text"],
		"global_ui_mode": global_mode["ui_mode_text"],
		"relative_ui_mode": relative["ui_mode_text"],
		"global_controller_mode": global_mode["controller_orientation_mode"],
		"relative_controller_mode": relative["controller_orientation_mode"],
		"sides": {},
	}
	for side: String in ["left", "right"]:
		var raw_joint: Dictionary = raw["joints"][side]
		var global_joint: Dictionary = global_mode["joints"][side]
		var relative_joint: Dictionary = relative["joints"][side]
		var raw_hand_global := _quaternion_to_basis(raw_joint["hand_global_quaternion"])
		var global_hand_global := _quaternion_to_basis(global_joint["hand_global_quaternion"])
		var relative_hand_global := _quaternion_to_basis(relative_joint["hand_global_quaternion"])
		var raw_hand_local := _quaternion_to_basis(raw_joint["hand_local_quaternion"])
		var relative_hand_local := _quaternion_to_basis(relative_joint["hand_local_quaternion"])
		var raw_forearm := _quaternion_to_basis(raw_joint["forearm_global_quaternion"])
		var global_forearm := _quaternion_to_basis(global_joint["forearm_global_quaternion"])
		var relative_forearm := _quaternion_to_basis(relative_joint["forearm_global_quaternion"])
		var global_hand_change := _relative_angle(raw_hand_global, global_hand_global)
		var relative_hand_change := _relative_angle(raw_hand_global, relative_hand_global)
		var relative_local_change := _relative_angle(raw_hand_local, relative_hand_local)
		var forearm_mode_delta := _relative_angle(global_forearm, relative_forearm)
		var marker_delta := _array_distance(global_mode["markers"][side],
			relative["markers"][side])
		var wrist_delta := _array_distance(global_joint["wrist"], relative_joint["wrist"])
		var raw_wrist := Vector3(raw_joint["wrist"][0], raw_joint["wrist"][1],
			raw_joint["wrist"][2])
		var global_marker := Vector3(global_mode["markers"][side][0],
			global_mode["markers"][side][1], global_mode["markers"][side][2])
		var relative_marker := Vector3(relative["markers"][side][0],
			relative["markers"][side][1], relative["markers"][side][2])
		var global_wrist := Vector3(global_joint["wrist"][0], global_joint["wrist"][1],
			global_joint["wrist"][2])
		var relative_wrist := Vector3(relative_joint["wrist"][0], relative_joint["wrist"][1],
			relative_joint["wrist"][2])
		result["sides"][side] = {
			"global_hand_orientation_change_deg": snappedf(global_hand_change, 0.001),
			"relative_hand_orientation_change_deg": snappedf(relative_hand_change, 0.001),
			"relative_local_vs_raw_deg": snappedf(relative_local_change, 0.001),
			"forearm_global_mode_delta_deg": snappedf(forearm_mode_delta, 0.001),
			"marker_delta_m": snappedf(marker_delta, 0.000001),
			"wrist_delta_m": snappedf(wrist_delta, 0.000001),
			"raw_wrist_axis_deg": raw_joint["wrist_axis_angle_deg"],
			"global_wrist_axis_deg": global_joint["wrist_axis_angle_deg"],
			"relative_wrist_axis_deg": relative_joint["wrist_axis_angle_deg"],
		}
		if absf(global_hand_change) > EPSILON:
			push_error("Global mode changed the hand orientation on " + side)
			_failures += 1
		if absf(relative_local_change) > EPSILON:
			push_error("Forearm-relative mode did not preserve the sampled hand local on " + side)
			_failures += 1
		if marker_delta > EPSILON or wrist_delta > EPSILON:
			push_error("Wrist/marker endpoints changed between modes on " + side)
			_failures += 1
		if global_marker.distance_to(global_wrist) > EPSILON \
				or relative_marker.distance_to(relative_wrist) > EPSILON:
			push_error("Marker is not at the wrist on " + side)
			_failures += 1
		if raw_wrist.distance_to(global_wrist) <= 0.0:
			push_error("Global mode did not move the wrist on " + side)
			_failures += 1
	if global_mode["ui_mode_index"] != MODE_GLOBAL \
			or relative["ui_mode_index"] != MODE_FOREARM_RELATIVE:
		push_error("UI mode indices do not match the captured modes")
		_failures += 1
	if int(global_mode["result"].get("orientation_mode", -1)) != MODE_GLOBAL \
			or int(relative["result"].get("orientation_mode", -1)) != MODE_FOREARM_RELATIVE:
		push_error("Controller result mode does not match the UI selection")
		_failures += 1
	if not bool(global_mode["markers_visible"]) or not bool(relative["markers_visible"]):
		push_error("Markers are not visible in both corrected modes")
		_failures += 1
	for kind: String in ["global", "forearm_relative"]:
		if int(_shots[kind]["marker_pixel_counts"]["blue"]) <= 0:
			push_error("Blue marker is not visible in " + kind)
			_failures += 1
	_verification = result


func _write_manifest(method: String, clip_index: int) -> void:
	var manifest := {
		"tool": "res://tools/human/animation/capture_wrist_modes.gd",
		"scene": "res://labs/animation_lab/animation_lab.tscn",
		"godot": String(Engine.get_version_info().get("string", "")),
		"rendering_method": method,
		"video_adapter": RenderingServer.get_video_adapter_name(),
		"window_size": [WINDOW_SIZE.x, WINDOW_SIZE.y],
		"render_viewport_size": [_viewport_size.x, _viewport_size.y],
		"display_scale": snappedf(_display_scale, 0.000001),
		"camera": {
			"target": _vector(CAMERA_TARGET),
			"distance": CAMERA_DISTANCE,
			"yaw_degrees": CAMERA_YAW_DEGREES,
			"fov_degrees": FOV_DEGREES,
		},
		"clip": CLIP,
		"clip_index": clip_index,
		"phase": CLIP_PHASE,
		"ui_driver": "wrist_mode_menu.item_selected (actual lab OptionButton)",
		"modes": {
			"global": {"index": MODE_GLOBAL, "label": MODE_TEXTS[MODE_GLOBAL],
				"hand": "global orientation preserved by LimbIK"},
			"forearm_relative": {"index": MODE_FOREARM_RELATIVE,
				"label": MODE_TEXTS[MODE_FOREARM_RELATIVE],
				"hand": "sampled raw hand local basis kept; hand follows the solved forearm"},
		},
		"preview_api": {
			"target_fraction": 0.6,
			"marker_materials_no_depth_test": _marker_material_no_depth_test(),
		},
		"shots": _shots,
		"verification": _verification,
		"limitations": "one sampled clip/phase and one fixed 3/4 camera; abstract two-link wrist-target solve, not an anatomical wrist or contact claim; forearm-relative keeps the sampled raw hand local basis, not a neutral or anatomically limited wrist; endpoints are target-based; no collision or gameplay validation; no source, shared or gameplay change.",
	}
	var file := FileAccess.open(_output.path_join("wrist-modes-manifest.json"),
		FileAccess.WRITE)
	if file == null:
		_fail("Cannot write manifest")
		return
	file.store_string(JSON.stringify(manifest, "\t") + "\n")


func _menu_items() -> Array:
	var items: Array = []
	for index: int in range(_menu.item_count):
		items.append(_menu.get_item_text(index))
	return items


func _find_clip(clip: String) -> int:
	var menu: OptionButton = _lab.get("clip_menu") as OptionButton
	for index: int in range(menu.item_count):
		if menu.get_item_text(index) == clip:
			return index
	return -1


func _wait_until_ready() -> bool:
	for frame: int in range(READY_TIMEOUT_FRAMES):
		await process_frame
		if bool(_lab.get("ready_to_sample")):
			return true
	_fail("Animation Lab did not become ready")
	return false


func _marker_pixel_counts(image: Image) -> Dictionary:
	var blue := 0
	var orange := 0
	for y: int in range(18, mini(image.get_height(), 629)):
		for x: int in range(369, mini(image.get_width(), 1263)):
			var color := image.get_pixel(x, y)
			var red := color.r8
			var green := color.g8
			var blue_channel := color.b8
			if blue_channel > red + 20 and blue_channel > green + 10 \
					and blue_channel > 80:
				blue += 1
			if red > green + 80 and green > blue_channel + 50 and red > 150:
				orange += 1
	return {"blue": blue, "orange": orange}


func _marker_material_no_depth_test() -> bool:
	var markers: Dictionary = _wrist.get("_markers")
	for side: String in ["left", "right"]:
		var marker: MeshInstance3D = markers.get(side)
		if not is_instance_valid(marker):
			return false
		var material := marker.material_override as StandardMaterial3D
		if material == null or not material.no_depth_test:
			return false
	return true


func _wrist_axis_angle(forearm: Basis, hand: Basis) -> float:
	return rad_to_deg(forearm.y.normalized().angle_to(hand.y.normalized()))


func _vector(value: Vector3) -> Array:
	return [snappedf(value.x, 0.000001), snappedf(value.y, 0.000001),
		snappedf(value.z, 0.000001)]


func _quaternion(basis: Basis) -> Array:
	var quat := basis.get_rotation_quaternion()
	return [snappedf(quat.x, 0.000001), snappedf(quat.y, 0.000001),
		snappedf(quat.z, 0.000001), snappedf(quat.w, 0.000001)]


func _quaternion_to_basis(values: Array) -> Basis:
	return Basis(Quaternion(values[0], values[1], values[2], values[3]))


func _relative_angle(a: Basis, b: Basis) -> float:
	return rad_to_deg((a.inverse() * b).get_rotation_quaternion().get_angle())


func _array_distance(a: Array, b: Array) -> float:
	if a.size() != 3 or b.size() != 3:
		return 0.0
	return Vector3(a[0], a[1], a[2]).distance_to(Vector3(b[0], b[1], b[2]))


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
