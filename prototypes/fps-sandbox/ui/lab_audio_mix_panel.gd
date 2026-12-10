class_name LabAudioMixPanel
extends ScrollContainer

const LABELS := {&"Footsteps": "Pas", &"Gunshots": "Tirs", &"BodyHits": "Impacts personnages",
	&"TargetHits": "Impacts cibles", &"WorldImpacts": "Impacts décor", &"Reloads": "Rechargement",
	&"Handling": "Manipulations", &"Melee": "Mêlée"}
const PREVIEWS := {&"Footsteps": &"concrete", &"Gunshots": &"pistol_shot", &"BodyHits": &"body_impact",
	&"TargetHits": &"target_impact", &"WorldImpacts": &"stone_impact", &"Reloads": &"pistol_reload",
	&"Handling": &"handling", &"Melee": &"body_impact"}
var _sliders: Dictionary[StringName, VSlider] = {}
var _labels: Dictionary[StringName, Label] = {}
var _preview: AudioStreamPlayer
var _bank_select: OptionButton
var _sample: SpinBox
var _sample_label: Label
var _status: Label
var _bank_ids: Array[StringName] = []
var _content: VBoxContainer
var _fader_bank: HFlowContainer
var _acoustic_stats: Label

func _ready() -> void:
	theme = load("res://ui/design_system/ostravon_theme.tres") as Theme
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	LabAudioMix.load_mix()
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 6)
	add_child(_content)
	_preview = AudioStreamPlayer.new()
	add_child(_preview)
	var help := Label.new()
	help.theme_type_variation = &"MutedLabel"
	help.text = "Mixage de développement (dB) · Master / Effets dans les préférences générales · limiteur de sécurité à -1 dB. Tirs : référence +6 dB, marge jusqu’à +12 dB (7 dB de réserve commune)."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(help)
	_section("NIVEAUX DES BUS  /  dB")
	_fader_bank = HFlowContainer.new()
	_fader_bank.add_theme_constant_override("h_separation", 6)
	_fader_bank.add_theme_constant_override("v_separation", 6)
	_content.add_child(_fader_bank)
	for bus: StringName in LabAudioMix.DEFAULTS:
		_add_bus(bus)
	_section("COMPARAISON A/B")
	var switches := HFlowContainer.new()
	_content.add_child(switches)

	var occlusion := CheckButton.new()
	occlusion.name = "Occlusion"
	occlusion.text = "Occlusion acoustique (A/B)"
	occlusion.button_pressed = true
	occlusion.tooltip_text = "Compare les sons 3D de combat avec et sans obstacles. Réglage de session, indépendant du mix JSON."
	occlusion.toggled.connect(_set_occlusion)
	switches.add_child(occlusion)
	var reflections := CheckButton.new()
	reflections.name = "EarlyReflections"
	reflections.text = "Réflexions précoces (A/B)"
	reflections.button_pressed = LabEarlyReflections.enabled(self)
	reflections.tooltip_text = "Compare les premiers rebonds géométriques des tirs ; indépendant de l'occlusion et du mix."
	reflections.toggled.connect(func(value: bool): LabEarlyReflections.set_enabled(self, value))
	switches.add_child(reflections)
	var detours := CheckButton.new()
	detours.name = "IndirectPaths"
	detours.text = "Contournements acoustiques (A/B)"
	detours.button_pressed = LabEarlyReflections.detours_enabled(self)
	detours.tooltip_text = "Compare les chemins indirects par angles et ouvertures ; approximation de diffraction, indépendante des réflexions."
	detours.toggled.connect(func(value: bool): LabEarlyReflections.set_detours_enabled(self, value))
	switches.add_child(detours)
	var materials := CheckButton.new()
	materials.name = "AcousticMaterials"
	materials.text = "Matériaux et diffusion (A/B)"
	materials.button_pressed = LabEarlyReflections.materials_enabled(self)
	materials.tooltip_text = "Compare les réflexions simples aux réflexions avec absorption spectrale et redistribution directionnelle."
	materials.toggled.connect(func(value: bool): LabEarlyReflections.set_materials_enabled(self, value))
	switches.add_child(materials)
	var late := CheckButton.new()
	late.name = "AcousticLateField"
	late.text = "Réverbération et rebonds multiples (A/B)"
	late.button_pressed = LabEarlyReflections.late_enabled(self)
	late.tooltip_text = "Champ tardif expérimental des tirs, déterminé par les surfaces, ouvertures et rebonds. Les queues existantes décroissent naturellement."
	late.toggled.connect(func(value: bool): LabEarlyReflections.set_late_enabled(self, value))
	switches.add_child(late)
	var cache := CheckButton.new()
	cache.name = "AcousticCache"
	cache.text = "Cache acoustique (A/B)"
	cache.button_pressed = LabEarlyReflections.cache_enabled(self)
	cache.tooltip_text = "Réutilise les rayons strictement identiques dans un tick et les copies PCM de même retard. Aucun trajet conservé entre deux ticks."
	cache.toggled.connect(func(value: bool): LabEarlyReflections.set_cache_enabled(self, value))
	switches.add_child(cache)
	_button(_content, "Actualiser le diagnostic acoustique", _refresh_acoustic_stats)
	_acoustic_stats = Label.new()
	_acoustic_stats.name = "AcousticDiagnostics"
	_acoustic_stats.theme_type_variation = &"MetricLabel"
	_acoustic_stats.add_theme_font_size_override("font_size", 14)
	_acoustic_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(_acoustic_stats)
	_refresh_acoustic_stats()
	var actions := HFlowContainer.new()
	_content.add_child(actions)
	_button(actions, "Défauts", func(): LabAudioMix.apply(LabAudioMix.DEFAULTS); refresh())
	_button(actions, "Enregistrer localement", func(): _status.text = "Mix enregistré" if LabAudioMix.save_mix() == OK else "Échec de l'enregistrement")
	_button(actions, "Charger", func(): _status.text = "Mix chargé" if LabAudioMix.load_mix() == OK else "Pas de mix enregistré"; refresh())
	_button(actions, "Copier le mix JSON", func(): DisplayServer.clipboard_set(JSON.stringify(LabAudioMix.snapshot(), "  ")); _status.text = "Mix copié")
	_button(actions, "Coller le mix JSON", func():
		_status.text = "Mix appliqué" if LabAudioMix.import_json(DisplayServer.clipboard_get()) else "JSON de mix invalide"
		refresh())
	_status = Label.new()
	_content.add_child(_status)
	_section("AUDITION DES ÉCHANTILLONS")
	var row := HFlowContainer.new()
	_content.add_child(row)
	_bank_select = OptionButton.new()
	for bank: StringName in RecordedAudio.BANKS:
		_bank_ids.append(bank)
		_bank_select.add_item(String(bank))
	row.add_child(_bank_select)
	_sample = SpinBox.new()
	_sample.min_value = 1
	_sample.step = 1
	row.add_child(_sample)
	_button(row, "Écouter", _play_sample)
	_button(row, "Stop", _preview.stop)
	_sample_label = Label.new()
	_sample_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(_sample_label)
	_bank_select.item_selected.connect(func(_index: int): _sample.value = 1; _refresh_sample())
	_sample.value_changed.connect(func(_value: float): _refresh_sample())
	_refresh_sample()
	refresh()


