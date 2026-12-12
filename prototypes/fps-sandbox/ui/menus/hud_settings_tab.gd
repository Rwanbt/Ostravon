extends Control

const MODEL := preload("res://systems/settings/hud_preferences.gd")
const PREVIEW_SIZE := Vector2i(960, 540)
const RETICLE := preload("res://ui/crosshair_renderer.gd")
const BACKDROP := "res://ui/design_system/assets/industrial_scene.svg"

var preferences: PlayerPreferences
var _profile := MODEL.defaults()
var _selected := "health"
var _select: OptionButton
var _visible_toggle: CheckButton
var _master_toggle: CheckButton
var _rotation_toggle: CheckButton
var _shape_choice: OptionButton
var _saved_profiles: OptionButton
var _profile_name: LineEdit
var _share_code: LineEdit
var _profile_status: Label
var _load_button: Button
var _delete_button: Button
var _confirmation: ConfirmationDialog
var _pending_profile_action: Callable
var _keyboard: OnScreenKeyboard
var _sliders: Dictionary[String, HSlider] = {}
var _values: Dictionary[String, Label] = {}
var _preview: TextureRect
var _preview_hud: PlayerHud
var _dragging := false
var _layout: BoxContainer
var _editor: ScrollContainer
var _preview_column: VBoxContainer
var _selection_outline: Control
var _reticle_reference: Control


func _ready() -> void:
	if preferences != null:
		_profile = preferences.hud_profile()
		preferences.changed.connect(_on_preferences_changed)
	_layout = BoxContainer.new()
	_layout.add_theme_constant_override(&"separation", 18)
	add_child(_layout)
	_layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_editor = ScrollContainer.new()
	_editor.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_editor.follow_focus = true
	_editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_layout.add_child(_editor)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override(&"separation", 10)
	_editor.add_child(rows)
	_preview_column = VBoxContainer.new()
	_preview_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_layout.add_child(_preview_column)
	_caption(_preview_column, "APERÇU INTERACTIF · VALEURS ILLUSTRATIVES")
	_build_selector(_preview_column)
	_build_preview(_preview_column)
	var help := _caption(_preview_column, "Glissez l’élément sélectionné dans l’aperçu, ou réglez précisément ses coordonnées.")
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_elements(rows)
	_build_global(rows)
	_build_minimap(rows)
	_build_profiles(rows)
	var reset := Button.new()
	reset.text = "Rétablir tout l’ATH"
	reset.pressed.connect(func(): _commit(MODEL.defaults()))
	rows.add_child(reset)
	resized.connect(_update_layout)
	_update_layout()
	_sync()


func _update_layout() -> void:
	var narrow := size.x < 740.0
	_layout.vertical = narrow
	if narrow:
		_layout.move_child(_preview_column, 0)
		_editor.custom_minimum_size = Vector2.ZERO
		_preview_column.custom_minimum_size = Vector2.ZERO
		_preview_column.size_flags_vertical = Control.SIZE_FILL
		_preview.custom_minimum_size.y = 126.0 if size.y < 440.0 else 180.0
		_preview.size_flags_vertical = Control.SIZE_FILL
	else:
		_layout.move_child(_editor, 0)
		_editor.custom_minimum_size.x = minf(390.0, size.x * 0.44)
		_editor.size_flags_horizontal = Control.SIZE_FILL
		_preview_column.custom_minimum_size.x = 280.0
		_preview_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_preview.custom_minimum_size.y = 220.0
		_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_schedule_outline()


func _build_selector(rows: VBoxContainer) -> void:
	_select = OptionButton.new()
	_select.name = "HudElementSelector"
	for key: String in MODEL.ELEMENTS:
		_select.add_item(MODEL.ELEMENTS[key][0])
		_select.set_item_metadata(_select.item_count - 1, key)
	_select.item_selected.connect(func(index: int):
		_selected = _select.get_item_metadata(index)
		_sync())
	rows.add_child(_select)


func _build_preview(rows: VBoxContainer) -> void:
	var viewport := SubViewport.new()
	viewport.size = PREVIEW_SIZE
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)
	var background := TextureRect.new()
	background.texture = load(BACKDROP) as Texture2D
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	viewport.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reticle_reference = Control.new()
	_reticle_reference.mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport.add_child(_reticle_reference)
	_reticle_reference.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reticle_reference.draw.connect(_draw_reticle_reference)
	_preview_hud = PlayerHud.new()
	_preview_hud.preview_mode = true
	viewport.add_child(_preview_hud)
	_preview = TextureRect.new()
	_preview.name = "HudPreview"
	_preview.texture = viewport.get_texture()
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.custom_minimum_size.y = 230.0
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_preview.gui_input.connect(_preview_input)
	rows.add_child(_preview)
	_selection_outline = Control.new()
	_selection_outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.add_child(_selection_outline)
	_selection_outline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_selection_outline.draw.connect(_draw_selection)
	_preview.resized.connect(_schedule_outline)


