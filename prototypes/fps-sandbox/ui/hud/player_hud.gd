class_name PlayerHud
extends CanvasLayer

## Presentation only. Duel health is read from the authoritative replica.
## Endurance reads the local movement budget; armor has a presentation-only input.

const COMPASS := preload("res://ui/hud/hud_compass.gd")
const MINIMAP := preload("res://ui/hud/hud_minimap.gd")
const HUD_MODEL := preload("res://systems/settings/hud_preferences.gd")
const MARGIN := 24.0
const MAX_SIDE_WIDTH := 264.0
const MAX_STAMINA_WIDTH := 300.0
const ACCENT := Color("#b6af93")
const IVORY := Color("#d6d2c4")
const TITANIUM := Color("#929da2")
const WARNING := Color("#e4a29a")
const LAB_HEALTH_REFERENCE := 100.0

var weapon: GunplayWeapon
var duel: ArenaDuelState
var player: FpsController
var observer_mode := false
var preview_mode := false
var map_world: Node
## Optional training-only text in the existing customizable notice element.
var training_notice := ""

var _hud_theme: Theme
var _root: Control
var _health_panel: PanelContainer
var _armor_panel: PanelContainer
var _map_panel: PanelContainer
var _notice_panel: PanelContainer
var _hints_panel: PanelContainer
var _hints: Label
var _loadout_panel: PanelContainer
var _slot_labels: Array[Label] = []
var _slot_keys: Array[String] = []
var _minimap: Control
var _elements: Dictionary[String, Control] = {}
var _profile := HUD_MODEL.defaults()
var _layout_pending := false
var _stamina_panel: PanelContainer
var _weapon_panel: PanelContainer
var _compass_panel: PanelContainer
var _compass: Control
var _weapon_name: Label
var _ammo: Label
var _reload: ProgressBar
var _health: ProgressBar
var _health_label: Label
var _armor: ProgressBar
var _armor_label: Label
var _stamina: ProgressBar
var _stamina_label: Label
var _score: Label
var _notice: Label
var _preferences: PlayerPreferences
var _armor_sample := Vector2(0, 0)


func _ready() -> void:
	layer = 5
	process_priority = 10
	_hud_theme = load("res://ui/design_system/ostravon_theme.tres") as Theme
	if not is_instance_valid(player) and is_instance_valid(weapon):
		player = weapon.player
	_root = Control.new()
	_root.name = "HudRoot"
	_root.theme = _hud_theme
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_vitals()
	_build_stamina()
	_build_weapon()
	_build_loadout()
	_build_compass()
	_build_minimap()
	_notice_panel = _panel("Notice")
	_notice = _label(_notice_panel, 20, HORIZONTAL_ALIGNMENT_CENTER)
	_notice.name = "SessionNotice"
	_hints_panel = _panel("Hints")
	_hints = _label(_hints_panel, 12, HORIZONTAL_ALIGNMENT_CENTER)
	_hints.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hints.custom_minimum_size.y = 36
	_update_hints()
	_elements = {"health": _health_panel, "armor": _armor_panel,
		"stamina": _stamina_panel, "weapon": _weapon_panel, "compass": _compass_panel,
		"minimap": _map_panel, "notice": _notice_panel, "hints": _hints_panel, "loadout": _loadout_panel}
	for element: Control in _elements.values():
		element.minimum_size_changed.connect(_schedule_layout)
	_root.resized.connect(_schedule_layout)
	_preferences = get_node_or_null("/root/Preferences") as PlayerPreferences
	if _preferences != null:
		_preferences.changed.connect(_on_preferences_changed)
		apply_hud_profile(_preferences.hud_profile())
	else:
		apply_hud_profile(_profile)
	if preview_mode:
		_present_preview()
		set_process(false)
	else:
		refresh_minimap_geometry.call_deferred()
		_refresh()
	_schedule_layout()


func _build_vitals() -> void:
	_health_panel = _panel("Vitals")
	var column := _column(_health_panel)
	_health_label = _meter_header(column, "VIE")
	_health = _bar(column, IVORY, 7)
	_score = _label(column, 11, HORIZONTAL_ALIGNMENT_LEFT)
	_armor_panel = _panel("Armor")
	var armor_column := _column(_armor_panel)
	_armor_label = _meter_header(armor_column, "PROTECTION")
	_armor = _bar(armor_column, TITANIUM, 5)


