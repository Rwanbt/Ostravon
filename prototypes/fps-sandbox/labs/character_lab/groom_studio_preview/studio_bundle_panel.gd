extends VBoxContainer
const BundleBraid = preload("res://systems/character/groom/editing/guide_bundle_braid.gd")
const BundlePreview = preload("res://labs/character_lab/groom_studio_preview/studio_bundle_preview.gd")
## Transient authoring controls: the document owns groups and geometry.
signal preview_requested(bundles: Array, turns: int, radius: float)
signal apply_requested
signal cancelled

var menus: Array[OptionButton] = []
var turns: SpinBox
var spacing: SpinBox
var preview_button: Button
var apply_button: Button
var close_preview_button: Button
var feedback: Label
var _groups: Dictionary = {}
var _choices: Array[int] = [-1,-1,-1]


func build() -> void:
	add_theme_constant_override("separation",4)
	var heading := Label.new()
	heading.text = "Tresse · trois mèches"
	add_child(heading)
	var note := Label.new()
	note.text = "Choisissez trois groupes de cheveux longs. L’ordre gauche/droite est déterminé par leur position."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size",12)
	add_child(note)
	for slot: int in 3:
		var row := HBoxContainer.new()
		add_child(row)
		var label := Label.new()
		label.text = "Mèche %d"%(slot+1)
		label.modulate = BundlePreview.COLORS[slot]
		row.add_child(label)
		var menu := OptionButton.new()
		menu.fit_to_longest_item = false
		menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(menu)
		menus.append(menu)
		menu.item_selected.connect(_choose.bind(slot))
	var settings := HBoxContainer.new()
	add_child(settings)
	turns = _spin(settings,1,4,1,2," tours")
	spacing = _spin(settings,2,15,0.5,6," mm")
	spacing.tooltip_text = "Écart entre les axes des mèches"
	turns.value_changed.connect(func(_value: float) -> void: _invalidate())
	spacing.value_changed.connect(func(_value: float) -> void: _invalidate())
	preview_button = _button("Prévisualiser la tresse",_request_preview)
	apply_button = _button("Appliquer",func() -> void: apply_requested.emit())
	close_preview_button = _button("Fermer l’aperçu",func() -> void: _invalidate())
	feedback = Label.new()
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback.add_theme_font_size_override("font_size",12)
	add_child(feedback)
	refresh({},true)


func _spin(parent: Control, minimum: float, maximum: float, increment: float, value: float, suffix: String) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.step = increment
	spin.value = value
	spin.suffix = suffix
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(spin)
	return spin


func _button(label: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.pressed.connect(action)
	add_child(button)
	return button


func refresh(groups: Dictionary, reset: bool = false) -> void:
	if not reset and groups==_groups:
		return
	_groups = groups.duplicate(true)
	# Group IDs can be reused; don't silently retarget a draft after edits.
	_choices.assign([-1,-1,-1])
	var ids: Array = groups.keys()
	ids.sort()
	for slot: int in 3:
		var menu: OptionButton = menus[slot]
		menu.clear()
		menu.add_item("Choisir un groupe")
		menu.set_item_id(0,-1)
		for id: int in ids:
			var count: int = groups[id].members.size()
			menu.add_item("%s · %d"%[groups[id].name,count],id)
			menu.set_item_disabled(menu.item_count-1,count<2)
		menu.select(0)
	_invalidate()


func _choose(index: int, slot: int) -> void:
	_choices[slot] = menus[slot].get_item_id(index)
	_invalidate()


func bundles() -> Array:
	var result: Array = []
	var seen: Array[int] = []
	var total: int = 0
	for id: int in _choices:
		if not _groups.has(id) or seen.has(id) or _groups[id].members.size()<2:
			return []
		var members: Array[int] = []
		members.assign(_groups[id].members)
		result.append(members)
		total += members.size()
		seen.append(id)
	return result if total<=BundleBraid.MAX_GUIDES else []


func _invalidate() -> void:
	apply_button.disabled = true
	close_preview_button.disabled = true
	close_preview_button.text = "Fermer l’aperçu"
	preview_button.disabled = bundles().is_empty()
	feedback.text = "Trois groupes distincts, 2 guides minimum par groupe, %d guides maximum au total."%BundleBraid.MAX_GUIDES if preview_button.disabled else "Prêt pour un aperçu sans modifier la coiffure."
	cancelled.emit()


func _request_preview() -> void:
	var selected: Array = bundles()
	if not selected.is_empty():
		preview_requested.emit(selected,int(turns.value),spacing.value*0.001)


func show_result(message: String, valid: bool, inspecting: bool = false) -> void:
	feedback.text = message
	apply_button.disabled = not valid
	close_preview_button.disabled = not (valid or inspecting)
	close_preview_button.text = "Afficher toute la coiffure" if inspecting else "Fermer l’aperçu"


func reset_preview() -> void:
	apply_button.disabled = true
	close_preview_button.disabled = true
	close_preview_button.text = "Fermer l’aperçu"
	if not preview_button.disabled:
		feedback.text = "Aperçu annulé. Prévisualisez à nouveau avant d’appliquer."
