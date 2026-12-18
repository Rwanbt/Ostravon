class_name ConstructionRadial
extends Control

## Construction variant of the existing inventory radial: one wedge per
## non-empty catalog category (seven for P0.1.4/P0.1.5, eight with roofs),
## same palette, centre deadzone, angular hysteresis and ring drawing.
##
## V2 adds real offscreen-rendered thumbnails of every piece visual, a slow
## rotating 3D preview in the centre, subcategory grouping derived from the
## profile registry, variant badges and a discreet resource-cost placeholder.
## Each wedge still shows the currently previewed piece; mouse wheel cycles
## pieces inside the aimed category before confirming.

const Palette = preload("res://ui/inventory/inventory_theme.gd")
const Metadata = preload("res://ui/construction/construction_radial_metadata.gd")
const Thumbnails = preload("res://ui/construction/construction_radial_thumbnails.gd")
const Preview = preload("res://ui/construction/construction_radial_preview.gd")
const Glyph = preload("res://ui/construction/construction_radial_glyph.gd")

signal piece_selected(profile_id: String)
signal menu_closed

const SEGMENT_GAP := deg_to_rad(2.2)
const CENTER_DEADZONE_PIXELS := 14.0
const MAX_MOUSE_STEP := 28.0
const MAX_MOUSE_VECTOR := 400.0
const STICK_HYSTERESIS := deg_to_rad(6.0)
const CATEGORY_LABELS: Dictionary = {
	"foundations": "Fondations",
	"structure": "Structure",
	"walls": "Murs",
	"openings": "Ouvertures",
	"floors": "Planchers",
	"access": "Accès",
	"furniture": "Mobilier",
	"roofs": "Toits",
}
const OUTER_RADIUS_RATIO := 0.30
const INNER_RADIUS_RATIO := 0.47
const CENTER_DISC_RATIO := 0.84
const PREVIEW_SIZE_RATIO := 1.68
const PREVIEW_MIN_SIZE := 112.0
const PREVIEW_MAX_SIZE := 176.0
const MIN_OUTER_RADIUS := 120.0
const THUMBNAIL_RADIUS_RATIO := 0.14
const THUMBNAIL_MIN_RADIUS := 20.0
const THUMBNAIL_MAX_RADIUS := 34.0
const GLYPH_RADIUS_RATIO := 0.80
const BADGE_FONT_SIZE := 9
const BADGE_HEIGHT := 14.0
const BADGE_PADDING := 5.0
const FOOTER_SIDE_MARGIN := 70.0
const FOOTER_PANEL_MAX_WIDTH := 600.0
const FOOTER_PANEL_HEIGHT := 120.0
const FOOTER_BOTTOM_MARGIN := 6.0
const FOOTER_PANEL_BOTTOM_OFFSET := 8.0
const SEGMENT_LABEL_OUTSET := 30.0
const SEGMENT_LABEL_SAFE_MARGIN := 8.0
const SEGMENT_LABEL_SIZE := Vector2(104.0, 16.0)
const HINT_TEXT := "Souris : catégorie · Molette : pièce · Clic gauche : choisir · B / Échap : fermer"

var _catalog: ConstructionCatalog
var _thumbnails: Thumbnails
var _preview: Preview
var _categories: Array[Dictionary] = []
var _preview_positions: Array[int] = []
var _info_cache: Dictionary[String, Dictionary] = {}
var _segment_textures: Array[Texture2D] = []
var _segment_profiles: Array[Dictionary] = []
var _segment_infos: Array[Dictionary] = []
var _segment_profile_ids: Array[String] = []
var _center_texture: Texture2D
var _center_profile: Dictionary = {}
var _center_info: Dictionary = {}
var _open := false
var _target := -1
var _mouse_vector := Vector2.ZERO
var _center := Vector2.ZERO
var _outer_radius := 170.0
var _inner_radius := 78.0
var _icon_radius := 124.0
var _center_radius := 64.0
var _footer_rect := Rect2()
var _name_label: Label
var _category_label: Label
var _meta_label: Label
var _variant_label: Label
var _cost_label: Label
var _previous_label: Label
var _next_label: Label
var _hint_label: Label
var _footer: VBoxContainer
var _footer_style: StyleBoxFlat
var _segment_labels: Array[Label] = []
var _thumbnails_enabled := true
var _preview_enabled := true
var _preview_rotation_enabled := true
var _render_enabled := true
var _prewarm_enabled := true
var _updating_textures := false


