class_name CrosshairSettingsTab
extends Control

const Model = preload("res://systems/settings/crosshair_preferences.gd")
const Preview = preload("res://ui/menus/crosshair_preview.gd")
const HITMARKER_SECTION := "hitmarkers"
const HITMARKER_LABELS := {
	"hit": "Touche", "head": "Touche à la tête", "critical": "Touche critique",
	"elimination": "Élimination",
}
const SECTIONS := {
	"ranged": "Distance", "melee": "Mêlée", "optics": "Reflex", "scope": "Lunette",
	HITMARKER_SECTION: "Marqueurs de touche",
}
const SHAPE_LABELS := {
	"default": "Par défaut", "dot": "Point", "ring": "Anneau", "square": "Carré",
	"diamond": "Losange", "plus": "Plus (+)", "cross": "Croix (×)", "t": "T", "chevron": "Chevron (ʌ)",
}
const NUMERIC_LABELS := {
	"radius": "Rayon", "length": "Longueur", "thickness": "Épaisseur",
	"gap": "Décalage intérieur", "opacity": "Opacité", "outline_opacity": "Opacité du contour",
	"outline_thickness": "Épaisseur du contour", "scale": "Échelle", "duration": "Durée (s)",
	"tip_thickness": "Largeur à l’extrémité extérieure", "tick_count": "Nombre de graduations",
	"tick_spacing": "Espacement des graduations", "tick_length": "Longueur des graduations",
	"tick_thickness": "Largeur au milieu des graduations",
	"tick_growth": "Élargissement par graduation",
	"waist_thickness": "Largeur au centre du trait", "waist_position": "Position du centre du trait",
	"center_radius": "Rayon du point central", "chevron_angle": "Ouverture du chevron (° depuis la verticale)",
	"ring_radius": "Rayon de l’anneau", "ring_thickness": "Épaisseur de l’anneau",
	"tick_end_thickness": "Largeur aux extrémités des graduations",
}
const ARM_DIMENSIONS := ["length", "thickness", "tip_thickness", "waist_thickness", "waist_position", "gap"]
## Fields shown only for the shapes that use them.
const SHAPE_DEPENDENT_KEYS := ARM_DIMENSIONS + ["chevron_angle"]
const Renderer = preload("res://ui/crosshair_renderer.gd")
const STACK_THRESHOLD := 660.0

var preferences: PlayerPreferences
var _profile: Dictionary
var _section := "ranged"
var _hitmarker_kind := "hit"
var _layout: BoxContainer
var _editor: VBoxContainer
var _preview_sidebar: ScrollContainer
var _hitmarker_toolbar: HBoxContainer
var _rows: VBoxContainer
var _scroll: ScrollContainer
var _refreshers: Array[Callable] = []
var _preview: Preview
var _preview_modes: OptionButton
var _range_preview: CheckButton
var _saved: OptionButton
var _load_button: Button
var _profile_name: LineEdit
var _share_code: LineEdit
var _status: Label
var _overwrite: ConfirmationDialog
var _pending_name := ""
var _keyboard: OnScreenKeyboard
## Hex fields attached to the colour pickers. They join the profile/share
## fields in the on-screen keyboard contract, so a pad player can type any
## RRGGBB value instead of choosing only a preset.
var _color_fields: Array[LineEdit] = []
## Guard around programmatic colour writes: changing picker.color or hex.text
## emits their signals, which must not feed another profile write back.
var _applying_color := false


func _ready() -> void:
	_profile = preferences.crosshair_profile() if preferences else Model.preset(Model.DEFAULT_PRESET)
	_layout = BoxContainer.new()
	_layout.add_theme_constant_override("separation", 14)
	add_child(_layout)
	_layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_editor(_layout)
	_preview_sidebar = ScrollContainer.new()
	_preview_sidebar.custom_minimum_size.x = 315
	_preview_sidebar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_sidebar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_sidebar.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_preview_sidebar.follow_focus = true
	_layout.add_child(_preview_sidebar)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_sidebar.add_child(side)
	_build_preview(side)
	_build_profiles(side)
	_build_section()
	_refresh()
	_refresh_saved()
	if preferences:
		preferences.changed.connect(_on_preferences_changed)
	else:
		_status.text = "Préférences indisponibles : modifications temporaires."
	_update_responsive_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _layout != null:
		_update_responsive_layout()


