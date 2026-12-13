extends Control
## Player-facing subset of the shared character profile. Editing is local;
## Automatic debounced staging; only the latest draft may be published.
const Profile = preload("res://systems/character/human_character_profile.gd")
const Avatar = preload("res://systems/character/human_preview_avatar.gd")
const Stage = preload("res://labs/shared/human_preview_stage.gd")
const Catalog = preload("res://systems/character/anatomy/human_catalog.gd")
const Presets = preload("res://systems/character/groom/legacy/human_groom_presets.gd")
const AdvancedRecipes = preload("res://systems/character/groom/data/advanced_groom_recipes.gd")
const AdvancedLibrary = preload("res://systems/character/groom/data/advanced_groom_library.gd")
const ADVANCED_THUMBNAIL_PATH = "res://assets/characters/human/hair/advanced_groom_thumbnails.png"
const ADVANCED_THUMBNAIL_IDS: Array[String] = ["straight_short_sweep","straight_side_part","straight_long_part","wavy_soft","wavy_long","curl_3a","coil_4a","coil_4c"]
const PROFILE_PATH = "user://ostravon_character_profile_v1.json"
const MENU = "res://ui/menus/main_menu.tscn"
const PLAY = "res://labs/character_lab/character_playable_lab.tscn"
const PREVIEW_DEBOUNCE_MS: int = 150
const MORPHS: Array = [["gender","Silhouette"],["height","Taille"],["weight","Corpulence"],["muscle","Musculature"],["shoulders","Épaules"],["head_width","Largeur du visage"],["jaw_width","Mâchoire"],["nose_width","Nez"],["mouth_width","Bouche"],["face_age","Âge apparent"]]
const HAIR_NAMES: Array[String] = ["Bald","Buzz cut","Crew cut","Side part","Undercut / swept back","Fringe","Curly crop","Long hair"]
const HAIR_LABELS: Array[String] = ["Rasé","Très court","Court","Raie latérale","Plaqué arrière","Frange","Bouclé","Long"]
var profile_path: String = PROFILE_PATH
var embedded: bool = false
var profile: RefCounted
var preview := Stage.new()
var avatar: Avatar
var _pending: Avatar
var _pending_profile: RefCounted
var _shown: Dictionary = {}
var _saved: Dictionary = {}
var _sliders: Dictionary = {}
var _values: Dictionary = {}
var _iris_left: ColorPickerButton
var _iris_right: ColorPickerButton
var _link_irises: CheckButton
var _skin: ColorPickerButton
var _pigment: ColorPickerButton
var _hair: OptionButton
var _advanced_menu: OptionButton
var _advanced_length: SpinBox
var _advanced_apply: Button
var _advanced_details: Label
var _advanced_thumbnail: TextureRect
var _advanced_atlas: Texture2D
var _advanced_ids: Array[String] = []
var _advanced_choice: String = ""
var _advanced_scale: float = 1.0
var _status: Label
var _apply: Button
var _save: Button
var _play: Button
var _exit: ConfirmationDialog
var _replace: ConfirmationDialog
var _choice: int = -1
var _syncing: bool = false
var _preview_due_ms: int = -1
var _suspended: bool = false
var _revision: int = 0
var _shown_revision: int = -1

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if profile==null:
		profile = Profile.load_profile(profile_path) if FileAccess.file_exists(profile_path) else null
	if profile==null:
		profile = Profile.new()
	else:
		var supplied: RefCounted = profile.snapshot()
		profile = supplied if supplied!=null else Profile.new()
		if not embedded and supplied!=null:
			_saved = profile.to_dictionary()
	var bg := ColorRect.new()
	bg.color = Color("#171b1e")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var layout := VBoxContainer.new()
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.offset_left = 20
	layout.offset_right = -20
	layout.offset_top = 16
	layout.offset_bottom = -16
	layout.add_theme_constant_override("separation",12)
	add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	if not embedded:
		_button(header,"‹ Menu principal",request_exit)
		var title := Label.new()
		title.text = "CRÉER MON PERSONNAGE"
		title.theme_type_variation = &"HeadingLabel"
		title.add_theme_font_size_override("font_size",24)
		header.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	_button(header,"Corps",func(): preview.frame(Vector3(0,0.9,0),3.2,true))
	_button(header,"Visage",func(): preview.frame(Vector3(0,1.58,0),1.0,true))
	_button(header,"Tourner",func(): preview.yaw += PI/2; preview.frame(preview.target,preview.distance))
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(split)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 340
	split.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fields.add_theme_constant_override("separation",8)
	scroll.add_child(fields)
	_heading(fields,"01   Morphologie")
	for row: Array in MORPHS:
		if row[0]=="head_width":
			_heading(fields,"02   Visage")
		var line := HBoxContainer.new()
		fields.add_child(line)
		var label := Label.new()
		label.text = row[1]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(label)
		var value := Label.new()
		value.theme_type_variation = &"MetricLabel"
		line.add_child(value)
		var slider := HSlider.new()
		slider.min_value = 0.0 if Catalog.META[row[0]].one_sided else -1.0
		slider.max_value = 1.0
		slider.step = 0.01
		slider.custom_minimum_size.y = 20
		fields.add_child(slider)
		_sliders[row[0]] = slider
		_values[row[0]] = value
		slider.value_changed.connect(_morph_changed.bind(row[0]))
	_heading(fields,"03   Yeux")
	_link_irises = CheckButton.new()
	_link_irises.text = "Même couleur pour les deux yeux"
	fields.add_child(_link_irises)
	_iris_left = _color_row(fields,"Iris gauche")
	_iris_right = _color_row(fields,"Iris droit")
	_link_irises.toggled.connect(_iris_link_changed)
	_iris_left.color_changed.connect(_iris_changed.bind("l"))
	_iris_right.color_changed.connect(_iris_changed.bind("r"))
	_heading(fields,"04   Peau et coiffure")
	_skin = _color_row(fields,"Teint")
	_skin.color_changed.connect(_skin_changed)
	_heading(fields,"05   Coiffures")
	_hair = OptionButton.new()
	fields.add_child(_hair)
	_hair.item_selected.connect(_hair_selected)
	_build_advanced_library(fields)
	_pigment = _color_row(fields,"Couleur des cheveux")
	_pigment.color_changed.connect(_pigment_changed)
	var help := Label.new()
	help.text = "Les coupes classiques restent disponibles. La bibliothèque avancée génère des guides éditables dans Groom Studio. Remplacer une coiffure avancée nécessite une confirmation."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.theme_type_variation = &"MutedLabel"
	fields.add_child(help)
	var view := VBoxContainer.new()
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(view)
	preview.build(view)
	preview.model.free()
	preview.model = null
	preview.container.gui_input.connect(func(event: InputEvent):
		if preview.handle_input(event):
			preview.container.accept_event()
	)
	var tip := Label.new()
	tip.text = "Clic droit : orbite   ·   Molette : zoom   ·   Clic milieu : déplacement"
	tip.theme_type_variation = &"MutedLabel"
	view.add_child(tip)
	var footer := HBoxContainer.new()
	layout.add_child(footer)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(_status)
	_apply = _button(footer,"Réessayer l’aperçu",refresh_preview)
	_save = _button(footer,"Enregistrer",save_profile)
	_play = _button(footer,"Tester en jeu",test_game)
	_play.theme_type_variation = &"PrimaryButton"
	_save.visible = not embedded
	_play.visible = not embedded
	_exit = ConfirmationDialog.new()
	_exit.title = "Quitter la création ?"
	_exit.dialog_text = "Les modifications non enregistrées seront perdues."
	_exit.confirmed.connect(_leave)
	add_child(_exit)
	_replace = ConfirmationDialog.new()
	_replace.title = "Remplacer la coiffure avancée ?"
	_replace.dialog_text = "Cette action remplace les guides de la coiffure dans le brouillon. La sauvegarde reste intacte tant que vous n’enregistrez pas."
	_replace.confirmed.connect(_confirm_hair)
	_replace.canceled.connect(func(): _choice = -1; _advanced_choice = ""; _sync_controls())
	add_child(_replace)
	_sync_controls()
	_changed()

