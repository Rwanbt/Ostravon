extends Control
## Reference and variant are kept in independent viewports with identical stages.

const MENU := "res://ui/menus/main_menu.tscn"
const THEME := preload("res://ui/design_system/ostravon_theme.tres")
const MAP_INSPECTOR := preload("res://labs/material_lab/material_map_inspector.gd")
const MAP_SHADER := preload("res://labs/material_lab/map_preview.gdshader")
const MAP_NAMES := ["Albédo", "Normales", "ORM", "Occlusion (R)", "Rugosité (G)", "Métal (B)", "Profondeur"]
const EXPORT_DIR := "user://material_lab"
const QUAD_METERS := 2.0

var catalog := MaterialCatalog.new()
var _ids: Array[StringName] = []
var _master: BaseMaterial3D
var _production_master: BaseMaterial3D
var _review_root := GeneratedPlasterPreview.ROOT
var _structured_review_root := GeneratedPlasterPreview.SOURCE_ROOT
var _review: GeneratedPlasterPreview
var _review_select: OptionButton
var _review_reload: Button
var _review_controls: VBoxContainer
var _review_hint: Label
var _candidate_title: Label
var _reference_master: BaseMaterial3D
var _reference_toggle: CheckButton
var _variation_select: OptionButton
var _macro_strength: HSlider
var _stone_strength: HSlider
var _relief_strength: HSlider
var _relief_steps: OptionButton
var _floor_angle: HSlider
var _reference: MaterialLabStage
var _candidate: MaterialLabStage
var _viewports: Array[SubViewport] = []
var _material_select: OptionButton
var _shape_select: OptionButton
var _light_select: OptionButton
var _quality_select: OptionButton
var _native_filter_select: OptionButton
var _map_select: OptionButton
var _map_tiles: OptionButton
var _map_preview: TextureRect
var _map_inspector: MAP_INSPECTOR
var _inspect_map_button: Button
var _reference_title: Label
var _scale: HSlider
var _normal: HSlider
var _specular_mips: CheckButton
var _specular_effective := false
var _wetness: HSlider
var _weather_sliders: Array[HSlider] = []
var _weather_height: HSlider
var _weather_panel: VBoxContainer
var _weather_toggle: CheckButton
var _distance: HSlider
var _ao: CheckButton
var _tint: ColorPickerButton
var _status: Label
var _details: Label
var _metrics: Label
var _readout_clock := 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	theme = THEME
	_build_interface()
	if catalog.load_catalog() != OK:
		_status.text = catalog.last_error
		return
	_ids = catalog.ids()
	for id: StringName in _ids:
		var entry := catalog.entry(id)
		_material_select.add_item("%s / %s%s" % [entry["family"].capitalize(), entry["label"],
			" (à créer)" if entry["visual_kind"] == "pending" else ""])
	var initial := _ids.find(&"brick_red")
	_material_select.select(maxi(initial, 0))
	_select_material(_material_select.selected)


func _build_interface() -> void:
	var background := ColorRect.new()
	background.color = Color("111417")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 18)
	add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	margin.add_child(layout)
	_build_header(layout)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	layout.add_child(body)
	_build_controls(body)
	var previews := VBoxContainer.new()
	previews.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(previews)
	var pair := HBoxContainer.new()
	pair.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pair.add_theme_constant_override("separation", 8)
	previews.add_child(pair)
	_reference = _add_preview(pair, "A / MAÎTRE")
	_candidate = _add_preview(pair, "B / VARIANTE")
	_metrics = _label(previews, "Diagnostics : en attente du rendu", &"MetricLabel")
	_metrics.add_theme_font_size_override("font_size", 15)
	_metrics.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status = _label(layout, "", &"MutedLabel")


