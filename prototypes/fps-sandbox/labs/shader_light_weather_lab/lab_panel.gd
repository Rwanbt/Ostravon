extends CanvasLayer
const MemoryMetrics=preload("res://labs/shader_light_weather_lab/memory_metrics.gd")
const Budget=preload("res://labs/shader_light_weather_lab/render_budget.gd")
const Profile=preload("res://labs/shader_light_weather_lab/lab_profile.gd")
const Store=preload("res://labs/shader_light_weather_lab/profile_store.gd")
const THEME=preload("res://ui/design_system/ostravon_theme.tres")
var _scene:Node3D
var _controller:RefCounted
var _store:=Store.new()
var _root:Control
var _panel:PanelContainer
var _play_hint:Label
var _tabs:TabContainer
var _status:Label
var _metrics:Label
var _profile_list:OptionButton
var _name:LineEdit
var _compare:Button
var _widgets:Dictionary={}
var _pending:Dictionary={}
var _reference:Dictionary={}
var _comparison:Dictionary={}
var _showing_reference:=false
var _refreshing:=false
var _unavailable:=false
var _apply_timer:Timer
var _readout_clock:=0.0
var _capture_busy:=false
var _adaptive_toggle:CheckButton
var _adaptive_target:OptionButton
var _adaptive_status:Label

func setup(scene:Node3D,controller:RefCounted)->void:
	_scene=scene
	_controller=controller

func _ready()->void:
	layer=18
	_root=Control.new()
	_root.theme=THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_panel()
	_apply_timer=Timer.new()
	_apply_timer.one_shot=true
	_apply_timer.wait_time=0.15
	_apply_timer.timeout.connect(_flush)
	add_child(_apply_timer)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),true)
	_refresh_profiles()

func _build_panel()->void:
	_panel=PanelContainer.new()
	_panel.name="ReviewPanel"
	_panel.theme_type_variation=&"MenuPanel"
	_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left=-420
	_panel.offset_right=-12
	_panel.offset_top=12
	_panel.offset_bottom=-12
	var style:=StyleBoxFlat.new()
	style.bg_color=Color(0.067,0.078,0.086,0.96)
	style.border_color=Color("41484b")
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel",style)
	_root.add_child(_panel)
	var column:=VBoxContainer.new()
	column.add_theme_constant_override("separation",7)
	_panel.add_child(column)
	_label(column,"OSTRAVON   /   LABORATOIRE GRAPHIQUE",&"AccentLabel")
	var title:=_label(column,"Shader, Light & Météo",&"HeadingLabel")
	title.add_theme_font_size_override("font_size",24)
	var navigation:=HBoxContainer.new()
	column.add_child(navigation)
	_button(navigation,"Jouer · F2",func(): _flush(); _scene.set_editing(false),true)
	_button(navigation,"Menu principal",func(): _scene.return_to_menu())
	var views:=HBoxContainer.new()
	column.add_child(views)
	for index in 3:
		_button(views,["Paysage","Entrée","Sas"][index],_scene.jump_to_view.bind(index))
	_tabs=TabContainer.new()
	_tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL
	column.add_child(_tabs)
	for section in Profile.SECTIONS:
		var content:=_tab(section)
		if section=="Rendu":
			_label(content,"Budgets de revue · moteur actif",&"MutedLabel")
			_adaptive_toggle=CheckButton.new()
			_adaptive_toggle.text="Qualité GPU adaptative"
			content.add_child(_adaptive_toggle)
			_adaptive_target=OptionButton.new()
			for fps in _controller.Adaptive.TARGETS: _adaptive_target.add_item("Cible GPU : %d FPS"%fps,fps)
			_adaptive_target.select(1)
			content.add_child(_adaptive_target)
			_adaptive_status=_label(content,"En jeu uniquement · plafond manuel préservé",&"MutedLabel")
			_adaptive_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			_adaptive_toggle.toggled.connect(_toggle_adaptive)
			_adaptive_target.item_selected.connect(_change_adaptive_target)
			for tier in Budget.NAMES.size(): _button(content,Budget.NAMES[tier],_apply_budget.bind(tier))
		for key in Profile.SECTIONS[section]: _add_control(content,key)
	_build_profiles(_tab("Profils"))
	_metrics=_label(column,"Diagnostics en attente",&"MetricLabel")
	_metrics.add_theme_font_size_override("font_size",14)
	_metrics.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_status=_label(column,"Réglages locaux · F2 pour se déplacer",&"MutedLabel")
	_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.y=34
	_play_hint=_label(_root,"SHADER, LIGHT & MÉTÉO   ·   F2 / Échap : réglages",&"MetricLabel")
	_play_hint.add_theme_font_size_override("font_size",16)
	_play_hint.position=Vector2(18,18)
	_play_hint.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_play_hint.add_theme_color_override("font_shadow_color",Color.BLACK)
	_play_hint.add_theme_constant_override("shadow_offset_x",1)
	_play_hint.add_theme_constant_override("shadow_offset_y",2)
	_play_hint.hide()

