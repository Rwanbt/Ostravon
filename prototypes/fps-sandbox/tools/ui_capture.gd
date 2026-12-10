extends SceneTree
## Run only with a real renderer and an isolated user data directory.
## Set OSTRAVON_UI_CAPTURE_DIR to an absolute, writable output directory.

var _out := ""
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("UI captures require a real renderer")
		quit(1)
		return
	_out = OS.get_environment("OSTRAVON_UI_CAPTURE_DIR")
	if _out.is_empty():
		_out = ProjectSettings.globalize_path("user://ui-validation")
	if not _out.is_absolute_path():
		push_error("OSTRAVON_UI_CAPTURE_DIR must be absolute")
		quit(1)
		return
	var directory_error := DirAccess.make_dir_recursive_absolute(_out)
	if directory_error != OK:
		push_error("Cannot create capture directory: " + error_string(directory_error))
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	await _load_scene("res://ui/design_system/component_gallery.tscn")
	await _capture("gallery-1280", Vector2i(1280, 720))
	await _load_scene("res://ui/menus/main_menu.tscn")
	await _capture("home-1280", Vector2i(1280, 720))
	await _capture("home-1920", Vector2i(1920, 1080))
	current_scene.call("_show_settings")
	await _capture("settings-1280", Vector2i(1280, 720))
	var settings: SettingsMenu
	for child in current_scene.get_children():
		if child is SettingsMenu:
			settings = child
	if settings == null:
		push_error("Missing settings")
		quit(1)
		return
	settings.call("_select_tab", 5)
	await _capture("reticle-1280", Vector2i(1280, 720))
	await _capture("reticle-1152", Vector2i(1152, 648))
	settings.call("_select_tab", 6)
	await _capture("hud-settings-1280", Vector2i(1280, 720))
	await _capture("hud-settings-1920", Vector2i(1920, 1080))
	await _load_scene("res://network/multiplayer_lab.tscn")
	await _capture("multiplayer-1280", Vector2i(1280, 720))
	await _load_scene("res://labs/movement_lab/movement_lab.tscn")
	var weapon := current_scene.get_node("Player/GunplayWeapon") as GunplayWeapon
	weapon.set_equipped(true)
	await _capture("hud-1280", Vector2i(1280, 720))
	var preferences := root.get_node("Preferences") as PlayerPreferences
	var square_profile := preferences.hud_profile()
	var round_profile := square_profile.duplicate(true)
	round_profile["map_shape"] = "circle"
	preferences.set_hud_profile(round_profile)
	await _capture("hud-round-1280", Vector2i(1280, 720))
	round_profile["map_range"] = 20.0
	preferences.set_hud_profile(round_profile)
	await _capture("hud-round-zoom-1280", Vector2i(1280, 720))
	preferences.set_hud_profile(square_profile)
	await _capture("hud-1152", Vector2i(1152, 648))
	var presentation := current_scene.get_node("Player/Presentation") as FpsPresentation
	presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	await _capture("hud-tps-1280", Vector2i(1280, 720))
	presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	for child in current_scene.get_children():
		if child is PauseMenu:
			child.open()
			await _capture("pause-1280", Vector2i(1280, 720))
			child.resume()
			break
	var panel := current_scene.get_node("FpsSettingsPanel") as FpsSettingsPanel
	panel.toggle()
	panel.set_category_filter(&"animations")
	await _capture("developer-1280", Vector2i(1280, 720))
	await _capture("developer-1152", Vector2i(1152, 648))
	panel.set_category_filter(&"audio_lab")
	await _capture("mix-1280", Vector2i(1280, 720))
	panel.toggle()
	var action := InputEventAction.new()
	action.action = &"gunplay_statistics"
	action.pressed = true
	Input.parse_input_event(action)
	Input.flush_buffered_events()
	await _capture("diagnostics-1280", Vector2i(1280, 720))
	await _capture("diagnostics-1152", Vector2i(1152, 648))
	await _capture("diagnostics-1920", Vector2i(1920, 1080))
	await _load_scene("res://labs/arena_lab/arena_lab.tscn")
	(current_scene.get_node("Player/GunplayWeapon") as GunplayWeapon).set_equipped(true)
	await _capture("hud-arena-1280", Vector2i(1280, 720))
	await _load_scene("res://network/multiplayer_lab.tscn")
	var session := current_scene.get_node("Session") as ArenaNetworkSession
	if session.host("HUD validation", 0) == OK:
		await _capture("hud-host-1280", Vector2i(1280, 720))
		session.disconnect_session()
	else:
		push_error("Cannot start ephemeral listen host for HUD capture")
		_failures += 1
	await _load_scene("res://labs/acoustic_lab/acoustic_lab.tscn")
	await _capture("acoustic-1280", Vector2i(1280, 720))
	print("VISUAL CAPTURE: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)


func _load_scene(path: String) -> void:
	var result := change_scene_to_file(path)
	if result != OK:
		push_error("Cannot load " + path)
		quit(1)
		return
	await scene_changed
	await process_frame


func _capture(name: String, resolution: Vector2i) -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = resolution
	for index in range(5):
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		push_error("Empty capture: " + name)
		_failures += 1
		return
	var result := image.save_png(_out.path_join(name + ".png"))
	print("CAPTURE ", name, " ", image.get_size(), " error=", result)
	if result != OK:
		_failures += 1