## Workshop transfers an independent draft, never a shared mutable profile.
func set_profile(value: RefCounted) -> bool:
	if value==null or not value.has_method("snapshot"):
		return false
	var candidate: RefCounted = value.snapshot()
	if candidate==null:
		return false
	if profile!=null and profile.to_dictionary()==candidate.to_dictionary():
		return true
	profile = candidate
	if is_node_ready():
		_choice = -1
		_advanced_choice = ""
		_replace.hide()
		_sync_controls()
		_changed()
	return true

func is_preview_current() -> bool:
	return is_instance_valid(avatar) and avatar.ready_to_sample and profile!=null and not is_instance_valid(_pending) and _shown==profile.to_dictionary()

## Cheap UI-only readiness for controlled edits. Persistence must use the
## exact dictionary check above (including externally modified drafts).
func preview_ready_cached() -> bool:
	return is_instance_valid(avatar) and avatar.ready_to_sample and not is_instance_valid(_pending) and _shown_revision==_revision

func suspend_preview() -> void:
	_suspended = true
	_preview_due_ms = -1
	# Avatar exits its tree and cooperatively cancels/joins its source job.
	if is_instance_valid(_pending):
		_pending.free()
	_pending = null
	_pending_profile = null
	_choice = -1
	_advanced_choice = ""
	if is_node_ready():
		_replace.hide()
		_sync_controls()
		_update_actions()

