extends Control
## G2/G3 qualification laboratory. Scoped under character_lab until final
## groom_studio export exclusions are coordinated. Never changes game input.
const Preview = preload("res://labs/shared/human_preview_stage.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Backend = preload("res://systems/character/groom/rendering/guide_preview_backend.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const ScalpLimits = preload("res://systems/character/groom/data/scalp_preview_limits.gd")
const Edit = preload("res://systems/character/groom/editing/guide_edit_session.gd")
const NaturalTexture = preload("res://systems/character/groom/curves/natural_texture.gd")
const GuideDistribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
const ShortCuts = preload("res://systems/character/groom/curves/humanoit_short_cuts.gd")
const AnatomicalGroom = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const AnatomicalClearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const Dynamics = preload("res://systems/character/groom/simulation/guide_dynamics.gd")
const PickSurface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const StudioBrush = preload("res://labs/character_lab/groom_studio_preview/studio_brush.gd")
const BrushOverlay = preload("res://labs/character_lab/groom_studio_preview/brush_overlay.gd")
const GroupPanel = preload("res://labs/character_lab/groom_studio_preview/studio_group_panel.gd")
const Gather = preload("res://systems/character/groom/editing/guide_gather.gd")
const GroupActions = preload("res://labs/character_lab/groom_studio_preview/studio_group_actions.gd")
const BraidView = preload("res://labs/character_lab/groom_studio_preview/studio_braid_view.gd")
const BundlePreview = preload("res://labs/character_lab/groom_studio_preview/studio_bundle_preview.gd")
const TiedTool = preload("res://labs/character_lab/groom_studio_preview/studio_tied_tool.gd")
const DirectionTool = preload("res://labs/character_lab/groom_studio_preview/studio_direction_tool.gd")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
const ImpostorCapture = preload("res://tools/human/groom/capture_hair_impostor.gd")
const ImpostorPlayback = preload("res://tools/human/groom/hair_impostor_playback.gd")
const ImpostorLod = preload("res://tools/human/groom/hair_impostor_lod.gd")
const HairAdvanced = preload("res://systems/character/groom/rendering/hair_fiber_advanced_material.gd")
const IMPOSTOR_DIR: String = "user://groom_studio_impostor"
const SAVE_PATH: String = "user://groom_studio_preview.json"
const SAMPLE_STRIDE: int = 8
const GROW_INTERVAL: float = 0.08
const Tool = StudioBrush.Tool

var preview: Preview = Preview.new()
var backend: Backend = Backend.new()
var appearance: RefCounted = Appearance.new(backend)
var identity: RefCounted = DNA.new()
var editor: Edit = Edit.new()
var pick_surface: PickSurface = PickSurface.new()
var overlay: BrushOverlay
var ready_for_review: bool = false
var tool: int = Tool.COMB
var _tool_buttons: Array[Button] = []
var profile_menu: OptionButton
var groom_start_menu: OptionButton
var groom_guide_density: OptionButton
var groom_density_row: HBoxContainer
var groom_style_controls: VBoxContainer
var groom_front_lift: SpinBox
var groom_sweep: SpinBox
var groom_crown_swirl: SpinBox
var groom_hairline_flow: SpinBox
var groom_part_position: SpinBox
var groom_part_strength: SpinBox
var groom_part_crown_preserve: SpinBox
var hairline_render_row: VBoxContainer
var hairline_density_menu: OptionButton
var front_volume_menu: OptionButton
var front_band_menu: OptionButton
var hairline_irregularity_menu: OptionButton
var hairline_taper_menu: OptionButton
var scalp_coverage_menu: OptionButton
var scalp_detail_toggle: CheckBox
var micro_controls: VBoxContainer
var micro_strength: SpinBox
var micro_radius: SpinBox
var micro_flyaway: SpinBox
var dense_toggle: CheckButton
var blend_toggle: CheckButton
var undercoat := CheckBox.new()
var fiber_toggle: CheckButton
var fiber_count_menu: OptionButton
var fiber_lod_menu: OptionButton
var ribbon_prewarm_button: Button
var impostor_bake_button: Button
var impostor_load_button: Button
var impostor_auto_toggle: CheckBox
var impostor_info: Label
var _impostor_timer: Timer
var _impostor_controller: ImpostorLod
var _impostor_node: Node3D
var _impostor_full: Node3D
var _impostor_token: int = 0
var _impostor_appearance: String = ""
var _impostor_busy: bool = false
var _impostor_directory: String = IMPOSTOR_DIR
var ribbon_coverage_toggle: CheckBox
var ribbon_shadow_toggle: CheckBox
var ribbon_motion_toggle: CheckBox
var macro_motion_toggle: CheckBox
var fiber_width_menu: OptionButton
const FiberFilter = preload("res://labs/character_lab/groom_studio_preview/studio_fiber_filter.gd")
var fiber_filter: FiberFilter = FiberFilter.new()
var fiber_filter_menu: OptionButton
var fiber_color_picker: ColorPickerButton
const HairPanel = preload("res://labs/character_lab/groom_studio_preview/studio_hair_material_panel.gd")
var hair_panel: HairPanel
var coherent_core_toggle: CheckBox
const HairLighting = preload("res://labs/character_lab/groom_studio_preview/studio_hair_lighting.gd")
var hair_lighting: HairLighting = HairLighting.new()
var lighting_panel: VBoxContainer
var lighting_preset: OptionButton
var lighting_shadows: CheckBox
var lighting_intensity: SpinBox
var fiber_info: Label
var volume_toggle: CheckBox
var anatomical_toggle: CheckBox
var flow_row: HBoxContainer
var flow_toggle: CheckBox
var flow_strength_menu: OptionButton
var reference_drape_transport: float = 0.0
var reference_lock_transport: float = 0.0
var reference_lock_spread: float = 0.0
var reference_part_binding: bool = false
var reference_part_density: float = 0.0
var reference_dense_contact: bool = false
var volume_controls: VBoxContainer
var volume_spread: SpinBox
var volume_clump: SpinBox
var volume_variation: SpinBox
var morph_menu: OptionButton
var length_slider: HSlider
var radius_slider: HSlider
var strength_slider: HSlider
var growth_rate_slider: HSlider
var growth_controls: VBoxContainer
var shape_hint: Label
var texture_controls: VBoxContainer
var texture_menu: OptionButton
var group_panel: GroupPanel
var braid_view: BraidView = BraidView.new()
var bundle_preview: BundlePreview = BundlePreview.new()
var tied_tool: TiedTool = TiedTool.new()
var workspace_panel: Workspace
var direction_tool: DirectionTool
var sculpt_controls: VBoxContainer
var _last_sculpt_tool: int = Tool.COMB
var _gather_ids: Array[int] = []
var _gather_fraction: float = 0.7
var growth_timer: Timer
var _growth_position: Vector2 = Vector2.ZERO
var sim_count: OptionButton
var sim_toggle: CheckButton
var motion_toggle: CheckButton
var surface_toggle: CheckButton
var surface_pose_toggle: CheckButton
var surface_step_button: Button
var status: Label
var metrics_label: Label
var _physical_sliders: Dictionary[String,HSlider] = {}
var quick_styles := preload("res://labs/character_lab/groom_studio_preview/studio_quick_styles.gd").new()
var brush: StudioBrush = StudioBrush.new()
var _head_bone: int = -1
var _head_rest_rotation: Quaternion = Quaternion.IDENTITY
var _motion_time: float = 0.0
var _metrics_time: float = 0.0

func _ready() -> void:
	set_process(false)
	var layout := VBoxContainer.new()
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.offset_left = 12
	layout.offset_right = -12
	layout.offset_top = 10
	layout.offset_bottom = -10
	layout.add_theme_constant_override("separation",8)
	add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var heading := Label.new()
	heading.text = "OSTRAVON   /   GROOM STUDIO"
	heading.add_theme_font_size_override("font_size",19)
	header.add_child(heading)
	var tag := Label.new()
	tag.text = "  ATELIER"
	tag.modulate = Color("#76a8af")
	header.add_child(tag)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(space)
	_button(header,"Enregistrer",save_groom)
	_button(header,"Charger",load_groom)
	_button(header,"Annuler",undo)
	_button(header,"Rétablir",redo)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation",10)
	layout.add_child(columns)
	workspace_panel = Workspace.new()
	columns.add_child(workspace_panel)
	workspace_panel.build()
	_build_start_page()
	_build_render_page()
	_build_sculpt_page()
	workspace_panel.brush_controls.add_child(quick_styles)
	quick_styles.build(self)
	_build_groups_page()
	_build_physics_page()
	_build_body_page()
	workspace_panel.page_changed.connect(_on_workspace_page)
	var workspace := VBoxContainer.new()
	workspace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_child(workspace)
	var navigation := HBoxContainer.new()
	workspace.add_child(navigation)
	for i: int in 6:
		_button(navigation,["Face","Gauche","Droite","Dos","Dessus","Dessous"][i],preview.view.bind(["Front","Left","Right","Back","Top","Bottom"][i]))
	_button(navigation,"Cadrer · F",frame_head)
	metrics_label = _note(workspace,"Physique désactivée.")
	metrics_label.hide()
	preview.build(workspace)
	if not hair_lighting.bind(preview.stage):
		lighting_panel.hide()
	preview.container.focus_mode = Control.FOCUS_ALL
	preview.container.gui_input.connect(_view_input)
	overlay = BrushOverlay.new()
	preview.container.add_child(overlay)
	overlay.hide()
	preview.container.mouse_exited.connect(_on_preview_exit)
	preview.container.focus_exited.connect(func() -> void: _finish_stroke(false))
	var footer := Label.new()
	footer.text = "Clic droit · orbite    Molette · zoom    Clic milieu · déplacement    Ctrl+Z / Ctrl+Maj+Z"
	footer.add_theme_font_size_override("font_size",12)
	workspace.add_child(footer)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(status)
	if not appearance.bind_model(preview.model) or not appearance.apply_anatomy(identity) or not appearance.apply_skin(identity) or not appearance.apply_face_style(identity.face):
		status.text = "Échec de liaison du personnage anatomique."
		return
	# Diagnostic-only culling bounds; never modifies canonical mesh resources.
	for node: Node in preview.model.find_children("*","MeshInstance3D",true,false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		if mesh.skin!=null:
			mesh.custom_aabb = AABB(Vector3(-2,-1,-2),Vector3(4,5,4))
	var has_saved_groom: bool = identity.groom.uses_curves()
	if not has_saved_groom:
		identity.groom.curves = Set.new()
	if not appearance.apply_hair(identity) or not backend.error.is_empty() or not pick_surface.fit(backend.body):
		status.text = "Échec d'implantation : "+backend.error
		return
	_capture_head()
	brush.bind(preview,backend,editor,pick_surface)
	ready_for_review = true
	if has_saved_groom:
		editor.bind(identity.groom.curves)
		_sync_loaded_groom_controls()
		_refresh("Coiffure du profil chargée.")
	else:
		generate_groom()
	frame_head()

## Workshop profile bridge; preserve editor history and the actual curve set
## while refitting anatomy. No regeneration of the authoring document.
func apply_profile_anatomy(source: RefCounted) -> bool:
	if not ready_for_review or source==null or _impostor_busy:
		return false
	_finish_stroke(true)
	_stop_physics()
	_drop_impostor()
	var old: RefCounted = DNA.from_dictionary(identity.to_dictionary())
	if old==null:
		return false
	identity.morphs = source.morphs.duplicate()
	identity.skin = source.skin
	identity.face = source.face
	identity.surface = source.surface
	if appearance.apply_anatomy(identity) and appearance.apply_skin(identity) and appearance.apply_face_style(identity.face) and pick_surface.fit(backend.body):
		_capture_head()
		if _refresh("Anatomie du profil appliquée · guides conservés."):
			frame_head()
			return true
	identity.morphs = old.morphs
	identity.skin = old.skin
	identity.face = old.face
	identity.surface = old.surface
	appearance.apply_anatomy(identity)
	appearance.apply_skin(identity)
	appearance.apply_face_style(identity.face)
	pick_surface.fit(backend.body)
	_capture_head()
	_refresh("Anatomie refusée · profil précédent restauré.")
	return false

func _sync_loaded_groom_controls() -> void:
	if profile_menu.disabled:
		groom_start_menu.select(1)
		groom_start_menu.item_selected.emit(1)
	var parameters: Dictionary = identity.groom.curves.parameters()
	profile_menu.select(parameters.profile)
	for key: String in _physical_sliders:
		_physical_sliders[key].set_value_no_signal(parameters[key])

func profile_material_settings() -> Dictionary:
	var result: Dictionary = {}
	for key: String in HairAdvanced.DEFAULTS:
		var value: Variant = backend.advanced_hair_material.get_shader_parameter(key)
		if value is Color:
			result[key] = [value.r,value.g,value.b,value.a]
		else:
			result[key] = value
	result["advanced_hair"] = backend._advanced_hair
	result["hair_shader"] = backend._hair_shader
	result["hair_occlusion"] = backend._occlusion_strength
	return result

func apply_profile_material_settings(settings: Dictionary) -> bool:
	if not ready_for_review:
		return false
	var common: Dictionary = {}
	var extra: Dictionary = {}
	for key: String in HairAdvanced.DEFAULTS:
		if not settings.has(key):
			continue
		var value: Variant = settings[key]
		if key=="color":
			value = Color(value[0],value[1],value[2],value[3])
		if key in ["root_darkening","tip_lightening","ambient_fill"]:
			extra[key] = value
		else:
			common[key] = value
	if not backend.set_hair_settings(common) or not backend.set_advanced_hair_settings(extra):
		return false
	if common.has("color"):
		fiber_color_picker.color = common.color
	for key: String in hair_panel.fields:
		if common.has(key):
			hair_panel.fields[key].set_value_no_signal(common[key])
	for key: String in hair_panel.extra_fields:
		if extra.has(key):
			hair_panel.extra_fields[key].set_value_no_signal(extra[key])
	var advanced: bool = settings.get("advanced_hair",false)
	var enabled: bool = settings.get("hair_shader",false)
	backend.set_advanced_hair(advanced)
	backend.set_hair_shader(enabled)
	hair_panel.model_menu.select(int(advanced))
	hair_panel.model_fields.visible = advanced
	hair_panel.enabled.set_pressed_no_signal(enabled)
	hair_panel.advanced.disabled = not enabled
	var strength: float = settings.get("hair_occlusion",0.0)
	hair_panel.occlusion.set_value_no_signal(strength*100.0)
	backend.set_hair_occlusion(strength)
	_update_occlusion_feedback()
	return true

func _build_start_page() -> void:
	var controls: VBoxContainer = workspace_panel.pages[Workspace.Page.START]
	_section(controls,"COIFFURE DE DÉPART")
	profile_menu = OptionButton.new()
	for name: String in ["1 · Lisse","2A · Ondulation légère","2B · Ondulé","2C · Ondulé marqué","3A · Boucles larges","3B · Boucles","3C · Boucles serrées","4A · Frisures","4B · Crépu","4C · Très serré"]:
		profile_menu.add_item(name)
	controls.add_child(profile_menu)
	groom_start_menu = OptionButton.new()
	groom_start_menu.add_item("Référence · Retombée libre",0)
	groom_start_menu.add_item("Anatomique · Coiffé naturel",1)
	groom_start_menu.tooltip_text = "Génération anatomique expérimentale, sans changer les coiffures enregistrées."
	for i in ShortCuts.NAMES.size():
		groom_start_menu.add_item("Humanoit · "+ShortCuts.NAMES[i],ShortCuts.FIRST_ID+i)
	controls.add_child(groom_start_menu)
	groom_density_row = HBoxContainer.new()
	controls.add_child(groom_density_row)
	var density_label := Label.new()
	density_label.text = "Guides éditables"
	density_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	groom_density_row.add_child(density_label)
	groom_guide_density = OptionButton.new()
	for stride: int in [8,4,2,1]:
		groom_guide_density.add_item(str(768/stride),stride)
	groom_density_row.add_child(groom_guide_density)
	groom_guide_density.select(1)
	groom_density_row.hide()
	length_slider = _slider(controls,"Longueur",0.01,0.4,0.005,0.12,"cm",100.0)
	groom_style_controls = VBoxContainer.new()
	controls.add_child(groom_style_controls)
	groom_front_lift = _groom_start_spin("Volume frontal",0.0,20.0,1.0,10.0," mm")
	groom_sweep = _groom_start_spin("Balayage latéral",-100.0,100.0,5.0,55.0," %")
	groom_crown_swirl = _groom_start_spin("Tourbillon du sommet",-100.0,100.0,5.0,45.0," %")
	groom_hairline_flow = _groom_start_spin("Pousse front / tempes",0.0,100.0,5.0,0.0," %")
	groom_part_position = _groom_start_spin("Position de la raie",-100.0,100.0,5.0,0.0," %")
	groom_part_position.tooltip_text = "Position signée sur la largeur du cuir chevelu : 0 = milieu. Agit sur les directions, pas sur le masque d’implantation."
	groom_part_strength = _groom_start_spin("Raie et retombée (exp.)",0.0,100.0,5.0,0.0," %")
	groom_part_strength.tooltip_text = "Flux divergent progressif pour les textures lisses à 3A. Appliqué uniquement à la prochaine génération. 0 % conserve la recette historique."
	groom_part_crown_preserve = _groom_start_spin("Préserver sommet / nuque",0.0,100.0,5.0,0.0," %")
	groom_part_crown_preserve.tooltip_text = "Atténue progressivement la raie vers l’arrière, pour conserver la couverture et le mouvement naturel du sommet. Agit à la prochaine génération."
	profile_menu.item_selected.connect(_sync_part_controls)
	_sync_part_controls(profile_menu.selected)
	groom_style_controls.hide()
	groom_start_menu.item_selected.connect(func(index: int) -> void:
		groom_density_row.visible = index!=0
		profile_menu.disabled = index>=ShortCuts.FIRST_ID
		if profile_menu.disabled:
			profile_menu.select(0)
			length_slider.value = ShortCuts.LENGTHS[index-ShortCuts.FIRST_ID]
		groom_style_controls.visible = index==1
	)
	_button(controls,"Nouvelle coiffure",_confirm_new_groom)
	_note(controls,"Nouvelle coiffure remplace tous les guides. Les courbes serrées demandent une résolution suffisante.")

func _sync_part_controls(profile: int) -> void:
	var supported: bool = profile>=0 and profile<=4
	groom_part_position.editable = supported
	groom_part_strength.editable = supported
	groom_part_crown_preserve.editable = supported

func _groom_start_spin(label: String, low: float, high: float, step: float, initial: float, suffix: String) -> SpinBox:
	var row := HBoxContainer.new()
	groom_style_controls.add_child(row)
	var title := Label.new()
	title.text = label
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var spin := SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	spin.step = step
	spin.value = initial
	spin.suffix = suffix
	spin.custom_minimum_size.x = 106
	row.add_child(spin)
	return spin

func _build_render_page() -> void:
	var controls: VBoxContainer = workspace_panel.pages[Workspace.Page.RENDER]
	_section(controls,"APERÇU ET MATÉRIAU")
	var expansion_row := HBoxContainer.new()
	controls.add_child(expansion_row)
	dense_toggle = CheckButton.new()
	dense_toggle.text = "Follicules"
	dense_toggle.tooltip_text = "Aperçu des follicules générés"
	dense_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	expansion_row.add_child(dense_toggle)
	dense_toggle.toggled.connect(_toggle_dense_preview)
	blend_toggle = CheckButton.new()
	blend_toggle.text = "Interpolation"
	blend_toggle.tooltip_text = "Interpoler les guides compatibles"
	blend_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	blend_toggle.disabled = true
	expansion_row.add_child(blend_toggle)
	blend_toggle.toggled.connect(_toggle_blend_preview)
	_build_fiber_controls(controls)

func _build_sculpt_page() -> void:
	var page: VBoxContainer = workspace_panel.pages[Workspace.Page.SCULPT]
	direction_tool = DirectionTool.new()
	_button(page,"Direction · Raie · Épi…",direction_tool.open)
	page.add_child(direction_tool)
	direction_tool.build(self)
	sculpt_controls = VBoxContainer.new()
	page.add_child(sculpt_controls)
	var controls: VBoxContainer = sculpt_controls
	_section(controls,"OUTILS DE COIFFAGE")
	var tool_grid := GridContainer.new()
	tool_grid.columns = 2
	controls.add_child(tool_grid)
	var tool_names: Array[String] = ["Peigner","Saisir","Couper","Allonger","Lisser","Volume +","Volume −","Boucler","Sélectionner"]
	for i: int in tool_names.size():
		var button := Button.new()
		button.text = tool_names[i]
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tool_grid.add_child(button)
		button.pressed.connect(select_tool.bind(i))
		_tool_buttons.append(button)
	select_tool(Tool.COMB)
	radius_slider = _slider(workspace_panel.brush_controls,"Rayon du pinceau",8.0,100.0,1.0,36.0,"px")
	strength_slider = _slider(controls,"Influence",0.1,1.0,0.05,0.75,"%",100.0)
	growth_controls = VBoxContainer.new()
	controls.add_child(growth_controls)
	growth_rate_slider = _slider(growth_controls,"Vitesse de pousse",0.01,0.30,0.01,0.12,"cm/s",100.0)
	_note(growth_controls,"Maintenir le clic : croissance progressive. La résolution des boucles limite la longueur.")
	growth_controls.hide()
	shape_hint = _note(controls,"")
	shape_hint.hide()
	texture_controls = VBoxContainer.new()
	controls.add_child(texture_controls)
	_note(texture_controls,"Texture locale · longueur conservée")
	texture_menu = OptionButton.new()
	for name: String in ["1 · Lisse","2A · Ondulation légère","2B · Ondulé","2C · Ondulé marqué","3A · Boucles larges","3B · Boucles","3C · Boucles serrées","4A · Frisures","4B · Crépu","4C · Très serré"]:
		texture_menu.add_item(name)
	texture_menu.select(4)
	texture_controls.add_child(texture_menu)
	_note(texture_controls,"Applique le profil aux mèches touchées. La pousse suivra ce profil; les courbes trop longues peuvent dépasser la résolution.")
	texture_controls.hide()
	growth_timer = Timer.new()
	growth_timer.wait_time = GROW_INTERVAL
	add_child(growth_timer)
	growth_timer.timeout.connect(_grow_tick)
	_note(controls,"Clic gauche : outil. Couper au point touché. Échap : annuler le geste.")

func _build_groups_page() -> void:
	var controls: VBoxContainer = workspace_panel.pages[Workspace.Page.GROUPS]
	group_panel = GroupPanel.new()
	controls.add_child(group_panel)
	group_panel.build(editor,brush,_prepare_group_edit)
	group_panel.changed.connect(func(message: String) -> void: _refresh(message))
	group_panel.selection_changed.connect(_group_selection_changed)
	group_panel.status_changed.connect(_set_status)
	group_panel.gather_requested.connect(_arm_gather)
	group_panel.braid_requested.connect(_braid_group)
	group_panel.braid_selection_requested.connect(_braid_selection)
	group_panel.braid_view_requested.connect(_inspect_braid)
	group_panel.bundle_panel.preview_requested.connect(_preview_bundle_braid)
	group_panel.bundle_panel.apply_requested.connect(_apply_bundle_braid)
	group_panel.bundle_panel.cancelled.connect(_cancel_bundle_preview)
	tied_tool.bind(self,group_panel.tied_panel)
	group_panel.precision_selection.toggled.connect(func(enabled: bool) -> void:
		if enabled:
			select_tool(Tool.SELECT)
	)
	group_panel.attachment_requested.connect(_start_attachment)
	group_panel.attachment_step_requested.connect(_step_attachment)

func _build_physics_page() -> void:
	var controls: VBoxContainer = workspace_panel.pages[Workspace.Page.PHYSICS]
	_section(controls,"PHYSIQUE · DIAGNOSTIC CPU")
	_physical_sliders["gravity_scale"] = _slider(controls,"Gravité",0.0,2.0,0.05,1.0,"×")
	_physical_sliders["relative_weight"] = _slider(controls,"Poids relatif",0.1,2.0,0.05,1.0,"×")
	_physical_sliders["stiffness"] = _slider(controls,"Tenue",0.0,1.0,0.05,0.5,"%",100.0)
	for key: String in _physical_sliders:
		_physical_sliders[key].value_changed.connect(_change_physics.bind(key))
	sim_count = OptionButton.new()
	for count: int in [1,4,8,12]:
		sim_count.add_item("%d guides CPU"%count,count)
	sim_count.select(1)
	controls.add_child(sim_count)
	ribbon_motion_toggle = CheckBox.new()
	ribbon_motion_toggle.text = "Déformer les rubans GPU (exp.)"
	ribbon_motion_toggle.tooltip_text = "Interpole les guides CPU sur les fibres résidentes. Capsules uniquement, attaches et collisions individuelles non qualifiées."
	controls.add_child(ribbon_motion_toggle)
	ribbon_motion_toggle.toggled.connect(func(active: bool) -> void: backend.ribbon_motion_requested = active)
	macro_motion_toggle = CheckBox.new()
	macro_motion_toggle.text = "Mouvement secondaire GPU · boucles préservées"
	macro_motion_toggle.tooltip_text = "Mouvement inertiel borné, longueurs et attaches racinaires conservées. Pas de collision individuelle ni solveur XPBD."
	controls.add_child(macro_motion_toggle)
	macro_motion_toggle.toggled.connect(func(active: bool) -> void:
		if active:
			ribbon_motion_toggle.set_pressed_no_signal(false)
			backend.ribbon_motion_requested = false
			surface_toggle.button_pressed = false
	)
	ribbon_motion_toggle.toggled.connect(func(active: bool) -> void:
		if active:
			macro_motion_toggle.set_pressed_no_signal(false)
	)
	sim_toggle = CheckButton.new()
	sim_toggle.text = "Simuler l'échantillon"
	controls.add_child(sim_toggle)
	sim_toggle.toggled.connect(_toggle_simulation)
	motion_toggle = CheckButton.new()
	motion_toggle.text = "Rotation de tête test"
	motion_toggle.disabled = true
	controls.add_child(motion_toggle)
	motion_toggle.toggled.connect(_toggle_motion)
	surface_toggle = CheckButton.new()
	surface_toggle.text = "Surface réelle (manuel)"
	controls.add_child(surface_toggle)
	surface_toggle.toggled.connect(_toggle_surface_mode)
	surface_pose_toggle = CheckButton.new()
	surface_pose_toggle.text = "Peau animée (diagnostic)"
	controls.add_child(surface_pose_toggle)
	surface_pose_toggle.hide()
	surface_step_button = _button(controls,"Avancer de 1/60 s",_step_surface)
	surface_step_button.hide()
	surface_step_button.disabled = true
	_note(controls,"Surface réelle : 1 guide, pas manuel. Le diagnostic animé recalcule la peau à chaque pose.")

func _build_body_page() -> void:
	var controls: VBoxContainer = workspace_panel.pages[Workspace.Page.BODY]
	_section(controls,"MORPHOLOGIE TEST")
	morph_menu = OptionButton.new()
	for name: String in ["Neutre","Petit / tête large","Grand / tête courte","Tête étroite / genre -0,7"]:
		morph_menu.add_item(name)
	controls.add_child(morph_menu)
	morph_menu.item_selected.connect(select_morph)
	_note(controls,"Les guides gardent leur repère folliculaire lors d'un changement de morphologie.")

func _button(parent: Control, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	parent.add_child(button)
	button.pressed.connect(action)
	return button

func _section(parent: Control, text: String) -> void:
	var line := HSeparator.new()
	parent.add_child(line)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size",13)
	label.modulate = Color("#8ab6bc")
	parent.add_child(label)

func _note(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",12)
	parent.add_child(label)
	return label

func _slider(parent: Control, label: String, minimum: float, maximum: float, step: float, value: float, unit: String, multiplier: float = 1.0) -> HSlider:
	var line := HBoxContainer.new()
	parent.add_child(line)
	var name := Label.new()
	name.text = label
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name)
	var number := Label.new()
	line.add_child(number)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = value
	slider.custom_minimum_size.y = 18
	parent.add_child(slider)
	var update := func(v: float) -> void:
		number.text = "%.0f %s"%[v*multiplier,unit] if multiplier>1.0 or unit=="px" else "%.2f %s"%[v,unit]
	update.call(value)
	slider.value_changed.connect(update)
	return slider

func _capture_head() -> void:
	var skeleton: Skeleton3D = appearance.adaptive_rig.skeleton
	_head_bone = skeleton.find_bone("head")
	if _head_bone>=0:
		_head_rest_rotation = skeleton.get_bone_pose_rotation(_head_bone)

func frame_head() -> void:
	if backend.fitted.is_empty():
		return
	var points: PackedVector3Array = backend.fitted.positions
	var bounds := AABB(points[0],Vector3.ZERO)
	for point: Vector3 in points:
		bounds = bounds.expand(point)
	preview.frame(backend.body.to_global(bounds.get_center()-Vector3(0,0.065,0)),0.72,false)

func _set_status(message: String) -> void:
	status.text = message

func _confirm_new_groom() -> void:
	if not ready_for_review:
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = "Remplacer la coiffure ?"
	dialog.dialog_text = "Cette action remplace tous les guides, les groupes et l'historique. Enregistre la coiffure actuelle avant de continuer."
	dialog.ok_button_text = "Remplacer"
	dialog.cancel_button_text = "Annuler"
	add_child(dialog)
	dialog.confirmed.connect(func() -> void:
		generate_groom()
		dialog.queue_free()
	)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(430,170))

func generate_groom() -> bool:
	direction_tool.cancel(true)
	_cancel_bundle_preview()
	tied_tool.cancel(true)
	braid_view.ids.clear()
	braid_view.clear()
	if not ready_for_review:
		return false
	_gather_ids.clear()
	_finish_stroke(false)
	_stop_physics()
	var candidate := Set.new()
	var parameters: Dictionary = identity.groom.curves.parameters()
	parameters.profile = 0 if groom_start_menu.get_selected_id()>=ShortCuts.FIRST_ID else profile_menu.selected
	if not candidate.set_parameters(parameters):
		return false
	var anatomical: bool = groom_start_menu.get_selected_id()!=0
	var stride: int = groom_guide_density.get_selected_id() if anatomical else SAMPLE_STRIDE
	var ids: Array[int] = []
	if anatomical:
		ids = GuideDistribution.select(backend.canonical_neutral_positions(),Set.ROOT_COUNT/stride)
	else:
		for id: int in range(0,backend.fitted.positions.size(),stride):
			ids.append(id)
	if ids.is_empty():
		_set_status("Implantation des guides indisponible.")
		return false
	var generated: Dictionary = {}
	var corrected_count: int = 0
	if anatomical:
		var cut := groom_start_menu.get_selected_id()-ShortCuts.FIRST_ID
		if cut>=0:
			generated = ShortCuts.generate(backend.fitted,ids,cut,length_slider.value)
		else:
			generated = AnatomicalGroom.generate(backend.fitted,ids,length_slider.value,profile_menu.selected,{
				"front_lift_m":groom_front_lift.value*0.001,
				"sweep":groom_sweep.value*0.01,
				"crown_swirl":groom_crown_swirl.value*0.01,
				"hairline_flow":groom_hairline_flow.value*0.01,
				"part_position":groom_part_position.value*0.01,
				"part_strength":groom_part_strength.value*0.01 if profile_menu.selected<=4 else 0.0,
				"part_crown_preserve":groom_part_crown_preserve.value*0.01
			})
		if generated.size()!=ids.size():
			_set_status("Génération anatomique refusée : longueur, texture ou anatomie incompatible.")
			return false
		var corrected: Dictionary = AnatomicalClearance.correct(backend.fitted,generated,pick_surface)
		if corrected.size()!=ids.size():
			_set_status("Génération refusée : trajectoires incompatibles avec la surface au repos. Coiffure actuelle conservée.")
			return false
		for id: int in ids:
			var before: PackedVector3Array = generated[id]
			var after: PackedVector3Array = corrected[id]
			for i: int in before.size():
				if before[i].distance_to(after[i])>0.000002:
					corrected_count += 1
					break
		generated = corrected
	else:
		for id: int in ids:
			var frame: Basis = backend.fitted.frames[id]
			generated[id] = NaturalTexture.generate(length_slider.value,profile_menu.selected,frame.inverse()*Vector3.DOWN,id+31891)
	if generated.size()!=ids.size() or not candidate.replace_batch(generated):
		_set_status("Génération refusée : longueur, texture ou anatomie incompatible. Coiffure actuelle conservée.")
		return false
	identity.groom.curves = candidate
	editor.bind(candidate)
	brush.selected.clear()
	backend.clear_guide_tints()
	backend.set_selection(brush.selected)
	return _refresh("Nouvelle coiffure · %d guides persistants · %s."%[candidate.count(),"anatomique expérimentale · %d trajectoires ajustées"%corrected_count if anatomical else "référence"])

func _build_fiber_controls(controls: VBoxContainer) -> void:
	var mode_row := HBoxContainer.new()
	controls.add_child(mode_row)
	fiber_toggle = CheckButton.new()
	fiber_toggle.text = "Fibres éclairées"
	fiber_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_row.add_child(fiber_toggle)
	fiber_toggle.toggled.connect(_toggle_fibers)
	volume_toggle = CheckBox.new()
	volume_toggle.text = "Volume"
	volume_toggle.tooltip_text = "Densification volumétrique"
	volume_toggle.toggled.connect(_volume_mode_changed)
	mode_row.add_child(volume_toggle)
	anatomical_toggle = CheckBox.new()
	anatomical_toggle.text = "Racines individuelles"
	anatomical_toggle.tooltip_text = "Échantillonnage direct des triangles du cuir chevelu; aperçu expérimental."
	anatomical_toggle.toggled.connect(_anatomical_mode_changed)
	controls.add_child(anatomical_toggle)
	undercoat.text = "Sous-couche · rubans GPU"
	undercoat.tooltip_text = "Répartit les fibres internes sans déplacer les racines ni les pointes. Hors attaches."
	undercoat.toggled.connect(func(_value: bool) -> void:
		if fiber_toggle.button_pressed and anatomical_toggle.button_pressed:
			_toggle_fibers(true))
	flow_row = HBoxContainer.new()
	controls.add_child(flow_row)
	flow_toggle = CheckBox.new()
	flow_toggle.text = "Flux continu"
	flow_toggle.tooltip_text = "Interpolation des guides libres compatibles; groupes et attaches protégés."
	flow_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow_row.add_child(flow_toggle)
	flow_strength_menu = OptionButton.new()
	for strength: int in [25,50,75,100]:
		flow_strength_menu.add_item("%d %%"%strength,strength)
	flow_strength_menu.select(3)
	flow_strength_menu.disabled = true
	flow_row.add_child(flow_strength_menu)
	flow_toggle.toggled.connect(_flow_mode_changed)
	flow_strength_menu.item_selected.connect(func(_index: int) -> void: _toggle_fibers(fiber_toggle.button_pressed))
	hairline_render_row = VBoxContainer.new()
	hairline_density_menu = OptionButton.new()
	front_volume_menu = OptionButton.new()
	front_band_menu = OptionButton.new()
	hairline_irregularity_menu = OptionButton.new()
	hairline_taper_menu = OptionButton.new()
	for strength: int in [0,50,100]:
		hairline_density_menu.add_item("Densité front / tempes : %d %%"%strength,strength)
		front_volume_menu.add_item("Densité frontale profonde : %d %% (exp.)"%strength,strength)
		front_band_menu.add_item("Densité frontale 7–18 mm : %d %% (exp.)"%strength,strength)
		hairline_irregularity_menu.add_item("Bordure irrégulière : %d %% (exp.)"%strength,strength)
		hairline_taper_menu.add_item("Transition front / tempes : %d %%"%strength,strength)
	hairline_density_menu.tooltip_text = "Redistribue les racines individuelles vers la bordure antérieure sans augmenter leur nombre; identités des fibres d'aperçu recalculées."
	hairline_taper_menu.tooltip_text = "Raccourcit la bande de transition du calibre et de la longueur; n'élargit pas le calibre nominal."
	front_volume_menu.tooltip_text = "Redistribution expérimentale des racines vers la zone frontale dense, à population constante. Peut réduire la densité ailleurs. Comparer à 0 %."
	front_band_menu.tooltip_text = "Redistribution ciblée des racines vers la bande frontale 7–18 mm, à population et calibre nominaux constants. Peut réduire la densité ailleurs."
	hairline_irregularity_menu.tooltip_text = "Variation locale et déterministe de la densité près de la bordure frontale. Aucun déplacement hors du masque anatomique, population constante."
	for menu: OptionButton in [hairline_density_menu,front_volume_menu,front_band_menu,hairline_irregularity_menu,hairline_taper_menu]:
		hairline_render_row.add_child(menu)
		menu.item_selected.connect(func(_index: int) -> void: _toggle_fibers(fiber_toggle.button_pressed))
	scalp_coverage_menu = OptionButton.new()
	for strength: int in [0,25,50,75,100]:
		scalp_coverage_menu.add_item("Fond racines · %d %%"%strength,strength)
	scalp_coverage_menu.tooltip_text = "Prototype H1 : ombre de racines dérivée du groom actif, distincte des fibres. Ne change ni le calibre ni le maillage. Désactivée en simulation et en mode cartes."
	hairline_render_row.add_child(scalp_coverage_menu)
	scalp_coverage_menu.item_selected.connect(_change_scalp_coverage)
	scalp_detail_toggle = CheckBox.new()
	scalp_detail_toggle.text = "Microdétail directionnel"
	scalp_detail_toggle.tooltip_text = "Texture originale orientée par les fibres; réduit le reflet de peau sous les racines. Décocher pour comparer au fond uniforme."
	scalp_detail_toggle.button_pressed = true
	scalp_detail_toggle.disabled = true
	hairline_render_row.add_child(scalp_detail_toggle)
	scalp_detail_toggle.toggled.connect(func(enabled: bool) -> void:
		backend.set_scalp_detail(enabled)
		_update_fiber_info())

	fiber_count_menu = OptionButton.new()
	for count: int in [1,2,4,8]:
		fiber_count_menu.add_item("%d fibres / follicule"%count,count)
	fiber_count_menu.select(2)
	controls.add_child(fiber_count_menu)
	fiber_count_menu.item_selected.connect(func(_index: int) -> void: _toggle_fibers(fiber_toggle.button_pressed))
	fiber_width_menu = OptionButton.new()
	for scale: int in [1,2,4]:
		fiber_width_menu.add_item("Épaisseur aperçu ×%d"%scale,scale)
	controls.add_child(fiber_width_menu)
	fiber_width_menu.item_selected.connect(func(_index: int) -> void: _toggle_fibers(fiber_toggle.button_pressed))
	fiber_color_picker = ColorPickerButton.new()
	fiber_color_picker.color = Color("#39251b")
	fiber_color_picker.edit_alpha = false
	fiber_color_picker.custom_minimum_size.y = 25
	fiber_color_picker.color_changed.connect(backend.set_fiber_color)
	controls.add_child(fiber_color_picker)
	hair_panel = HairPanel.new()
	controls.add_child(hair_panel)
	hair_panel.build()
	controls.add_child(undercoat)
	hair_panel.shader_requested.connect(_toggle_hair_shader)
	hair_panel.settings_requested.connect(_update_hair_settings)
	hair_panel.model_requested.connect(_change_hair_model)
	hair_panel.advanced_settings_requested.connect(_update_advanced_hair_settings)
	hair_panel.occlusion_requested.connect(_change_hair_occlusion)
	hair_panel.hdr_requested.connect(_change_optical_hdr)
	fiber_filter_menu = OptionButton.new()
	for label: String in ["Filtrage · MSAA 4× (référence)","Filtrage · Spatial 150 % (exp.)","Filtrage · Spatial 200 %","Filtrage · Temporel (TAA)"]:
		fiber_filter_menu.add_item(label)
	for index: int in fiber_filter_menu.item_count:
		fiber_filter_menu.set_item_disabled(index,not FiberFilter.supported(index,RenderingServer.get_current_rendering_method()))
	fiber_filter_menu.tooltip_text = "Aperçu uniquement. Spatial 200 % : détail stable, coût GPU supérieur. Temporel : plus doux, risque de traînées. 150 % expérimental : grille non entière."
	fiber_filter_menu.item_selected.connect(_change_fiber_filter)
	controls.add_child(fiber_filter_menu)
	_build_hair_lighting(controls)
	controls.add_child(hairline_render_row)
	fiber_lod_menu = OptionButton.new()
	fiber_lod_menu.add_item("LOD 0 · fibres de référence",0)
	fiber_lod_menu.add_item("LOD 1 · 50 % des fibres / 14 points max",1)
	fiber_lod_menu.add_item("LOD 2 · 25 % des fibres / 10 points max (exp.)",2)
	fiber_lod_menu.add_item("Cartes capillaires · prototype (sans attaches)",3)
	fiber_lod_menu.add_item("Hybride · cartes + fibres protégées (exp.)",4)
	fiber_lod_menu.add_item("Multicouche · mèches intérieures + fibres (exp.)",5)
	fiber_lod_menu.add_item("Multicouche adaptatif · sous-mèches (exp.)",6)
	fiber_lod_menu.add_item("Multicouche · couverture conservatrice (exp.)",7)
	fiber_lod_menu.add_item("Multicouche · fibres supérieures 6 faces (exp.)",8)
	fiber_lod_menu.add_item("Multicouche · drapé anti-regroupement (exp.)",9)
	fiber_lod_menu.add_item("Multicouche · longueur frontale (exp.)",10)
	fiber_lod_menu.add_item("Rubans GPU · courbes originales (exp.)",11)
	fiber_lod_menu.add_item("Rubans GPU · LOD moyen 50 % (exp.)",12)
	fiber_lod_menu.add_item("Rubans GPU · LOD distant 25 % (exp.)",13)
	fiber_lod_menu.add_item("Rubans GPU · 4C indépendantes, 42 points (exp.)",14)
	fiber_lod_menu.add_item("Rubans GPU · 4C compactes indépendantes (exp.)",15)
	fiber_lod_menu.tooltip_text = "LOD de fibres : attaches et parents conservés. Cartes : projection originale sur rubans. Hybride : les parents attachés ou protégés restent en fibres. Multicouche : sélection intérieure projetée, fibres extérieures conservées. La densité source reste inchangée. Rubans GPU : courbes originales, matériau avancé, mode statique expérimental sans attaches ni ombres qualifiées."
	fiber_lod_menu.item_selected.connect(_change_ribbon_lod_selection)
	controls.add_child(fiber_lod_menu)
	ribbon_prewarm_button = Button.new()
	ribbon_prewarm_button.text = "Préconstruire les 3 LOD GPU"
	ribbon_prewarm_button.tooltip_text = "Calcul explicite en atelier, cache borné à 128 Mio de données brutes. Aucun LOD automatique en jeu."
	ribbon_prewarm_button.pressed.connect(func() -> void:
		var result: Dictionary = backend.prewarm_ribbon_lods()
		_set_status("LOD GPU préparés · %.1f Mo · %.0f ms"%[float(result.cache_bytes)/1000000.0,result.prewarm_ms] if not result.is_empty() else "Préconstruction refusée : source ou budget incompatible.")
		_update_fiber_info())
	controls.add_child(ribbon_prewarm_button)
	ribbon_prewarm_button.hide()
	impostor_bake_button = _button(controls,"Générer et sauvegarder le LOD atlas",_bake_impostor)
	impostor_load_button = _button(controls,"Charger le dernier LOD atlas",_load_impostor)
	impostor_auto_toggle = CheckBox.new()
	impostor_auto_toggle.text = "LOD atlas automatique (exp.)"
	impostor_auto_toggle.tooltip_text = "Atlas précalculé, uniquement pour une coiffure et un éclairage identiques. Entrée à 65 px, retour aux fibres à 90 px. Pas de relighting ni de fondu."
	controls.add_child(impostor_auto_toggle)
	impostor_auto_toggle.toggled.connect(func(active: bool) -> void:
		if active:
			_tick_impostor()
		elif _impostor_controller!=null:
			_impostor_controller.reset()
		_update_impostor_controls())
	impostor_info = _note(controls,"Atlas absent · géométrie complète.")
	_impostor_timer = Timer.new()
	_impostor_timer.wait_time = 0.1
	add_child(_impostor_timer)
	_impostor_timer.timeout.connect(_tick_impostor)
	_impostor_timer.start()
	for control: Control in [impostor_bake_button,impostor_load_button,impostor_auto_toggle,impostor_info]:
		control.hide()
	ribbon_coverage_toggle = CheckBox.new()
	ribbon_coverage_toggle.text = "LOD · volume complémentaire (exp.)"
	ribbon_coverage_toggle.tooltip_text = "Approximation du volume des fibres omises; aucun élargissement des cheveux. Forward+ uniquement, non qualifié en jeu."
	ribbon_coverage_toggle.toggled.connect(func(active: bool) -> void:
		if not backend.set_ribbon_lod_coverage(active):
			ribbon_coverage_toggle.set_pressed_no_signal(false)
			_set_status("Volume complémentaire indisponible.")
		_update_fiber_info())
	controls.add_child(ribbon_coverage_toggle)
	ribbon_coverage_toggle.hide()
	ribbon_shadow_toggle = CheckBox.new()
	ribbon_shadow_toggle.text = "Rubans GPU · ombres opaques (exp.)"
	ribbon_shadow_toggle.tooltip_text = "Active la projection d’ombres des rubans. Activer aussi les ombres de la source principale dans Éclairage. Ombres fines sous-échantillonnées, pas de transmittance physique."
	ribbon_shadow_toggle.toggled.connect(func(active: bool) -> void:
		_drop_impostor()
		if not backend.set_ribbon_shadows(active):
			ribbon_shadow_toggle.set_pressed_no_signal(false)
			_set_status("Ombres de rubans disponibles uniquement en Forward+.")
		_update_fiber_info())
	controls.add_child(ribbon_shadow_toggle)
	ribbon_shadow_toggle.hide()
	coherent_core_toggle = CheckBox.new()
	coherent_core_toggle.text = "Mèches · matériau cohérent (exp.)"
	coherent_core_toggle.tooltip_text = "Modes 7–10 + shader avancé : mêmes pigments, diffusion et auto-ombrage que les fibres; comparaison sans reconstruire le maillage."
	coherent_core_toggle.toggled.connect(func(active: bool) -> void: backend.set_coherent_core(active))
	controls.add_child(coherent_core_toggle)
	coherent_core_toggle.hide()
	fiber_lod_menu.hide()
	micro_controls = VBoxContainer.new()
	controls.add_child(micro_controls)
	var micro_header := Button.new()
	micro_header.text = "Micro-mèches · réglages"
	micro_header.toggle_mode = true
	micro_controls.add_child(micro_header)
	var micro_fields := VBoxContainer.new()
	micro_controls.add_child(micro_fields)
	micro_strength = _micro_spin(micro_fields,"Regroupement",0.0,100.0,5.0,0.0," %")
	micro_radius = _micro_spin(micro_fields,"Rayon local",3.0,12.0,0.5,6.0," mm")
	micro_flyaway = _micro_spin(micro_fields,"Mèches rebelles",0.0,100.0,5.0,0.0," %")
	micro_flyaway.tooltip_text = "Relâche le regroupement de certaines fibres de manière déterministe. Aucun effet sans regroupement."
	micro_strength.tooltip_text = "Attire progressivement les fibres libres compatibles, sans modifier les guides ni les attaches."
	_button(micro_fields,"Appliquer les micro-mèches",func() -> void: _toggle_fibers(fiber_toggle.button_pressed))
	micro_fields.hide()
	micro_header.toggled.connect(func(active: bool) -> void: micro_fields.visible = active)

	volume_controls = VBoxContainer.new()
	controls.add_child(volume_controls)
	# Keep primary bundle controls above look-development sections.
	controls.move_child(volume_controls,fiber_width_menu.get_index()+1)
	volume_controls.add_theme_constant_override("separation",4)
	volume_spread = _volume_spin("Volume",1.0,10.0,0.5,3.5," mm")
	volume_clump = _volume_spin("Regroupement",0.0,100.0,5.0,55.0," %")
	volume_variation = _volume_spin("Variation",0.0,100.0,5.0,50.0," %")
	_button(volume_controls,"Recalculer le volume",func() -> void: _toggle_fibers(fiber_toggle.button_pressed))
	fiber_info = _note(controls,"Fibres triangulaires · aperçu non simulé.")
	for control: Control in [volume_toggle,anatomical_toggle,flow_row,hairline_render_row,micro_controls,fiber_count_menu,fiber_width_menu,fiber_color_picker,hair_panel,fiber_filter_menu,volume_controls,fiber_info]:
		control.hide()


func _build_hair_lighting(parent: Control) -> void:
	lighting_panel = VBoxContainer.new()
	parent.add_child(lighting_panel)
	var header := Button.new()
	header.text = "Éclairage de studio"
	header.toggle_mode = true
	lighting_panel.add_child(header)
	var fields := VBoxContainer.new()
	lighting_panel.add_child(fields)
	lighting_preset = OptionButton.new()
	for label: String in HairLighting.PRESETS:
		lighting_preset.add_item(label)
	fields.add_child(lighting_preset)
	lighting_shadows = CheckBox.new()
	lighting_shadows.text = "Ombres de la source principale"
	lighting_shadows.tooltip_text = "Ombres opaques classiques, pas de carte d'opacité capillaire."
	fields.add_child(lighting_shadows)
	lighting_intensity = _micro_spin(fields,"Intensité",25.0,200.0,5.0,100.0," %")
	lighting_preset.item_selected.connect(func(_value: int) -> void: _change_hair_lighting())
	lighting_shadows.toggled.connect(func(_value: bool) -> void: _change_hair_lighting())
	lighting_intensity.value_changed.connect(func(_value: float) -> void: _change_hair_lighting())
	_button(fields,"Réinitialiser la lumière",func() -> void:
		lighting_preset.select(0)
		lighting_shadows.set_pressed_no_signal(false)
		lighting_intensity.set_value_no_signal(100.0)
		_change_hair_lighting()
	)
	fields.hide()
	header.toggled.connect(func(open: bool) -> void: fields.visible = open)


func _change_hair_lighting() -> void:
	_drop_impostor()
	_update_impostor_controls()
	if not hair_lighting.apply(lighting_preset.selected,lighting_shadows.button_pressed,lighting_intensity.value*0.01):
		_set_status("Éclairage indisponible.")
		return
	_set_status("Éclairage de studio · géométrie inchangée.")


func _change_hair_model(advanced_model: bool) -> void:
	_drop_impostor()
	_update_impostor_controls()
	if not backend.set_advanced_hair(advanced_model):
		hair_panel.model_menu.select(0)
		hair_panel.model_fields.hide()
		_set_status("Modèle capillaire indisponible.")
		return
	_set_status("Diffusion capillaire avancée." if advanced_model else "Shader capillaire de référence.")
	_update_occlusion_feedback()


func _change_hair_occlusion(strength: float) -> void:
	_drop_impostor()
	_update_impostor_controls()
	var ok: bool = backend.set_hair_occlusion(strength)
	_update_occlusion_feedback()
	if not ok:
		_set_status("Volume d'occultation indisponible · matériau de référence sans auto-ombrage.")


func _change_optical_hdr(enabled: bool) -> void:
	_drop_impostor()
	_update_impostor_controls()
	if not backend.set_optical_hdr(enabled):
		_set_status("Volume HDR indisponible.")
	_update_occlusion_feedback()


func _update_occlusion_feedback() -> void:
	if hair_panel==null or hair_panel.occlusion_feedback==null:
		return
	var info: Dictionary = backend._optical_status
	if not info.is_empty():
		hair_panel.occlusion_feedback.text = "Volume %s · %s · perte masse %.2f %% · %.0f ms%s"%[info.get("resolution",Vector3i.ZERO),"HDR" if info.get("hdr_tau",false) else "référence",info.get("encoded_mass_relative_error",0.0)*100.0,info.get("bake_ms",0.0)," · cache" if info.get("optical_cache_hit",false) else ""]
	elif hair_panel.occlusion.value>0:
		hair_panel.occlusion_feedback.text = "En attente de racines individuelles et du modèle avancé."
	else:
		hair_panel.occlusion_feedback.text = "Auto-ombrage désactivé."


func _update_advanced_hair_settings(settings: Dictionary) -> void:
	_drop_impostor()
	_update_impostor_controls()
	hair_panel.feedback.text = "Matériau actualisé · coiffure inchangée." if backend.set_advanced_hair_settings(settings) else "Paramètres refusés."


func _toggle_hair_shader(enabled: bool) -> void:
	_drop_impostor()
	_update_impostor_controls()
	if not backend.set_hair_shader(enabled):
		hair_panel.reject_shader()
		_set_status("Matériau capillaire indisponible.")
		return
	_set_status("Shader capillaire expérimental · matériau seul." if enabled else "Matériau de référence standard.")
	_update_occlusion_feedback()


func _update_hair_settings(settings: Dictionary) -> void:
	_drop_impostor()
	_update_impostor_controls()
	if not backend.set_hair_settings(settings):
		hair_panel.feedback.text = "Paramètres refusés."
	else:
		hair_panel.feedback.text = "Matériau actualisé · coiffure inchangée."


func _micro_spin(parent: Control, label: String, minimum: float, maximum: float, step: float, initial: float, suffix: String) -> SpinBox:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var title := Label.new()
	title.text = label
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.step = step
	spin.value = initial
	spin.suffix = suffix
	spin.custom_minimum_size.x = 106
	row.add_child(spin)
	return spin


func _volume_spin(label: String, minimum: float, maximum: float, step: float, initial: float, suffix: String) -> SpinBox:
	var row := HBoxContainer.new()
	volume_controls.add_child(row)
	var title := Label.new()
	title.text = label
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.step = step
	spin.value = initial
	spin.suffix = suffix
	spin.custom_minimum_size.x = 106
	row.add_child(spin)
	return spin


func _flow_mode_changed(enabled: bool) -> void:
	flow_strength_menu.disabled = not enabled
	if fiber_toggle.button_pressed:
		_toggle_fibers(true)


func _anatomical_mode_changed(_enabled: bool) -> void:
	_update_volume_count_labels()
	if fiber_toggle.button_pressed:
		_toggle_fibers(true)


func _update_volume_count_labels() -> void:
	var independent: bool = anatomical_toggle.button_pressed and volume_toggle.button_pressed
	var selected_id: int = fiber_count_menu.get_selected_id()
	# Only anatomical preview can request the extra authoring density.
	if independent and fiber_count_menu.item_count==5:
		fiber_count_menu.add_item("49 152 racines individuelles · haute densité",64)
		fiber_count_menu.add_item("98 304 racines · master (atelier)",128)
	elif not independent and fiber_count_menu.item_count==7:
		fiber_count_menu.remove_item(6)
		fiber_count_menu.remove_item(5)
		if selected_id>=64:
			fiber_count_menu.select(4)
	for index: int in fiber_count_menu.item_count:
		var count: int = fiber_count_menu.get_item_id(index)
		if count==128:
			fiber_count_menu.set_item_text(index,"98 304 racines · master (atelier)")
		else:
			fiber_count_menu.set_item_text(index,"49 152 racines individuelles · haute densité" if count==64 else ("%d racines individuelles"%(count*768) if independent else "%d fibres / follicule"%count))


func _volume_mode_changed(enabled: bool) -> void:
	if not enabled:
		anatomical_toggle.set_pressed_no_signal(false)
	fiber_count_menu.clear()
	var counts: Array = [4,8,16,24,32] if enabled else [1,2,4,8]
	for count: int in counts:
		fiber_count_menu.add_item("%d fibres / follicule"%count,count)
	fiber_count_menu.select(2)
	_update_volume_count_labels()
	anatomical_toggle.visible = enabled and fiber_toggle.button_pressed
	volume_controls.visible = enabled and fiber_toggle.button_pressed and not anatomical_toggle.button_pressed
	if fiber_toggle.button_pressed:
		_toggle_fibers(true)


func _volume_options() -> Dictionary:
	if not volume_toggle.button_pressed:
		return {}
	var options: Dictionary = {"spread_m":volume_spread.value*0.001,"clump":volume_clump.value*0.01,
		"variation":volume_variation.value*0.01}
	if anatomical_toggle.button_pressed and undercoat.button_pressed and fiber_lod_menu.get_selected_id()==11:
		options.studio_undercoat = true
	if anatomical_toggle.button_pressed and fiber_count_menu.get_selected_id()>=64:
		options.max_vertices = ScalpLimits.MASTER_VERTICES if fiber_count_menu.get_selected_id()==128 else ScalpLimits.HIGH_DENSITY_VERTICES
		options.max_samples = 16
	return options


## Fixed-light atlas is valid for one exact source publication and appearance.
## The O(N) source hash is calculated only on explicit bake/load; periodic
## validation is a small appearance snapshot and identity/token checks.
func _impostor_eligible() -> bool:
	return ready_for_review and not backend.portrait_enabled and fiber_toggle.button_pressed and anatomical_toggle.button_pressed and fiber_lod_menu.get_selected_id() in [11,14,15] and not backend.simulating() and not backend._expansion_suspended and not backend._fiber_dirty and backend.fiber_node.visible and is_instance_valid(backend._ribbon_node) and not backend._ribbon_shadows_enabled and not backend._ribbon_coverage_enabled and RenderingServer.get_current_rendering_method()=="forward_plus"

func _impostor_appearance_key() -> String:
	var data: Array = ["studio-atlas-v1",identity.morphs,backend._lod_level,backend._volume_options.get("variation",0.5),backend._occlusion_strength,backend._hdr_tau,backend._optical_status.get("strands",0)]
	for key: String in HairAdvanced.DEFAULTS:
		var value: Variant = backend.advanced_hair_material.get_shader_parameter(key)
		data.append(value)
	for light: DirectionalLight3D in hair_lighting._lights:
		data.append([backend.body.global_transform.affine_inverse()*light.global_transform,light.light_energy,light.light_color,light.shadow_enabled])
	var env: Environment = hair_lighting._environment
	data.append([env.ambient_light_energy,env.ambient_light_color,env.ambient_light_source,env.tonemap_mode,env.tonemap_exposure])
	if backend._frame!=null:
		data.append(backend._frame.skin_transform(&"head"))
	return var_to_bytes(data).hex_encode().sha256_text()

func _drop_impostor() -> void:
	if _impostor_controller!=null:
		_impostor_controller.reset()
	_impostor_controller = null
	if is_instance_valid(_impostor_node):
		_impostor_node.queue_free()
		_impostor_node.hide()
	_impostor_node = null
	_impostor_full = null
	_impostor_token = 0
	_impostor_appearance = ""
	if impostor_auto_toggle!=null:
		impostor_auto_toggle.set_pressed_no_signal(false)

func _update_impostor_controls() -> void:
	if impostor_bake_button==null:
		return
	var visible_mode: bool = fiber_toggle.button_pressed and anatomical_toggle.button_pressed and fiber_lod_menu.get_selected_id() in [11,14,15]
	var eligible: bool = _impostor_eligible()
	for control: Control in [impostor_bake_button,impostor_load_button,impostor_auto_toggle,impostor_info]:
		control.visible = visible_mode
	impostor_bake_button.disabled = not eligible or _impostor_busy
	impostor_load_button.disabled = not eligible or _impostor_busy
	impostor_auto_toggle.disabled = not eligible or _impostor_busy or _impostor_controller==null
	if _impostor_busy:
		impostor_info.text = "Capture des 13 vues en cours."
	elif _impostor_controller==null:
		impostor_info.text = "Atlas absent ou périmé · fibres complètes."
	else:
		impostor_info.text = "Atlas chargé · "+("2 triangles" if not _impostor_full.visible else "fibres complètes")

func _tick_impostor() -> void:
	if _impostor_controller==null:
		_update_impostor_controls()
		return
	if not _impostor_eligible() or backend._ribbon_node!=_impostor_full or backend._ribbon_source_token!=_impostor_token or _impostor_appearance_key()!=_impostor_appearance:
		_drop_impostor()
		_update_impostor_controls()
		return
	if impostor_auto_toggle.button_pressed:
		_impostor_controller.update(preview.camera)
	_update_impostor_controls()

func _bake_impostor() -> void:
	if not _impostor_eligible() or _impostor_busy:
		return
	_finish_stroke(false)
	_drop_impostor()
	var appearance_key: String = _impostor_appearance_key()
	var token: int = backend._ribbon_source_token
	var full: Node3D = backend._ribbon_node
	_impostor_busy = true
	_update_impostor_controls()
	var result: Dictionary = await ImpostorCapture.bake_studio(self,_impostor_directory,appearance_key,256,true)
	_impostor_busy = false
	if result.is_empty() or not _impostor_eligible() or backend._ribbon_source_token!=token or backend._ribbon_node!=full or _impostor_appearance_key()!=appearance_key:
		_set_status("Capture refusée ou source modifiée · fibres complètes conservées.")
		_update_impostor_controls()
		return
	_load_impostor()

func _load_impostor() -> void:
	if not _impostor_eligible() or _impostor_busy:
		return
	_drop_impostor()
	var appearance_key: String = _impostor_appearance_key()
	var source: Dictionary = backend._scalp_preview.source_data(backend._ribbon_source_token)
	var signature: String = ImpostorCapture.source_signature(source,appearance_key)
	var candidate: Node3D = ImpostorPlayback.build(_impostor_directory,AABB(),0,signature) if not signature.is_empty() else null
	if candidate==null:
		_set_status("Atlas absent ou incompatible · régénérer pour cette coiffure.")
		_update_impostor_controls()
		return
	backend.fiber_node.add_child(candidate)
	var controller := ImpostorLod.new()
	if not controller.configure(backend._ribbon_node,candidate,backend._ribbon_metrics.bounds):
		candidate.queue_free()
		_update_impostor_controls()
		_set_status("Atlas incompatible avec la géométrie résidente.")
		return
	_impostor_node = candidate
	_impostor_full = backend._ribbon_node
	_impostor_token = backend._ribbon_source_token
	_impostor_appearance = appearance_key
	_impostor_controller = controller
	impostor_auto_toggle.set_pressed_no_signal(true)
	_tick_impostor()
	_set_status("Atlas compatible chargé · LOD automatique expérimental.")

func _toggle_fibers(enabled: bool) -> void:
	_drop_impostor()
	for control: Control in [volume_toggle,fiber_count_menu,fiber_width_menu,fiber_color_picker,hair_panel,fiber_filter_menu,fiber_info]:
		control.visible = enabled
	anatomical_toggle.visible = enabled and volume_toggle.button_pressed
	flow_row.visible = anatomical_toggle.visible and anatomical_toggle.button_pressed
	hairline_render_row.visible = flow_row.visible
	micro_controls.visible = flow_row.visible
	fiber_lod_menu.visible = flow_row.visible
	ribbon_prewarm_button.visible = enabled and flow_row.visible and fiber_lod_menu.get_selected_id() in [11,12,13]
	ribbon_coverage_toggle.visible = enabled and flow_row.visible and fiber_lod_menu.get_selected_id() in [12,13]
	ribbon_shadow_toggle.visible = enabled and flow_row.visible and fiber_lod_menu.get_selected_id() in [11,12,13,14,15]
	volume_controls.visible = enabled and volume_toggle.button_pressed and not anatomical_toggle.button_pressed
	if enabled and not dense_toggle.button_pressed:
		dense_toggle.button_pressed = true
	if enabled:
		if not fiber_filter.enable(preview.viewport,fiber_filter_menu.selected,RenderingServer.get_current_rendering_method()):
			fiber_filter_menu.select(FiberFilter.REFERENCE)
			fiber_filter.enable(preview.viewport,FiberFilter.REFERENCE,RenderingServer.get_current_rendering_method())
	else:
		fiber_filter.restore()
	if not backend.set_fiber_preview(enabled,fiber_count_menu.get_selected_id(),float(fiber_width_menu.get_selected_id()),_volume_options(),anatomical_toggle.button_pressed,float(flow_strength_menu.get_selected_id())*0.01 if anatomical_toggle.button_pressed and flow_toggle.button_pressed else 0.0,
		float(hairline_density_menu.get_selected_id())*0.01 if anatomical_toggle.button_pressed else 0.0,
		float(hairline_taper_menu.get_selected_id())*0.01 if anatomical_toggle.button_pressed else 0.0,
		micro_strength.value*0.01 if anatomical_toggle.button_pressed else 0.0,
		micro_radius.value*0.001,
		micro_flyaway.value*0.01 if anatomical_toggle.button_pressed else 0.0,
		fiber_lod_menu.get_selected_id() if anatomical_toggle.button_pressed else 0,
		float(front_volume_menu.get_selected_id())*0.01 if anatomical_toggle.button_pressed else 0.0,
		float(front_band_menu.get_selected_id())*0.01 if anatomical_toggle.button_pressed else 0.0,
		float(hairline_irregularity_menu.get_selected_id())*0.01 if anatomical_toggle.button_pressed else 0.0,
		reference_drape_transport if enabled else 0.0,reference_lock_transport if enabled else 0.0,reference_dense_contact and enabled,reference_lock_spread if enabled else 0.0,reference_part_binding and enabled,reference_part_density if enabled else 0.0):
		if enabled and anatomical_toggle.button_pressed and fiber_lod_menu.get_selected_id()!=0:
			var rejected_cards: bool = fiber_lod_menu.get_selected_id()==3
			var rejected_ribbon: bool = fiber_lod_menu.get_selected_id() in [11,12,13,14,15]
			fiber_lod_menu.select(0)
			_toggle_fibers(true)
			if fiber_toggle.button_pressed:
				_set_status("Cartes incompatibles avec la géométrie ou les attaches. Référence conservée." if rejected_cards else ("Rubans GPU indisponibles pour ces courbes ou attaches. Référence conservée." if rejected_ribbon else "Budget LOD incompatible avec la géométrie ou les attaches. Référence conservée."))
			return
		fiber_toggle.set_pressed_no_signal(false)
		backend.set_fiber_preview(false)
		fiber_filter.restore()
		for control: Control in [volume_toggle,anatomical_toggle,flow_row,hairline_render_row,micro_controls,fiber_count_menu,fiber_width_menu,fiber_color_picker,hair_panel,fiber_filter_menu,volume_controls,fiber_info]:
			control.hide()
		fiber_lod_menu.hide()
		_set_status("Budget du maillage de fibres dépassé. Choisir moins de fibres.")
		return
	_update_fiber_info()

func _change_ribbon_lod_selection(_index: int) -> void:
	_drop_impostor()
	var mode: int = fiber_lod_menu.get_selected_id()
	if fiber_toggle.button_pressed and anatomical_toggle.button_pressed and mode in [11,12,13] and backend.switch_prebuilt_ribbon_lod(mode-11):
		_update_fiber_info()
		return
	_toggle_fibers(fiber_toggle.button_pressed)

func _change_fiber_filter(index: int) -> void:
	if not fiber_toggle.button_pressed:
		return
	if not fiber_filter.enable(preview.viewport,index,RenderingServer.get_current_rendering_method()):
		fiber_filter_menu.select(fiber_filter.mode)
		_set_status("Mode de filtrage indisponible sur ce moteur.")
		return
	_set_status("Filtrage de l'aperçu modifié · géométrie inchangée.")

func _change_scalp_coverage(_index: int) -> void:
	if not backend.set_scalp_coverage(float(scalp_coverage_menu.get_selected_id())*0.01):
		scalp_coverage_menu.select(0)
		backend.set_scalp_coverage(0.0)
		_set_status("Fond racines indisponible : bake UV refusé.")
	else:
		_set_status("Fond racines modifié · maillage inchangé.")
	_update_fiber_info()


func _update_fiber_info() -> void:
	_update_impostor_controls()
	if ribbon_shadow_toggle!=null:
		ribbon_shadow_toggle.visible = fiber_toggle.button_pressed and anatomical_toggle.button_pressed and fiber_lod_menu.get_selected_id() in [11,12,13,14,15]
		ribbon_shadow_toggle.set_pressed_no_signal(backend._ribbon_shadows_enabled)
		ribbon_shadow_toggle.disabled = RenderingServer.get_current_rendering_method()!="forward_plus" or backend.simulating()
	if ribbon_prewarm_button!=null:
		ribbon_prewarm_button.visible = fiber_toggle.button_pressed and anatomical_toggle.button_pressed and fiber_lod_menu.get_selected_id() in [11,12,13]
		ribbon_prewarm_button.disabled = not backend.fiber_stats.has("ribbon_source_points") or backend.simulating()
	if ribbon_coverage_toggle!=null:
		ribbon_coverage_toggle.visible = fiber_toggle.button_pressed and anatomical_toggle.button_pressed and fiber_lod_menu.get_selected_id() in [12,13]
		ribbon_coverage_toggle.set_pressed_no_signal(backend._ribbon_coverage_enabled)
		ribbon_coverage_toggle.disabled = RenderingServer.get_current_rendering_method()!="forward_plus" or backend.simulating()
	if coherent_core_toggle!=null:
		coherent_core_toggle.visible = fiber_toggle.button_pressed and anatomical_toggle.button_pressed and fiber_lod_menu.get_selected_id() in [7,8,9,10]
	if scalp_coverage_menu!=null:
		scalp_coverage_menu.disabled = not fiber_toggle.button_pressed or not anatomical_toggle.button_pressed or fiber_lod_menu.get_selected_id() in [3,4] or backend.simulating() or backend._expansion_suspended
		scalp_detail_toggle.disabled = scalp_coverage_menu.disabled or backend.scalp_coverage_stats.is_empty()
	if hair_panel!=null:
		hair_panel.set_card_mode(backend.fiber_stats.has("card_count") and fiber_toggle.button_pressed)
		hair_panel.set_ribbon_mode(backend.fiber_stats.has("ribbon_source_points") and fiber_toggle.button_pressed)
		hair_panel.card_label.text = "Rubans GPU · matériau avancé" if backend.fiber_stats.has("ribbon_source_points") else ("Cartes + fibres protégées" if backend.fiber_stats.has("hybrid_tube_fibers") else "Shader des cartes · automatique")
	_update_occlusion_feedback()
	if fiber_info==null or not fiber_toggle.button_pressed:
		return
	var stats: Dictionary = backend.fiber_stats
	if backend.simulating() and backend.macro_motion_active():
		fiber_info.text = "Rubans GPU · mouvement secondaire · %d fibres"%stats.get("fibers",0)
	elif backend.simulating() and backend.ribbon_motion_active():
		fiber_info.text = "Rubans GPU · interpolation expérimentale des guides CPU · %d fibres"%stats.get("fibers",0)
	elif backend.simulating() or backend._expansion_suspended:
		fiber_info.text = "Aperçu de fibres suspendu."
	elif not backend.fiber_node.visible:
		fiber_info.text = "Aperçu indisponible : budget ou géométrie invalide."
	else:
		if stats.has("card_count"):
			fiber_info.text = "%d cartes · %d triangles · %.0f ms CPU · %d fibres source"%[stats.card_count,stats.triangles,stats.build_ms,stats.fibers]
		else:
			fiber_info.text = "%d fibres · %d triangles · %.0f ms CPU · %d racines omises"%[stats.fibers,stats.triangles,stats.build_ms,stats.skipped_roots]
		if volume_toggle.button_pressed:
			fiber_info.text += "\n%d sommets · %d enfants attachés · %d omis"%[stats.vertices,stats.get("attached_corrected",0),stats.get("attached_omitted",0)]
			if stats.has("surface_samples"):
				fiber_info.text += "\n%d racines individuelles · %d omises · %d attachées"%[stats.surface_samples,stats.surface_omitted,stats.surface_attached]
				if stats.has("card_count"):
					fiber_info.text += "\nAtlas %d × %d · projection max %.1f mm · aperçu expérimental"%[stats.card_atlas_width,stats.card_atlas_height,stats.card_max_projection_depth_m*1000.0]
					if stats.has("hybrid_tube_fibers"):
						fiber_info.text += "\n%d fibres protégées · %d fibres projetées"%[stats.hybrid_tube_fibers,stats.hybrid_card_source_fibers]
				elif stats.has("layered_source_fibers"):
					fiber_info.text += "\nMulticouche · %d fibres individuelles · %d fibres projetées dans %d mèches"%[stats.layered_tube_fibers,stats.layered_core_fibers,stats.get("layered_card_count",0)]
					if stats.layered_core_fibers==0:
						fiber_info.text += "\nAucune mèche intérieure compatible : fibres conservées."
					if stats.has("layered_rescued_parents"):
						fiber_info.text += "\n%d groupes récupérés · %d fibres projetées supplémentaires"%[stats.layered_rescued_parents,stats.get("layered_rescued_consumed",0)]
					if stats.has("layered_inner_sources"):
						fiber_info.text += "\nNoyau : %d · intermédiaire : %d · projections refusées : %d"%[stats.layered_inner_sources,stats.layered_middle_sources,stats.layered_coverage_rejected_fits]
					if stats.has("layered_upper_sources"):
						fiber_info.text += "\nCouche supérieure : %d fibres 6 faces · finition : %d fibres 3 faces"%[stats.layered_upper_sources,stats.layered_finishing_sources]
					if stats.get("surface_front_volume",0.0)>0.0:
						fiber_info.text += "\nRedistribution frontale profonde : %.0f %% · %d racines"%[stats.surface_front_volume*100.0,stats.surface_front_dense_count]
				elif stats.has("ribbon_source_points"):
					fiber_info.text += "\nRubans GPU · %d nœuds affichés · %.1f Mo · %.0f ms assemblage"%[stats.ribbon_source_points,float(stats.ribbon_texture_bytes+stats.ribbon_instance_bytes)/1000000.0,stats.ribbon_build_ms]
					fiber_info.text += "\nCache LOD · %d niveaux · %.1f Mo bruts"%[int(stats.get("ribbon_cached_levels",[]).size()),float(stats.get("ribbon_cache_bytes",0))/1000000.0]
					if stats.get("ribbon_lod_level",0)>0:
						fiber_info.text += "\nLOD · %d / %d fibres · %d / %d nœuds"%[stats.fibers,stats.ribbon_full_source_fibers,stats.ribbon_source_points,stats.ribbon_full_source_points]
					if stats.has("coil_accepted"):
						fiber_info.text += "\n4C indépendantes : %d régénérées · %d refusées · %d protégées"%[stats.coil_accepted,stats.coil_rejected,stats.coil_protected]
				elif stats.has("lod_level"):
					fiber_info.text += "\nLOD %d · %d / %d fibres source · %d obligatoires"%[stats.lod_level,stats.fibers,stats.lod_source_fibers,stats.lod_mandatory]
				if stats.get("surface_cache_hit",false):
					fiber_info.text += "\nCache : rubans réutilisés" if stats.get("ribbon_cache_hit",false) else ("\nCache : source réutilisée" if stats.has("ribbon_source_points") else "\nCache : maillage réutilisé")
				elif stats.get("surface_expand_cache_hit",false):
					fiber_info.text += "\nCache : expansion réutilisée"
				elif stats.get("surface_evaluate_cache_hit",false):
					fiber_info.text += "\nCache : racines évaluées réutilisées"
				if not backend.scalp_coverage_stats.is_empty():
					fiber_info.text += "\nFond racines : %d² · %.0f ms CPU"%[backend.scalp_coverage_stats.resolution,backend.scalp_coverage_stats.bake_ms]
				elif not scalp_coverage_menu.disabled and scalp_coverage_menu.get_selected_id()>0:
					fiber_info.text += "\nFond racines indisponible : bake UV refusé."
				if stats.get("surface_hairline_irregularity",0.0)>0.0:
					fiber_info.text += "\nBordure irrégulière : %.0f %%"%[stats.surface_hairline_irregularity*100.0]
				if stats.get("surface_front_band_bias",0.0)>0.0:
					fiber_info.text += "\nBande frontale ciblée : %.0f %%"%[stats.surface_front_band_bias*100.0]
				if stats.get("surface_density_bias",0.0)>0.0:
					fiber_info.text += "\n%d racines dans la bande front / tempes"%stats.get("surface_anterior_samples",0)
				if stats.has("frontal_length_changed"):
					fiber_info.text += "\nLongueur frontale : %d fibres · déplacement max %.2f mm"%[stats.frontal_length_changed,stats.frontal_length_max_displacement_m*1000.0]
				if stats.has("drape_changed"):
					fiber_info.text += "\nDrapé : %d / %d courbes relaxées · projection frontale approximative"%[stats.drape_changed,stats.drape_candidates]
				if stats.has("clump_changed"):
					fiber_info.text += "\n%s%d fibres regroupées · %d protégées · %d refusées"%["Source : " if stats.has("lod_level") else "",stats.clump_changed,stats.get("clump_skipped_protected",0)+stats.get("clump_skipped_pins",0),stats.get("clump_rejected",0)]
			if stats.has("flow_blended"):
				fiber_info.text += "\n%s%d fibres interpolées · %d refusées"%["Source : " if stats.has("lod_level") else "",stats.flow_blended,stats.flow_rejected]
			if stats.get("effective_samples_max",0)>0:
				fiber_info.text += " · %d points max/fibre"%stats.effective_samples_max
		if fiber_width_menu.get_selected_id()>1:
			fiber_info.text += "\nÉpaisseur exagérée, aperçu uniquement."

func _toggle_dense_preview(enabled: bool) -> void:
	blend_toggle.disabled = not enabled
	backend.set_dense_preview(enabled)
	_update_fiber_info()
	if ready_for_review and not backend.simulating():
		_set_status("Aperçu : %d guides + %d enfants géométriques · non simulés."%[backend.posed_curves.size(),backend.expanded_curves.size()] if enabled else "Aperçu des guides éditables.")

func _toggle_blend_preview(enabled: bool) -> void:
	if not backend.set_blend_preview(enabled):
		blend_toggle.set_pressed_no_signal(not enabled)
		_set_status("Interpolation refusée.")
		return
	_set_status("Interpolation multi-guides · groupes et textures respectés. Recalcul au relâchement du pinceau." if enabled else "Expansion par guide voisin.")

func _refresh(message: String = "") -> bool:
	_drop_impostor()
	direction_tool.cancel()
	_cancel_bundle_preview()
	tied_tool.cancel(true)
	if not appearance.apply_hair(identity) or not backend.error.is_empty():
		_set_status("Échec du document : "+backend.error)
		return false
	backend.set_selection(brush.selected)
	workspace_panel.set_document_summary(identity.groom.curves.count(),identity.groom.curves.groups().size())
	if group_panel!=null:
		group_panel.refresh()
		group_panel.sync_selection()
		group_panel.accessory_panel.refresh(backend.accessory_preview.fit_status)
	braid_view.update(backend)
	_update_fiber_info()
	if not message.is_empty():
		_set_status(message)
	return true

func _on_workspace_page(index: int) -> void:
	if index in [Workspace.Page.SCULPT,Workspace.Page.GROUPS,Workspace.Page.PHYSICS]:
		_drop_impostor()
	if index!=Workspace.Page.SCULPT:
		direction_tool.close()
	if index!=Workspace.Page.GROUPS:
		_cancel_bundle_preview()
		tied_tool.cancel(true)
	if ready_for_review:
		backend.set_group_preview(index==Workspace.Page.GROUPS)
		if group_panel!=null:
			group_panel.accessory_panel.refresh(backend.accessory_preview.fit_status)
	if brush.active:
		_finish_stroke(false)
	_gather_ids.clear()
	if overlay!=null:
		overlay.hide()
	if index==Workspace.Page.GROUPS and tool!=Tool.SELECT:
		select_tool(Tool.SELECT)
	elif index==Workspace.Page.SCULPT and tool==Tool.SELECT:
		select_tool(_last_sculpt_tool)

func select_tool(index: int) -> void:
	if direction_tool!=null and direction_tool.visible:
		direction_tool.close()
	if index<0 or index>=_tool_buttons.size():
		return
	if brush.active:
		_finish_stroke(false)
	_gather_ids.clear()
	tool = index
	if tool==Tool.SELECT:
		workspace_panel.show_page(Workspace.Page.GROUPS)
	else:
		_last_sculpt_tool = tool
		workspace_panel.show_page(Workspace.Page.SCULPT)
	if growth_controls!=null:
		growth_controls.visible = tool==Tool.GROW
	if texture_controls!=null:
		texture_controls.visible = tool==Tool.TEXTURE
	if shape_hint!=null:
		shape_hint.visible = tool==Tool.SMOOTH or tool==Tool.VOLUME_UP or tool==Tool.VOLUME_DOWN
		match tool:
			Tool.SMOOTH:
				shape_hint.text = "Adoucit les courbures au contact sans raccourcir la mèche."
			Tool.VOLUME_UP:
				shape_hint.text = "Soulève les mèches depuis la racine en conservant leur longueur."
			Tool.VOLUME_DOWN:
				shape_hint.text = "Rabat les mèches vers le plan tangent au cuir chevelu."
	for i: int in _tool_buttons.size():
		_tool_buttons[i].set_pressed_no_signal(i==index)

func _change_physics(value: float,key: String) -> void:
	if not ready_for_review or identity.groom.curves==null:
		return
	var parameters: Dictionary = identity.groom.curves.parameters()
	parameters[key] = value
	if identity.groom.curves.set_parameters(parameters) and backend.simulating():
		backend.dynamics.update_parameters(identity.groom.curves)

func _simulation_ids() -> Array[int]:
	var result: Array[int] = []
	var ids: Array[int] = identity.groom.curves.ids()
	var limit: int = mini(sim_count.get_selected_id(),Dynamics.MAX_GUIDES)
	for id: int in brush.selected:
		if ids.has(id) and result.size()<limit:
			result.append(id)
	var count: int = mini(ids.size(),limit)
	for i: int in count:
		var id: int = ids[floori(float(i)*ids.size()/count)]
		if result.size()<count and not result.has(id):
			result.append(id)
	for id: int in ids:
		if result.size()>=count:
			break
		if not result.has(id):
			result.append(id)
	return result

func _toggle_simulation(enabled: bool) -> void:
	if enabled:
		_drop_impostor()
	if enabled:
		_cancel_bundle_preview()
		tied_tool.cancel(true)
		braid_view.clear()
	if not ready_for_review:
		return
	if not enabled:
		_stop_physics()
		return
	_finish_stroke(true)
	var ids: Array[int] = _simulation_ids()
	var posed: bool = surface_toggle.button_pressed and surface_pose_toggle.button_pressed
	var started: bool
	if macro_motion_toggle.button_pressed:
		started = backend.enable_macro_motion()
	elif posed:
		started = backend.enable_posed_simulation(identity.groom,ids)
	else:
		started = backend.enable_simulation(identity.groom,ids,pick_surface if surface_toggle.button_pressed else null)
	if not started:
		sim_toggle.set_pressed_no_signal(false)
		_set_status("Mouvement secondaire indisponible : sélectionner des rubans GPU sans attaches." if macro_motion_toggle.button_pressed else "Échec de démarrage du solveur de référence.")
		return
	ribbon_motion_toggle.disabled = true
	macro_motion_toggle.disabled = true
	if backend.macro_motion_active():
		motion_toggle.disabled = false
		surface_toggle.disabled = true
		surface_pose_toggle.disabled = true
		sim_count.disabled = true
		surface_step_button.disabled = true
		_motion_time = 0.0
		_metrics_time = 0.25
		metrics_label.text = "GPU · mouvement secondaire borné"
		metrics_label.show()
		motion_toggle.set_pressed_no_signal(true)
		set_process(true)
		_set_status("Mouvement secondaire GPU · boucles rigides · collisions non simulées.")
		return
	var static_surface: bool = backend.dynamics.static_surface_enabled()
	var mesh_mode: bool = static_surface or posed
	motion_toggle.disabled = static_surface
	surface_toggle.disabled = true
	surface_pose_toggle.disabled = true
	surface_step_button.disabled = not mesh_mode
	sim_count.disabled = true
	_motion_time = 0.0
	_metrics_time = 0.25
	metrics_label.text = "Simulation CPU · initialisation"
	metrics_label.show()
	set_process(not mesh_mode)
	if mesh_mode:
		_show_surface_metrics()
		_set_status("Peau animée · active la rotation et avance pas à pas. Pas de collision continue entre poses." if posed else "Surface réelle · pas manuel, pose de repos. Les distances hors bande restent inconnues.")
	else:
		_set_status("Simulation CPU de %d guides · rubans GPU interpolés (collisions individuelles non qualifiées)."%ids.size() if backend.ribbon_motion_active() else "Simulation CPU de %d guides · aperçu des guides uniquement. Le coiffage reste dans le document de repos."%ids.size())

func _stop_physics() -> void:
	var was_running: bool = is_processing() or backend.simulating()
	set_process(false)
	if sim_toggle!=null:
		sim_toggle.set_pressed_no_signal(false)
	if ribbon_motion_toggle!=null:
		ribbon_motion_toggle.disabled = false
	if macro_motion_toggle!=null:
		macro_motion_toggle.disabled = false
	if sim_count!=null:
		sim_count.disabled = surface_toggle!=null and surface_toggle.button_pressed
	if surface_toggle!=null:
		surface_toggle.disabled = false
	if surface_pose_toggle!=null:
		surface_pose_toggle.disabled = false
	if surface_step_button!=null:
		surface_step_button.disabled = true
	if group_panel!=null:
		group_panel.attachment_step_button.disabled = true
	if motion_toggle!=null:
		motion_toggle.set_pressed_no_signal(false)
		motion_toggle.disabled = true
	if backend.simulating():
		backend.stop_simulation()
	if was_running:
		_reset_head()
		appearance.publish_pose()
	if metrics_label!=null:
		metrics_label.text = "Physique désactivée."
		metrics_label.hide()

func _toggle_surface_mode(enabled: bool) -> void:
	if enabled and macro_motion_toggle!=null:
		macro_motion_toggle.set_pressed_no_signal(false)
	if not ready_for_review or backend.simulating():
		return
	if enabled:
		sim_count.select(0)
	sim_count.disabled = enabled
	surface_step_button.visible = enabled
	surface_step_button.disabled = true
	surface_pose_toggle.visible = enabled

func _step_surface() -> void:
	if not backend.simulating() or not (backend.dynamics.static_surface_enabled() or backend.dynamics.posed_surface_enabled()):
		return
	if backend.dynamics.posed_surface_enabled() and motion_toggle.button_pressed:
		_advance_head_motion(1.0/60.0)
	appearance.publish_pose(1.0/60.0)
	if not backend.simulating():
		_stop_physics()
		_set_status(backend.error)
		return
	_show_surface_metrics()

func _show_surface_metrics() -> void:
	var posed: bool = backend.dynamics.posed_surface_enabled()
	var m: Dictionary = backend.dynamics.posed_surface_metrics() if posed else backend.dynamics.static_surface_metrics()
	var title: String = "Peau animée" if posed else "Maillage de repos"
	if not m.get("valid",false):
		metrics_label.text = title+" · mesures indisponibles"
		metrics_label.modulate = Color("#e0ab72")
		return
	metrics_label.text = "%s · %d guide(s) · %.1f ms · %d plafonds\nLongueur RMS %.2f %% / max %.2f %% · Pénétration locale %.2f mm · Traversées %d · Signes incertains %d · Hors bande/rayon %d\nAncrages exempts : %.2f mm / %d traversée(s)"%[title,m.guides,m.solve_ms,m.capped_solves,m.rms_segment_error_pct,m.max_segment_error_pct,m.free_depth_m*1000.0,m.free_crossings,m.free_unknown_sign+m.free_unknown_crossings,m.free_beyond_sign_band+m.free_no_nearest,m.pinned_depth_m*1000.0,m.pinned_crossings]
	if posed:
		metrics_label.text += "\nPose %.1f ms · Contacts %.1f ms · Racines %.1f ms · Total %.1f ms"%[m.get("refit_ms",0.0),m.get("contact_prepare_ms",0.0),m.get("root_evaluate_ms",0.0),m.get("total_ms",0.0)]
	metrics_label.modulate = Color("#e0ab72") if m.free_crossings>0 or m.free_unknown_sign>0 or m.free_unknown_crossings>0 or m.free_depth_m>0.001 or m.capped_solves>0 or m.max_segment_error_pct>3.0 else Color.WHITE

func _toggle_motion(enabled: bool) -> void:
	_motion_time = 0.0
	if not enabled:
		_reset_head()
		appearance.publish_pose()

func _reset_head() -> void:
	if _head_bone>=0:
		var skeleton: Skeleton3D = appearance.adaptive_rig.skeleton
		skeleton.set_bone_pose_rotation(_head_bone,_head_rest_rotation)
		skeleton.force_update_all_bone_transforms()

func _advance_head_motion(delta: float) -> void:
	if _head_bone<0:
		return
	_motion_time += delta
	var skeleton: Skeleton3D = appearance.adaptive_rig.skeleton
	skeleton.set_bone_pose_rotation(_head_bone,_head_rest_rotation*Quaternion(Vector3.UP,sin(_motion_time*2.0)*0.45))
	skeleton.force_update_all_bone_transforms()

func _process(delta: float) -> void:
	if not backend.simulating():
		_stop_physics()
		if not backend.error.is_empty():
			_set_status(backend.error)
		return
	if motion_toggle.button_pressed:
		_advance_head_motion(delta)
	appearance.publish_pose(delta)
	_metrics_time += delta
	if _metrics_time>=0.25 and backend.simulating():
		_metrics_time = 0.0
		if backend.macro_motion_active():
			metrics_label.text = "GPU · %d fibres · rotation %.2f° · longueurs conservées (pas de collision)"%[backend.fiber_stats.get("fibers",0),rad_to_deg(backend._macro_motion.angle())]
			return
		var m: Dictionary = backend.dynamics.metrics(backend.colliders)
		if not m.is_empty():
			_show_physics_metrics(m)

func _show_physics_metrics(m: Dictionary) -> void:
	metrics_label.text = "CPU · %d guides · %.1f ms · %d itérations cumulées · %d plafonds\nLongueur RMS %.2f %% / max %.2f %% · Pénétration capsules %.2f mm · Ancrage exempt %.2f mm · Temps perdu %.2f s"%[m.guides,m.solve_ms,m.iterations,m.capped_solves,m.rms_segment_error_pct,m.max_segment_error_pct,m.max_penetration_m*1000.0,m.pinned_exception_max_m*1000.0,m.dropped_seconds]
	metrics_label.modulate = Color("#e0ab72") if m.max_segment_error_pct>3.0 or m.rms_segment_error_pct>1.0 or m.capped_solves>0 else Color.WHITE

func select_morph(index: int) -> bool:
	if not ready_for_review or index<0 or index>=4:
		return false
	_finish_stroke(false)
	_stop_physics()
	var variants: Array[Dictionary] = [{},{"height":-0.8,"head_width":0.6},{"height":0.8,"head_height":-0.45,"weight":0.45},{"gender":-0.7,"head_width":-0.6}]
	for key: String in DNA.PARAMETERS:
		identity.set_morph(key,0.0)
	for key: String in variants[index]:
		if not identity.set_morph(key,variants[index][key]):
			return false
	morph_menu.select(index)
	if not appearance.apply_anatomy(identity) or not pick_surface.fit(backend.body):
		_set_status("Échec de morphologie.")
		return false
	_capture_head()
	if not _refresh("Morphologie refaite · le document de courbes reste identique."):
		return false
	frame_head()
	return true

func _on_preview_exit() -> void:
	overlay.hide()
	if brush.active and tool==Tool.GROW:
		_finish_stroke(true)

## Release may arrive outside the SubViewport (e.g. on another control).
## A held growth timer must never survive that release.
func _input(event: InputEvent) -> void:
	if ready_for_review and brush.active and tool==Tool.GROW and event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
		_finish_stroke(true)

func _view_position(position: Vector2) -> Vector2:
	return position*Vector2(preview.viewport.size)/preview.container.size

func _view_input(event: InputEvent) -> void:
	if not ready_for_review:
		return
	if preview.handle_input(event):
		_tick_impostor()
		_finish_stroke(false)
		overlay.hide()
		preview.container.accept_event()
		return
	if direction_tool.is_visible_in_tree():
		overlay.hide()
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed:
				preview.container.grab_focus()
				direction_tool.place(_view_position(event.position))
			preview.container.accept_event()
		return
	# Rendering/physics/body settings must not accidentally sculpt a guide
	# just because an old brush remained active in another workspace.
	if workspace_panel.active not in [Workspace.Page.SCULPT,Workspace.Page.GROUPS]:
		overlay.hide()
		return
	if event is InputEventMouseMotion:
		var position: Vector2 = _view_position(event.position)
		overlay.show_brush(event.position,radius_slider.value,brush.active)
		if brush.active and (event.button_mask&MOUSE_BUTTON_MASK_LEFT):
			_update_stroke(position,event.relative)
			preview.container.accept_event()
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		preview.container.grab_focus()
		if event.pressed:
			_start_stroke(_view_position(event.position))
		else:
			_finish_stroke(true)
		preview.container.accept_event()

func _hits(position: Vector2) -> Dictionary:
	return brush.hits(position,radius_slider.value)

func _start_stroke(position: Vector2) -> void:
	if direction_tool.is_visible_in_tree():
		direction_tool.place(position)
		return
	if group_panel.accessory_panel.is_visible_in_tree():
		return
	if group_panel.tied_panel.is_visible_in_tree():
		if tied_tool.armed_slot>=0:
			tied_tool.place(position)
		return
	if group_panel.bundle_panel.is_visible_in_tree():
		return
	if brush.active:
		return
	if not _gather_ids.is_empty():
		_place_gather(position)
		return
	_stop_physics()
	brush.subtract_selection = group_panel.selection_mode.selected==1
	if tool==Tool.SELECT and group_panel.precision_selection.button_pressed:
		_select_single_guide(position)
		return
	braid_view.ids.clear()
	braid_view.clear()
	brush.texture_profile = texture_menu.selected
	var selection_only: bool = workspace_panel.selection_only.button_pressed
	if selection_only and tool!=Tool.SELECT and brush.selected.is_empty():
		_set_status("Sélectionnez des mèches dans Groupes ou désactivez la limite de sélection.")
		return
	if not brush.begin(position,radius_slider.value,tool,selection_only):
		return
	if tool!=Tool.SELECT and ((blend_toggle.button_pressed and dense_toggle.button_pressed) or fiber_toggle.button_pressed):
		backend.suspend_blend_preview(true)
	backend.set_selection(brush.selected)
	if tool==Tool.CUT or tool==Tool.SMOOTH or tool==Tool.VOLUME_UP or tool==Tool.VOLUME_DOWN or tool==Tool.TEXTURE or tool==Tool.SELECT:
		_update_stroke(position,Vector2.ZERO)
	elif tool==Tool.GROW:
		_growth_position = position
		_grow_tick()
		growth_timer.start()

func _update_stroke(position: Vector2, relative: Vector2) -> void:
	if brush.active and tool==Tool.GROW:
		_growth_position = position
		return
	if brush.update(position,relative,radius_slider.value,strength_slider.value):
		_refresh()
	backend.set_selection(brush.selected)
	group_panel.sync_selection()

func _grow_tick() -> void:
	if not brush.active or tool!=Tool.GROW:
		growth_timer.stop()
		return
	if brush.grow(_growth_position,radius_slider.value,strength_slider.value,growth_rate_slider.value,GROW_INTERVAL):
		_refresh()
	backend.set_selection(brush.selected)
	_set_status("Allongement · %d guides · +%.1f cm max%s"%[brush.selected.size(),brush.growth_max_m*100.0," · limite de résolution atteinte" if brush.growth_blocked>0 else ""])

func _finish_stroke(commit: bool) -> void:
	if growth_timer!=null:
		growth_timer.stop()
	if not brush.active:
		return
	var finished: bool = brush.finish(commit)
	if not commit and finished:
		_refresh()
	if not backend.suspend_blend_preview(false):
		_set_status("Échec de reconstruction de l'interpolation.")
		return
	_update_fiber_info()
	group_panel.sync_selection()
	if not finished:
		_set_status("Échec de la transaction de coiffage.")
		return
	if commit:
		if tool==Tool.SELECT:
			_set_status("%d guides sélectionnés · sélection temporaire."%brush.selected.size())
		elif tool==Tool.GROW:
			_set_status("Allongement enregistré · +%.1f cm max. Ctrl+Z pour annuler."%(brush.growth_max_m*100.0))
		elif tool==Tool.TEXTURE:
			_set_status("Texture locale · %d guides sélectionnés · %d refus de résolution. Ctrl+Z pour annuler."%[brush.selected.size(),brush.texture_blocked])
		else:
			_set_status("Geste enregistré · %d guides sélectionnés. Ctrl+Z pour annuler."%brush.selected.size())
	else:
		_set_status("Geste annulé.")

func undo() -> void:
	direction_tool.cancel(true)
	_cancel_bundle_preview()
	tied_tool.cancel(true)
	_gather_ids.clear()
	_finish_stroke(false)
	_stop_physics()
	if editor.undo():
		_refresh("Modification annulée.")

func redo() -> void:
	direction_tool.cancel(true)
	_cancel_bundle_preview()
	tied_tool.cancel(true)
	_gather_ids.clear()
	_finish_stroke(false)
	_stop_physics()
	if editor.redo():
		_refresh("Modification rétablie.")

func save_groom() -> bool:
	if not ready_for_review:
		return false
	_finish_stroke(true)
	var payload: String = JSON.stringify(identity.groom.to_dictionary(),"",true,true)
	if payload.to_utf8_buffer().size()>Set.MAX_BYTES:
		_set_status("Document trop volumineux.")
		return false
	var file := FileAccess.open(SAVE_PATH+".tmp",FileAccess.WRITE)
	if file==null:
		_set_status("Écriture impossible.")
		return false
	file.store_string(payload)
	file.flush()
	var error: Error = file.get_error()
	file.close()
	if error!=OK or DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE_PATH+".tmp"),ProjectSettings.globalize_path(SAVE_PATH))!=OK:
		_set_status("Sauvegarde non remplacée : erreur d'écriture.")
		return false
	_set_status("Coiffure enregistrée · %d octets · user://groom_studio_preview.json"%payload.to_utf8_buffer().size())
	return true

