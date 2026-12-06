class_name MovementSettingsStore
extends RefCounted

## Local persistence for the F1 movement tuning panel.
##
## The file is user-scoped, versioned and deliberately small. A failed read or
## a newer format never overwrites the current session values: the caller keeps
## its defaults and only saves again on the next explicit change.

const DEFAULT_PATH: String = "user://movement_settings.json"
## Tests override this project setting to isolate user:// writes.
const PATH_SETTING: String = "movement/settings_path"
const FORMAT_VERSION: int = 1

var path: String


func _init(settings_path: String = "") -> void:
	path = settings_path if not settings_path.is_empty() else _default_path()


func has_saved_settings() -> bool:
	return FileAccess.file_exists(path)


func save_settings(values: Dictionary, custom: Dictionary, last_profile: StringName) -> Error:
	var payload := {
		"version": FORMAT_VERSION,
		"values": _sanitise(values),
		"custom": _sanitise(custom),
		"last_profile": String(last_profile),
	}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		var error := FileAccess.get_open_error()
		push_warning("Cannot save movement settings to %s (error %d)." % [path, error])
		return error
	file.store_string(JSON.stringify(payload, "\t"))
	return OK


func load_settings() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("Cannot read movement settings from %s." % path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		push_warning("Movement settings at %s are not a JSON object; using defaults." % path)
		return {}
	var version := int(parsed.get("version", 0))
	if version > FORMAT_VERSION:
		push_warning("Movement settings version %d is newer than %d; using defaults." %
			[version, FORMAT_VERSION])
		return {}
	if version < 1:
		push_warning("Movement settings at %s have no supported version; using defaults." % path)
		return {}
	return {
		"values": _sanitise(parsed.get("values", {})),
		"custom": _sanitise(parsed.get("custom", {})),
		"last_profile": StringName(String(parsed.get("last_profile", ""))),
	}


func clear() -> Error:
	if not FileAccess.file_exists(path):
		return OK
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _default_path() -> String:
	var override := String(ProjectSettings.get_setting(PATH_SETTING, ""))
	return override if not override.is_empty() else DEFAULT_PATH


func _sanitise(source: Variant) -> Dictionary[StringName, float]:
	var clean: Dictionary[StringName, float] = {}
	if not source is Dictionary:
		return clean
	for key: Variant in source:
		var number: Variant = source[key]
		if typeof(number) != TYPE_FLOAT and typeof(number) != TYPE_INT:
			continue
		var value := float(number)
		if not is_finite(value):
			continue
		clean[StringName(String(key))] = value
	return clean
