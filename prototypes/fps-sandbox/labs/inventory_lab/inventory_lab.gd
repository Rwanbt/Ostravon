extends Control

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Quickbar = preload("res://systems/inventory/inventory_quickbar.gd")
const SLOT_LABELS: Array[String] = ["ARME 1", "ARME 2", "OUTIL", "SOIN", "BOUCLIER", "LIBRE"]
const ACCENT := Color("80b7af")
const MUTED := Color("9aaeb5")

var _catalog := Catalog.new()
var _bag: Bag
var _quickbar: Quickbar
var _selected_id: int = 0
var _bag_buttons: Array[Button] = []
var _quick_buttons: Array[Button] = []
var _capacity_label: Label
var _weight: ProgressBar
var _detail: Label
var _status: Label


func _ready() -> void:
	_build_ui()
	_reset_lab()


func _reset_lab() -> void:
	if _catalog.load_file("res://systems/inventory/lab_items.json") != OK:
		_status.text = _catalog.last_error
		return
	_bag = Bag.new()
	if _bag.configure(_catalog, 16, 30000) != OK:
		_status.text = "Impossible de configurer le sac."
		return
	_quickbar = Quickbar.new(_bag)
	var ids: Array[String] = ["lab_pistol", "lab_tool", "lab_bandage", "lab_shield_cell",
		"lab_component", "lab_ammo", "lab_cell", "lab_pistol"]
	var quantities: Array[int] = [1, 1, 5, 2, 12, 60, 3, 1]
	for index in range(ids.size()):
		if _bag.insert(index, index + 1, ids[index], quantities[index]) != Bag.Result.ACCEPTED:
			_status.text = "Échec de préparation du sac."
			return
	for index in range(5):
		var instance_id: int = [1, 8, 2, 3, 4][index]
		if _quickbar.bind_slot(index, instance_id) != Quickbar.Result.ACCEPTED:
			_status.text = "Échec de préparation des raccourcis."
			return
	_selected_id = 0
	_refresh("Sélectionner un objet, puis un emplacement rapide pour l'assigner.")


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color("111a20")
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for edge: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 20)
	scroll.add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)
	root.add_child(_label("OSTRAVON   /   LABORATOIRE INVENTAIRE", 15, ACCENT))
	var header := HBoxContainer.new()
	root.add_child(header)
	var title := _label("INVENTAIRE", 30, Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var reset := Button.new()
	reset.text = "Réinitialiser le laboratoire"
	reset.pressed.connect(_reset_lab)
	header.add_child(reset)
	root.add_child(_label("ACCÈS RAPIDE   /   RÉFÉRENCES DU SAC", 15, MUTED))
	var quick_row := HBoxContainer.new()
	quick_row.add_theme_constant_override("separation", 6)
	root.add_child(quick_row)
	for index in range(Quickbar.SLOT_COUNT):
		var button := _slot_button(Vector2(108, 78))
		button.pressed.connect(_select_quick_slot.bind(index))
		_quick_buttons.append(button)
		quick_row.add_child(button)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var storage := VBoxContainer.new()
	storage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	storage.add_theme_constant_override("separation", 8)
	body.add_child(storage)
	_capacity_label = _label("", 17, Color.WHITE)
	storage.add_child(_capacity_label)
	_weight = ProgressBar.new()
	_weight.max_value = 30000
	_weight.show_percentage = false
	_weight.custom_minimum_size.y = 8
	_weight.add_theme_stylebox_override("fill", _style(ACCENT, ACCENT))
	_weight.add_theme_stylebox_override("background", _style(Color("29343b"), Color("29343b")))
	storage.add_child(_weight)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	storage.add_child(grid)
	for index in range(16):
		var button := _slot_button(Vector2(108, 74))
		button.pressed.connect(_select_bag_slot.bind(index))
		_bag_buttons.append(button)
		grid.add_child(button)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 220
	side.add_theme_constant_override("separation", 10)
	body.add_child(side)
	side.add_child(_label("OBJET SÉLECTIONNÉ", 15, MUTED))
	_detail = _label("", 18, Color.WHITE)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_detail)
	_status = _label("", 15, ACCENT)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_status)
	root.add_child(_label("Prototype local • Images, déplacement, sélection multiple et commandes personnalisables à venir.", 13, MUTED))