func _tab(name:String)->VBoxContainer:
	var scroll:=ScrollContainer.new()
	scroll.name=name
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(scroll)
	var content:=VBoxContainer.new()
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",7)
	scroll.add_child(content)
	return content

func _label(parent:Node,caption:String,variation:StringName=&"")->Label:
	var label:=Label.new()
	label.text=caption
	if variation!=&"": label.theme_type_variation=variation
	parent.add_child(label)
	return label

func _button(parent:Node,caption:String,action:Callable,primary:bool=false)->Button:
	var button:=Button.new()
	button.text=caption
	button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button.theme_type_variation=&"PrimaryButton" if primary else &"CompactButton"
	button.custom_minimum_size.y=34
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _add_control(parent:VBoxContainer,key:String)->void:
	if Profile.OPTIONS.has(key):
		var spec:Array=Profile.OPTIONS[key]
		_label(parent,spec[0],&"MutedLabel")
		var choice:=OptionButton.new()
		choice.name=key
		choice.fit_to_longest_item=false
		choice.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		for index in spec[1].size(): choice.add_item(spec[1][index],spec[2][index])
		choice.item_selected.connect(func(index:int): _changed(key,choice.get_item_id(index)))
		parent.add_child(choice)
		_widgets[key]=choice
	elif Profile.FLAGS.has(key):
		var check:=CheckButton.new()
		check.name=key
		check.text=Profile.FLAGS[key][0]
		check.toggled.connect(func(value:bool): _changed(key,value))
		parent.add_child(check)
		_widgets[key]=check
	elif Profile.COLORS.has(key):
		_label(parent,Profile.COLORS[key],&"MutedLabel")
		var picker:=ColorPickerButton.new()
		picker.name=key
		picker.edit_alpha=false
		picker.custom_minimum_size.y=30
		picker.color_changed.connect(func(value:Color): _changed(key,[value.r,value.g,value.b]))
		parent.add_child(picker)
		_widgets[key]=picker
	else:
		_add_number(parent,key)

func _add_number(parent:VBoxContainer,key:String)->void:
	var weather:bool=Profile.WEATHER_NUMBERS.has(key)
	var spec:Array=Profile.WEATHER_NUMBERS[key] if weather else Profile.NUMBERS[key]
	var bounds:Vector2=Profile.Presets.MANUAL_RANGES[key] if weather else Vector2(spec[1],spec[2])
	_label(parent,spec[0],&"MutedLabel")
	var row:=HBoxContainer.new()
	parent.add_child(row)
	var slider:=HSlider.new()
	slider.name=key
	slider.min_value=bounds.x
	slider.max_value=bounds.y
	slider.step=spec[1] if weather else spec[3]
	slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	var spin:=SpinBox.new()
	spin.custom_minimum_size.x=106
	row.add_child(spin)
	slider.share(spin)
	slider.value_changed.connect(func(value:float): _changed(key,value))
	_widgets[key]=slider