func _build_header(parent: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	parent.add_child(header)
	var heading := _label(header, "MATERIAL & SHADER LAB", &"HeadingLabel")
	heading.add_theme_font_size_override("font_size", 24)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var gallery := Button.new()
	gallery.text = "Architecture / Terrain"
	gallery.pressed.connect(func():
		get_tree().change_scene_to_file("res://labs/material_lab/material_foundation_gallery.tscn"))
	header.add_child(gallery)
	if OS.has_feature("editor"):
		var relief := Button.new()
		relief.text = "Relief hybride"
		relief.pressed.connect(func():
			get_tree().change_scene_to_file("res://labs/material_lab/hybrid_relief_gallery.tscn"))
		header.add_child(relief)

	var button := Button.new()
	button.text = "Retour au menu"
	button.pressed.connect(_return_to_menu)
	header.add_child(button)


func _build_controls(parent: HBoxContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 305
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var controls := VBoxContainer.new()
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_theme_constant_override("separation", 5)
	scroll.add_child(controls)
	_material_select = _options(controls, "Catalogue", [])
	_material_select.item_selected.connect(_select_material)
	_reference_toggle = CheckButton.new()
	_reference_toggle.text = "Comparer référence CC0 (A)"
	_reference_toggle.toggled.connect(func(_value: bool): _select_material(_material_select.selected))
	controls.add_child(_reference_toggle)
	_review_controls = VBoxContainer.new()
	controls.add_child(_review_controls)
	_review_select = _options(_review_controls, "Candidat local (B)", ["Maître actuel"])
	_review_select.item_selected.connect(_select_review)
	_review_reload = Button.new()
	_review_reload.text = "Actualiser les candidats"
	_review_reload.pressed.connect(_refresh_review_choices)
	_review_controls.add_child(_review_reload)
	_review_hint = _label(_review_controls, "", &"MutedLabel")
	_review_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_review_controls.hide()
	_review_select.hide()
	_review_reload.hide()
	_details = _label(controls, "", &"MutedLabel")
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_shape_select = _options(controls, "Géométrie", MaterialLabStage.SHAPES)
	_shape_select.item_selected.connect(_select_shape)
	_light_select = _options(controls, "Éclairage", MaterialLabStage.LIGHTS)
	_light_select.item_selected.connect(_select_light)
	_quality_select = _options(controls, "Qualité de rendu (locale)", MaterialLabStage.QUALITY)
	_quality_select.select(2)
	_quality_select.item_selected.connect(_select_quality)
	_native_filter_select = _options(controls, "Filtrage natif A/B (shaders : fixe)", [
		"Anisotrope + mipmaps", "Trilinéaire", "Sans mipmaps (diagnostic)"])
	_native_filter_select.item_selected.connect(func(_index: int): _refresh_variant())
	_variation_select = _options(controls, "Anti-répétition B (UV)", ["Natif", "Macro", "Stochastique organique", "Macro + relief POM"])
	_variation_select.item_selected.connect(func(_index: int): _refresh_variant())
	_macro_strength = _slider(controls, "Variation macro B", 0.0, 0.35, 0.01, 0.14)
	_macro_strength.value_changed.connect(func(_value: float): _refresh_variant())
	_stone_strength = _slider(controls, "Variation par élément B", 0.0, 0.2, 0.01, 0.10)
	_stone_strength.value_changed.connect(func(_value: float): _refresh_variant())
	_relief_strength = _slider(controls, "Relief POM (× amplitude)", 0.0, 1.5, 0.05, 1.0)
	_relief_strength.value_changed.connect(func(_value: float): _refresh_variant())
	_relief_steps = _options(controls, "POM — étapes maximales", ["8", "16", "24", "32"])
	_relief_steps.select(2)
	_relief_steps.item_selected.connect(func(_index: int): _refresh_variant())
	_scale = _slider(controls, "Répétition B", 0.25, 4.0, 0.05, 1.0)
	_normal = _slider(controls, "Normales B", 0.0, 2.0, 0.05, 1.0)
	_wetness = _slider(controls, "Humidité B (plan UV)", 0.0, 1.0, 0.05, 0.0)
	_specular_mips = CheckButton.new()
	_specular_mips.text = "B : rugosité des mipmaps (exp.)"
	_specular_mips.tooltip_text = "Candidat local sec, normales ×1, sans vieillissement. Ne modifie pas les cartes source."
	_specular_mips.disabled = true
	_specular_mips.toggled.connect(func(_value: bool): _refresh_variant())
	controls.add_child(_specular_mips)
	_weather_toggle = CheckButton.new()
	_weather_toggle.text = "Vieillissement contextuel B"
	controls.add_child(_weather_toggle)
	_weather_panel = VBoxContainer.new()
	controls.add_child(_weather_panel)
	for label: String in ["Humidité au sol", "Salissures", "Mousse", "Ruissellement"]:
		var weather := _slider(_weather_panel, label, 0.0, 1.0, 0.05, 0.0)
		_weather_sliders.append(weather)
		weather.value_changed.connect(func(_value: float): _refresh_variant())
	_weather_height = _slider(_weather_panel, "Hauteur humide (m)", 0.1, 3.0, 0.05, 0.65)
	_weather_height.value_changed.connect(func(_value: float): _refresh_variant())
	_weather_panel.hide()
	_weather_toggle.toggled.connect(func(_value: bool): _refresh_variant())
	_distance = _slider(controls, "Distance d'observation A/B", 0.65, 3.0, 0.05, 1.0)
	_distance.value_changed.connect(_set_distance)
	_floor_angle = _slider(controls, "Angle au-dessus du sol", 15.0, 80.0, 1.0, 55.0)
	_floor_angle.editable = false
	_floor_angle.value_changed.connect(_set_floor_angle)
	_ao = CheckButton.new()
	_ao.text = "Occlusion ambiante B"
	_ao.button_pressed = true
	_ao.toggled.connect(func(_value: bool): _refresh_variant())
	controls.add_child(_ao)
	_label(controls, "Teinte B", &"MutedLabel")
	_tint = ColorPickerButton.new()
	_tint.color = Color.WHITE
	_tint.edit_alpha = false
	_tint.color_changed.connect(func(_value: Color): _refresh_variant())
	controls.add_child(_tint)
	for slider: HSlider in [_scale, _normal, _wetness]:
		slider.value_changed.connect(func(_value: float): _refresh_variant())
	_build_map_controls(controls)
	var export_button := Button.new()
	export_button.text = "Exporter la variante JSON"
	export_button.pressed.connect(_export_variant)
	controls.add_child(export_button)


func _build_map_controls(parent: VBoxContainer) -> void:
	_map_select = _options(parent, "Cartes PBR chargées", MAP_NAMES)
	_map_select.item_selected.connect(func(_index: int): _refresh_map())
	_map_tiles = _options(parent, "Mosaïque PBR", ["1 × 1", "2 × 2", "4 × 4", "8 × 8"])
	_map_tiles.item_selected.connect(func(_index: int): _refresh_map())
	_map_preview = TextureRect.new()
	_map_preview.custom_minimum_size = Vector2(0, 155)
	_map_preview.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_map_preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_map_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var preview_shader := ShaderMaterial.new()
	preview_shader.shader = MAP_SHADER
	_map_preview.material = preview_shader
	parent.add_child(_map_preview)
	_inspect_map_button = Button.new()
	_inspect_map_button.text = "Inspecter la carte à 1:1"
	_inspect_map_button.pressed.connect(_open_map_inspector)
	parent.add_child(_inspect_map_button)
	_map_inspector = MAP_INSPECTOR.new()
	_map_inspector.visible = false
	add_child(_map_inspector)


func _open_map_inspector() -> void:
	if _map_preview.texture == null:
		return
	var shader := _map_preview.material as ShaderMaterial
	_map_inspector.inspect(_map_preview.texture, int(shader.get_shader_parameter("channel")),
		"%s / %s" % [_ids[_material_select.selected], MAP_NAMES[_map_select.selected]])
	_map_inspector.popup_centered_clamped(Vector2i(800, 600), 0.9)


func _add_preview(parent: HBoxContainer, text: String) -> MaterialLabStage:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_stretch_ratio = 1.0
	parent.add_child(column)
	var heading := _label(column, text, &"AccentLabel")
	if text.begins_with("A /"):
		_reference_title = heading
	else:
		_candidate_title = heading
	var container := SubViewportContainer.new()
	container.stretch = true
	container.custom_minimum_size = Vector2(100, 100)
	container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(container)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	_viewports.append(viewport)
	var stage := MaterialLabStage.new()
	viewport.add_child(stage)
	stage.set_quality(2)
	if DisplayServer.get_name() != "headless":
		RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), true)
	return stage


