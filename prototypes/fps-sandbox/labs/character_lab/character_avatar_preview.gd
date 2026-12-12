extends Control
## Integration preview independent of Animation Lab's diagnostic A/B controls.
const Stage = preload("res://labs/shared/human_preview_stage.gd")
const Avatar = preload("res://systems/character/human_preview_avatar.gd")
const Profile = preload("res://systems/character/human_character_profile.gd")
var profile: RefCounted = Profile.new()
var preview: Stage = Stage.new()
var avatar: Avatar
var clip_menu: OptionButton
var play_toggle: CheckButton
var phase: HSlider
var status: Label
var _profile_key: Dictionary = {}
var _ready_ui: bool = false

func _ready() -> void:
	var layout := VBoxContainer.new()
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.offset_left = 12
	layout.offset_top = 8
	layout.offset_right = -12
	layout.offset_bottom = -8
	add_child(layout)
	var row := HBoxContainer.new()
	layout.add_child(row)
	clip_menu = OptionButton.new()
	clip_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(clip_menu)
	clip_menu.item_selected.connect(select_clip)
	play_toggle = CheckButton.new()
	play_toggle.text = "Lecture"
	row.add_child(play_toggle)
	phase = HSlider.new()
	phase.max_value = 1.0
	phase.step = 0.001
	phase.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(phase)
	phase.value_changed.connect(scrub)
	for item: Array in [["Corps",Vector3(0,0.9,0),3.2],["Tête",Vector3(0,1.58,0),0.72]]:
		var button := Button.new()
		button.text = item[0]
		button.pressed.connect(preview.frame.bind(item[1],item[2],true))
		row.add_child(button)
	preview.build(layout)
	# Replace the stage's placeholder with our reusable, owned avatar.
	preview.model.free()
	preview.model = null
	preview.container.gui_input.connect(func(event: InputEvent) -> void:
		if preview.handle_input(event):
			preview.container.accept_event()
	)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(status)
	_ready_ui = true
	set_process(true)
	set_profile(profile)

func set_profile(source: RefCounted) -> bool:
	var candidate: RefCounted = source.snapshot() if source!=null else null
	if candidate==null:
		return false
	if not _ready_ui:
		profile = candidate
		return true
	var key: Dictionary = candidate.to_dictionary()
	if is_instance_valid(avatar) and key==_profile_key:
		return true
	var next := Avatar.new()
	preview.pivot.add_child(next)
	if not next.initialize_profile(candidate,4,true,true):
		next.free()
		status.text = "Préparation refusée · avatar précédent conservé."
		return false
	if is_instance_valid(avatar):
		avatar.free()
	avatar = next
	profile = candidate
	_profile_key = key
	clip_menu.clear()
	clip_menu.add_item("Repos")
	for clip: String in avatar.clips():
		clip_menu.add_item(clip)
	clip_menu.select(0)
	play_toggle.set_pressed_no_signal(false)
	play_toggle.disabled = true
	phase.set_value_no_signal(0.0)
	phase.editable = false
	var report: Dictionary = avatar.status()
	status.text = "Avatar partagé · %d os · %d clips · %s · %d fibres · %.0f ms préparation. Mouvement capillaire rigide, sans collisions."%[avatar.skeleton.get_bone_count(),avatar.clips().size(),report.hair_mode,report.source_count,report.prepare_ms]
	if not report.fallback_reason.is_empty():
		status.text += " Repli : "+report.fallback_reason
	return true

func select_clip(index: int) -> void:
	if not is_instance_valid(avatar) or index<0 or index>=clip_menu.item_count:
		return
	clip_menu.select(index)
	phase.set_value_no_signal(0.0)
	if index==0:
		avatar.rest()
		play_toggle.set_pressed_no_signal(false)
		play_toggle.disabled = true
		phase.editable = false
		return
	if not avatar.select_clip(StringName(clip_menu.get_item_text(index))):
		select_clip(0)
		return
	play_toggle.disabled = false
	phase.editable = true

func scrub(value: float) -> void:
	if is_instance_valid(avatar) and clip_menu.selected>0:
		avatar.sample(value*avatar.retarget.duration_seconds())

func _process(delta: float) -> void:
	if not is_instance_valid(avatar) or not play_toggle.button_pressed or clip_menu.selected<=0:
		return
	if not avatar.advance(delta):
		play_toggle.set_pressed_no_signal(false)
		return
	var duration: float = maxf(avatar.retarget.duration_seconds(),0.0001)
	phase.set_value_no_signal(avatar.retarget.time_seconds()/duration)
	if not avatar.retarget.clip_loops(avatar.retarget.selected_clip()) and avatar.retarget.time_seconds()>=duration:
		play_toggle.set_pressed_no_signal(false)
