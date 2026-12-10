extends Control
## A native visual reference, not a game session.

const THEME_PATH := "res://ui/design_system/ostravon_theme.tres"
const HEADER_SCENE := "res://ui/design_system/menu_header.tscn"


func _ready() -> void:
	theme = load(THEME_PATH) as Theme
	var shell := VBoxContainer.new()
	add_child(shell)
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var header := (load(HEADER_SCENE) as PackedScene).instantiate() as Control
	header.set("context_text", "DESIGN SYSTEM / V4.1")
	shell.add_child(header)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	shell.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	scroll.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	margin.add_child(column)
	_label(column, "Galerie de composants", &"HeadingLabel")
	_label(column, "Référence visuelle · les données ci-dessous sont illustratives", &"MutedLabel")
	_build_buttons(column)
	_build_inputs(column)
	_build_analytics(column)


func _build_buttons(parent: VBoxContainer) -> void:
	_label(parent, "01 / Actions et navigation", &"AccentLabel")
	var actions := HFlowContainer.new()
	parent.add_child(actions)
	for spec in [["Jouer", "PrimaryButton"], ["Paramètres", "Button"],
			["Retour", "GhostButton"], ["Indisponible", "Button"]]:
		var button := Button.new()
		button.text = spec[0]
		button.theme_type_variation = StringName(spec[1])
		button.disabled = spec[0] == "Indisponible"
		actions.add_child(button)
	var navigation := HFlowContainer.new()
	parent.add_child(navigation)
	var group := ButtonGroup.new()
	for caption in ["Affichage", "Jouabilité", "Audio"]:
		var button := Button.new()
		button.text = caption
		button.theme_type_variation = &"NavigationButton"
		button.toggle_mode = true
		button.button_group = group
		navigation.add_child(button)
		button.set_pressed_no_signal(caption == "Affichage")


func _build_inputs(parent: VBoxContainer) -> void:
	_label(parent, "02 / Contrôles", &"AccentLabel")
	var field := LineEdit.new()
	field.placeholder_text = "Recherche dans les paramètres"
	parent.add_child(field)
	var slider_row := HBoxContainer.new()
	parent.add_child(slider_row)
	_label(slider_row, "Volume général", &"Label")
	var slider := HSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.max_value = 100.0
	slider.value = 65.0
	slider_row.add_child(slider)
	var value := _label(slider_row, "65 %", &"DataLabel")
	slider.value_changed.connect(func(changed: float): value.text = "%d %%" % int(changed))
	var toggle := CheckButton.new()
	toggle.text = "Synchronisation verticale"
	toggle.button_pressed = true
	parent.add_child(toggle)
	var option := OptionButton.new()
	for caption in ["Plein écran", "Fenêtré", "Fenêtré sans bordure"]:
		option.add_item(caption)
	parent.add_child(option)


func _build_analytics(parent: VBoxContainer) -> void:
	_label(parent, "03 / Données analytiques (exemples)", &"AccentLabel")
	var cards := HFlowContainer.new()
	parent.add_child(cards)
	for spec in [["Performance", "144 FPS"], ["Simulation", "60 Hz"], ["RTT", "24 ms"]]:
		var panel := PanelContainer.new()
		panel.theme_type_variation = &"AnalyticPanel"
		panel.custom_minimum_size.x = 170
		cards.add_child(panel)
		var column := VBoxContainer.new()
		panel.add_child(column)
		_label(column, spec[0], &"MutedLabel")
		_label(column, spec[1], &"MetricLabel")


func _label(parent: Container, caption: String, variant: StringName) -> Label:
	var label := Label.new()
	label.text = caption
	label.theme_type_variation = variant
	parent.add_child(label)
	return label