func _update_responsive_layout() -> void:
	var stacked := size.x < STACK_THRESHOLD
	_layout.vertical = stacked
	_editor.custom_minimum_size.x = 0.0 if stacked else 290.0
	_preview_sidebar.custom_minimum_size.x = 0.0 if stacked else 315.0
	_preview_sidebar.custom_minimum_size.y = 175.0 if stacked else 0.0


func _build_editor(parent: Container) -> void:
	_editor = VBoxContainer.new()
	_editor.custom_minimum_size.x = 290
	_editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(_editor)
	var bar := HBoxContainer.new()
	_editor.add_child(bar)
	_choice(bar, SECTIONS, 0, _select_section)
	_button(bar, "Réinitialiser la section", _reset_section)
	_hitmarker_toolbar = HBoxContainer.new()
	_hitmarker_toolbar.hide()
	_editor.add_child(_hitmarker_toolbar)
	_choice(_hitmarker_toolbar, HITMARKER_LABELS, 0, _select_hitmarker)
	_button(_hitmarker_toolbar, "Rejouer l’aperçu", _preview_hitmarker)
	_scroll = ScrollContainer.new()
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_editor.add_child(_scroll)


func _build_preview(parent: Container) -> void:
	_label(parent, "Aperçu interactif")
	_preview = Preview.new()
	_preview.custom_minimum_size.y = 145
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(_preview)
	var bar := HBoxContainer.new()
	parent.add_child(bar)
	_preview_modes = _choice(bar, {0: "Distance", 1: "Mêlée", 2: "Reflex", 3: "Lunette"},
		0, _select_preview)
	var motion := CheckButton.new()
	motion.text = "Mouvement"
	bar.add_child(motion)
	motion.toggled.connect(_preview.set_motion)
	var shot := _button(bar, "Tir", _preview.simulate_shot)
	shot.tooltip_text = "Simuler une augmentation de la dispersion (aperçu à distance)."
	_range_preview = CheckButton.new()
	_range_preview.text = "Cible à portée de mêlée"
	_range_preview.hide()
	parent.add_child(_range_preview)
	_range_preview.toggled.connect(_preview.set_melee_in_range)


func _build_profiles(parent: Container) -> void:
	_label(parent, "Profils")
	var presets := HBoxContainer.new()
	parent.add_child(presets)
	var choice := _choice(presets, Model.PRESETS, 0, Callable())
	_button(presets, "Appliquer", func(): _apply_profile(Model.preset(choice.get_selected_metadata())))
	_button(parent, "Tout réinitialiser", func(): _apply_profile(Model.preset(Model.DEFAULT_PRESET)))
	var saved := HBoxContainer.new()
	parent.add_child(saved)
	_saved = _choice(saved, {}, -1, Callable())
	_load_button = _button(saved, "Charger", _load_profile)
	var names := HBoxContainer.new()
	parent.add_child(names)
	_profile_name = _line_edit(names, "Nom du profil")
	_profile_name.max_length = Model.MAX_NAME_LENGTH
	_button(names, "Enregistrer", _save_profile)
	var sharing := HBoxContainer.new()
	parent.add_child(sharing)
	_share_code = _line_edit(sharing, "Code de partage")
	_button(sharing, "Importer", _import_profile)
	_button(sharing, "Copier", _export_profile).tooltip_text = "Exporter le profil actif vers le presse-papiers."
	_status = _label(parent, "")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overwrite = ConfirmationDialog.new()
	_overwrite.title = "Remplacer le profil ?"
	_overwrite.confirmed.connect(func(): _store_named_profile(_pending_name))
	add_child(_overwrite)
	_keyboard = OnScreenKeyboard.new()
	_keyboard.name = "CrosshairOnScreenKeyboard"
	_keyboard.attach_to(self)
	_keyboard.closed.connect(_on_keyboard_closed)


