class_name InputBindings
extends RefCounted

## Player remapping on top of the project InputMap.
##
## The InputMap stays the single runtime source; this layer lists the actions a
## player may rebind, serialises their events and restores project defaults.
## Keys are stored by physical position, so the defaults follow the same keys on
## AZERTY and QWERTY while labels show the player's own layout.

const REMAPPABLE: Array[Dictionary] = [
	{"action": &"move_forward", "label": "Avancer", "group": "Déplacements"},
	{"action": &"move_backward", "label": "Reculer", "group": "Déplacements"},
	{"action": &"move_left", "label": "Gauche", "group": "Déplacements"},
	{"action": &"move_right", "label": "Droite", "group": "Déplacements"},
	{"action": &"sprint", "label": "Sprint", "group": "Déplacements"},
	{"action": &"jump", "label": "Saut / franchissement", "group": "Déplacements"},
	{"action": &"crouch", "label": "Accroupi / glissade", "group": "Déplacements"},
	{"action": &"toggle_prone", "label": "S'allonger", "group": "Déplacements"},
	{"action": &"fire", "label": "Tirer", "group": "Combat"},
	{"action": &"aim", "label": "Viser", "group": "Combat"},
	{"action": &"reload", "label": "Recharger", "group": "Combat"},
	{"action": &"weapon_slot_1", "label": "Pistolet", "group": "Combat"},
	{"action": &"weapon_slot_2", "label": "P90", "group": "Combat"},
	{"action": &"holster_weapon", "label": "Ranger l'arme", "group": "Combat"},
	{"action": &"toggle_character_view", "label": "Vue première / troisième personne", "group": "Interface"},
	{"action": &"toggle_fullscreen", "label": "Plein écran", "group": "Interface"},
]


static func remappable_actions() -> Array[StringName]:
	var actions: Array[StringName] = []
	for entry in REMAPPABLE:
		actions.append(entry.action)
	return actions


static func primary_event(action: StringName) -> InputEvent:
	var events := InputMap.action_get_events(action) if InputMap.has_action(action) else []
	return events[0] if not events.is_empty() else null


## Replaces the action's binding. When another remappable action already uses
## that input, the two actions swap inputs and the other action is returned so
## the menu can say what changed; an empty name means there was no conflict.
static func rebind(action: StringName, event: InputEvent) -> StringName:
	var owner := find_owner(event, action)
	var previous := primary_event(action)
	if owner != &"":
		InputMap.action_erase_events(owner)
		if previous != null:
			InputMap.action_add_event(owner, normalised(previous))
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, normalised(event))
	return owner


static func find_owner(event: InputEvent, ignored: StringName = &"") -> StringName:
	for action in remappable_actions():
		if action == ignored or not InputMap.has_action(action):
			continue
		for existing in InputMap.action_get_events(action):
			if same_input(existing, event):
				return action
	return &""


static func same_input(first: InputEvent, second: InputEvent) -> bool:
	if first is InputEventKey and second is InputEventKey:
		return _physical(first) == _physical(second)
	if first is InputEventMouseButton and second is InputEventMouseButton:
		return first.button_index == second.button_index
	return false


## A fresh event that matches by physical key or mouse button only.
static func normalised(event: InputEvent) -> InputEvent:
	if event is InputEventKey:
		var key := InputEventKey.new()
		key.physical_keycode = _physical(event)
		return key
	if event is InputEventMouseButton:
		var button := InputEventMouseButton.new()
		button.button_index = event.button_index
		return button
	return null


static func is_bindable(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo and _physical(event) != KEY_ESCAPE \
			and _physical(event) != KEY_NONE
	return event is InputEventMouseButton and event.pressed \
		and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE,
			MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]


static func describe(event: InputEvent) -> String:
	if event is InputEventKey:
		var physical := _physical(event)
		# Headless servers have no keyboard layout to translate the position.
		var label := KEY_NONE if DisplayServer.get_name() == "headless" \
			else DisplayServer.keyboard_get_label_from_physical(physical)
		return OS.get_keycode_string(label if label != KEY_NONE else physical)
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT: return "Clic gauche"
			MOUSE_BUTTON_RIGHT: return "Clic droit"
			MOUSE_BUTTON_MIDDLE: return "Clic molette"
			MOUSE_BUTTON_XBUTTON1: return "Souris 4"
			MOUSE_BUTTON_XBUTTON2: return "Souris 5"
	return "—"


static func to_data(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		return {"key": int(_physical(event))}
	if event is InputEventMouseButton:
		return {"mouse": int(event.button_index)}
	return {}


static func from_data(data: Variant) -> InputEvent:
	if not data is Dictionary:
		return null
	if data.has("key") and (typeof(data.key) == TYPE_INT or typeof(data.key) == TYPE_FLOAT):
		var key := InputEventKey.new()
		key.physical_keycode = int(data.key) as Key
		return key
	if data.has("mouse") and (typeof(data.mouse) == TYPE_INT or typeof(data.mouse) == TYPE_FLOAT):
		var button := InputEventMouseButton.new()
		button.button_index = int(data.mouse) as MouseButton
		return button
	return null


## Bindings that differ from the project defaults, ready for JSON.
static func capture_custom(defaults: Dictionary) -> Dictionary:
	var custom := {}
	for action in remappable_actions():
		var event := primary_event(action)
		var data := to_data(event) if event != null else {}
		if data != defaults.get(action, {}):
			custom[String(action)] = data
	return custom


static func capture_defaults() -> Dictionary:
	var defaults := {}
	for action in remappable_actions():
		var event := primary_event(action)
		defaults[action] = to_data(event) if event != null else {}
	return defaults


static func apply_custom(custom: Variant) -> void:
	if not custom is Dictionary:
		return
	for name: Variant in custom:
		var action := StringName(String(name))
		if not action in remappable_actions():
			continue
		InputMap.action_erase_events(action)
		var event := from_data(custom[name])
		if event != null:
			InputMap.action_add_event(action, event)


static func restore_defaults() -> void:
	InputMap.load_from_project_settings()


static func _physical(event: InputEventKey) -> Key:
	return event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