func _label(parent: Control, text: String, variation: StringName) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	parent.add_child(label)
	return label


func _options(parent: Control, text: String, choices: Array) -> OptionButton:
	_label(parent, text, &"MutedLabel")
	var option := OptionButton.new()
	option.fit_to_longest_item = false
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for choice: String in choices:
		option.add_item(choice)
	parent.add_child(option)
	return option


func _slider(parent: Control, text: String, minimum: float, maximum: float, step: float,
		initial: float) -> HSlider:
	var readout := _label(parent, "%s · %.2f" % [text, initial], &"MutedLabel")
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = initial
	slider.value_changed.connect(func(value: float): readout.text = "%s · %.2f" % [text, value])
	parent.add_child(slider)
	return slider


func _select_material(index: int) -> void:
	if index < 0 or index >= _ids.size():
		return
	var id := _ids[index]
	_production_master = MaterialVisuals.load_master(catalog, id)
	_master = _production_master
	_review = null
	_specular_mips.set_pressed_no_signal(false)
	_specular_effective = false
	_specular_mips.disabled = true
	_reference_toggle.disabled = false
	_candidate_title.text = "B / VARIANTE"
	_refresh_review_choices()
	_reference_master = MaterialVisuals.load_reference(catalog, id) if _reference_toggle.button_pressed else null
	_reference_title.text = "A / RÉFÉRENCE CC0" if _reference_master != null else "A / MAÎTRE ORIGINAL"
	var entry := catalog.entry(id)
	var physics := catalog.gameplay(id)
	_details.text = "%s • %.2f m / répétition\nSurface : %s • friction %.2f" % [
		id, entry["tile_meters"], catalog.surface(id), physics["friction"]]
	if _master == null:
		_status.text = "Maître original à créer : %s (aucun fallback tiers)" % id
		_reference.set_material(_reference_master)
		_candidate.set_material(null)
		_set_previews_available(_reference_master != null, false)
		_refresh_map()
		return
	_status.text = "Original Ostravon • candidat non qualifié" if entry["visual_kind"] == "original" else "Matériau natif • paramètres provisoires"
	_set_previews_available(true, true)
	_refresh_variant()
	_refresh_map()


