extends Control
## Client-only navigation shell. Existing laboratories remain independent
## standalone scenes; inactive workspaces retain their draft and suspend
## processing and SubViewport drawing until selected again.
const MAIN_MENU: String = "res://ui/menus/main_menu.tscn"
const DNA = preload("res://systems/character/human_dna.gd")
const Profile = preload("res://systems/character/human_character_profile.gd")
const PROFILE_PATH: String = "user://ostravon_character_profile_v1.json"
const PLAYABLE_LAB: String = "res://labs/character_lab/character_playable_lab.tscn"
const CREATION: int = 4
const PREVIEW_WAIT: String = "Aperçu en cours · enregistrement disponible dès sa mise à jour."
const PATHS: Array[String] = [
	"res://labs/character_lab/character_lab.tscn",
	"res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn",
	"res://labs/animation_lab/animation_lab.tscn",
	"res://labs/character_lab/character_avatar_preview.tscn",
	"res://labs/character_lab/player_character_creator.tscn",
]
const TITLES: Array[String] = ["Identité avancée", "Groom Studio", "Animation Lab", "Avatar animé", "Création"]
const DESCRIPTIONS: Array[String] = [
	"Morphologie, visage, peau, coiffures classiques et prévisualisation des animations.",
	"Création et sculpture capillaire avancées, rendu, LOD et physique expérimentale. Identité commune.",
	"Clips, retargeting et contrôles de pose du squelette. Identité commune.",
	"Prévisualisation du personnage complet et de sa coiffure sur le squelette animé. Physique rigide provisoire.",
	"Création rapide : morphologie, visage, teint et coiffure. Aperçu automatique et profil partagé avec tous les ateliers.",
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
var profile: RefCounted = Profile.new()
var profile_path: String = PROFILE_PATH
var _load_confirmation: ConfirmationDialog
var _import_confirmation: ConfirmationDialog
var _workspace_anatomy: Dictionary = {}
var _profile_actions: Array[Button] = []

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var saved: RefCounted = Profile.load_profile(profile_path) if FileAccess.file_exists(profile_path) else null
	if saved!=null:
		profile = saved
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
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation",6)
	header.add_child(tabs)
	var group := ButtonGroup.new()
	_buttons.resize(TITLES.size())
	for i: int in [CREATION,0,1,2,3]:
		var button := Button.new()
		button.name = "Workspace%d"%i
		button.text = TITLES[i]
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size.y = 40
		button.pressed.connect(select_workspace.bind(i))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(button)
		_buttons[i] = button
	_description = Label.new()
	_description.theme_type_variation = &"MutedLabel"
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(_description)
	var profile_row := HBoxContainer.new()
	header.add_child(profile_row)
	for item: Array in [["Enregistrer le personnage",save_profile],["Charger le personnage",_request_load],["Importer anciens fichiers",_request_import]]:
		var button := Button.new()
		button.text = item[0]
		button.pressed.connect(item[1])
		profile_row.add_child(button)
		if item[1]==save_profile:
			_profile_actions.append(button)
	if ResourceLoader.exists(PLAYABLE_LAB):
		var play := Button.new()
		play.name = "PlayCharacter"
		play.text = "Enregistrer et tester en jeu"
		play.pressed.connect(_open_playable)
		profile_row.add_child(play)
		_profile_actions.append(play)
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
	_confirm_exit.dialog_text = "Les brouillons restent disponibles entre les onglets, mais pas après la fermeture du Character Lab. Enregistrez le personnage complet avant de quitter."
	_confirm_exit.ok_button_text = "Quitter"
	_confirm_exit.cancel_button_text = "Rester"
	_confirm_exit.confirmed.connect(_return_to_menu)
	add_child(_confirm_exit)
	_load_confirmation = ConfirmationDialog.new()
	_load_confirmation.title = "Charger le personnage sauvegardé ?"
	_load_confirmation.dialog_text = "Les brouillons actuels seront remplacés uniquement si le profil est valide."
	_load_confirmation.confirmed.connect(load_profile)
	add_child(_load_confirmation)
	_import_confirmation = ConfirmationDialog.new()
	_import_confirmation.title = "Importer les anciennes sauvegardes ?"
	_import_confirmation.dialog_text = "Les fichiers locaux d’identité et de coiffure seront importés dans le brouillon. Les originaux ne seront pas modifiés. Enregistrez d’abord le profil actuel si nécessaire."
	_import_confirmation.confirmed.connect(import_legacy_saves)
	add_child(_import_confirmation)
	select_workspace(CREATION)
	if saved==null and FileAccess.file_exists(profile_path):
		_set_status("Profil sauvegardé invalide · brouillon neuf, fichier conservé.")

func _process(_delta: float) -> void:
	var blocked: bool = _capture_busy() or (active_index==CREATION and not workspaces[CREATION].preview_ready_cached())
	for button: Button in _profile_actions:
		button.disabled = blocked
	if not blocked and _status.text==PREVIEW_WAIT:
		_set_status("")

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
	if index==CREATION:
		workspace.suspend_preview()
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
	if index==CREATION:
		workspace.resume_preview()

func _anatomy_key(dna: RefCounted) -> Dictionary:
	return {"morphs":dna.morphs.duplicate(),"skin":dna.skin,"face":dna.face.to_dictionary(),"surface":dna.surface.to_dictionary()}

## Commit only the fields owned by the active editor.
func _collect_active() -> bool:
	if active_index<0:
		return true
	var candidate: RefCounted = profile.snapshot()
	if candidate==null:
		return false
	var workspace: Control = workspaces[active_index]
	match active_index:
		CREATION:
			candidate = workspace.profile.snapshot()
			if candidate==null:
				return false
		0:
			if not candidate.import_legacy_identity(workspace._dna.to_dictionary()):
				return false
		1:
			workspace._finish_stroke(true)
			workspace._stop_physics()
			if not candidate.import_groom(workspace.identity.groom.to_dictionary()):
				return false
			candidate.dna.morphs = workspace.identity.morphs.duplicate()
			candidate.dna.skin = workspace.identity.skin
			candidate.dna.face = workspace.identity.face
			candidate.dna.surface = workspace.identity.surface
			var settings: Dictionary = candidate.render_settings.duplicate(true)
			settings.merge(workspace.profile_material_settings(),true)
			if not candidate.set_render_settings(settings):
				return false
		2:
			candidate.dna.morphs = workspace.identity.morphs.duplicate()
	var validated: RefCounted = candidate.snapshot()
	if validated==null:
		return false
	profile = validated
	_workspace_anatomy[active_index] = _anatomy_key(profile.dna)
	return true

func _initial_identity(index: int) -> RefCounted:
	return profile.identity_for_groom() if index==1 else DNA.from_dictionary(profile.dna.to_dictionary())

func _sync_existing(index: int) -> bool:
	var workspace: Control = workspaces[index]
	if index==3 or index==CREATION:
		return workspace.set_profile(profile)
	var target: RefCounted = _initial_identity(index)
	if target==null:
		return false
	if index==1 and not workspace.apply_profile_material_settings(profile.render_settings):
		return false
	if _workspace_anatomy.get(index,{})==_anatomy_key(target):
		# Legacy hair can change independently of the anatomy.
		if index==0 and workspace._dna.to_dictionary()!=target.to_dictionary():
			workspace._dna = target
			workspace._refresh()
		return true
	match index:
		0:
			workspace._dna = target
			workspace._refresh()
		1:
			if not workspace.apply_profile_anatomy(target):
				return false
			workspace.morph_menu.select(workspace.morph_menu.item_count-1)
		2:
			workspace.select_clip(0)
			workspace.identity = target
			if not workspace.appearance.apply(target):
				return false
			for key: String in workspace.morph_controls:
				workspace.morph_controls[key].set_value_no_signal(target.morphs[key])
			workspace.visibility_bounds.morphology_changed()
			workspace._update_grounding_availability()
			workspace._update_walk_vertical_availability()
	_workspace_anatomy[index] = _anatomy_key(target)
	return true

func save_profile() -> bool:
	if active_index==CREATION and not workspaces[CREATION].is_preview_current():
		_set_status(PREVIEW_WAIT)
		return false
	if _capture_busy() or not _collect_active() or not profile.save(profile_path):
		_set_status("Sauvegarde du profil refusée · fichier précédent conservé.")
		return false
	_set_status("Personnage complet enregistré.")
	return true

func _open_playable() -> void:
	# Explicit save before leaving authoring. The game test loads this file.
	if profile_path!=PROFILE_PATH or not save_profile():
		return
	var result: Error = get_tree().change_scene_to_file(PLAYABLE_LAB)
	if result!=OK:
		_set_status("Impossible de lancer le test de jeu.")

func _request_load() -> void:
	if not _capture_busy():
		_load_confirmation.popup_centered(Vector2i(530,190))

func load_profile() -> bool:
	var candidate: RefCounted = Profile.load_profile(profile_path)
	if not _replace_profile(candidate):
		return false
	_set_status("Personnage complet rechargé.")
	return true

func _request_import() -> void:
	if not _capture_busy():
		_import_confirmation.popup_centered(Vector2i(530,190))

func _read_legacy_file(path: String) -> Variant:
	var file := FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()>Profile.MAX_BYTES:
		return null
	var data: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return data

## Import is explicit; validate every present file before replacing drafts.
func import_legacy_saves() -> bool:
	if _capture_busy() or not _collect_active():
		return false
	var candidate: RefCounted = profile.snapshot()
	var found: bool = false
	for version: int in range(8,0,-1):
		var path: String = "user://character_lab_dna_v%d.json"%version
		if not FileAccess.file_exists(path):
			continue
		found = true
		if not candidate.import_legacy_identity(_read_legacy_file(path)):
			_set_status("Ancienne identité invalide · brouillons conservés.")
			return false
		break
	const OLD_GROOM: String = "user://groom_studio_preview.json"
	if FileAccess.file_exists(OLD_GROOM):
		found = true
		if not candidate.import_groom(_read_legacy_file(OLD_GROOM)):
			_set_status("Ancienne coiffure invalide · brouillons conservés.")
			return false
	if not found:
		_set_status("Aucune ancienne sauvegarde locale.")
		return false
	if not _replace_profile(candidate.snapshot()):
		return false
	_set_status("Anciennes sauvegardes importées · originaux inchangés.")
	return true

func _replace_profile(candidate: RefCounted) -> bool:
	if candidate==null or _capture_busy():
		_set_status("Profil incompatible ou absent · brouillons conservés.")
		return false
	if workspaces.has(CREATION):
		workspaces[CREATION].suspend_preview()
	for workspace: Control in workspaces.values():
		_content.remove_child(workspace)
		workspace.queue_free()
	workspaces.clear()
	_viewport_modes.clear()
	_workspace_anatomy.clear()
	active_index = -1
	profile = candidate
	if not select_workspace(CREATION):
		return false
	return true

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
	if not _collect_active():
		_restore_selection()
		_set_status("Profil invalide · changement d’atelier refusé.")
		return false
	_changing = true
	if index==1 and workspaces.has(index):
		var expected: Variant = profile.advanced_groom.to_dictionary() if profile.advanced_groom!=null else null
		if expected==null or workspaces[index].identity.groom.to_dictionary()!=expected:
			var obsolete: Control = workspaces[index]
			_content.remove_child(obsolete)
			obsolete.queue_free()
			workspaces.erase(index)
			_viewport_modes.erase(index)
			_workspace_anatomy.erase(index)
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
		var initial: RefCounted = _initial_identity(index)
		if initial==null:
			workspace.free()
			_changing = false
			_restore_selection()
			return false
		if index==0:
			workspace.set("_dna",initial)
		elif index==CREATION:
			workspace.embedded = true
			workspace.profile = profile.snapshot()
		elif index==3:
			workspace.set_profile(profile)
		else:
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
				workspace.apply_profile_material_settings(profile.render_settings)
			elif index==2:
				for key: String in workspace.morph_controls:
					workspace.morph_controls[key].set_value_no_signal(initial.morphs[key])
		_workspace_anatomy[index] = _anatomy_key(initial)
	else:
		if not _sync_existing(index):
			_changing = false
			_restore_selection()
			_set_status("Mise à jour de l’atelier refusée.")
			return false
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
