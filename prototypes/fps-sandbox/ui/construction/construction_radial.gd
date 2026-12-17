class_name ConstructionRadial
extends Control

## Construction variant of the existing inventory radial: one wedge per
## non-empty catalog category (seven for P0.1.4/P0.1.5, eight with roofs),
## same palette, centre deadzone, angular hysteresis and ring drawing.
## Each wedge shows a code-drawn preview of its currently previewed piece;
## mouse wheel cycles pieces inside the aimed category before confirming.

const Palette = preload("res://ui/inventory/inventory_theme.gd")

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

var _catalog: ConstructionCatalog
var _categories: Array[Dictionary] = []
var _preview: Array[int] = []
var _open := false
var _target := -1
var _mouse_vector := Vector2.ZERO
var _center := Vector2.ZERO
var _outer_radius := 170.0
var _inner_radius := 78.0
var _icon_radius := 124.0
var _center_label: Label
var _name_label: Label
var _category_label: Label
var _previous_label: Label
var _next_label: Label
var _hint_label: Label
var _footer: VBoxContainer
var _segment_labels: Array[Label] = []


func configure(catalog: ConstructionCatalog) -> Error:
	if catalog == null:
		return ERR_INVALID_PARAMETER
	_catalog = catalog
	_categories.clear()
	_preview.clear()
	for category_id: String in ConstructionCatalog.ALL_CATEGORIES:
		var entries := catalog.profiles_in_category(category_id)
		if entries.is_empty():
			continue
		_categories.append({
			"id": category_id,
			"label": str(CATEGORY_LABELS.get(category_id, category_id.capitalize())),
			"entries": entries,
		})
		_preview.append(0)
	_build()
	_refresh_segment_labels()
	visible = false
	set_process(false)
	resized.connect(_layout)
	_layout.call_deferred()
	return OK


func _build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center_label = Label.new()
	_center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_center_label.add_theme_color_override("font_color", Palette.TEXT)
	_center_label.add_theme_font_size_override("font_size", 13)
	_center_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center_label)
	_footer = VBoxContainer.new()
	_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer.add_theme_constant_override("separation", 2)
	add_child(_footer)
	_category_label = Label.new()
	_category_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_category_label.add_theme_font_size_override("font_size", 11)
	_category_label.add_theme_color_override("font_color", Palette.MUTED)
	_footer.add_child(_category_label)
	_name_label = Label.new()
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_size_override("font_size", 18)
	_name_label.add_theme_color_override("font_color", Palette.TEXT)
	_footer.add_child(_name_label)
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
	_hint_label = Label.new()
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override("font_size", 10)
	_hint_label.add_theme_color_override("font_color", Palette.MUTED)
	_hint_label.text = "Souris : catégorie · Molette : pièce · Clic gauche : choisir · B / Échap : fermer"
	_footer.add_child(_hint_label)
	for index in range(_categories.size()):
		var segment_label := Label.new()
		segment_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		segment_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		segment_label.add_theme_font_size_override("font_size", 10)
		segment_label.add_theme_color_override("font_color", Palette.MUTED)
		segment_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(segment_label)
		_segment_labels.append(segment_label)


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
			_preview[index] = position
			_target = index
	_mouse_vector = _direction_for(_target) * 40.0 if _target >= 0 else Vector2.ZERO
	_layout()
	_refresh()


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
	_preview[_target] = posmod(_preview[_target] + delta, entries.size())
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
			_preview[category_index] = position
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
	return str(entries[clampi(_preview[_target], 0, entries.size() - 1)])


func snapshot() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	_collect_snapshot(result)
	return result


func segment_labels() -> Array[Label]:
	return _segment_labels.duplicate()


func _collect_snapshot(result: Array[Dictionary]) -> void:
	for category_index in range(_categories.size()):
		var category: Dictionary = _categories[category_index]
		var selected := ""
		var entries: Array = category["entries"]
		if not entries.is_empty():
			selected = str(entries[clampi(_preview[category_index], 0, entries.size() - 1)])
		result.append({
			"id": str(category["id"]),
			"label": str(category["label"]),
			"entries": entries.duplicate(),
			"selected_profile_id": selected,
		})