func _refresh_review_choices() -> void:
	var supported := OS.has_feature("editor") and _material_select.selected >= 0 \
		and _material_select.selected < _ids.size() and GeneratedPlasterPreview.supports_review(_ids[_material_select.selected])
	var old_revision := _review.revision if _review != null else ""
	_review_select.clear()
	_review_select.add_item("Maître actuel")
	_review_controls.visible = supported
	_review_select.visible = supported
	_review_reload.visible = supported
	if supported:
		for name: String in GeneratedPlasterPreview.available(_active_review_root()):
			_review_select.add_item(name)
	_review_hint.text = "Aucun candidat local. Préparer et placer un dossier vérifié, puis actualiser." \
		if _review_select.item_count == 1 else "%d candidat(s) local(aux) • aperçu uniquement" % (_review_select.item_count - 1)
	var index := 0
	for i in range(1, _review_select.item_count):
		if _review_select.get_item_text(i) == old_revision:
			index = i
	_review_select.select(index)
	# Refresh selected bytes on demand, not on every slider change.
	if not old_revision.is_empty():
		_select_review(index)
		if index == 0:
			_status.text = "Candidat retiré : retour au maître actuel."


func _active_review_root() -> String:
	var id := _ids[_material_select.selected]
	return _review_root if id == &"plaster_aged" else _structured_review_root.path_join(str(id))