## A on the profile name or share code opens the pad keyboard, mounted on the
## settings screen so it covers the whole menu. B (or Escape) cancels it before
## the settings menu sees the event: cancelling the text entry never closes the
## page. The physical keyboard keeps the LineEdit path.
func _unhandled_input(event: InputEvent) -> void:
	var fields: Array = [_profile_name, _share_code]
	fields.append_array(_color_fields)
	var field := OnScreenKeyboard.accept_field(self, event, fields)
	if field == null:
		return
	var title := "Nom du profil" if field == _profile_name else "Code de partage"
	if field != _profile_name and field != _share_code:
		title = "Couleur du réticule"
	_keyboard.open_here(field, OnScreenKeyboard.Layout.TEXT, title)
	get_viewport().set_input_as_handled()


## The numeric fields are SpinBoxes: their internal SpinBoxLineEdit owns the
## focus, so the left/right keys must be consumed before the GUI moves the
## caret. PadNumeric is shared with the other screens and keeps up/down free for
## focus navigation.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if PadNumeric.handle(self, event):
		get_viewport().set_input_as_handled()


func _select_section(section: String) -> void:
	_section = section
	_build_section()
	_hitmarker_toolbar.visible = section == HITMARKER_SECTION
	if section == HITMARKER_SECTION:
		_preview_hitmarker()
		return
	_preview.stop_hitmarker()
	var mode := Preview.Mode.RANGED
	match section:
		"melee":
			mode = Preview.Mode.MELEE
		"optics":
			mode = Preview.Mode.REFLEX
		"scope":
			mode = Preview.Mode.SCOPE
	_preview_modes.select(mode)
	_select_preview(mode)


func _select_hitmarker(kind: String) -> void:
	_hitmarker_kind = kind
	_build_section()
	_preview_hitmarker()


func _preview_hitmarker() -> void:
	_preview.simulate_hitmarker(_hitmarker_kind)


func _select_preview(mode: int) -> void:
	_preview.set_mode(mode)
	_range_preview.visible = mode == Preview.Mode.MELEE
	if _section == HITMARKER_SECTION:
		_preview_hitmarker()


func _build_section() -> void:
	if _rows:
		_scroll.remove_child(_rows)
		_rows.queue_free()
	_refreshers.clear()
	_color_fields.clear()
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_rows)
	_scroll.set_deferred("scroll_vertical", 0)
	if _section == HITMARKER_SECTION:
		_add_layer(_hitmarker_kind, "Marqueur", Model.ARM_SHAPES, ARM_DIMENSIONS + ["duration"])
		return
	if _section == "optics" or _section == "scope":
		_build_optic_section()
		return
	if _section == "melee":
		_add_field("custom", "Apparence personnalisée")
		_add_field("range_color_enabled", "Changer la couleur à portée")
		_add_field("range_color", "Couleur à portée")
	_add_field("dynamic", "Suivre le mouvement de la visée")
	_add_layer("center", "Point central", Model.CENTER_SHAPES, ["radius"])
	_add_layer("spread", "Dispersion", Model.ARM_SHAPES, ARM_DIMENSIONS)
	_add_layer("static", "Réticule statique", Model.ARM_SHAPES, ARM_DIMENSIONS)


func _build_optic_section() -> void:
	_subheading("Symbole")
	_add_field("shape", "Forme", "", Model.OPTICS_SHAPES)
	_add_field("override_color", "Remplacer la couleur d’origine")
	_add_field("color", "Couleur")
	_add_field("opacity", NUMERIC_LABELS.opacity)
	_add_field("scale", NUMERIC_LABELS.scale)
	_add_field("chevron_angle", NUMERIC_LABELS.chevron_angle)
	for key: String in ARM_DIMENSIONS:
		_add_field(key, NUMERIC_LABELS[key])
	_subheading("Contour")
	_add_field("outline_color", "Couleur du contour")
	_add_field("outline_opacity", NUMERIC_LABELS.outline_opacity)
	_add_field("outline_thickness", NUMERIC_LABELS.outline_thickness)
	_subheading("Anneau")
	_add_field("ring_enabled", "Afficher un anneau")
	_add_field("ring_color", "Couleur de l’anneau")
	_add_field("ring_radius", NUMERIC_LABELS.ring_radius)
	_add_field("ring_thickness", NUMERIC_LABELS.ring_thickness)
	_subheading("Point central")
	_add_field("center_enabled", "Afficher le point central")
	_add_field("center_color", "Couleur du point central")
	_add_field("center_radius", NUMERIC_LABELS.center_radius)
	if _section != "scope":
		return
	_subheading("Graduations")
	_add_field("ticks_enabled", "Graduations horizontales")
	_add_field("ticks_in_front", "Graduations devant la croix")
	_add_field("tick_color", "Couleur des graduations")
	for key: String in ["tick_count", "tick_spacing", "tick_length", "tick_growth", "tick_thickness", "tick_end_thickness"]:
		_add_field(key, NUMERIC_LABELS[key])


