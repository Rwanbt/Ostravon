extends Control

const DNA = preload("res://systems/character/human_dna.gd")
const LegacyGroom = preload("res://systems/character/groom/legacy/human_hair.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const PreviewStage = preload("res://labs/shared/human_preview_stage.gd")
const Catalog = preload("res://systems/character/anatomy/human_catalog.gd")
const FaceStyle = preload("res://systems/character/surface/human_face_style.gd")
const SkinStyle = preload("res://systems/character/surface/human_skin_style.gd")
const HairStyle = preload("res://systems/character/groom/data/human_hair_style.gd")
const Retarget = preload("res://systems/character/animation/human_retarget.gd")
const GroomPresets = preload("res://systems/character/groom/legacy/human_groom_presets.gd")
const GROOM_THUMBNAILS = preload("res://assets/characters/human/hair/groom_thumbnails.png")
const GROOM_THUMB_SIZE: int = 80
const GROOM_TYPE_THUMBNAILS = preload("res://assets/characters/human/hair/groom_type_thumbnails.png")
const SAVE_PATH: String = "user://character_lab_dna_v8.json"
const V7_SAVE_PATH: String = "user://character_lab_dna_v7.json"
const V6_SAVE_PATH: String = "user://character_lab_dna_v6.json"
const V5_SAVE_PATH: String = "user://character_lab_dna_v5.json"
const V4_SAVE_PATH: String = "user://character_lab_dna_v4.json"
const V3_SAVE_PATH: String = "user://character_lab_dna_v3.json"
const V2_SAVE_PATH: String = "user://character_lab_dna_v2.json"
const LEGACY_SAVE_PATH: String = "user://character_lab_dna_v1.json"
const GROUPS: Array[String] = ["Body", "Head", "Forehead & brows", "Eyes", "Nose",
	"Cheeks", "Mouth", "Jaw & chin", "Ears", "Face appearance", "Asymmetry", "Skin & lips", "Marks & scars",
	"Hair", "Beard", "Moustache"]
const STYLE_LABELS: Dictionary[String, String] = {
	"iris_l": "Left iris color", "iris_r": "Right iris color",
	"brow_color": "Eyebrow color", "lash_color": "Eyelash color",
	"iris_scale_l": "Left iris size", "iris_scale_r": "Right iris size",
	"pupil_scale_l": "Left pupil size", "pupil_scale_r": "Right pupil size",
	"brow_opacity": "Eyebrow opacity", "lash_opacity": "Eyelash opacity",
}
const SKIN_LABELS: Dictionary[String, String] = {
	"undertone": "Cool / warm undertone", "flush": "Cheek redness",
	"lip_color": "Lip pigmentation", "lip_tint": "Lip color intensity",
	"lip_roughness": "Lip roughness", "roughness": "Skin roughness",
	"subsurface": "Subsurface scattering", "pores": "Pore detail",
	"mottling": "Pigment variation", "wrinkles": "Wrinkle detail",
	"freckle_color": "Freckle color", "freckles": "Freckle intensity",
	"mole_color": "Mole color", "mole_strength": "Mole visibility",
	"mole_x": "Mole lateral position", "mole_y": "Mole vertical position", "mole_size": "Mole size",
	"scar_color": "Scar color", "scar_strength": "Scar visibility",
	"scar_x": "Scar lateral position", "scar_y": "Scar vertical position",
	"scar_length": "Scar length", "scar_width": "Scar width", "scar_angle": "Scar orientation",
}
const HAIR_LABELS: Dictionary[String, String] = {
	"hair_type": "Natural hair texture", "hair_weight": "Weight", "hair_gravity": "Gravity / drape",
	"hair_stiffness": "Stiffness / styling hold", "hair_clump": "Lock coherence", "hair_frizz": "Frizz",
	"hair_face_drape": "Fall in front of face", "hair_drape_split": "Face framing / split", "hair_drape_sweep": "Front fall left / right", "hair_curl_scale": "Wave / curl size",
	"beard_type": "Natural beard texture", "beard_weight": "Beard weight", "beard_gravity": "Beard gravity", "beard_stiffness": "Beard stiffness",
	"moustache_type": "Natural moustache texture", "moustache_weight": "Moustache weight", "moustache_gravity": "Moustache gravity", "moustache_stiffness": "Moustache stiffness",
	"hair_density": "Density · bald to full", "hair_length": "Length (m)",
	"hair_thickness": "Strand thickness", "hair_curl": "Curl", "hair_volume": "Volume",
	"hair_sweep": "Sweep left / right", "hair_part": "Part position", "hairline": "Hairline recession",
	"temple_recession": "Temple recession", "side_length": "Side length relative to top",
	"hair_color": "Root color", "hair_tip_color": "Tip color", "hair_grey": "Grey hair fraction",
	"hair_roughness": "Hair roughness",
	"beard_density": "Beard density", "beard_length": "Beard length (m)",
	"beard_thickness": "Beard thickness", "beard_curl": "Beard curl", "beard_cheek": "Cheek coverage",
	"beard_chin": "Chin coverage", "beard_sideburn": "Sideburn coverage",
	"beard_color": "Beard color", "beard_grey": "Grey beard fraction",
	"moustache_density": "Moustache density", "moustache_length": "Moustache length (m)",
	"moustache_thickness": "Moustache thickness", "moustache_curl": "Moustache curl",
	"moustache_sweep": "Moustache sweep", "moustache_color": "Moustache color",
	"moustache_grey": "Grey moustache fraction",
	"hair_front_length": "Front length multiplier", "hair_back_length": "Back length multiplier",
	"hair_crown_length": "Crown length multiplier", "hair_fade": "Fade strength",
	"hair_fade_height": "Fade height", "hair_strip": "Shaved sides / central strip",
	"hair_strip_width": "Central strip width", "hair_fringe": "Fringe direction",
	"hair_fringe_sweep": "Fringe sweep", "hair_back_sweep": "Slicked back",
	"hair_spike": "Spiked direction", "beard_cheek_line": "Cheek line height",
	"beard_neck_line": "Neckline height", "beard_width": "Beard width",
	"beard_goatee": "Goatee contour", "beard_chin_length": "Chin length multiplier",
	"beard_side_length": "Side length multiplier", "beard_point": "Pointed chin shape",
	"beard_soul_patch": "Chin patch contour", "moustache_width": "Moustache width",
	"moustache_center_gap": "Center gap", "moustache_tip_length": "Tip length multiplier",
	"moustache_tip_lift": "Tip curl up / down",
}

var _dna: RefCounted = DNA.new()
var _appearance: RefCounted = Appearance.new(LegacyGroom.new())
var _sliders: Dictionary[String, HSlider] = {}
var _values: Dictionary[String, Label] = {}
var _rows: Dictionary[String, VBoxContainer] = {}
var _style_rows: Dictionary[String, VBoxContainer] = {}
var _style_colors: Dictionary[String, ColorPickerButton] = {}
var _style_sliders: Dictionary[String, HSlider] = {}
var _style_values: Dictionary[String, Label] = {}
var _category: OptionButton
var _search: LineEdit
var _symmetry: CheckButton
var _scroll: ScrollContainer
var _face_mode: bool = false
var _tint: ColorPickerButton
var _status: Label
var _pivot: Node3D
var _camera: Camera3D
var _hair_refresh: Timer
var _retarget: RefCounted
var _animation_owner: Node3D
var _clip_menu: OptionButton
var _play_clip: CheckButton
var _clip_phase: HSlider
var _groom_menu: OptionButton
var _type_menus: Dictionary[String,OptionButton] = {}
var _sculpt_bar: VBoxContainer
var _sculpt_toggle: CheckButton
var _sculpt_region: OptionButton
var _sculpt_point: OptionButton
var _sculpt_axes: Array[HSlider] = []
var _sculpt_labels: Array[Label] = []
var _sculpt_markers: Array[MeshInstance3D] = []
var _sculpt_line: MeshInstance3D
var _sculpt_dragging: bool = false
var _preview: PreviewStage = PreviewStage.new()
var _preview_container: SubViewportContainer
var _sculpt_mode: OptionButton
var _sculpt_xyz: HBoxContainer
var _brush_bar: HBoxContainer
var _brush_radius: HSlider
var _brush_strength: HSlider
var _brush_index: int = -1
var _sculpt_reset: Button


func _ready() -> void:
	var background := ColorRect.new()
	background.color = Color("#12171d")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var layout := HBoxContainer.new()
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.offset_left = 16
	layout.offset_top = 16
	layout.offset_right = -16
	layout.offset_bottom = -16
	layout.add_theme_constant_override("separation", 16)
	add_child(layout)
	var sidebar := VBoxContainer.new()
	sidebar.custom_minimum_size.x = 370
	layout.add_child(sidebar)
	var title := Label.new()
	title.text = "OSTRAVON / HUMAN LAB"
	title.add_theme_font_size_override("font_size", 22)
	sidebar.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "Identity editor · %d controls" % (DNA.PARAMETERS.size() + STYLE_LABELS.size() + SKIN_LABELS.size() + HAIR_LABELS.size() + HairStyle.SCULPT_REGIONS.size()*6 + 1)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sidebar.add_child(subtitle)
	_build_navigation(sidebar)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sidebar.add_child(_scroll)
	var controls := VBoxContainer.new()
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(controls)
	_build_morph_controls(controls)
	_build_style_controls(controls)
	_build_actions(sidebar)
	_build_preview(layout)
	_hair_refresh = Timer.new()
	_hair_refresh.one_shot = true
	_hair_refresh.wait_time = 0.10
	add_child(_hair_refresh)
	_hair_refresh.timeout.connect(_refresh_hair)
	_select_group(0)
	_refresh()


func _process(delta: float) -> void:
	if _retarget != null and _play_clip.button_pressed and _clip_menu.selected > 0:
		if _retarget.advance(delta):
			_clip_phase.set_value_no_signal(_retarget._time / maxf(_retarget._length, 0.001))
			_appearance.publish_pose(delta)


func _build_navigation(sidebar: VBoxContainer) -> void:
	_category = OptionButton.new()
	for group: String in GROUPS:
		_category.add_item(group)
	sidebar.add_child(_category)
	_category.item_selected.connect(_select_group)
	_search = LineEdit.new()
	_search.placeholder_text = "Filter controls in this region"
	sidebar.add_child(_search)
	_search.text_changed.connect(func(_value: String) -> void: _filter_controls())
	_symmetry = CheckButton.new()
	_symmetry.text = "Link left / right morphs"
	_symmetry.button_pressed = true
	sidebar.add_child(_symmetry)
	_groom_menu = OptionButton.new()
	_groom_menu.add_theme_constant_override("icon_max_width",40)
	_groom_menu.get_popup().add_theme_constant_override("icon_max_width",64)
	_groom_menu.item_selected.connect(_select_groom)
	sidebar.add_child(_groom_menu)
	_groom_menu.hide()


func _build_morph_controls(controls: VBoxContainer) -> void:
	for parameter: String in DNA.PARAMETERS:
		var metadata: Dictionary = Catalog.META[parameter]
		var block := VBoxContainer.new()
		controls.add_child(block)
		_rows[parameter] = block
		var row := HBoxContainer.new()
		block.add_child(row)
		var label := Label.new()
		var side: String = metadata["side"]
		label.text = metadata["label"] + (" · L" if side == "l" else " · R" if side == "r" else "")
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(label)
		var value_label := Label.new()
		value_label.text = "0.00"
		row.add_child(value_label)
		_values[parameter] = value_label
		var slider := HSlider.new()
		slider.min_value = 0.0 if metadata["one_sided"] else -1.0
		slider.max_value = 1.0
		slider.step = 0.01
		slider.custom_minimum_size.y = 25
		block.add_child(slider)
		_sliders[parameter] = slider
		slider.value_changed.connect(_change_morph.bind(parameter))


func _build_preview_controls(controls: VBoxContainer) -> void:
	var toolbar := HBoxContainer.new()
	controls.add_child(toolbar)
	toolbar.add_theme_constant_override("separation", 12)
	var label := Label.new()
	label.text = "Skin tone"
	toolbar.add_child(label)
	_tint = ColorPickerButton.new()
	_tint.edit_alpha = false
	_tint.custom_minimum_size = Vector2(90, 30)
	toolbar.add_child(_tint)
	_tint.color_changed.connect(_change_skin)
	var views := HBoxContainer.new()
	toolbar.add_child(views)
	for pair: Array in [["Body", false], ["Face", true]]:
		var view := Button.new()
		view.text = pair[0]
		view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		views.add_child(view)
		view.pressed.connect(_set_face_mode.bind(pair[1]))
	for direction: String in ["Front","Left","Right","Back","Top","Bottom"]:
		var button := Button.new()
		button.text=direction
		toolbar.add_child(button)
		button.pressed.connect(_preview.view.bind(direction))
	var hint := Label.new()
	hint.text = "Right drag: orbit · Middle drag: pan · Wheel: zoom"
	controls.add_child(hint)


func _build_style_controls(controls: VBoxContainer) -> void:
	var labels: Dictionary = STYLE_LABELS.duplicate()
	labels.merge(SKIN_LABELS)
	labels.merge(HAIR_LABELS)
	for key: String in labels:
		var block := VBoxContainer.new()
		controls.add_child(block)
		_style_rows[key] = block
		var row := HBoxContainer.new()
		block.add_child(row)
		var label := Label.new()
		label.text = labels[key]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		if key.ends_with("_type"):
			var menu := OptionButton.new()
			menu.add_theme_constant_override("icon_max_width",40)
			menu.get_popup().add_theme_constant_override("icon_max_width",64)
			for index: int in HairStyle.TYPES.size():
				if key=="hair_type":
					var icon := AtlasTexture.new()
					icon.atlas = GROOM_TYPE_THUMBNAILS
					icon.region = Rect2(index*GROOM_THUMB_SIZE,0,GROOM_THUMB_SIZE,GROOM_THUMB_SIZE)
					menu.add_icon_item(icon,HairStyle.TYPES[index])
				else:
					menu.add_item(HairStyle.TYPES[index])
			block.add_child(menu)
			_type_menus[key] = menu
			menu.item_selected.connect(_change_texture.bind(key))
		elif FaceStyle.COLORS.has(key) or SkinStyle.COLORS.has(key) or HairStyle.COLORS.has(key):
			var picker := ColorPickerButton.new()
			picker.edit_alpha = false
			picker.custom_minimum_size = Vector2(90, 30)
			row.add_child(picker)
			_style_colors[key] = picker
			picker.color_changed.connect(_change_style_color.bind(key))
		else:
			var value := Label.new()
			row.add_child(value)
			_style_values[key] = value
			var limits: Vector3 = HairStyle.RANGES[key] if HairStyle.RANGES.has(key) else (
				SkinStyle.RANGES[key] if SkinStyle.RANGES.has(key) else FaceStyle.RANGES[key])
			var slider := HSlider.new()
			slider.min_value = limits.x
			slider.max_value = limits.y
			slider.step = 1.0 if key == "scar_angle" else 0.001 if key in ["hair_length", "beard_length", "moustache_length"] else 0.01
			slider.custom_minimum_size.y = 25
			block.add_child(slider)
			_style_sliders[key] = slider
			slider.value_changed.connect(_change_style_value.bind(key))


func _change_texture(index: int, key: String) -> void:
	if _dna.hair.set_value(key,float(index)):
		_type_menus[key].select(index)
		_hair_refresh.start()


func _change_style_color(value: Color, key: String) -> void:
	var style: RefCounted = _dna.hair if HairStyle.COLORS.has(key) else (
		_dna.surface if SkinStyle.COLORS.has(key) else _dna.face)
	style.colors[key] = value
	_style_colors[key].color = value
	if HairStyle.COLORS.has(key):
		_appearance.apply_hair(_dna)
	elif SkinStyle.COLORS.has(key):
		_appearance.apply_skin(_dna)
	else:
		_appearance.apply_face_style(_dna.face)


func _change_style_value(value: float, key: String) -> void:
	var skin_control: bool = SkinStyle.RANGES.has(key)
	var hair_control: bool = HairStyle.RANGES.has(key)
	var style: RefCounted = _dna.hair if hair_control else (_dna.surface if skin_control else _dna.face)
	if style.set_value(key, value):
		_style_sliders[key].set_value_no_signal(style.values[key])
		_style_values[key].text = "%.3f" % style.values[key] if key in ["hair_length", "beard_length", "moustache_length"] else "%.2f" % style.values[key]
		if hair_control:
			_groom_menu.select(0)
			_hair_refresh.start()
		elif skin_control:
			_appearance.apply_skin(_dna)
		else:
			_appearance.apply_face_style(_dna.face)


func _select_group(index: int) -> void:
	_category.select(index)
	_search.text = ""
	_symmetry.disabled = not GROUPS[index] in ["Eyes", "Cheeks", "Ears"]
	_groom_menu.clear()
	_groom_menu.add_item("Custom · choose starting style")
	_groom_menu.visible = GroomPresets.PRESETS.has(GROUPS[index])
	if _groom_menu.visible:
		var column: int = 0
		for name: String in GroomPresets.PRESETS[GROUPS[index]]:
			var thumbnail := AtlasTexture.new()
			thumbnail.atlas = GROOM_THUMBNAILS
			thumbnail.region = Rect2(column*GROOM_THUMB_SIZE,(index-13)*GROOM_THUMB_SIZE,GROOM_THUMB_SIZE,GROOM_THUMB_SIZE)
			_groom_menu.add_icon_item(thumbnail,name)
			column += 1
	_groom_menu.select(0)
	_sculpt_bar.visible = index>=13
	_sculpt_toggle.button_pressed = false
	_sculpt_mode.set_item_disabled(0,index!=13)
	_sculpt_mode.select(0 if index==13 else 1)
	_select_sculpt_mode(_sculpt_mode.selected)
	_update_sculpt_markers()
	_filter_controls()
	_scroll.scroll_vertical = 0
	_set_face_mode(index != 0)


func _select_groom(index: int) -> void:
	if index == 0:
		return
	var region: String = GROUPS[_category.selected]
	var name: String = _groom_menu.get_item_text(index)
	if GroomPresets.apply(_dna.hair,region,name):
		_groom_menu.select(index)
		_refresh()
		_status.text = "Editable style: " + name


func _filter_controls() -> void:
	var group: String = GROUPS[_category.selected]
	var query: String = _search.text.strip_edges().to_lower()
	for parameter: String in DNA.PARAMETERS:
		var metadata: Dictionary = Catalog.META[parameter]
		_rows[parameter].visible = metadata["group"] == group and (
			query.is_empty() or String(metadata["label"]).to_lower().contains(query)
			or parameter.contains(query))
	for key: String in STYLE_LABELS:
		_style_rows[key].visible = group == "Face appearance" and (
			query.is_empty() or STYLE_LABELS[key].to_lower().contains(query))
	for key: String in SKIN_LABELS:
		var mark: bool = key.begins_with("mole_") or key.begins_with("scar_") or key.begins_with("freckle")
		_style_rows[key].visible = group == ("Marks & scars" if mark else "Skin & lips") and (
			query.is_empty() or SKIN_LABELS[key].to_lower().contains(query))
	for key: String in HAIR_LABELS:
		var region: String = "Beard" if key.begins_with("beard_") else "Moustache" if key.begins_with("moustache_") else "Hair"
		_style_rows[key].visible = group == region and (
			query.is_empty() or HAIR_LABELS[key].to_lower().contains(query))


func _set_face_mode(enabled: bool) -> void:
	_face_mode = enabled
	if not is_instance_valid(_camera):
		return
	var face_height: float = 1.53 + 0.15 * _dna.morphs["height"]
	var target := Vector3(0, face_height if enabled else 0.90, 0)
	var hair_view: bool = enabled and _category.selected >= 13
	_preview.frame(target,0.85 if hair_view else 0.58 if enabled else 3.2)


func _build_actions(sidebar: VBoxContainer) -> void:
	var actions := HBoxContainer.new()
	sidebar.add_child(actions)
	for pair: Array in [["Reset", _reset], ["Save", _save], ["Load", _load]]:
		var button := Button.new()
		button.text = pair[0]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(pair[1])
		actions.add_child(button)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sidebar.add_child(_status)


func _build_preview(layout: HBoxContainer) -> void:
	var preview_column := VBoxContainer.new()
	preview_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(preview_column)
	_preview.build(preview_column)
	_preview_container = _preview.container
	_preview_container.gui_input.connect(_viewport_input)
	_animation_owner = _preview.stage
	_pivot = _preview.pivot
	_camera = _preview.camera
	_build_preview_controls(preview_column)
	if not _appearance.bind_model(_preview.model):
		_status.text = "Invalid human asset"
		push_error(_status.text)
		return
	_build_animation_controls(preview_column)
	_build_sculpt_controls(preview_column,_preview.stage)


func _viewport_input(event: InputEvent) -> void:
	if _preview.handle_input(event):
		_update_sculpt_markers()
		_preview_container.accept_event()
		return
	_sculpt_input(event)


func _build_animation_controls(column: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	column.add_child(row)
	_clip_menu = OptionButton.new()
	_clip_menu.add_item("Rest pose")
	for clip: String in ["Idle", "Walk", "Jog_Fwd", "Sprint", "Crouch_Idle",
			"Crouch_Fwd", "Jump", "Jump_Land", "Slide", "Crawl_Idle", "Crawl_Fwd",
			"Move_-_vault", "ClimbUp_1m", "Pistol_Aim_Neutral", "Pistol_Reload"]:
		_clip_menu.add_item(clip)
	row.add_child(_clip_menu)
	_clip_menu.item_selected.connect(_select_clip)
	_play_clip = CheckButton.new()
	_play_clip.text = "Play"
	_play_clip.disabled = true
	row.add_child(_play_clip)
	_clip_phase = HSlider.new()
	_clip_phase.min_value = 0.0
	_clip_phase.max_value = 1.0
	_clip_phase.step = 0.001
	_clip_phase.editable = false
	_clip_phase.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_clip_phase)
	_clip_phase.value_changed.connect(_scrub_clip)


func _select_clip(index: int) -> void:
	if index>0 and is_instance_valid(_sculpt_toggle):
		_sculpt_toggle.button_pressed = false
	_clip_menu.select(index)
	_play_clip.button_pressed = false
	_play_clip.disabled = index == 0
	_clip_phase.editable = index != 0
	_clip_phase.set_value_no_signal(0.0)
	if index == 0:
		if _retarget != null:
			_retarget.rest()
		_appearance.publish_pose()
		return
	if _retarget == null:
		_retarget = Retarget.new()
		if not _retarget.bind(_animation_owner, _appearance.adaptive_rig.skeleton):
			_status.text = "Animation rig mapping failed"
			_retarget = null
			_select_clip(0)
			return
	if not _retarget.select_clip(StringName(_clip_menu.get_item_text(index))):
		_status.text = "Animation unavailable"
		_select_clip(0)
		return
	_set_face_mode(false)
	_appearance.publish_pose()


func _scrub_clip(value: float) -> void:
	if _retarget != null and _clip_menu.selected > 0:
		_clip_phase.set_value_no_signal(value)
		_retarget.sample(value * _retarget._length)
		_appearance.publish_pose()



func _change_morph(value: float, parameter: String) -> void:
	if _dna.set_morph(parameter, value):
		_values[parameter].text = "%+.2f" % value
		_appearance.apply_morph(parameter, value)
		var side: String = Catalog.META[parameter]["side"]
		if _symmetry.button_pressed and not side.is_empty():
			var mirror: String = parameter.left(-1) + ("r" if side == "l" else "l")
			if _dna.set_morph(mirror, value):
				_sliders[mirror].set_value_no_signal(value)
				_values[mirror].text = "%+.2f" % value
				_appearance.apply_morph(mirror, value)
		if parameter == "height":
			_set_face_mode(_face_mode)
		_hair_refresh.start()


func _refresh_hair() -> void:
	_hair_refresh.stop()
	if not _appearance.fit_rig(_dna) or not _appearance.apply_hair(_dna):
		_status.text = "Anatomical refit failed"
	if _retarget != null:
		_retarget.resample()
		_appearance.publish_pose()
	_update_sculpt_markers()


func _change_skin(value: Color) -> void:
	_dna.skin = value
	_tint.color = value
	_appearance.apply_skin(_dna)


func _refresh() -> void:
	for parameter: String in DNA.PARAMETERS:
		_sliders[parameter].set_value_no_signal(_dna.morphs[parameter])
		_values[parameter].text = "%+.2f" % _dna.morphs[parameter]
	for key: String in _style_colors:
		_style_colors[key].color = _dna.hair.colors[key] if HairStyle.COLORS.has(key) else (
			_dna.surface.colors[key] if SkinStyle.COLORS.has(key) else _dna.face.colors[key])
	for key: String in _type_menus:
		_type_menus[key].select(int(_dna.hair.values[key]))
	_sync_sculpt_axes()
	for key: String in _style_sliders:
		var value: float = _dna.hair.values[key] if HairStyle.RANGES.has(key) else (
			_dna.surface.values[key] if SkinStyle.RANGES.has(key) else _dna.face.values[key])
		_style_sliders[key].set_value_no_signal(value)
		_style_values[key].text = "%.3f" % value if key in ["hair_length", "beard_length", "moustache_length"] else "%.2f" % value
	_hair_refresh.stop()
	_tint.color = _dna.skin
	if _appearance.apply(_dna):
		_status.text = "Ready · adaptive rig / preview animations"
		if _retarget != null:
			_retarget.resample()
			_appearance.publish_pose()
	_update_sculpt_markers()


func _reset() -> void:
	_brush_index=-1
	_sculpt_dragging=false
	_dna = DNA.new()
	_groom_menu.select(0)
	_refresh()


func _save() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		_status.text = "Save failed: %s" % error_string(FileAccess.get_open_error())
		return
	file.store_string(JSON.stringify(_dna.to_dictionary(), "", true, true))
	_status.text = "Saved local appearance" if file.get_error() == OK else "Save failed"


func _load() -> void:
	var path: String = SAVE_PATH
	if not FileAccess.file_exists(path):
		path = V7_SAVE_PATH if FileAccess.file_exists(V7_SAVE_PATH) else (
			V6_SAVE_PATH if FileAccess.file_exists(V6_SAVE_PATH) else (
			V5_SAVE_PATH if FileAccess.file_exists(V5_SAVE_PATH) else (
			V4_SAVE_PATH if FileAccess.file_exists(V4_SAVE_PATH) else (
				V3_SAVE_PATH if FileAccess.file_exists(V3_SAVE_PATH) else (
					V2_SAVE_PATH if FileAccess.file_exists(V2_SAVE_PATH) else LEGACY_SAVE_PATH)))))
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_status.text = "No readable local appearance"
		return
	var candidate: RefCounted = DNA.from_dictionary(JSON.parse_string(file.get_as_text()))
	if candidate == null:
		_status.text = "Invalid or unsupported appearance data"
		return
	_brush_index=-1
	_sculpt_dragging=false
	_dna = candidate
	_groom_menu.select(0)
	_refresh()
	_status.text = "Loaded local appearance"


func _build_sculpt_controls(column: VBoxContainer, stage: Node3D) -> void:
	_sculpt_bar = VBoxContainer.new()
	column.add_child(_sculpt_bar)
	var toolbar := HBoxContainer.new()
	_sculpt_bar.add_child(toolbar)
	_sculpt_toggle = CheckButton.new()
	_sculpt_toggle.text = "Sculpt"
	toolbar.add_child(_sculpt_toggle)
	_sculpt_toggle.toggled.connect(_toggle_sculpt)
	_sculpt_mode = OptionButton.new()
	for mode: String in ["Guides","Comb brush","Trim brush","Grow brush"]:
		_sculpt_mode.add_item(mode)
	toolbar.add_child(_sculpt_mode)
	_sculpt_mode.item_selected.connect(_select_sculpt_mode)
	_sculpt_region = OptionButton.new()
	for region: String in HairStyle.SCULPT_REGIONS:
		_sculpt_region.add_item(region.replace("_"," ").capitalize())
	toolbar.add_child(_sculpt_region)
	_sculpt_region.item_selected.connect(_select_sculpt_handle)
	_sculpt_point = OptionButton.new()
	_sculpt_point.add_item("Midpoint")
	_sculpt_point.add_item("Tip")
	_sculpt_point.select(1)
	toolbar.add_child(_sculpt_point)
	_sculpt_point.item_selected.connect(_select_sculpt_handle)
	_sculpt_reset = Button.new()
	_sculpt_reset.text = "Reset point"
	_sculpt_reset.pressed.connect(_reset_sculpt_guide)
	toolbar.add_child(_sculpt_reset)
	var axes := HBoxContainer.new()
	_sculpt_xyz = axes
	_sculpt_bar.add_child(axes)
	for axis: String in ["X","Y","Z"]:
		var label := Label.new()
		label.text = axis
		axes.add_child(label)
		var slider := HSlider.new()
		slider.min_value = -0.2
		slider.max_value = 0.2
		slider.step = 0.001
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		axes.add_child(slider)
		var value := Label.new()
		value.custom_minimum_size.x = 48
		axes.add_child(value)
		_sculpt_labels.append(value)
		_sculpt_axes.append(slider)
		slider.value_changed.connect(_change_sculpt_axis.bind(_sculpt_axes.size()-1))
	_brush_bar = HBoxContainer.new()
	_sculpt_bar.add_child(_brush_bar)
	for pair: Array in [["Radius",0.01,0.08,0.035],["Strength",0.1,1.0,0.65]]:
		var label := Label.new()
		label.text = pair[0]
		_brush_bar.add_child(label)
		var slider := HSlider.new()
		slider.min_value = pair[1]
		slider.max_value = pair[2]
		slider.step = 0.001
		slider.value = pair[3]
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_brush_bar.add_child(slider)
		var value := Label.new()
		value.text = "%.1f cm"%(slider.value*100) if pair[0]=="Radius" else "%d%%"%roundi(slider.value*100)
		_brush_bar.add_child(value)
		if pair[0]=="Radius":
			_brush_radius=slider
			slider.value_changed.connect(func(v: float) -> void: value.text="%.1f cm"%(v*100))
		else:
			_brush_strength=slider
			slider.value_changed.connect(func(v: float) -> void: value.text="%d%%"%roundi(v*100))
	var undo := Button.new()
	undo.text = "Undo stroke"
	undo.pressed.connect(_undo_brush)
	_brush_bar.add_child(undo)
	var clear := Button.new()
	clear.text = "Clear strokes"
	clear.pressed.connect(_clear_brush)
	_brush_bar.add_child(clear)
	_brush_bar.hide()
	for j: int in 3:
		var marker := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.005 if j==0 else 0.008
		ball.height = ball.radius*2.0
		marker.mesh = ball
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.no_depth_test = true
		material.albedo_color = Color("#f6b762") if j==0 else Color("#68d7f0")
		marker.material_override = material
		stage.add_child(marker)
		marker.hide()
		_sculpt_markers.append(marker)
	_sculpt_line = MeshInstance3D.new()
	var line_material := StandardMaterial3D.new()
	line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_material.no_depth_test = true
	line_material.albedo_color = Color("#68d7f0")
	_sculpt_line.material_override = line_material
	stage.add_child(_sculpt_line)
	_sculpt_line.hide()
	_sculpt_bar.hide()


func _sculpt_key(axis: int) -> String:
	return "hair_sculpt_"+HairStyle.SCULPT_REGIONS[_sculpt_region.selected]+("_mid_" if _sculpt_point.selected==0 else "_tip_")+["x","y","z"][axis]


func _sync_sculpt_axes() -> void:
	for i: int in _sculpt_axes.size():
		var value: float = _dna.hair.values[_sculpt_key(i)]
		_sculpt_axes[i].set_value_no_signal(value)
		_sculpt_labels[i].text = "%+.1f cm" % (value*100.0)


func _select_sculpt_handle(_index: int) -> void:
	_sync_sculpt_axes()
	_update_sculpt_markers()


func _toggle_sculpt(enabled: bool) -> void:
	_sculpt_dragging = false
	_brush_index = -1
	if enabled:
		_select_clip(0)
		_set_face_mode(true)
		_status.text = "Drag cyan midpoint/tip · rotate to edit depth" if _sculpt_mode.selected==0 else "Click a visible lock; drag to comb or trim/grow locally"
	_update_sculpt_markers()


func _change_sculpt_axis(value: float,axis: int) -> void:
	_dna.hair.set_value(_sculpt_key(axis),clampf(value,-0.2,0.2))
	_sync_sculpt_axes()
	_groom_menu.select(0)
	_hair_refresh.start()


func _reset_sculpt_guide() -> void:
	for i: int in 3:
		_dna.hair.set_value(_sculpt_key(i),0.0)
	_sync_sculpt_axes()
	_refresh_hair()


func _sculpt_input(event: InputEvent) -> void:
	if not is_instance_valid(_sculpt_toggle) or not _sculpt_toggle.button_pressed:
		return
	if _sculpt_mode.selected!=0:
		_brush_input(event)
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			_sculpt_dragging = false
			var nearest: int = -1
			var best: float = 36.0
			for i: int in [1,2]:
				if not _sculpt_markers[i].visible:
					continue
				var distance: float = _camera.unproject_position(_sculpt_markers[i].global_position).distance_to(event.position)
				if distance<best:
					nearest=i
					best=distance
			if nearest>0:
				_sculpt_point.select(nearest-1)
				_sync_sculpt_axes()
				_sculpt_dragging=true
		else:
			if _sculpt_dragging:
				_refresh_hair()
			_sculpt_dragging = false
		_preview_container.accept_event()
	elif event is InputEventMouseMotion and _sculpt_dragging:
		if not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_sculpt_dragging = false
			return
		var hair: RefCounted = _appearance.get("_hair")
		var node: MeshInstance3D = hair._nodes[0]
		var marker: MeshInstance3D = _sculpt_markers[_sculpt_point.selected+1]
		var distance: float = _camera.global_position.distance_to(marker.global_position)
		var meters_per_pixel: float = 2.0*distance*tan(deg_to_rad(_camera.fov*0.5))/maxf(_preview_container.size.y,1.0)
		var world: Vector3 = (_camera.global_basis.x*event.relative.x-_camera.global_basis.y*event.relative.y)*meters_per_pixel
		var local: Vector3 = node.global_basis.inverse()*world
		for i: int in 3:
			_change_sculpt_axis(_dna.hair.values[_sculpt_key(i)]+local[i],i)
		# Immediate marker feedback; expensive geometry is debounced.
		marker.global_position += world
		_preview_container.accept_event()


func _update_sculpt_markers() -> void:
	if not is_instance_valid(_sculpt_toggle) or _sculpt_markers.is_empty():
		return
	var hair: RefCounted = _appearance.get("_hair")
	var start: int = _sculpt_region.selected*3
	var enabled: bool = _sculpt_toggle.button_pressed and _sculpt_mode.selected==0 and hair.handles.size()==HairStyle.SCULPT_REGIONS.size()*3
	if enabled:
		for j: int in 3:
			if not hair.handles[start+j].is_finite():
				enabled = false
				break
	for marker: MeshInstance3D in _sculpt_markers:
		marker.visible = enabled
	_sculpt_line.visible = enabled
	if not enabled:
		if _sculpt_toggle.button_pressed and _sculpt_mode.selected!=0 and _brush_index>=0:
			_sculpt_markers[0].show()
		return
	var node: MeshInstance3D = hair._nodes[0]
	var line := ImmediateMesh.new()
	line.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for j: int in 3:
		var world: Vector3 = node.to_global(hair.handles[start+j])
		_sculpt_markers[j].global_position = world
		line.surface_add_vertex(_sculpt_line.to_local(world))
	line.surface_end()
	_sculpt_line.mesh = line


func _select_sculpt_mode(index: int) -> void:
	_sculpt_mode.select(index)
	var guides: bool = index==0
	_sculpt_region.visible=guides
	_sculpt_point.visible=guides
	_sculpt_reset.visible=guides
	_sculpt_xyz.visible=guides
	_brush_bar.visible=not guides
	_sculpt_dragging=false
	_brush_index=-1
	if _sculpt_toggle.button_pressed:
		_status.text = "Drag cyan midpoint/tip · rotate to edit depth" if guides else "Click a visible lock; drag to comb or trim/grow locally"
	_update_sculpt_markers()


func _stroke_zone(root: int) -> int:
	return 0 if root<2200 else 1 if root<3200 else 2


func _undo_brush() -> void:
	for i: int in range(_dna.hair.strokes.size()-1,-1,-1):
		if _stroke_zone(int(_dna.hair.strokes[i][0]))==_category.selected-13:
			_dna.hair.strokes.remove_at(i)
			_refresh_hair()
			return


func _clear_brush() -> void:
	for i: int in range(_dna.hair.strokes.size()-1,-1,-1):
		if _stroke_zone(int(_dna.hair.strokes[i][0]))==_category.selected-13:
			_dna.hair.strokes.remove_at(i)
	_refresh_hair()


func _pick_brush(screen: Vector2) -> Dictionary:
	var zone: int = _category.selected-13
	if zone<0 or zone>2:
		return {}
	var hair: RefCounted = _appearance.get("_hair")
	var data: Dictionary = hair.pick_data[zone]
	if data.is_empty():
		return {}
	var node: MeshInstance3D = hair._nodes[zone]
	var points: PackedVector3Array = data["points"]
	var ids: PackedInt32Array = data["ids"]
	var best: float = 50.0
	var chosen: Dictionary = {}
	for i: int in points.size():
		var world: Vector3 = node.to_global(points[i])
		if _camera.is_position_behind(world):
			continue
		var distance: float = _camera.unproject_position(world).distance_to(screen)
		# Depth is a small tie breaker so the brush favors visible front locks.
		var score: float = distance+_camera.global_position.distance_to(world)*20.0
		if score<best:
			best=score
			chosen={"root":ids[floori(i/3.0)],"world":world}
	return chosen


func _brush_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			var picked: Dictionary = _pick_brush(event.position)
			if picked.is_empty():
				return
			var mode: int = _sculpt_mode.selected
			var change: float = 0.0 if mode==1 else (-1.0 if mode==2 else 1.0)*_brush_strength.value*0.025
			if not _dna.hair.add_stroke([picked["root"],_brush_radius.value,0,0,0,change]):
				_status.text = "Stroke limit (64): undo or clear a zone"
				return
			_brush_index=_dna.hair.strokes.size()-1
			_sculpt_markers[0].visible=true
			_sculpt_markers[0].global_position=picked["world"]
			_groom_menu.select(0)
			if mode!=1:
				_hair_refresh.start()
		else:
			if _brush_index>=0:
				var stroke: Array = _dna.hair.strokes[_brush_index]
				if absf(stroke[2])+absf(stroke[3])+absf(stroke[4])+absf(stroke[5])<0.000001:
					_dna.hair.strokes.remove_at(_brush_index)
				_brush_index=-1
				_refresh_hair()
			_sculpt_markers[0].hide()
		_preview_container.accept_event()
	elif event is InputEventMouseMotion and _brush_index>=0 and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var stroke: Array = _dna.hair.strokes[_brush_index]
		var mode: int = _sculpt_mode.selected
		if mode==1:
			var hair: RefCounted = _appearance.get("_hair")
			var node: MeshInstance3D = hair._nodes[_category.selected-13]
			var distance: float = _camera.global_position.distance_to(_sculpt_markers[0].global_position)
			var scale: float = 2.0*distance*tan(deg_to_rad(_camera.fov*0.5))/maxf(_preview_container.size.y,1.0)
			var world: Vector3 = (_camera.global_basis.x*event.relative.x-_camera.global_basis.y*event.relative.y)*scale*_brush_strength.value
			var local: Vector3 = node.global_basis.inverse()*world
			for i: int in 3:
				stroke[i+2]=roundf(clampf(stroke[i+2]+local[i],-0.2,0.2)*1000000.0)/1000000.0
			_sculpt_markers[0].global_position+=world
		else:
			stroke[5]=roundf(clampf(stroke[5]+(-1.0 if mode==2 else 1.0)*event.relative.length()*0.00025*_brush_strength.value,-0.15,0.15)*1000000.0)/1000000.0
		_hair_refresh.start()
		_preview_container.accept_event()
