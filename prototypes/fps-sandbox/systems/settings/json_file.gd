class_name JsonFile
extends RefCounted

## Versioned JSON persistence shared by the user-scoped settings files.
##
## A write goes to a unique temporary file that then replaces the target, so a
## crash or a second game instance never leaves a half-written file behind.


static func write_atomic(path: String, payload: Dictionary) -> Error:
	var temporary := "%s.%d.%d.tmp" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		var error := FileAccess.get_open_error()
		push_warning("Cannot save %s (error %d)." % [path, error])
		return error
	file.store_string(JSON.stringify(payload, "\t"))
	file.flush()
	var result := file.get_error()
	file.close()
	var temporary_path := ProjectSettings.globalize_path(temporary)
	if result == OK:
		result = DirAccess.rename_absolute(temporary_path, ProjectSettings.globalize_path(path))
	if result != OK:
		DirAccess.remove_absolute(temporary_path)
		push_warning("Cannot replace %s (error %d)." % [path, result])
	return result


## Returns the parsed object, or an empty dictionary with a warning when the
## file is unreadable, not an object, or written by a newer format.
static func read_versioned(path: String, newest_version: int, label: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("Cannot read %s from %s." % [label, path])
		return {}
	var json := JSON.new()
	var parsed: Variant = json.data if json.parse(file.get_as_text()) == OK else null
	if not parsed is Dictionary:
		push_warning("%s at %s are not a JSON object; using defaults." % [label, path])
		return {}
	var version := int(parsed.get("version", 0))
	if version > newest_version:
		push_warning("%s version %d is newer than %d; using defaults." % [label, version, newest_version])
		return {}
	if version < 1:
		push_warning("%s at %s have no supported version; using defaults." % [label, path])
		return {}
	return parsed