func _build_profiles(parent:VBoxContainer)->void:
	_label(parent,"PROFILS LOCAUX",&"AccentLabel")
	var description:=_label(parent,"Les profils JSON conservent les réglages et la phase du ciel. Aucun changement de profil joueur ou de matériau maître.",&"MutedLabel")
	description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_profile_list=OptionButton.new()
	_profile_list.fit_to_longest_item=false
	parent.add_child(_profile_list)
	var row:=HBoxContainer.new()
	parent.add_child(row)
	_button(row,"Charger",_load_selected)
	_button(row,"Supprimer",_delete_selected)
	_name=LineEdit.new()
	_name.placeholder_text="Nom du nouveau profil"
	_name.max_length=48
	parent.add_child(_name)
	_button(parent,"Enregistrer le profil",_save_named,true)
	_button(parent,"Ouvrir le dossier des profils",_open_folder)
	parent.add_child(HSeparator.new())
	_label(parent,"COMPARAISON A/B",&"AccentLabel")
	_button(parent,"Mémoriser l'état actuel (A)",_remember_reference)
	_compare=_button(parent,"Voir A",_toggle_reference)
	_compare.disabled=true
	_button(parent,"Réinitialiser tous les réglages",_reset)
	parent.add_child(HSeparator.new())
	_label(parent,"CAPTURES",&"AccentLabel")
	_button(parent,"Capture PNG sans interface",_capture)

func _changed(key:String,value:Variant)->void:
	if _refreshing or _unavailable or _pending.is_empty(): return
	if key=="preset":
		_pending=_controller.change_preset(_pending,int(value))
		_refresh_widgets(_pending)
	else: _pending[key]=value
	if _showing_reference:
		_showing_reference=false
		_compare.text="Voir A"
	_apply_timer.start()

func _flush()->bool:
	if _pending.is_empty() or _unavailable: return false
	_apply_timer.stop()
	if _pending==_controller.settings: return true
	if not _controller.apply(_pending):
		_status.text=_controller.last_error
		refresh_from_controller()
		return false
	refresh_from_controller()
	_status.text=_capability_status("Réglages appliqués.")
	return true

func refresh_from_controller()->void:
	if is_instance_valid(_adaptive_toggle): _adaptive_toggle.set_pressed_no_signal(_controller.adaptive.enabled)
	_pending=_controller.settings.duplicate(true)
	_refresh_widgets(_pending)

func _refresh_widgets(data:Dictionary)->void:
	if data.is_empty(): return
	_refreshing=true
	for key in _widgets:
		var widget:Control=_widgets[key]
		if widget is OptionButton: widget.select(widget.get_item_index(int(data[key])))
		elif widget is CheckButton: widget.set_pressed_no_signal(data[key])
		elif widget is ColorPickerButton:
			var rgb:Array=data[key]
			widget.color=Color(rgb[0],rgb[1],rgb[2])
		elif widget is HSlider: widget.set_value_no_signal(data[key])
	_refreshing=false

func _apply_loaded(data:Dictionary,message:String)->bool:
	if data.is_empty() or not _controller.apply(data,true):
		_status.text=_controller.last_error if not data.is_empty() else _store.last_error
		return false
	refresh_from_controller()
	_status.text=_capability_status(message)
	return true

func _capability_status(message:String)->String:
	if _controller.capability_changes.is_empty(): return message
	var labels:Array[String]=[]
	for key in _controller.capability_changes:
		var spec:Variant=Profile.OPTIONS.get(key,Profile.FLAGS.get(key,Profile.NUMBERS.get(key,[])))
		labels.append(str(spec[0]) if not spec.is_empty() else key)
	return message+" Repli moteur : "+", ".join(labels)

func _toggle_adaptive(enabled:bool)->void:
	if not _flush():
		_adaptive_toggle.set_pressed_no_signal(_controller.adaptive.enabled)
		return
	var ok:bool=_controller.start_adaptive(_adaptive_target.get_selected_id()) if enabled else _controller.stop_adaptive()
	_adaptive_toggle.set_pressed_no_signal(_controller.adaptive.enabled)
	_status.text=("Adaptation en jeu · F2 pour tester." if enabled else "Budget manuel restauré.") if ok else _controller.last_error

