class_name InputBindings
extends RefCounted

## Player remapping on top of the project InputMap.
##
## The InputMap stays the single runtime source; this layer lists the actions a
## player may rebind, serialises their events and restores project defaults.
## Keys are stored by physical position, so the defaults follow the same keys on
## AZERTY and QWERTY while labels show the player's own layout.

enum Device { ANY = -1, KEYBOARD_MOUSE = 0, GAMEPAD = 1 }

const DEVICE_KEYS := {Device.KEYBOARD_MOUSE: "keyboard_mouse", Device.GAMEPAD: "gamepad"}
const INVENTORY_ACTIONS: Array[StringName] = [&"toggle_inventory", &"interact"]
const QUICKBAR_ACTIONS: Array[StringName] = [
	&"inventory_quickbar_1", &"inventory_quickbar_2", &"inventory_quickbar_3",
	&"inventory_quickbar_4", &"inventory_quickbar_5", &"inventory_quickbar_6",
]

const REMAPPABLE: Array[Dictionary] = [
	{"action": &"move_forward", "label": "Avancer", "group": "Déplacements"},
	{"action": &"move_backward", "label": "Reculer", "group": "Déplacements"},
	{"action": &"move_left", "label": "Gauche", "group": "Déplacements"},
	{"action": &"move_right", "label": "Droite", "group": "Déplacements"},
	{"action": &"sprint", "label": "Sprint", "group": "Déplacements"},
	{"action": &"jump", "label": "Saut / franchissement", "group": "Déplacements"},
	{"action": &"crouch", "label": "Accroupi / glissade", "group": "Déplacements"},
	{"action": &"toggle_prone", "label": "S'allonger", "group": "Déplacements"},
	{"action": &"dodge_roll", "label": "Roulade d'esquive", "group": "Déplacements"},
	{"action": &"fire", "label": "Tirer", "group": "Combat"},
	{"action": &"aim", "label": "Viser", "group": "Combat"},
	{"action": &"reload", "label": "Recharger", "group": "Combat"},
	{"action": &"weapon_slot_1", "label": "Raccourci 1", "group": "Interface"},
	{"action": &"weapon_slot_2", "label": "Raccourci 2", "group": "Interface"},
	{"action": &"weapon_slot_3", "label": "Raccourci 3", "group": "Interface"},
	{"action": &"next_weapon", "label": "Arme suivante", "group": "Combat"},
	{"action": &"previous_weapon", "label": "Arme précédente", "group": "Combat"},
	{"action": &"melee", "label": "Corps à corps", "group": "Combat"},
	{"action": &"holster_weapon", "label": "Ranger l'arme", "group": "Combat"},
	{"action": &"pause", "label": "Pause", "group": "Interface"},
	{"action": &"toggle_inventory", "label": "Inventaire", "group": "Interface"},
	{"action": &"toggle_crafting", "label": "Fabrication", "group": "Interface"},
	{"action": &"interact", "label": "Ramasser / interagir", "group": "Interface"},
	{"action": &"inventory_quickbar_1", "label": "Raccourci 4", "group": "Interface"},
	{"action": &"inventory_quickbar_2", "label": "Raccourci 5", "group": "Interface"},
	{"action": &"inventory_quickbar_3", "label": "Raccourci 6", "group": "Interface"},
	{"action": &"inventory_quickbar_4", "label": "Raccourci 7", "group": "Interface"},
	{"action": &"inventory_quickbar_5", "label": "Raccourci 8", "group": "Interface"},
	{"action": &"inventory_quickbar_6", "label": "Raccourci 9", "group": "Interface"},
	{"action": &"toggle_character_view", "label": "Vue première / troisième personne", "group": "Interface"},
	{"action": &"swap_shoulder", "label": "Changer d’épaule", "group": "Caméra"},
	{"action": &"lean_left", "label": "Se pencher à gauche", "group": "Caméra"},
	{"action": &"lean_right", "label": "Se pencher à droite", "group": "Caméra"},
	{"action": &"lean", "label": "Se pencher (contextuel)", "group": "Caméra"},
	{"action": &"toggle_fullscreen", "label": "Plein écran", "group": "Interface"},
	{"action": &"radial_open", "label": "Radial : ouvrir", "group": "Radial"},
	{"action": &"radial_next", "label": "Radial : objet suivant", "group": "Radial"},
	{"action": &"radial_previous", "label": "Radial : objet précédent", "group": "Radial"},
	{"action": &"radial_cancel", "label": "Radial : annuler", "group": "Radial"},
	{"action": &"look_up", "label": "Regarder en haut", "group": "Caméra", "gamepad_only": true},
	{"action": &"look_down", "label": "Regarder en bas", "group": "Caméra", "gamepad_only": true},
	{"action": &"look_left", "label": "Regarder à gauche", "group": "Caméra", "gamepad_only": true},
	{"action": &"look_right", "label": "Regarder à droite", "group": "Caméra", "gamepad_only": true},
]