func load_groom() -> bool:
	direction_tool.cancel(true)
	_cancel_bundle_preview()
	tied_tool.cancel(true)
	braid_view.ids.clear()
	braid_view.clear()
	if not ready_for_review:
		return false
	_gather_ids.clear()
	_finish_stroke(false)
	var file := FileAccess.open(SAVE_PATH,FileAccess.READ)
	if file==null or file.get_length()>Set.MAX_BYTES:
		_set_status("Pas de coiffure enregistrée, ou fichier trop volumineux.")
		return false
	var payload: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	var candidate: RefCounted = DNA.new().groom
	if not candidate.read_dictionary(payload,8) or not candidate.uses_curves():
		_set_status("Document incompatible ou invalide ; coiffure actuelle conservée.")
		return false
	_stop_physics()
	identity.groom = candidate
	editor.bind(candidate.curves)
	_sync_loaded_groom_controls()
	brush.selected.clear()
	backend.clear_guide_tints()
	return _refresh("Coiffure rechargée · %d guides. Historique local réinitialisé."%candidate.curves.count())

func _unhandled_key_input(event: InputEvent) -> void:
	if not ready_for_review or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode==KEY_ESCAPE and direction_tool.is_visible_in_tree():
		direction_tool.cancel()
	elif event.keycode==KEY_ESCAPE and (tied_tool.armed_slot>=0 or not tied_tool.preview.nodes.is_empty()):
		tied_tool.cancel()
		_set_status("Placement ou aperçu annulé.")
	elif event.keycode==KEY_ESCAPE and not bundle_preview.nodes.is_empty():
		_cancel_bundle_preview()
		_set_status("Aperçu de tresse annulé.")
	elif event.keycode==KEY_ESCAPE and not _gather_ids.is_empty():
		_gather_ids.clear()
		_set_status("Placement annulé.")
	elif event.keycode==KEY_ESCAPE and brush.active:
		_finish_stroke(false)
	elif event.keycode==KEY_F:
		frame_head()
	elif event.keycode==KEY_Z and event.ctrl_pressed:
		if event.shift_pressed:
			redo()
		else:
			undo()
	else:
		return
	get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and ready_for_review:
		direction_tool.cancel()
		tied_tool.armed_slot = -1
		_gather_ids.clear()
		_finish_stroke(false)
		_stop_physics()

