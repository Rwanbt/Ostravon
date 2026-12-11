extends VBoxContainer
## Manages appearance only. Retie through the authoring tool after removing a link.
const Edit = preload("res://systems/character/groom/editing/guide_edit_session.gd")
const KIND_NAMES: Array[String] = ["Élastique","Chouchou","Pince"]
const DEFAULT_COLOR: Color = Color("#35312d")
signal changed(message: String)
signal selection_requested(members: Array[int])
signal status_changed(message: String)
var editor: Edit
var prepare: Callable
var items: ItemList
var name_field: LineEdit
var kind: OptionButton
var color: ColorPickerButton
var apply_button: Button
var delete_button: Button
var select_button: Button
var info: Label
var feedback: Label
var selected_id: int = -1
var _document: RefCounted
var _records: Dictionary = {}
var _status: Dictionary = {}


func build(session: Edit, before_edit: Callable) -> void:
	editor = session
	prepare = before_edit
	add_theme_constant_override("separation",4)
	var heading := Label.new()
	heading.text = "Accessoires enregistrés"
	add_child(heading)
	items = ItemList.new()
	items.custom_minimum_size.y = 90
	items.item_selected.connect(_choose)
	add_child(items)
	name_field = LineEdit.new()
	name_field.placeholder_text = "Nom de l’accessoire"
	name_field.max_length = 64
	add_child(name_field)
	var row := HBoxContainer.new()
	add_child(row)
	kind = OptionButton.new()
	kind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for title: String in KIND_NAMES:
		kind.add_item(title)
	row.add_child(kind)
	color = ColorPickerButton.new()
	color.edit_alpha = false
	color.custom_minimum_size.x = 48
	color.tooltip_text = "Couleur de l’accessoire"
	row.add_child(color)
	apply_button = _button("Enregistrer l’apparence",_apply)
	select_button = _button("Sélectionner les guides liés",_select_members)
	delete_button = _button("Retirer l’accessoire",_remove)
	delete_button.tooltip_text = "Supprime uniquement l’accessoire, sans modifier les cheveux."
	info = _note()
	feedback = _note()
	name_field.text_changed.connect(func(_value: String) -> void: _sync_actions())
	refresh({})


func _button(title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	add_child(button)
	return button


func _note() -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",12)
	add_child(label)
	return label


func refresh(status: Dictionary) -> void:
	_status = status.duplicate(true)
	var records: Dictionary = editor.document.accessories() if editor.document!=null else {}
	if records!=_records or _document!=editor.document:
		if _document!=editor.document:
			selected_id = -1
		_document = editor.document
		_records = records
		_rebuild()
	else:
		_update_info()


func _rebuild() -> void:
	items.clear()
	var ids: Array = _records.keys()
	ids.sort()
	if not _records.has(selected_id):
		selected_id = -1 if ids.is_empty() else int(ids[0])
	for id: int in ids:
		var record: Dictionary = _records[id]
		var swatch := Image.create(12,12,false,Image.FORMAT_RGBA8)
		swatch.fill(record.color)
		var index: int = items.add_item("%s · %d guides"%[record.name,record.members.size()],ImageTexture.create_from_image(swatch))
		items.set_item_metadata(index,id)
		if id==selected_id:
			items.select(index)
	_load_selection()


func _choose(index: int) -> void:
	selected_id = int(items.get_item_metadata(index))
	feedback.text = ""
	_load_selection()


func _load_selection() -> void:
	var record: Dictionary = _records.get(selected_id,{})
	name_field.text = record.get("name","")
	kind.select(record.get("kind",0))
	color.color = record.get("color",DEFAULT_COLOR)
	_sync_actions()
	_update_info()


func _sync_actions() -> void:
	var available: bool = _records.has(selected_id)
	name_field.editable = available
	kind.disabled = not available
	color.disabled = not available
	apply_button.disabled = not available or name_field.text.strip_edges().is_empty()
	select_button.disabled = not available
	delete_button.disabled = not available


func _update_info() -> void:
	if not _records.has(selected_id):
		info.text = "Aucun accessoire. Créez une coiffure dans Attacher."
		return
	var record: Dictionary = _records[selected_id]
	var fit: Dictionary = _status.get(selected_id,{})
	var state: String = "Compatible avec les guides." if fit.get("valid",false) else "Non ajusté ou aperçu indisponible : retirez puis recréez l’attache si nécessaire."
	info.text = "Rayon %.1f mm · position %.0f %%\n%s\nRetirer le lien conserve la coiffure sculptée."%[record.radius_m*1000.0,record.fraction*100.0,state]


func _apply() -> bool:
	if not _records.has(selected_id) or name_field.text.strip_edges().is_empty():
		return false
	var candidate: Dictionary = editor.document.accessories()
	if not candidate.has(selected_id):
		return false
	candidate[selected_id].name = name_field.text.strip_edges()
	candidate[selected_id].kind = kind.selected
	candidate[selected_id].color = color.color
	return _commit(candidate,"Apparence de l’accessoire enregistrée.")


func _remove() -> bool:
	if not _records.has(selected_id):
		return false
	var candidate: Dictionary = editor.document.accessories()
	if not candidate.erase(selected_id):
		return false
	return _commit(candidate,"Accessoire retiré · guides conservés.")


func _commit(candidate: Dictionary, message: String) -> bool:
	prepare.call()
	if not editor.begin():
		return false
	if not editor.update_accessories(candidate):
		editor.cancel()
		feedback.text = "Modification refusée."
		status_changed.emit(feedback.text)
		return false
	if not editor.commit():
		return false
	changed.emit(message)
	feedback.text = message
	return true


func _select_members() -> void:
	if _records.has(selected_id):
		var members: Array[int] = []
		members.assign(_records[selected_id].members)
		selection_requested.emit(members)
