extends SceneTree

const MODEL := preload("res://systems/settings/hud_preferences.gd")
const MAP := preload("res://ui/hud/hud_minimap.gd")
const PATH := "user://__hud_customization_suite.json"

var _checks := 0
var _failed := 0
var _prefs: PlayerPreferences


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_prefs = root.get_node("Preferences") as PlayerPreferences
	_prefs.path = PATH
	_check_validation()
	_check_persistence()
	_check_sharing()
	await _check_editor()
	await _check_world_map()
	await _check_live_hud()
	_prefs.set_hud_profile(MODEL.defaults())
	_prefs.flush_pending_save()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	print("HUD customization: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(int(_failed > 0))


func _check_validation() -> void:
	var profile := MODEL.sanitize({"opacity": 2.0, "scale": NAN, "map_range": -2.0,
		"map_rotate": 1, "elements": {"health": {"x": -1.0, "y": 2.0, "opacity": -2.0,
		"scale": 9.0, "visible": "yes"}, "unknown": {}}})
	_expect(profile["opacity"] == 1.0 and profile["scale"] == 1.0 and profile["map_range"] == 15.0,
		"Global values are finite and bounded")
	_expect(not profile["map_rotate"] and profile["elements"].size() == MODEL.ELEMENTS.size(),
		"Unknown keys and invalid booleans are discarded")
	var health: Dictionary = profile["elements"]["health"]
	_expect(health["x"] == 0.0 and health["y"] == 1.0 and health["opacity"] == 0.0
		and health["scale"] == 1.5 and health["visible"], "Element positions, scale, opacity are bounded")
	_expect(not MODEL.defaults()["elements"]["hints"]["visible"]
		and not MODEL.defaults()["elements"]["loadout"]["visible"], "Optional hints and loadout default off")


func _check_persistence() -> void:
	JsonFile.write_atomic(PATH, {"version": PlayerPreferences.FORMAT_VERSION, "audio": {"Master": 0.37}})
	_prefs._load()
	_expect(_prefs.hud_profile() == MODEL.defaults(), "Existing files obtain defaults without a migration reset")
	_expect(is_equal_approx(_prefs.get_value(&"audio", &"Master"), 0.37), "Existing audio preferences survive")
	var profile := _prefs.hud_profile()
	profile["elements"]["armor"]["x"] = 0.25
	_expect(_prefs.hud_profile()["elements"]["armor"]["x"] == 0.0,
		"Callers cannot mutate persisted HUD settings indirectly")
	_prefs.set_hud_profile(profile)
	_prefs.flush_pending_save()
	_expect(JsonFile.read_versioned(PATH, PlayerPreferences.FORMAT_VERSION, "test")["hud"]["elements"]["armor"]["x"] == 0.25,
		"HUD profile is stored in the existing atomic preferences file")
	_prefs._hud_profile = MODEL.defaults()
	_prefs._load()
	_expect(_prefs.hud_profile()["elements"]["armor"]["x"] == 0.25,
		"Custom coordinates survive reload")
	_prefs.set_hud_profile(MODEL.defaults())


func _check_sharing() -> void:
	var profile := MODEL.defaults()
	profile["map_shape"] = "circle"
	profile["map_background"] = 0.25
	profile["map_range"] = 23.0
	profile["elements"]["weapon"]["opacity"] = 0.42
	var code := MODEL.encode_share(profile)
	var decoded := MODEL.decode_share(code)
	_expect(not decoded.is_empty() and MODEL.encode_share(decoded) == code, "OSH1 share round trips all settings")
	for invalid in ["", "OSC1:AAAA", "OSH1:%%%%", "OSH1:A===", "OSH1:====", "OSH1:" + Marshalls.raw_to_base64(PackedByteArray([255, 0])), "OSH1:" + Marshalls.utf8_to_base64("{not json}"), "OSH1:" + Marshalls.utf8_to_base64("{}")]:
		_expect(MODEL.decode_share(invalid).is_empty(), "Invalid share rejected: " + invalid)
	_prefs.set_hud_profiles({"Test": profile})
	_prefs.flush_pending_save()
	_prefs._hud_profiles = {}
	_prefs._load()
	_expect(_prefs.hud_profiles().has("Test") and MODEL.encode_share(_prefs.hud_profiles()["Test"]) == code,
		"Named profiles persist independently of active layout")
	_prefs.set_hud_profiles({})
	_prefs.set_hud_profile(MODEL.defaults())


func _check_editor() -> void:
	root.content_scale_size = Vector2i(1280, 720)
	root.size = Vector2i(1280, 720)
	var menu := SettingsMenu.new()
	root.add_child(menu)
	menu._select_tab(6)
	await _frames()
	var page := menu._tabs.get_tab_control(6)
	var preview := page._preview_hud as PlayerHud
	_expect(preview.preview_mode and page._select.item_count == MODEL.ELEMENTS.size(),
		"Settings preview uses the same native HUD with every configurable element")
	_expect(not page._layout.vertical and page._editor.size.y > 0,
		"Wide editor retains a fixed preview alongside scrolling controls")
	page._sliders["element_opacity"].value = 0.6
	page._sliders["element_scale"].value = 1.2
	page._sliders["opacity"].value = 0.5
	await _frames()
	_expect(is_equal_approx(preview._health_panel.modulate.a, 0.3)
		and is_equal_approx(preview._health_panel.scale.x, 1.2), "Slider signals update real HUD opacity and scale")
	page._drag_to(page._preview.size * 0.5)
	await _frames()
	var position: Dictionary = _prefs.hud_profile()["elements"]["health"]
	_expect(position["x"] > 0.1 and position["x"] < 0.9 and position["y"] > 0.1 and position["y"] < 0.9,
		"Dragging the selected preview element changes normalized coordinates")
	page._visible_toggle.button_pressed = false
	await _frames()
	_expect(not preview._health_panel.visible, "Individual visibility updates preview")
	page._shape_choice.item_selected.emit(1)
	page._sliders["map_background"].value = 0.35
	page._sliders["map_range"].value = 30.0
	await _frames()
	_expect(preview._minimap.map_shape == "circle" and is_equal_approx(preview._minimap.background_opacity, 0.35)
		and preview._minimap.map_range == 30.0, "Map shape, background and zoom update the actual preview")
	page._profile_name.text = "Round test"
	page._save_named_profile()
	_expect(_prefs.hud_profiles().has("Round test"), "Editor saves named profile")
	page._export_profile()
	var code: String = page._share_code.text
	page._shape_choice.item_selected.emit(0)
	page._share_code.text = code
	page._import_profile()
	_expect(_prefs.hud_profile()["map_shape"] == "circle", "Editor imports shared layout")
	page._share_code.text = "bad"
	page._import_profile()
	_expect(_prefs.hud_profile()["map_shape"] == "circle", "Invalid share preserves current profile")
	page._remove_named_profile("Round test")
	_expect(not _prefs.hud_profiles().has("Round test"), "Delete removes only the named profile")
	page._master_toggle.button_pressed = false
	await _frames()
	_expect(not preview._root.visible, "Master visibility suppresses the entire player HUD")
	for title in ["Réinitialiser cet élément", "Rétablir tout l’ATH"]:
		for button: Button in page.find_children("*", "Button", true, false):
			if button.text == title:
				button.pressed.emit()
				break
		await _frames()
	_expect(_prefs.hud_profile() == MODEL.defaults() and preview._root.visible,
		"Reset restores all default positions, sizes, opacities and visibility")
	root.content_scale_size = Vector2i(800, 600)
	root.size = Vector2i(800, 600)
	await _frames()
	_expect(page._layout.vertical and page._editor.size.y > 0.0
		and page.get_global_rect().encloses(page._preview_column.get_global_rect()),
		"Narrow editor keeps preview fixed above scrollable controls")
	menu.queue_free()
	await _frames()


func _check_world_map() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var box := StaticBody3D.new()
	world.add_child(box)
	box.position = Vector3(12, 0, -6)
	box.rotation.y = PI / 4.0
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(4, 2, 8)
	collider.shape = shape
	box.add_child(collider)
	var actor := CharacterBody3D.new()
	world.add_child(actor)
	actor.add_child(box.duplicate())
	var map := MAP.new()
	root.add_child(map)
	map.size = Vector2(160, 160)
	map.rebuild(world)
	_expect(map._footprints.size() == 1, "Only public static geometry enters the map; actors are excluded")
	var bounds: Rect2 = map._bounds[0]
	_expect(bounds.get_center().is_equal_approx(Vector2(12, -6)) and bounds.size.x > 8.0,
		"Actual rotated collider transforms are projected in world coordinates")
	map.present(Vector3(10, 0, -5), 90.0, 1.0)
	var north := Vector2(10, -10)
	map.configure(40.0, false)
	_expect(map._map_point(north, 2.0).y < 80.0, "North-up keeps world north at top")
	map.configure(40.0, true)
	_expect(map._map_point(north, 2.0).x < 80.0, "Heading-up rotates north to left when facing east")
	var clip := MAP._clip_segment(Vector2(-10, 5), Vector2(20, 5), Rect2(0, 0, 10, 10))
	_expect(clip.size() == 2 and clip[0].is_equal_approx(Vector2(0, 5)) and clip[1].is_equal_approx(Vector2(10, 5)),
		"Geometry clips to the minimap frame")
	var square_side := MAP.preferred_size("square") - MAP.PADDING * 2.0
	var circle_radius := (MAP.preferred_size("circle") - MAP.PADDING * 2.0) * 0.5
	_expect(is_equal_approx(square_side * square_side, PI * circle_radius * circle_radius),
		"Circle and square have equal drawable area")
	var round_clip := MAP._clip_circle(Vector2(-20, 0), Vector2(20, 0), Vector2.ZERO, 10.0)
	_expect(round_clip.size() == 2 and round_clip[0].is_equal_approx(Vector2(-10, 0)) and round_clip[1].is_equal_approx(Vector2(10, 0)),
		"Circle clips crossing geometry to disk")
	_expect(MAP._clip_circle(Vector2(-20, 15), Vector2(20, 15), Vector2.ZERO, 10.0).is_empty(),
		"Circle rejects geometry outside disk")
	map.free()
	world.free()


func _check_live_hud() -> void:
	_expect(change_scene_to_file("res://labs/movement_lab/movement_lab.tscn") == OK, "Movement scene loads")
	await scene_changed
	await _frames()
	var hud: PlayerHud
	for child in current_scene.get_children():
		if child is PlayerHud:
			hud = child
	if hud == null:
		_expect(false, "HUD exists")
		return
	_expect(hud._minimap._footprints.size() > 0, "Live map contains actual Movement Lab geometry")
	for element: Control in hud._elements.values():
		_expect(element.get_theme_stylebox(&"panel") is StyleBoxEmpty, "%s has no panel background" % element.name)
	var profile := MODEL.defaults()
	profile["elements"]["loadout"]["visible"] = true
	profile["elements"]["armor"]["scale"] = 1.5
	profile["elements"]["armor"]["x"] = 1.0
	profile["elements"]["armor"]["y"] = 0.0
	profile["elements"]["minimap"]["opacity"] = 0.4
	profile["map_range"] = 25.0
	profile["map_rotate"] = true
	_prefs.set_hud_profile(profile)
	hud.weapon.select_weapon(GunplayWeapon.Slot.SMG)
	await _frames()
	_expect(hud._loadout_panel.visible and hud._slot_labels[1].text.begins_with("●"),
		"Optional weapon slots show actual equipped weapon")
	_expect(hud._minimap.map_range == 25.0 and hud._minimap.heading_up
		and is_equal_approx(hud._map_panel.modulate.a, 0.396), "Live map receives zoom, orientation and opacity")
	var rect := hud._armor_panel.get_global_rect()
	_expect(root.get_visible_rect().encloses(rect) and rect.get_center().y < 100.0,
		"Customized element is clamped within viewport")
	_prefs.set_hud_profile(MODEL.defaults())
	await _frames()


func _frames() -> void:
	for index in 5:
		await process_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	print(("PASS: " if condition else "FAIL: ") + label)
	if not condition:
		_failed += 1
