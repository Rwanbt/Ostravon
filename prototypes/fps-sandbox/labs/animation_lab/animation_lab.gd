extends Control
## Animation-only laboratory. No dependency on grooming implementation or UI.
const DNA = preload("res://systems/character/human_dna.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const Retarget = preload("res://systems/character/animation/human_retarget.gd")
const IdleGrounding = preload("res://systems/character/animation/human_idle_grounding.gd")
const PoseBlend = preload("res://systems/character/animation/human_pose_blend.gd")
const WalkVertical = preload("res://systems/character/animation/human_walk_vertical_ik.gd")
const PreviewStage = preload("res://labs/shared/human_preview_stage.gd")
const VisibilityBoundsPreview = preload("res://labs/animation_lab/visibility_bounds_preview.gd")
const WristMarkerPreview = preload("res://labs/animation_lab/wrist_marker_preview.gd")
const ReferenceGridPreview = preload("res://labs/animation_lab/reference_grid_preview.gd")
const REFERENCE_GRID_TOGGLE_KEY := KEY_G
const IDLE_GROUNDING_TOGGLE_KEY := KEY_I
const BLEND_PREVIEW_TOGGLE_KEY := KEY_B
const WALK_VERTICAL_TOGGLE_KEY := KEY_K
const WRIST_MARKER_TOGGLE_KEY := KEY_M
const BLEND_PREVIEW_DURATION_S := 0.2
## Visual ground reference at Y=0, disabled by default so the neutral lab and
## the reproducible baseline captures stay byte-identical. It is a visual aid
## only: no collision, no IK and no contact resolution.
@export var reference_grid_enabled: bool = false
## Grounding controls are hidden by default so baseline captures keep the
## original sidebar. Press I (or set this in the scene) to reveal the A/B.
@export var idle_grounding_controls_enabled: bool = false
## Unsynced blend preview is opt-in and hidden by default. The raw clip
## selection path stays byte-identical until the preview is explicitly enabled.
@export var blend_preview_controls_enabled: bool = false
## Walk vertical IK preview is opt-in and hidden by default. It only runs for a
## paused Walk pose at one of the four exact probe morphologies; with it off the
## raw clip and capture paths stay byte-identical.
@export var walk_vertical_controls_enabled: bool = false
## Fitted visibility bounds are opt-in, hidden and off by default. The raw
## default AABB path is unchanged until the control is enabled.
@export var visibility_bounds_controls_enabled: bool = false
## Neutral wrist-marker preview is opt-in, hidden and off by default. It solves
## both arms toward abstract sphere markers while paused; no contact or
## anatomical claim is made, and the raw clip path is untouched until enabled.
@export var wrist_marker_controls_enabled: bool = false
var identity: RefCounted = DNA.new()
var appearance: RefCounted = Appearance.new()
var preview: PreviewStage = PreviewStage.new()
var retarget: RefCounted = Retarget.new()
var idle_grounding: RefCounted = IdleGrounding.new()
var pose_blend: RefCounted = PoseBlend.new()
var walk_vertical: RefCounted = WalkVertical.new()
var reference_grid: Node3D
var reference_grid_preview: RefCounted = ReferenceGridPreview.new()
var clip_menu: OptionButton
var play_toggle: CheckButton
var phase: HSlider
var status: Label
var grounding_toggle: CheckButton
var grounding_status: Label
var blend_toggle: CheckButton
var blend_status: Label
var walk_vertical_toggle: CheckButton
var walk_vertical_status: Label
var wrist_marker_toggle: CheckButton
var wrist_marker_status: Label
var wrist_mode_menu: OptionButton
var visibility_bounds: RefCounted = VisibilityBoundsPreview.new()
var _grounding_applied: bool = false
var _blend_active: bool = false
var _walk_vertical_applied: bool = false
var _walk_vertical_result: Dictionary = {}
var _walk_vertical_key: String = ""
var wrist_marker: RefCounted = WristMarkerPreview.new()
var _wrist_marker_applied: bool = false
var _blend_elapsed: float = 0.0
var _blend_from_clip: String = ""
var _blend_from_phase: float = 0.0
var _blend_from_duration: float = 0.0
var _blend_from_loops: bool = false
var _blend_to_clip: String = ""
var _blend_to_duration: float = 0.0
var _blend_end_phase: float = 0.0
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
	reference_grid_preview.setup(preview.stage, reference_grid_enabled)
	reference_grid = reference_grid_preview.node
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
	play_toggle.toggled.connect(_on_play_toggled)
	phase=HSlider.new()
	phase.max_value=1.0
	phase.step=0.001
	phase.editable=false
	sidebar.add_child(phase)
	phase.value_changed.connect(scrub)
	grounding_toggle=CheckButton.new()
	grounding_toggle.text="Static Idle grounding (A/B)"
	grounding_toggle.disabled=true
	grounding_toggle.visible=idle_grounding_controls_enabled
	sidebar.add_child(grounding_toggle)
	grounding_toggle.toggled.connect(set_idle_grounding)
	grounding_status=Label.new()
	grounding_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	grounding_status.visible=idle_grounding_controls_enabled
	sidebar.add_child(grounding_status)
	grounding_status.text="Grounding: raw (B)"
	blend_toggle=CheckButton.new()
	blend_toggle.text="Unsynced blend preview (A/B)"
	blend_toggle.visible=blend_preview_controls_enabled
	sidebar.add_child(blend_toggle)
	blend_toggle.toggled.connect(set_blend_preview_enabled)
	blend_status=Label.new()
	blend_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	blend_status.visible=blend_preview_controls_enabled
	sidebar.add_child(blend_status)
	blend_status.text="Blend preview: off"
	walk_vertical_toggle=CheckButton.new()
	walk_vertical_toggle.text="Walk vertical IK preview (A/B)"
	walk_vertical_toggle.visible=walk_vertical_controls_enabled
	walk_vertical_toggle.disabled=true
	sidebar.add_child(walk_vertical_toggle)
	walk_vertical_toggle.toggled.connect(set_walk_vertical_preview)
	walk_vertical_status=Label.new()
	walk_vertical_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	walk_vertical_status.visible=walk_vertical_controls_enabled
	sidebar.add_child(walk_vertical_status)
	walk_vertical_status.text="Walk IK: raw (B)"
	wrist_marker_toggle=CheckButton.new()
	wrist_marker_toggle.text="Neutral wrist markers (M)"
	wrist_marker_toggle.visible=wrist_marker_controls_enabled
	wrist_marker_toggle.disabled=true
	sidebar.add_child(wrist_marker_toggle)
	wrist_marker_toggle.toggled.connect(set_wrist_marker_preview)
	wrist_marker_status=Label.new()
	wrist_marker_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	wrist_marker_status.visible=wrist_marker_controls_enabled
	sidebar.add_child(wrist_marker_status)
	wrist_marker_status.text="Wrist markers: hidden (M)"
	wrist_mode_menu=OptionButton.new()
	wrist_mode_menu.add_item("Global wrist orientation")
	wrist_mode_menu.add_item("Sampled forearm-relative")
	wrist_mode_menu.selected=0
	wrist_mode_menu.visible=wrist_marker_controls_enabled
	sidebar.add_child(wrist_mode_menu)
	wrist_mode_menu.item_selected.connect(_on_wrist_orientation_mode_selected)
	visibility_bounds.setup(self, sidebar, visibility_bounds_controls_enabled)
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
	if not wrist_marker.setup(preview.stage, appearance.adaptive_rig.skeleton, appearance.body_mesh()):
		wrist_marker_toggle.disabled=true
		wrist_marker_status.text="Wrist markers unavailable: controller setup failed"
	else:
		wrist_marker_toggle.disabled=false
	ready_to_sample=true
	status.text="Ready · 53 bones · %d clips"%retarget.clips().size()
	_update_grounding_availability()
	_update_walk_vertical_availability()

func _viewport_input(event: InputEvent) -> void:
	if preview.handle_input(event):
		preview.container.accept_event()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == REFERENCE_GRID_TOGGLE_KEY:
			set_reference_grid(not reference_grid_visible())
			get_viewport().set_input_as_handled()
		elif event.keycode == IDLE_GROUNDING_TOGGLE_KEY:
			toggle_idle_grounding()
			get_viewport().set_input_as_handled()
		elif event.keycode == BLEND_PREVIEW_TOGGLE_KEY:
			set_blend_preview_controls_visible(true)
			set_blend_preview_enabled(not blend_preview_enabled())
			get_viewport().set_input_as_handled()
		elif event.keycode == WALK_VERTICAL_TOGGLE_KEY:
			set_walk_vertical_controls_visible(true)
			set_walk_vertical_preview(not walk_vertical_preview_enabled())
			get_viewport().set_input_as_handled()
		elif event.keycode == WRIST_MARKER_TOGGLE_KEY:
			set_wrist_marker_controls_visible(true)
			set_wrist_marker_preview(not wrist_marker_preview_enabled())
			get_viewport().set_input_as_handled()

func set_grounding_controls_visible(enabled: bool) -> void:
	if grounding_toggle != null:
		grounding_toggle.visible = enabled
	if grounding_status != null:
		grounding_status.visible = enabled

func toggle_idle_grounding() -> void:
	set_grounding_controls_visible(true)
	set_idle_grounding(not _grounding_applied)
	if grounding_toggle != null:
		grounding_toggle.set_pressed_no_signal(_grounding_applied)

func set_reference_grid(enabled: bool) -> void:
	reference_grid_preview.set_enabled(enabled)

func reference_grid_visible() -> bool:
	return reference_grid_preview.visible()

func _process(delta: float) -> void:
	if _blend_active:
		advance_blend_preview(delta)
		visibility_bounds.update_pose()
		return
	if ready_to_sample and play_toggle.button_pressed and clip_menu.selected>0:
		if retarget.advance(delta):
			phase.set_value_no_signal(retarget.time_seconds()/maxf(retarget.duration_seconds(),0.001))
			if _walk_vertical_applied and not _apply_walk_vertical_at_current_time():
				_publish_raw_fallback()
			else:
				appearance.publish_pose(delta)
	visibility_bounds.update_pose()

func select_clip(index: int) -> void:
	if not ready_to_sample or index<0 or index>=clip_menu.item_count:
		return
	_disable_wrist_marker(false)
	_disable_walk_vertical(false)
	if _blend_active:
		cancel_blend_preview(false)
	var previous_index := clip_menu.selected
	var previous_clip := _selected_clip_name()
	var previous_phase := phase.value
	_clear_idle_grounding(false)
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
	_update_grounding_availability()
	var current_clip := _selected_clip_name()
	var can_blend := blend_preview_enabled() and previous_index > 0 and index > 0 \
		and not previous_clip.is_empty() and previous_clip != current_clip
	if can_blend:
		if _begin_blend_preview(previous_clip, previous_phase, current_clip):
			_update_walk_vertical_availability()
			return
		status.text="Blend preview unavailable; raw pose"
	if not _grounding_applied:
		appearance.publish_pose()
	_update_walk_vertical_availability()

func scrub(value: float) -> void:
	if _blend_active:
		cancel_blend_preview(false)
	if ready_to_sample and clip_menu.selected>0:
		phase.set_value_no_signal(value)
		retarget.sample(clampf(value,0.0,1.0)*retarget.duration_seconds())
		if _wrist_marker_applied:
			_apply_wrist_marker()
		elif _walk_vertical_applied:
			_apply_walk_vertical(value)
		elif _grounding_applied:
			_apply_idle_grounding()
		else:
			appearance.publish_pose()

func _change_morph(value: float, key: String) -> void:
	if not identity.set_morph(key,value):
		return
	_disable_wrist_marker(false)
	_disable_walk_vertical(false)
	var was_blending := _blend_active
	if was_blending:
		cancel_blend_preview(false)
		_resync_raw_phase()
	_clear_idle_grounding(false)
	if appearance.apply_anatomy(identity):
		visibility_bounds.morphology_changed()
		retarget.resample()
		_update_grounding_availability()
		if not _grounding_applied:
			appearance.publish_pose()
	_update_walk_vertical_availability()

func _reset_morphs() -> void:
	_disable_wrist_marker(false)
	_disable_walk_vertical(false)
	var was_blending := _blend_active
	if was_blending:
		cancel_blend_preview(false)
		_resync_raw_phase()
	_clear_idle_grounding(false)
	identity=DNA.new()
	for slider: HSlider in morph_controls.values():
		slider.set_value_no_signal(0.0)
	appearance.apply_anatomy(identity)
	visibility_bounds.morphology_changed()
	retarget.resample()
	_update_grounding_availability()
	if not _grounding_applied:
		appearance.publish_pose()
	_update_walk_vertical_availability()


func set_visibility_bounds_controls_visible(enabled: bool) -> void:
	visibility_bounds.set_controls_visible(enabled)


func set_visibility_bounds_enabled(enabled: bool) -> void:
	visibility_bounds.set_enabled(enabled)


func visibility_bounds_enabled() -> bool:
	return visibility_bounds.enabled()


func visibility_bounds_build_count() -> int:
	return visibility_bounds.build_count()


func visibility_bounds_status() -> String:
	return visibility_bounds.status_text()


func refresh_visibility_bounds() -> void:
	visibility_bounds.update_pose()


func _exit_tree() -> void:
	if visibility_bounds != null:
		visibility_bounds.restore()

func _selected_clip_name() -> String:
	if clip_menu == null or clip_menu.selected <= 0:
		return ""
	return clip_menu.get_item_text(clip_menu.selected)

func _grounding_available() -> bool:
	if _blend_active or _walk_vertical_applied or _wrist_marker_applied:
		return false
	if not ready_to_sample or play_toggle == null or play_toggle.button_pressed:
		return false
	if _selected_clip_name() != "Idle":
		return false
	return not idle_grounding.calibration_key(identity.morphs).is_empty()

func _update_grounding_availability() -> void:
	if grounding_toggle == null:
		return
	var available := _grounding_available()
	grounding_toggle.disabled = not available
	if not available:
		grounding_toggle.set_pressed_no_signal(false)
		_clear_idle_grounding(false)
		grounding_status.text = "Grounding: raw (B)"
		_update_walk_vertical_availability()
		return
	if grounding_toggle.button_pressed:
		_apply_idle_grounding()
	else:
		grounding_status.text = "Grounding: raw (B)"
	_update_walk_vertical_availability()

func _on_play_toggled(pressed: bool) -> void:
	if _blend_active:
		cancel_blend_preview(true)
	if pressed:
		_disable_wrist_marker(true)
	if grounding_toggle == null:
		return
	if pressed:
		_clear_idle_grounding(true)
		grounding_toggle.set_pressed_no_signal(false)
		grounding_toggle.disabled = true
		grounding_status.text = "Grounding: raw (B) · playback"
	else:
		_update_grounding_availability()
	_update_walk_vertical_availability()

func set_idle_grounding(enabled: bool) -> void:
	if not ready_to_sample or grounding_toggle == null:
		return
	if enabled and _blend_active:
		cancel_blend_preview(true)
	if enabled:
		_disable_wrist_marker(true)
		_disable_walk_vertical(true)
	if not enabled:
		grounding_toggle.set_pressed_no_signal(false)
		_clear_idle_grounding(true)
		grounding_status.text = "Grounding: raw (B)"
		_update_walk_vertical_availability()
		return
	if not _grounding_available():
		grounding_toggle.set_pressed_no_signal(false)
		grounding_status.text = "Grounding unavailable: paused Idle at a calibrated morphology"
		_update_walk_vertical_availability()
		return
	grounding_toggle.set_pressed_no_signal(true)
	_apply_idle_grounding()
	_update_walk_vertical_availability()

func _apply_idle_grounding() -> void:
	_clear_idle_grounding(false)
	var key: String = idle_grounding.calibration_key(identity.morphs)
	if key.is_empty():
		grounding_toggle.set_pressed_no_signal(false)
		grounding_status.text = "Grounding unavailable: no measurement for this morphology"
		return
	var base := preview.model.position
	var offset: float = idle_grounding.apply(preview.model, base, key, phase.value)
	_grounding_applied = true
	appearance.publish_pose()
	grounding_status.text = "Grounding: grounded (A) %+.1f mm · %s" % [offset * 1000.0, key]

func _clear_idle_grounding(publish: bool) -> void:
	if not _grounding_applied:
		return
	idle_grounding.restore(preview.model)
	_grounding_applied = false
	if publish:
		appearance.publish_pose()

func grounding_applied() -> bool:
	return _grounding_applied

func grounding_offset() -> float:
	return idle_grounding.applied_offset()

func grounding_key() -> String:
	return idle_grounding.applied_key()

func set_blend_preview_controls_visible(enabled: bool) -> void:
	if blend_toggle != null:
		blend_toggle.visible = enabled
	if blend_status != null:
		blend_status.visible = enabled

func set_blend_preview_enabled(enabled: bool) -> void:
	if blend_toggle == null:
		return
	if enabled:
		_disable_wrist_marker(true)
		_disable_walk_vertical(true)
	blend_toggle.set_pressed_no_signal(enabled)
	if not enabled and _blend_active:
		cancel_blend_preview(true)
	if blend_status != null:
		if enabled:
			blend_status.text = "Blend preview: on (unsynced, %.2f s)" % BLEND_PREVIEW_DURATION_S
		else:
			blend_status.text = "Blend preview: off"

func blend_preview_enabled() -> bool:
	return blend_toggle != null and blend_toggle.button_pressed

func blend_active() -> bool:
	return _blend_active

func blend_progress() -> float:
	if not _blend_active:
		return 0.0
	return clampf(_blend_elapsed / BLEND_PREVIEW_DURATION_S, 0.0, 1.0)

func blend_from_clip() -> String:
	return _blend_from_clip

func blend_to_clip() -> String:
	return _blend_to_clip

func blend_from_phase() -> float:
	return _blend_from_phase

func blend_end_phase() -> float:
	return _blend_end_phase

## Cancels an active preview and restores the raw selected clip. publish=false is
## used by callers that immediately resample and publish their own final pose.
func cancel_blend_preview(publish: bool = true) -> void:
	if not _blend_active:
		return
	_blend_active = false
	_blend_elapsed = 0.0
	_blend_from_clip = ""
	_blend_from_phase = 0.0
	_blend_from_duration = 0.0
	_blend_from_loops = false
	_blend_to_clip = ""
	_blend_to_duration = 0.0
	_blend_end_phase = 0.0
	if publish:
		_publish_selected_raw()
	if blend_status != null:
		blend_status.text = "Blend preview: cancelled (raw)"
	play_toggle.disabled = clip_menu.selected == 0
	phase.editable = clip_menu.selected > 0
	_update_grounding_availability()
	_update_walk_vertical_availability()

## Advances the preview by one simulation step. Public so the deterministic
## check tool can drive the same path as _process without a real frame clock.
func advance_blend_preview(delta: float) -> void:
	if not _blend_active or not ready_to_sample:
		return
	_blend_elapsed += maxf(delta, 0.0)
	if _blend_elapsed >= BLEND_PREVIEW_DURATION_S:
		_finish_blend_preview()
		return
	var alpha := _blend_elapsed / BLEND_PREVIEW_DURATION_S
	if not _publish_blend(alpha, maxf(delta, 0.0)):
		cancel_blend_preview(true)
		return
	phase.set_value_no_signal(_incoming_phase(alpha))
	blend_status.text = "Blend preview: %s -> %s · %d%% unsynced" % [
		_blend_from_clip, _blend_to_clip, int(round(alpha * 100.0))]

func _begin_blend_preview(from_clip: String, from_phase: float, to_clip: String) -> bool:
	if from_clip.is_empty() or to_clip.is_empty() or from_clip == to_clip:
		return false
	_disable_walk_vertical(false)
	if not retarget.select_clip(StringName(from_clip)):
		return false
	var from_duration: float = retarget.duration_seconds()
	if not retarget.select_clip(StringName(to_clip)):
		return false
	var to_duration: float = retarget.duration_seconds()
	if from_duration <= 0.0 or to_duration <= 0.0:
		return false
	_blend_from_clip = from_clip
	_blend_from_phase = clampf(from_phase, 0.0, 1.0)
	_blend_from_duration = from_duration
	_blend_from_loops = retarget.clip_loops(StringName(from_clip))
	_blend_to_clip = to_clip
	_blend_to_duration = to_duration
	_blend_end_phase = clampf(BLEND_PREVIEW_DURATION_S / to_duration, 0.0, 1.0)
	_blend_elapsed = 0.0
	_blend_active = true
	play_toggle.disabled = true
	phase.editable = false
	phase.set_value_no_signal(0.0)
	_update_grounding_availability()
	if not _publish_blend(0.0, 0.0):
		cancel_blend_preview(false)
		return false
	blend_status.text = "Blend preview: %s -> %s unsynced" % [from_clip, to_clip]
	status.text = "Blend preview: cancel or scrub to return to raw"
	return true

func _publish_blend(alpha: float, delta: float) -> bool:
	if not _blend_active:
		return false
	var from_elapsed := _blend_from_phase * _blend_from_duration \
		+ alpha * BLEND_PREVIEW_DURATION_S
	var from_time := from_elapsed
	if alpha > 0.0:
		if _blend_from_loops:
			from_time = fposmod(from_elapsed, _blend_from_duration)
		else:
			from_time = clampf(from_elapsed, 0.0, _blend_from_duration)
	if not retarget.select_clip(StringName(_blend_from_clip)):
		return false
	if not retarget.sample(from_time):
		return false
	var frame_a: RefCounted = appearance.pose_frame(0.0)
	if frame_a == null:
		return false
	var to_time := fposmod(alpha * BLEND_PREVIEW_DURATION_S \
		/ maxf(_blend_to_duration, 0.001), 1.0) * _blend_to_duration
	if not retarget.select_clip(StringName(_blend_to_clip)):
		return false
	if not retarget.sample(to_time):
		return false
	var frame_b: RefCounted = appearance.pose_frame(0.0)
	if frame_b == null:
		return false
	if not pose_blend.apply(appearance.adaptive_rig.skeleton, appearance.body_mesh(),
			frame_a, frame_b, alpha):
		return false
	appearance.publish_pose(delta)
	return true

func _finish_blend_preview() -> void:
	if not _blend_active:
		return
	var to_clip := _blend_to_clip
	var end_phase := _blend_end_phase
	_blend_active = false
	_blend_elapsed = 0.0
	_blend_from_clip = ""
	_blend_from_phase = 0.0
	_blend_from_duration = 0.0
	_blend_from_loops = false
	_blend_to_clip = ""
	_blend_to_duration = 0.0
	if not retarget.select_clip(StringName(to_clip)):
		_publish_selected_raw()
		blend_status.text = "Blend preview: finished (raw)"
		return
	phase.set_value_no_signal(end_phase)
	var final_phase := phase.value
	retarget.sample(final_phase * retarget.duration_seconds())
	phase.editable = clip_menu.selected > 0
	play_toggle.disabled = clip_menu.selected == 0
	appearance.publish_pose()
	blend_status.text = "Blend preview: finished (raw)"
	status.text = "Ready · 53 bones · playback and scrub are raw"
	_update_grounding_availability()
	_update_walk_vertical_availability()

func _publish_selected_raw() -> void:
	if clip_menu == null or clip_menu.selected <= 0:
		retarget.rest()
		appearance.publish_pose()
		return
	if retarget.select_clip(StringName(_selected_clip_name())):
		retarget.sample(clampf(phase.value, 0.0, 1.0) * retarget.duration_seconds())
	appearance.publish_pose()

## Aligns the retarget cursor with the visible phase slider after a canceled
## blend so the following refit resample uses the same phase the user sees.
func _resync_raw_phase() -> void:
	if clip_menu == null or clip_menu.selected <= 0:
		return
	if retarget.select_clip(StringName(_selected_clip_name())):
		retarget.sample(clampf(phase.value, 0.0, 1.0) * retarget.duration_seconds())

func _incoming_phase(alpha: float) -> float:
	return clampf(alpha * BLEND_PREVIEW_DURATION_S / maxf(_blend_to_duration, 0.001), 0.0, 1.0)

func set_walk_vertical_controls_visible(enabled: bool) -> void:
	if walk_vertical_toggle != null:
		walk_vertical_toggle.visible = enabled
	if walk_vertical_status != null:
		walk_vertical_status.visible = enabled

func walk_vertical_preview_enabled() -> bool:
	return walk_vertical_toggle != null and walk_vertical_toggle.button_pressed

func walk_vertical_applied() -> bool:
	return _walk_vertical_applied

func walk_vertical_status_text() -> String:
	return walk_vertical_status.text if walk_vertical_status != null else ""

func walk_vertical_result() -> Dictionary:
	return _walk_vertical_result

func walk_vertical_key() -> String:
	return _walk_vertical_key

func set_walk_vertical_preview(enabled: bool) -> void:
	if walk_vertical_toggle == null:
		return
	walk_vertical_toggle.set_pressed_no_signal(enabled)
	if enabled:
		_disable_wrist_marker(true)
	if not enabled:
		_clear_walk_vertical(true)
		walk_vertical_status.text = "Walk IK: raw (B)"
		return
	if play_toggle.button_pressed:
		if _walk_vertical_applied:
			walk_vertical_toggle.set_pressed_no_signal(true)
			return
		_disable_walk_vertical(false)
		walk_vertical_status.text = "Walk IK: raw (B) · enable paused"
		return
	if _blend_active:
		_disable_walk_vertical(true)
		walk_vertical_status.text = "Walk IK unavailable: blend preview active"
		return
	if not _walk_vertical_available():
		_disable_walk_vertical(true)
		walk_vertical_status.text = "Walk IK unavailable: paused Walk at a measured morphology"
		return
	if _grounding_applied:
		_clear_idle_grounding(false)
		grounding_toggle.set_pressed_no_signal(false)
		grounding_status.text = "Grounding: raw (B)"
	_apply_walk_vertical()

func _walk_vertical_available() -> bool:
	if not ready_to_sample or walk_vertical_toggle == null:
		return false
	if _blend_active:
		return false
	if _selected_clip_name() != "Walk":
		return false
	if _grounding_applied or _wrist_marker_applied:
		return false
	return not walk_vertical.calibration_key(identity.morphs).is_empty()

func _update_walk_vertical_availability() -> void:
	if walk_vertical_toggle == null:
		return
	var available := _walk_vertical_available()
	if not available:
		if _walk_vertical_applied:
			_clear_walk_vertical(true)
		walk_vertical_toggle.disabled = true
		walk_vertical_toggle.set_pressed_no_signal(false)
		walk_vertical_status.text = "Walk IK: raw (B)"
		return
	if _walk_vertical_applied:
		walk_vertical_toggle.disabled = false
		walk_vertical_toggle.set_pressed_no_signal(true)
		walk_vertical_status.text = "Walk IK: %s 48 applied (A)%s" % [
			_walk_vertical_key,
			" · playback" if play_toggle.button_pressed else ""]
		return
	if play_toggle.button_pressed:
		walk_vertical_toggle.disabled = true
		walk_vertical_toggle.set_pressed_no_signal(false)
		walk_vertical_status.text = "Walk IK: raw (B) · enable paused"
		return
	walk_vertical_toggle.disabled = false
	if walk_vertical_toggle.button_pressed:
		_apply_walk_vertical()
	else:
		walk_vertical_status.text = "Walk IK: raw (B)"

func _apply_walk_vertical(phase_override: float = -1.0) -> void:
	if not _walk_vertical_available():
		_disable_walk_vertical(true)
		walk_vertical_status.text = "Walk IK unavailable: paused Walk at a measured morphology"
		return
	if not retarget.select_clip(StringName("Walk")):
		_disable_walk_vertical(true)
		walk_vertical_status.text = "Walk IK unavailable: Walk clip missing"
		return
	var target_phase := clampf(phase_override if phase_override >= 0.0 else phase.value, 0.0, 1.0)
	retarget.sample(target_phase * retarget.duration_seconds())
	var key: String = walk_vertical.calibration_key(identity.morphs)
	var result: Dictionary = walk_vertical.apply(appearance.adaptive_rig.skeleton, target_phase, key)
	if not bool(result.get("ok", false)):
		_disable_walk_vertical(false)
		walk_vertical_status.text = "Walk IK failed: " + String(result.get("reason", "unknown"))
		_publish_raw_fallback()
		return
	_walk_vertical_key = key
	_walk_vertical_result = result
	_walk_vertical_applied = true
	appearance.publish_pose()
	walk_vertical_status.text = "Walk IK: %s 48 applied (A) · clamp %d · fail %d" % [
		key, int(result.get("clamped_samples", 0)), int(result.get("failed_samples", 0))]


## Applies calibration to the already-advanced playback pose without
## re-selecting or resampling the clip. Returns false after clearing the flag;
## the caller then publishes the raw pose at the current time.
func _apply_walk_vertical_at_current_time() -> bool:
	if not _walk_vertical_available():
		_disable_walk_vertical(false)
		walk_vertical_status.text = "Walk IK unavailable: paused Walk at a measured morphology"
		return false
	if _selected_clip_name() != "Walk":
		_disable_walk_vertical(false)
		walk_vertical_status.text = "Walk IK unavailable: Walk clip missing"
		return false
	var duration: float = retarget.duration_seconds()
	if duration <= 0.0:
		_disable_walk_vertical(false)
		return false
	var phase_now := clampf(retarget.time_seconds() / duration, 0.0, 1.0)
	var key: String = walk_vertical.calibration_key(identity.morphs)
	var result: Dictionary = walk_vertical.apply(appearance.adaptive_rig.skeleton, phase_now, key)
	if not bool(result.get("ok", false)):
		_disable_walk_vertical(false)
		walk_vertical_status.text = "Walk IK failed: " + String(result.get("reason", "unknown"))
		return false
	_walk_vertical_key = key
	_walk_vertical_result = result
	_walk_vertical_applied = true
	return true

func _clear_walk_vertical(publish: bool) -> void:
	if not _walk_vertical_applied:
		return
	_walk_vertical_applied = false
	_walk_vertical_result = {}
	_walk_vertical_key = ""
	if publish:
		_publish_raw_fallback()

func _disable_walk_vertical(publish: bool = true) -> void:
	var was_applied := _walk_vertical_applied
	if walk_vertical_toggle != null:
		walk_vertical_toggle.set_pressed_no_signal(false)
	_clear_walk_vertical(false)
	_walk_vertical_result = {}
	_walk_vertical_key = ""
	if walk_vertical_status != null:
		walk_vertical_status.text = "Walk IK: raw (B)"
	if was_applied and publish:
		_publish_raw_fallback()

func _publish_raw_fallback() -> void:
	if play_toggle != null and play_toggle.button_pressed:
		_publish_selected_raw_at_current_time()
	else:
		_publish_selected_raw()

func _publish_selected_raw_at_current_time() -> void:
	if clip_menu == null or clip_menu.selected <= 0:
		retarget.rest()
		appearance.publish_pose()
		return
	var current_time: float = retarget.time_seconds()
	if retarget.select_clip(StringName(_selected_clip_name())):
		retarget.sample(clampf(current_time, 0.0, retarget.duration_seconds()))
		phase.set_value_no_signal(clampf(retarget.time_seconds() / maxf(retarget.duration_seconds(), 0.001), 0.0, 1.0))
	appearance.publish_pose()

func set_wrist_marker_controls_visible(enabled: bool) -> void:
	if wrist_marker_toggle != null:
		wrist_marker_toggle.visible = enabled
	if wrist_marker_status != null:
		wrist_marker_status.visible = enabled
	if wrist_mode_menu != null:
		wrist_mode_menu.visible = enabled

func wrist_marker_preview_enabled() -> bool:
	return wrist_marker_toggle != null and wrist_marker_toggle.button_pressed

func _on_wrist_orientation_mode_selected(index: int) -> void:
	var mode := WristMarkerPreview.ORIENTATION_SAMPLED_FOREARM_RELATIVE \
		if index == 1 else WristMarkerPreview.ORIENTATION_GLOBAL_PRESERVED
	if not wrist_marker.set_orientation_mode(mode):
		wrist_mode_menu.select(0)
		return
	if not _wrist_marker_applied:
		return
	var phase_now := phase.value
	wrist_marker.restore()
	_wrist_marker_applied = false
	if not retarget.select_clip(StringName(_selected_clip_name())):
		_disable_wrist_marker(false)
		_publish_selected_raw()
		return
	retarget.sample(clampf(phase_now, 0.0, 1.0) * retarget.duration_seconds())
	_apply_wrist_marker()

func wrist_marker_applied() -> bool:
	return _wrist_marker_applied

func wrist_marker_markers_visible() -> bool:
	return wrist_marker.markers_visible()

func wrist_marker_marker_count() -> int:
	return wrist_marker.marker_count()

func wrist_marker_marker_position(side: String) -> Vector3:
	return wrist_marker.marker_position(side)

func wrist_marker_result() -> Dictionary:
	return wrist_marker.last_result()

func set_wrist_marker_preview(enabled: bool) -> void:
	if wrist_marker_toggle == null:
		return
	wrist_marker_toggle.set_pressed_no_signal(enabled)
	if not enabled:
		_clear_wrist_marker(true)
		wrist_marker_status.text = "Wrist markers: hidden (M)"
		_update_walk_vertical_availability()
		return
	if play_toggle.button_pressed:
		_disable_wrist_marker(false)
		wrist_marker_status.text = "Wrist markers: paused clips only"
		return
	if _blend_active:
		_disable_wrist_marker(false)
		wrist_marker_status.text = "Wrist markers unavailable: blend preview active"
		return
	if _selected_clip_name().is_empty() or clip_menu.selected <= 0:
		_disable_wrist_marker(false)
		wrist_marker_status.text = "Wrist markers unavailable: select an animated clip"
		return
	if _walk_vertical_applied:
		_disable_walk_vertical(true)
	if _grounding_applied:
		_clear_idle_grounding(true)
		grounding_toggle.set_pressed_no_signal(false)
		grounding_status.text = "Grounding: raw (B)"
	if not retarget.select_clip(StringName(_selected_clip_name())):
		_disable_wrist_marker(false)
		wrist_marker_status.text = "Wrist markers unavailable: clip missing"
		return
	retarget.sample(clampf(phase.value, 0.0, 1.0) * retarget.duration_seconds())
	_apply_wrist_marker()

func _apply_wrist_marker() -> void:
	var result: Dictionary = wrist_marker.apply()
	if not bool(result.get("ok", false)):
		_disable_wrist_marker(false)
		wrist_marker_status.text = "Wrist markers failed: " + String(result.get("reason", "unknown"))
		_publish_selected_raw()
		return
	_wrist_marker_applied = true
	appearance.publish_pose()
	visibility_bounds.update_pose()
	wrist_marker_status.text = "Neutral wrist markers: 2 · no contact claim"

func _clear_wrist_marker(publish: bool) -> void:
	if not _wrist_marker_applied:
		return
	wrist_marker.restore()
	_wrist_marker_applied = false
	if publish:
		_publish_selected_raw()
		visibility_bounds.update_pose()

func _disable_wrist_marker(publish: bool = true) -> void:
	var was_applied := _wrist_marker_applied
	if wrist_marker_toggle != null:
		wrist_marker_toggle.set_pressed_no_signal(false)
	_clear_wrist_marker(false)
	wrist_marker.restore()
	if wrist_marker_status != null:
		wrist_marker_status.text = "Wrist markers: hidden (M)"
	if was_applied and publish:
		_publish_selected_raw()
		visibility_bounds.update_pose()
