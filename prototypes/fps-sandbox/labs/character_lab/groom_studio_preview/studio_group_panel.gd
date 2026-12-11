extends VBoxContainer
## Group editing is deliberately separate from the sculpture controls. The
## document owns membership; the panel only owns selection and draft names.
const Edit = preload("res://systems/character/groom/editing/guide_edit_session.gd")
const Brush = preload("res://labs/character_lab/groom_studio_preview/studio_brush.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Backend = preload("res://systems/character/groom/rendering/guide_preview_backend.gd")
const BundlePanel = preload("res://labs/character_lab/groom_studio_preview/studio_bundle_panel.gd")
const TiedPanel = preload("res://labs/character_lab/groom_studio_preview/studio_tied_panel.gd")
const AccessoryPanel = preload("res://labs/character_lab/groom_studio_preview/studio_accessory_panel.gd")
signal changed(message: String)
signal selection_changed
signal status_changed(message: String)
signal gather_requested(fraction: float)
signal braid_requested(turns: int, radius: float)
signal braid_selection_requested(turns: int, radius: float)
signal braid_view_requested
signal attachment_requested(fraction: float)
signal attachment_step_requested
var editor: Edit
var brush: Brush
var before_edit: Callable
var group_list: ItemList
var bundle_panel: BundlePanel
var bundle_button: Button
var tied_panel: TiedPanel
var tied_button: Button
var accessory_panel: AccessoryPanel
var accessory_button: Button
var _group_tools: VBoxContainer
var free_only: CheckBox
var management: VBoxContainer
var empty_groups: Label
var name_field: LineEdit
var fraction_slider: HSlider
var turns: SpinBox
var braid_radius: SpinBox
var attachment_step_button: Button
var precision_selection: CheckBox
var selection_mode: OptionButton
var move_existing: CheckButton
var new_group_button: Button
var create_button: Button
var clear_button: Button
var select_button: Button
var add_button: Button
var remove_button: Button
var rename_button: Button
var delete_button: Button
var selection_count: Label
var action_hint: Label
var feedback: Label
var attachment_toggle: Button
var braid_toggle: Button
var attachment_controls: VBoxContainer
var braid_controls: VBoxContainer
var _gather_button: Button
var _attachment_button: Button
var _braid_group_button: Button
var _braid_selection_button: Button
var _selected_id: int = -1
var _last_groups: Dictionary = {}
var _last_document: Set
var _transfer_selection: Array[int] = []


func build(session: Edit, tools: Brush, prepare: Callable) -> void:
	editor = session
	brush = tools
	before_edit = prepare
	add_theme_constant_override("separation",4)
	var header := HBoxContainer.new()
	add_child(header)
	new_group_button = _button("＋ Groupe",new_group,header)
	new_group_button.tooltip_text = "Nouveau groupe"
	new_group_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_group_button.custom_minimum_size.y = 36
	tied_button = _button("Attacher…",Callable(),header)
	tied_button.toggle_mode = true
	tied_button.toggled.connect(_toggle_tied)
	bundle_button = _button("Tresser…",Callable(),header)
	bundle_button.toggle_mode = true
	bundle_button.toggled.connect(_toggle_bundle)
	accessory_button = _button("Liens…",Callable(),header)
	accessory_button.toggle_mode = true
	accessory_button.toggled.connect(_toggle_accessories)
	bundle_panel = BundlePanel.new()
	add_child(bundle_panel)
	bundle_panel.build()
	bundle_panel.hide()
	tied_panel = TiedPanel.new()
	add_child(tied_panel)
	tied_panel.build()
	tied_panel.hide()
	accessory_panel = AccessoryPanel.new()
	add_child(accessory_panel)
	accessory_panel.build(editor,before_edit)
	accessory_panel.changed.connect(func(message: String) -> void: changed.emit(message))
	accessory_panel.status_changed.connect(func(message: String) -> void: status_changed.emit(message))
	accessory_panel.selection_requested.connect(_select_accessory_members)
	accessory_panel.hide()
	_group_tools = VBoxContainer.new()
	_group_tools.add_theme_constant_override("separation",4)
	add_child(_group_tools)
	empty_groups = _note(_group_tools,"Aucun groupe enregistré")
	group_list = ItemList.new()
	group_list.custom_minimum_size.y = 76
	group_list.fixed_icon_size = Vector2i(12,12)
	group_list.tooltip_text = "Cliquez sur un groupe pour sélectionner ses guides."
	group_list.item_selected.connect(_choose_group)
	_group_tools.add_child(group_list)
	group_list.add_theme_color_override("font_color",get_theme_color("font_color","Label"))
	_build_name_row()
	_build_management()
	_build_selection_controls()
	action_hint = _note(_group_tools,"")
	feedback = _note(_group_tools,"")
	_build_advanced()
	refresh()


func _build_name_row() -> void:
	var name_row := HBoxContainer.new()
	_group_tools.add_child(name_row)
	name_field = LineEdit.new()
	name_field.placeholder_text = "Nom du groupe"
	name_field.max_length = Set.MAX_GROUP_NAME_LENGTH
	name_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(name_field)
	name_field.text_changed.connect(func(_value: String) -> void: sync_selection())
	create_button = _button("Créer",create_group,name_row)
	create_button.tooltip_text = "Créer le groupe à partir des guides sélectionnés"


func _build_selection_controls() -> void:
	var selection_row := HBoxContainer.new()
	_group_tools.add_child(selection_row)
	selection_mode = OptionButton.new()
	selection_mode.add_item("Pinceau : ajouter")
	selection_mode.add_item("Pinceau : retirer")
	selection_mode.select(0)
	selection_mode.tooltip_text = "Mode du pinceau de sélection"
	selection_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selection_row.add_child(selection_mode)
	clear_button = _button("Effacer",clear_selection,selection_row)
	clear_button.tooltip_text = "Effacer uniquement la sélection temporaire"
	var filters := HBoxContainer.new()
	_group_tools.add_child(filters)
	free_only = CheckBox.new()
	free_only.text = "Guides libres"
	free_only.tooltip_text = "Ignore les guides déjà groupés lors de l’ajout au pinceau. Désactivez pour sélectionner des guides à transférer."
	free_only.button_pressed = true
	free_only.toggled.connect(func(enabled: bool) -> void:
		brush.free_only = enabled
		sync_selection()
	)
	brush.free_only = true
	filters.add_child(free_only)
	precision_selection = CheckBox.new()
	precision_selection.text = "1 guide / clic"
	precision_selection.tooltip_text = "Sélection précise : un seul guide par clic."
	filters.add_child(precision_selection)
	selection_count = _note(_group_tools,"")
	_note(_group_tools,"Turquoise : sélection · Doré : libre")
	move_existing = CheckButton.new()
	move_existing.text = "Autoriser le transfert"
	move_existing.tooltip_text = "Déplace explicitement les guides sélectionnés depuis leurs anciens groupes, dans la même transaction."
	_group_tools.add_child(move_existing)
	move_existing.toggled.connect(_set_transfer)


func _build_management() -> void:
	management = VBoxContainer.new()
	management.add_theme_constant_override("separation",4)
	_group_tools.add_child(management)
	select_button = _button("Sélectionner les membres",select_members,management)
	var membership := HBoxContainer.new()
	management.add_child(membership)
	add_button = _button("Ajouter",add_members,membership)
	remove_button = _button("Retirer",remove_members,membership)
	add_button.tooltip_text = "Ajouter la sélection au groupe actif"
	remove_button.tooltip_text = "Retirer la sélection du groupe actif"
	var names := HBoxContainer.new()
	management.add_child(names)
	rename_button = _button("Renommer",rename_group,names)
	delete_button = _button("Supprimer",delete_group,names)
	delete_button.tooltip_text = "Supprimer le groupe sans supprimer les guides"
	for button: Button in [add_button,remove_button,rename_button,delete_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _build_advanced() -> void:
	attachment_toggle = _button("▸ Attaches",Callable(),_group_tools)
	attachment_toggle.toggle_mode = true
	attachment_controls = VBoxContainer.new()
	_group_tools.add_child(attachment_controls)
	attachment_controls.hide()
	attachment_toggle.toggled.connect(func(enabled: bool) -> void:
		attachment_controls.visible = enabled
		attachment_toggle.text = "▾ Attaches" if enabled else "▸ Attaches"
	)
	var amount := _note(attachment_controls,"Attache à 70 % de la longueur")
	fraction_slider = HSlider.new()
	fraction_slider.min_value = 0.25
	fraction_slider.max_value = 1.0
	fraction_slider.step = 0.05
	fraction_slider.value = 0.7
	attachment_controls.add_child(fraction_slider)
	fraction_slider.value_changed.connect(func(value: float) -> void: amount.text="Attache à %.0f %% de la longueur"%(value*100.0))
	_gather_button = _button("Choisir le point d'attache",func() -> void: gather_requested.emit(fraction_slider.value),attachment_controls)
	_note(attachment_controls,"Attache géométrique au repos, sans élastique physique. Un clic dans la vue fixe le point.")
	_attachment_button = _button("Tester l'attache physique",func() -> void: attachment_requested.emit(fraction_slider.value),attachment_controls)
	attachment_step_button = _button("Avancer l'attache · 1/60 s",func() -> void: attachment_step_requested.emit(),attachment_controls)
	attachment_step_button.disabled = true
	braid_toggle = _button("▸ Tresse précise (3 guides)",Callable(),_group_tools)
	braid_toggle.toggle_mode = true
	braid_controls = VBoxContainer.new()
	_group_tools.add_child(braid_controls)
	braid_controls.hide()
	braid_toggle.toggled.connect(func(enabled: bool) -> void:
		braid_controls.visible = enabled
		braid_toggle.text = "▾ Tresse précise (3 guides)" if enabled else "▸ Tresse précise (3 guides)"
	)
	_note(braid_controls,"Choisir exactement 3 guides longs compatibles.")
	turns = SpinBox.new()
	turns.min_value = 1
	turns.max_value = 4
	turns.step = 1
	turns.value = 1
	turns.suffix = " tours"
	braid_controls.add_child(turns)
	braid_radius = SpinBox.new()
	braid_radius.min_value = 0.5
	braid_radius.max_value = 15
	braid_radius.step = 0.5
	braid_radius.value = 2
	braid_radius.suffix = " mm"
	braid_controls.add_child(braid_radius)
	_braid_group_button = _button("Tresser le groupe (3 guides)",func() -> void: braid_requested.emit(int(turns.value),braid_radius.value*0.001),braid_controls)
	_braid_selection_button = _button("Tresser sélection (3)",func() -> void: braid_selection_requested.emit(int(turns.value),braid_radius.value*0.001),braid_controls)
	_button("Voir les 3 brins en couleur",func() -> void: braid_view_requested.emit(),braid_controls)


func _note(parent: Control, message: String) -> Label:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",12)
	parent.add_child(label)
	return label


func _button(label: String, action: Callable, parent: Control = null) -> Button:
	var button := Button.new()
	button.text = label
	if parent==null:
		add_child(button)
	else:
		parent.add_child(button)
	if action.is_valid():
		button.pressed.connect(action)
	return button


func _groups() -> Dictionary:
	return editor.document.groups() if editor.document!=null else {}


func _default_name(groups: Dictionary) -> String:
	var names: Array[String] = []
	for group: Dictionary in groups.values():
		names.append(group.name.strip_edges().to_lower())
	var number: int = 1
	while names.has("groupe %d"%number):
		number += 1
	return "Groupe %d"%number


func refresh() -> void:
	if group_list==null:
		return
	var groups: Dictionary = _groups()
	var changed_document: bool = editor.document!=_last_document
	if changed_document:
		_selected_id = -1
		move_existing.set_pressed_no_signal(false)
	if groups!=_last_groups or changed_document or (group_list.item_count==0 and groups.is_empty()):
		_last_groups = groups.duplicate(true)
		_last_document = editor.document
		_rebuild_list(groups)
		bundle_panel.refresh(groups,changed_document)
		tied_panel.refresh(groups,changed_document)
		name_field.text = groups[_selected_id].name if groups.has(_selected_id) else _default_name(groups)
	sync_selection()


func _rebuild_list(groups: Dictionary) -> void:
	group_list.clear()
	var ids: Array = groups.keys()
	ids.sort()
	if not groups.has(_selected_id):
		_selected_id = -1
		_set_free_only(true)
	for id: int in ids:
		var swatch := Image.create(12,12,false,Image.FORMAT_RGBA8)
		swatch.fill(Backend.group_color(id))
		var index: int = group_list.add_item("%s · %d"%[groups[id].name,groups[id].members.size()],ImageTexture.create_from_image(swatch))
		group_list.set_item_metadata(index,id)
		if id==_selected_id:
			group_list.select(index)
			group_list.ensure_current_is_visible()
	empty_groups.visible = groups.is_empty()
	group_list.visible = not groups.is_empty()
	group_list.custom_minimum_size.y = clampi(groups.size(),1,3)*26+8


func active_group_id() -> int:
	return _selected_id


func _set_free_only(enabled: bool) -> void:
	free_only.set_pressed_no_signal(enabled)
	brush.free_only = enabled


func _choose_group(index: int) -> void:
	_selected_id = int(group_list.get_item_metadata(index))
	var groups: Dictionary = _groups()
	name_field.text = groups[_selected_id].name
	move_existing.set_pressed_no_signal(false)
	_set_free_only(false)
	feedback.text = ""
	select_members()


func active_members() -> Array[int]:
	var result: Array[int] = []
	var groups: Dictionary = _groups()
	if groups.has(_selected_id):
		result.assign(groups[_selected_id].members)
	return result


## Selection is transient; refreshing the controls never changes it or emits
## a selection signal. The studio calls this after its brush updates.
func sync_selection() -> void:
	if selection_count==null or action_hint==null:
		return
	var groups: Dictionary = _groups()
	var has_group: bool = groups.has(_selected_id)
	var selected: int = brush.selected.size()
	management.visible = has_group
	create_button.visible = not has_group
	move_existing.visible = _overlap_count(_selected_id if has_group else -1)>0
	var members: Array[int] = active_members()
	var overlap: int = _overlap_count(-1)
	var outside_active: int = _overlap_count(_selected_id)
	var relevant_overlap: int = outside_active if has_group else overlap
	if move_existing.button_pressed and (brush.selected!=_transfer_selection or relevant_overlap==0):
		move_existing.set_pressed_no_signal(false)
	var selected_members: int = 0
	for id: int in brush.selected:
		if members.has(id):
			selected_members += 1
	selection_count.text = "%d guides sélectionnés · %d groupes"%[selected,groups.size()]
	clear_button.disabled = selected==0
	new_group_button.disabled = bundle_button.button_pressed or tied_button.button_pressed or accessory_button.button_pressed or editor.document==null
	create_button.disabled = editor.document==null or selected==0 or name_field.text.strip_edges().is_empty()
	select_button.disabled = not has_group or members.is_empty()
	add_button.disabled = not has_group or selected==selected_members
	remove_button.disabled = not has_group or selected_members==0
	rename_button.disabled = not has_group or name_field.text.strip_edges().is_empty()
	delete_button.disabled = not has_group
	move_existing.disabled = selected==0 or relevant_overlap==0
	_gather_button.disabled = members.size()<2
	_attachment_button.disabled = members.size()<2
	_braid_group_button.disabled = members.size()!=3
	_braid_selection_button.disabled = selected!=3
	if selected==0:
		if has_group:
			action_hint.text = "Groupe actif : %d guides. Sélectionnez ses membres ou peignez de nouveaux guides."%members.size()
		else:
			action_hint.text = "Peignez les guides libres, puis créez le groupe." if free_only.button_pressed else "Peignez les guides, puis créez le groupe."
	elif relevant_overlap>0:
		action_hint.text = "%d guides déjà groupés ailleurs. Retirez-les de la sélection ou autorisez leur transfert."%relevant_overlap
		if move_existing.button_pressed:
			action_hint.text = "Transfert autorisé pour la prochaine création ou addition. Les anciens groupes seront conservés."
	elif has_group and selected==selected_members:
		action_hint.text = "Membres du groupe sélectionnés. Peignez d’autres guides pour les ajouter."
	else:
		action_hint.text = "Sélection disponible : ajoutez-la au groupe actif." if has_group else "Sélection disponible : créez le groupe."


func _set_transfer(enabled: bool) -> void:
	_transfer_selection = brush.selected.duplicate() if enabled else []
	sync_selection()


func _overlap_count(destination: int) -> int:
	if editor.document==null:
		return 0
	var count: int = 0
	for id: int in brush.selected:
		var group: int = editor.document.group_of(id)
		if group>=0 and group!=destination:
			count += 1
	return count


func _report(message: String) -> void:
	feedback.text = message
	status_changed.emit(message)


func new_group() -> void:
	bundle_button.button_pressed = false
	tied_button.button_pressed = false
	accessory_button.button_pressed = false
	before_edit.call()
	_selected_id = -1
	group_list.deselect_all()
	_set_free_only(true)
	name_field.text = _default_name(_groups())
	brush.selected.clear()
	move_existing.set_pressed_no_signal(false)
	selection_mode.select(0)
	selection_mode.item_selected.emit(0)
	sync_selection()
	selection_changed.emit()
	_report("Nouveau groupe : sélectionnez les guides, puis cliquez sur Créer.")


func _apply(groups: Dictionary, message: String) -> bool:
	if not editor.begin():
		_report("Modification impossible : terminez le geste en cours.")
		return false
	if not editor.update_groups(groups):
		editor.cancel()
		_report("Groupement refusé : données invalides ou appartenance multiple.")
		return false
	if not editor.commit():
		_report("Modification du groupe non enregistrée.")
		return false
	move_existing.set_pressed_no_signal(false)
	refresh()
	feedback.text = message
	changed.emit(message)
	return true


## Only explicit opt-in permits transferring existing memberships. The
## candidate is not committed until all group edits validate together.
func _prepare_members(groups: Dictionary, destination: int) -> bool:
	var overlap: int = _overlap_count(destination)
	if overlap==0:
		return true
	if not move_existing.button_pressed or brush.selected!=_transfer_selection:
		_report("%d guides appartiennent déjà à un autre groupe. Retirez-les de la sélection ou cochez « Autoriser le transfert »."%overlap)
		return false
	for group_id: int in groups:
		if group_id==destination:
			continue
		for id: int in brush.selected:
			groups[group_id].members.erase(id)
	return true


func create_group() -> bool:
	before_edit.call()
	if editor.document==null or brush.selected.is_empty() or name_field.text.strip_edges().is_empty():
		_report("Sélectionner des guides et saisir un nom.")
		return false
	var groups: Dictionary = _groups()
	var id: int = 0
	while groups.has(id):
		id += 1
	var moved: int = _overlap_count(id)
	if not _prepare_members(groups,id):
		return false
	groups[id] = {"name":name_field.text.strip_edges(),"members":brush.selected.duplicate()}
	var previous: int = _selected_id
	_selected_id = id
	var message: String = "Groupe créé · %d guides. Ctrl+Z pour annuler."%brush.selected.size()
	if moved>0:
		message = "Groupe créé · %d guides transférés. Ctrl+Z pour annuler."%moved
	if not _apply(groups,message):
		_selected_id = previous
		sync_selection()
		return false
	_set_free_only(false)
	return true


func add_members() -> bool:
	before_edit.call()
	var groups: Dictionary = _groups()
	if not groups.has(_selected_id) or brush.selected.is_empty():
		_report("Choisir un groupe et des guides à ajouter.")
		return false
	var moved: int = _overlap_count(_selected_id)
	if not _prepare_members(groups,_selected_id):
		return false
	var members: Array = groups[_selected_id].members
	for id: int in brush.selected:
		if not members.has(id):
			members.append(id)
	return _apply(groups,"%d guides transférés vers le groupe."%moved if moved>0 else "Sélection ajoutée au groupe.")


func remove_members() -> bool:
	before_edit.call()
	var groups: Dictionary = _groups()
	if not groups.has(_selected_id):
		_report("Choisir le groupe à modifier.")
		return false
	for id: int in brush.selected:
		groups[_selected_id].members.erase(id)
	return _apply(groups,"Sélection retirée du groupe.")


func rename_group() -> bool:
	before_edit.call()
	var groups: Dictionary = _groups()
	if not groups.has(_selected_id) or name_field.text.strip_edges().is_empty():
		_report("Choisir un groupe et saisir son nom.")
		return false
	groups[_selected_id].name = name_field.text.strip_edges()
	return _apply(groups,"Groupe renommé.")


func delete_group() -> bool:
	before_edit.call()
	var groups: Dictionary = _groups()
	if not groups.erase(_selected_id):
		_report("Choisir le groupe à supprimer.")
		return false
	return _apply(groups,"Groupe supprimé; guides conservés.")


func select_members() -> void:
	before_edit.call()
	brush.selected = active_members()
	sync_selection()
	selection_changed.emit()


func clear_selection() -> void:
	before_edit.call()
	brush.selected.clear()
	move_existing.set_pressed_no_signal(false)
	sync_selection()
	selection_changed.emit()
	_report("Sélection effacée. Les groupes sont conservés.")

func _toggle_bundle(enabled: bool) -> void:
	if enabled:
		tied_button.button_pressed = false
		accessory_button.button_pressed = false
	else:
		bundle_panel.cancelled.emit()
		bundle_panel.reset_preview()
	_sync_mode()


func _toggle_tied(enabled: bool) -> void:
	if enabled:
		bundle_button.button_pressed = false
		accessory_button.button_pressed = false
	else:
		tied_panel.invalidated.emit(true)
		tied_panel.reset_preview()
	_sync_mode()


func _toggle_accessories(enabled: bool) -> void:
	if enabled:
		bundle_button.button_pressed = false
		tied_button.button_pressed = false
	_sync_mode()


func _select_accessory_members(members: Array[int]) -> void:
	before_edit.call()
	brush.selected = members.duplicate()
	sync_selection()
	selection_changed.emit()


func _sync_mode() -> void:
	var braided: bool = bundle_button.button_pressed
	var tied: bool = tied_button.button_pressed
	var accessories: bool = accessory_button.button_pressed
	accessory_panel.visible = accessories
	bundle_panel.visible = braided
	tied_panel.visible = tied
	_group_tools.visible = not (braided or tied or accessories)
	bundle_button.text = "Retour" if braided else "Tresser…"
	tied_button.text = "Retour" if tied else "Attacher…"
	accessory_button.text = "Retour" if accessories else "Liens…"
	new_group_button.disabled = braided or tied or accessories or editor.document==null
