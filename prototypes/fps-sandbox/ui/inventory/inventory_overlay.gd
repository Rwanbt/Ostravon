extends CanvasLayer

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Quickbar = preload("res://systems/inventory/inventory_quickbar.gd")
const ItemSlot = preload("res://ui/inventory/inventory_item_slot.gd")
const Art = preload("res://ui/inventory/inventory_icon.gd")
const Palette = preload("res://ui/inventory/inventory_theme.gd")
const Hud = preload("res://ui/inventory/inventory_hud.gd")
const DropZone = preload("res://ui/inventory/inventory_drop_zone.gd")
const WorldField = preload("res://systems/inventory/world_item_field.gd")
const Equipment = preload("res://systems/inventory/inventory_tool_equipment.gd")
const ToolView = preload("res://labs/harvesting_lab/tool_view.gd")
const ACTION: StringName = &"toggle_inventory"
const INTERACT: StringName = &"interact"
const HOLSTER: StringName = &"holster_weapon"
const FIRE: StringName = &"fire"
# The quickbar has independent bindings; firearm selection remains owned by
# GunplayWeaponInput. Default digits 4–9 select these six slots.
const QUICKBAR_ACTIONS = InputBindings.QUICKBAR_ACTIONS
const ROLE_NAMES: Array[String] = ["ARME I", "ARME II", "OUTIL", "SOIN", "BOUCLIER", "LIBRE"]
const SWING_INTERVAL := 0.6
const DEFAULT_COLUMNS := 5
const DEFAULT_ROWS := 4
const CATEGORY_NAMES: Dictionary = {
	"resource": "Ressource", "medical": "Soin", "tool": "Outil", "weapon": "Arme",
	"ammo": "Munition", "shield": "Bouclier", "consumable": "Consommable",
}
const DETAIL_KEYS: Array[String] = ["CATÉGORIE", "POIDS UNITAIRE", "QUANTITÉ", "POIDS TOTAL"]

var _controls: LocalFpsInput
var _pause: PauseMenu
var _calibration: FpsSettingsPanel
var _weapon: GunplayWeapon
var _world: Node3D
var _catalog_source: Catalog
var _catalog := Catalog.new()
var _bag := Bag.new()
var _quickbar: Quickbar
var _equipment: Equipment
var _view: ToolView
var _swing_cooldown := 0.0
var _forestry: PhysicalTimber
var _strike_instance := 0
var _impact_pending := false
var _hud: Hud
var _overlay: Control
var _drop_zone: DropZone
var _slots: Array[ItemSlot] = []
var _shortcuts: Array[ItemSlot] = []
var _columns := DEFAULT_COLUMNS
var _rows := DEFAULT_ROWS
var _selected_id: int = 0
var _hovered_id: int = 0
var _active: int = 0
var _mass: Label
var _meter: ProgressBar
var _detail_icon: TextureRect
var _detail_name: Label
var _detail_values: Array[Label] = []
var _feedback: Label
var _icons := Art.new()
var _initialized := false
var _starting_tool_id := ""
var _delegated_tool_id := ""
var _forestry_pickup := Callable()


func setup(controls: LocalFpsInput, pause: PauseMenu, calibration: FpsSettingsPanel,
		weapon: GunplayWeapon, world: Node3D = null, catalog: Catalog = null,
		columns: int = DEFAULT_COLUMNS, rows: int = DEFAULT_ROWS) -> void:
	_controls = controls
	_pause = pause
	_calibration = calibration
	_weapon = weapon
	_world = world
	_catalog_source = catalog
	_columns = maxi(1, columns)
	_rows = maxi(1, rows)


func setup_tool_lab(view: ToolView, starting_tool_id: String) -> void:
	_view = view
	_starting_tool_id = starting_tool_id


func delegate_tool_strike(tool_id: String) -> void:
	_delegated_tool_id = tool_id


func delegate_forestry_pickup(handler: Callable) -> void:
	_forestry_pickup = handler


func tool_equipment() -> Equipment:
	return _equipment if _initialized else null


func inventory_bag() -> Bag:
	return _bag if _initialized else null


