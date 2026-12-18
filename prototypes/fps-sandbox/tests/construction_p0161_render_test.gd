extends SceneTree

## Real-render verification for P0.1.6.1 (run WITHOUT --headless, Godot 4.7.2).
## Captures exterior, interior, joint close-ups, underside, aerial, FPS and
## radial views. Usage:
## godot --path <project> --script res://tests/construction_p0161_render_test.gd -- --outdir=<abs dir>

const P0161_SCENE := "res://labs/construction_lab/construction_recette_p0161.tscn"
const DOWN := Vector3.DOWN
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
	var out_dir := ProjectSettings.globalize_path("user://p0161_render")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--outdir="):
			out_dir = arg.trim_prefix("--outdir=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var free_shots := [
		[Vector3(0.0, 23.0, -23.0), Vector3(0.0, 1.5, 0.0), "p0161_aerial_overview.png", false, "Aerial overview"],
		[Vector3(-13.2, 5.3, -5.3), Vector3(-9.0, 3.1, -9.0), "p0161_01_monopitch.png", false, "Monopitch cabin"],
		[Vector3(7.0, 6.2, -4.2), Vector3(0.0, 3.0, -9.0), "p0161_02_two_pane.png", false, "Two-pane house"],
		[Vector3(13.2, 5.3, -4.4), Vector3(9.5, 3.1, -8.8), "p0161_03_l_house.png", false, "L-shaped house"],
		[Vector3(-13.2, 6.6, 4.6), Vector3(-9.0, 2.7, 0.2), "p0161_04_t_house.png", false, "T-shaped house"],
		[Vector3(5.2, 7.4, 5.2), Vector3(0.0, 3.3, 0.0), "p0161_05_hip_house.png", false, "Four-pane hip house"],
		[Vector3(13.4, 5.0, 3.0), Vector3(9.0, 2.9, 0.0), "p0161_06_open_shelter.png", false, "Open post shelter 45"],
		[Vector3(-13.5, 7.2, 13.0), Vector3(-9.0, 3.3, 9.0), "p0161_07_multi_height.png", false, "Multi-height building"],
		[Vector3(7.2, 6.6, 13.5), Vector3(0.0, 2.9, 9.0), "p0161_08_accessible_attic.png", false, "Accessible attic house"],
		[Vector3(13.2, 5.0, 13.0), Vector3(9.0, 2.9, 9.0), "p0161_09_covered_terrace.png", false, "Covered terrace"],
		[Vector3(4.2, 3.4, -14.0), Vector3(0.0, 3.0, -11.0), "p0161_close_01_eave_wall_26_contrast.png", true, "Wall/eave 26 contrast close-up", false],
		[Vector3(3.0, 1.3, -13.5), Vector3(0.0, 2.9, -11.0), "p0161_close_02_wall_top_underside_contrast.png", true, "Wall top underside contrast", false],
		[Vector3(2.8, 5.4, -6.2), Vector3(0.0, 4.0, -9.0), "p0161_close_03_ridge_cap_gables.png", true, "Ridge cap and gables", false],
		[Vector3(12.8, 2.9, -3.4), Vector3(9.0, 3.05, -0.8), "p0161_close_04_shelter_beam_rafter_45.png", true, "Shelter beam/rafter 45 contrast", false],
		[Vector3(4.8, 6.4, -4.8), Vector3(9.2, 3.8, -8.5), "p0161_close_05_l_valley_hub.png", true, "L valley and ridge hub", false],
		[Vector3(3.4, 5.5, 3.2), Vector3(0.2, 4.1, 0.2), "p0161_close_06_hip_apex_ridges.png", false, "Hip apex and ridges", false],
		[Vector3(-5.8, 5.0, -5.6), Vector3(-9.0, 3.4, -8.6), "p0161_close_07_monopitch_riser_gable.png", true, "Monopitch riser/gable contrast", false],
		[Vector3(-3.2, 4.7, -8.1), Vector3(-0.85, 3.8, -9.0), "p0161_close_08_rake_side.png", true, "Rake side finish", false],
		[Vector3(12.2, 5.5, 6.4), Vector3(9.0, 3.0, 9.0), "p0161_close_09_terrace_roof.png", false, "Covered terrace roof", false],
		[Vector3(10.4, 1.5, -1.2), Vector3(9.0, 3.8, 0.2), "p0161_underside_shelter.png", true, "Shelter underside and rafters", true],
		[Vector3(3.0, 1.2, -13.4), Vector3(0.0, 2.9, -11.0), "p0161_underside_eave_26.png", true, "Eave 26 underside", true],
		[Vector3(0.0, 1.9, 8.1), Vector3(0.9, 3.1, 10.5), "p0161_interior_attic.png", true, "Interior walk-in attic", true],
		[Vector3(0.0, 1.7, -9.4), Vector3(0.0, 3.6, -7.2), "p0161_interior_two_pane.png", true, "Interior two-pane roof space", true],
	]
	for shot: Array in free_shots:
		var image := await _capture_free(shot[0], shot[1], out_dir + "/" + str(shot[2]), bool(shot[3]),
			bool(shot[5]) if shot.size() > 5 else false)
		_expect(_non_blank(image) and FileAccess.file_exists(out_dir + "/" + str(shot[2])),
			"%s renders and writes %s" % [str(shot[4]), str(shot[2])])
	var fps_shots := [
		[Vector3(0.0, 0.46, 8.4), PI, "p0161_fps_attic.png", "FPS inside accessible attic"],
		[Vector3(11.6, 0.12, 0.2), PI * 0.5, "p0161_fps_shelter.png", "FPS toward open shelter"],
		[Vector3(0.0, 3.70, -9.9), PI, "p0161_fps_roof.png", "FPS on two-pane roof"],
	]
	for shot: Array in fps_shots:
		var fps_image := await _capture_fps(shot[0], float(shot[1]), out_dir + "/" + str(shot[2]))
		_expect(_non_blank(fps_image) and FileAccess.file_exists(out_dir + "/" + str(shot[2])),
			"%s renders and writes %s" % [str(shot[3]), str(shot[2])])
	var radial_image := await _capture_radial_v3(out_dir + "/p0161_radial_v3_toits.png")
	_expect(_non_blank(radial_image) and FileAccess.file_exists(out_dir + "/p0161_radial_v3_toits.png"),
		"Radial V2 with v3 roof catalogue renders and writes p0161_radial_v3_toits.png")
	print("Construction P0.1.6.1 render: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _prepare_scene(contrast: bool, interior: bool = false) -> Node3D:
	var packed := load(P0161_SCENE) as PackedScene
	if packed == null:
		return null
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(8)
	scene.call("_apply_control_mode", "FREE_CAMERA")
	scene.set_process(false)
	var world := scene.get_node_or_null("World") as ConstructionWorld
	if world != null:
		world.set_hovered_piece(0)
	scene.set("_hovered_uid", 0)
	for node_name: String in ["_preview", "_snap_marker", "_grid_mesh"]:
		var node: Variant = scene.get(node_name)
		if node is Node3D:
			(node as Node3D).visible = false
	if contrast:
		var world_env := scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
		if world_env != null and world_env.environment != null:
			var env := world_env.environment
			env.background_mode = Environment.BG_COLOR
			env.background_color = Color(0.025, 0.04, 0.07)
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color(0.55, 0.63, 0.78)
			env.ambient_light_energy = 0.55 if not interior else 0.95
		var sun := scene.get_node_or_null("Sun") as DirectionalLight3D
		if sun != null:
			sun.light_energy = 2.0
			sun.shadow_enabled = true
	return scene


func _add_interior_fill(scene: Node3D, position: Vector3) -> void:
	var fill := OmniLight3D.new()
	fill.name = "CaptureFillLight"
	fill.light_color = Color(1.0, 0.93, 0.82)
	fill.light_energy = 3.0
	fill.omni_range = 9.0
	fill.position = position
	scene.add_child(fill)


func _capture_free(camera_position: Vector3, target: Vector3, out_path: String,
		contrast: bool, interior: bool = false) -> Image:
	var scene := await _prepare_scene(contrast, interior)
	if scene == null:
		return null
	var hud := scene.get_node_or_null("Hud") as CanvasLayer
	if hud != null:
		hud.visible = false
	if interior:
		_add_interior_fill(scene, (camera_position + target) * 0.5)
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
	await _frames(3)
	return image


func _capture_fps(player_position: Vector3, yaw: float, out_path: String) -> Image:
	var scene := await _prepare_scene(false, true)
	if scene == null:
		return null
	_add_interior_fill(scene, player_position + Vector3(0, 1.4, 0))
	var player := scene.get_node_or_null("Player") as FpsController
	if player == null:
		scene.queue_free()
		return null
	var local_input := scene.get("_local_input") as LocalFpsInput
	if local_input != null:
		local_input.set_suspended(true)
		local_input.set_capture(false)
	player.set_physics_process(true)
	player.set_spawn_transform(Transform3D(Basis(Vector3.UP, yaw), player_position))
	player.first_person_camera.make_current()
	var hud := scene.get_node_or_null("Hud") as CanvasLayer
	if hud != null:
		hud.visible = false
	for index in 20:
		await physics_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(out_path)
	scene.queue_free()
	await _frames(3)
	return image


func _capture_radial_v3(out_path: String) -> Image:
	var scene := await _prepare_scene(false)
	if scene == null:
		return null
	var hud := scene.get_node_or_null("Hud") as CanvasLayer
	if hud != null:
		hud.visible = true
	var radial := scene.get("_radial") as ConstructionRadial
	if radial == null:
		scene.queue_free()
		return null
	radial.open_menu("roof_slope_2m_26")
	radial.select_profile("roof_slope_2m_26")
	radial.visible = true
	for index in 90:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(out_path)
	scene.queue_free()
	await _frames(3)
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
	return colors.size() >= 8 and luminance_sum / maxf(1.0, samples) > 0.05
