extends CanvasLayer

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Quickbar = preload("res://systems/inventory/inventory_quickbar.gd")
const ItemSlot = preload("res://ui/inventory/inventory_item_slot.gd")
const Art = preload("res://ui/inventory/inventory_icon.gd")
const ACCENT := Color("9dd7cf")
const MUTED := Color("9eaeb7")
const ACTION: StringName = &"toggle_inventory"
const QUICK_LABELS: Array[String] = ["ARME I", "ARME II", "OUTIL", "SOIN", "BOUCLIER", "LIBRE"]

var _controls: LocalFpsInput
var _pause: PauseMenu
var _calibration: FpsSettingsPanel
var _weapon: GunplayWeapon
var _catalog := Catalog.new()
var _bag := Bag.new()
var _quickbar: Quickbar
var _overlay: Control
var _slots: Array[ItemSlot] = []
var _shortcuts: Array[ItemSlot] = []
var _selected_id: int = 0
var _mass: Label
var _meter: ProgressBar
var _inspect_icon: TextureRect
var _inspect_title: Label
var _inspect_detail: Label
var _feedback: Label
var _binding: Label
var _icons := Art.new()
var _initialized := false


func setup(controls: LocalFpsInput, pause: PauseMenu, calibration: FpsSettingsPanel,
		weapon: GunplayWeapon) -> void:
	_controls = controls
	_pause = pause
	_calibration = calibration
	_weapon = weapon


func _ready() -> void:
	layer = 15
	if not _seed():
		push_error("Inventory overlay initialization failed")
		return
	_build()
	_overlay.hide()
	_initialized = true


func _seed() -> bool:
	if _catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		return false
	if _bag.configure(_catalog, 16, 30000) != OK:
		return false
	var ids: Array[String] = ["lab_axe", "lab_pickaxe", "lab_bandage", "lab_shield_cell",
		"lab_component", "lab_ammo", "lab_wood", "lab_stone"]
	var amounts: Array[int] = [1, 1, 5, 2, 12, 60, 6, 3]
	for index in range(ids.size()):
		if _bag.insert(index, index + 1, ids[index], amounts[index]) != Bag.Result.ACCEPTED:
			return false
	_quickbar = Quickbar.new(_bag)
	return _quickbar.bind_slot(2, 1) == Quickbar.Result.ACCEPTED \
		and _quickbar.bind_slot(3, 3) == Quickbar.Result.ACCEPTED \
		and _quickbar.bind_slot(4, 4) == Quickbar.Result.ACCEPTED \
		and _quickbar.bind_slot(5, 2) == Quickbar.Result.ACCEPTED


func _input(event: InputEvent) -> void:
	if not _initialized:
		return
	if event.is_action_pressed(ACTION, false, true):
		get_viewport().set_input_as_handled()
		if _overlay.visible:
			_close()
		elif _controls.is_captured() and not _pause.is_open() \
				and (_calibration == null or not _calibration.is_open()):
			_open()
		return
	if not _overlay.visible:
		return
	if event.is_action_pressed(&"release_mouse") or event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		_close()
	elif event.is_action_pressed(&"toggle_settings") or event.is_action_pressed(&"toggle_character_view") \
			or event.is_action_pressed(&"toggle_jump_style"):
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _initialized and _overlay.visible:
		# PauseMenu owns focus-loss recovery. Never recapture here.
		_overlay.hide()


func _open() -> void:
	_controls.set_suspended(true)
	_controls.set_capture(false)
	_overlay.show()
	_refresh("Sélectionner ou déplacer un objet.")


func _close() -> void:
	_overlay.hide()
	if not _pause.is_open() and (_calibration == null or not _calibration.is_open()):
		_controls.set_suspended(false)
		_controls.set_capture(true)