func attach_forestry(forestry: PhysicalTimber) -> void:
	_forestry = forestry


func _ready() -> void:
	layer = 15
	if not _seed():
		push_error("Inventory overlay initialization failed")
		return
	_build()
	_build_hud()
	_connect_weapon()
	_build_tool_view()
	_overlay.hide()
	_initialized = true
	var preferences := get_node_or_null("/root/Preferences") as PlayerPreferences
	if preferences != null:
		preferences.changed.connect(_on_preferences_changed)
	_refresh()


func _seed() -> bool:
	if _catalog_source != null:
		_catalog = _catalog_source
	elif _catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		return false
	if _bag.configure(_catalog, capacity(), 30000) != OK:
		return false
	var ids: Array[String] = ["lab_axe", "lab_pickaxe", "lab_bandage", "lab_shield_cell",
		"lab_component", "lab_ammo", "lab_wood", "lab_stone"]
	var amounts: Array[int] = [1, 1, 5, 2, 12, 60, 6, 3]
	# A tuned grid can be smaller than the fixture: seed only what fits.
	for index in range(mini(ids.size(), capacity())):
		if _bag.insert(index, index + 1, ids[index], amounts[index]) != Bag.Result.ACCEPTED:
			return false
	_quickbar = Quickbar.new(_bag)
	_equipment = Equipment.new(_bag, _quickbar)
	var mining := _starting_tool_id == "lab_pickaxe"
	return _quickbar.bind_slot(2, 2 if mining else 1) == Quickbar.Result.ACCEPTED \
		and _quickbar.bind_slot(3, 3) == Quickbar.Result.ACCEPTED \
		and _quickbar.bind_slot(4, 4) == Quickbar.Result.ACCEPTED \
		and _quickbar.bind_slot(5, 1 if mining else 2) == Quickbar.Result.ACCEPTED


func _input(event: InputEvent) -> void:
	if not _initialized:
		return
	if event.is_action_pressed(ACTION, false, true):
		if _overlay.visible:
			get_viewport().set_input_as_handled()
			_close()
		elif _controls.is_captured() and not _pause.is_open() \
				and (_calibration == null or not _calibration.is_open()):
			get_viewport().set_input_as_handled()
			_open()
		# D-pad down is also UI navigation: leave it to the active menu.
		return
	if not _overlay.visible and _world != null and event.is_action_pressed(INTERACT, false, true):
		if _controls.is_captured() and not _pause.is_open() \
				and (_calibration == null or not _calibration.is_open()):
			get_viewport().set_input_as_handled()
			# The world field owns the request; the panel only mirrors the result.
			var result := WorldField.PickupResult.NONE
			if _forestry_pickup.is_valid():
				result = _forestry_pickup.call(_bag)
			elif _forestry != null:
				result = _forestry.pickup_aimed(_bag)
			if result == WorldField.PickupResult.NONE:
				result = _world.call("pickup_aimed", _bag)
			if result == WorldField.PickupResult.ACCEPTED:
				_refresh()
		return
	if not _overlay.visible and (not _controls.is_captured() or _pause.is_open() \
			or (_calibration != null and _calibration.is_open())):
		return
	if _quickbar_slot_key(event):
		return
	if not _overlay.visible:
		_hands_free_key(event)
		_tool_strike(event)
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
		_hud.set_suspended(false)
		if _world != null:
			_world.call("set_active", true)


func _open() -> void:
	_controls.set_suspended(true)
	_controls.set_capture(false)
	_overlay.show()
	_hud.set_suspended(true)
	if _world != null:
		_world.call("set_active", false)
	_refresh()


func _close() -> void:
	_overlay.hide()
	_hud.set_suspended(false)
	if _world != null:
		_world.call("set_active", true)
	if not _pause.is_open() and (_calibration == null or not _calibration.is_open()):
		_controls.set_suspended(false)
		_controls.set_capture(true)


