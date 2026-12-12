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
const GrenadeHandling = preload("res://systems/inventory/grenade_handling.gd")
const ACTION: StringName = &"toggle_inventory"
const INTERACT: StringName = &"interact"
const HOLSTER: StringName = &"holster_weapon"
const FIRE: StringName = &"fire"
const GRENADE: StringName = &"grenade"
const GRENADE_VIEW_PATH := "res://ui/inventory/grenade_view.gd"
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
	"grenade": "Grenade",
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
var _grenades: GrenadeHandling
var _grenade_view: Node3D
var _swing_cooldown := 0.0
var _forestry: PhysicalTimber
var _strike_instance := 0
var _impact_pending := false
var _hud: Hud
var _overlay: Control
var _scroll: ScrollContainer
var _drop_zone: DropZone
var _slots: Array[ItemSlot] = []
var _shortcuts: Array[ItemSlot] = []
var _columns := DEFAULT_COLUMNS
var _rows := DEFAULT_ROWS
var _selected_id: int = 0
var _hovered_id: int = 0
var _focused_id: int = 0
var _focused_quick := false
var _focused_index: int = -1
## Non-empty while a pad/keyboard selection awaits a destination.
var _move_source: Dictionary = {}
var _multi_select := false
var _selection: Array[int] = []
var _split_quantity := 1
var _transfer_container: Bag
var _b_armed := false
var _active: int = 0
var _mass: Label
var _meter: ProgressBar
var _detail_icon: TextureRect
var _detail_name: Label
var _detail_values: Array[Label] = []
var _feedback: Label
var _action_hint: Label
var _context_controls: Array[Button] = []
var _multi_button: Button
var _split_button: Button
var _split_label: Label
var _selection_label: Label
var _transfer_button: Button
var _drop_selection_button: Button
var _icons := Art.new()
var _initialized := false
var _starting_tool_id := ""
var _delegated_tool_id := ""
var _forestry_pickup := Callable()
var _context_interaction := Callable()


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


## Optional contextual interaction that owns E before ground pickups. The
## handler returns true only when it consumed the press (for example an open
## merchant shop). Without it, the world field keeps its existing priority.
func delegate_context_interaction(handler: Callable) -> void:
	_context_interaction = handler


## The bag can change from a non-inventory UI (shop). Refresh mirrors only.
func refresh() -> void:
	if _initialized:
		_refresh()


func tool_equipment() -> Equipment:
	return _equipment if _initialized else null


func inventory_bag() -> Bag:
	return _bag if _initialized else null


func attach_forestry(forestry: PhysicalTimber) -> void:
	_forestry = forestry


## Optional destination container. The overlay never creates or owns one: a
## scene that exposes a crate/stash supplies it, and transfers reuse the
## container transaction. Without it, the transfer control stays hidden.
func set_transfer_container(container: Bag) -> void:
	_transfer_container = container
	if _transfer_button != null:
		_transfer_button.visible = container != null
		if container == null and get_viewport().gui_get_focus_owner() == _transfer_button \
				and not _context_controls.is_empty():
			_context_controls[0].grab_focus()
		_wire_focus()
		_refresh_context()


