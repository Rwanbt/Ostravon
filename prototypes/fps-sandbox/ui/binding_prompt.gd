class_name BindingPrompt
extends Node

## Keeps the parent's text (Label, Label3D or Button) in sync with the active
## bindings: write the template with {action} tokens, e.g. "{reload} Recharger".

@export_multiline var template := ""


func _ready() -> void:
	refresh()
	var preferences := get_node_or_null("/root/Preferences") as PlayerPreferences
	if preferences != null:
		preferences.changed.connect(func(section: StringName, _key: StringName):
			if section == &"controls" or section == &"gamepad":
				refresh())


func refresh() -> void:
	get_parent().set("text", InputBindings.format_prompt(template))