func _select_review(index: int) -> void:
	_review_select.select(clampi(index, 0, _review_select.item_count - 1))
	_review = null
	_specular_mips.set_pressed_no_signal(false)
	_specular_effective = false
	_specular_mips.disabled = true
	_master = _production_master
	_reference_toggle.disabled = false
	_candidate_title.text = "B / VARIANTE"
	if index > 0 and index < _review_select.item_count and _review_select.visible:
		var review := GeneratedPlasterPreview.new()
		if review.load_candidate(_review_select.get_item_text(index), _active_review_root(), _ids[_material_select.selected]) != OK:
			_review_select.select(0)
			_status.text = "Candidat refusé : " + review.last_error
		else:
			_review = review
			_master = review.material
			_reference_toggle.set_pressed_no_signal(false)
			_reference_toggle.disabled = true
			_reference_master = _production_master
			_reference_title.text = "A / MAÎTRE ACTUEL" if _production_master != null else "A / AUCUN MAÎTRE"
			_candidate_title.text = ("B / RELIEF %dK" if review.is_relief_study else "B / CANDIDAT %dK") % (review.runtime_size / 1024)
			_status.text = "Candidat local • microrelief estimé • non qualifié" if review.has_microdetail else "Candidat local • empreintes vérifiées • non qualifié"
			if review.is_relief_study:
				_status.text = "RGB original + relief procédural • non qualifié" if not review.source_sha.is_empty() else "Étude de relief procédural • non qualifiée"
				if not review.source_sha.is_empty():
					_candidate_title.text = ("B / RGB + MICRORELIEF %dK" if review.has_microdetail else "B / RGB + RELIEF %dK") % (review.runtime_size / 1024)
					if review.has_microdetail:
						_status.text = "RGB + microrelief estimé • profondeur POM inchangée • non qualifié"
	else:
		_status.text = "Maître actuel • candidat non qualifié"
	if _review == null:
		_reference_master = MaterialVisuals.load_reference(catalog, _ids[_material_select.selected]) \
			if _reference_toggle.button_pressed else null
		_reference_title.text = "A / RÉFÉRENCE CC0" if _reference_master != null else "A / MAÎTRE ORIGINAL"
	if _master == null:
		_reference.set_material(_reference_master)
		_candidate.set_material(null)
		_set_previews_available(_reference_master != null, false)
		_status.text = "Aucun maître original ; sélectionner un candidat local."
	else:
		_set_previews_available(_production_master != null or _reference_master != null, true)
		_refresh_variant()
	_refresh_map()


func _set_previews_available(left: bool, right: bool) -> void:
	_reference.set_sample_visible(left)
	_candidate.set_sample_visible(right)
	if not right:
		_scale.editable = false
		_normal.editable = false
		_wetness.editable = false
		_ao.disabled = true
		_variation_select.disabled = true
		_macro_strength.editable = false
		_stone_strength.editable = false
		_relief_strength.editable = false
		_relief_steps.disabled = true
		_weather_toggle.disabled = true
		_weather_panel.hide()


func _select_shape(index: int) -> void:
	_reference.set_shape(index)
	_candidate.set_shape(index)
	_floor_angle.editable = index in [5, 6]
	_refresh_variant()


func _select_light(index: int) -> void:
	_reference.set_light(index)
	_candidate.set_light(index)


func _select_quality(index: int) -> void:
	_reference.set_quality(index)
	_candidate.set_quality(index)