func _ready() -> void:
	layer = 15
	if not _seed():
		push_error("Inventory overlay initialization failed")
		return
	_grenades = GrenadeHandling.new(_bag)
	_build()
	_build_hud()
	_connect_weapon()
	_build_tool_view()
	_build_grenade_view()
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
	# Grenades live in the bag, never in the six shortcut cells: the player draws
	# one by hand, so a seeded binding can never collide with the tool cells.
	# They take the last free cells so the historical fixture keeps its indices.
	var grenade_ids: Array[String] = ["lab_frag_grenade", "lab_smoke_grenade"]
	var grenade_slots: Array[int] = []
	for index in range(capacity() - 1, -1, -1):
		if grenade_slots.size() >= grenade_ids.size():
			break
		if _bag.slot(index).is_empty():
			grenade_slots.append(index)
	grenade_slots.reverse()
	var next_instance := 1
	for index in range(capacity()):
		next_instance = maxi(next_instance, int(_bag.slot(index).get("instance_id", 0)) + 1)
	for index in range(mini(grenade_ids.size(), grenade_slots.size())):
		if _bag.insert(grenade_slots[index], next_instance + index,
				grenade_ids[index], 1) != Bag.Result.ACCEPTED:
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
	if _overlay.visible:
		_inventory_input(event)
		return
	if event.is_action_pressed(ACTION, false, true):
		if _controls.is_captured() and not _pause.is_open() \
				and (_calibration == null or not _calibration.is_open()):
			get_viewport().set_input_as_handled()
			_open()
		return
	if _world != null and event.is_action_pressed(INTERACT, false, true):
		if _controls.is_captured() and not _pause.is_open() \
				and (_calibration == null or not _calibration.is_open()):
			get_viewport().set_input_as_handled()
			if _context_interaction.is_valid() and bool(_context_interaction.call()):
				return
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
	if not _controls.is_captured() or _pause.is_open() \
			or (_calibration != null and _calibration.is_open()):
		return
	if _quickbar_slot_key(event):
		return
	_hands_free_key(event)
	if _grenade_key(event):
		return
	if _grenade_strike(event):
		return
	_tool_strike(event)


