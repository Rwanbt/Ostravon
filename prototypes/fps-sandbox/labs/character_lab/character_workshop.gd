extends Control
## Client-only navigation shell. Existing laboratories remain independent
## standalone scenes; inactive workspaces retain their draft and suspend
## processing and SubViewport drawing until selected again.
const MAIN_MENU: String = "res://ui/menus/main_menu.tscn"
const DNA = preload("res://systems/character/human_dna.gd")
const PATHS: Array[String] = [
	"res://labs/character_lab/character_lab.tscn",
	"res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn",
	"res://labs/animation_lab/animation_lab.tscn",
]
const TITLES: Array[String] = ["Identité", "Groom Studio", "Animation Lab"]
const DESCRIPTIONS: Array[String] = [
	"Morphologie, visage, peau, coiffures classiques et prévisualisation des animations.",
	"Création et sculpture capillaire avancées, rendu, LOD et physique expérimentale. Copie initiale de l’identité.",
	"Clips, retargeting et contrôles de pose du squelette. Copie initiale de l’identité.",
]
var active_index: int = -1
var workspaces: Dictionary = {}
var _viewport_modes: Dictionary = {}
var _content: Control
var _buttons: Array[Button] = []
var _description: Label
var _status: Label
var _confirm_exit: ConfirmationDialog
var _changing: bool = false

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var background := ColorRect.new()
	background.color = Color("#12171d")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	var layout := VBoxContainer.new()
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.add_theme_constant_override("separation", 0)
	add_child(layout)
	var panel := PanelContainer.new()
	layout.add_child(panel)
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	panel.add_child(header)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	header.add_child(actions)
	var back := Button.new()
	back.name = "ReturnToMainMenu"
	back.text = "‹ Menu principal"
	back.pressed.connect(request_exit)
	actions.add_child(back)
	var brand := Label.new()
	brand.text = "CHARACTER LAB"
	brand.theme_type_variation = &"HeadingLabel"
	brand.add_theme_font_size_override("font_size", 20)
	actions.add_child(brand)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(space)
	var group := ButtonGroup.new()
	for i: int in TITLES.size():
		var button := Button.new()
		button.name = "Workspace%d"%i
		button.text = TITLES[i]
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size.y = 40
		button.pressed.connect(select_workspace.bind(i))
		actions.add_child(button)
		_buttons.append(button)
	_description = Label.new()
	_description.theme_type_variation = &"MutedLabel"
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(_description)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.hide()
	header.add_child(_status)
	_content = Control.new()
	_content.name = "WorkspaceContent"
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.clip_contents = true
	layout.add_child(_content)
	_confirm_exit = ConfirmationDialog.new()
	_confirm_exit.name = "ConfirmWorkshopExit"
	_confirm_exit.title = "Quitter le Character Lab ?"
	_confirm_exit.dialog_text = "Les brouillons restent disponibles entre les onglets, mais pas après la fermeture du Character Lab. Enregistrez votre identité et votre coiffure dans leurs ateliers avant de quitter."
	_confirm_exit.ok_button_text = "Quitter"
	_confirm_exit.cancel_button_text = "Rester"
	_confirm_exit.confirmed.connect(_return_to_menu)
	add_child(_confirm_exit)
	select_workspace(0)

func _capture_busy() -> bool:
	return workspaces.has(1) and is_instance_valid(workspaces[1]) and workspaces[1]._impostor_busy

func _restore_selection() -> void:
	if active_index>=0:
		_buttons[active_index].set_pressed_no_signal(true)

func _set_status(message: String) -> void:
	_status.text = message
	_status.visible = not message.is_empty()

func _suspend(index: int) -> void:
	var workspace: Control = workspaces[index]
	var modes: Dictionary = {}
	for child: Node in workspace.find_children("*","SubViewport",true,false):
		var viewport: SubViewport = child
		modes[viewport] = viewport.render_target_update_mode
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport_modes[index] = modes
	workspace.hide()
	workspace.process_mode = Node.PROCESS_MODE_DISABLED

func _resume(index: int) -> void:
	var workspace: Control = workspaces[index]
	workspace.process_mode = Node.PROCESS_MODE_INHERIT
	for viewport: Variant in _viewport_modes.get(index,{}):
		if is_instance_valid(viewport):
			viewport.render_target_update_mode = _viewport_modes[index][viewport]
	_viewport_modes.erase(index)
	workspace.show()

func _initial_identity() -> RefCounted:
	# A fresh specialist starts with a copy of the current identity; this is
	# not a live synchronization or a transfer of an edited advanced groom.
	if not workspaces.has(0):
		return null
	return DNA.from_dictionary(workspaces[0]._dna.to_dictionary())

func select_workspace(index: int) -> bool:
	if index<0 or index>=PATHS.size() or _changing:
		_restore_selection()
		return false
	if index==active_index:
		return true
	if _capture_busy():
		_restore_selection()
		_set_status("La génération d’atlas est en cours. Terminez-la avant de changer d’atelier.")
		return false
	_changing = true
	if not workspaces.has(index):
		var scene: PackedScene = load(PATHS[index]) as PackedScene
		if scene==null:
			_changing = false
			_restore_selection()
			_set_status("Impossible de charger cet atelier.")
			return false
		var workspace: Control = scene.instantiate() as Control
		if workspace==null:
			_changing = false
			_restore_selection()
			return false
		var initial: RefCounted
		if index>0:
			initial = _initial_identity()
			if initial!=null:
				workspace.set("identity",initial)
		if active_index>=0:
			_suspend(active_index)
		workspaces[index] = workspace
		_content.add_child(workspace)
		workspace.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if initial!=null:
			# The standalone labs assume neutral slider defaults. Reflect the
			# imported snapshot without invoking any retarget or morph callbacks.
			if index==1 and workspace.morph_menu!=null:
				var imported: OptionButton = workspace.morph_menu
				imported.add_item("Identité importée")
				imported.select(imported.item_count-1)
				imported.set_item_disabled(imported.item_count-1,true)
			elif index==2:
				for key: String in workspace.morph_controls:
					workspace.morph_controls[key].set_value_no_signal(initial.morphs[key])
	else:
		if active_index>=0:
			_suspend(active_index)
		_resume(index)
	active_index = index
	_buttons[index].set_pressed_no_signal(true)
	_description.text = DESCRIPTIONS[index]
	_set_status("")
	_changing = false
	return true

func request_exit() -> void:
	if _capture_busy():
		_set_status("Terminez la génération d’atlas avant de quitter.")
		return
	_confirm_exit.popup_centered(Vector2i(530,190))

func _return_to_menu() -> void:
	if _capture_busy():
		return
	var result: Error = get_tree().change_scene_to_file(MAIN_MENU)
	if result!=OK:
		_set_status("Impossible de revenir au menu principal.")
