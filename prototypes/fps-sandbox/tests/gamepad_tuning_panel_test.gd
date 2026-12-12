extends SceneTree

## Advanced gamepad tuning spec: every look row of the Manette page must name
## the zoom stage it drives (hors visée/hip vs en visée/ADS) and, for the
## per-axis multipliers, the stick axis (X/Y). Sensitivity itself stays owned
## by GamepadSettings, so the spec must not rename keys or alter display.

const TUNING = preload("res://ui/menus/gamepad_tuning_panel.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(20.0).timeout.connect(func():
		printerr("gamepad_tuning_panel_test timed out.")
		quit(1))
	_check_spec_covers_the_model()
	_check_zoom_stages_are_named()
	_check_axes_are_named()
	_check_notes_explain_the_modes()
	_check_display_is_unchanged()
	print("Gamepad tuning panel: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_spec_covers_the_model() -> void:
	var keys: Array[StringName] = TUNING.keys()
	_expect(TUNING.unknown_keys().is_empty(),
		"Every tuning row names a GamepadSettings key")
	var unique := {}
	for key: StringName in keys:
		unique[key] = true
	_expect(unique.size() == keys.size(), "No tuning row is listed twice")


func _check_zoom_stages_are_named() -> void:
	for key: StringName in TUNING.keys():
		var id := String(key)
		if not id.begins_with("look_"):
			continue
		var label := _label(key)
		if id.contains("_hip"):
			_expect(label.contains("hors visée"),
				"%s names the hip stage explicitly (label: %s)" % [id, label])
		elif id.contains("_ads"):
			_expect(label.contains("en visée (ADS)"),
				"%s names the ADS stage explicitly (label: %s)" % [id, label])


func _check_axes_are_named() -> void:
	for key: StringName in TUNING.keys():
		var id := String(key)
		var label := _label(key)
		if id.ends_with("_x"):
			_expect(label.contains("horizontal (X)"),
				"%s names the X axis explicitly (label: %s)" % [id, label])
		elif id.ends_with("_y"):
			_expect(label.contains("vertical (Y)"),
				"%s names the Y axis explicitly (label: %s)" % [id, label])


func _check_notes_explain_the_modes() -> void:
	var camera_note := _section_note(0)
	var camera_modes := camera_note.to_lower()
	_expect(camera_modes.contains("hors visée") and camera_modes.contains("en visée (ads)"),
		"The camera section note defines both zoom stages")
	_expect(camera_note.contains("X") and camera_note.contains("Y"),
		"The camera section note defines what X and Y drive")
	var response_note := _section_note(1).to_lower()
	_expect(response_note.contains("hors visée") and response_note.contains("en visée (ads)"),
		"The response section note says it applies to both zoom stages")


## Wording only: the displayed values must keep their existing format.
func _check_display_is_unchanged() -> void:
	_expect(TUNING.format(&"look_speed_hip", 190.0) == "190 °/s",
		"Displayed hip speed keeps its unit")
	_expect(TUNING.format(&"look_scale_ads_x", 1.25) == "× 1.25",
		"Displayed axis multiplier keeps its prefix and decimals")
	_expect(TUNING.format(&"deadzone_inner", 0.35) == "35 %",
		"Displayed dead zone keeps its percentage scale")
	_expect(TUNING.is_toggle(TUNING.spec_for(&"invert_x"))
		and not TUNING.is_toggle(TUNING.spec_for(&"look_speed_ads")),
		"Toggles stay toggles and sliders stay sliders")


func _label(key: StringName) -> String:
	return String(TUNING.spec_for(key)["label"])


func _section_note(index: int) -> String:
	return String(TUNING.SECTIONS[index].get("note", ""))


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: %s" % message)
	return condition