func _prepare_group_edit() -> void:
	_gather_ids.clear()
	_finish_stroke(false)
	_stop_physics()

func _group_selection_changed() -> void:
	_cancel_bundle_preview()
	tied_tool.cancel(true)
	if braid_view.ids!=brush.selected:
		braid_view.ids.clear()
		braid_view.clear()
	backend.set_selection(brush.selected)
	group_panel.sync_selection()
	_set_status("%d guides sélectionnés."%brush.selected.size())

func _arm_gather(fraction: float) -> void:
	if not ready_for_review:
		return
	_prepare_group_edit()
	var members: Array[int] = group_panel.active_members()
	if members.size()<2:
		_set_status("Choisir un groupe d'au moins deux guides.")
		return
	_gather_ids = members
	_gather_fraction = fraction
	brush.selected = members.duplicate()
	backend.set_selection(brush.selected)
	_set_status("Cliquer le point d'attache dans la vue, à la profondeur moyenne des mèches. Échap : annuler.")

func _gather_data(ids: Array[int]) -> Dictionary:
	var sources: Dictionary = {}
	var frames: Dictionary = {}
	for id: int in ids:
		sources[id] = editor.document.points(id)
		frames[id] = backend.follicle_frame(id)
	return {"sources":sources,"frames":frames}