# The quick strip used to be repainted only when the bag changed, so switching
# weapons in game left the wrong cell lit.
func _connect_weapon() -> void:
	if not is_instance_valid(_weapon):
		return
	_weapon.weapon_changed.connect(func(_slot: GunplayWeapon.Slot) -> void: _refresh())
	_weapon.equipment_changed.connect(func(_equipped: bool) -> void: _refresh())


func _build_tool_view() -> void:
	if _view != null or not is_instance_valid(_weapon) or _weapon.camera == null:
		return
	_view = ToolView.new()
	_view.name = "ToolView"
	_weapon.camera.add_child(_view)
	_view.setup(_weapon.player)
	_view.impact.connect(func() -> void: _impact_pending = true)


# 0 frees the hands. The firearm half stays owned by GunplayWeaponInput, so the
# event is never marked handled here.
func _hands_free_key(event: InputEvent) -> void:
	if not event.is_action_pressed(HOLSTER, false, true) or not _tool_equipped():
		return
	_equipment.holster()
	_refresh()


# Provisional strike: a swing on the left button while a tool is carried. The
# weapon is stowed at that moment, so the trigger is refused by the weapon
# itself and no shot can leave the barrel.
func _tool_strike(event: InputEvent) -> void:
	if _equipment != null and (not _starting_tool_id.is_empty() \
			and _equipment.matches_tool(_starting_tool_id) \
			or not _delegated_tool_id.is_empty() and _equipment.matches_tool(_delegated_tool_id)):
		return
	if not event.is_action_pressed(FIRE, false, true) or not _tool_equipped() or not _can_strike():
		return
	get_viewport().set_input_as_handled()
	if _swing_cooldown > 0.0 or _view == null:
		return
	var contact := {}
	if _forestry != null and _equipment.matches_tool(PhysicalTimber.REQUIRED_TOOL):
		contact = _forestry.preview_contact()
	if not _view.swing(contact):
		return
	_strike_instance = _equipment.active_tool()["instance_id"]
	_swing_cooldown = SWING_INTERVAL


func _can_strike() -> bool:
	return _initialized and not _overlay.visible and _controls.is_captured() \
		and not _pause.is_open() and (_calibration == null or not _calibration.is_open())


func _physics_process(delta: float) -> void:
	_swing_cooldown = maxf(0.0, _swing_cooldown - delta)
	if not _impact_pending:
		return
	_impact_pending = false
	if _forestry != null and _can_strike() \
			and _equipment.active_tool().get("instance_id", 0) == _strike_instance:
		var contact := _forestry.strike(_equipment)
		if not contact.is_empty():
			_view.confirm_contact(contact["point"])


func _tool_equipped() -> bool:
	return _equipment != null and not _equipment.active_tool().is_empty()


func _hands_free() -> void:
	if _equipment != null:
		_equipment.holster()
	if is_instance_valid(_weapon):
		_weapon.set_equipped(false)
	_refresh()


# Carrying a tool means no firearm: stow it so the trigger is refused.
func _equip_index(index: int) -> void:
	var result := _equipment.equip(index) if _equipment != null else Equipment.Result.UNBOUND
	if result != Equipment.Result.ACCEPTED:
		_flash("REFUSÉ")
		_refresh()
		return
	if is_instance_valid(_weapon):
		_weapon.set_equipped(false)
	_flash("OUTIL")
	_refresh()


func _build() -> void:
	_overlay = Control.new()
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drop_zone = DropZone.new()
	_drop_zone.color = Palette.BACKDROP
	_drop_zone.configure(_accept_world_drop, _drop_world, _probe_world_drop)
	_overlay.add_child(_drop_zone)
	_drop_zone.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	center.add_child(scroll)
	var shell := PanelContainer.new()
	shell.add_theme_stylebox_override("panel", _panel_style())
	scroll.add_child(shell)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	shell.add_child(root)
	root.add_child(_build_weight())
	root.add_child(_build_body())
	root.add_child(_build_strip())
	_feedback = _label("", 11, Palette.ACCENT)
	_feedback.custom_minimum_size.y = 14
	root.add_child(_feedback)
	_overlay.resized.connect(func() -> void:
		scroll.custom_minimum_size = Vector2(minf(742.0, maxf(1.0, _overlay.size.x - 16.0)),
			minf(548.0, maxf(1.0, _overlay.size.y - 16.0))))
	scroll.custom_minimum_size = Vector2(minf(742.0, maxf(1.0, _overlay.size.x - 16.0)),
		minf(548.0, maxf(1.0, _overlay.size.y - 16.0)))


