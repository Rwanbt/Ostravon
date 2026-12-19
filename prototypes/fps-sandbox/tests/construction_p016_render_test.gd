extends SceneTree

## Real-render verification for P0.1.6 (run WITHOUT --headless, Godot 4.7.2).
## Captures the six-zone roof review scene and the Toits radial. Usage:
## godot --path <project> --script res://tests/construction_p016_render_test.gd -- --outdir=<abs dir>

const P016_SCENE := "res://labs/construction_lab/construction_recette_p016.tscn"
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
	var out_dir := ProjectSettings.globalize_path("user://p016_render")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--outdir="):
			out_dir = arg.trim_prefix("--outdir=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var shots := [
		[Vector3(0.0, 17.0, -19.0), Vector3(0.0, 1.5, -3.0), "p016_overview.png",
			"Roof review overview"],
		[Vector3(-15.5, 4.8, -9.5), Vector3(-10.0, 3.2, -4.2), "p016_monopitch_26.png",
			"Monopitch 26 overhang"],
		[Vector3(-10.5, 5.5, -4.5), Vector3(-5.0, 3.0, -9.0), "p016_two_pane_26.png",
			"Two-pane 26 cabin"],
		[Vector3(9.8, 7.0, -4.0), Vector3(3.0, 3.1, -9.0), "p016_l_house.png",
			"L-shaped house orthogonal roofs"],
		[Vector3(14.0, 5.6, -4.5), Vector3(9.0, 3.1, -9.0), "p016_shelter_45.png",
			"Open post shelter 45"],
		[Vector3(0.0, 8.6, 10.2), Vector3(-7.0, 4.1, 4.0), "p016_attic_exterior.png",
			"Accessible attic roof exterior"],
		[Vector3(-14.6, 4.7, 6.2), Vector3(-7.0, 3.8, 4.0), "p016_attic_west_gable.png",
			"Accessible attic west gable and door"],
	]
	for shot: Array in shots:
		var image := await _capture_lab(shot[0], shot[1], out_dir + "/" + str(shot[2]), true, false)
		_expect(_non_blank(image), "%s renders a non-blank 3D frame" % str(shot[3]))
	var radial_image := await _capture_lab(Vector3(0.0, 17.0, -19.0), Vector3(0.0, 1.5, -3.0),
		out_dir + "/p016_radial_toits.png", false, true)
	_expect(_non_blank(radial_image), "Toits radial over the review scene renders")
	for shot: Array in shots:
		_expect(FileAccess.file_exists(out_dir + "/" + str(shot[2])),
			"Capture written: %s" % str(shot[2]))
	_expect(FileAccess.file_exists(out_dir + "/p016_radial_toits.png"),
		"Capture written: p016_radial_toits.png")
	print("Construction P0.1.6 render: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _capture_lab(camera_position: Vector3, target: Vector3, out_path: String,
		hide_hud: bool, open_radial: bool) -> Image:
	var packed := load(P016_SCENE) as PackedScene
	if packed == null:
		return null
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(8)
	scene.call("_apply_control_mode", "FREE_CAMERA")
	var hud := scene.get_node_or_null("Hud") as CanvasLayer
	if hud != null:
		hud.visible = not hide_hud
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
	if open_radial:
		var radial := scene.get("_radial") as ConstructionRadial
		if radial != null:
			radial.open_menu("roof_slope_2m_26")
			radial.select_profile("roof_slope_2m_26")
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