func _place_gather(position: Vector2) -> void:
	var ids: Array[int] = _gather_ids.duplicate()
	_gather_ids.clear()
	var data: Dictionary = _gather_data(ids)
	var center: Vector3 = Gather.centroid(data.sources,data.frames,_gather_fraction)
	if not center.is_finite():
		_set_status("Groupe invalide.")
		return
	var depth: float = -preview.camera.to_local(backend.body.to_global(center)).z
	if depth<=preview.camera.near:
		_set_status("Point hors de la vue.")
		return
	var target: Vector3 = backend.body.to_local(preview.camera.project_position(position,depth))
	var contact: Dictionary = pick_surface.nearest_contact(target)
	if contact.get("sign_reliable",false) and contact.signed_distance<0.0:
		_set_status("Point d'attache à l'intérieur de la peau : refusé.")
		return
	var result: Dictionary = Gather.gather(data.sources,data.frames,target,_gather_fraction)
	if not result.get("valid",false):
		_set_status("Attache hors de portée ou trop contrainte. Aucune mèche modifiée.")
		return
	if not editor.begin():
		return
	if not editor.update(result.changes):
		editor.cancel()
		_set_status("Attache refusée : transaction invalide.")
		return
	if not editor.commit():
		return
	_refresh("Attache sculptée · %d guides · écart max %.1f mm. Pas de lien physique."%[ids.size(),result.max_error_m*1000.0])