## Whether a dimension changes the drawing of a shape. Rings use the length, gap and
## thickness for their radius and stroke; only branches taper; only ʌ has an angle.
static func shape_uses(shape: String, key: String) -> bool:
	var branches := Renderer.BRANCH_SHAPES.has(shape)
	match key:
		"chevron_angle":
			return shape == "chevron"
		"tip_thickness":
			return branches
		# A ʌ starts at its apex and is joined by a mitre: no gap and no waist.
		"waist_thickness", "waist_position":
			return branches and shape != "chevron"
		"gap":
			return (branches and shape != "chevron") or shape == "ring"
		"length", "thickness":
			return branches or shape == "ring"
	return true


func _subheading(title: String) -> void:
	_rows.add_child(HSeparator.new())
	_label(_rows, title)


func _add_layer(layer: String, title: String, shapes: Array, dimensions: Array) -> void:
	_rows.add_child(HSeparator.new())
	_label(_rows, title)
	_add_field("enabled", "Afficher " + title.to_lower(), layer)
	_add_field("shape", "Forme", layer, shapes)
	for key: String in dimensions:
		_add_field(key, NUMERIC_LABELS[key], layer)
	_add_field("color", "Couleur", layer)
	_add_field("opacity", NUMERIC_LABELS.opacity, layer)
	_add_field("outline_color", "Couleur du contour", layer)
	_add_field("outline_opacity", NUMERIC_LABELS.outline_opacity, layer)
	_add_field("outline_thickness", NUMERIC_LABELS.outline_thickness, layer)


func _add_field(key: String, caption: String, layer: String = "", shapes: Array = []) -> void:
	var current: Variant = _field_value(_profile, _section, layer, key)
	var update := _update_field.bind(_section, layer, key)
	var row := HBoxContainer.new()
	_rows.add_child(row)
	var label: Label
	if current is bool:
		var toggle := CheckButton.new()
		toggle.text = caption
		toggle.button_pressed = current
		row.add_child(toggle)
		toggle.toggled.connect(update)
		_register_refresh(toggle.set_pressed_no_signal, layer, key)
	else:
		label = _label(row, caption)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if SHAPE_DEPENDENT_KEYS.has(key):
		var section := _section
		var refresh_visibility := func():
			var shape: String = _field_value(_profile, section, layer, "shape")
			row.visible = shape_uses(shape, key)
			if key == "thickness":
				label.text = "Largeur à l’extrémité intérieure" if Renderer.BRANCH_SHAPES.has(shape) else caption
		refresh_visibility.call()
		_refreshers.append(refresh_visibility)
	if current is bool:
		return
	if not shapes.is_empty():
		var labels := {}
		for shape: String in shapes:
			labels[shape] = SHAPE_LABELS[shape]
		var choice := _choice(row, labels, shapes.find(current), update)
		_register_refresh(func(value: String): choice.select(shapes.find(value)), layer, key)
	elif current is Color:
		var picker := ColorPickerButton.new()
		picker.custom_minimum_size = Vector2(90, 28)
		picker.edit_alpha = false
		picker.color = current
		picker.tooltip_text = caption + " (RVB / HEX)"
		row.add_child(picker)
		# The engine colour popup's sliders are accessibility-only, so a pad
		# cannot use them. A hex field joins the on-screen keyboard contract and
		# gives the same arbitrary colour without a pointer.
		var hex := LineEdit.new()
		hex.name = "HexColor"
		hex.placeholder_text = "RRGGBB"
		hex.max_length = 7
		hex.custom_minimum_size.x = 76
		hex.text = (current as Color).to_html(false)
		hex.tooltip_text = caption + " (hexadécimal ; A pour saisir)"
		row.add_child(hex)
		hex.set_meta(&"color_picker", picker)
		hex.set_meta(&"color_update", update)
		_color_fields.append(hex)
		picker.color_changed.connect(_on_picker_color_changed.bind(update))
		hex.text_changed.connect(_on_hex_color_changed.bind(picker, update))
		_register_refresh(_sync_color_controls.bind(picker, hex), layer, key)
	else:
		var bounds := Model.range_for(_section, key)
		var number := SpinBox.new()
		number.min_value = bounds.x
		number.max_value = bounds.y
		number.step = 1.0 if key == "tick_count" else 0.01
		number.value = current
		number.tooltip_text = caption
		row.add_child(number)
		number.value_changed.connect(update)
		_register_refresh(number.set_value_no_signal, layer, key)