func _panel_style() -> StyleBoxFlat:
	var style := Palette.surface(Palette.PANEL, Palette.BORDER, 6)
	for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, 20)
	return style


func _build_weight() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var track := VBoxContainer.new()
	track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(track)
	_meter = ProgressBar.new()
	_meter.show_percentage = false
	_meter.custom_minimum_size.y = 3
	_meter.add_theme_stylebox_override("background", Palette.surface(Palette.TRACK, Palette.TRACK))
	track.add_child(_meter)
	_mass = _label("", 11, Palette.MUTED)
	_mass.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_mass)
	return row


func _build_body() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	var grid := GridContainer.new()
	grid.columns = _columns
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	row.add_child(grid)
	for index in range(capacity()):
		var slot := _make_slot(false, index, Palette.SLOT_SIZE)
		_slots.append(slot)
		grid.add_child(slot)
	row.add_child(_build_details())
	return row


func _build_details() -> Control:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 236
	column.add_theme_constant_override("separation", 10)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	_detail_icon = TextureRect.new()
	_detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_detail_icon.custom_minimum_size = Vector2(236, 132)
	column.add_child(_detail_icon)
	_detail_name = _label("", 17, Palette.TEXT)
	_detail_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(_detail_name)
	column.add_child(_build_detail_rows())
	return column


# Key/value rows: the grid stays a picture, the column carries the numbers.
func _build_detail_rows() -> Control:
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 4)
	for key in DETAIL_KEYS:
		var row := HBoxContainer.new()
		var label := _label(key, 11, Palette.MUTED)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		# No overrun behaviour here: trimming collapses a Label's minimum width
		# inside a container and the value ends up one pixel wide.
		var value := _label("", 11, Palette.TEXT)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		_detail_values.append(value)
		rows.add_child(row)
	return rows


func _build_strip() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for index in range(6):
		var slot := _make_slot(true, index, Palette.QUICK_SIZE)
		_shortcuts.append(slot)
		row.add_child(slot)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	return row


func _build_hud() -> void:
	_hud = Hud.new()
	add_child(_hud)
	_hud.setup(_pause)


func _make_slot(quick: bool, index: int, minimum: Vector2) -> ItemSlot:
	var slot := ItemSlot.new()
	slot.configure(quick, index, minimum, _payload, _can_drop, _drop)
	slot.pressed.connect(_select.bind(quick, index))
	slot.mouse_entered.connect(_hover.bind(quick, index))
	slot.mouse_exited.connect(_unhover.bind(quick, index))
	return slot


func _hover(quick: bool, index: int) -> void:
	var stack := _quickbar.resolve(index) if quick else _bag.slot(index)
	if stack.is_empty():
		return
	_hovered_id = int(stack["instance_id"])
	_update_details()


func _unhover(_quick: bool, _index: int) -> void:
	_hovered_id = 0
	_update_details()


func _select(quick: bool, index: int) -> void:
	if quick:
		_use_quick_slot(index)
	else:
		_selected_id = int(_bag.slot(index).get("instance_id", 0))
		_refresh()


# A click on a shortcut equips what it holds: the firearm for 1-2, a tool for
# 3-6. Clicking the cell that is already active puts the hands free. Giving an
# item to a cell stays a drag and drop.
func _use_quick_slot(index: int) -> void:
	if index < 0 or index >= Quickbar.SLOT_COUNT:
		return
	if index == _active_highlight():
		_hands_free()
		return
	if index < 2:
		var slot_id := GunplayWeapon.Slot.PISTOL if index == 0 else GunplayWeapon.Slot.SMG
		var accepted := is_instance_valid(_weapon) and _weapon.request_weapon(slot_id)
		_flash("ARME" if accepted else "REFUSÉ")
		_refresh()
		return
	_equip_index(index)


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
		if binding == Quickbar.Result.ACCEPTED:
			_active = index
		_flash("ASSIGNÉ" if binding == Quickbar.Result.ACCEPTED else "REFUSÉ")
		_refresh()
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
	_refresh()
	if result != Bag.Result.ACCEPTED:
		_flash("REFUSÉ")