func _select_single_guide(position: Vector2) -> void:
	var contacts: Dictionary = brush.selection_contacts(_hits(position))
	var best: int = -1
	var strength: float = -1.0
	for id: int in contacts:
		if contacts[id].falloff>strength or (contacts[id].falloff==strength and id<best):
			best = id
			strength = contacts[id].falloff
	if best<0:
		_set_status("Aucun guide éligible sous le clic. Ajustez le filtre ou le rayon.")
		return
	if brush.selected.has(best):
		brush.selected.erase(best)
	elif group_panel.selection_mode.selected!=1:
		brush.selected.append(best)
	_group_selection_changed()

func _inspect_braid() -> void:
	var ids: Array[int] = brush.selected.duplicate()
	if ids.size()!=3:
		ids = group_panel.active_members()
	if ids.size()!=3:
		_set_status("Inspection : sélectionner exactement 3 guides.")
		return
	_prepare_group_edit()
	brush.selected = ids.duplicate()
	backend.set_selection(brush.selected)
	braid_view.ids = ids
	braid_view.update(backend)
	braid_view.frame_selection(backend,preview)
	_set_status("3 brins colorés · épaisseur de diagnostic. Clic droit pour tourner.")

func _braid_selection(turns: int, radius: float) -> bool:
	return _apply_braid(brush.selected.duplicate(),turns,radius)