func _close() -> void:
	var was_open := _open
	_open = false
	visible = false
	_mouse_vector = Vector2.ZERO
	if was_open:
		menu_closed.emit()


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
		_center_label.text = ""
		_name_label.text = ""
		_category_label.text = ""
		_previous_label.text = ""
		_next_label.text = ""
		_refresh_segment_labels()
		queue_redraw()
		return
	var category: Dictionary = _categories[_target]
	var entries: Array = category["entries"]
	var count := entries.size()
	var position := 0 if count <= 0 else clampi(_preview[_target], 0, count - 1)
	if count <= 0:
		_center_label.text = "%s\n—" % str(category["label"])
		_category_label.text = ""
		_name_label.text = "Aucune pièce"
		_previous_label.text = ""
		_next_label.text = ""
	else:
		_center_label.text = "%s\n%d/%d" % [str(category["label"]), position + 1, count]
		_category_label.text = str(category["label"])
		var profile := _catalog.profile(str(entries[position]))
		_name_label.text = str(profile.get("display_name", entries[position]))
		_previous_label.text = str(_catalog.profile(str(entries[posmod(position - 1, count)])).get("display_name", "")) if count > 1 else ""
		_next_label.text = str(_catalog.profile(str(entries[posmod(position + 1, count)])).get("display_name", "")) if count > 1 else ""
	_refresh_segment_labels()
	queue_redraw()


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
	_center = size * 0.5
	var extent := minf(size.x, size.y)
	_outer_radius = maxf(120.0, extent * 0.33)
	_inner_radius = _outer_radius * 0.46
	_icon_radius = (_outer_radius + _inner_radius) * 0.5
	pivot_offset = _center
	_center_label.size = Vector2(_inner_radius * 1.5, _inner_radius * 1.2)
	_center_label.position = _center - _center_label.size * 0.5
	_center_label.add_theme_font_size_override("font_size",
		int(clampf(_inner_radius * 0.20, 11.0, 17.0)))
	_footer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_footer.offset_left = 70
	_footer.offset_right = -70
	_footer.offset_top = -116
	_footer.offset_bottom = -18
	for index in range(_segment_labels.size()):
		var label := _segment_labels[index]
		label.size = Vector2(104.0, 16.0)
		var direction := _direction_for(index)
		label.position = _center + direction * (_outer_radius - 12.0) - label.size * 0.5
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _open:
		_close()


func _draw() -> void:
	if not _open or _categories.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.016, 0.028, 0.034, 0.50))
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
	draw_circle(_center, _inner_radius * 0.82,
		Color(Palette.SURFACE_ACTIVE.r, Palette.SURFACE_ACTIVE.g,
			Palette.SURFACE_ACTIVE.b, 0.72))
	draw_arc(_center, _inner_radius * 0.82, 0.0, TAU, 40, Palette.BORDER, 1.0)


func _draw_segment_preview(index: int, count: int) -> void:
	var entries: Array = _categories[index]["entries"]
	if entries.is_empty():
		return
	var position := clampi(_preview[index], 0, entries.size() - 1)
	var profile := _catalog.profile(str(entries[position]))
	var angle := -PI * 0.5 + float(index) * (TAU / float(count))
	var icon_center := _center + Vector2(cos(angle), sin(angle)) * _icon_radius
	var color := Palette.ACCENT if index == _target else Palette.TEXT
	var radius := clampf(_outer_radius * 0.17, 20.0, 34.0)
	_draw_piece_glyph(icon_center, radius, profile, color)