static func remappable_actions() -> Array[StringName]:
	var actions: Array[StringName] = []
	for entry in REMAPPABLE:
		actions.append(entry.action)
	return actions


static func device_of(event: InputEvent) -> Device:
	return Device.GAMEPAD if event is InputEventJoypadButton or event is InputEventJoypadMotion \
		else Device.KEYBOARD_MOUSE


static func supports(entry: Dictionary, device: Device) -> bool:
	return InputMap.has_action(entry.action) and (device == Device.GAMEPAD or not entry.get("gamepad_only", false))


static func primary_event(action: StringName, device: Device = Device.KEYBOARD_MOUSE) -> InputEvent:
	var events := action_events(action, device)
	return events[0] if not events.is_empty() else null


static func action_events(action: StringName, device: Device = Device.ANY) -> Array[InputEvent]:
	var events: Array[InputEvent] = []
	if InputMap.has_action(action):
		for event in InputMap.action_get_events(action):
			if device == Device.ANY or device_of(event) == device:
				events.append(event)
	return events


static func rebind(action: StringName, event: InputEvent) -> StringName:
	var binding := normalised(event)
	if binding == null or not InputMap.has_action(action) or not action in remappable_actions():
		return &""
	var device := device_of(binding)
	var events := action_events(action, device)
	var previous: InputEvent = events.pop_front() if not events.is_empty() else null
	if same_input(binding, previous):
		return &""
	var owner := find_owner(binding, action)
	if owner != &"":
		var displaced := action_events(owner, device)
		for index in displaced.size():
			if same_input(displaced[index], binding):
				displaced.remove_at(index)
				if previous != null:
					displaced.insert(index, previous)
				break
		_replace_device_events(owner, device, displaced)
	for index in range(events.size() - 1, -1, -1):
		if same_input(events[index], binding):
			events.remove_at(index)
	events.push_front(binding)
	_replace_device_events(action, device, events)
	return owner


static func find_owner(event: InputEvent, ignored: StringName = &"") -> StringName:
	for action in remappable_actions():
		if action == ignored:
			continue
		for existing in action_events(action, device_of(event)):
			if same_input(existing, event):
				return action
	return &""


static func same_input(first: InputEvent, second: InputEvent) -> bool:
	if first is InputEventKey and second is InputEventKey:
		return _physical(first) == _physical(second)
	if first is InputEventMouseButton and second is InputEventMouseButton:
		return first.button_index == second.button_index
	if first is InputEventJoypadButton and second is InputEventJoypadButton:
		return first.button_index == second.button_index
	if first is InputEventJoypadMotion and second is InputEventJoypadMotion:
		# Direction matters: up and down are the same axis, opposite signs.
		return first.axis == second.axis and signf(first.axis_value) == signf(second.axis_value)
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
	if event is InputEventJoypadButton:
		var pad := InputEventJoypadButton.new()
		pad.device = -1
		pad.button_index = event.button_index
		return pad
	if event is InputEventJoypadMotion:
		var axis := InputEventJoypadMotion.new()
		axis.device = -1
		axis.axis = event.axis
		axis.axis_value = signf(event.axis_value)
		return axis
	return null


## Above this deflection a gamepad axis counts as pressed, so a trigger or a
## stick direction can be captured as a discrete binding.
const AXIS_PRESS_THRESHOLD: float = 0.6


static func is_bindable(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo and _physical(event) != KEY_ESCAPE \
			and _physical(event) != KEY_NONE
	if event is InputEventJoypadButton:
		return event.pressed
	if event is InputEventJoypadMotion:
		return absf(event.axis_value) >= AXIS_PRESS_THRESHOLD
	return event is InputEventMouseButton and event.pressed \
		and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE,
			MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]


static func key_label(action: StringName) -> String:
	var event := primary_event(action)
	return describe(event) if event != null else "—"


static func prompt_label(action: StringName) -> String:
	var event := primary_event(action)
	if event == null:
		event = primary_event(action, Device.GAMEPAD)
	return describe(event) if event != null else "—"


