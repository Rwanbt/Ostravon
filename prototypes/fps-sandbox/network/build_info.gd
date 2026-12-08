class_name BuildInfo
extends RefCounted

## Identity of the running build. The version comes from project.godot, kept equal
## to the VERSION file by tools/check_version.sh; the commit is stamped into
## build_info.json by tools/build_exports.sh and is "dev" in an editor checkout.

const BUILD_FILE := "res://build_info.json"
const UNKNOWN_COMMIT := "dev"


static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


static func commit() -> String:
	if not FileAccess.file_exists(BUILD_FILE):
		return UNKNOWN_COMMIT
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BUILD_FILE))
	if parsed is Dictionary and parsed.get("commit") is String:
		return parsed["commit"]
	push_warning("Ignoring malformed %s." % BUILD_FILE)
	return UNKNOWN_COMMIT


static func label() -> String:
	return "%s+%s" % [version(), commit()]