func _draw_piece_glyph(center: Vector2, radius: float, profile: Dictionary, color: Color) -> void:
	var role := str(profile.get("role", ""))
	var size := ConstructionPieceFactory.profile_size(profile)
	var line_color := Color(color.r, color.g, color.b, 0.92)
	var fill_color := Color(color.r, color.g, color.b, 0.24)
	match role:
		"foundation":
			var slab := Rect2(center - Vector2(radius * 0.9, radius * 0.18),
				Vector2(radius * 1.8, radius * 0.36))
			draw_rect(slab, fill_color, true)
			draw_rect(slab, line_color, false, 2.0)
			draw_line(center + Vector2(-radius * 0.55, radius * 0.3),
				center + Vector2(-radius * 0.55, radius * 0.72), line_color, 2.0)
			draw_line(center + Vector2(radius * 0.55, radius * 0.3),
				center + Vector2(radius * 0.55, radius * 0.72), line_color, 2.0)
		"floor", "small_floor":
			var width_scale := 0.62 if role == "small_floor" else 0.95
			var points := PackedVector2Array([
				center + Vector2(-radius * width_scale, -radius * 0.12),
				center + Vector2(radius * width_scale, -radius * 0.34),
				center + Vector2(radius * width_scale, radius * 0.22),
				center + Vector2(-radius * width_scale, radius * 0.44),
			])
			draw_colored_polygon(points, fill_color)
			draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]),
				line_color, 2.0)
			for plank in range(1, 4):
				var t := float(plank) / 4.0
				draw_line(points[0].lerp(points[3], t), points[1].lerp(points[2], t),
					Color(line_color.r, line_color.g, line_color.b, 0.55), 1.0)
		"wall", "half_wall":
			var width_scale := 0.55 if role == "half_wall" else 0.85
			var panel := Rect2(center - Vector2(radius * width_scale, radius * 0.62),
				Vector2(radius * width_scale * 2.0, radius * 1.24))
			draw_rect(panel, fill_color, true)
			draw_rect(panel, line_color, false, 2.0)
			for row in range(1, 4):
				var y := panel.position.y + panel.size.y * float(row) / 4.0
				draw_line(Vector2(panel.position.x + 2.0, y),
					Vector2(panel.end.x - 2.0, y),
					Color(line_color.r, line_color.g, line_color.b, 0.55), 1.0)
		"door_frame":
			var half := radius * 0.72
			var side := radius * 0.30
			var top := radius * 0.30
			var left := Rect2(center + Vector2(-half, -radius * 0.7), Vector2(side, radius * 1.4))
			var right := Rect2(center + Vector2(half - side, -radius * 0.7), Vector2(side, radius * 1.4))
			var lintel := Rect2(center + Vector2(-half, -radius * 0.7), Vector2(half * 2.0, top))
			for piece: Rect2 in [left, right, lintel]:
				draw_rect(piece, fill_color, true)
				draw_rect(piece, line_color, false, 2.0)
		"window_wall":
			var half := radius * 0.78
			var full := Rect2(center + Vector2(-half, -radius * 0.72), Vector2(half * 2.0, radius * 1.44))
			var clear := Rect2(center + Vector2(-radius * 0.36, -radius * 0.26),
				Vector2(radius * 0.72, radius * 0.58))
			draw_rect(Rect2(full.position, Vector2(full.size.x, clear.position.y - full.position.y)),
				fill_color, true)
			draw_rect(Rect2(Vector2(full.position.x, clear.end.y),
				Vector2(full.size.x, full.end.y - clear.end.y)), fill_color, true)
			draw_rect(Rect2(full.position, Vector2(clear.position.x - full.position.x, full.size.y)),
				fill_color, true)
			draw_rect(Rect2(Vector2(clear.end.x, full.position.y),
				Vector2(full.end.x - clear.end.x, full.size.y)), fill_color, true)
			draw_rect(full, line_color, false, 2.0)
			draw_rect(clear, Palette.WARN, false, 2.0)
		"post":
			var post_rect := Rect2(center - Vector2(radius * 0.24, radius * 0.72),
				Vector2(radius * 0.48, radius * 1.44))
			draw_rect(post_rect, fill_color, true)
			draw_rect(post_rect, line_color, false, 2.0)
			draw_line(center + Vector2(0.0, -radius * 0.55),
				center + Vector2(0.0, radius * 0.55),
				Color(line_color.r, line_color.g, line_color.b, 0.5), 1.0)
		"beam":
			var length_scale := clampf(size.x / 2.0, 0.55, 1.0)
			var beam_rect := Rect2(center - Vector2(radius * 0.9 * length_scale, radius * 0.22),
				Vector2(radius * 1.8 * length_scale, radius * 0.44))
			draw_rect(beam_rect, fill_color, true)
			draw_rect(beam_rect, line_color, false, 2.0)
			draw_line(center + Vector2(-radius * 0.55 * length_scale, 0.0),
				center + Vector2(radius * 0.55 * length_scale, 0.0),
				Color(line_color.r, line_color.g, line_color.b, 0.5), 1.0)
		"stair":
			var points := PackedVector2Array()
			var steps := 4
			var run := radius * 1.7 / float(steps)
			var rise := radius * 1.25 / float(steps)
			var origin := center + Vector2(-radius * 0.85, radius * 0.62)
			points.append(origin)
			for step in range(steps):
				var x := origin.x + float(step + 1) * run
				var y_before := origin.y - float(step) * rise
				var y_after := origin.y - float(step + 1) * rise
				points.append(Vector2(x, y_before))
				points.append(Vector2(x, y_after))
			points.append(Vector2(origin.x + radius * 1.7, origin.y))
			points.append(origin)
			draw_polyline(points, line_color, 2.0)
			var fill_points := PackedVector2Array(points)
			draw_colored_polygon(fill_points, fill_color)
		"workbench":
			var table := Rect2(center - Vector2(radius * 0.82, radius * 0.28),
				Vector2(radius * 1.64, radius * 0.28))
			draw_rect(table, fill_color, true)
			draw_rect(table, line_color, false, 2.0)
			draw_line(center + Vector2(-radius * 0.58, 0.0),
				center + Vector2(-radius * 0.58, radius * 0.7), line_color, 2.0)
			draw_line(center + Vector2(radius * 0.58, 0.0),
				center + Vector2(radius * 0.58, radius * 0.7), line_color, 2.0)
			draw_line(center + Vector2(-radius * 0.58, radius * 0.38),
				center + Vector2(radius * 0.58, radius * 0.38), line_color, 1.5)
		"roof_slope", "roof_overhang":
			var run_scale := 0.95 if role == "roof_slope" else 0.55
			var slope_points := PackedVector2Array([
				center + Vector2(-radius * 0.95, radius * 0.18),
				center + Vector2(radius * run_scale, -radius * 0.58),
				center + Vector2(radius * run_scale, -radius * 0.26),
				center + Vector2(-radius * 0.95, radius * 0.5),
			])
			draw_colored_polygon(slope_points, fill_color)
			draw_polyline(PackedVector2Array([slope_points[0], slope_points[1],
				slope_points[2], slope_points[3], slope_points[0]]), line_color, 2.0)
		"roof_ridge":
			var ridge_points := PackedVector2Array([
				center + Vector2(-radius * 0.95, radius * 0.28),
				center + Vector2(0.0, -radius * 0.42),
				center + Vector2(radius * 0.95, radius * 0.28),
				center + Vector2(radius * 0.95, radius * 0.58),
				center + Vector2(0.0, -radius * 0.12),
				center + Vector2(-radius * 0.95, radius * 0.58),
			])
			draw_colored_polygon(ridge_points, fill_color)
			draw_polyline(PackedVector2Array([ridge_points[0], ridge_points[1],
				ridge_points[2], ridge_points[3], ridge_points[4], ridge_points[5],
				ridge_points[0]]), line_color, 2.0)
		"roof_gable":
			var gable_points := PackedVector2Array([
				center + Vector2(-radius * 0.9, radius * 0.62),
				center + Vector2(radius * 0.9, radius * 0.62),
				center + Vector2(0.0, -radius * 0.68),
			])
			draw_colored_polygon(gable_points, fill_color)
			draw_polyline(PackedVector2Array([gable_points[0], gable_points[1],
				gable_points[2], gable_points[0]]), line_color, 2.0)
		"roof_rafter":
			var rafter_a := center + Vector2(-radius * 0.9, radius * 0.45)
			var rafter_b := center + Vector2(radius * 0.9, -radius * 0.5)
			draw_line(rafter_a, rafter_b, line_color, 5.0)
			draw_line(rafter_a + Vector2(0.0, radius * 0.16), rafter_b + Vector2(0.0, radius * 0.16),
				Color(line_color.r, line_color.g, line_color.b, 0.55), 2.0)
		"roof_ridge_beam":
			var ridge_beam := Rect2(center - Vector2(radius * 0.95, radius * 0.22),
				Vector2(radius * 1.9, radius * 0.44))
			draw_rect(ridge_beam, fill_color, true)
			draw_rect(ridge_beam, line_color, false, 2.0)
		_:
			draw_rect(Rect2(center - Vector2(radius * 0.6, radius * 0.6),
				Vector2(radius * 1.2, radius * 1.2)), line_color, false, 2.0)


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