# The open overlay owns the pad for navigation. D-pad down keeps a dual role in
# the project map: it opens the bag and is also ui_down. Once the panel is
# visible the navigation meaning wins; B/back closes, Y begins a move and X
# drops the focused stack through the existing world transaction.
func _inventory_input(event: InputEvent) -> void:
	# B is also the crouch action. Arm the back on press and apply it only on
	# release, so the release is consumed by the still-open overlay instead of
	# leaking a held crouch into gameplay polling the moment capture resumes.
	if _is_pad_button(event, JOY_BUTTON_B, false):
		if _b_armed:
			_b_armed = false
			get_viewport().set_input_as_handled()
			_back()
		return
	if _is_pad_button(event, JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		if not _move_source.is_empty():
			_move_source = {}
			_b_armed = false
			_flash("DÉPLACEMENT ANNULÉ")
		else:
			_b_armed = true
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()
		return
	if _is_pad_button(event, JOY_BUTTON_A):
		var focused := get_viewport().gui_get_focus_owner() as Button
		if focused != null:
			get_viewport().set_input_as_handled()
			focused.pressed.emit()
		return
	if event.is_action_pressed(INTERACT, false, true):
		get_viewport().set_input_as_handled()
		_begin_move()
		return
	if event.is_action_pressed(&"reload", false, true):
		get_viewport().set_input_as_handled()
		_drop_focused_to_world()
		return
	if event.is_action_pressed(&"release_mouse") or event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		_close()
		return
	if event.is_action_pressed(ACTION, false, true):
		# The default inventory event is also ui_down; do not consume it or the
		# focused slot could never move down. Keyboard Tab closes as before.
		if not event.is_action_pressed(&"ui_down", false, true):
			get_viewport().set_input_as_handled()
			_close()
		return
	if _quickbar_slot_key(event):
		return
	if event.is_action_pressed(&"toggle_settings") or event.is_action_pressed(&"toggle_character_view") \
			or event.is_action_pressed(&"toggle_jump_style"):
		get_viewport().set_input_as_handled()


static func _is_pad_button(event: InputEvent, button: JoyButton, pressed := true) -> bool:
	return event is InputEventJoypadButton and event.pressed == pressed \
		and event.button_index == button


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _initialized and _overlay.visible:
		# PauseMenu owns focus-loss recovery. Never recapture here.
		_move_source = {}
		_b_armed = false
		_overlay.hide()
		_hud.set_suspended(false)
		if _world != null:
			_world.call("set_active", true)


func _open() -> void:
	_controls.set_suspended(true)
	_controls.set_capture(false)
	_move_source = {}
	_selection.clear()
	_multi_select = false
	_b_armed = false
	_overlay.show()
	_hud.set_suspended(true)
	if _world != null:
		_world.call("set_active", false)
	_refresh()
	_focus_initial_slot()


func _close() -> void:
	_move_source = {}
	_selection.clear()
	_multi_select = false
	_b_armed = false
	_overlay.hide()
	var viewport := _overlay.get_viewport()
	if viewport != null:
		viewport.gui_release_focus()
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


# The hand view belongs to the throwing lab: resolve it at runtime so this
# overlay never pins a file it does not own, and keep working without it.
func _build_grenade_view() -> void:
	if _grenade_view != null or not is_instance_valid(_weapon) or _weapon.camera == null:
		return
	if not ResourceLoader.exists(GRENADE_VIEW_PATH):
		return
	var view_script := load(GRENADE_VIEW_PATH) as Script
	if view_script == null:
		return
	var view := Node3D.new()
	view.set_script(view_script)
	view.name = "GrenadeView"
	_weapon.camera.add_child(view)
	_grenade_view = view
	view.connect("released", _release_grenade)


# 0 frees the hands. The firearm half stays owned by GunplayWeaponInput, so the
# event is never marked handled here.
func _hands_free_key(event: InputEvent) -> void:
	if not event.is_action_pressed(HOLSTER, false, true):
		return
	if not _tool_equipped() and not _grenade_held():
		return
	if _equipment != null:
		_equipment.holster()
	if _grenades != null:
		_grenades.holster()
	_refresh()


func _grenade_held() -> bool:
	return _grenades != null and _grenades.holds_grenade()


# One key holds a grenade in hand or puts it back. A held grenade means free
# hands: the tool and the firearm are stowed so nothing else owns the trigger.
func _grenade_key(event: InputEvent) -> bool:
	if not event.is_action_pressed(GRENADE, false, true):
		return false
	if not _can_strike():
		return false
	get_viewport().set_input_as_handled()
	if _grenade_held():
		_grenades.holster()
		_flash("GRENADE RANGÉE")
		_refresh()
		return true
	if _grenades == null or _grenades.draw() != GrenadeHandling.Result.ACCEPTED:
		_flash("AUCUNE GRENADE")
		_refresh()
		return true
	if _equipment != null:
		_equipment.holster()
	# A grenade means free hands: a stowed firearm cannot answer the trigger.
	if is_instance_valid(_weapon):
		_weapon.set_equipped(false)
	_flash("GRENADE EN MAIN")
	# Present first: the view only animates a grenade that is already in hand.
	_refresh()
	if _grenade_view != null and _grenade_view.has_method("play_draw"):
		_grenade_view.call("play_draw")
	return true


# Left button launches the held grenade; the view gates the release so an
# interrupted animation never eats an object.
func _grenade_strike(event: InputEvent) -> bool:
	if not _grenade_held() or not event.is_action_pressed(FIRE, false, true):
		return false
	if not _can_strike():
		return false
	get_viewport().set_input_as_handled()
	if _grenade_view != null:
		_grenade_view.call("play_throw")
	return true


func _release_grenade() -> void:
	if not _grenade_held() or not _grenade_view.call("launch"):
		return
	if not _grenades.consume():
		_refresh()
		return
	_flash("GRENADE LANCÉE")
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
	_scroll = scroll
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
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
	_action_hint = _label("", 10, Palette.MUTED)
	_action_hint.custom_minimum_size.y = 12
	root.add_child(_action_hint)
	_feedback = _label("", 11, Palette.ACCENT)
	_feedback.custom_minimum_size.y = 14
	root.add_child(_feedback)
	_update_action_hint()
	_wire_focus()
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
	column.add_child(_build_context())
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


# Context actions are ordinary focusable buttons, so the same D-pad graph that
# reaches the grid also reaches split, multi-selection and transfer. They call
# the existing container/world transactions; this panel owns no inventory rule.
func _build_context() -> Control:
	var column := VBoxContainer.new()
	column.name = "InventoryContext"
	column.add_theme_constant_override("separation", 3)
	var selection_row := HBoxContainer.new()
	selection_row.add_theme_constant_override("separation", 4)
	column.add_child(selection_row)
	_multi_button = _context_button(selection_row, "MULTI OFF", _toggle_multi)
	_context_button(selection_row, "TOUT", _select_all)
	_context_button(selection_row, "EFFACER", _clear_selection)
	_selection_label = _label("SÉL 0", 9, Palette.MUTED)
	_selection_label.custom_minimum_size.x = 38
	selection_row.add_child(_selection_label)
	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 4)
	column.add_child(action_row)
	_context_button(action_row, "−", _split_less)
	_split_label = _label("QTÉ 1", 9, Palette.TEXT)
	_split_label.custom_minimum_size.x = 38
	_split_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action_row.add_child(_split_label)
	_context_button(action_row, "+", _split_more)
	_split_button = _context_button(action_row, "DIVISER", _split_focused)
	var drop_row := HBoxContainer.new()
	drop_row.add_theme_constant_override("separation", 4)
	column.add_child(drop_row)
	_drop_selection_button = _context_button(drop_row, "DÉPOSER", _drop_selection_to_world)
	_transfer_button = _context_button(drop_row, "TRANSFÉRER", _transfer_selection)
	_transfer_button.visible = _transfer_container != null
	return column


