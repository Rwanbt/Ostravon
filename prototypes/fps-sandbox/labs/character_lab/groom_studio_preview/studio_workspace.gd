extends VBoxContainer
## Persistent navigation and independent scroll positions for the editor.
## Pages own existing controls; switching never changes the groom document.
signal page_changed(index: int)
enum Page { SCULPT, GROUPS, START, RENDER, PHYSICS, BODY }
const LABELS: Array[String] = ["Coiffer", "Groupes", "Départ", "Rendu", "Physique", "Corps"]
var pages: Array[VBoxContainer] = []
var scrolls: Array[ScrollContainer] = []
var buttons: Array[Button] = []
var active: int = -1
var brush_controls: VBoxContainer
var selection_only := CheckBox.new()
var document_summary: Label

func build() -> void:
	custom_minimum_size.x = 320
	add_theme_constant_override("separation",8)
	var navigation := GridContainer.new()
	navigation.columns = 3
	add_child(navigation)
	for index: int in LABELS.size():
		var button := Button.new()
		button.text = LABELS[index]
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size",13)
		navigation.add_child(button)
		button.pressed.connect(show_page.bind(index))
		buttons.append(button)
	document_summary = Label.new()
	document_summary.add_theme_font_size_override("font_size",12)
	document_summary.modulate = Color("#aabdc2")
	add_child(document_summary)
	brush_controls = VBoxContainer.new()
	brush_controls.add_theme_constant_override("separation",2)
	add_child(brush_controls)
	selection_only.text = "Limiter à la sélection"
	selection_only.tooltip_text = "Sélectionnez des mèches dans Groupes, puis coiffez uniquement ces guides."
	brush_controls.add_child(selection_only)
	for index: int in LABELS.size():
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.follow_focus = true
		add_child(scroll)
		var page := VBoxContainer.new()
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation",5)
		scroll.add_child(page)
		pages.append(page)
		scrolls.append(scroll)
		scroll.hide()
	show_page(Page.SCULPT)

func show_page(index: int) -> void:
	if index<0 or index>=pages.size():
		return
	for i: int in pages.size():
		buttons[i].set_pressed_no_signal(i==index)
		scrolls[i].visible = i==index
	brush_controls.visible = index==Page.SCULPT or index==Page.GROUPS
	if active!=index:
		active = index
		page_changed.emit(index)

func set_document_summary(guide_count: int, group_count: int) -> void:
	document_summary.text = "%d guides éditables · %d groupe(s)"%[guide_count,group_count]