func _set_distance(value: float) -> void:
	_reference.set_distance(value)
	_candidate.set_distance(value)


func _set_floor_angle(value: float) -> void:
	_reference.set_floor_angle(value)
	_candidate.set_floor_angle(value)


func _refresh_variant() -> void:
	if _master == null:
		return
	var flat := _shape_select.selected in [1, 4, 5, 6]
	var textured := _master is ORMMaterial3D
	_scale.editable = textured
	_normal.editable = textured
	_ao.disabled = not textured
	var supports_wet := flat and textured and not (_review != null and _review.material_id == &"steel_plate")
	var entry := catalog.entry(_ids[_material_select.selected])
	var organic: bool = entry.get("pattern") == "organic"
	var structured: bool = entry.get("pattern") == "structured"
	var depth_available := ResourceLoader.exists("res://assets/materials/library/%s/depth.png" % _ids[_material_select.selected])
	var supports_relief := supports_wet and structured and depth_available
	_variation_select.disabled = not supports_wet
	_variation_select.set_item_disabled(2, not organic)
	_variation_select.set_item_disabled(3, not supports_relief)
	if (not organic and _variation_select.selected == 2) or (not supports_relief and _variation_select.selected == 3):
		_variation_select.select(1)
	_relief_strength.editable = supports_relief and _variation_select.selected == 3
	_relief_steps.disabled = not _relief_strength.editable
	_macro_strength.editable = supports_wet and _variation_select.selected > 0
	_stone_strength.editable = supports_wet and _variation_select.selected in [1, 3] \
		and (entry.get("recipe") == "cobble_v2" or (_review != null and _review.is_relief_study and _review.material_id == &"brick_red"))
	_wetness.editable = supports_wet
	var context_supported := supports_wet and _variation_select.selected > 0 \
		and _ids[_material_select.selected] in [&"brick_red", &"cobble_stone", &"plaster_aged"]
	_weather_toggle.disabled = not context_supported
	_weather_panel.visible = context_supported and _weather_toggle.button_pressed
	# Runoff needs an authored elevated source, not a horizontal floor.
	_weather_sliders[3].editable = _shape_select.selected in [1, 4]
	var scale := 20.0 if _shape_select.selected in [4, 6] else (QUAD_METERS if flat else 1.0)
	var reference_base := _reference_master if _reference_master != null else (_production_master if _review != null else _master)
	var reference: BaseMaterial3D
	if reference_base != null:
		reference = MaterialVisuals.variant(reference_base, scale, reference_base.normal_scale)
	var candidate := MaterialVisuals.variant(_master, scale * _scale.value, _normal.value, _tint.color)
	if flat:
		if reference != null:
			reference.uv1_triplanar = false
		candidate.uv1_triplanar = false
	# Only lab-local duplicates; custom shader samplers retain their authored policy.
	var filter := _native_filter()
	if reference != null:
		reference.texture_filter = filter
	candidate.texture_filter = filter
	candidate.ao_enabled = _master.ao_enabled and _ao.button_pressed
	candidate.normal_enabled = _master.normal_enabled and _normal.value > 0.0
	_specular_effective = false
	var filter_supported := _review != null and is_equal_approx(_normal.value,1.0) \
		and is_zero_approx(_wetness.value) and not _weather_toggle.button_pressed \
		and ((supports_wet and _variation_select.selected > 0) or _native_filter_select.selected != 2)
	_specular_mips.disabled = not filter_supported
	var filtered: ImageTexture
	if filter_supported and _specular_mips.button_pressed:
		filtered = _review.specular_filtered_orm()
		_specular_effective = filtered != null
	_reference.set_material(reference)
	if supports_wet and _variation_select.selected > 0:
		var variation: ShaderMaterial
		var stones := _stone_strength.value if _stone_strength.editable else 0.0
		if _variation_select.selected == 3 and _review != null:
			variation = _review.parallax(candidate as ORMMaterial3D, _scale.value, _relief_strength.value,
				[8, 16, 24, 32][_relief_steps.selected], _wetness.value, _macro_strength.value, stones)
		elif _variation_select.selected == 3:
			variation = MaterialVisuals.parallax(catalog, _ids[_material_select.selected],
				candidate as ORMMaterial3D, _scale.value, _relief_strength.value,
				[8, 16, 24, 32][_relief_steps.selected], _wetness.value, _macro_strength.value, stones)
		elif _review != null:
			variation = _review.variation(candidate as ORMMaterial3D, _variation_select.selected, _wetness.value, _macro_strength.value, stones)
		else:
			variation = MaterialVisuals.variation(catalog, _ids[_material_select.selected],
				candidate as ORMMaterial3D, _variation_select.selected, _wetness.value, _macro_strength.value, stones)
		if variation != null:
			if context_supported and _weather_toggle.button_pressed:
				var source := _weather_source()
				var amounts := _weather_amounts()
				MaterialWeathering.apply(variation, _ids[_material_select.selected], amounts,
					_weather_ground(), source, _weather_height.value)
			if filtered != null:
				variation.set_shader_parameter("orm_map",filtered)
			_candidate.set_material(variation)
			return
		_status.text = "Mode anti-répétition refusé : vérifier les UV et le matériau."
	if supports_wet and _wetness.value > 0.0:
		var wet := MaterialVisuals.wet_variant(candidate as ORMMaterial3D, _wetness.value)
		wet.set_shader_parameter("tint", _tint.color)
		wet.set_shader_parameter("ao_enabled", _ao.button_pressed)
		_candidate.set_material(wet)
	else:
		if filtered != null and candidate is ORMMaterial3D:
			(candidate as ORMMaterial3D).orm_texture = filtered
		_candidate.set_material(candidate)


