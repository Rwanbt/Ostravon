extends HBoxContainer

const ShortCuts = preload("res://systems/character/groom/curves/humanoit_short_cuts.gd")
const STYLES := [
	{"name":"Court balayé", "profile":0, "length":0.065, "sweep":80, "lift":6, "part":0},
	{"name":"Ondulé mi-long", "profile":1, "length":0.16, "sweep":70, "lift":10, "part":0},
	{"name":"Raie latérale", "profile":0, "length":0.14, "sweep":30, "lift":8, "part":75},
	{"name":"Boucles larges", "profile":4, "length":0.12, "sweep":25, "lift":12, "part":0},
]
const TONES := {"Brun":"#39251b", "Châtain":"#79472b", "Cuivré":"#b65b32", "Blond":"#dab479"}
var studio: Control
var styles := MenuButton.new()
var portrait := CheckBox.new()
var preview := Button.new()
var tones := MenuButton.new()

func build(lab: Control) -> void:
	studio = lab
	styles.text = "Coupes ▾"
	styles.tooltip_text = "Préparer une coupe dans Départ, sans remplacer la coiffure."
	for style: Dictionary in STYLES:
		styles.get_popup().add_item(style.name)
	for label: String in ShortCuts.NAMES:
		styles.get_popup().add_item("Humanoit · "+label)
	styles.get_popup().index_pressed.connect(prepare_style)
	preview.text = "Cheveux"
	preview.tooltip_text = "Aperçu dense ou retour aux guides. Le calcul peut prendre plusieurs secondes."
	preview.pressed.connect(toggle_preview)
	tones.text = "Teinte ▾"
	tones.tooltip_text = "Teinte globale ou mèches temporaires sur les rubans GPU."
	for tone: String in TONES:
		tones.get_popup().add_item(tone)
	tones.get_popup().add_separator("Sélection · aperçu GPU")
	for tone: String in TONES:
		tones.get_popup().add_item("Mèches · "+tone)
	tones.get_popup().add_item("Atténuer la sélection")
	tones.get_popup().add_item("Effacer les mèches colorées")
	tones.get_popup().index_pressed.connect(apply_tone)
	for button: Button in [styles,preview,tones]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_child(button)
	portrait.text = "Portrait"
	portrait.tooltip_text = "Filtrage Humanoit · 98 304 fibres au prochain aperçu. Calcul plus long."
	portrait.toggled.connect(func(enabled: bool) -> void:
		studio._drop_impostor()
		studio.backend.set_portrait(enabled)
		studio._update_impostor_controls())
	add_child(portrait)
	studio.fiber_toggle.toggled.connect(sync_preview)
	sync_preview(studio.fiber_toggle.button_pressed)

func sync_preview(_enabled: bool) -> void:
	var visible_fibers: bool = studio.fiber_toggle.button_pressed
	preview.text = "Guides" if visible_fibers else "Cheveux"
	tones.disabled = not visible_fibers

func prepare_style(index: int) -> void:
	studio.workspace_panel.show_page(studio.Workspace.Page.START)
	if index>=STYLES.size():
		var cut := index-STYLES.size()
		var item: int = studio.groom_start_menu.get_item_index(ShortCuts.FIRST_ID+cut)
		studio.groom_start_menu.select(item)
		studio.groom_start_menu.item_selected.emit(item)
		studio.groom_guide_density.select(studio.groom_guide_density.get_item_index(2))
		studio._set_status("%s · ajustez la longueur puis cliquez sur Nouvelle coiffure."%ShortCuts.NAMES[cut])
		return
	var style: Dictionary = STYLES[index]
	studio.groom_start_menu.select(1)
	studio.groom_start_menu.item_selected.emit(1)
	studio.profile_menu.select(style.profile)
	studio.profile_menu.item_selected.emit(style.profile)
	studio.groom_guide_density.select(studio.groom_guide_density.get_item_index(2))
	studio.length_slider.value = style.length
	studio.groom_sweep.value = style.sweep
	studio.groom_front_lift.value = style.lift
	studio.groom_crown_swirl.value = 45
	studio.groom_hairline_flow.value = 85
	studio.groom_part_strength.value = style.part
	studio.groom_part_position.value = -35 if style.part else 0
	studio.groom_part_crown_preserve.value = 75 if style.part else 0
	studio._set_status("%s · ajustez les paramètres puis cliquez sur Nouvelle coiffure."%style.name)

func apply_tone(index: int) -> void:
	if index==tones.get_popup().item_count-1:
		studio.backend.clear_guide_tints()
		studio._set_status("Couleur globale restaurée.")
		return
	if index>TONES.size():
		var erase := index==tones.get_popup().item_count-2
		var pigment := Color.TRANSPARENT if erase else Color(TONES[TONES.keys()[index-TONES.size()-1]])
		var count: int = studio.backend.preview_guide_tint(studio.brush.selected,pigment,studio.strength_slider.value,erase)
		studio._set_status("%d fibres teintées · aperçu temporaire, non enregistré."%count if count>0 or (erase and not studio.brush.selected.is_empty()) else "Sélectionnez des guides et activez les rubans GPU.")
		return
	var color := Color(TONES[tones.get_popup().get_item_text(index)])
	studio.fiber_color_picker.color = color
	studio.fiber_color_picker.color_changed.emit(color)

func toggle_preview() -> void:
	if studio.brush.active or studio.backend.simulating():
		studio._set_status("Terminez le geste ou arrêtez la simulation avant de changer d’aperçu.")
		return
	if studio.fiber_toggle.button_pressed:
		studio.fiber_toggle.button_pressed = false
		studio.dense_toggle.button_pressed = false
		return
	studio.volume_toggle.button_pressed = true
	studio.anatomical_toggle.button_pressed = true
	studio.flow_toggle.button_pressed = studio.identity.groom.curves.parameters().profile<4
	studio.hairline_density_menu.select(2)
	studio.hairline_taper_menu.select(2)
	studio.front_band_menu.select(1)
	studio.hairline_irregularity_menu.select(2)
	studio.micro_strength.value = 35
	studio.micro_flyaway.value = 20
	studio.fiber_count_menu.select(studio.fiber_count_menu.get_item_index(128 if portrait.button_pressed else 32))
	studio.fiber_width_menu.select(0)
	studio.fiber_lod_menu.select(studio.fiber_lod_menu.get_item_index(11))
	studio.fiber_filter_menu.select(studio.FiberFilter.SPATIAL_200)
	studio.fiber_toggle.button_pressed = true
	if studio.fiber_toggle.button_pressed and studio.fiber_lod_menu.get_selected_id()==11:
		studio.scalp_coverage_menu.select(4)
		studio.scalp_coverage_menu.item_selected.emit(4)
