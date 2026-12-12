class_name MenuFocus
extends RefCounted

## Shared focus wiring for the player-facing menus.
##
## Godot's default ui_accept and ui_cancel actions only carry keyboard events,
## so every menu installs the gamepad A/B buttons at runtime. project.godot
## stays untouched: it remains the shared source for the game actions.
##
## The helpers also cover the repeated menu contracts: seed the initial focus,
## restore it after a modal, and stop D-pad focus from escaping under a modal.

const JOY_ACCEPT := JOY_BUTTON_A
const JOY_CANCEL := JOY_BUTTON_B


## Adds the gamepad buttons to the engine UI actions when they are missing.
## Idempotent, so any screen can call it from _ready().
static func install_gamepad_ui_actions() -> void:
	_ensure_button(&"ui_accept", JOY_ACCEPT)
	_ensure_button(&"ui_cancel", JOY_CANCEL)


static func _ensure_button(action: StringName, button: JoyButton) -> void:
	if not InputMap.has_action(action):
		return
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == button:
			return
	var event := InputEventJoypadButton.new()
	event.device = -1
	event.button_index = button
	InputMap.action_add_event(action, event)


## True for a B press (or Escape) that a screen should treat as "back".
static func is_back_event(event: InputEvent) -> bool:
	return event.is_action_pressed(&"ui_cancel") and not event.is_echo()


## A control the focus can land on: visible, enabled and focusable.
static func is_focusable(control: Control) -> bool:
	if control == null or not is_instance_valid(control):
		return false
	if control.focus_mode == Control.FOCUS_NONE or not control.is_visible_in_tree():
		return false
	if control is BaseButton and (control as BaseButton).disabled:
		return false
	if control is LineEdit and not (control as LineEdit).editable:
		return false
	return true


## First focusable control under root, in scene order.
static func first_focusable(root: Node) -> Control:
	if root is Control and is_focusable(root as Control):
		return root as Control
	for child in root.get_children():
		var found := first_focusable(child)
		if found != null:
			return found
	return null


## Gives the focus to the first focusable control under root.
static func focus_first(root: Node) -> Control:
	var control := first_focusable(root)
	if control != null:
		control.grab_focus()
	return control


## Restores a remembered control, or the first focusable one as a fallback.
static func restore(control: Control, fallback: Node) -> Control:
	if is_focusable(control):
		control.grab_focus()
		return control
	return focus_first(fallback)


## Removes focus from a background subtree while a modal owns the screen and
## returns the previous modes, so the caller can restore them when it closes.
## [param skip] and its own subtree keep their modes: a keyboard nested in the
## suspended screen still needs its keys in the focus graph.
static func suspend_focus(root: Node, skip: Node = null) -> Dictionary[Control, int]:
	var saved: Dictionary[Control, int] = {}
	_collect_focus_modes(root, saved, skip)
	return saved


static func _collect_focus_modes(node: Node, saved: Dictionary[Control, int],
		skip: Node) -> void:
	if node == skip:
		return
	if node is Control:
		var control := node as Control
		if control.focus_mode != Control.FOCUS_NONE:
			saved[control] = control.focus_mode
			control.focus_mode = Control.FOCUS_NONE
	# Internal children (SpinBoxLineEdit, OptionButton popup) are focusable too:
	# a modal that skips them lets the D-pad escape to a background editor.
	for child in node.get_children(true):
		_collect_focus_modes(child, saved, skip)


## Puts every suspended control back into the focus graph.
static func restore_focus_modes(saved: Dictionary[Control, int]) -> void:
	for control in saved:
		if is_instance_valid(control):
			control.focus_mode = saved[control]


## True when the current focus belongs to the given scope.
static func owns_focus(scope: Node, focus: Control) -> bool:
	return focus != null and is_instance_valid(focus) \
		and (focus == scope or scope.is_ancestor_of(focus))
