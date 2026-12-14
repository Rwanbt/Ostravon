class_name InventoryRadial
extends Control

# Visual representation of the same nine quickbar cells. The radial keeps its
# own preview index per cell: nothing is written to the quickbar or equipped
# until the opening button is released. The world keeps running; only look and
# combat input are swallowed while the ring is open.

const Palette = preload("res://ui/inventory/inventory_theme.gd")
const Icons = preload("res://ui/inventory/inventory_icon.gd")

const SEGMENTS: int = 9
const SEGMENT_ANGLE := TAU / float(SEGMENTS)
const SEGMENT_GAP := deg_to_rad(1.8)
const CENTER_DEADZONE_PIXELS := 14.0
const MAX_MOUSE_STEP := 28.0
const MAX_MOUSE_VECTOR := 400.0
const STICK_HYSTERESIS := deg_to_rad(6.0)
const OPEN_SECONDS := 0.07
const CLOSE_SECONDS := 0.06
const OPEN_ACTION: StringName = &"radial_open"
const CANCEL_ACTION: StringName = &"radial_cancel"
const NEXT_ACTION: StringName = &"radial_next"
const PREVIOUS_ACTION: StringName = &"radial_previous"
const SLOT_ACTIONS: Array[StringName] = [
	&"weapon_slot_1", &"weapon_slot_2", &"weapon_slot_3",
	&"inventory_quickbar_1", &"inventory_quickbar_2", &"inventory_quickbar_3",
	&"inventory_quickbar_4", &"inventory_quickbar_5", &"inventory_quickbar_6",
]

var _overlay: Node
var _controls: LocalFpsInput
var _pause: PauseMenu
var _lab_hud: Node
var _gamepad: GamepadSettings
var _icons := Icons.new()

var _icons_nodes: Array[TextureRect] = []
var _count_labels: Array[Label] = []
var _position_labels: Array[Label] = []
var _quantity_labels: Array[Label] = []
var _center_label: Label
var _name_label: Label
var _previous_label: Label
var _next_label: Label
var _hint_label: Label
var _footer: VBoxContainer

var _open := false
var _target := -1
var _preview: Array[int] = []
var _snapshot: Array = []
var _selection_moved := false
var _device := "mouse"
var _mouse_vector := Vector2.ZERO
var _stick_deadzone := 0.24
var _outer_radius := 180.0
var _inner_radius := 82.0
var _icon_radius := 130.0
var _icon_size := 48.0
var _center := Vector2.ZERO
var _tween: Tween


func configure(overlay: Node, controls: LocalFpsInput, pause: PauseMenu) -> Error:
	if overlay == null or controls == null:
		return ERR_INVALID_PARAMETER
	_overlay = overlay
	_controls = controls
	_pause = pause
	var lab: Node = _overlay.get_parent()
	if lab != null:
		_lab_hud = lab.get_node_or_null("Hud")
	var preferences := get_node_or_null("/root/Preferences") as PlayerPreferences
	if preferences != null:
		_gamepad = preferences.gamepad
		_stick_deadzone = maxf(0.18, float(_gamepad.get_value(&"deadzone_inner")))
	_build()
	visible = false
	set_process(false)
	set_process_input(true)
	resized.connect(_layout)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	var player: Node = null
	var weapon: Node = _overlay.get("_weapon")
	if weapon != null:
		player = weapon.get("player")
	if player != null and player.has_signal("respawned"):
		player.respawned.connect(cancel)
	_layout.call_deferred()
	return OK


# --- Lifecycle --------------------------------------------------------------

func is_open() -> bool:
	return _open


func cancel() -> void:
	if _open:
		_close()


func _input(event: InputEvent) -> void:
	if not _open:
		if event.is_action_pressed(OPEN_ACTION, false, true) and _overlay.radial_can_open():
			_open_from(event)
			get_viewport().set_input_as_handled()
		return

	if event.is_action_released(OPEN_ACTION):
		_validate()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(CANCEL_ACTION, false, true):
		_close()
		get_viewport().set_input_as_handled()
		return
	# These UIs must win: cancel the radial, then let the event reach them.
	if event.is_action_pressed(&"toggle_inventory", false, true) \
			or event.is_action_pressed(&"toggle_crafting", false, true) \
			or event.is_action_pressed(&"pause", false, true):
		_close()
		return
	if event.is_action_pressed(NEXT_ACTION, false, true):
		_scroll(1)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(PREVIOUS_ACTION, false, true):
		_scroll(-1)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		_device = "mouse"
		var motion := event as InputEventMouseMotion
		# Viewport stretch can rescale relative motion; only the direction and a
		# bounded step matter, and the magnitude must never explode.
		_mouse_vector = (_mouse_vector + motion.relative.limit_length(MAX_MOUSE_STEP)) \
			.limit_length(MAX_MOUSE_VECTOR)
		if _update_target(_mouse_vector, false):
			_refresh()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		# Consume every mouse button so fire/melee cannot leak while previewing.
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"fire", false, true) \
			or event.is_action_pressed(&"melee", false, true) \
			or event.is_action_pressed(&"interact", false, true) \
			or event.is_action_pressed(&"aim", false, true) \
			or event.is_action_pressed(&"reload", false, true):
		get_viewport().set_input_as_handled()
		return
	for action: StringName in SLOT_ACTIONS:
		if event.is_action_pressed(action, false, true):
			get_viewport().set_input_as_handled()
			return