func _native_filter() -> BaseMaterial3D.TextureFilter:
	match _native_filter_select.selected:
		1:
			return BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		2:
			return BaseMaterial3D.TEXTURE_FILTER_LINEAR
		_:
			return BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


func _weather_source() -> Vector3:
	return Vector3(0.35, 1.85, 0.0) if _shape_select.selected == 1 else Vector3(0.35, 19.0, 0.0)


func _weather_ground() -> float:
	return 0.05 if _shape_select.selected == 1 else 0.0


func _weather_amounts() -> Vector4:
	if _weather_toggle.disabled or not _weather_toggle.button_pressed:
		return Vector4.ZERO
	return Vector4(_weather_sliders[0].value, _weather_sliders[1].value,
		_weather_sliders[2].value, _weather_sliders[3].value if _weather_sliders[3].editable else 0.0)


func _refresh_map() -> void:
	_map_inspector.close_inspection()
	_inspect_map_button.disabled = true
	_map_preview.texture = null
	_map_select.disabled = not _master is ORMMaterial3D
	if not _master is ORMMaterial3D:
		return
	var master := _master as ORMMaterial3D
	var index := _map_select.selected
	var preview_shader := _map_preview.material as ShaderMaterial
	preview_shader.set_shader_parameter("channel", 4 if index == 1 else (0 if index == 6 else maxi(0, index - 2)))
	preview_shader.set_shader_parameter("tile_count", float([1, 2, 4, 8][_map_tiles.selected]))
	if index == 0:
		_map_preview.texture = master.albedo_texture
	elif index == 1:
		_map_preview.texture = master.normal_texture
	elif index == 6:
		if _review != null:
			_map_preview.texture = _review.depth
			_inspect_map_button.disabled = _map_preview.texture == null
			return
		var path := "res://assets/materials/library/%s/depth.png" % _ids[_material_select.selected]
		if ResourceLoader.exists(path):
			_map_preview.texture = load(path) as Texture2D
	else:
		_map_preview.texture = master.orm_texture
	_inspect_map_button.disabled = _map_preview.texture == null


