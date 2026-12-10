extends SceneTree

const MODEL = preload("res://systems/settings/crosshair_preferences.gd")
const TAB = preload("res://ui/menus/crosshair_settings_tab.gd")
const SAMPLE_NAME := "Training profile"
const RANGE_LAYERS := ["center", "spread", "static"]
const SHARE_PREFIX := "OSC1:"

var _preferences_path: String
var _calibration_path: String
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(15.0).timeout.connect(func():
		push_error("Crosshair preferences regression timed out.")
		quit(1))
	var fixture := "user://__crosshair_suite_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	_preferences_path = fixture + "_preferences.json"
	_calibration_path = fixture + "_calibration.json"
	ProjectSettings.set_setting(PlayerPreferences.PATH_SETTING, _preferences_path)
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, _calibration_path)
	_check_presets()
	_check_hitmarkers()
	_check_branch_geometry()
	_check_validation()
	_check_share_codes()
	_check_endpoint_widths()
	await _check_migration()
	await _check_persistence()
	await _check_menu()
	for path in [_preferences_path, _calibration_path]:
		if FileAccess.file_exists(path):
			_expect(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK, "Fixture removed")
	print("Crosshair preferences: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_branch_geometry() -> void:
	var renderer := preload("res://ui/crosshair_renderer.gd")
	var right := Vector2.RIGHT
	var side := right.orthogonal()
	var outline := func(widths: Vector2, waist: Vector2) -> PackedVector2Array:
		return renderer.branch_outline(Vector2.ZERO, right, 10.0, 20.0, widths, waist)
	_expect(outline.call(Vector2(4, 4), Vector2(0, 0.5)) == PackedVector2Array([Vector2(10, 0), Vector2(30, 0)]),
		"Equal end widths draw a rectangle")
	_expect(outline.call(Vector2(4, 2), Vector2(0, 0.5)) == PackedVector2Array([
		Vector2(10, 0) + side * 2, Vector2(30, 0) + side, Vector2(30, 0) - side, Vector2(10, 0) - side * 2]),
		"Unequal ends draw a trapezoid")
	_expect(outline.call(Vector2(4, 0), Vector2(0, 0.5)) == PackedVector2Array([
		Vector2(10, 0) + side * 2, Vector2(30, 0), Vector2(10, 0) - side * 2]), "A zero outer end draws a triangle")
	_expect(outline.call(Vector2(0, 0), Vector2(6, 0.25)) == PackedVector2Array([
		Vector2(10, 0), Vector2(15, 0) + side * 3, Vector2(30, 0), Vector2(15, 0) - side * 3]),
		"Two zero ends draw a diamond widest at the configured centre")
	_expect(outline.call(Vector2(4, 0), Vector2(1, 0.5)).size() == 3,
		"A waist narrower than the straight profile adds no vertex")
	_expect(outline.call(Vector2(0, 0), Vector2(0, 0.5)).is_empty(), "A branch with no width draws nothing")
	var spike := renderer.branch_outline(Vector2.ZERO, right, 10.0, 20.0, Vector2(4, 0), Vector2(0, 0.5))
	var centroid := (spike[0] + spike[1] + spike[2]) / 3.0
	var feathered := true
	for index in spike.size():
		var offset: Vector2 = renderer._feather_offset(spike, index, centroid)
		feathered = feathered and offset.dot(spike[index] - centroid) > 0.0 \
			and offset.length() <= renderer.FEATHER_PX * renderer.MAX_FEATHER_MITER + 0.001
	_expect(feathered, "Tapered branches feather outward with a bounded miter instead of aliasing")
	var mark := Vector2(0, 50)
	_expect(renderer.tick_outline(mark, 10.0, Vector2(4, 2)) == PackedVector2Array([
		Vector2(-10, 49), Vector2(0, 48), Vector2(10, 49), Vector2(10, 51), Vector2(0, 52), Vector2(-10, 51)]),
		"A tick narrower at its ends is one symmetric hexagon")
	_expect(renderer.tick_outline(mark, 10.0, Vector2(4, 0)) == PackedVector2Array([
		Vector2(-10, 50), Vector2(0, 48), Vector2(10, 50), Vector2(0, 52)]), "Zero-width tick ends draw a diamond")
	_expect(renderer.tick_outline(mark, 10.0, Vector2(2, 4)).is_empty(),
		"Ticks wider at their ends are drawn as two halves, never as a concave fan")
	_expect(renderer.branch_directions("t", {}) == [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN],
		"T is a bar with a stem below")
	var chevron: Array = renderer.branch_directions("chevron", {"chevron_angle": 30.0})
	_expect(chevron.size() == 2 and chevron[0].y > 0.0 and chevron[1].y > 0.0
		and is_equal_approx(chevron[0].angle_to(Vector2.DOWN), -deg_to_rad(30.0))
		and is_equal_approx(chevron[0].x, -chevron[1].x), "ʌ opens downward, symmetric at the set angle")
	var arms: Array = renderer.chevron_outlines(Vector2.ZERO, chevron, 20.0, Vector2(4, 0))
	var apex_points := 0
	for arm: PackedVector2Array in arms:
		for point: Vector2 in arm:
			if is_zero_approx(point.x):
				apex_points += 1
	_expect(arms.size() == 2 and apex_points == 4,
		"Both ʌ arms end on the symmetry axis, so they join without a notch")
	_expect(not TAB.shape_uses("chevron", "gap") and TAB.shape_uses("t", "gap")
		and not TAB.shape_uses("dot", "length"), "Menu rows follow the selected shape")
	var reflex: Dictionary = MODEL.preset("precision")["optics"]
	_expect(reflex["shape"] == "dot" and not reflex["center_enabled"] and not reflex["ring_enabled"]
		and reflex["outline_thickness"] == 0.0 and reflex["opacity"] == 0.8,
		"The tested green reflex dot keeps its look: no extra dot, ring or outline")
	_expect(MODEL.preset("classic")["scope"]["tick_color"] == MODEL.CLASSIC_SCOPE_INK
		and MODEL.preset("precision")["scope"]["ticks_in_front"], "Classic ticks keep the historic ink; ticks start in front")
	var fields := {"thickness": 3.0, "tip_thickness": 0.0, "waist_thickness": 0.0}
	fields["thickness"] = 0.0
	TAB._keep_diamond_visible(fields, "thickness", 3.0)
	_expect(fields["waist_thickness"] == 3.0, "Closing the last open end turns the triangle into a diamond")
	var scope: Dictionary = MODEL.preset("precision")["scope"]
	_expect(not scope.has("fill_aperture") and scope["tick_growth"] == 1.0,
		"The edge toggle is gone and ticks widen downward by default")
	_expect(MODEL.range_for("scope", "length").y >= 313.0 and MODEL.range_for("ranged", "length").y == 64.0,
		"Only scope branches are long enough to reach the 0.435 × short-side aperture")
	_expect(scope["center_enabled"] and scope["center_color"] == Color.GREEN and scope["center_radius"] == 0.75,
		"The scope centre dot is enabled, green and small as in the playtest profile")
	_expect(MODEL.preset("classic")["scope"]["center_color"] == MODEL.CLASSIC_SCOPE_DOT,
		"Classic keeps the historic red scope dot")
	var long_scope := MODEL.preset("precision")
	long_scope["scope"]["length"] = 300.0
	_expect(MODEL.sanitize(long_scope)["scope"]["length"] == 300.0
		and MODEL.sanitize(long_scope)["ranged"]["static"]["length"] == 8.0,
		"A 300-unit scope branch survives validation")
	# Rebuilt the way the previous writer encoded it: same keys, toggle last, fixed-point numbers.
	var retired := MODEL.to_data(MODEL.preset("precision"))
	for key: String in ["center_enabled", "center_color", "center_radius"]:
		retired["scope"].erase(key)
	retired["scope"]["fill_aperture"] = true
	_expect(not MODEL.decode_share(_share_payload(JSON.stringify(MODEL._share_numbers(retired)))).is_empty(),
		"Codes written with the retired edge toggle still import")


func _check_hitmarkers() -> void:
	var markers: Dictionary = MODEL.preset("precision")["hitmarkers"]
	var scenarios := {
		"hit": {}, "head": {"zone": &"head"}, "critical": {"critical": true},
		"elimination": {"killed": true},
	}
	for outcome: String in scenarios:
		_expect(GunplaySpreadReticle.hitmarker_outcome(scenarios[outcome]) == outcome,
			"Confirmed impact routes to %s" % outcome)
		_expect(markers.has(outcome) and markers[outcome]["enabled"], "Factory marker enabled: %s" % outcome)
	var profile := MODEL.preset("precision")
	profile["hitmarkers"]["head"]["duration"] = 0.3
	_expect(MODEL.decode_share(MODEL.encode_share(profile)) == profile, "Custom hitmarkers survive sharing")


func _check_presets() -> void:
	var expected := {
		"ranged": {
			"dynamic": false,
			"center": _ink(true, "dot", 0.95, 0.20, 0.0).merged({"radius": 1.0}),
			"spread": _ink(true, "plus", 0.35, 0.25, 0.0).merged({"length": 10.0, "thickness": 1.5,
				"tip_thickness": 0.0, "gap": 12.0}),
			"static": _ink(true, "plus", 0.85, 0.01, 1.0).merged({"length": 8.0, "thickness": 1.0,
				"tip_thickness": 0.5, "waist_thickness": 2.0, "waist_position": 0.2, "gap": 8.0}),
		},
		"melee": {
			"custom": true, "dynamic": false,
			"center": _ink(true, "ring", 0.85, 0.85, 0.0).merged({"radius": 6.0}),
			"spread": {"enabled": true, "shape": "ring", "length": 12.0, "gap": 2.0, "thickness": 3.0},
			"static": {"enabled": false},
		},
		"optics": {"override_color": true, "color": Color.GREEN, "shape": "dot", "scale": 0.75},
	}
	var precision := MODEL.preset("precision")
	_check_expected_fields(precision, expected, "Ostravon Precision")
	var green := precision.duplicate(true)
	for layer: String in RANGE_LAYERS:
		green["ranged"][layer]["color"] = Color.GREEN
	green["optics"]["color"] = Color.GREEN
	for key: String in ["color", "center_color", "ring_color", "tick_color"]:
		green["scope"][key] = Color.GREEN
		if green["optics"].has(key):
			green["optics"][key] = Color.GREEN
	_expect(MODEL.preset("green") == green, "Precision Green changes only ranged and optics foreground")
	_expect(MODEL.preset("precision") == precision, "Preset retrieval does not share mutable dictionaries")
	var classic := MODEL.preset("classic")
	_check_expected_fields(classic, {"ranged": {"dynamic": true, "center": {"enabled": false},
		"static": {"enabled": false}, "spread": {"enabled": true, "length": 6.0, "thickness": 1.6}},
		"melee": {"custom": false}, "optics": {"override_color": false, "scale": 1.0}}, "Classic")


func _ink(enabled: bool, shape: String, opacity: float, outline_opacity: float, outline_thickness: float) -> Dictionary:
	return {"enabled": enabled, "shape": shape, "color": Color.WHITE, "opacity": opacity,
		"outline_color": Color.BLACK, "outline_opacity": outline_opacity, "outline_thickness": outline_thickness}


func _check_expected_fields(actual: Dictionary, expected: Dictionary, label: String) -> void:
	for key: String in expected:
		var value: Variant = actual.get(key)
		if expected[key] is Dictionary and value is Dictionary:
			_check_expected_fields(value, expected[key], "%s/%s" % [label, key])
		else:
			_expect(value == expected[key], "%s/%s = %s" % [label, key, expected[key]])


func _check_validation() -> void:
	var invalid := {"ranged": {"dynamic": "true", "center": {"enabled": 0, "radius": -100,
		"shape": "plus", "color": "#17a4dc00", "opacity": INF, "outline_thickness": -1},
		"spread": {"length": 1000, "thickness": 0, "outline_opacity": NAN}, "static": [false]},
		"melee": {"center": {"color": [-1, 0.25, 3], "outline_color": [0, "bad", 0]}},
		"optics": {"shape": "ring", "scale": 100, "unknown": true}, "unknown": true}
	var expected := MODEL.preset("precision")
	expected["ranged"]["center"].merge({"radius": 1.0, "color": Color.html("#17a4dc")}, true)
	# A zero inner width is valid: it is the narrow end of a triangle or diamond.
	expected["ranged"]["spread"].merge({"length": 64.0, "thickness": 0.0, "tip_thickness": 0.0}, true)
	expected["melee"]["center"]["color"] = Color(0.0, 0.25, 1.0)
	expected["optics"].merge({"shape": "ring", "scale": 3.0}, true)
	_expect(MODEL.sanitize(invalid) == expected, "Validation repairs known fields and discards unknown fields")
	_expect(MODEL.sanitize([]) == MODEL.preset("precision"), "Non-object profile uses factory defaults")
	var custom := {" trimmed ": {}, "": {}, "has\tcontrol": {}, "x".repeat(33): {}, "wrong type": []}
	_expect(MODEL.sanitize_custom_profiles(custom) == {"trimmed": MODEL.preset("precision")},
		"Profile names trim whitespace and reject empty, overlong, invalid and non-object entries")
	for index in MODEL.MAX_CUSTOM_PROFILES + 1:
		custom["Profile %d" % index] = {}
	_expect(MODEL.sanitize_custom_profiles(custom).size() == MODEL.MAX_CUSTOM_PROFILES, "Profile collection is bounded")


func _check_share_codes() -> void:
	for preset: String in MODEL.PRESETS:
		var code := MODEL.encode_share(MODEL.preset(preset))
		var decoded := MODEL.decode_share("  %s\n" % code)
		_expect(not decoded.is_empty() and MODEL.encode_share(decoded) == code, "%s share round-trip is canonical" % preset)
	var profile := _sample_profile()
	var code := MODEL.encode_share(profile)
	var decoded := MODEL.decode_share(code)
	_expect(not decoded.is_empty() and (decoded["ranged"]["center"]["color"] as Color).is_equal_approx(
		profile["ranged"]["center"]["color"]), "Share preserves non-hex RGB precision")
	var encoded_data: Dictionary = JSON.parse_string(Marshalls.base64_to_utf8(code.substr(SHARE_PREFIX.length())))
	encoded_data["ranged"]["center"]["radius"] = 999000000
	var invalid := ["", "OSC2:" + code.substr(SHARE_PREFIX.length()), SHARE_PREFIX + "%%%%",
		"x".repeat(8193), _share_payload("[1,2]"), _share_payload("{}"), _share_payload("{broken"),
		_share_payload(JSON.stringify(encoded_data))]
	for index in invalid.size():
		_expect(MODEL.decode_share(invalid[index]).is_empty(), "Rejects invalid share case %d without a fallback profile" % index)


func _check_endpoint_widths() -> void:
	var profile := MODEL.preset("precision")
	for context: String in ["ranged", "melee"]:
		for layer: String in ["spread", "static"]:
			profile[context][layer].merge({"thickness": 7.0, "tip_thickness": 0.0}, true)
	for marker: Dictionary in profile["hitmarkers"].values():
		marker.merge({"thickness": 2.5, "tip_thickness": 14.0}, true)
	for context: String in ["optics", "scope"]:
		profile[context].merge({"thickness": 5.0, "tip_thickness": 0.5}, true)
	profile["melee"]["range_color_enabled"] = false
	profile["melee"]["range_color"] = Color(0.25, 0.5, 0.75)
	var code := MODEL.encode_share(profile)
	_expect(MODEL.decode_share(code) == profile and MODEL.sanitize(MODEL.to_data(profile)) == profile,
		"All width pairs and melee range color round-trip through persistence and sharing")
	var legacy: Dictionary = JSON.parse_string(Marshalls.base64_to_utf8(code.substr(SHARE_PREFIX.length())))
	for context: String in ["ranged", "melee"]:
		for layer: String in ["spread", "static"]:
			legacy[context][layer].erase("tip_thickness")
	for marker: Dictionary in legacy["hitmarkers"].values():
		marker.erase("tip_thickness")
	for key: String in ["range_color", "range_color_enabled"]:
		legacy["melee"].erase(key)
	for context: String in ["ranged", "melee"]:
		for layer: String in ["spread", "static"]:
			profile[context][layer]["tip_thickness"] = 7.0
	for marker: Dictionary in profile["hitmarkers"].values():
		marker["tip_thickness"] = 2.5
	var factory_melee: Dictionary = MODEL.preset("precision")["melee"]
	for key: String in ["range_color", "range_color_enabled"]:
		profile["melee"][key] = factory_melee[key]
	_expect(MODEL.decode_share(_legacy_share_payload(legacy)) == profile,
		"Old OSC1 arms inherit their own widths; optic tapers and default melee tint survive")
	legacy["melee"]["spread"]["tip_thickness"] = -1
	_expect(MODEL.decode_share(_legacy_share_payload(legacy)).is_empty(),
		"An invalid supplied endpoint is not treated as an absent legacy field")


func _legacy_share_payload(data: Dictionary) -> String:
	return _share_payload(JSON.stringify(MODEL._share_numbers(MODEL._share_numbers(data, true))))


func _share_payload(payload: String) -> String:
	return SHARE_PREFIX + Marshalls.utf8_to_base64(payload)


func _sample_profile() -> Dictionary:
	var profile := MODEL.preset("green")
	profile["ranged"]["center"].merge({"radius": 7.25, "color": Color(0.1372, 0.3594, 0.7516)}, true)
	profile["melee"]["dynamic"] = true
	profile["optics"]["shape"] = "ring"
	return profile


func _fresh_preferences() -> PlayerPreferences:
	var preferences := PlayerPreferences.new()
	root.add_child(preferences)
	return preferences


func _check_migration() -> void:
	var preferences := _fresh_preferences()
	_expect(preferences.crosshair_profile() == MODEL.preset("precision") and not preferences.has_pending_save(),
		"A new player without legacy calibration gets Ostravon Precision")
	preferences.free()
	for dynamic_enabled: bool in [true, false]:
		_write_fixture({"version": 3, "audio": {"Master": 0.37}, "view": {"base_fov": 91.0}})
		var legacy := MovementSettingsStore.new()
		_expect(legacy.save_settings({&"dynamic_reticle": float(dynamic_enabled), &"walk_speed": 5.0}, {}, &"") == OK,
			"Legacy calibration fixture writes successfully")
		var calibration_bytes := FileAccess.get_file_as_bytes(_calibration_path)
		preferences = _fresh_preferences()
		var expected := MODEL.preset("classic")
		expected["ranged"]["dynamic"] = dynamic_enabled
		expected["ranged"]["center"]["enabled"] = not dynamic_enabled
		expected["ranged"]["spread"]["enabled"] = dynamic_enabled
		_expect(preferences.crosshair_profile() == expected and preferences.has_pending_save(),
			"Legacy dynamic_reticle = %s migrates the historical appearance and schedules persistence" % dynamic_enabled)
		preferences.flush_pending_save()
		preferences.free()
		_expect(FileAccess.get_file_as_bytes(_calibration_path) == calibration_bytes,
			"Crosshair migration never rewrites movement calibration")
		preferences = _fresh_preferences()
		_expect(preferences.crosshair_profile() == expected and not preferences.has_pending_save(),
			"Migrated crosshair reloads without scheduling a second migration")
		_expect(is_equal_approx(preferences.get_value(&"audio", &"Master"), 0.37)
			and is_equal_approx(preferences.get_value(&"view", &"base_fov"), 91.0),
			"Legacy migration retains unrelated audio and FOV customizations")
		preferences.free()
	await process_frame


func _check_persistence() -> void:
	var profile := _sample_profile()
	_write_fixture({"version": 3, "crosshair": {"active": MODEL.to_data(profile),
		"profiles": {SAMPLE_NAME: MODEL.to_data(profile)}}})
	var preferences := _fresh_preferences()
	_expect(preferences.crosshair_profile() == profile and preferences.crosshair_profiles() == {SAMPLE_NAME: profile},
		"Embedded custom crosshairs in an old JSON file take precedence over F1 migration")
	var stored_before := FileAccess.get_file_as_bytes(_preferences_path)
	var exported := preferences.crosshair_profiles()
	exported[SAMPLE_NAME]["ranged"]["center"]["radius"] = 20.0
	_expect(preferences.crosshair_profiles()[SAMPLE_NAME] == profile, "Saved profile snapshots are defensive copies")
	preferences.set_crosshair_profile(MODEL.preset("classic"))
	preferences.set_crosshair_profile(profile)
	preferences.set_crosshair_profiles({SAMPLE_NAME: profile, "Alternate": MODEL.preset("green")})
	_expect(preferences.has_pending_save() and FileAccess.get_file_as_bytes(_preferences_path) == stored_before,
		"Rapid edits queue a write without replacing the live file immediately")
	await create_timer(PlayerPreferences.SAVE_DEBOUNCE_SECONDS + 0.1).timeout
	_expect(not preferences.has_pending_save(), "The debounce timer completes the write")
	preferences.free()
	var persisted := JsonFile.read_versioned(_preferences_path, PlayerPreferences.FORMAT_VERSION, "Crosshair test")
	_expect(int(persisted.get("version", 0)) == PlayerPreferences.FORMAT_VERSION, "Current format is written")
	preferences = _fresh_preferences()
	_expect(preferences.crosshair_profile() == profile and preferences.crosshair_profiles() == {
		SAMPLE_NAME: profile, "Alternate": MODEL.preset("green")}, "A fresh owner restores active and saved RGB styles")
	preferences.free()
	_write_fixture({"version": PlayerPreferences.FORMAT_VERSION, "crosshair": {"active": {"optics": {"scale": -9}}}})
	preferences = _fresh_preferences()
	var expected := MODEL.preset("precision")
	expected["optics"]["scale"] = 0.25
	_expect(preferences.crosshair_profile() == expected and preferences.crosshair_profiles().is_empty(),
		"A partial current-version JSON file clamps known values and fills missing fields without legacy takeover")
	preferences.free()
	_expect(MovementSettingsStore.new().clear() == OK, "Legacy calibration fixture removed")
	var corrupt := FileAccess.open(_preferences_path, FileAccess.WRITE)
	if _expect(corrupt != null, "Corrupt fixture opens for replacement"):
		corrupt.store_string("not a JSON object")
		corrupt.close()
	preferences = _fresh_preferences()
	_expect(preferences.crosshair_profile() == MODEL.preset("precision") and not preferences.has_pending_save(),
		"Corrupt JSON without legacy calibration loads factory defaults without a write")
	preferences.free()


func _check_menu() -> void:
	var preferences := root.get_node_or_null("Preferences") as PlayerPreferences
	if not _expect(preferences != null, "Real settings menu can access the Preferences autoload"):
		return
	preferences.path = _preferences_path
	preferences.set_crosshair_profile(_sample_profile())
	preferences.set_crosshair_profiles({})
	var menu := SettingsMenu.new()
	root.add_child(menu)
	var tab := menu.find_child("Réticules et viseurs", true, false) as TAB
	if not _expect(tab != null and tab.preferences == preferences, "SettingsMenu builds a crosshair tab bound to Preferences"):
		menu.free()
		preferences.flush_pending_save()
		return
	(tab.get_parent() as TabContainer).current_tab = tab.get_index()
	await process_frame
	_check_width_controls(tab)
	var previous := preferences.crosshair_profile()
	preferences.flush_pending_save()
	tab._share_code.text = _share_payload("{}")
	_press(tab, "Importer")
	_expect(preferences.crosshair_profile() == previous and not preferences.has_pending_save(),
		"Invalid import neither mutates the active Preferences profile nor schedules a save")
	tab._share_code.text = MODEL.encode_share(MODEL.preset("green"))
	_press(tab, "Importer")
	_expect(preferences.crosshair_profile() == MODEL.preset("green"), "The Import button updates shared Preferences")
	_expect(tab._preview._profile == preferences.crosshair_profile(), "The preview receives the live imported profile")
	_expect(tab._preview.game_screen_size() == root.get_visible_rect().size,
		"The preview draws in the game screen space, not its own box, so the scope matches the HUD")
	_press(tab, "Copier")
	_expect(MODEL.decode_share(tab._share_code.text) == preferences.crosshair_profile(),
		"Export puts a reusable code in the edit field even without a headless clipboard")
	tab._profile_name.text = SAMPLE_NAME
	_press(tab, "Enregistrer")
	_press(tab, "Réinitialiser la section")
	var reset_ranged := MODEL.preset("green")
	reset_ranged["ranged"] = MODEL.preset("precision")["ranged"]
	_expect(preferences.crosshair_profile() == reset_ranged, "Section reset keeps other sections intact")
	_press(tab, "Tout réinitialiser")
	_expect(preferences.crosshair_profile() == MODEL.preset("precision"), "Global reset restores the factory profile")
	_press(tab, "Charger")
	_expect(preferences.crosshair_profile() == MODEL.preset("green"), "A named profile can be loaded after reset")
	menu.free()
	preferences.flush_pending_save()


func _check_width_controls(tab: Control) -> void:
	for section: String in ["ranged", "melee", "optics", "scope", "hitmarkers"]:
		tab._select_section(section)
		var layer: String = "static" if section in ["ranged", "melee"] else ("hit" if section == "hitmarkers" else "")
		tab._update_field("cross", section, layer, "shape")
		var outer: SpinBox
		for node in tab._rows.find_children("*", "SpinBox", true, false):
			if node.is_visible_in_tree() and node.tooltip_text == "Largeur à l’extrémité extérieure":
				outer = node
		if _expect(outer != null, "%s exposes the outer endpoint for X" % section):
			var inner: float = tab._field_value(tab._profile, section, layer, "thickness")
			outer.value = 11.0
			_expect(tab._field_value(tab._profile, section, layer, "tip_thickness") == 11.0
				and tab._field_value(tab._profile, section, layer, "thickness") == inner,
				"%s outer control leaves the inner endpoint alone" % section)
			tab._update_field("ring", section, layer, "shape")
			_expect(not outer.is_visible_in_tree(), "%s ring does not show an outer endpoint" % section)
	tab._select_section("ranged")


func _press(tab: Control, label: String) -> void:
	for node in tab.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text == label:
			if _expect(not button.disabled, "'%s' button is enabled" % label):
				button.pressed.emit()
			return
	_expect(false, "'%s' button exists" % label)


func _write_fixture(data: Dictionary) -> void:
	_expect(JsonFile.write_atomic(_preferences_path, data) == OK, "JSON preference fixture writes successfully")


func _expect(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(description)
	return condition
