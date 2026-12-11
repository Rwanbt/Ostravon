extends VBoxContainer
## Transient configuration only. The tool owns 3D targets and candidates.
signal invalidated(reset_targets: bool)
signal place_requested(slot: int)
signal preview_requested
signal apply_requested

const TiedStyle = preload("res://systems/character/groom/editing/guide_tied_style.gd")
const MAX_GUIDES: int = TiedStyle.MAX_GUIDES
var style_menu: OptionButton
var menus: Array[OptionButton] = []
var rows: Array[HBoxContainer] = []
var place_buttons: Array[Button] = []
var fraction: SpinBox
var radius: SpinBox
var depth: SpinBox
var direction: OptionButton
var coil_settings: HBoxContainer
var bun_radius: SpinBox
var bun_turns: SpinBox
var clockwise: CheckBox
var hint: Label
var accessory_kind: OptionButton
var accessory_color: ColorPickerButton
var preview_button: Button
var apply_button: Button
var close_button: Button
var feedback: Label
var _groups: Dictionary = {}
var _choices: Array[int] = [-1,-1]


func build() -> void:
	add_theme_constant_override("separation",4)
	style_menu = OptionButton.new()
	style_menu.add_item("Queue-de-cheval")
	style_menu.add_item("Deux couettes")
	style_menu.add_item("Chignon enroulé")
	add_child(style_menu)
	style_menu.item_selected.connect(_style_changed)
	for slot: int in 2:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",4)
		add_child(row)
		rows.append(row)
		var menu := OptionButton.new()
		menu.fit_to_longest_item = false
		menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(menu)
		menus.append(menu)
		menu.item_selected.connect(_choose.bind(slot))
		place_buttons.append(_button(row,"Placer",func() -> void: place_requested.emit(slot)))
		place_buttons[slot].tooltip_text = "Placer l’attache %d dans la vue 3D"%(slot+1)
	var settings := HBoxContainer.new()
	add_child(settings)
	fraction = _spin(settings,25,90,5,45," %")
	fraction.prefix = "Att. "
	fraction.tooltip_text = "Position de l’attache le long des guides"
	radius = _spin(settings,1,15,0.5,4," mm")
	radius.prefix = "Rayon "
	radius.tooltip_text = "Rayon du faisceau au niveau de l’attache"
	var orientation_row := HBoxContainer.new()
	add_child(orientation_row)
	direction = OptionButton.new()
	direction.fit_to_longest_item = false
	direction.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	direction.add_item("Retombée : bas-arrière")
	direction.add_item("Retombée : bas")
	direction.add_item("Retombée : arrière")
	orientation_row.add_child(direction)
	coil_settings = HBoxContainer.new()
	add_child(coil_settings)
	bun_radius = _spin(coil_settings,8,60,0.5,37," mm")
	bun_radius.prefix = "R. "
	bun_radius.tooltip_text = "Rayon de l’enroulement du chignon"
	bun_turns = _spin(coil_settings,0.5,2,0.25,1," tr")
	bun_turns.tooltip_text = "Nombre minimal de tours"
	clockwise = CheckBox.new()
	clockwise.text = "Horaire"
	clockwise.tooltip_text = "Vu depuis l’axe positif du chignon vers son centre"
	clockwise.button_pressed = true
	orientation_row.add_child(clockwise)
	bun_radius.value_changed.connect(func(_value: float) -> void: _invalidate(false))
	bun_turns.value_changed.connect(func(_value: float) -> void: _invalidate(false))
	clockwise.toggled.connect(func(_enabled: bool) -> void: _invalidate(false))
	depth = _spin(self,-10,10,0.5,0," cm")
	depth.prefix = "Profondeur "
	depth.tooltip_text = "Décalage de profondeur au prochain clic de placement (positif vers le fond)"
	var appearance_row := HBoxContainer.new()
	add_child(appearance_row)
	accessory_kind = OptionButton.new()
	accessory_kind.fit_to_longest_item = false
	accessory_kind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for title: String in ["Élastique","Chouchou","Pince"]:
		accessory_kind.add_item(title)
	appearance_row.add_child(accessory_kind)
	accessory_color = ColorPickerButton.new()
	accessory_color.edit_alpha = false
	accessory_color.color = Color("#35312d")
	accessory_color.custom_minimum_size.x = 48
	accessory_color.tooltip_text = "Couleur de l’accessoire enregistré"
	appearance_row.add_child(accessory_color)
	accessory_kind.item_selected.connect(func(_index: int) -> void: _invalidate(false))
	accessory_color.color_changed.connect(func(_value: Color) -> void: _invalidate(false))
	hint = Label.new()
	hint.text = "Clic dans la vue pour placer l’attache. Sinon, placement automatique ajusté."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size",12)
	add_child(hint)
	var actions := HBoxContainer.new()
	add_child(actions)
	preview_button = _button(actions,"Prévisualiser",func() -> void: preview_requested.emit())
	apply_button = _button(actions,"Appliquer",func() -> void: apply_requested.emit())
	preview_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apply_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_button = _button(self,"Fermer l’aperçu",func() -> void: _invalidate(false))
	feedback = Label.new()
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback.add_theme_font_size_override("font_size",12)
	add_child(feedback)
	fraction.value_changed.connect(func(_value: float) -> void: _invalidate(true))
	radius.value_changed.connect(func(_value: float) -> void: _invalidate(false))
	direction.item_selected.connect(func(_index: int) -> void: _invalidate(false))
	refresh({},true)