func _build_stamina() -> void:
	_stamina_panel = _panel("Stamina")
	var column := _column(_stamina_panel)
	_stamina_label = _meter_header(column, "ENDURANCE")
	_stamina = _bar(column, ACCENT, 5)


func _build_weapon() -> void:
	_weapon_panel = _panel("Weapon")
	var column := _column(_weapon_panel)
	column.alignment = BoxContainer.ALIGNMENT_END
	_weapon_name = _label(column, 14, HORIZONTAL_ALIGNMENT_RIGHT)
	_ammo = _label(column, 30, HORIZONTAL_ALIGNMENT_RIGHT)
	_reload = _bar(column, ACCENT, 4)
	_reload.hide()


func _build_loadout() -> void:
	_loadout_panel = _panel("Loadout")
	var column := _column(_loadout_panel)
	for index in 3:
		var label := _label(column, 12, HORIZONTAL_ALIGNMENT_RIGHT)
		_slot_labels.append(label)
	_update_slot_keys()


func _update_slot_keys() -> void:
	_slot_keys.clear()
	for action: StringName in [&"weapon_slot_1", &"weapon_slot_2", &"weapon_slot_3"]:
		_slot_keys.append(InputBindings.key_label(action))


func _present_loadout() -> void:
	if not _loadout_panel.visible:
		return
	var valid := is_instance_valid(weapon)
	for index in _slot_labels.size():
		var label := _slot_labels[index]
		label.visible = valid and (index != GunplayWeapon.Slot.SNIPER or weapon.arena_sniper)
		if label.visible:
			var selected := weapon.equipped and index == weapon.current_slot
			label.text = "%s %s  %s" % ["●" if selected else " ", _slot_keys[index],
				weapon.config_for(index as GunplayWeapon.Slot).display_name]
			label.modulate = Color.WHITE if selected else TITANIUM


func _build_compass() -> void:
	_compass_panel = _panel("Compass")
	_compass = COMPASS.new()
	_compass.custom_minimum_size.y = 64
	_compass_panel.add_child(_compass)


func _build_minimap() -> void:
	_map_panel = _panel("Minimap")
	_minimap = MINIMAP.new()
	_minimap.custom_minimum_size = Vector2(160, 160)
	_map_panel.add_child(_minimap)


func refresh_minimap_geometry() -> void:
	if is_instance_valid(_minimap) and not preview_mode:
		_minimap.rebuild(map_world if is_instance_valid(map_world) else null)


func _on_preferences_changed(section: StringName, key: StringName) -> void:
	if section == PlayerPreferences.HUD_SECTION and key == &"active":
		apply_hud_profile(_preferences.hud_profile())
	elif section == &"controls" or section == &"gamepad":
		_update_hints()
		_update_slot_keys()


func _update_hints() -> void:
	if observer_mode:
		_hints.text = "Laboratoire d’observation"
		return
	_hints.text = InputBindings.format_prompt("{move_forward} Avancer · {sprint} Sprint · {jump} Saut · {reload} Recharger\n{toggle_character_view} Caméra · {pause} Menu · {gunplay_statistics} Diagnostic")


func apply_hud_profile(profile: Dictionary) -> void:
	_profile = HUD_MODEL.sanitize(profile)
	_root.visible = _profile["enabled"]
	for key: String in _elements:
		var element := _elements[key]
		var settings: Dictionary = _profile["elements"][key]
		element.visible = settings["visible"]
		element.modulate.a = _profile["opacity"] * settings["opacity"]
	_minimap.configure(_profile["map_range"], _profile["map_rotate"], _profile["map_shape"], _profile["map_background"])
	_schedule_layout()


func _schedule_layout() -> void:
	if not _layout_pending:
		_layout_pending = true
		_layout.call_deferred()