func _process(_delta: float) -> void:
	if not _open:
		return
	if (_pause != null and _pause.is_open()) or not _controls.is_captured() \
			or bool(_overlay.get("_overlay").visible):
		_close()
		return
	if InputMap.has_action(&"look_left"):
		var stick := Vector2(
			Input.get_action_raw_strength(&"look_right") - Input.get_action_raw_strength(&"look_left"),
			Input.get_action_raw_strength(&"look_down") - Input.get_action_raw_strength(&"look_up"))
		if stick.length() >= _stick_deadzone:
			var was_mouse := _device != "gamepad"
			_device = "gamepad"
			var changed := _update_target(stick, true)
			if changed or was_mouse:
				_refresh()


func _open_from(event: InputEvent) -> void:
	_device = "gamepad" if event is InputEventJoypadButton else "mouse"
	_snapshot = _overlay.radial_snapshot()
	_preview.clear()
	for index in range(SEGMENTS):
		_preview.append(int(_snapshot[index]["selected"]))
	var equipped := int(_overlay.radial_equipped_slot())
	_target = equipped
	_mouse_vector = _direction_for(equipped) * 40.0 if equipped >= 0 else Vector2.ZERO
	_selection_moved = false
	_open = true
	visible = true
	set_process(true)
	_set_hud_suspended(true)
	_set_lab_hud_visible(false)
	modulate.a = 0.0
	scale = Vector2(0.94, 0.94)
	pivot_offset = size * 0.5
	if _tween != null and _tween.is_running():
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, OPEN_SECONDS)
	_tween.tween_property(self, "scale", Vector2.ONE, OPEN_SECONDS)
	_controls.set_look_suspended(true)
	_refresh()


func _close() -> void:
	if not _open:
		return
	_open = false
	_selection_moved = false
	set_process(false)
	_controls.set_look_suspended(false)
	_restore_hud()
	_set_lab_hud_visible(true)
	if _tween != null and _tween.is_running():
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 0.0, CLOSE_SECONDS)
	_tween.tween_property(self, "scale", Vector2(0.96, 0.96), CLOSE_SECONDS)
	_tween.chain().tween_callback(func() -> void: visible = false)


func _set_hud_suspended(suspended: bool) -> void:
	var hud: Node = _overlay.get("_hud")
	if hud != null and hud.has_method("set_suspended"):
		hud.call("set_suspended", suspended)


func _set_lab_hud_visible(value: bool) -> void:
	if _lab_hud != null:
		_lab_hud.set("visible", value)


func _restore_hud() -> void:
	# The inventory or pause may have taken ownership of the HUD while the ring
	# was open; never re-show it underneath them.
	var panel: Control = _overlay.get("_overlay")
	if panel != null and panel.visible:
		return
	if _pause != null and _pause.is_open():
		return
	_set_hud_suspended(false)


func _validate() -> void:
	if not _selection_moved:
		_close()
		return
	if _target < 0:
		_overlay.radial_free_hands()
	else:
		_overlay.radial_commit(_target, _preview[_target])
	_close()


func _on_joy_connection_changed(_device_id: int, connected: bool) -> void:
	if not connected and _open:
		_close()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _open:
		_close()


# --- Targeting and scrolling ------------------------------------------------

func _update_target(vector: Vector2, stick: bool) -> bool:
	var threshold := _stick_deadzone if stick else CENTER_DEADZONE_PIXELS
	var next := -1
	if vector.length() >= threshold:
		var angle := atan2(vector.x, -vector.y)
		next = posmod(int(round(angle / SEGMENT_ANGLE)), SEGMENTS)
		# Keep the current segment until the aim clearly crosses its boundary.
		if _target >= 0 and next != _target:
			var current_center := float(_target) * SEGMENT_ANGLE
			var delta := wrapf(angle - current_center, -PI, PI)
			if absf(delta) < SEGMENT_ANGLE * 0.5 + STICK_HYSTERESIS:
				next = _target
	if next == _target:
		return false
	_target = next
	_selection_moved = true
	queue_redraw()
	return true