func _refresh_acoustic_stats() -> void:
	var lines := PackedStringArray()
	var renderer := LabEarlyReflections.existing(self)
	if renderer != null:
		var stats := renderer.diagnostics()
		lines.append("Indirect : %d rayons / %d demandes · %d réutilisés" %
			[stats.raycasts, stats.ray_requests, stats.ray_hits])
		lines.append("Tick actif P95 %.2f ms · max %.2f ms · pic %d voix" %
			[stats.tick_p95_usec / 1000.0, stats.tick_max_usec / 1000.0, stats.max_active_voices])
		lines.append("PCM : %d variantes · %.1f Kio · %d réutilisations · %d événements écartés" %
			[stats.pcm_entries, stats.pcm_bytes_retained / 1024.0, stats.pcm_hits, stats.dropped_events])
	else:
		lines.append("Indirect : aucun tir traité.")
	var direct := LabAcousticDirectBudget.existing(get_viewport())
	if direct != null:
		lines.append("Direct : %d rayons · pic %d/tick · %d échantillons reportés" %
			[direct.rays_total, direct.max_rays_per_tick, direct.deferred_samples])
	_acoustic_stats.text = "\n".join(lines)


func _add_bus(bus: StringName) -> void:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"AnalyticPanel"
	panel.custom_minimum_size.x = 92
	_fader_bank.add_child(panel)
	var strip := VBoxContainer.new()
	panel.add_child(strip)
	var style := panel.get_theme_stylebox("panel").duplicate() as StyleBox
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.text = LABELS[bus]
	label.custom_minimum_size = Vector2(70, 42)
	label.add_theme_font_size_override("font_size", 12)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	strip.add_child(label)
	var value := Label.new()
	value.theme_type_variation = &"MetricLabel"
	value.add_theme_font_size_override("font_size", 14)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	strip.add_child(value)
	var slider := VSlider.new()
	slider.custom_minimum_size = Vector2(24, 104)
	slider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slider.min_value = LabAudioMix.MIN_DB
	slider.max_value = LabAudioMix.max_gain_db(bus)
	slider.step = 1.0
	slider.tooltip_text = LABELS[bus]
	strip.add_child(slider)
	_sliders[bus] = slider
	_labels[bus] = value
	slider.value_changed.connect(func(db: float): LabAudioMix.set_gain(bus, db); value.text = "%+.0f dB" % db)
	_button(strip, "Test", func(): _audition(PREVIEWS[bus], 0, bus))