func _change_adaptive_target(_index:int)->void:
	if _controller.adaptive.enabled: _toggle_adaptive(true)

func _apply_budget(tier:int)->void:
	if not _flush(): return
	var data:=Budget.preset(_controller.snapshot(),tier,RenderingServer.get_current_rendering_method())
	if _apply_loaded(data,"Budget %s appliqué."%Budget.NAMES[tier]):
		_showing_reference=false
		_compare.text="Voir A"

func _refresh_profiles(select_name:String="")->void:
	_profile_list.clear()
	for name in _store.names(): _profile_list.add_item(name)
	for index in _profile_list.item_count:
		if _profile_list.get_item_text(index)==select_name: _profile_list.select(index)

func _selected_name()->String:
	return _profile_list.get_item_text(_profile_list.selected) if _profile_list.selected>=0 else ""

func _save_named()->void:
	if not _flush(): return
	var name:=_name.text.strip_edges()
	if not Store.valid_name(name):
		_status.text="Nom : 1 à 48 caractères (lettres, chiffres, espaces, - ou _)."
		return
	if name in _store.names():
		_confirm("Remplacer le profil « %s » ?"%name,_save.bind(name,true))
	else: _save(name,false)

func _save(name:String,overwrite:bool)->void:
	if not _store.save(name,_controller.snapshot(),overwrite):
		_status.text=_store.last_error
		return
	_refresh_profiles(name)
	_status.text="Profil « %s » enregistré."%name

func _load_selected()->void:
	if not _flush(): return
	var name:=_selected_name()
	if name.is_empty():
		_status.text="Aucun profil sélectionné."
		return
	if _apply_loaded(_store.load_profile(name),"Profil « %s » chargé."%name):
		_name.text=name
		_showing_reference=false
		_compare.text="Voir A"

func _delete_selected()->void:
	var name:=_selected_name()
	if not name.is_empty(): _confirm("Supprimer le profil « %s » ?"%name,_delete.bind(name))

func _delete(name:String)->void:
	if _store.remove(name):
		_refresh_profiles()
		_status.text="Profil supprimé."
	else: _status.text=_store.last_error