func _register_refresh(set_value: Callable, layer: String, key: String) -> void:
	var section := _section
	_refreshers.append(func(): set_value.call(_field_value(_profile, section, layer, key)))


## Writes the profile value into both colour controls. The guard breaks the
## picker.color_changed / text_changed loop when a refresh normalises the text.
func _sync_color_controls(value: Color, picker: ColorPickerButton, hex: LineEdit) -> void:
	if not is_instance_valid(picker) or not is_instance_valid(hex):
		return
	_applying_color = true
	picker.color = value
	var text := value.to_html(false)
	if hex.text != text:
		hex.text = text
	_applying_color = false


func _on_picker_color_changed(color: Color, update: Callable) -> void:
	if _applying_color:
		return
	update.call(color)


## The field accepts RRGGBB with an optional leading #. Partial input is
## ignored, so the profile is never rewritten with a half-typed colour.
func _on_hex_color_changed(text: String, picker: ColorPickerButton, update: Callable) -> void:
	if _applying_color:
		return
	var parsed: Variant = _hex_color(text)
	if parsed == null:
		return
	var color: Color = parsed
	if color == picker.color:
		return
	update.call(color)


## On-screen-keyboard insertion updates the field text without a text_changed
## signal, so the confirmed value is committed when the keyboard closes.
func _on_keyboard_closed(field: LineEdit, confirmed: bool) -> void:
	if not confirmed or field == null or not _color_fields.has(field):
		return
	if not field.has_meta(&"color_picker") or not field.has_meta(&"color_update"):
		return
	var picker := field.get_meta(&"color_picker") as ColorPickerButton
	var update: Callable = field.get_meta(&"color_update")
	if picker == null or not update.is_valid():
		return
	var parsed: Variant = _hex_color(field.text)
	if parsed == null:
		return
	var color: Color = parsed
	if color == picker.color:
		return
	update.call(color)


static func _hex_color(text: String) -> Variant:
	var value := text.strip_edges()
	if value.begins_with("#"):
		value = value.substr(1)
	if value.length() != 6:
		return null
	for index in value.length():
		if not "0123456789abcdefABCDEF".contains(value[index]):
			return null
	return Color.from_string(value, Color.TRANSPARENT)


func _fields(profile: Dictionary, section: String, layer: String) -> Dictionary:
	var values: Dictionary = profile[section]
	return values if layer.is_empty() else values[layer]


func _field_value(profile: Dictionary, section: String, layer: String, key: String) -> Variant:
	return _fields(profile, section, layer)[key]


func _update_field(value: Variant, section: String, layer: String, key: String) -> void:
	var profile := _profile.duplicate(true)
	var fields := _fields(profile, section, layer)
	var previous: Variant = fields.get(key)
	fields[key] = value
	_keep_diamond_visible(fields, key, previous)
	_apply_profile(profile)


## Closing the last open end turns a triangle into a diamond instead of erasing the branch:
## the width the player just removed becomes the width at the centre of the stroke.
static func _keep_diamond_visible(fields: Dictionary, key: String, previous: Variant) -> void:
	if not (key == "thickness" or key == "tip_thickness") or not fields.has("waist_thickness"):
		return
	var closed: bool = fields["thickness"] <= 0.0 and fields["tip_thickness"] <= 0.0
	if closed and fields["waist_thickness"] <= 0.0 and previous is float and previous > 0.0:
		fields["waist_thickness"] = previous


func _reset_section() -> void:
	var profile := _profile.duplicate(true)
	profile[_section] = Model.preset(Model.DEFAULT_PRESET)[_section]
	_apply_profile(profile)