func _context_button(parent: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 28
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 9)
	button.pressed.connect(action)
	parent.add_child(button)
	_context_controls.append(button)
	return button



func _build_hud() -> void:
	_hud = Hud.new()
	add_child(_hud)
	_hud.setup(_pause)


func _make_slot(quick: bool, index: int, minimum: Vector2) -> ItemSlot:
	var slot := ItemSlot.new()
	slot.configure(quick, index, minimum, _payload, _can_drop, _drop)
	slot.pressed.connect(_press_slot.bind(quick, index))
	slot.focus_entered.connect(_focus_slot.bind(quick, index))
	slot.mouse_entered.connect(_hover.bind(quick, index))
	slot.mouse_exited.connect(_unhover.bind(quick, index))
	return slot


# Spatial neighbours are not enough for two different layouts in one panel:
# the grid wraps inside its rows, then drops into the six-cell strip, and the
# strip climbs back to the last row. Explicit paths keep D-pad order stable.
func _wire_focus() -> void:
	for index in range(_slots.size()):
		var slot := _slots[index]
		var row := index / _columns
		var column := index % _columns
		var left := index - 1 if column > 0 else index + _columns - 1
		var right := index + 1 if column < _columns - 1 else index - (_columns - 1)
		_link_focus(slot, &"left", _slots[left])
		_link_focus(slot, &"right", _slots[right])
		if row > 0:
			_link_focus(slot, &"top", _slots[index - _columns])
		if row < _rows - 1:
			_link_focus(slot, &"bottom", _slots[index + _columns])
		else:
			_link_focus(slot, &"bottom", _shortcuts[mini(column, _shortcuts.size() - 1)])
	for index in range(_shortcuts.size()):
		var shortcut := _shortcuts[index]
		_link_focus(shortcut, &"left", _shortcuts[(index + _shortcuts.size() - 1) % _shortcuts.size()])
		_link_focus(shortcut, &"right", _shortcuts[(index + 1) % _shortcuts.size()])
		var column := mini(index, _columns - 1)
		var bag_index := (_rows - 1) * _columns + column
		if bag_index < _slots.size():
			_link_focus(shortcut, &"top", _slots[bag_index])
	var context := _visible_context_controls()
	if context.is_empty():
		return
	for index in range(context.size()):
		var control := context[index]
		_link_focus(control, &"top", context[index - 1] if index > 0 else _shortcuts[0])
		_link_focus(control, &"bottom", context[index + 1]
			if index + 1 < context.size() else _shortcuts[_shortcuts.size() - 1])
		var column := mini(index, _columns - 1)
		var bag_index := (_rows - 1) * _columns + column
		if bag_index < _slots.size():
			_link_focus(control, &"left", _slots[bag_index])
	for shortcut in _shortcuts:
		_link_focus(shortcut, &"bottom", context[0])


func _visible_context_controls() -> Array[Button]:
	var controls: Array[Button] = []
	for control in _context_controls:
		if control.visible:
			controls.append(control)
	return controls


func _link_focus(control: Control, side: StringName, target: Control) -> void:
	if target != null:
		control.set(&"focus_neighbor_" + String(side), control.get_path_to(target))


