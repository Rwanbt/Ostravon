extends SceneTree

## Prompts and help texts follow the active bindings instead of default keys.

const PREFERENCES_PATH: String = "user://__input_prompts_test.json"

var _failures: int = 0
var _checks: int = 0
var _preferences: PlayerPreferences


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(40.0).timeout.connect(func():
		push_error("Input prompts test timed out.")
		quit(1))
	_preferences = root.get_node("Preferences") as PlayerPreferences
	_preferences.path = PREFERENCES_PATH
	_preferences.reset_controls()
	_expect(InputBindings.format_prompt("{reload} Recharger") == "R Recharger",
		"A prompt token shows the default binding")
	_expect(InputBindings.format_prompt("{pause}") == "Start",
		"A pad-only action displays its gamepad binding instead of a blank prompt")
	_preferences.rebind(&"toggle_character_view", _key(KEY_F9))
	_preferences.rebind(&"pause", _key(KEY_F8))
	_preferences.rebind(&"reload", _key(KEY_G))
	_expect(InputBindings.format_prompt("{toggle_character_view} · {reload}") == "F9 · G",
		"A prompt token follows a rebind")

	change_scene_to_file("res://ui/menus/main_menu.tscn")
	await scene_changed
	await process_frame
	_expect(_any_text_contains(current_scene, "F9 : caméra")
		and _any_text_contains(current_scene, "F8 : pause"), "The main menu help shows the active keys")

	change_scene_to_file("res://labs/gunplay_lab/gunplay_lab.tscn")
	await scene_changed
	await process_frame
	var commands := current_scene.get_node("Commands") as Label3D
	_expect(commands.text.contains("G Recharger") and commands.text.contains("F1 Réglages"),
		"The gunplay lab board shows the active keys")
	_preferences.rebind(&"reload", _key(KEY_H))
	_expect(commands.text.contains("H Recharger"), "The board refreshes live after a rebind")
	change_scene_to_file("res://labs/movement_lab/movement_lab.tscn")
	await scene_changed
	await process_frame
	_expect(_any_text_contains(current_scene, "F1 ou F8 ferme le panneau"),
		"The F1 panel hint shows the active pause key")

	_preferences.reset_controls()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFERENCES_PATH))
	print("Input prompts: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event


func _any_text_contains(node: Node, fragment: String) -> bool:
	var text: Variant = node.get("text")
	if text is String and text.contains(fragment):
		return true
	for child in node.get_children():
		if _any_text_contains(child, fragment):
			return true
	return false


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + label)
	else:
		print("PASS: ", label)
	return condition