func _braid_group(turns: int, radius: float) -> bool:
	return _apply_braid(group_panel.active_members(),turns,radius)

func _apply_braid(ids: Array[int], turns: int, radius: float) -> bool:
	_prepare_group_edit()
	if ids.size()!=3:
		_set_status("Tresse : choisir un groupe de trois guides exactement.")
		return false
	var result: Dictionary = GroupActions.braid(_gather_data(ids),ids,turns,radius)
	if result.is_empty():
		_set_status("Tresse refusée : guides trop courts, écartés, courbés ou résolution insuffisante.")
		return false
	if not editor.begin():
		return false
	if not editor.update(result.changes):
		editor.cancel()
		return false
	if not editor.commit():
		return false
	brush.selected = ids.duplicate()
	braid_view.ids = ids.duplicate()
	var ok: bool = _refresh("Tresse sculptée · %d croisements alternés · longueur conservée."%result.crossings)
	if ok:
		braid_view.frame_selection(backend,preview)
	return ok

func _cancel_bundle_preview() -> void:
	var had_preview: bool = not bundle_preview.nodes.is_empty()
	bundle_preview.clear()
	if had_preview and group_panel!=null:
		group_panel.bundle_panel.reset_preview()


func _preview_bundle_braid(sections: Array, turns: int, radius: float) -> bool:
	_cancel_bundle_preview()
	_prepare_group_edit()
	braid_view.ids.clear()
	braid_view.clear()
	var ids: Array[int] = []
	for section: Array in sections:
		ids.append_array(section)
	var result: Dictionary = GroupActions.bundle_braid(_gather_data(ids),sections,turns,radius)
	if result.is_empty():
		group_panel.bundle_panel.show_result("Tresse impossible : choisissez des mèches plus longues, proches et orientées ensemble, ou réduisez les tours.",false)
		return false
	if not bundle_preview.show_candidate(backend,result,sections,editor.document.encode()):
		group_panel.bundle_panel.show_result("Aperçu impossible : budget ou géométrie invalide.",false)
		return false
	bundle_preview.frame(backend,preview)
	var message: String = "Aperçu des 3 mèches seules · %d guides · %d croisements. Coiffure inchangée."%[ids.size(),result.crossings]
	group_panel.bundle_panel.show_result(message,true)
	_set_status(message)
	return true