func _focus_initial_slot() -> void:
	if _slots.is_empty():
		return
	var target: ItemSlot = null
	if _focused_index >= 0:
		target = _focus_control(_focused_quick, _focused_index)
	if target == null:
		for index in range(_slots.size()):
			if not _bag.slot(index).is_empty():
				_focused_quick = false
				_focused_index = index
				target = _slots[index]
				break
	if target == null:
		_focused_quick = false
		_focused_index = 0
		target = _slots[0]
	target.grab_focus()


func _focus_control(quick: bool, index: int) -> ItemSlot:
	var controls := _shortcuts if quick else _slots
	if index < 0 or index >= controls.size():
		return null
	return controls[index]


func _focus_slot(quick: bool, index: int) -> void:
	_focused_quick = quick
	_focused_index = index
	# A pad focus move wins over a stale pointer hover; moving the mouse again
	# restores hover preview through _hover().
	_hovered_id = 0
	_focused_id = _stack_id(quick, index)
	_update_details()
	_refresh_context()


func _stack_id(quick: bool, index: int) -> int:
	var stack := _quickbar.resolve(index) if quick else _bag.slot(index)
	return int(stack.get("instance_id", 0))


func _update_action_hint() -> void:
	if _action_hint == null:
		return
	_action_hint.text = "%s · ACTIVER   %s · DÉPLACER   %s · DÉPOSER   %s · RETOUR" % [
		_gamepad_label(&"ui_accept", "A / Croix"), _gamepad_label(INTERACT, "Y / Triangle"),
		_gamepad_label(&"reload", "X / Carré"), _gamepad_label(&"ui_cancel", "B / Rond")]


static func _gamepad_label(action: StringName, fallback: String) -> String:
	var event := InputBindings.primary_event(action, InputBindings.Device.GAMEPAD)
	return InputBindings.describe(event) if event != null else fallback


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
		var instance_id := _stack_id(false, index)
		_selected_id = instance_id
		if not _multi_select:
			_selection.clear()
			if instance_id != 0:
				_selection.append(instance_id)
		_refresh()


# A click or ui_accept on a slot selects; when a move is pending the same press
# is the destination. The actual transfer stays in _drop(), so every path keeps
# the container and quickbar transaction rules.
func _press_slot(quick: bool, index: int) -> void:
	if not _move_source.is_empty():
		_complete_move(quick, index)
		return
	if _multi_select and not quick:
		_toggle_selection(index)
		return
	var control := _focus_control(quick, index)
	if control != null:
		control.grab_focus()
	_select(quick, index)


# Multi-selection mirrors the historical lab: whole-stack identity selection,
# no implicit split or merge. It is only meaningful for bag slots; quickbar
# cells keep their equip/bind behaviour.
func _toggle_selection(index: int) -> void:
	var instance_id := _stack_id(false, index)
	if instance_id == 0:
		_flash("AUCUN OBJET")
		return
	if _selection.has(instance_id):
		_selection.erase(instance_id)
	else:
		_selection.append(instance_id)
	_selected_id = _selection[0] if _selection.size() == 1 else 0
	_refresh()


func _toggle_multi() -> void:
	_multi_select = not _multi_select
	if not _multi_select and _selection.size() > 1:
		_selection.resize(1)
		_selected_id = _selection[0]
	_refresh()


func _select_all() -> void:
	_multi_select = true
	_selection.clear()
	for index in range(_slots.size()):
		var instance_id := _stack_id(false, index)
		if instance_id != 0:
			_selection.append(instance_id)
	_selected_id = 0
	_refresh()


func _clear_selection() -> void:
	_selection.clear()
	_selected_id = 0
	_multi_select = false
	_refresh()


func _selected_ids_for_action() -> Array[int]:
	if not _selection.is_empty():
		return _selection.duplicate()
	var instance_id := _stack_id(_focused_quick, _focused_index)
	return [instance_id] if instance_id != 0 else []


func _split_less() -> void:
	_split_quantity = maxi(1, _split_quantity - 1)
	_refresh_context()


func _split_more() -> void:
	_split_quantity = mini(_split_max(), _split_quantity + 1)
	_refresh_context()


func _split_max() -> int:
	if _focused_quick:
		return 1
	var stack := _bag.slot(_focused_index)
	return maxi(1, int(stack.get("quantity", 1)) - 1)


