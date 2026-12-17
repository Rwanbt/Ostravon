extends SceneTree

## Real-render verification for P0.1.5 (run WITHOUT --headless, Godot 4.7.2).
## Captures the axis-2m experimental lab, comparison scene and matched
## current/axis corner close-ups. Usage:
## godot --path <project> --script res://tests/construction_p015_render_test.gd -- --outdir=<abs dir>

const P015_SCENE := "res://labs/construction_lab/construction_recette_p015.tscn"
const COMPARE_SCENE := "res://labs/construction_lab/construction_compare_p015.tscn"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	_failures += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", message])


func _frames(count: int) -> void:
	for index in count:
		await process_frame


func _run() -> void:
	var out_dir := ProjectSettings.globalize_path("user://p015_render")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--outdir="):
			out_dir = arg.trim_prefix("--outdir=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var lab_shots := [
		[Vector3(0, 13, -11), Vector3(0, 1, 2), "p015_axis_overview.png", "Axis overview"],
		[Vector3(2.0, 1.35, -4.6), Vector3(2.0, 1.35, 1.0), "p015_axis_cabin_front.png", "Axis cabin front"],
		[Vector3(-3.6, 1.7, -4.3), Vector3(-1.0, 1.1, -1.0), "p015_axis_cabin_corner.png", "Axis cabin exterior corner"],
		[Vector3(2.5, 4.5, 5.8), Vector3(0.0, 2.8, 2.7), "p015_axis_cabin_loft.png", "Axis cabin stair/loft opening"],
		[Vector3(3.6, 3.8, -9.2), Vector3(9.0, 2.3, -5.0), "p015_axis_frame_t.png", "Axis frame and mid-span T"],
		[Vector3(7.0, 2.4, -1.2), Vector3(11.0, 1.5, 3.0), "p015_axis_walls_noposts.png", "Axis walls without posts"],
	]
	for shot: Array in lab_shots:
		var image := await _capture_lab(shot[0], shot[1], out_dir + "/" + str(shot[2]))
		_expect(_non_blank(image), "%s renders a non-blank 3D frame" % str(shot[3]))
	var compare_image := await _capture_compare(Vector3(0, 5.8, -10.5), Vector3(0, 1.6, 1.0), out_dir + "/p015_compare.png", true)
	_expect(_non_blank(compare_image), "Comparison overview renders both contracts side by side")
	var current_corner := await _capture_compare(Vector3(2.3, 1.7, -4.3), Vector3(3.8, 1.2, -1.0), out_dir + "/p015_current_corner.png", true)
	_expect(_non_blank(current_corner), "Current contract corner close-up renders")
	var axis_corner := await _capture_compare(Vector3(-7.3, 1.7, -4.3), Vector3(-5.8, 1.2, -1.0), out_dir + "/p015_axis_corner.png", true)
	_expect(_non_blank(axis_corner), "Axis proposal corner close-up renders")
	for file_name: String in ["p015_axis_overview.png", "p015_axis_cabin_front.png",
			"p015_axis_cabin_corner.png", "p015_axis_cabin_loft.png", "p015_axis_frame_t.png",
			"p015_axis_walls_noposts.png", "p015_compare.png", "p015_current_corner.png",
			"p015_axis_corner.png"]:
		_expect(FileAccess.file_exists(out_dir + "/" + file_name),
			"Capture written: %s" % file_name)
	print("Construction P0.1.5 render: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _capture_lab(camera_position: Vector3, target: Vector3, out_path: String) -> Image:
	var packed := load(P015_SCENE) as PackedScene
	if packed == null:
		return null
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(8)
	scene.call("_apply_control_mode", "FREE_CAMERA")
	var hud := scene.get_node_or_null("Hud") as CanvasLayer
	if hud != null:
		hud.visible = false
	scene.set_process(false)
	for node_name: String in ["_preview", "_snap_marker", "_grid_mesh"]:
		var node: Variant = scene.get(node_name)
		if node is Node3D:
			(node as Node3D).visible = false
	var rig := scene.get("_rig") as Node3D
	if rig != null:
		rig.global_position = camera_position
		var direction := target - camera_position
		scene.set("_yaw", atan2(-direction.x, -direction.z))
		scene.set("_pitch", asin(direction.normalized().y))
		scene.call("_apply_look")
	for index in 16:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(out_path)
	scene.queue_free()
	for index in 4:
		await process_frame
	return image


func _capture_compare(camera_position: Vector3, target: Vector3, out_path: String,
		hide_hud: bool) -> Image:
	var packed := load(COMPARE_SCENE) as PackedScene
	if packed == null:
		return null
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(8)
	var camera := scene.get_node_or_null("Camera") as Camera3D
	if camera != null:
		camera.global_position = camera_position
		camera.look_at(target, Vector3.UP)
		camera.make_current()
	if hide_hud:
		var hud := scene.get_node_or_null("CompareHud") as CanvasLayer
		if hud != null:
			hud.visible = false
	for index in 16:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(out_path)
	scene.queue_free()
	for index in 4:
		await process_frame
	return image


func _non_blank(image: Image) -> bool:
	if image == null or image.get_width() < 800 or image.get_height() < 600:
		return false
	var colors: Dictionary = {}
	var luminance_sum := 0.0
	var width := image.get_width()
	var height := image.get_height()
	for y in range(0, height, 24):
		for x in range(0, width, 24):
			var color := image.get_pixel(x, y)
			var key := Color(snappedf(color.r, 0.05), snappedf(color.g, 0.05), snappedf(color.b, 0.05))
			colors[key] = true
			luminance_sum += color.r * 0.2126 + color.g * 0.7152 + color.b * 0.0722
	var samples := float(int(ceil(width / 24.0)) * int(ceil(height / 24.0)))
	return colors.size() >= 8 and luminance_sum / maxf(1.0, samples) > 0.08
