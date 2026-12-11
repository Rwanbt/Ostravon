extends VBoxContainer
## Transient look development, independent from the persisted guide document.
signal shader_requested(enabled: bool)
signal settings_requested(settings: Dictionary)
var enabled: CheckBox
var advanced: Button
var controls: VBoxContainer
var fields: Dictionary = {}
var feedback: Label

const HairMaterial = preload("res://systems/character/groom/rendering/hair_fiber_material.gd")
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
	advanced = Button.new()
	advanced.text = "Réglages"
	advanced.toggle_mode = true
	advanced.disabled = true
	row.add_child(advanced)
	controls = VBoxContainer.new()
	add_child(controls)
	for key: String in LABELS:
		_add_field(key)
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
	advanced.toggled.connect(func(open: bool) -> void: controls.visible = open and enabled.button_pressed)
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


func _toggle(active: bool) -> void:
	advanced.disabled = not active
	controls.visible = active and advanced.button_pressed
	shader_requested.emit(active)


func _reset() -> void:
	var defaults: Dictionary = {}
	for key: String in LABELS:
		fields[key].set_value_no_signal(HairMaterial.DEFAULTS[key])
		defaults[key] = HairMaterial.DEFAULTS[key]
	settings_requested.emit(defaults)


func reject_shader() -> void:
	enabled.set_pressed_no_signal(false)
	advanced.disabled = true
	controls.hide()