# Existing split transaction: transfer_to already supports a partial quantity
# and requires a fresh authority identity for a new stack. The solo overlay is
# the local authority, so it allocates the next container-local identity.
func _split_focused() -> void:
	if _focused_quick:
		_flash("SÉLECTIONNER UNE PILE DU SAC")
		return
	var stack := _bag.slot(_focused_index)
	var quantity := _split_quantity
	if stack.is_empty() or quantity < 1 or quantity >= int(stack["quantity"]):
		_flash("QUANTITÉ INVALIDE")
		return
	var destination := _bag.first_free_slot()
	if destination < 0:
		_flash("SAC PLEIN")
		return
	var new_instance_id := _next_instance_id()
	var result := _bag.transfer_to(_bag, _focused_index, destination,
		int(stack["instance_id"]), quantity, new_instance_id)
	if result != Bag.Result.ACCEPTED:
		_flash("DIVISION REFUSÉE")
		return
	_split_quantity = 1
	_focus_slot(false, destination)
	_focus_control(false, destination).grab_focus()
	_refresh()
	_flash("PILE DIVISÉE")


func _next_instance_id() -> int:
	var candidate := 1
	for index in range(_bag.capacity()):
		var instance_id := int(_bag.slot(index).get("instance_id", 0))
		candidate = maxi(candidate, instance_id + 1)
	return candidate


func _drop_selection_to_world() -> void:
	var ids := _selected_ids_for_action()
	if ids.is_empty():
		_flash("AUCUNE SÉLECTION")
		return
	var dropped := 0
	for instance_id in ids.duplicate():
		var source := _bag.find_instance(instance_id)
		if source < 0:
			continue
		var data := {"quick": false, "index": source, "id": instance_id}
		if not _probe_world_drop(data):
			continue
		_drop_world(data)
		dropped += 1
	_selection.clear()
	_selected_id = 0
	_refresh()
	_flash("DÉPOSÉS %d/%d" % [dropped, ids.size()])


func _transfer_selection() -> void:
	if _transfer_container == null:
		_flash("AUCUN CONTENEUR CIBLE")
		return
	var ids := _selected_ids_for_action()
	if ids.is_empty():
		_flash("AUCUNE SÉLECTION")
		return
	var free_slots: Array[int] = []
	for index in range(_transfer_container.capacity()):
		if _transfer_container.slot(index).is_empty():
			free_slots.append(index)
	if free_slots.size() < ids.size():
		_flash("CONTENEUR PLEIN")
		return
	var selection: Array[Dictionary] = []
	for index in range(ids.size()):
		var source := _bag.find_instance(ids[index])
		var stack := _bag.slot(source)
		if stack.is_empty():
			_flash("SÉLECTION PÉRIMÉE")
			return
		selection.append({"source": source, "destination": free_slots[index],
			"instance_id": ids[index], "quantity": stack["quantity"]})
	if _bag.transfer_group_to(_transfer_container, selection) != Bag.Result.ACCEPTED:
		_flash("TRANSFERT REFUSÉ")
		return
	_selection.clear()
	_selected_id = 0
	_refresh()
	_flash("SÉLECTION TRANSFÉRÉE")



func _begin_move() -> void:
	if not _move_source.is_empty():
		_back()
		return
	if _focused_index < 0:
		_flash("AUCUN OBJET")
		return
	var data := _payload(_focused_quick, _focused_index)
	if data.is_empty():
		_flash("AUCUN OBJET")
		return
	_move_source = data.duplicate()
	_flash("DÉPLACER — choisir une destination")


func _complete_move(quick: bool, index: int) -> void:
	var data := _move_source
	_move_source = {}
	if data.get("quick", false) == quick and int(data.get("index", -1)) == index:
		_flash("DÉPLACEMENT ANNULÉ")
		return
	var moved := _drop(quick, index, data)
	var control := _focus_control(quick, index)
	if control != null:
		control.grab_focus()
	if moved and not quick:
		_flash("DÉPLACÉ")


func _back() -> void:
	if not _move_source.is_empty():
		_move_source = {}
		_flash("DÉPLACEMENT ANNULÉ")
		return
	_close()