func _accept_world_drop(data: Variant) -> bool:
	if _world == null or not data is Dictionary or not data.has_all(["quick", "index", "id"]):
		return false
	if not data["id"] is int or int(data["id"]) <= 0:
		return false
	return _bag.find_instance(int(data["id"])) >= 0


# The drop zone is the area outside the panel: every successful request removes
# the stack from the bag and registers it in the world in one transaction.
func _drop_world(data: Variant) -> void:
	if not _accept_world_drop(data):
		return
	var drop_id: int = _world.call("drop_aimed", _bag, int(data["id"]))
	_refresh()
	_flash("DÉPOSÉ AU SOL" if drop_id > 0 else "REFUSÉ — viser un sol libre")


# Preview only: no state changes, uses the same placement rules as the drop.
func _probe_world_drop(data: Variant) -> bool:
	if not _accept_world_drop(data):
		return false
	return _world.call("can_drop_aimed", _bag, int(data["id"]))


func _refresh() -> void:
	_quickbar.reconcile()
	if _equipment != null:
		# Moving or dropping the carried tool must not leave a stale reference.
		_equipment.reconcile()
		# Single source of truth: a carried firearm always wins, whatever brought
		# it back (a weapon key, a respawn), so the two can never show at once.
		if is_instance_valid(_weapon) and _weapon.equipped:
			_equipment.holster()
	if _active >= 2 and _quickbar.resolve(_active).is_empty():
		# The assigned item left the bag: its cell must not stay lit.
		_active = 0
	_update_view()
	for index in range(_slots.size()):
		var stack := _bag.slot(index)
		_show_stack(_slots[index], stack, "", _selected_id != 0 and stack.get("instance_id") == _selected_id)
	for index in range(_shortcuts.size()):
		if index < 2:
			_show_weapon(index)
			continue
		var stack := _quickbar.resolve(index)
		var selected := index == _active_highlight()
		if stack.is_empty():
			_shortcuts[index].present(null, ROLE_NAMES[index], "", _quickbar_caption(index), selected)
		else:
			_show_stack(_shortcuts[index], stack, _quickbar_caption(index), selected)
	_update_weight()
	_update_details()
	_update_hud()


func _quickbar_slot_key(event: InputEvent) -> bool:
	for index in range(QUICKBAR_ACTIONS.size()):
		if not event.is_action_pressed(QUICKBAR_ACTIONS[index], false, true):
			continue
		get_viewport().set_input_as_handled()
		_use_quick_slot(index)
		return true
	return false


func _quickbar_caption(index: int) -> String:
	var event := InputBindings.primary_event(QUICKBAR_ACTIONS[index])
	if event == null:
		event = InputBindings.primary_event(QUICKBAR_ACTIONS[index], InputBindings.Device.GAMEPAD)
	return InputBindings.describe(event)


func _on_preferences_changed(section: StringName, _key: StringName) -> void:
	if section == &"controls" or section == &"gamepad":
		_refresh()


# One state at a time: the weapon really carried wins, then the tool, then the
# last accepted assignment. A tool can never stay equipped behind a firearm.
func _active_highlight() -> int:
	if is_instance_valid(_weapon) and _weapon.equipped:
		return int(_weapon.current_slot) if _weapon.current_slot < GunplayWeapon.Slot.SNIPER else -1
	if _equipment != null:
		var tool := _equipment.active_tool()
		if not tool.is_empty():
			return _quick_index_of(int(tool["instance_id"]))
	return _active if _active >= 2 else -1


func _quick_index_of(instance_id: int) -> int:
	for index in range(Quickbar.SLOT_COUNT):
		var stack := _quickbar.resolve(index)
		if not stack.is_empty() and int(stack["instance_id"]) == instance_id:
			return index
	return -1