func _scroll(delta: int) -> void:
	if _target < 0:
		return
	var count := int(_snapshot[_target]["count"])
	if count <= 1:
		return
	_preview[_target] = posmod(_preview[_target] + delta, count)
	_selection_moved = true
	_refresh()


func _direction_for(index: int) -> Vector2:
	if index < 0:
		return Vector2.ZERO
	var angle := float(index) * SEGMENT_ANGLE
	return Vector2(sin(angle), -cos(angle))


# --- Presentation -----------------------------------------------------------

func _refresh() -> void:
	_snapshot = _overlay.radial_snapshot()
	if _snapshot.is_empty():
		return
	if _preview.is_empty():
		for index in range(SEGMENTS):
			_preview.append(int(_snapshot[index]["selected"]))
	for index in range(SEGMENTS):
		var entries: Array = _snapshot[index]["entries"]
		var count := entries.size()
		var position := clampi(_preview[index], 0, maxi(0, count - 1))
		_preview[index] = position
		_icons_nodes[index].texture = null
		_count_labels[index].text = ""
		_position_labels[index].text = ""
		if count == 0:
			continue
		var entry: Dictionary = entries[position]
		_icons_nodes[index].texture = _icons.texture(str(entry["icon"]))
		_icons_nodes[index].modulate = Palette.ACCENT if bool(entry["equipped"]) else Color.WHITE
		_count_labels[index].text = str(count) if count > 1 else ""
		_position_labels[index].text = "%d/%d" % [position + 1, count] if count > 1 else ""
		var quantity := int(entry.get("quantity", 0))
		_quantity_labels[index].text = "×%d" % quantity if quantity > 1 else ""
	_update_footer()
	queue_redraw()


func _update_footer() -> void:
	if _target < 0:
		_name_label.text = "MAINS LIBRES"
		_previous_label.text = ""
		_next_label.text = ""
	else:
		var entries: Array = _snapshot[_target]["entries"]
		var count := entries.size()
		if count == 0:
			_name_label.text = "CASE VIDE · %d" % (_target + 1)
			_previous_label.text = ""
			_next_label.text = ""
		else:
			var position := _preview[_target]
			var entry: Dictionary = entries[position]
			var quantity := int(entry.get("quantity", 0))
			var suffix := "  ·  ×%d" % quantity if quantity > 1 else ""
			_name_label.text = "%s%s  ·  %d/%d" % [entry["name"], suffix, position + 1, count]
			_previous_label.text = entries[posmod(position - 1, count)]["name"] if count > 1 else ""
			_next_label.text = entries[posmod(position + 1, count)]["name"] if count > 1 else ""
	_hint_label.text = _hint_text()


func _hint_text() -> String:
	if _device == "gamepad":
		return "Croix ← / → : objet    Relâcher LB : équiper    B / Rond : annuler"
	return "Molette bas / haut : objet    Relâcher molette : équiper    Échap : annuler"


func _build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for index in range(SEGMENTS):
		var icon := TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)
		var count := Label.new()
		count.add_theme_font_size_override("font_size", 10)
		count.add_theme_color_override("font_color", Palette.ACCENT)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		count.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		count.offset_right = -1
		count.offset_top = 0
		icon.add_child(count)
		var position := Label.new()
		position.add_theme_font_size_override("font_size", 9)
		position.add_theme_color_override("font_color", Palette.MUTED)
		position.mouse_filter = Control.MOUSE_FILTER_IGNORE
		position.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		position.offset_left = 2
		position.offset_bottom = 0
		icon.add_child(position)
		var quantity := Label.new()
		quantity.add_theme_font_size_override("font_size", 9)
		quantity.add_theme_color_override("font_color", Palette.TEXT)
		quantity.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		quantity.mouse_filter = Control.MOUSE_FILTER_IGNORE
		quantity.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		quantity.offset_right = -2
		quantity.offset_bottom = 0
		icon.add_child(quantity)
		_icons_nodes.append(icon)
		_count_labels.append(count)
		_position_labels.append(position)
		_quantity_labels.append(quantity)
	_center_label = Label.new()
	_center_label.text = "MAINS\nLIBRES"
	_center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_center_label.add_theme_color_override("font_color", Palette.TEXT)
	_center_label.add_theme_font_size_override("font_size", 13)
	_center_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center_label)
	_footer = VBoxContainer.new()
	_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer.add_theme_constant_override("separation", 2)
	add_child(_footer)
	_name_label = Label.new()
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_size_override("font_size", 18)
	_name_label.add_theme_color_override("font_color", Palette.TEXT)
	_footer.add_child(_name_label)
	var neighbours := HBoxContainer.new()
	neighbours.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer.add_child(neighbours)
	_previous_label = Label.new()
	_previous_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_previous_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_previous_label.add_theme_font_size_override("font_size", 10)
	_previous_label.add_theme_color_override("font_color", Palette.MUTED)
	neighbours.add_child(_previous_label)
	_next_label = Label.new()
	_next_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_next_label.add_theme_font_size_override("font_size", 10)
	_next_label.add_theme_color_override("font_color", Palette.MUTED)
	neighbours.add_child(_next_label)
	_hint_label = Label.new()
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override("font_size", 10)
	_hint_label.add_theme_color_override("font_color", Palette.MUTED)
	_footer.add_child(_hint_label)