func _drop_focused_to_world() -> void:
	if _focused_index < 0:
		_flash("AUCUN OBJET")
		return
	var data := _payload(_focused_quick, _focused_index)
	if data.is_empty():
		_flash("AUCUN OBJET")
		return
	if _world == null or not _probe_world_drop(data):
		_flash("DÉPÔT IMPOSSIBLE — viser un sol libre")
		return
	_drop_world(data)


# A click on a shortcut equips what it holds: the firearm for 1-2, a tool for
# 3-6. Clicking the cell that is already active puts the hands free. Giving an
# item to a cell goes through the move flow (Y, then A) or pointer drag.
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


func _drop(quick: bool, index: int, data: Variant) -> bool:
	if not _can_drop(quick, index, data):
		return false
	if quick:
		var binding := _quickbar.exchange(data["index"], index) if data["quick"] \
			else _quickbar.bind_slot(index, data["id"])
		if binding == Quickbar.Result.ACCEPTED:
			_active = index
		_flash("ASSIGNÉ" if binding == Quickbar.Result.ACCEPTED else "REFUSÉ")
		_refresh()
		return binding == Quickbar.Result.ACCEPTED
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
	return result == Bag.Result.ACCEPTED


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


func _revalidate_move_source() -> void:
	if _move_source.is_empty():
		return
	var source_quick: bool = _move_source.get("quick", false)
	var source_index: int = _move_source.get("index", -1)
	if _payload(source_quick, source_index) != _move_source:
		_move_source = {}
		_flash("DÉPLACEMENT ANNULÉ")


func _refresh() -> void:
	_quickbar.reconcile()
	if _equipment != null:
		# Moving or dropping the carried tool must not leave a stale reference.
		_equipment.reconcile()
		# Single source of truth: a carried firearm always wins, whatever brought
		# it back (a weapon key, a respawn), so the two can never show at once.
		if is_instance_valid(_weapon) and _weapon.equipped:
			_equipment.holster()
	_revalidate_move_source()
	for index in range(_selection.size() - 1, -1, -1):
		if _bag.find_instance(_selection[index]) < 0:
			_selection.remove_at(index)
	if _selected_id != 0 and _bag.find_instance(_selected_id) < 0:
		_selected_id = 0
	if _focused_index >= 0:
		_focused_id = _stack_id(_focused_quick, _focused_index)
	if _active >= 2 and _quickbar.resolve(_active).is_empty():
		# The assigned item left the bag: its cell must not stay lit.
		_active = 0
	_update_view()
	for index in range(_slots.size()):
		var stack := _bag.slot(index)
		_show_stack(_slots[index], stack, "", _is_selected_id(int(stack.get("instance_id", 0))))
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
	_refresh_context()


func _is_selected_id(instance_id: int) -> bool:
	return instance_id != 0 and (_selection.has(instance_id) or _selected_id == instance_id)


func _refresh_context() -> void:
	if _multi_button == null:
		return
	_multi_button.text = "MULTI ON" if _multi_select else "MULTI OFF"
	_selection_label.text = "SÉL %d" % _selection.size()
	var maximum := _split_max()
	_split_quantity = clampi(_split_quantity, 1, maximum)
	_split_label.text = "QTÉ %d" % _split_quantity
	var stack := _bag.slot(_focused_index) if not _focused_quick and _focused_index >= 0 else {}
	var can_split := not stack.is_empty() and int(stack.get("quantity", 0)) > 1
	_split_button.text = "DIVISER" if can_split else "DIV. —"
	if _transfer_button != null:
		_transfer_button.visible = _transfer_container != null
	if _drop_selection_button != null:
		_drop_selection_button.text = "DÉPOSER SÉL." if not _selection.is_empty() else "DÉPOSER"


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
		_update_action_hint()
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
	# Pointer hover answers first; otherwise the focused slot, then the last
	# explicit selection, keeps the details column useful to both devices.
	var preview := _hovered_id if _hovered_id != 0 else (
		_focused_id if _focused_id != 0 else _selected_id)
	var stack := _bag.slot(_bag.find_instance(preview))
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
	if _grenade_view != null and _grenades != null:
		var grenade := _grenades.held()
		_grenade_view.call("present", str(grenade.get("item_id", "")))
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