func _draw_reticle_reference() -> void:
	var profile := preferences.crosshair_profile() if preferences != null else CrosshairPreferences.preset("precision")
	RETICLE.draw_reticle(_reticle_reference, Vector2(PREVIEW_SIZE), Vector2(PREVIEW_SIZE) * 0.5,
		8.0, 1.0, profile)


func _build_global(rows: VBoxContainer) -> void:
	_caption(rows, "02 / GLOBAL")
	_master_toggle = _toggle(rows, "Afficher l’ATH", func(value: bool): _set_global("enabled", value))
	_slider(rows, "Opacité générale", "opacity", 0.0, 1.0, 0.01,
		func(value: float): _set_global("opacity", value))
	_slider(rows, "Taille générale", "scale", MODEL.SCALE_MIN, MODEL.SCALE_MAX, 0.01,
		func(value: float): _set_global("scale", value))


func _build_elements(rows: VBoxContainer) -> void:
	_caption(rows, "01 / ÉLÉMENT SÉLECTIONNÉ")
	_visible_toggle = _toggle(rows, "Afficher cet élément", func(value: bool): _set_element("visible", value))
	_slider(rows, "Opacité", "element_opacity", 0.0, 1.0, 0.01,
		func(value: float): _set_element("opacity", value))
	_slider(rows, "Taille", "element_scale", MODEL.SCALE_MIN, MODEL.SCALE_MAX, 0.01,
		func(value: float): _set_element("scale", value))
	_slider(rows, "Position X", "element_x", 0.0, 1.0, 0.01,
		func(value: float): _set_element("x", value))
	_slider(rows, "Position Y", "element_y", 0.0, 1.0, 0.01,
		func(value: float): _set_element("y", value))
	var reset := Button.new()
	reset.text = "Réinitialiser cet élément"
	reset.pressed.connect(func():
		var profile := _profile.duplicate(true)
		profile["elements"][_selected] = MODEL.defaults()["elements"][_selected]
		_commit(profile))
	rows.add_child(reset)


func _build_minimap(rows: VBoxContainer) -> void:
	_caption(rows, "03 / MINICARTE")
	_shape_choice = OptionButton.new()
	_shape_choice.add_item("Carrée")
	_shape_choice.add_item("Ronde · surface équivalente")
	_shape_choice.item_selected.connect(func(index: int):
		_set_global("map_shape", "circle" if index == 1 else "square"))
	rows.add_child(_shape_choice)
	_slider(rows, "Fond (%)", "map_background", 0.0, 1.0, 0.01,
		func(value: float): _set_global("map_background", value))
	_slider(rows, "Zoom (portée)", "map_range", 15.0, 100.0, 1.0,
		func(value: float): _set_global("map_range", value))
	var zoom := HBoxContainer.new()
	rows.add_child(zoom)
	_profile_button(zoom, "− Dézoomer", func(): _set_global("map_range", _profile["map_range"] + 5.0))
	_profile_button(zoom, "+ Zoomer", func(): _set_global("map_range", _profile["map_range"] - 5.0))
	_rotation_toggle = _toggle(rows, "Orientation selon la caméra",
		func(value: bool): _set_global("map_rotate", value))
	var note := _caption(rows, "Portée faible = zoom fort. Même surface et échelle dans les deux formes. Nord fixe si désactivé.")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _build_profiles(rows: VBoxContainer) -> void:
	_caption(rows, "04 / PROFILS ET PARTAGE")
	_saved_profiles = OptionButton.new()
	_saved_profiles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_child(_saved_profiles)
	var actions := HBoxContainer.new()
	rows.add_child(actions)
	_load_button = _profile_button(actions, "Charger", _load_named_profile)
	_delete_button = _profile_button(actions, "Supprimer", _delete_named_profile)
	_profile_name = LineEdit.new()
	_profile_name.placeholder_text = "Nom du profil"
	_profile_name.max_length = MODEL.MAX_NAME_LENGTH
	rows.add_child(_profile_name)
	_profile_button(rows, "Enregistrer le profil", _save_named_profile)
	_share_code = LineEdit.new()
	_share_code.placeholder_text = "Code de partage OSH1:…"
	_share_code.max_length = MODEL.MAX_SHARE_LENGTH
	rows.add_child(_share_code)
	var sharing := HBoxContainer.new()
	rows.add_child(sharing)
	_profile_button(sharing, "Importer", _import_profile)
	_profile_button(sharing, "Copier", _export_profile)
	_profile_status = _caption(rows, "")
	_profile_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirmation = ConfirmationDialog.new()
	_confirmation.confirmed.connect(func(): _pending_profile_action.call())
	add_child(_confirmation)
	_keyboard = OnScreenKeyboard.new()
	_keyboard.name = "HudOnScreenKeyboard"
	_keyboard.attach_to(self)
	_refresh_saved_profiles()