func _apply_bundle_braid() -> bool:
	if bundle_preview.changes.is_empty() or editor.document==null:
		return false
	if editor.document.encode()!=bundle_preview.source_snapshot:
		_cancel_bundle_preview()
		_set_status("La coiffure a changé. Prévisualisez à nouveau.")
		return false
	var changes: Dictionary = bundle_preview.changes.duplicate(true)
	var sections: Array = bundle_preview.bundles.duplicate(true)
	var ids: Array[int] = []
	ids.assign(changes.keys())
	_cancel_bundle_preview()
	if not editor.begin():
		return false
	if not editor.update(changes):
		editor.cancel()
		return false
	if not editor.commit():
		return false
	brush.selected = ids
	var message: String = "Tresse de 3 mèches appliquée · %d guides · Ctrl+Z pour annuler."%ids.size()
	var ok: bool = _refresh(message)
	var inspecting: bool = ok and bundle_preview.show_committed(backend,sections)
	if inspecting:
		message += " · Vue des 3 mèches seules."
	group_panel.bundle_panel.show_result(message,false,inspecting)
	return ok


func _start_attachment(fraction: float) -> bool:
	_cancel_bundle_preview()
	tied_tool.cancel(true)
	_prepare_group_edit()
	braid_view.clear()
	var ids: Array[int] = group_panel.active_members()
	if ids.size()<2 or ids.size()>Dynamics.MAX_GUIDES:
		_set_status("Attache : choisir 2 à %d guides préalablement rassemblés."%Dynamics.MAX_GUIDES)
		return false
	var handles: Dictionary = GroupActions.attachment_handles(_gather_data(ids),ids,fraction)
	if handles.is_empty():
		return false
	var posed: bool = surface_toggle.button_pressed and surface_pose_toggle.button_pressed
	var started: bool
	if posed:
		started = backend.enable_posed_simulation(identity.groom,ids,handles)
	else:
		started = backend.enable_simulation(identity.groom,ids,pick_surface if surface_toggle.button_pressed else null,handles)
	if not started:
		_set_status("Attache refusée : vérifier le rassemblement à 0,5 mm et la compatibilité du solveur.")
		return false
	sim_toggle.set_pressed_no_signal(true)
	sim_count.disabled = true
	surface_toggle.disabled = true
	surface_pose_toggle.disabled = true
	motion_toggle.disabled = backend.dynamics.static_surface_enabled()
	group_panel.attachment_step_button.disabled = false
	_motion_time = 0.0
	set_process(false)
	metrics_label.show()
	_show_attachment_metrics()
	_set_status("Attache physique CPU · pas manuel · "+("peau animée" if posed else ("surface au repos" if surface_toggle.button_pressed else "capsules"))+".")
	return true