## Keep keyboard/mouse prompts preferred, with a fallback for pad-only actions.
static func format_prompt(template: String) -> String:
	var result := template
	for action: StringName in InputMap.get_actions():
		var token := "{%s}" % action
		if result.contains(token):
			result = result.replace(token, prompt_label(action))
	return result


static func describe(event: InputEvent) -> String:
	if event is InputEventKey:
		var physical := _physical(event)
		# Mobile and headless display servers do not translate keyboard layouts.
		var label := KEY_NONE if DisplayServer.get_name() == "headless" or OS.has_feature("mobile") \
			else DisplayServer.keyboard_get_label_from_physical(physical)
		return OS.get_keycode_string(label if label != KEY_NONE else physical)
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT: return "Clic gauche"
			MOUSE_BUTTON_RIGHT: return "Clic droit"
			MOUSE_BUTTON_MIDDLE: return "Clic molette"
			MOUSE_BUTTON_XBUTTON1: return "Souris 4"
			MOUSE_BUTTON_XBUTTON2: return "Souris 5"
			MOUSE_BUTTON_WHEEL_UP: return "Molette haut"
			MOUSE_BUTTON_WHEEL_DOWN: return "Molette bas"
		return "—"
	if event is InputEventJoypadButton:
		return JOYPAD_BUTTON_LABELS.get(event.button_index, "Manette %d" % event.button_index)
	if event is InputEventJoypadMotion:
		var side := "+" if event.axis_value > 0.0 else "-"
		return "%s %s" % [JOYPAD_AXIS_LABELS.get(event.axis, "Axe %d" % event.axis), side]
	return "—"


const JOYPAD_BUTTON_LABELS: Dictionary[int, String] = {
	JOY_BUTTON_A: "A / Croix", JOY_BUTTON_B: "B / Rond", JOY_BUTTON_X: "X / Carré",
	JOY_BUTTON_Y: "Y / Triangle", JOY_BUTTON_BACK: "Select", JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "Clic stick G", JOY_BUTTON_RIGHT_STICK: "Clic stick D",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "Croix haut", JOY_BUTTON_DPAD_DOWN: "Croix bas",
	JOY_BUTTON_DPAD_LEFT: "Croix gauche", JOY_BUTTON_DPAD_RIGHT: "Croix droite",
}
const JOYPAD_AXIS_LABELS: Dictionary[int, String] = {
	JOY_AXIS_TRIGGER_RIGHT: "Gâchette droite", JOY_AXIS_TRIGGER_LEFT: "Gâchette gauche",
	JOY_AXIS_RIGHT_X: "Stick droit X", JOY_AXIS_RIGHT_Y: "Stick droit Y",
	JOY_AXIS_LEFT_X: "Stick gauche X", JOY_AXIS_LEFT_Y: "Stick gauche Y",
}