func configure(catalog: ConstructionCatalog, options: Dictionary = {}) -> Error:
	if catalog == null:
		return ERR_INVALID_PARAMETER
	_catalog = catalog
	_categories.clear()
	_preview_positions.clear()
	_info_cache.clear()
	_read_options(options)
	_setup_thumbnails(options)
	_segment_profile_ids.clear()
	for category_id: String in ConstructionCatalog.ALL_CATEGORIES:
		var entries := catalog.profiles_in_category(category_id)
		if entries.is_empty():
			continue
		_categories.append({
			"id": category_id,
			"label": str(CATEGORY_LABELS.get(category_id, category_id.capitalize())),
			"entries": entries,
			"subcategories": _build_subcategories(entries),
		})
		_preview_positions.append(0)
	_build()
	_sync_segment_labels()
	_configure_preview()
	visible = false
	set_process(false)
	if not resized.is_connected(_layout):
		resized.connect(_layout)
	_layout.call_deferred()
	_refresh()
	return OK


func subcategories_for_category(category_id: String) -> Array[Dictionary]:
	for category: Dictionary in _categories:
		if str(category["id"]) == category_id:
			return (category["subcategories"] as Array).duplicate(true)
	return []


func open_menu(current_profile_id: String) -> void:
	if _categories.is_empty():
		return
	_open = true
	visible = true
	_target = 0
	for index in range(_categories.size()):
		var entries: Array = _categories[index]["entries"]
		var position := entries.find(current_profile_id)
		if position >= 0:
			_preview_positions[index] = position
			_target = index
	_mouse_vector = _direction_for(_target) * 40.0 if _target >= 0 else Vector2.ZERO
	if _preview != null and _preview_enabled:
		_preview.setup(_render_enabled, _preview_rotation_enabled)
		_preview.set_active(true)
	elif _preview != null:
		_preview.set_active(false)
	set_process(true)
	_layout()
	_refresh()
	if _prewarm_enabled and _thumbnails_enabled and _thumbnails != null:
		_thumbnails.prewarm_later(_catalog.ids())


func cancel_menu() -> void:
	if _open:
		_close()


func confirm_current() -> void:
	if not _open:
		return
	var profile_id := selected_profile_id()
	_close()
	if not profile_id.is_empty():
		piece_selected.emit(profile_id)


func is_open() -> bool:
	return _open


## Toggles the slow centre-preview rotation (option for tests and performance).
func set_preview_rotation_enabled(enabled: bool) -> void:
	_preview_rotation_enabled = enabled
	if _preview != null:
		_preview.set_rotation_enabled(enabled)


func is_preview_rotation_enabled() -> bool:
	return _preview_rotation_enabled


func preview_rotation_degrees() -> float:
	return _preview.rotation_angle_degrees() if _preview != null else 0.0


func preview_is_rendering() -> bool:
	return _preview != null and _preview.is_rendering()


func thumbnail_counters() -> Dictionary:
	if _thumbnails == null:
		return {}
	return _thumbnails.counters()


func pending_thumbnails() -> int:
	return _thumbnails.pending_count() if _thumbnails != null else 0


func thumbnail_cache_key(profile_id: String) -> String:
	if _catalog == null or _thumbnails == null or not _catalog.contains(profile_id):
		return ""
	return _thumbnails.cache_key(_catalog.profile(profile_id))


func thumbnail_cache_path(profile_id: String) -> String:
	if _catalog == null or _thumbnails == null or not _catalog.contains(profile_id):
		return ""
	return _thumbnails.cache_path(_catalog.profile(profile_id))


## Metadata of the selected piece plus its thumbnail state, for HUD and tests.
func selected_entry_info() -> Dictionary:
	var profile_id := selected_profile_id()
	if profile_id.is_empty() or _catalog == null:
		return {}
	var profile := _catalog.profile(profile_id)
	var info: Dictionary = _info_for(profile_id, profile).duplicate(true)
	info["thumbnail_state"] = _thumbnails.state(profile_id) if _thumbnails != null else Thumbnails.STATE_MISSING
	info["has_thumbnail"] = _thumbnails != null and _thumbnails.cached_texture(profile_id) != null
	return info