func _confirm(message:String,action:Callable)->void:
	var dialog:=ConfirmationDialog.new()
	dialog.title="Profils du laboratoire"
	dialog.dialog_text=message
	_root.add_child(dialog)
	dialog.confirmed.connect(func(): action.call(); dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()

func _open_folder()->void:
	if DirAccess.make_dir_recursive_absolute(_store.directory)!=OK or OS.shell_open(ProjectSettings.globalize_path(_store.directory))!=OK:
		_status.text="Impossible d'ouvrir le dossier local."

func _remember_reference()->void:
	if not _flush() or not _controller.stop_adaptive(): return
	refresh_from_controller()
	_reference=_controller.snapshot()
	_showing_reference=false
	_compare.disabled=false
	_compare.text="Voir A"
	_status.text="Référence A mémorisée."

func _toggle_reference()->void:
	if not _flush() or not _controller.stop_adaptive(): return
	refresh_from_controller()
	if _reference.is_empty(): return
	if not _showing_reference:
		_comparison=_controller.snapshot()
		if _apply_loaded(_reference,"Comparaison A · Référence"): _showing_reference=true
	else:
		if _apply_loaded(_comparison,"Comparaison B · Variante"): _showing_reference=false
	_compare.text="Revenir à B" if _showing_reference else "Voir A"

func _reset()->void:
	_flush()
	if _apply_loaded(Profile.defaults(),"Réglages de référence restaurés."):
		_showing_reference=false
		_compare.text="Voir A"

func _capture()->void:
	if _capture_busy: return
	if not _flush(): return
	# A deterministic capture uses the manual profile.
	if not _controller.stop_adaptive(): return
	refresh_from_controller()
	var folder:=_store.directory.path_join("captures")
	if DirAccess.make_dir_recursive_absolute(folder)!=OK:
		_status.text="Dossier de captures inaccessible."
		return
	_capture_busy=true
	_root.hide()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var file:=folder.path_join("capture_%d_%d.png"%[int(Time.get_unix_time_from_system()),Time.get_ticks_msec()])
	var image:=get_viewport().get_texture().get_image()
	var error:=image.save_png(file) if image!=null else ERR_CANT_CREATE
	_root.show()
	_capture_busy=false
	_status.text="Capture enregistrée : %s"%file.get_file() if error==OK else "Échec de la capture."

func set_editing(enabled:bool)->void:
	_panel.visible=enabled
	_play_hint.visible=not enabled
	if not enabled: _play_hint.text="SHADER, LIGHT & MÉTÉO   ·   F2 / Échap : réglages"

func show_unavailable(message:String)->void:
	_unavailable=true
	_tabs.hide()
	_metrics.hide()
	_status.text=message

func _process(delta:float)->void:
	if _unavailable or _controller.settings.is_empty() or not _panel.visible: return
	_readout_clock+=delta
	if _readout_clock<0.5: return
	_readout_clock=0.0
	var cloud=_scene.cinematic.clouds
	var cache:Dictionary=cloud.projection.state()
	var gpu:=RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	var hdr:Dictionary=_scene.HdrOutput.capabilities(get_window())
	_metrics.text=RenderingServer.get_current_rendering_method()+" · %d FPS  ·  GPU %s\nCache %s  ·  HDR %s"%[Engine.get_frames_per_second(),"%.2f ms"%gpu if gpu>0.0 else "—",("calcul" if cache.pending else "prêt") if cache.ready else "inactif", "actif" if hdr.get("enabled",false) else "SDR"]
	if _controller.adaptive.enabled:
		var a=_controller.adaptive
		_adaptive_status.text="Pause édition · palier %d/3 · p90 %.2f ms · %d changements"%[a.tier+1,a.p90_ms,a.transitions]
	else: _adaptive_status.text="En jeu uniquement · plafond manuel préservé"
	var memory:=MemoryMetrics.engine()
	_metrics.text+="\nGPU moteur : %s · textures %s · buffers %s"%[MemoryMetrics.display_mib(memory.video_bytes),MemoryMetrics.display_mib(memory.texture_bytes),MemoryMetrics.display_mib(memory.buffer_bytes)]
	var lod:Dictionary=_controller.vegetation_lod.state()
	if lod.eligible_batches>0:
		_metrics.text+="\nLOD végétal : %d/%d lots réduits · %.2f/%.2f M tri."%[lod.reduced_batches,lod.eligible_batches,lod.active_triangles/1000000.0,lod.reference_triangles/1000000.0]
	if _scene.extended_cloud_receivers:
		var state:Dictionary=_scene.cloud_receivers.state()
		_metrics.text+="\nPBR : %d récepteurs · %d exclus"%[state.architecture+state.grass+state.solids+state.orm_uv+state.orm_tri,state.unsupported]
	_metrics.text+="\nHumidité : sol %.0f %% · surfaces %.0f %%"%[_controller.climate.soil*100.0,_controller.climate.surfaces*100.0]
	if _controller.rain.state().active: _metrics.text+=" · %d gouttes"%_controller.rain.state().count
	if _controller.splash.state().active: _metrics.text+=" · %d slots impacts"%_controller.splash.state().slots
	if _controller.snow.state().active: _metrics.text+=" · %d flocons"%_controller.snow.state().count
	if _controller.settings.cold_enabled:
		var cover:Vector3=_controller.cold.cover
		_metrics.text+="\nNeige %.0f %% · Givre %.0f %% · Rosée %.0f %%"%[cover.x*100.0,cover.y*100.0,cover.z*100.0]

		if _controller.settings.melt_enabled:
			_metrics.text+="\nFonte %.0f %% · Sol effectif %.0f %%"%[_controller.melt.water*100.0,_controller.effective_soil()*100.0]