func _section(caption: String) -> void:
	var label := Label.new()
	label.theme_type_variation = &"AccentLabel"
	label.text = caption
	_content.add_child(label)


func _button(parent: Container, title: String, action: Callable) -> void:
	var button := Button.new()
	button.theme_type_variation = &"CompactButton"
	button.text = title
	button.pressed.connect(action)
	parent.add_child(button)

func refresh() -> void:
	for bus: StringName in _sliders:
		var db := LabAudioMix.gain(bus)
		_sliders[bus].set_value_no_signal(db)
		_labels[bus].text = "%+.0f dB" % db

func _refresh_sample() -> void:
	var bank := _bank_ids[_bank_select.selected]
	var clips: Array = RecordedAudio.BANKS[bank]
	_sample.max_value = clips.size()
	var clip: AudioStream = clips[clampi(int(_sample.value) - 1, 0, clips.size() - 1)]
	_sample_label.text = clip.resource_path.trim_prefix("res://assets/audio/")

func _play_sample() -> void:
	var bank := _bank_ids[_bank_select.selected]
	var bus: StringName = &"Footsteps"
	for candidate: StringName in PREVIEWS:
		if PREVIEWS[candidate] == bank:
			bus = candidate
			break
	if bank in [&"smg_shot", &"pistol_shot"]: bus = &"Gunshots"
	elif bank in [&"smg_reload", &"pistol_reload"]: bus = &"Reloads"
	elif bank in [&"metal_impact", &"wood_impact", &"stone_impact"]: bus = &"WorldImpacts"
	_audition(bank, int(_sample.value) - 1, bus)

func _audition(bank: StringName, index: int, bus: StringName) -> void:
	_preview.stop()
	_preview.bus = bus
	_preview.stream = RecordedAudio.BANKS[bank][index]
	# Preview at conservative representative gain, not normalized to full scale.
	_preview.volume_db = LabAudioMix.event_gain_db(bus, bank, 0.6 if bus == &"Footsteps" else 1.0)
	if DisplayServer.get_name() != "headless":
		_preview.play()

func stop_preview() -> void:
	if _preview != null:
		_preview.stop()


func _set_occlusion(enabled: bool) -> void:
	for node in get_tree().get_nodes_in_group(GunplayFeedback.ACOUSTIC_GROUP):
		if node is GunplayFeedback and node.get_viewport() == get_viewport():
			node.set_occlusion_enabled(enabled)
