extends VBoxContainer
## Transient look development, independent from the persisted guide document.
signal shader_requested(enabled: bool)
signal settings_requested(settings: Dictionary)
signal model_requested(advanced_model: bool)
signal advanced_settings_requested(settings: Dictionary)
signal occlusion_requested(strength: float)
signal hdr_requested(enabled: bool)
var enabled: CheckBox
var advanced: Button
var controls: VBoxContainer
var fields: Dictionary = {}
var feedback: Label
var model_menu: OptionButton
var model_fields: VBoxContainer
var extra_fields: Dictionary = {}
var occlusion: SpinBox
var hdr_tau: CheckBox
var occlusion_feedback: Label
var card_label: Label
var _card_mode: bool = false
var _ribbon_mode: bool = false
const CARD_FIELDS: Array[String] = ["melanin","redness","primary_roughness"]

const HairMaterial = preload("res://systems/character/groom/rendering/hair_fiber_material.gd")
const HairAdvanced = preload("res://systems/character/groom/rendering/hair_fiber_advanced_material.gd")
const EXTRA_LABELS: Dictionary = {"root_darkening":"Racines foncées","tip_lightening":"Pointes claires","ambient_fill":"Lumière indirecte"}
const LABELS: Dictionary = {
	"melanin":"Mélanine", "redness":"Pigment chaud",
	"primary_roughness":"Rugosité primaire", "secondary_roughness":"Rugosité secondaire",
	"primary_strength":"Reflet primaire", "secondary_strength":"Reflet secondaire",
	"primary_shift":"Décalage primaire", "secondary_shift":"Décalage secondaire",
	"transmission":"Transmission", "variation":"Variation pigment",
}


func build() -> void:
	add_theme_constant_override("separation",4)
	var row := HBoxContainer.new()
	add_child(row)
	enabled = CheckBox.new()
	enabled.text = "Shader capillaire"
	enabled.tooltip_text = "Matériau expérimental original; désactiver pour comparer avec le matériau standard."
	enabled.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(enabled)
	card_label = Label.new()
	card_label.text = "Shader des cartes · automatique"
	card_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(card_label)
	card_label.hide()
	advanced = Button.new()
	advanced.text = "Réglages"
	advanced.toggle_mode = true
	advanced.disabled = true
	row.add_child(advanced)
	controls = VBoxContainer.new()
	add_child(controls)
	model_menu = OptionButton.new()
	model_menu.add_item("Modèle · Référence capillaire")
	model_menu.add_item("Modèle · Diffusion avancée")
	model_menu.tooltip_text = "Approximation directionnelle de réflexion et transmission dans la fibre."
	controls.add_child(model_menu)
	for key: String in LABELS:
		_add_field(key)
	model_fields = VBoxContainer.new()
	controls.add_child(model_fields)
	for key: String in EXTRA_LABELS:
		_add_extra_field(key)
	var occlusion_row := HBoxContainer.new()
	model_fields.add_child(occlusion_row)
	var occlusion_label := Label.new()
	occlusion_label.text = "Auto-ombrage"
	occlusion_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	occlusion_row.add_child(occlusion_label)
	occlusion = SpinBox.new()
	occlusion.min_value = 0
	occlusion.max_value = 100
	occlusion.step = 5
	occlusion.suffix = " %"
	occlusion.custom_minimum_size.x = 102
	occlusion.tooltip_text = "Volume de densité des racines individuelles. Premier calcul à l'activation, intensité sans reconstruction."
	occlusion_row.add_child(occlusion)
	occlusion.value_changed.connect(func(value: float) -> void: occlusion_requested.emit(value*0.01))
	hdr_tau = CheckBox.new()
	hdr_tau.text = "Densité optique HDR (exp.)"
	hdr_tau.tooltip_text = "Conserve la profondeur optique des cellules denses sans épaissir les fibres. Comparaison avec le volume historique."
	hdr_tau.toggled.connect(func(active: bool) -> void: hdr_requested.emit(active))
	model_fields.add_child(hdr_tau)
	occlusion_feedback = Label.new()
	occlusion_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	occlusion_feedback.add_theme_font_size_override("font_size",12)
	occlusion_feedback.text = "Option expérimentale · racines individuelles."
	model_fields.add_child(occlusion_feedback)
	model_fields.hide()
	model_menu.item_selected.connect(func(index: int) -> void:
		model_fields.visible = index==1
		model_requested.emit(index==1)
	)
	var reset := Button.new()
	reset.text = "Réinitialiser le matériau"
	reset.pressed.connect(_reset)
	controls.add_child(reset)
	feedback = Label.new()
	feedback.text = "Aperçu de matériau uniquement, non enregistré."
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback.add_theme_font_size_override("font_size",12)
	controls.add_child(feedback)
	controls.hide()
	advanced.toggled.connect(func(open: bool) -> void: controls.visible = open and (_card_mode or _ribbon_mode or enabled.button_pressed))
	enabled.toggled.connect(_toggle)