func _step_attachment() -> void:
	if not backend.simulating() or not backend.dynamics.attachment_enabled():
		return
	if motion_toggle.button_pressed:
		_advance_head_motion(1.0/60.0)
	appearance.publish_pose(1.0/60.0)
	if not backend.simulating():
		_stop_physics()
		_set_status(backend.error)
		return
	_show_attachment_metrics()

func _show_attachment_metrics() -> void:
	var m: Dictionary = backend.dynamics.attachment_metrics()
	var lengths: Dictionary
	var mesh_mode: bool = backend.dynamics.static_surface_enabled() or backend.dynamics.posed_surface_enabled()
	if mesh_mode:
		lengths = backend.dynamics.posed_surface_metrics() if backend.dynamics.posed_surface_enabled() else backend.dynamics.static_surface_metrics()
	else:
		lengths = backend.dynamics.metrics(backend.colliders)
	if m.is_empty() or lengths.is_empty():
		metrics_label.text = "Attache · mesures indisponibles"
		return
	metrics_label.text = "Attache · %d points · écart max %.3f mm (limite %.1f) · %.1f ms CPU\nLongueur max %.2f %%"%[m.handles,m.max_pair_distance_m*1000.0,m.tolerance_m*1000.0,lengths.solve_ms,lengths.max_segment_error_pct]
	if mesh_mode:
		metrics_label.text += " · Pénétration locale %.2f mm · Traversées %d · Inconnus %d"%[lengths.free_depth_m*1000.0,lengths.free_crossings,lengths.free_unknown_sign+lengths.free_unknown_crossings+lengths.free_beyond_sign_band+lengths.free_no_nearest]
	else:
		metrics_label.text += " · Pénétration capsules %.2f mm"%(lengths.max_penetration_m*1000.0)
	metrics_label.modulate = Color.WHITE if m.converged else Color("#e0ab72")