## A on the profile name or share code opens the pad keyboard, mounted on the
## settings screen so it covers the whole menu. B (or Escape) cancels it before
## the settings menu sees the event: cancelling the text entry never closes the
## page. The physical keyboard keeps the LineEdit path.
func _unhandled_input(event: InputEvent) -> void:
	var field := OnScreenKeyboard.accept_field(self, event, [_profile_name, _share_code])
	if field == null:
		return
	var title := "Nom du profil" if field == _profile_name else "Code de partage"
	_keyboard.open_here(field, OnScreenKeyboard.Layout.TEXT, title)
	get_viewport().set_input_as_handled()


func _profile_button(parent: Container, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _refresh_saved_profiles(select_name: String = "") -> void:
	if _saved_profiles == null:
		return
	if select_name.is_empty() and _saved_profiles.selected >= 0:
		select_name = str(_saved_profiles.get_selected_metadata())
	var names := preferences.hud_profiles().keys() if preferences else []
	names.sort()
	_saved_profiles.clear()
	for name: String in names:
		_saved_profiles.add_item(name)
		_saved_profiles.set_item_metadata(_saved_profiles.item_count - 1, name)
	if names.is_empty():
		_saved_profiles.add_item("Aucun profil enregistré")
	_saved_profiles.select(maxi(0, names.find(select_name)))
	_saved_profiles.disabled = names.is_empty()
	_load_button.disabled = names.is_empty()
	_delete_button.disabled = names.is_empty()


func _save_named_profile() -> void:
	if preferences == null:
		_profile_status.text = "Préférences indisponibles."
		return
	var name := MODEL.sanitize_name(_profile_name.text)
	if name.is_empty():
		_profile_status.text = "Saisissez un nom valide."
		return
	var profiles := preferences.hud_profiles()
	if profiles.has(name):
		_confirm_profile_action("Remplacer « %s » ?" % name, _store_named_profile.bind(name))
	elif profiles.size() >= MODEL.MAX_CUSTOM_PROFILES:
		_profile_status.text = "Limite de 32 profils atteinte."
	else:
		_store_named_profile(name)


func _store_named_profile(name: String) -> void:
	var profiles := preferences.hud_profiles()
	profiles[name] = _profile.duplicate(true)
	preferences.set_hud_profiles(profiles)
	_refresh_saved_profiles(name)
	_profile_status.text = "Profil enregistré."


func _load_named_profile() -> void:
	var name: Variant = _saved_profiles.get_selected_metadata()
	var profiles := preferences.hud_profiles()
	if profiles.has(name):
		_commit(profiles[name])
		_profile_name.text = name
		_profile_status.text = "Profil chargé."


func _delete_named_profile() -> void:
	var name: Variant = _saved_profiles.get_selected_metadata()
	if name is String:
		_confirm_profile_action("Supprimer « %s » ?" % name, _remove_named_profile.bind(name))


func _remove_named_profile(name: String) -> void:
	var profiles := preferences.hud_profiles()
	profiles.erase(name)
	preferences.set_hud_profiles(profiles)
	_profile_status.text = "Profil supprimé ; ATH actif inchangé."


func _confirm_profile_action(message: String, action: Callable) -> void:
	_pending_profile_action = action
	_confirmation.dialog_text = message
	_confirmation.popup_centered()


func _export_profile() -> void:
	_share_code.text = MODEL.encode_share(_profile)
	_share_code.grab_focus()
	_share_code.select_all()
	DisplayServer.clipboard_set(_share_code.text)
	_profile_status.text = "Code de partage copié."


func _import_profile() -> void:
	var imported := MODEL.decode_share(_share_code.text.strip_edges())
	if imported.is_empty():
		_profile_status.text = "Code invalide ; ATH actif inchangé."
		return
	_commit(imported)
	_profile_status.text = "Profil importé. Enregistrez-le pour le conserver."


func _caption(rows: VBoxContainer, title: String) -> Label:
	var label := Label.new()
	label.text = title
	label.theme_type_variation = &"MutedLabel"
	rows.add_child(label)
	return label


func _toggle(rows: VBoxContainer, title: String, action: Callable) -> CheckButton:
	var control := CheckButton.new()
	control.text = title
	control.toggled.connect(action)
	rows.add_child(control)
	return control


func _slider(rows: VBoxContainer, title: String, key: String, minimum: float,
		maximum: float, step: float, action: Callable) -> void:
	var row := HBoxContainer.new()
	rows.add_child(row)
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 130
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.x = 55
	slider.value_changed.connect(action)
	row.add_child(slider)
	var value := Label.new()
	value.theme_type_variation = &"DataLabel"
	value.custom_minimum_size.x = 54
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	_sliders[key] = slider
	_values[key] = value


func _set_global(key: String, value: Variant) -> void:
	var profile := _profile.duplicate(true)
	profile[key] = value
	_commit(profile)


func _set_element(key: String, value: Variant) -> void:
	var profile := _profile.duplicate(true)
	profile["elements"][_selected][key] = value
	_commit(profile)


func _commit(profile: Dictionary) -> void:
	_profile = MODEL.sanitize(profile)
	if preferences != null:
		preferences.set_hud_profile(_profile)
	_preview_hud.apply_hud_profile(_profile)
	_sync()


func _on_preferences_changed(section: StringName, key: StringName) -> void:
	if section == PlayerPreferences.HUD_SECTION:
		if key == &"profiles":
			_refresh_saved_profiles()
		else:
			_profile = preferences.hud_profile()
			_sync()
	elif section == PlayerPreferences.CROSSHAIR_SECTION and is_instance_valid(_reticle_reference):
		_reticle_reference.queue_redraw()


func _sync() -> void:
	if _master_toggle == null or _rotation_toggle == null:
		return
	_master_toggle.set_pressed_no_signal(_profile["enabled"])
	_rotation_toggle.set_pressed_no_signal(_profile["map_rotate"])
	_shape_choice.select(1 if _profile["map_shape"] == "circle" else 0)
	var element: Dictionary = _profile["elements"][_selected]
	_visible_toggle.set_pressed_no_signal(element["visible"])
	for key: String in ["opacity", "scale", "map_range", "map_background"]:
		_update_slider(key, _profile[key])
	for key: String in ["opacity", "scale", "x", "y"]:
		_update_slider("element_" + key, element[key])
	_schedule_outline()


func _update_slider(key: String, value: float) -> void:
	_sliders[key].set_value_no_signal(value)
	_values[key].text = "%d m" % roundi(value) if key == "map_range" else "%d %%" % roundi(value * 100.0)


func _schedule_outline() -> void:
	if is_instance_valid(_selection_outline):
		_selection_outline.queue_redraw.call_deferred()


func _draw_selection() -> void:
	if not is_instance_valid(_preview_hud):
		return
	var element: Control = _preview_hud._elements[_selected]
	var factor := minf(_preview.size.x / PREVIEW_SIZE.x, _preview.size.y / PREVIEW_SIZE.y)
	if factor <= 0.0:
		return
	var letterbox := (_preview.size - Vector2(PREVIEW_SIZE) * factor) * 0.5
	var rect := Rect2(letterbox + element.position * factor, element.size * element.scale * factor).grow(4)
	_selection_outline.draw_rect(rect, Color("#b6af93"), false, 1.5)


func _preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if _dragging:
			_drag_to(event.position)
		_preview.accept_event()
	elif event is InputEventMouseMotion and _dragging:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_drag_to(event.position)
			_preview.accept_event()
		else:
			_dragging = false


func _drag_to(point: Vector2) -> void:
	var factor := minf(_preview.size.x / PREVIEW_SIZE.x, _preview.size.y / PREVIEW_SIZE.y)
	if factor <= 0.0:
		return
	var letterbox := (_preview.size - Vector2(PREVIEW_SIZE) * factor) * 0.5
	var target := (point - letterbox) / factor
	var element: Control = _preview_hud._elements[_selected]
	var margin := minf(PlayerHud.MARGIN, PREVIEW_SIZE.x * 0.025)
	var extent := element.size * element.scale
	var travel := (Vector2(PREVIEW_SIZE) - Vector2.ONE * margin * 2.0 - extent).max(Vector2.ONE)
	var position := ((target - extent * 0.5 - Vector2.ONE * margin) / travel).clamp(Vector2.ZERO, Vector2.ONE)
	var profile := _profile.duplicate(true)
	profile["elements"][_selected]["x"] = position.x
	profile["elements"][_selected]["y"] = position.y
	_commit(profile)