func _add_field(key: String) -> void:
	var row := HBoxContainer.new()
	controls.add_child(row)
	var title := Label.new()
	title.text = LABELS[key]
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var field := SpinBox.new()
	field.min_value = HairMaterial.RANGES[key][0]
	field.max_value = HairMaterial.RANGES[key][1]
	field.step = 0.01
	field.value = HairMaterial.DEFAULTS[key]
	field.custom_minimum_size.x = 102
	row.add_child(field)
	fields[key] = field
	field.value_changed.connect(func(value: float) -> void: settings_requested.emit({key:value}))


func _add_extra_field(key: String) -> void:
	var row := HBoxContainer.new()
	model_fields.add_child(row)
	var title := Label.new()
	title.text = EXTRA_LABELS[key]
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var field := SpinBox.new()
	field.min_value = HairAdvanced.RANGES[key][0]
	field.max_value = HairAdvanced.RANGES[key][1]
	field.step = 0.005
	field.value = HairAdvanced.DEFAULTS[key]
	field.custom_minimum_size.x = 102
	row.add_child(field)
	extra_fields[key] = field
	field.value_changed.connect(func(value: float) -> void: advanced_settings_requested.emit({key:value}))


func _toggle(active: bool) -> void:
	advanced.disabled = not active and not _card_mode
	controls.visible = (active or _card_mode) and advanced.button_pressed
	shader_requested.emit(active)


func set_card_mode(active: bool) -> void:
	if _card_mode==active:
		return
	_card_mode = active
	_sync_render_mode()

func set_ribbon_mode(active: bool) -> void:
	if _ribbon_mode==active:
		return
	_ribbon_mode = active
	_sync_render_mode()

func _sync_render_mode() -> void:
	var automatic: bool = _card_mode or _ribbon_mode
	card_label.visible = automatic
	enabled.visible = not automatic
	advanced.disabled = not automatic and not enabled.button_pressed
	controls.visible = advanced.button_pressed and (automatic or enabled.button_pressed)
	model_menu.visible = not automatic
	model_fields.visible = _ribbon_mode or (not _card_mode and model_menu.selected==1)
	for key: String in fields:
		fields[key].get_parent().visible = not _card_mode or key in CARD_FIELDS
	feedback.text = "Rubans GPU · modèle avancé automatique · ombres non qualifiées." if _ribbon_mode else ("Atlas procédural · pigment et rugosité ajustables." if _card_mode else "Aperçu de matériau uniquement, non enregistré.")


func _reset() -> void:
	var defaults: Dictionary = {}
	for key: String in LABELS:
		if _card_mode and key not in CARD_FIELDS:
			continue
		fields[key].set_value_no_signal(HairMaterial.DEFAULTS[key])
		defaults[key] = HairMaterial.DEFAULTS[key]
	settings_requested.emit(defaults)
	if _card_mode:
		return
	var extra: Dictionary = {}
	for key: String in EXTRA_LABELS:
		extra_fields[key].set_value_no_signal(HairAdvanced.DEFAULTS[key])
		extra[key] = HairAdvanced.DEFAULTS[key]
	advanced_settings_requested.emit(extra)
	occlusion.set_value_no_signal(0.0)
	occlusion_requested.emit(0.0)
	hdr_tau.set_pressed_no_signal(false)
	hdr_requested.emit(false)


func reject_shader() -> void:
	enabled.set_pressed_no_signal(false)
	advanced.disabled = true
	controls.hide()