func _process(delta: float) -> void:
	_readout_clock += delta
	if _readout_clock < 0.5 or _metrics == null:
		return
	_readout_clock = 0.0
	if DisplayServer.get_name() == "headless":
		_metrics.text = "Diagnostics GPU indisponibles en headless."
		return
	var left := _viewports[0].get_viewport_rid()
	var right := _viewports[1].get_viewport_rid()
	var video_mb := float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0
	_metrics.text = "%d FPS • GPU A %.2f / B %.2f ms • CPU A %.2f / B %.2f ms\nMémoire vidéo du moteur %.1f Mio • draws A %d / B %d" % [
		Engine.get_frames_per_second(), RenderingServer.viewport_get_measured_render_time_gpu(left),
		RenderingServer.viewport_get_measured_render_time_gpu(right),
		RenderingServer.viewport_get_measured_render_time_cpu(left),
		RenderingServer.viewport_get_measured_render_time_cpu(right), video_mb,
		_draw_calls(left), _draw_calls(right)]


func _draw_calls(viewport: RID) -> int:
	return RenderingServer.viewport_get_render_info(viewport,
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)


func _export_variant() -> void:
	if _master == null:
		return
	var path := "%s/%s-variant.json" % [EXPORT_DIR, _ids[_material_select.selected]]
	if _review != null:
		path = "%s/%s-%s-variant.json" % [EXPORT_DIR, _ids[_material_select.selected], _review.revision]
	var result := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EXPORT_DIR))
	if result != OK:
		_status.text = "Export impossible : %s" % error_string(result)
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_status.text = "Export impossible : %s" % error_string(FileAccess.get_open_error())
		return
	var payload := {"schema_version": 1, "material_id": str(_ids[_material_select.selected]),
		"tile_factor": _scale.value, "normal_strength": _normal.value,
		"ao_enabled": _ao.button_pressed, "tint_srgb": _tint.color.to_html(false),
		"wetness": _wetness.value if _wetness.editable else 0.0,
		"variation_mode": _variation_select.selected if not _variation_select.disabled else 0,
		"macro_strength": _macro_strength.value if _macro_strength.editable else 0.0,
		"stone_variation_strength": _stone_strength.value if _stone_strength.editable else 0.0,
		"floor_angle_deg": _floor_angle.value if _floor_angle.editable else 0.0,
		"relief_strength": _relief_strength.value if _relief_strength.editable else 0.0,
		"relief_steps": [8, 16, 24, 32][_relief_steps.selected] if not _relief_steps.disabled else 0,
		"shape": _shape_select.selected, "light": _light_select.selected, "quality": _quality_select.selected, "native_texture_filter": _native_filter()}
	var weather := _weather_amounts()
	payload["weathering"] = {"damp": weather.x, "dirt": weather.y, "moss": weather.z,
		"runoff": weather.w, "damp_height_m": _weather_height.value,
		"ground_y": _weather_ground(), "runoff_source": [_weather_source().x, _weather_source().y, _weather_source().z],
		"runoff_width_m": 0.24, "runoff_length_m": 1.4}
	if _review != null:
		payload["review_only"] = true
		payload["specular_mip_filter_effective"] = _specular_effective
		payload["candidate_revision"] = _review.revision
		payload["microdetail"] = _review.has_microdetail
		payload["candidate_runtime_size"] = [_review.runtime_size, _review.runtime_size]
		if _review.is_relief_study:
			payload["candidate_manifest_sha256"] = _review.candidate_manifest_sha
			payload["relief_study"] = true
			if not _review.source_sha.is_empty():
				payload["source_sha256"] = _review.source_sha
		else:
			payload["source_sha256"] = _review.source_sha
	file.store_string(JSON.stringify(payload, "\t") + "\n")
	file.close()
	_status.text = "Variante exportée : %s" % path


func _return_to_menu() -> void:
	var error := get_tree().change_scene_to_file(MENU)
	if error != OK:
		_status.text = "Retour impossible : %s" % error_string(error)