func _layout() -> void:
	_layout_pending = false
	var bounds := _root.size
	if bounds.x <= 0.0 or bounds.y <= 0.0:
		return
	var margin := minf(MARGIN, bounds.x * 0.025)
	var usable := maxf(0.0, bounds.x - margin * 2.0 - 20.0)
	var side := minf(MAX_SIDE_WIDTH, usable / 3.0)
	var middle := minf(MAX_STAMINA_WIDTH, maxf(0.0, usable - side * 2.0))
	var widths := {"health": side, "armor": side, "stamina": middle, "weapon": side,
		"compass": minf(440.0, bounds.x - margin * 2.0), "minimap": MINIMAP.preferred_size(_profile["map_shape"]), "notice": 0.0, "hints": minf(460.0, usable), "loadout": side}
	for key: String in _elements:
		_place_element(_elements[key], _profile["elements"][key], widths[key], bounds, margin)
	# Keep the captured default arrangement from overlapping on shorter screens.
	var health: Dictionary = _profile["elements"]["health"]
	var armor: Dictionary = _profile["elements"]["armor"]
	var defaults: Dictionary = HUD_MODEL.defaults()["elements"]
	if health["x"] == defaults["health"]["x"] and is_equal_approx(health["y"], defaults["health"]["y"]) and armor["x"] == defaults["armor"]["x"] and armor["y"] == defaults["armor"]["y"] and _armor_panel.visible:
		_health_panel.position.y = minf(_health_panel.position.y, maxf(margin, _armor_panel.position.y -
			_health_panel.size.y * _health_panel.scale.y - 7.0))


func _place_element(element: Control, settings: Dictionary, width: float,
		bounds: Vector2, margin: float) -> void:
	var minimum := element.get_combined_minimum_size()
	element.size = Vector2(maxf(width, minimum.x), minimum.y)
	var available := (bounds - Vector2.ONE * margin * 2.0).max(Vector2.ONE)
	var factor := minf(float(_profile["scale"]) * float(settings["scale"]),
		minf(available.x / maxf(element.size.x, 1.0), available.y / maxf(element.size.y, 1.0)))
	element.scale = Vector2.ONE * factor
	var travel := (available - element.size * factor).max(Vector2.ZERO)
	element.position = Vector2.ONE * margin + travel * Vector2(settings["x"], settings["y"])


func _process(delta: float) -> void:
	_refresh()
	if not _root.visible or not _map_panel.visible:
		return
	var camera := get_viewport().get_camera_3d()
	if is_instance_valid(player):
		_minimap.present(player.global_position, _compass.heading, delta)
	elif is_instance_valid(camera):
		_minimap.present(camera.global_position, _compass.heading, delta)


func _refresh() -> void:
	_present_weapon()
	_present_loadout()
	_present_vitals()
	_present_auxiliary_meters()
	_compass.present_heading(get_viewport().get_camera_3d(), player if is_instance_valid(player) else null)


func _present_preview() -> void:
	_health.max_value = 100.0
	_health.value = 78.0
	_health_label.text = "78 / 100 PV"
	_armor.max_value = 100.0
	_armor.value = 60.0
	_armor_label.text = "60 %"
	_stamina.max_value = 100.0
	_stamina.value = 85.0
	_stamina_label.text = "85 %"
	for index in _slot_labels.size():
		_slot_labels[index].text = "%s %s  %s" % ["●" if index == 0 else " ", _slot_keys[index], ["Pistolet", "P90", "Sniper"][index]]
		_slot_labels[index].modulate = Color.WHITE if index == 0 else TITANIUM
	_weapon_name.text = "Pistolet"
	_ammo.text = "12 / 48"
	_score.text = "2 élim. · 0 morts"
	_notice.text = "Notification"
	_compass.available = true
	_compass.heading = 45.0
	_compass.queue_redraw()
	_minimap.rebuild(null)
	for position in [Vector3(-18, 0, -12), Vector3(14, 0, -18), Vector3(18, 0, 15)]:
		_minimap._add_box(Transform3D(Basis.IDENTITY, position), Vector3(12, 4, 8))
	_minimap.present(Vector3.ZERO, 45.0, 1.0)


## The future armor owner supplies real current/max values here. Zero max = unavailable.
func set_armor_display(current: float, maximum: float) -> void:
	_armor_sample = _valid_sample(current, maximum)


static func _valid_sample(current: float, maximum: float) -> Vector2:
	if not is_finite(current) or not is_finite(maximum) or maximum <= 0.0:
		return Vector2.ZERO
	return Vector2(clampf(current, 0.0, maximum), maximum)


func _present_weapon() -> void:
	var valid := is_instance_valid(weapon)
	var armed := valid and weapon.equipped
	_weapon_name.text = weapon.config.display_name if armed else (
		"%s rangé" % weapon.config.display_name if valid else "Aucune arme")
	_ammo.text = weapon.ammo_status() if armed else "—"
	_ammo.modulate = WARNING if armed and weapon.ammo.loaded == 0 else IVORY
	_reload.visible = armed and weapon.reload_remaining > 0.0
	if armed:
		_reload.value = weapon.reload_progress()


