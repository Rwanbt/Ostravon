extends SceneTree

const THEME_PATH := "res://ui/design_system/ostravon_theme.tres"
const HEADER_PATH := "res://ui/design_system/menu_header.tscn"
const GALLERY_PATH := "res://ui/design_system/component_gallery.tscn"
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var theme := load(THEME_PATH) as Theme
	_expect(theme != null, "The native design system loads")
	if theme == null:
		quit(1)
		return
	_check_styles(theme)
	_check_assets(theme)
	await _check_header(theme)
	await _check_gallery()
	await _check_multiplayer_layout()
	print("Design system: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_styles(theme: Theme) -> void:
	for spec in [[&"Button", &"normal", 12], [&"PrimaryButton", &"normal", 14],
			[&"NavigationButton", &"pressed", 10], [&"LineEdit", &"normal", 8],
			[&"AnalyticPanel", &"panel", 3], [&"CalibrationPanel", &"panel", 8],
			[&"DiagnosticsPanel", &"panel", 8]]:
		var style := theme.get_stylebox(spec[1], spec[0]) as StyleBoxFlat
		_expect(style != null and style.corner_radius_top_left == spec[2]
			and style.corner_radius_top_right == spec[2]
			and style.corner_radius_bottom_left == spec[2]
			and style.corner_radius_bottom_right == spec[2], "%s radius %d" % [spec[0], spec[2]])
	var calibration := theme.get_stylebox(&"panel", &"CalibrationPanel") as StyleBoxFlat
	_expect(calibration != null and is_equal_approx(calibration.bg_color.a, 1.0),
		"F1 retains an opaque background")
	var diagnostics := theme.get_stylebox(&"panel", &"DiagnosticsPanel") as StyleBoxFlat
	_expect(diagnostics != null and is_equal_approx(diagnostics.bg_color.a, 0.55),
		"F4 diagnostic background is 55 percent opaque")
	var plot := theme.get_stylebox(&"panel", &"DiagnosticsPlot") as StyleBoxFlat
	_expect(plot != null and not plot.draw_center,
		"F4 chart does not stack a second opaque background")
	_expect(is_equal_approx(theme.get_color(&"font_color", &"MetricLabel").a, 1.0),
		"Diagnostic text remains fully opaque")
	var selection := theme.get_stylebox(&"pressed", &"NavigationButton") as StyleBoxFlat
	_expect(selection != null and selection.bg_color.is_equal_approx(Color("262d30")),
		"Navigation uses the approved neutral selected fill")
	_expect(selection != null and selection.border_width_left == 1
		and selection.border_width_right == 1 and selection.border_width_top == 1
		and selection.border_width_bottom == 1
		and selection.border_color.is_equal_approx(Color("424b4f")),
		"Navigation never uses a unilateral accent border")
	var focus := theme.get_stylebox(&"focus", &"NavigationButton") as StyleBoxFlat
	_expect(focus != null and not focus.draw_center and focus.border_width_left == 2
		and focus.border_width_right == 2 and focus.border_width_top == 2
		and focus.border_width_bottom == 2, "Keyboard focus is a complete outline")
	var primary := theme.get_stylebox(&"normal", &"PrimaryButton") as StyleBoxFlat
	_expect(primary != null and primary.bg_color.is_equal_approx(Color("d6d2c4")),
		"Primary action uses neutral ivory, never copper")
	_expect(theme.get_color(&"font_color", &"AccentLabel").is_equal_approx(Color("b6af93")),
		"The accent is the validated mineral sage")


func _check_assets(theme: Theme) -> void:
	_expect(theme.default_font is FontFile and theme.default_font.resource_path.ends_with("Inter.ttf"),
		"Inter is bundled and loaded")
	_expect(theme.get_font(&"font", &"HeadingLabel").resource_path.ends_with("SpaceGrotesk.ttf"),
		"Space Grotesk is bundled for headings")
	_expect(theme.get_font(&"font", &"MetricLabel").resource_path.ends_with("IBMPlexMono.ttf"),
		"IBM Plex Mono is bundled for technical readouts")
	for spec in [[&"CheckButton", &"checked"], [&"CheckButton", &"unchecked"],
			[&"HSlider", &"grabber"], [&"OptionButton", &"arrow"]]:
		_expect(theme.get_icon(spec[1], spec[0]) != null, "Native icon: %s/%s" % spec)


func _check_header(theme: Theme) -> void:
	var header := (load(HEADER_PATH) as PackedScene).instantiate() as Control
	header.theme = theme
	root.add_child(header)
	for width in [1152, 1280, 1920, 2560]:
		header.size = Vector2(width, 66)
		await process_frame
		var trace := header.get_node("CopperTraces") as TextureRect
		_expect(is_equal_approx(trace.position.x + trace.size.x, header.size.x),
			"Copper trace reaches the actual right edge at %d px" % width)
		_expect(header.clip_contents and trace.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"Header clips decoration without intercepting input")
	header.free()


func _check_gallery() -> void:
	var gallery := (load(GALLERY_PATH) as PackedScene).instantiate() as Control
	root.add_child(gallery)
	await process_frame
	var buttons := gallery.find_children("*", "Button", true, false)
	_expect(buttons.size() >= 7, "Gallery instantiates the actual native components")
	_expect(gallery.theme != null, "Gallery uses the shared theme resource")
	gallery.free()


func _check_multiplayer_layout() -> void:
	var scene := "res://network/multiplayer_lab.tscn"
	_expect(change_scene_to_file(scene) == OK, "The native multiplayer menu loads")
	await scene_changed
	var panel := current_scene.get_node("Menu") as Control
	var scroll := panel.get_node("Scroll") as ScrollContainer
	var backdrop := current_scene.get_node("SessionBackdrop") as TextureRect
	for resolution in [Vector2i(1280, 720), Vector2i(1152, 648), Vector2i(800, 600)]:
		root.content_scale_size = resolution
		root.size = resolution
		for index in range(3):
			await process_frame
		_expect(root.get_visible_rect().encloses(panel.get_global_rect()),
			"Multiplayer menu fits %s" % resolution)
		_expect(scroll.size.y > 0 and scroll.size.x > 0,
			"Multiplayer menu has a usable scroll area at %s" % resolution)
	_expect(backdrop.visible and backdrop.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"The disconnected menu uses a non-interactive architectural backdrop")
	var titles := current_scene.find_children("*", "Button", true, false).map(
		func(button: Button) -> String: return button.text)
	for caption in ["Héberger", "Rejoindre", "Se déconnecter", "Reprendre", "Paramètres", "Menu principal"]:
		_expect(caption in titles, "The existing multiplayer action remains reachable: " + caption)


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		print("FAIL: ", label)