static func to_data(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		return {"key": int(_physical(event))}
	if event is InputEventMouseButton:
		return {"mouse": int(event.button_index)}
	if event is InputEventJoypadButton:
		return {"pad_button": int(event.button_index)}
	if event is InputEventJoypadMotion:
		return {"pad_axis": int(event.axis), "pad_value": snappedf(event.axis_value, 0.01)}
	return {}


static func to_data_list(events: Array[InputEvent]) -> Array:
	var stored: Array = []
	for event in events:
		var data := to_data(event)
		if not data.is_empty():
			stored.append(data)
	return stored


static func from_data_list(data: Variant) -> Array[InputEvent]:
	var events: Array[InputEvent] = []
	if not data is Array:
		return events
	for entry in data:
		var event := from_data(entry)
		if event != null:
			events.append(event)
	return events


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
	if (data.get("pad_button") is int or data.get("pad_button") is float) \
			and int(data.pad_button) in range(JOY_BUTTON_MAX):
		var pad := InputEventJoypadButton.new()
		pad.device = -1
		pad.button_index = int(data.pad_button) as JoyButton
		return pad
	if (data.get("pad_axis") is int or data.get("pad_axis") is float) \
			and int(data.pad_axis) in range(JOY_AXIS_MAX):
		var value: Variant = data.get("pad_value", 1.0)
		if not (value is int or value is float) or is_zero_approx(float(value)):
			return null
		var axis := InputEventJoypadMotion.new()
		axis.device = -1
		axis.axis = int(data.pad_axis) as JoyAxis
		axis.axis_value = signf(float(value))
		return axis
	return null


static func capture_defaults() -> Dictionary:
	return capture_custom({})


static func capture_custom(defaults: Dictionary) -> Dictionary:
	var captured := {}
	for device: Device in DEVICE_KEYS:
		var overrides := {}
		for action in remappable_actions():
			var data := to_data_list(action_events(action, device))
			if data != defaults.get(DEVICE_KEYS[device], {}).get(String(action), []):
				overrides[String(action)] = data
		captured[DEVICE_KEYS[device]] = overrides
	return captured


static func apply_custom(custom: Variant) -> void:
	if not custom is Dictionary:
		return
	for device: Device in DEVICE_KEYS:
		var overrides: Variant = custom.get(DEVICE_KEYS[device], {})
		if not overrides is Dictionary:
			continue
		for action in remappable_actions():
			if not InputMap.has_action(action):
				continue
			var stored: Variant = overrides.get(String(action))
			if not stored is Array:
				continue
			var events := _decode_device(stored, device)
			if stored.is_empty() or not events.is_empty():
				_replace_device_events(action, device, events)
		_remove_inventory_conflicts(overrides, device)


# Existing preferences predate inventory defaults. Preserve gameplay bindings;
# explicit inventory shortcuts precede new defaults, without duplicating inputs.
static func _remove_inventory_conflicts(overrides: Dictionary, device: Device) -> void:
	var inventory_actions: Array[StringName] = INVENTORY_ACTIONS + QUICKBAR_ACTIONS
	var claimed: Array[InputEvent] = []
	for action in remappable_actions():
		if action not in inventory_actions:
			claimed.append_array(action_events(action, device))
	var ordered: Array[StringName] = []
	for action in inventory_actions:
		if overrides.has(String(action)):
			ordered.append(action)
	for action in inventory_actions:
		if action not in ordered:
			ordered.append(action)
	for action in ordered:
		var events := action_events(action, device)
		var remaining := events.filter(func(candidate: InputEvent) -> bool:
			return not claimed.any(func(event: InputEvent) -> bool: return same_input(event, candidate)))
		# Recover the shipped V2 duplicate only when the old Select binding
		# actually conflicts. A deliberate custom swap or unbind stays intact.
		if action == &"toggle_inventory" and device == Device.GAMEPAD \
				and remaining.is_empty() and events.size() == 1 \
				and events[0] is InputEventJoypadButton \
				and events[0].button_index == JOY_BUTTON_BACK:
			var replacement := InputEventJoypadButton.new()
			replacement.device = -1
			replacement.button_index = JOY_BUTTON_DPAD_DOWN
			if not claimed.any(func(event: InputEvent) -> bool: return same_input(event, replacement)) \
					and find_owner(replacement, action) == &"":
				remaining.append(replacement)
		if remaining != events:
			_replace_device_events(action, device, remaining)
		claimed.append_array(remaining)


static func migrate_v1(custom: Variant) -> Dictionary:
	var migrated := {}
	if not custom is Dictionary:
		return migrated
	for device: Device in DEVICE_KEYS:
		migrated[DEVICE_KEYS[device]] = _migrate_device(custom, device)
	return migrated


static func _migrate_device(legacy: Dictionary, device: Device) -> Dictionary:
	var overrides := {}
	var claimed: Array[InputEvent] = []
	for action in remappable_actions():
		var events := _decode_device(legacy.get(String(action)), device)
		# V1 replaced the entire action, so absence of a device is not an explicit unbind.
		if not events.is_empty():
			overrides[String(action)] = to_data_list(events)
			claimed.append_array(events)
	# A recovered default must not also trigger someone else's explicit binding.
	for action in remappable_actions():
		if overrides.has(String(action)):
			continue
		var defaults := action_events(action, device)
		var remaining := defaults.filter(func(candidate: InputEvent) -> bool:
			return not claimed.any(func(event: InputEvent) -> bool: return same_input(event, candidate)))
		if remaining.size() != defaults.size():
			overrides[String(action)] = to_data_list(remaining)
	return overrides


static func _decode_device(stored: Variant, device: Device) -> Array[InputEvent]:
	return from_data_list(stored).filter(func(event: InputEvent) -> bool: return device_of(event) == device)


static func _replace_device_events(action: StringName, device: Device, events: Array[InputEvent]) -> void:
	for current in action_events(action, device):
		InputMap.action_erase_event(action, current)
	for event in events:
		InputMap.action_add_event(action, event)


static func restore_device_defaults(defaults: Dictionary, device: Device) -> void:
	for action in remappable_actions():
		if InputMap.has_action(action):
			_replace_device_events(action, device,
				_decode_device(defaults[DEVICE_KEYS[device]].get(String(action), []), device))


static func restore_defaults() -> void:
	InputMap.load_from_project_settings()


static func _physical(event: InputEventKey) -> Key:
	return event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
