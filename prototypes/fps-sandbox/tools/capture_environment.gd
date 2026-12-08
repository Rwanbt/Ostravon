extends SceneTree

## Renders a Forward+ capture from the player camera. Requires a real display
## (no --headless):
##   godot --path . --resolution 1280x720 --script res://tools/capture_environment.gd \
##       -- --scene=res://labs/movement_lab/movement_lab_environment_e02.tscn \
##       --output=res://docs/captures/e02.png --position=-17,0.05,27 --yaw=90 --pitch=-2

var _scene_path := "res://labs/movement_lab/movement_lab_environment_e02.tscn"
var _output_path := "res://docs/captures/e02_capture.png"
var _position := Vector3.ZERO
var _has_position := false
var _yaw_degrees := 0.0
var _pitch_degrees := 0.0
var _fov := 0.0
var _hide_ui := true
var _frames := 30
var _free_camera := false
var _look_at := Vector3.ZERO
var _has_look_at := false


func _initialize() -> void:
	_parse_arguments()
	_run.call_deferred()


func _parse_arguments() -> void:
	for argument: String in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		var key := parts[0]
		var value := parts[1] if parts.size() > 1 else "true"
		match key:
			"scene":
				_scene_path = value
			"output":
				_output_path = value
			"position":
				var coordinates := value.split_floats(",")
				if coordinates.size() == 3:
					_position = Vector3(coordinates[0], coordinates[1], coordinates[2])
					_has_position = true
			"yaw":
				_yaw_degrees = value.to_float()
			"pitch":
				_pitch_degrees = value.to_float()
			"fov":
				_fov = value.to_float()
			"hide-ui":
				_hide_ui = value != "false"
			"frames":
				_frames = value.to_int()
			"free":
				_free_camera = value != "false"
			"look-at":
				var target_coordinates := value.split_floats(",")
				if target_coordinates.size() == 3:
					_look_at = Vector3(target_coordinates[0], target_coordinates[1], target_coordinates[2])
					_has_look_at = true
			_:
				printerr("Unknown capture argument: ", argument)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var packed := load(_scene_path) as PackedScene
	if packed == null:
		printerr("Cannot load scene ", _scene_path)
		quit(1)
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	for frame in range(10):
		await process_frame
	if _free_camera:
		var free_camera := Camera3D.new()
		free_camera.name = "CaptureCamera"
		free_camera.fov = _fov if _fov > 0.0 else 70.0
		scene.add_child(free_camera)
		if _has_look_at:
			free_camera.look_at_from_position(_position, _look_at, Vector3.UP)
		else:
			free_camera.position = _position
			free_camera.rotation_degrees = Vector3(_pitch_degrees, _yaw_degrees, 0)
		free_camera.current = true
	else:
		var player := scene.find_child("Player", true, false) as Node3D
		var camera := scene.find_child("FirstPersonCamera", true, false) as Camera3D
		if player == null or camera == null:
			printerr("Scene has no Player/FirstPersonCamera")
			quit(1)
			return
		if _has_position:
			player.global_position = _position
		player.rotation.y = deg_to_rad(_yaw_degrees)
		var pivot := player.get_node_or_null("ViewPivot") as Node3D
		if pivot != null:
			pivot.rotation.x = deg_to_rad(_pitch_degrees)
		if _fov > 0.0:
			camera.fov = _fov
		camera.current = true
	if _hide_ui:
		for node_name: String in ["FpsDebugHud", "FpsSettingsPanel"]:
			var ui := scene.find_child(node_name, true, false) as CanvasItem
			if ui != null:
				ui.visible = false
	if _free_camera:
		var metric_grid := scene.find_child("MetricGrid", true, false) as Node3D
		if metric_grid != null:
			metric_grid.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for frame in range(_frames):
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_output_path.get_base_dir()))
	var error := image.save_png(_output_path)
	print("Capture ", _output_path, " -> ", error_string(error), " ", image.get_size())
	quit(0 if error == OK else 1)