func handle_input(event: InputEvent) -> bool:
	if not _open:
		return false
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		_mouse_vector = (_mouse_vector + motion.relative.limit_length(MAX_MOUSE_STEP)) \
			.limit_length(MAX_MOUSE_VECTOR)
		if _update_target(_mouse_vector, false):
			_refresh()
		return true
	if event is InputEventMouseButton and event.pressed:
		var button := event as InputEventMouseButton
		match button.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				cycle_entry(1)
			MOUSE_BUTTON_WHEEL_DOWN:
				cycle_entry(-1)
			MOUSE_BUTTON_LEFT:
				confirm_current()
			MOUSE_BUTTON_RIGHT:
				cancel_menu()
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		match key.physical_keycode:
			KEY_ESCAPE, KEY_B:
				cancel_menu()
			KEY_ENTER, KEY_SPACE:
				confirm_current()
		return true
	return true


func cycle_entry(delta: int) -> void:
	if _target < 0 or _target >= _categories.size():
		return
	var entries: Array = _categories[_target]["entries"]
	if entries.is_empty():
		return
	_preview_positions[_target] = posmod(_preview_positions[_target] + delta, entries.size())
	_refresh()


func set_target_segment(index: int) -> void:
	if index < 0 or index >= _categories.size():
		return
	_target = index
	_refresh()


func select_category(category_id: String) -> bool:
	for index in range(_categories.size()):
		if str(_categories[index]["id"]) == category_id:
			_target = index
			_refresh()
			return true
	return false


func select_profile(profile_id: String) -> bool:
	for category_index in range(_categories.size()):
		var entries: Array = _categories[category_index]["entries"]
		var position := entries.find(profile_id)
		if position >= 0:
			_target = category_index
			_preview_positions[category_index] = position
			_refresh()
			return true
	return false


func selected_category_id() -> String:
	if _target < 0 or _target >= _categories.size():
		return ""
	return str(_categories[_target]["id"])


func selected_profile_id() -> String:
	if _target < 0 or _target >= _categories.size():
		return ""
	var entries: Array = _categories[_target]["entries"]
	if entries.is_empty():
		return ""
	return str(entries[clampi(_preview_positions[_target], 0, entries.size() - 1)])


func snapshot() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	_collect_snapshot(result)
	return result


func segment_labels() -> Array[Label]:
	return _segment_labels.duplicate()


func _read_options(options: Dictionary) -> void:
	_thumbnails_enabled = bool(options.get("thumbnails", true))
	_preview_enabled = bool(options.get("preview_3d", true))
	_preview_rotation_enabled = bool(options.get("preview_rotation", true))
	_render_enabled = bool(options.get("render_enabled", true))
	_prewarm_enabled = bool(options.get("prewarm", true))


func _setup_thumbnails(options: Dictionary) -> void:
	var cache_dir := str(options.get("cache_dir", Thumbnails.DEFAULT_CACHE_DIR))
	if _thumbnails != null:
		_thumbnails.thumbnail_ready.disconnect(_on_thumbnail_ready)
	_thumbnails = Thumbnails.new(_catalog, cache_dir, _render_enabled)
	_thumbnails.thumbnail_ready.connect(_on_thumbnail_ready)
	_segment_textures.clear()
	_center_texture = null


func _configure_preview() -> void:
	if _preview == null:
		return
	_preview.set_render_enabled(_render_enabled and _preview_enabled)
	_preview.set_rotation_enabled(_preview_rotation_enabled)
	if not _preview_enabled:
		_preview.clear_preview()
		_preview.set_active(false)


