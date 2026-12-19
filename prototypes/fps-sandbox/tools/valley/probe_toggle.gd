extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file("res://world/valley/valley_expedition.tscn")
	await scene_changed
	for frame in range(20):
		await physics_frame
	var lab := current_scene
	var player := lab.get_node("Player") as FpsController
	var local := lab.get_node("Player/LocalInput") as LocalFpsInput
	var presentation := lab.get_node("Player/Presentation") as FpsPresentation
	print("TOGGLE start view=", presentation.get_camera_view(), " cam=", player.active_aim_camera().name,
		" captured=", local.is_captured(), " suspended=", local.get("_suspended"))
	var code := KEY_F2
	for event: InputEvent in InputMap.action_get_events(&"toggle_character_view"):
		if event is InputEventKey:
			code = (event as InputEventKey).physical_keycode
			break
	print("TOGGLE code=", code)
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)
		await process_frame
	await physics_frame
	await process_frame
	print("TOGGLE after1 view=", presentation.get_camera_view(), " cam=", player.active_aim_camera().name,
		" captured=", local.is_captured(), " vp_cam=", root.get_camera_3d())
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)
		await process_frame
	await physics_frame
	await process_frame
	print("TOGGLE after2 view=", presentation.get_camera_view(), " cam=", player.active_aim_camera().name)
	quit(0)