func _select_bag_slot(index: int) -> void:
	if _bag == null or _quickbar == null:
		return
	var stack := _bag.slot(index)
	var instance_id: int = stack.get("instance_id", 0)
	_selected_id = 0 if instance_id == _selected_id else instance_id
	_refresh("Objet sélectionné." if _selected_id != 0 else "Sélection annulée.")


func _select_quick_slot(index: int) -> void:
	if _quickbar == null:
		return
	if _selected_id == 0:
		_refresh("Sélectionner d'abord un objet dans le sac.")
		return
	var result := _quickbar.bind_slot(index, _selected_id)
	_refresh("Raccourci assigné." if result == Quickbar.Result.ACCEPTED
		else "Assignation refusée : objet incompatible ou absent.")


func _refresh(message: String) -> void:
	_quickbar.reconcile()
	var used: int = 0
	for index in range(_bag_buttons.size()):
		var stack := _bag.slot(index)
		var button := _bag_buttons[index]
		button.text = "%02d\nLIBRE" % (index + 1) if stack.is_empty() else _stack_text(stack)
		var selected: bool = _selected_id != 0 and stack.get("instance_id", 0) == _selected_id
		button.add_theme_stylebox_override("normal", _style(Color("293e43") if selected else Color("1b282f"),
			ACCENT if selected else Color("41535b")))
		if not stack.is_empty():
			used += 1
	for index in range(_quick_buttons.size()):
		var stack := _quickbar.resolve(index)
		_quick_buttons[index].text = "%d  %s\n%s" % [index + 1, SLOT_LABELS[index],
			"—" if stack.is_empty() else _stack_text(stack)]
	_capacity_label.text = "SAC   %d / %d     |     %.2f / %.2f kg" % [used, _bag.capacity(),
		_bag.weight_grams() / 1000.0, _bag.max_weight_grams() / 1000.0]
	_weight.max_value = _bag.max_weight_grams()
	_weight.value = _bag.weight_grams()
	var selected_stack := _bag.slot(_bag.find_instance(_selected_id))
	if selected_stack.is_empty():
		_detail.text = "Aucun objet sélectionné."
	else:
		var definition := _catalog.definition(selected_stack["item_id"])
		_detail.text = "%s\n\nQuantité : %d / %d\nMasse : %.2f kg\n\n%s" % [definition["display_name"],
			selected_stack["quantity"], definition["max_stack"],
			int(selected_stack["quantity"]) * int(selected_stack["unit_weight_grams"]) / 1000.0,
			definition["description"]]
	_status.text = message


func _stack_text(stack: Dictionary) -> String:
	var definition := _catalog.definition(stack["item_id"])
	return "%s\n×%d" % [definition.get("display_name", stack["item_id"]), stack["quantity"]]


func _slot_button(minimum: Vector2) -> Button:
	var button := Button.new()
	button.custom_minimum_size = minimum
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_stylebox_override("normal", _style(Color("1b282f"), Color("41535b")))
	button.add_theme_stylebox_override("hover", _style(Color("293e43"), ACCENT))
	button.add_theme_stylebox_override("pressed", _style(Color("293e43"), ACCENT))
	button.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, ACCENT, 2))
	return button


func _label(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _style(fill: Color, outline: Color, width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = outline
	style.set_border_width_all(width)
	style.set_corner_radius_all(3)
	style.set_content_margin(SIDE_LEFT, 5)
	style.set_content_margin(SIDE_RIGHT, 5)
	style.set_content_margin(SIDE_TOP, 5)
	style.set_content_margin(SIDE_BOTTOM, 5)
	return style
