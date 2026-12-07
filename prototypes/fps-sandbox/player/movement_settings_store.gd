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
# Format 1 already stores named values. The added fields can fall back to scene
# defaults while existing values and the saved custom profile are restored.
const FORMAT_VERSION: int = 2

var path: String


func _init(settings_path: String = "") -> void:
	path = settings_path if not settings_path.is_empty() else _default_path()


func has_saved_settings() -> bool:
	return FileAccess.file_exists(path)


func save_settings(values: Dictionary, custom: Dictionary, last_profile: StringName,
		smg: Dictionary = {}) -> Error:
	var payload := {
		"version": FORMAT_VERSION,
		"values": _sanitise(values),
		"smg": _sanitise(smg),
		"custom": _sanitise(custom),
		"last_profile": String(last_profile),
	}
	return JsonFile.write_atomic(path, payload)


func load_settings() -> Dictionary:
	var parsed := JsonFile.read_versioned(path, FORMAT_VERSION, "Movement settings")
	if parsed.is_empty():
		return {}
	return {
		"values": _sanitise(parsed.get("values", {})),
		"smg": _sanitise(parsed.get("smg", {})),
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