func _apply_profile(profile: Dictionary) -> void:
	if preferences:
		preferences.set_crosshair_profile(profile)
	else:
		_profile = Model.sanitize(profile)
		_refresh()


func _on_preferences_changed(section: StringName, key: StringName) -> void:
	if section != &"crosshair":
		return
	if key == &"profiles":
		_refresh_saved()
	else:
		_profile = preferences.crosshair_profile()
		_refresh()


func _refresh() -> void:
	_preview.set_profile(_profile)
	if _section == HITMARKER_SECTION:
		_preview_hitmarker()
	for refresh: Callable in _refreshers:
		refresh.call()


func _refresh_saved() -> void:
	var names := preferences.crosshair_profiles().keys() if preferences else []
	names.sort()
	var selected: Variant = _saved.get_selected_metadata() if _saved.selected >= 0 else null
	_saved.clear()
	for profile_name: String in names:
		_saved.add_item(profile_name)
		_saved.set_item_metadata(_saved.item_count - 1, profile_name)
	if names.is_empty():
		_saved.add_item("Aucun profil enregistré")
	_saved.disabled = names.is_empty()
	_saved.select(maxi(0, names.find(selected)))
	_load_button.disabled = names.is_empty()


func _save_profile() -> void:
	if not preferences:
		_status.text = "Préférences indisponibles."
		return
	var clean_name := Model.sanitize_name(_profile_name.text)
	if clean_name.is_empty():
		_status.text = "Saisissez un nom de profil valide."
		return
	if preferences.crosshair_profiles().has(clean_name):
		_pending_name = clean_name
		_overwrite.dialog_text = "Remplacer le profil « %s » ?" % clean_name
		_overwrite.popup_centered()
	else:
		_store_named_profile(clean_name)


func _store_named_profile(profile_name: String) -> void:
	var saved_profiles := preferences.crosshair_profiles()
	if not saved_profiles.has(profile_name) and saved_profiles.size() >= Model.MAX_CUSTOM_PROFILES:
		_status.text = "La liste des profils enregistrés est pleine."
		return
	saved_profiles[profile_name] = _profile
	preferences.set_crosshair_profiles(saved_profiles)
	if preferences.crosshair_profiles().has(profile_name):
		_profile_name.text = profile_name
		for index in _saved.item_count:
			if _saved.get_item_metadata(index) == profile_name:
				_saved.select(index)
				break
		_status.text = "Profil enregistré."
	else:
		_status.text = "Impossible d’enregistrer un profil supplémentaire."


func _load_profile() -> void:
	var saved_profiles := preferences.crosshair_profiles()
	var profile_name: String = _saved.get_selected_metadata()
	if saved_profiles.has(profile_name):
		_apply_profile(saved_profiles[profile_name])
		_profile_name.text = profile_name
		_status.text = "Profil chargé."


func _import_profile() -> void:
	var imported := Model.decode_share(_share_code.text.strip_edges())
	if imported.is_empty():
		_status.text = "Code de partage invalide. Le profil actif reste inchangé."
		return
	_apply_profile(imported)
	_status.text = "Profil importé. Enregistrez-le pour le retrouver dans la liste."


func _export_profile() -> void:
	_share_code.text = Model.encode_share(_profile)
	_share_code.grab_focus()
	_share_code.select_all()
	DisplayServer.clipboard_set(_share_code.text)
	_status.text = "Code de partage copié."


func _label(parent: Container, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"MutedLabel"
	parent.add_child(label)
	return label


func _button(parent: Container, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.theme_type_variation = &"CompactButton"
	button.custom_minimum_size.y = 34
	parent.add_child(button)
	button.pressed.connect(action)
	return button


func _choice(parent: Container, options: Dictionary, index: int, action: Callable) -> OptionButton:
	var choice := OptionButton.new()
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choice.fit_to_longest_item = false
	for key: Variant in options:
		choice.add_item(options[key])
		choice.set_item_metadata(choice.item_count - 1, key)
	choice.select(index)
	parent.add_child(choice)
	if action.is_valid():
		choice.item_selected.connect(func(selected: int): action.call(choice.get_item_metadata(selected)))
	return choice


func _line_edit(parent: Container, placeholder: String) -> LineEdit:
	var line := LineEdit.new()
	line.placeholder_text = placeholder
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(line)
	return line
