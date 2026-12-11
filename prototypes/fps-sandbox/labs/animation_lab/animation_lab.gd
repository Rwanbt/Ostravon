extends Control
## Animation-only laboratory. No dependency on grooming implementation or UI.
const DNA = preload("res://systems/character/human_dna.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const Retarget = preload("res://systems/character/animation/human_retarget.gd")
const PreviewStage = preload("res://labs/shared/human_preview_stage.gd")
var identity: RefCounted = DNA.new()
var appearance: RefCounted = Appearance.new()
var preview: PreviewStage = PreviewStage.new()
var retarget: RefCounted = Retarget.new()
var clip_menu: OptionButton
var play_toggle: CheckButton
var phase: HSlider
var status: Label
var morph_controls: Dictionary[String,HSlider] = {}
var ready_to_sample: bool = false

func _ready() -> void:
	var background := ColorRect.new()
	background.color = Color("#12171d")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var layout := HBoxContainer.new()
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.offset_left=16
	layout.offset_right=-16
	layout.offset_top=16
	layout.offset_bottom=-16
	layout.add_theme_constant_override("separation",16)
	add_child(layout)
	var sidebar := VBoxContainer.new()
	sidebar.custom_minimum_size.x=300
	layout.add_child(sidebar)
	var title := Label.new()
	title.text="OSTRAVON / ANIMATION LAB"
	title.add_theme_font_size_override("font_size",20)
	sidebar.add_child(title)
	var note := Label.new()
	note.text="Anatomy + animation · no groom backend"
	sidebar.add_child(note)
	var column := VBoxContainer.new()
	column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	column.size_flags_vertical=Control.SIZE_EXPAND_FILL
	layout.add_child(column)
	preview.build(column)
	preview.container.gui_input.connect(_viewport_input)
	var view_row := HBoxContainer.new()
	column.add_child(view_row)
	for name: String in ["Front","Left","Right","Back","Top","Bottom"]:
		var button := Button.new()
		button.text=name
		view_row.add_child(button)
		button.pressed.connect(preview.view.bind(name))
	var frame_button := Button.new()
	frame_button.text="Frame body"
	view_row.add_child(frame_button)
	frame_button.pressed.connect(func() -> void: preview.frame(Vector3(0,0.9,0),3.2,true))
	var hint := Label.new()
	hint.text="Right drag: orbit · Middle drag: pan · Wheel: zoom"
	column.add_child(hint)
	status=Label.new()
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	sidebar.add_child(status)
	if not appearance.bind_model(preview.model) or not appearance.apply(identity):
		status.text="Human asset binding failed"
		return
	if not retarget.bind(preview.stage,appearance.adaptive_rig.skeleton):
		status.text="Animation mapping failed"
		return
	clip_menu=OptionButton.new()
	clip_menu.add_item("Rest pose")
	for clip: String in retarget.clips():
		clip_menu.add_item(clip)
	sidebar.add_child(clip_menu)
	clip_menu.item_selected.connect(select_clip)
	play_toggle=CheckButton.new()
	play_toggle.text="Play / loop"
	play_toggle.disabled=true
	sidebar.add_child(play_toggle)
	phase=HSlider.new()
	phase.max_value=1.0
	phase.step=0.001
	phase.editable=false
	sidebar.add_child(phase)
	phase.value_changed.connect(scrub)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	sidebar.add_child(scroll)
	var controls := VBoxContainer.new()
	controls.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(controls)
	for key: String in ["height","gender","weight","muscle","proportions","shoulders","head_width","head_height","chin_width"]:
		var label := Label.new()
		label.text=key.replace("_"," ").capitalize()
		controls.add_child(label)
		var slider := HSlider.new()
		slider.min_value=-1.0
		slider.max_value=1.0
		slider.step=0.01
		controls.add_child(slider)
		morph_controls[key]=slider
		slider.value_changed.connect(_change_morph.bind(key))
	var reset_button := Button.new()
	reset_button.text="Reset morphology"
	sidebar.add_child(reset_button)
	reset_button.pressed.connect(_reset_morphs)
	ready_to_sample=true
	status.text="Ready · 53 bones · %d clips"%retarget.clips().size()

func _viewport_input(event: InputEvent) -> void:
	if preview.handle_input(event):
		preview.container.accept_event()

func _process(delta: float) -> void:
	if ready_to_sample and play_toggle.button_pressed and clip_menu.selected>0:
		if retarget.advance(delta):
			phase.set_value_no_signal(retarget.time_seconds()/maxf(retarget.duration_seconds(),0.001))
			appearance.publish_pose(delta)

func select_clip(index: int) -> void:
	if not ready_to_sample or index<0 or index>=clip_menu.item_count:
		return
	clip_menu.select(index)
	play_toggle.button_pressed=false
	play_toggle.disabled=index==0
	phase.editable=index>0
	phase.set_value_no_signal(0.0)
	if index==0:
		retarget.rest()
	elif not retarget.select_clip(StringName(clip_menu.get_item_text(index))):
		status.text="Cannot sample selected animation"
		select_clip(0)
		return
	appearance.publish_pose()

func scrub(value: float) -> void:
	if ready_to_sample and clip_menu.selected>0:
		phase.set_value_no_signal(value)
		retarget.sample(clampf(value,0.0,1.0)*retarget.duration_seconds())
		appearance.publish_pose()

func _change_morph(value: float, key: String) -> void:
	if identity.set_morph(key,value) and appearance.apply_anatomy(identity):
		retarget.resample()
		appearance.publish_pose()

func _reset_morphs() -> void:
	identity=DNA.new()
	for slider: HSlider in morph_controls.values():
		slider.set_value_no_signal(0.0)
	appearance.apply_anatomy(identity)
	retarget.resample()
	appearance.publish_pose()