func _build_subcategories(entries: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var indexes: Dictionary[String, int] = {}
	for raw: Variant in entries:
		var profile := _catalog.profile(str(raw))
		var subcategory_id := Metadata.subcategory_id(profile)
		if not indexes.has(subcategory_id):
			indexes[subcategory_id] = result.size()
			result.append({
				"id": subcategory_id,
				"label": Metadata.subcategory_label(profile),
				"entries": [],
			})
		(result[indexes[subcategory_id]]["entries"] as Array).append(str(raw))
	return result


func _info_for(profile_id: String, profile: Dictionary = {}) -> Dictionary:
	if _info_cache.has(profile_id):
		return _info_cache[profile_id]
	var source := profile if not profile.is_empty() else _catalog.profile(profile_id)
	var info := Metadata.build_info(source)
	_info_cache[profile_id] = info
	return info


func _build() -> void:
	if _footer != null:
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_footer_style = Palette.surface(Color(Palette.SURFACE.r, Palette.SURFACE.g, Palette.SURFACE.b, 0.80),
		Color(Palette.BORDER.r, Palette.BORDER.g, Palette.BORDER.b, 0.75), 6, 1)
	_preview = Preview.new()
	_preview.name = "CenterPreview"
	add_child(_preview)
	_footer = VBoxContainer.new()
	_footer.name = "Footer"
	_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer.alignment = BoxContainer.ALIGNMENT_END
	_footer.add_theme_constant_override("separation", 1)
	add_child(_footer)
	_category_label = _make_footer_label(11, Palette.MUTED)
	_footer.add_child(_category_label)
	_name_label = _make_footer_label(17, Palette.TEXT)
	_footer.add_child(_name_label)
	_meta_label = _make_footer_label(11, Palette.MUTED)
	_footer.add_child(_meta_label)
	_variant_label = _make_footer_label(10, Palette.ACCENT)
	_footer.add_child(_variant_label)
	_cost_label = _make_footer_label(10, Palette.MUTED)
	_footer.add_child(_cost_label)
	var neighbours := HBoxContainer.new()
	neighbours.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer.add_child(neighbours)
	_previous_label = Label.new()
	_previous_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_previous_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_previous_label.add_theme_font_size_override("font_size", 10)
	_previous_label.add_theme_color_override("font_color", Palette.MUTED)
	neighbours.add_child(_previous_label)
	_next_label = Label.new()
	_next_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_next_label.add_theme_font_size_override("font_size", 10)
	_next_label.add_theme_color_override("font_color", Palette.MUTED)
	neighbours.add_child(_next_label)
	_hint_label = _make_footer_label(10, Palette.MUTED)
	_hint_label.text = HINT_TEXT
	_footer.add_child(_hint_label)


func _sync_segment_labels() -> void:
	while _segment_labels.size() > _categories.size():
		var extra: Label = _segment_labels.pop_back()
		extra.queue_free()
	while _segment_labels.size() < _categories.size():
		var segment_label := Label.new()
		segment_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		segment_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		segment_label.add_theme_font_size_override("font_size", 10)
		segment_label.add_theme_color_override("font_color", Palette.MUTED)
		segment_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(segment_label)
		_segment_labels.append(segment_label)


func _make_footer_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.clip_text = true
	return label


func _close() -> void:
	var was_open := _open
	_open = false
	visible = false
	_mouse_vector = Vector2.ZERO
	set_process(false)
	if _preview != null:
		_preview.set_active(false)
		_preview.clear_preview()
	if was_open:
		menu_closed.emit()


func _process(_delta: float) -> void:
	if not _open or _thumbnails == null:
		return
	_thumbnails.pump(self)


func _on_thumbnail_ready(profile_id: String) -> void:
	if not _open or _updating_textures:
		return
	var texture := _thumbnails.cached_texture(profile_id)
	for index in range(_segment_profile_ids.size()):
		if _segment_profile_ids[index] == profile_id:
			_segment_textures[index] = texture
	if selected_profile_id() == profile_id:
		_center_texture = texture
	queue_redraw()


func _update_target(vector: Vector2, stick: bool) -> bool:
	var threshold := CENTER_DEADZONE_PIXELS * 1.2 if stick else CENTER_DEADZONE_PIXELS
	var count := _categories.size()
	if count <= 0:
		return false
	var next := -1
	if vector.length() >= threshold:
		var angle := atan2(vector.x, -vector.y)
		next = posmod(int(round(angle / (TAU / float(count)))), count)
		if _target >= 0 and next != _target:
			var current_center := float(_target) * (TAU / float(count))
			var delta := wrapf(angle - current_center, -PI, PI)
			if absf(delta) < (TAU / float(count)) * 0.5 + STICK_HYSTERESIS:
				next = _target
	if next == _target:
		return false
	_target = next
	_refresh()
	return true


func _direction_for(index: int) -> Vector2:
	if index < 0:
		return Vector2.ZERO
	var count := maxi(1, _categories.size())
	var angle := float(index) * (TAU / float(count))
	return Vector2(sin(angle), -cos(angle))


func _refresh() -> void:
	if _target < 0 or _target >= _categories.size():
		_clear_current_display()
		if _open:
			_refresh_segment_textures()
		_refresh_segment_labels()
		queue_redraw()
		return
	var category: Dictionary = _categories[_target]
	var entries: Array = category["entries"]
	var count := entries.size()
	var category_label := str(category["label"])
	if count <= 0:
		_category_label.text = category_label
		_name_label.text = "Aucune pièce"
		_meta_label.text = ""
		_variant_label.text = ""
		_variant_label.visible = false
		_cost_label.text = ""
		_previous_label.text = ""
		_next_label.text = ""
		_center_profile = {}
		_center_info = {}
		_center_texture = null
		if _preview != null:
			_preview.clear_preview()
			_preview.visible = false
	else:
		var position := clampi(_preview_positions[_target], 0, count - 1)
		var profile_id := str(entries[position])
		var info := _info_for(profile_id)
		_category_label.text = _category_caption(category_label, str(info["subcategory_label"]), position + 1, count)
		_name_label.text = str(info["label"])
		var pitch := str(info["pitch"])
		_meta_label.text = str(info["dimensions"]) if pitch.is_empty() \
			else "%s · %s" % [str(info["dimensions"]), pitch]
		var badge := str(info["badge"])
		_variant_label.text = badge
		_variant_label.visible = not badge.is_empty()
		_cost_label.text = str(info["costs_text"])
		_previous_label.text = str(_info_for(str(entries[posmod(position - 1, count)]))["label"]) if count > 1 else ""
		_next_label.text = str(_info_for(str(entries[posmod(position + 1, count)]))["label"]) if count > 1 else ""
		_refresh_center(profile_id)
	if _open:
		_refresh_segment_textures()
	_refresh_segment_labels()
	queue_redraw()


func _category_caption(category_label: String, subcategory_label: String, position: int, count: int) -> String:
	var parts: Array[String] = [category_label]
	if not subcategory_label.is_empty() and subcategory_label != category_label:
		parts.append(subcategory_label)
	parts.append("%d/%d" % [position, count])
	return " · ".join(parts)


func _refresh_center(profile_id: String) -> void:
	_center_info = _info_for(profile_id)
	if _preview == null or not _preview_enabled:
		if _preview != null:
			_preview.visible = false
		return
	if not _open or not _preview.is_rendering():
		_preview.visible = false
		return
	_preview.show_profile(_catalog.profile(profile_id))
	_preview.visible = _preview.is_rendering()


func _clear_current_display() -> void:
	_category_label.text = ""
	_name_label.text = ""
	_meta_label.text = ""
	_variant_label.text = ""
	_variant_label.visible = false
	_cost_label.text = ""
	_previous_label.text = ""
	_next_label.text = ""
	if _preview != null:
		_preview.clear_preview()
		_preview.visible = false


func _refresh_segment_textures() -> void:
	var count := _categories.size()
	_segment_textures.resize(count)
	_segment_profiles.resize(count)
	_segment_infos.resize(count)
	_segment_profile_ids.resize(count)
	_updating_textures = true
	for index in range(count):
		var entries: Array = _categories[index]["entries"]
		if entries.is_empty():
			_segment_textures[index] = null
			_segment_profiles[index] = {}
			_segment_infos[index] = {}
			_segment_profile_ids[index] = ""
			continue
		var profile_id := str(entries[clampi(_preview_positions[index], 0, entries.size() - 1)])
		if _segment_profile_ids[index] == profile_id:
			continue
		var profile := _catalog.profile(profile_id)
		_segment_profile_ids[index] = profile_id
		_segment_profiles[index] = profile
		_segment_infos[index] = _info_for(profile_id, profile)
		_segment_textures[index] = _thumbnail_for(profile_id, profile)
	_center_texture = _segment_textures[_target] if _target >= 0 and _target < count else null
	_center_profile = _segment_profiles[_target] if _target >= 0 and _target < count else {}
	_updating_textures = false


func _thumbnail_for(profile_id: String, profile: Dictionary) -> Texture2D:
	if not _thumbnails_enabled or _thumbnails == null:
		return null
	return _thumbnails.request(profile_id, profile)


func _refresh_segment_labels() -> void:
	for index in range(_segment_labels.size()):
		var label := _segment_labels[index]
		if index >= _categories.size():
			label.text = ""
			continue
		label.text = str(_categories[index]["label"])
		label.add_theme_color_override("font_color",
			Palette.ACCENT if index == _target else Palette.MUTED)


func _layout() -> void:
	var viewport_size := get_viewport_rect().size if is_inside_tree() else Vector2(1280.0, 720.0)
	if size.x <= 0.0 or size.y <= 0.0:
		size = viewport_size
	var footer_total := FOOTER_PANEL_HEIGHT + FOOTER_BOTTOM_MARGIN + 2.0
	_center = Vector2(size.x * 0.5, (size.y - footer_total) * 0.5)
	var extent := minf(size.x, size.y)
	var available_radius := (size.y - footer_total) * 0.5 - SEGMENT_LABEL_OUTSET - SEGMENT_LABEL_SAFE_MARGIN
	_outer_radius = minf(maxf(MIN_OUTER_RADIUS, extent * OUTER_RADIUS_RATIO),
		maxf(MIN_OUTER_RADIUS, available_radius))
	_inner_radius = _outer_radius * INNER_RADIUS_RATIO
	_icon_radius = (_outer_radius + _inner_radius) * 0.5
	_center_radius = _inner_radius * CENTER_DISC_RATIO
	pivot_offset = _center
	if _preview != null:
		var preview_size := clampf(_center_radius * PREVIEW_SIZE_RATIO, PREVIEW_MIN_SIZE, PREVIEW_MAX_SIZE)
		_preview.size = Vector2(preview_size, preview_size)
		_preview.position = _center - _preview.size * 0.5 + Vector2(0.0, 2.0)
	_footer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_footer.offset_left = FOOTER_SIDE_MARGIN
	_footer.offset_right = -FOOTER_SIDE_MARGIN
	_footer.offset_top = -footer_total
	_footer.offset_bottom = -FOOTER_PANEL_BOTTOM_OFFSET
	_footer_rect = Rect2(
		maxf(16.0, size.x * 0.5 - FOOTER_PANEL_MAX_WIDTH * 0.5),
		size.y - FOOTER_PANEL_HEIGHT - FOOTER_PANEL_BOTTOM_OFFSET,
		minf(FOOTER_PANEL_MAX_WIDTH, size.x - 32.0),
		FOOTER_PANEL_HEIGHT)
	for index in range(_segment_labels.size()):
		var label := _segment_labels[index]
		label.size = SEGMENT_LABEL_SIZE
		var direction := _direction_for(index)
		label.position = _center + direction * (_outer_radius + SEGMENT_LABEL_OUTSET) - label.size * 0.5
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _open:
		_close()


func _draw() -> void:
	if not _open or _categories.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.016, 0.028, 0.034, 0.50))
	if _target >= 0 and _footer_rect.size.x > 0.0:
		draw_style_box(_footer_style, _footer_rect)
	var count := _categories.size()
	var segment_angle := TAU / float(count)
	for index in range(count):
		var start := -PI * 0.5 + float(index) * segment_angle \
			- segment_angle * 0.5 + SEGMENT_GAP
		var end := start + segment_angle - SEGMENT_GAP * 2.0
		var fill := Color(Palette.SURFACE.r, Palette.SURFACE.g, Palette.SURFACE.b, 0.46)
		if index == _target:
			fill = Color(Palette.ACCENT.r, Palette.ACCENT.g, Palette.ACCENT.b, 0.24)
		_draw_wedge(start, end, fill)
		if index == _target:
			draw_arc(_center, _outer_radius - 1.0, start, end, 18, Palette.ACCENT, 3.0)
		_draw_segment_preview(index, count)
	draw_circle(_center, _center_radius,
		Color(Palette.SURFACE_ACTIVE.r, Palette.SURFACE_ACTIVE.g,
			Palette.SURFACE_ACTIVE.b, 0.86))
	draw_arc(_center, _center_radius, 0.0, TAU, 48, Palette.BORDER, 1.0)
	if _target >= 0 and not (_preview != null and _preview.is_rendering()):
		_draw_center_fallback()