func _spin(parent: Control, minimum: float, maximum: float, step: float, initial: float, suffix: String) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.step = step
	spin.value = initial
	spin.suffix = suffix
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(spin)
	return spin


func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func refresh(groups: Dictionary, reset: bool = false) -> void:
	if not reset and _groups==groups:
		return
	_groups = groups.duplicate(true)
	_choices.assign([-1,-1])
	var ids: Array = groups.keys()
	ids.sort()
	for slot: int in 2:
		var menu: OptionButton = menus[slot]
		menu.clear()
		menu.add_item("Choisir un groupe")
		menu.set_item_id(0,-1)
		for id: int in ids:
			var count: int = groups[id].members.size()
			menu.add_item("%s · %d"%[groups[id].name,count],id)
			menu.set_item_disabled(menu.item_count-1,count<2 or count>MAX_GUIDES)
		menu.select(0)
	_invalidate(true)


func _choose(index: int, slot: int) -> void:
	_choices[slot] = menus[slot].get_item_id(index)
	_invalidate(true)


func sections() -> Array:
	var result: Array = []
	var seen: Array[int] = []
	var count: int = 0
	for slot: int in (2 if style_menu.selected==1 else 1):
		var id: int = _choices[slot]
		if not _groups.has(id) or seen.has(id) or _groups[id].members.size()<2:
			return []
		var members: Array[int] = []
		members.assign(_groups[id].members)
		result.append(members)
		seen.append(id)
		count += members.size()
	return result if count<=MAX_GUIDES else []


func is_bun() -> bool:
	return style_menu.selected==2


func _style_changed(_index: int) -> void:
	_invalidate(true)


func tail_axis() -> Vector3:
	return [Vector3(0,-0.62,-0.78).normalized(),Vector3.DOWN,Vector3.FORWARD][direction.selected]


func _invalidate(reset_targets: bool) -> void:
	rows[1].visible = style_menu.selected==1
	coil_settings.visible = is_bun()
	clockwise.visible = is_bun()
	hint.text = "Attache enregistrée · cheveux longs nécessaires." if is_bun() else "Placer par clic ou automatiquement. Le lien sera enregistré."
	direction.set_item_text(0,"Axe : bas-arrière" if is_bun() else "Retombée : bas-arrière")
	direction.set_item_text(1,"Axe : bas" if is_bun() else "Retombée : bas")
	direction.set_item_text(2,"Axe : arrière" if is_bun() else "Retombée : arrière")
	preview_button.disabled = sections().is_empty()
	for slot: int in 2:
		place_buttons[slot].disabled = preview_button.disabled
	apply_button.disabled = true
	close_button.disabled = true
	close_button.text = "Fermer l’aperçu"
	feedback.text = "Choisissez des groupes distincts (2 guides minimum, 24 au total)." if preview_button.disabled else "Prêt · placez l’attache ou prévisualisez."
	invalidated.emit(reset_targets)


func show_result(message: String, valid: bool, inspecting: bool = false) -> void:
	feedback.text = message
	apply_button.disabled = not valid
	close_button.disabled = not (valid or inspecting)
	close_button.text = "Afficher toute la coiffure" if inspecting else "Fermer l’aperçu"


func reset_preview() -> void:
	apply_button.disabled = true
	close_button.disabled = true
	close_button.text = "Fermer l’aperçu"