func _present_vitals() -> void:
	var in_duel := is_instance_valid(duel)
	_score.visible = in_duel
	_notice.text = ""
	if in_duel:
		_health.max_value = maxf(duel.maximum_health, 1.0)
		_health.value = clampf(duel.health, 0.0, _health.max_value)
		_health_label.text = "%d / %d PV" % [ceili(_health.value), ceili(_health.max_value)]
		_score.text = "%d élim. · %d morts" % [duel.eliminations, duel.deaths]
		if duel.health <= 0.0:
			_notice.text = "Réapparition dans %.1f s" % duel.respawn_remaining
		elif duel.protection_remaining > 0.0:
			_notice.text = "Protection %.1f s" % duel.protection_remaining
	elif observer_mode:
		_health.max_value = 1.0
		_health.value = 0.0
		_health_label.text = "—"
	else:
		_health.max_value = LAB_HEALTH_REFERENCE
		_health.value = LAB_HEALTH_REFERENCE
		_health_label.text = "100 PV · LAB"
	if not training_notice.is_empty():
		_notice.text = training_notice if _notice.text.is_empty() else training_notice + "\n" + _notice.text
	_health.modulate = WARNING if in_duel and _health.value <= _health.max_value * 0.25 else Color.WHITE


func _present_auxiliary_meters() -> void:
	_present_sample(_armor, _armor_label, _armor_sample, 0.0)
	_present_stamina()


func _present_stamina() -> void:
	var has_player := is_instance_valid(player)
	var live := has_player and player.stamina.enabled
	# A disabled budget is not a full budget. Preserve the player's HUD setting
	# while hiding this entire group when the mode has disabled endurance.
	_stamina_panel.visible = _profile["elements"]["stamina"]["visible"] and (live or observer_mode)
	_stamina.visible = live or observer_mode
	_stamina_label.visible = live or observer_mode
	_stamina.max_value = 1.0
	if not live:
		_stamina.value = 0.0
		_stamina_label.text = "—"
		_stamina.modulate = Color.WHITE
		_stamina_label.modulate = Color.WHITE
		return
	var ratio := player.stamina.ratio()
	var exhausted := player.stamina.is_exhausted()
	_stamina.value = ratio
	_stamina.modulate = WARNING if exhausted else Color.WHITE
	_stamina_label.modulate = WARNING if exhausted else Color.WHITE
	_stamina_label.text = "%d %%" % roundi(ratio * 100.0)
	if exhausted:
		_stamina_label.text += " · ÉPUISÉE"


func _present_sample(bar: ProgressBar, label: Label, sample: Vector2, preview: float) -> void:
	if sample.y > 0.0:
		bar.max_value = sample.y
		bar.value = sample.x
		label.text = "%d %%" % roundi(sample.x / sample.y * 100.0)
	else:
		bar.max_value = 1.0
		bar.value = preview
		label.text = "—" if observer_mode else "APERÇU"


func _panel(caption: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = caption
	# Only the information itself is visible; no filled HUD panel.
	var style := StyleBoxEmpty.new()
	style.set_content_margin_all(0.0)
	panel.add_theme_stylebox_override(&"panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	panel.grow_vertical = Control.GROW_DIRECTION_END
	panel.grow_horizontal = Control.GROW_DIRECTION_END
	return panel


func _column(parent: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 5)
	parent.add_child(column)
	return column


func _meter_header(parent: Control, caption: String) -> Label:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	var title := _label(row, 11, HORIZONTAL_ALIGNMENT_LEFT)
	title.text = caption
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return _label(row, 11, HORIZONTAL_ALIGNMENT_RIGHT)


func _label(parent: Control, size: int, alignment: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.theme_type_variation = &"DataLabel"
	label.add_theme_font_size_override(&"font_size", size)
	label.horizontal_alignment = alignment
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_constant_override(&"outline_size", 3)
	label.add_theme_color_override(&"font_outline_color", Color("#111417"))
	parent.add_child(label)
	return label


func _bar(parent: Control, color: Color, height: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.custom_minimum_size.y = height
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(2)
	var background := StyleBoxFlat.new()
	background.bg_color = Color("#929da250")
	background.border_color = Color("#111417b0")
	background.set_border_width_all(1)
	background.set_corner_radius_all(2)
	bar.add_theme_stylebox_override(&"background", background)
	bar.add_theme_stylebox_override(&"fill", fill)
	parent.add_child(bar)
	return bar