func _draw_center_fallback() -> void:
	if _center_texture != null:
		var side := _center_radius * 1.52
		draw_texture_rect(_center_texture,
			Rect2(_center - Vector2(side, side) * 0.5, Vector2(side, side)), false)
	elif not _center_profile.is_empty():
		_draw_piece_glyph(_center, _center_radius * 0.55, _center_profile, Palette.TEXT)


func _draw_segment_preview(index: int, count: int) -> void:
	if index >= _segment_infos.size() or (_segment_infos[index] as Dictionary).is_empty():
		return
	var info: Dictionary = _segment_infos[index]
	var angle := -PI * 0.5 + float(index) * (TAU / float(count))
	var icon_center := _center + Vector2(cos(angle), sin(angle)) * _icon_radius
	var selected := index == _target
	var color := Palette.ACCENT if selected else Palette.TEXT
	var radius := clampf(_outer_radius * THUMBNAIL_RADIUS_RATIO, THUMBNAIL_MIN_RADIUS, THUMBNAIL_MAX_RADIUS)
	draw_circle(icon_center, radius + 4.0, Color(0.024, 0.043, 0.051, 0.58))
	if selected:
		draw_arc(icon_center, radius + 4.0, 0.0, TAU, 32,
			Color(Palette.ACCENT.r, Palette.ACCENT.g, Palette.ACCENT.b, 0.85), 1.6)
	var texture: Texture2D = _segment_textures[index] if index < _segment_textures.size() else null
	if texture != null:
		draw_texture_rect(texture,
			Rect2(icon_center - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0)),
			false, Color(1.0, 1.0, 1.0, 1.0 if selected else 0.92))
	else:
		var profile: Dictionary = _segment_profiles[index] if index < _segment_profiles.size() else {}
		_draw_piece_glyph(icon_center, radius * GLYPH_RADIUS_RATIO, profile, color)
	_draw_variant_badge(icon_center + Vector2(0.0, radius + 2.0), str(info.get("badge", "")), selected)