func _show_weapon(index: int) -> void:
	if not is_instance_valid(_weapon):
		_shortcuts[index].present(null, ROLE_NAMES[index], "", _quickbar_caption(index), false)
		return
	var slot_id := GunplayWeapon.Slot.PISTOL if index == 0 else GunplayWeapon.Slot.SMG
	var name_text: String = _weapon.config_for(slot_id).display_name
	var texture := _icons.texture("lab_pistol" if index == 0 else "smg")
	_shortcuts[index].present(texture, name_text, "", _quickbar_caption(index),
		index == _active_highlight())


func _show_stack(slot: ItemSlot, stack: Dictionary, caption: String, selected: bool) -> void:
	if stack.is_empty():
		slot.present(null, "", "", caption, selected)
		return
	var item_id: String = stack["item_id"]
	var name_text: String = _catalog.definition(item_id)["display_name"]
	slot.present(_icons.texture(item_id), name_text, _quantity_text(int(stack["quantity"])),
		caption, selected)


func _update_weight() -> void:
	var ratio := clampf(_bag.weight_grams() / float(maxi(_bag.max_weight_grams(), 1)), 0.0, 1.0)
	_meter.max_value = 1.0
	_meter.value = ratio
	_meter.add_theme_stylebox_override("fill", Palette.surface(
		Palette.weight_color(ratio), Palette.weight_color(ratio)))
	_mass.text = "%s / %s kg" % [_kilo(_bag.weight_grams()), _kilo(_bag.max_weight_grams())]


func _update_details() -> void:
	# Hover wins over selection so the column answers the pointer without extra clicks.
	var focus := _hovered_id if _hovered_id != 0 else _selected_id
	var stack := _bag.slot(_bag.find_instance(focus))
	if stack.is_empty():
		# A faint generic silhouette keeps the empty column composed instead of blank.
		_detail_icon.texture = _icons.texture("")
		_detail_icon.modulate = Color(1.0, 1.0, 1.0, 0.10)
		_detail_name.text = ""
		for value in _detail_values:
			value.text = ""
		return
	var definition := _catalog.definition(stack["item_id"])
	_detail_icon.texture = _icons.texture(stack["item_id"])
	_detail_icon.modulate = Color.WHITE
	_detail_name.text = definition["display_name"]
	var quantity := int(stack["quantity"])
	var unit := int(stack["unit_weight_grams"])
	var shown: Array[String] = [
		str(CATEGORY_NAMES.get(str(definition["category"]), str(definition["category"]))),
		_weight_text(unit),
		str(quantity),
		_weight_text(quantity * unit),
	]
	for index in range(_detail_values.size()):
		_detail_values[index].text = shown[index]


func _update_view() -> void:
	if _view == null or _equipment == null:
		return
	_view.present(str(_equipment.active_tool().get("item_id", "")))


func _update_hud() -> void:
	for index in range(6):
		_hud.set_caption(index, _quickbar_caption(index))
		if index < 2:
			# The weapon block already owns the ammo readout; never repeat it here.
			_hud.show_entry(index, _icons.texture("lab_pistol" if index == 0 else "smg") \
				if is_instance_valid(_weapon) else null, "")
			continue
		var stack := _quickbar.resolve(index)
		if stack.is_empty():
			_hud.show_entry(index, null, "")
		else:
			_hud.show_entry(index, _icons.texture(stack["item_id"]),
				_quantity_text(int(stack["quantity"])))
	_hud.set_active(_active_highlight())


func _flash(message: String) -> void:
	_feedback.text = message
	_feedback.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(Palette.FEEDBACK_SECONDS)
	tween.tween_property(_feedback, "modulate:a", 0.0, 0.35)


func _quantity_text(quantity: int) -> String:
	return "" if quantity <= 1 else str(quantity)


func capacity() -> int:
	return _columns * _rows


func _weight_text(grams: int) -> String:
	if absi(grams) < 1000:
		return "%d g" % grams
	return "%s kg" % _kilo(grams)


func _kilo(grams: int) -> String:
	return String.num(grams / 1000.0, 1).replace(".", ",")


func _label(value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