func _build() -> void:
	_overlay = Control.new()
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.045, 0.055, 0.35)
	_overlay.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	center.add_child(scroll)
	var shell := PanelContainer.new()
	shell.add_theme_stylebox_override("panel", ItemSlot.surface(Color(0.035, 0.065, 0.08, 0.96), Color("42565d"), 14))
	shell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(shell)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	shell.add_child(root)
	_build_header(root)
	_build_storage(root)
	_build_shortcuts(root)
	_feedback = _label("", 13, ACCENT)
	_feedback.custom_minimum_size.y = 20
	root.add_child(_feedback)
	_overlay.resized.connect(func() -> void:
		scroll.custom_minimum_size = Vector2(minf(752.0, maxf(1.0, _overlay.size.x - 12.0)),
			minf(575.0, maxf(1.0, _overlay.size.y - 12.0))))
	scroll.custom_minimum_size = Vector2(minf(752.0, maxf(1.0, _overlay.size.x - 12.0)),
		minf(575.0, maxf(1.0, _overlay.size.y - 12.0)))


func _build_header(root: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	root.add_child(row)
	var title := _label("ÉQUIPEMENT  /  SAC À DOS", 23, Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	_binding = _label("", 13, MUTED)
	row.add_child(_binding)
	var close := Button.new()
	close.text = "Fermer ×"
	close.pressed.connect(_close)
	row.add_child(close)


func _build_storage(root: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	root.add_child(row)
	var storage := VBoxContainer.new()
	storage.add_theme_constant_override("separation", 5)
	row.add_child(storage)
	_mass = _label("", 14, ACCENT)
	storage.add_child(_mass)
	_meter = ProgressBar.new()
	_meter.show_percentage = false
	_meter.custom_minimum_size.y = 5
	_meter.add_theme_stylebox_override("fill", ItemSlot.surface(ACCENT, ACCENT, 0))
	_meter.add_theme_stylebox_override("background", ItemSlot.surface(Color("293940"), Color("293940"), 0))
	storage.add_child(_meter)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	storage.add_child(grid)
	for index in range(16):
		var slot := _make_slot(false, index, Vector2(108, 74))
		_slots.append(slot)
		grid.add_child(slot)
	var inspector := VBoxContainer.new()
	inspector.custom_minimum_size.x = 205
	inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(inspector)
	inspector.add_child(_label("DÉTAILS", 13, MUTED))
	_inspect_icon = TextureRect.new()
	_inspect_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_inspect_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_inspect_icon.custom_minimum_size = Vector2(190, 130)
	inspector.add_child(_inspect_icon)
	_inspect_title = _label("", 18, Color.WHITE)
	_inspect_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inspector.add_child(_inspect_title)
	_inspect_detail = _label("", 14, MUTED)
	_inspect_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inspector.add_child(_inspect_detail)


func _build_shortcuts(root: VBoxContainer) -> void:
	root.add_child(_label("ACCÈS RAPIDE  /  1–2 ARSENAL EXISTANT", 13, MUTED))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	root.add_child(row)
	for index in range(6):
		var slot := _make_slot(true, index, Vector2(100, 72))
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_shortcuts.append(slot)
		row.add_child(slot)


func _make_slot(quick: bool, index: int, minimum: Vector2) -> ItemSlot:
	var slot := ItemSlot.new()
	slot.configure(quick, index, minimum, _payload, _can_drop, _drop)
	slot.pressed.connect(_select.bind(quick, index))
	return slot


func _select(quick: bool, index: int) -> void:
	if quick:
		if index < 2 or _selected_id == 0:
			return
		var result := _quickbar.bind_slot(index, _selected_id)
		_refresh("Raccourci assigné." if result == Quickbar.Result.ACCEPTED else "Objet incompatible.")
	else:
		_selected_id = int(_bag.slot(index).get("instance_id", 0))
		_refresh("Glisser vers une case ou un raccourci.")


func _payload(quick: bool, index: int) -> Dictionary:
	if quick and index < 2:
		return {}
	var stack := _quickbar.resolve(index) if quick else _bag.slot(index)
	return {} if stack.is_empty() else {"quick": quick, "index": index, "id": stack["instance_id"]}


func _can_drop(quick: bool, index: int, data: Variant) -> bool:
	if not data is Dictionary or not data.has_all(["quick", "index", "id"]):
		return false
	if not data["quick"] is bool or not data["index"] is int or not data["id"] is int:
		return false
	if _payload(data["quick"], data["index"]) != data:
		return false
	if quick:
		return index >= 2 and (not data["quick"] or data["index"] != index)
	return not data["quick"] and data["index"] != index


func _drop(quick: bool, index: int, data: Variant) -> void:
	if not _can_drop(quick, index, data):
		return
	if quick:
		var binding := _quickbar.exchange(data["index"], index) if data["quick"] \
			else _quickbar.bind_slot(index, data["id"])
		_refresh("Raccourci assigné." if binding == Quickbar.Result.ACCEPTED else "Raccourci incompatible.")
		return
	var source_index: int = data["index"]
	var source := _bag.slot(source_index)
	var target := _bag.slot(index)
	var result: Bag.Result
	if not target.is_empty() and source["item_id"] == target["item_id"] \
			and int(_catalog.definition(source["item_id"])["max_stack"]) > 1:
		result = _bag.transfer_to(_bag, source_index, index, data["id"], source["quantity"])
	else:
		result = _bag.move(source_index, index)
	_refresh("Objet déplacé." if result == Bag.Result.ACCEPTED else "Déplacement refusé.")


func _refresh(message: String) -> void:
	_quickbar.reconcile()
	var used := 0
	for index in range(_slots.size()):
		var stack := _bag.slot(index)
		if not stack.is_empty():
			used += 1
		_show_stack(_slots[index], stack, "", _selected_id != 0 and stack.get("instance_id") == _selected_id)
	for index in range(_shortcuts.size()):
		var caption := "%d  %s" % [index + 1, QUICK_LABELS[index]]
		if index < 2:
			var slot_id := GunplayWeapon.Slot.PISTOL if index == 0 else GunplayWeapon.Slot.SMG
			var name_text: String = _weapon.config_for(slot_id).display_name
			_shortcuts[index].present(_icons.texture("lab_pistol" if index == 0 else "smg"), name_text, "", caption, false)
		else:
			_show_stack(_shortcuts[index], _quickbar.resolve(index), caption, false)
	_mass.text = "%02d / %02d cases   ·   %.2f / %.2f kg" % [used, _bag.capacity(), _bag.weight_grams() / 1000.0, _bag.max_weight_grams() / 1000.0]
	_meter.max_value = _bag.max_weight_grams()
	_meter.value = _bag.weight_grams()
	_binding.text = "%s  /  SAC" % InputBindings.key_label(ACTION)
	_feedback.text = message
	_inspect()


func _show_stack(slot: ItemSlot, stack: Dictionary, caption: String, selected: bool) -> void:
	if stack.is_empty():
		slot.present(null, "", "", caption, false)
		return
	var item_id: String = stack["item_id"]
	var name_text: String = _catalog.definition(item_id)["display_name"]
	slot.present(_icons.texture(item_id), name_text, "×%d" % stack["quantity"], caption, selected)


func _inspect() -> void:
	var stack := _bag.slot(_bag.find_instance(_selected_id))
	if stack.is_empty():
		_selected_id = 0
		_inspect_icon.texture = null
		_inspect_title.text = "Aucun objet sélectionné"
		_inspect_detail.text = "Déplacez un objet pour organiser le sac.\n\nLes armes restent gérées par l'arsenal existant."
		return
	var item_id: String = stack["item_id"]
	var definition := _catalog.definition(item_id)
	_inspect_icon.texture = _icons.texture(item_id)
	_inspect_title.text = definition["display_name"]
	_inspect_detail.text = "QUANTITÉ  %d / %d\nMASSE  %.2f kg\n\n%s" % [stack["quantity"], definition["max_stack"], int(stack["quantity"]) * int(stack["unit_weight_grams"]) / 1000.0, definition["description"]]


func _label(value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