func _draw_variant_badge(center: Vector2, text: String, selected: bool) -> void:
	if text.is_empty():
		return
	var font := ThemeDB.fallback_font
	if font == null:
		return
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, BADGE_FONT_SIZE)
	var pill := Rect2(center - Vector2(text_size.x * 0.5 + BADGE_PADDING, BADGE_HEIGHT * 0.5),
		Vector2(text_size.x + BADGE_PADDING * 2.0, BADGE_HEIGHT))
	draw_rect(pill, Color(Palette.SURFACE.r, Palette.SURFACE.g, Palette.SURFACE.b, 0.92), true)
	draw_rect(pill, Palette.ACCENT if selected else Palette.BORDER, false, 1.0)
	var baseline := center.y + (font.get_ascent(BADGE_FONT_SIZE) - font.get_descent(BADGE_FONT_SIZE)) * 0.5
	draw_string(font, Vector2(pill.position.x + BADGE_PADDING, baseline), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, BADGE_FONT_SIZE, Palette.ACCENT if selected else Palette.TEXT)


func _collect_snapshot(result: Array[Dictionary]) -> void:
	for category_index in range(_categories.size()):
		var category: Dictionary = _categories[category_index]
		var selected := ""
		var entries: Array = category["entries"]
		if not entries.is_empty():
			selected = str(entries[clampi(_preview_positions[category_index], 0, entries.size() - 1)])
		result.append({
			"id": str(category["id"]),
			"label": str(category["label"]),
			"entries": entries.duplicate(),
			"selected_profile_id": selected,
			"subcategories": (category["subcategories"] as Array).duplicate(true),
		})


func _draw_piece_glyph(center: Vector2, radius: float, profile: Dictionary, color: Color) -> void:
	Glyph.draw_piece_glyph(self, center, radius, profile, color)

func _draw_wedge(start: float, end: float, color: Color) -> void:
	var points := PackedVector2Array()
	var steps := 12
	for step in range(steps + 1):
		var angle := lerpf(start, end, float(step) / float(steps))
		points.append(_center + Vector2(cos(angle), sin(angle)) * _outer_radius)
	for step in range(steps + 1):
		var angle := lerpf(end, start, float(step) / float(steps))
		points.append(_center + Vector2(cos(angle), sin(angle)) * _inner_radius)
	draw_colored_polygon(points, color)
