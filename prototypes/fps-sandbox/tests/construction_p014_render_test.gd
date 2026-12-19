extends SceneTree

## Real-render verification for P0.1.4: run WITHOUT --headless on Godot 4.7.2.
## Loads the audit and cabin scenes, renders four viewpoints (overview, front,
## west wall/floor seam, stair/opening interior) and checks non-blank pixels.
## Usage: godot --path <project> --script res://tests/construction_p014_render_test.gd -- --outdir=<abs dir>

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
	var out_dir := ProjectSettings.globalize_path("user://p014_render")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--outdir="):
			out_dir = arg.trim_prefix("--outdir=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var checks: Array = [
		["res://labs/construction_lab/construction_recette_p014.tscn", Vector3(0, 13, -11), 180.0, -38.0, out_dir + "/p014_overview.png", "P0.1.4 overview"],
		["res://labs/construction_lab/construction_recette.tscn", Vector3(2.0, 1.35, -4.6), 180.0, -2.0, out_dir + "/p014_cabin_front.png", "Cabin front (door/floor rim)"],
		["res://labs/construction_lab/construction_recette.tscn", Vector3(-3.6, 1.8, 1.0), -120.0, -5.0, out_dir + "/p014_cabin_west.png", "Cabin west wall/floor seam"],
		["res://labs/construction_lab/construction_recette.tscn", Vector3(2.5, 4.8, 5.4), 45.0, -30.0, out_dir + "/p014_cabin_interior.png", "Cabin stair/opening interior"],
	]
	for entry: Array in checks:
		var image := await _capture(entry[0], entry[1], float(entry[2]), float(entry[3]), entry[4])
		var valid := image != null and image.get_width() >= 800 and image.get_height() >= 600
		var distinct := 0
		var luminance_sum := 0.0
		if valid:
			var colors: Dictionary = {}
			var width := image.get_width()
			var height := image.get_height()
			for y in range(0, height, 24):
				for x in range(0, width, 24):
					var color := image.get_pixel(x, y)
					var key := Color(snappedf(color.r, 0.05), snappedf(color.g, 0.05), snappedf(color.b, 0.05))
					colors[key] = true
					luminance_sum += color.r * 0.2126 + color.g * 0.7152 + color.b * 0.0722
			distinct = colors.size()
			var samples := float(int(ceil(width / 24.0)) * int(ceil(height / 24.0)))
			_expect(distinct >= 8 and luminance_sum / maxf(1.0, samples) > 0.08,
				"%s renders a non-blank 3D frame (%d sampled colors)" % [entry[5], distinct])
		else:
			_expect(false, "%s produced a renderable image" % entry[5])
	_expect(FileAccess.file_exists(out_dir + "/p014_overview.png")
		and FileAccess.file_exists(out_dir + "/p014_cabin_front.png")
		and FileAccess.file_exists(out_dir + "/p014_cabin_west.png")
		and FileAccess.file_exists(out_dir + "/p014_cabin_interior.png"),
		"Four real-render PNG captures are written to the output directory")
	print("Construction P0.1.4 render: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _capture(scene_path: String, campos: Vector3, yaw_deg: float, pitch_deg: float,
		out_path: String) -> Image:
	var packed := load(scene_path) as PackedScene
	if packed == null:
		return null
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(8)
	scene.call("_apply_control_mode", "FREE_CAMERA")
	var rig := scene.get("_rig") as Node3D
	if rig != null:
		rig.position = campos
	scene.set("_yaw", deg_to_rad(yaw_deg))
	scene.set("_pitch", deg_to_rad(pitch_deg))
	scene.call("_apply_look")
	var layer := scene.get_node_or_null("Hud") as CanvasLayer
	if layer != null:
		layer.visible = false
	scene.set_process(false)
	var preview := scene.get("_preview") as Node3D
	if preview != null:
		preview.visible = false
	var marker := scene.get("_snap_marker") as Node3D
	if marker != null:
		marker.visible = false
	for index in 16:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(out_path)
	scene.queue_free()
	for index in 4:
		await process_frame
	return image