func resume_preview() -> void:
	_suspended = false
	if is_node_ready():
		if not is_preview_current():
			_changed()
		else:
			_update_actions()

func _heading(parent: Control, title: String) -> void:
	var label := Label.new()
	label.text = title
	label.theme_type_variation = &"HeadingLabel"
	label.add_theme_font_size_override("font_size",16)
	parent.add_child(label)

func _button(parent: Control,title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _color_row(parent: Control,title: String) -> ColorPickerButton:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var button := ColorPickerButton.new()
	button.edit_alpha = false
	button.custom_minimum_size = Vector2(70,32)
	row.add_child(button)
	return button

func _build_advanced_library(fields: VBoxContainer) -> void:
	_heading(fields,"Bibliothèque avancée · expérimentale")
	_advanced_menu = OptionButton.new()
	_advanced_menu.add_item("Choisir une coiffure avancée",0)
	_advanced_menu.set_item_disabled(0,true)
	for recipe: Dictionary in AdvancedRecipes.list_recipes():
		_advanced_ids.append(str(recipe.id))
		_advanced_menu.add_item(str(recipe.label),_advanced_ids.size())
	fields.add_child(_advanced_menu)
	_advanced_atlas = load(ADVANCED_THUMBNAIL_PATH) as Texture2D if ResourceLoader.exists(ADVANCED_THUMBNAIL_PATH) else null
	_advanced_thumbnail = TextureRect.new()
	_advanced_thumbnail.custom_minimum_size = Vector2(144,144)
	_advanced_thumbnail.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_advanced_thumbnail.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_advanced_thumbnail.tooltip_text = "Capture réelle du rendu jeu à 3 072 fibres, sur le modèle de référence. La densité visuelle reste expérimentale."
	fields.add_child(_advanced_thumbnail)
	_advanced_details = Label.new()
	_advanced_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_advanced_details.theme_type_variation = &"MutedLabel"
	fields.add_child(_advanced_details)
	var line := HBoxContainer.new()
	fields.add_child(line)
	var title := Label.new()
	title.text = "Longueur de la recette"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(title)
	_advanced_length = SpinBox.new()
	_advanced_length.min_value = 75
	_advanced_length.max_value = 125
	_advanced_length.step = 5
	_advanced_length.value = 100
	_advanced_length.suffix = " %"
	_advanced_length.custom_minimum_size.x = 100
	line.add_child(_advanced_length)
	_advanced_apply = _button(fields,"Appliquer la coiffure avancée",_request_advanced_hair)
	_advanced_menu.item_selected.connect(func(_index: int): _update_advanced_details())
	_advanced_length.value_changed.connect(func(_value: float): _update_advanced_details())
	_advanced_menu.select(0)
	_update_advanced_details()

func _selected_advanced_id() -> String:
	var index: int = _advanced_menu.selected-1
	return _advanced_ids[index] if index>=0 and index<_advanced_ids.size() else ""

func _update_advanced_details() -> void:
	var recipe: Dictionary = AdvancedRecipes.get_recipe(_selected_advanced_id())
	_advanced_apply.disabled = recipe.is_empty()
	var tile: int = ADVANCED_THUMBNAIL_IDS.find(_selected_advanced_id())
	_advanced_thumbnail.visible = tile>=0 and _advanced_atlas!=null
	_advanced_thumbnail.texture = null
	if _advanced_thumbnail.visible:
		var texture := AtlasTexture.new()
		texture.atlas = _advanced_atlas
		texture.region = Rect2((tile%4)*192,int(tile/4.0)*192,192,192)
		_advanced_thumbnail.texture = texture
	_advanced_length.editable = not recipe.is_empty()
	if recipe.is_empty():
		_advanced_details.text = "Sélectionnez une recette pour préparer ses guides."
		return
	_advanced_details.text = "%.1f cm · %d guides éditables · rendu jeu expérimental"%[float(recipe.length_m)*_advanced_length.value,int(recipe.guide_count)]

func _request_advanced_hair() -> void:
	if _syncing or _suspended or _replace.visible:
		return
	var id: String = _selected_advanced_id()
	if AdvancedRecipes.get_recipe(id).is_empty():
		return
	_choice = -1
	_advanced_choice = id
	_advanced_scale = _advanced_length.value*0.01
	if profile.advanced_groom!=null:
		_replace.popup_centered(Vector2i(500,180))
	else:
		_confirm_hair()

func _sync_controls() -> void:
	_syncing = true
	for key: String in _sliders:
		_sliders[key].set_value_no_signal(profile.dna.morphs[key])
		_values[key].text = "%+.2f"%profile.dna.morphs[key]
	_sync_irises()
	_skin.color = profile.dna.skin
	_pigment.color = profile.material_settings().get("color",profile.dna.hair.colors.hair_color) if profile.advanced_groom!=null else profile.dna.hair.colors.hair_color
	_hair.clear()
	_hair.add_item("Coiffure avancée conservée" if profile.advanced_groom!=null else "Coupe actuelle",0)
	for i: int in HAIR_LABELS.size():
		_hair.add_item(HAIR_LABELS[i],i+1)
	_hair.select(0)
	_syncing = false

func _morph_changed(value: float,key: String) -> void:
	if not _syncing and profile.dna.set_morph(key,value):
		_values[key].text = "%+.2f"%value
		_changed()

func _sync_irises() -> void:
	_iris_left.color = profile.dna.face.colors["iris_l"]
	_iris_right.color = profile.dna.face.colors["iris_r"]
	_link_irises.set_pressed_no_signal(_iris_left.color==_iris_right.color)
	_iris_right.disabled = _link_irises.button_pressed
	_iris_right.get_parent().visible = not _link_irises.button_pressed
	_iris_left.get_parent().get_child(0).text = "Couleur des yeux" if _link_irises.button_pressed else "Iris gauche"

func _iris_link_changed(linked: bool) -> void:
	if _syncing:
		return
	_iris_right.disabled = linked
	_iris_right.get_parent().visible = not linked
	_iris_left.get_parent().get_child(0).text = "Couleur des yeux" if linked else "Iris gauche"
	if linked:
		_iris_changed(_iris_left.color,"l")

func _iris_changed(value: Color, side: String) -> void:
	if _syncing or side not in ["l","r"] or (side=="r" and _link_irises.button_pressed):
		return
	if not is_finite(value.r) or not is_finite(value.g) or not is_finite(value.b):
		return
	var current: bool = is_preview_current() and not _suspended
	# Face style stores RGB8; use the same canonical color in preview/save.
	var color: Color = Color.html(Color(clampf(value.r,0.0,1.0),clampf(value.g,0.0,1.0),clampf(value.b,0.0,1.0)).to_html(false))
	var key: String = "iris_"+side
	profile.dna.face.colors[key] = color
	if _link_irises.button_pressed:
		profile.dna.face.colors["iris_r"] = color
	_iris_left.color = profile.dna.face.colors["iris_l"]
	_iris_right.color = profile.dna.face.colors["iris_r"]
	# Iris-only edits can update the resident shader directly, without
	# rebuilding anatomy or hair. Pending geometry edits use normal staging.
	if current and avatar.appearance.apply_face_style(profile.dna.face):
		var face_copy: RefCounted = profile.dna.face.get_script().new()
		if face_copy.read_dictionary(profile.dna.face.to_dictionary()):
			avatar.identity.face = face_copy
			_revision += 1
			_shown_revision = _revision
			_shown = profile.to_dictionary()
			_preview_due_ms = -1
			_status.text = "Aperçu prêt" if embedded else "Aperçu prêt · profil non enregistré"
			_update_actions()
			return
	_changed()

func _skin_changed(value: Color) -> void:
	if not _syncing:
		profile.dna.skin = Color(value.r,value.g,value.b)
		_changed()

func _pigment_changed(value: Color) -> void:
	if _syncing:
		return
	var color := Color(value.r,value.g,value.b)
	if profile.advanced_groom!=null:
		var settings: Dictionary = profile.render_settings.duplicate(true)
		settings["color"] = color
		if not profile.set_render_settings(settings):
			_status.text = "Couleur de cheveux refusée."
			return
	profile.dna.hair.colors.hair_color = color
	profile.dna.hair.colors.hair_tip_color = color
	_changed()

func _hair_selected(index: int) -> void:
	if _syncing or index<=0 or index>HAIR_NAMES.size():
		return
	_choice = index-1
	_advanced_choice = ""
	if profile.advanced_groom!=null:
		_replace.popup_centered(Vector2i(500,180))
	else:
		_confirm_hair()

func _confirm_hair() -> void:
	if not _advanced_choice.is_empty():
		var id: String = _advanced_choice
		var scale: float = _advanced_scale
		_advanced_choice = ""
		_choice = -1
		var candidate: RefCounted = AdvancedLibrary.build_profile(profile,self,id,scale)
		if candidate==null:
			_status.text = "Recette refusée pour cette anatomie ou longueur · coiffure conservée."
			return
		profile = candidate
		_sync_controls()
		_changed()
		return
	if _choice<0 or _choice>=HAIR_NAMES.size():
		return
	if Presets.apply(profile.dna.hair,"Hair",HAIR_NAMES[_choice]):
		profile.advanced_groom = null
		_changed()
	_choice = -1
	_sync_controls()

func _changed() -> void:
	_revision += 1
	_preview_due_ms = Time.get_ticks_msec()+PREVIEW_DEBOUNCE_MS if not _suspended else -1
	_status.text = "Brouillon modifié · aperçu automatique…"
	_update_actions()

func _update_actions() -> void:
	var pending: bool = is_instance_valid(_pending)
	var current: bool = is_preview_current()
	_apply.disabled = pending or _suspended
	_apply.visible = not current and not pending and _preview_due_ms<0 and not _suspended
	_save.disabled = pending or not current
	_play.disabled = pending or not current
	if pending:
		_status.text = "Préparation du personnage…"

func refresh_preview() -> bool:
	if _suspended or is_instance_valid(_pending):
		return false
	_preview_due_ms = -1
	if is_preview_current():
		_shown_revision = _revision
		_status.text = "Aperçu prêt" if embedded else ("Aperçu prêt · profil non enregistré" if _shown!=_saved else "Profil enregistré · aperçu prêt")
		_update_actions()
		return true
	var candidate: RefCounted = profile.snapshot()
	if candidate==null:
		_status.text = "Brouillon invalide · aperçu précédent conservé."
		_update_actions()
		return false
	var next := Avatar.new()
	next.share_prepared_hair = true
	preview.pivot.add_child(next)
	next.hide()
	if candidate.advanced_groom!=null and next.begin_profile_async(candidate,4):
		_pending = next
		_pending_profile = candidate
		_update_actions()
		return true
	if not next.initialize_profile(candidate,4,true,false):
		next.free()
		_status.text = "Aperçu indisponible · brouillon conservé."
		_update_actions()
		return false
	_publish(next,candidate)
	return true

func _process(_delta: float) -> void:
	if _suspended:
		return
	if is_instance_valid(_pending):
		var state: String = _pending.poll_profile_async()
		if state=="preparing":
			return
		var next: Avatar = _pending
		var candidate: RefCounted = _pending_profile
		_pending = null
		_pending_profile = null
		if state=="ready" and candidate.to_dictionary()==profile.to_dictionary():
			_preview_due_ms = -1
			_publish(next,candidate)
		else:
			next.free()
			if candidate.to_dictionary()!=profile.to_dictionary():
				# Keep the latest edit's monotonic deadline; never expose stale
				# staging results. At most one staging avatar exists.
				_status.text = "Brouillon modifié · aperçu automatique…"
			else:
				_preview_due_ms = -1
				_status.text = "Préparation refusée · aperçu précédent conservé."
			_update_actions()
	if _preview_due_ms>=0 and Time.get_ticks_msec()>=_preview_due_ms:
		refresh_preview()

func _publish(next: Avatar,candidate: RefCounted) -> void:
	if _suspended or candidate.to_dictionary()!=profile.to_dictionary():
		next.free()
		_update_actions()
		return
	if is_instance_valid(avatar):
		avatar.free()
	avatar = next
	avatar.show()
	_shown = candidate.to_dictionary()
	_shown_revision = _revision
	_status.text = "Aperçu prêt" if embedded else ("Aperçu prêt · profil non enregistré" if _shown!=_saved else "Profil enregistré · aperçu prêt")
	_update_actions()

func save_profile() -> bool:
	if embedded or not is_preview_current() or not profile.save(profile_path):
		_status.text = "Enregistrement refusé · aperçu en attente."
		return false
	_saved = profile.to_dictionary()
	_status.text = "Personnage enregistré."
	return true

func test_game() -> bool:
	if embedded or profile_path!=PROFILE_PATH or not save_profile():
		return false
	return get_tree().change_scene_to_file(PLAY)==OK

func request_exit() -> void:
	if embedded:
		return
	if profile.to_dictionary()!=_saved:
		_exit.popup_centered(Vector2i(480,160))
	else:
		_leave()

func _leave() -> void:
	get_tree().change_scene_to_file(MENU)
