extends SceneTree

## Real-render verification for P0.1.5/B.2 (run WITHOUT --headless, Godot 4.7.2).
## Captures the B.2 cabin/scene in free camera and first-person view, the three
## wall variants, frame/rope joints and loft interior. Usage:
## godot --path <project> --script res://tests/construction_b2_render_test.gd -- --outdir=<abs dir>

const B2_SCENE := "res://labs/construction_lab/construction_recette_b2.tscn"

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
	var out_dir := ProjectSettings.globalize_path("user://b2_render")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--outdir="):
			out_dir = arg.trim_prefix("--outdir=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var shots := [
		[Vector3(0, 13, -11), Vector3(0, 1, 2), "b2_overview.png", "B.2 overview"],
		[Vector3(2.0, 1.4, -4.6), Vector3(2.0, 1.35, 1.0), "b2_cabin_front.png", "B.2 cabin front"],
		[Vector3(-3.8, 1.8, -4.6), Vector3(-1.0, 1.2, -1.0), "b2_cabin_corner.png", "B.2 cabin exterior corner"],
		[Vector3(0.0, 1.7, -4.6), Vector3(0.0, 1.35, -1.0), "b2_wall_planks_a.png", "B.2 wall A planks"],
		[Vector3(4.6, 1.8, 0.8), Vector3(7.0, 1.35, 3.0), "b2_wall_vertical_b.png", "B.2 wall B vertical"],
		[Vector3(11.0, 1.65, -1.2), Vector3(11.0, 1.35, 2.0), "b2_wall_halflog_c.png", "B.2 wall C half-logs"],
		[Vector3(4.3, 4.1, -9.4), Vector3(9.0, 2.45, -5.0), "b2_frame_t.png", "B.2 frame and mid-span T"],
		[Vector3(6.42, 2.78, -7.72), Vector3(7.0, 2.62, -7.0), "b2_rope_joint.png", "B.2 independent rope joint"],
		[Vector3(2.5, 4.5, 5.8), Vector3(0.0, 2.8, 2.7), "b2_cabin_loft.png", "B.2 cabin stair/loft opening"],
		[Vector3(-3.4, 1.8, -2.0), Vector3(-7.0, 0.55, -5.2), "b2_foundations_rims.png", "B.2 foundations and exposed rims"],
	]
	for shot: Array in shots:
		var keep_labels := str(shot[2]) == "b2_overview.png"
		var image := await _capture_lab(shot[0], shot[1], out_dir + "/" + str(shot[2]), not keep_labels)
		_expect(_non_blank(image), "%s renders a non-blank 3D frame" % str(shot[3]))
	var fps_image := await _capture_fps(out_dir + "/b2_fps_spawn.png")
	_expect(_non_blank(fps_image), "B.2 first-person spawn view renders a non-blank 3D frame")
	for file_name: String in ["b2_overview.png", "b2_cabin_front.png", "b2_cabin_corner.png",
			"b2_wall_planks_a.png", "b2_wall_vertical_b.png", "b2_wall_halflog_c.png",
			"b2_frame_t.png", "b2_rope_joint.png", "b2_cabin_loft.png",
			"b2_foundations_rims.png", "b2_fps_spawn.png"]:
		_expect(FileAccess.file_exists(out_dir + "/" + file_name), "Capture written: %s" % file_name)
	print("Construction B.2 render: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _capture_lab(camera_position: Vector3, target: Vector3, out_path: String,
		hide_labels: bool = true) -> Image:
	var packed := load(B2_SCENE) as PackedScene
	if packed == null:
		return null
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(10)
	scene.call("_apply_control_mode", "FREE_CAMERA")
	var hud := scene.get_node_or_null("Hud") as CanvasLayer
	if hud != null:
		hud.visible = false
	if hide_labels:
		for label_node: Node in scene.find_children("*", "Label3D", true, false):
			(label_node as Label3D).visible = false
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
	for index in 18:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(out_path)
	scene.queue_free()
	for index in 4:
		await process_frame
	return image


func _capture_fps(out_path: String) -> Image:
	var packed := load(B2_SCENE) as PackedScene
	if packed == null:
		return null
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(12)
	scene.call("_apply_control_mode", "FPS")
	var hud := scene.get_node_or_null("Hud") as CanvasLayer
	if hud != null:
		hud.visible = false
	scene.set_process(false)
	var player := scene.get("_player") as FpsController
	if player != null:
		player.first_person_camera.make_current()
	for index in 18:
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