func _layout() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	_center = size * 0.5
	var extent := minf(size.x, size.y)
	_outer_radius = maxf(120.0, extent * 0.37)
	_inner_radius = _outer_radius * 0.46
	_icon_radius = (_outer_radius + _inner_radius) * 0.5
	_icon_size = clampf(extent * 0.068, 32.0, 58.0)
	pivot_offset = _center
	for index in range(SEGMENTS):
		var direction := _direction_for(index)
		var icon := _icons_nodes[index]
		icon.size = Vector2(_icon_size, _icon_size)
		icon.position = _center + direction * _icon_radius - icon.size * 0.5
	_center_label.size = Vector2(_inner_radius * 1.5, _inner_radius * 1.2)
	_center_label.position = _center - _center_label.size * 0.5
	_center_label.add_theme_font_size_override("font_size",
		int(clampf(_inner_radius * 0.20, 11.0, 17.0)))
	_footer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_footer.offset_left = 70
	_footer.offset_right = -70
	_footer.offset_top = -110
	_footer.offset_bottom = -20
	queue_redraw()


func _draw() -> void:
	if not _open or _snapshot.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.016, 0.028, 0.034, 0.52))
	for index in range(SEGMENTS):
		var entries: Array = _snapshot[index]["entries"]
		var start := -PI * 0.5 + float(index) * SEGMENT_ANGLE \
			- SEGMENT_ANGLE * 0.5 + SEGMENT_GAP
		var end := start + SEGMENT_ANGLE - SEGMENT_GAP * 2.0
		var fill := Color(Palette.SURFACE_EMPTY.r, Palette.SURFACE_EMPTY.g,
			Palette.SURFACE_EMPTY.b, 0.20)
		if not entries.is_empty():
			fill = Color(Palette.SURFACE.r, Palette.SURFACE.g, Palette.SURFACE.b, 0.48)
		if index == _target:
			fill = Color(Palette.ACCENT.r, Palette.ACCENT.g, Palette.ACCENT.b, 0.28)
		_draw_wedge(start, end, fill)
		if _segment_has_equipped(index):
			draw_arc(_center, _outer_radius - 3.0, start, end, 18,
				Color(Palette.ACCENT.r, Palette.ACCENT.g, Palette.ACCENT.b, 0.75), 2.0)
		if index == _target:
			draw_arc(_center, _outer_radius - 1.0, start, end, 18, Palette.ACCENT, 3.0)
	draw_circle(_center, _inner_radius * 0.82,
		Color(Palette.SURFACE_ACTIVE.r, Palette.SURFACE_ACTIVE.g,
			Palette.SURFACE_ACTIVE.b, 0.62))
	draw_arc(_center, _inner_radius * 0.82, 0.0, TAU, 40,
		Palette.ACCENT if _target < 0 else Palette.BORDER, 3.0 if _target < 0 else 1.0)


func _draw_wedge(start: float, end: float, color: Color) -> void:
	var points := PackedVector2Array()
	var steps := 12
	for step in range(steps + 1):
		var angle := lerpf(start, end, float(step) / float(steps))
		points.append(_center + Vector2(cos(angle), sin(angle)) * _outer_radius)
	for step in range(steps + 1):
		var angle := lerpf(end, start, float(step) / float(steps))
		points.append(_center + Vector2(cos(angle), sin(angle)) * _inner_radius)
	draw_colored_polygon(points, color)


func _segment_has_equipped(index: int) -> bool:
	for entry: Dictionary in _snapshot[index]["entries"]:
		if bool(entry.get("equipped", false)):
			return true
	return false
