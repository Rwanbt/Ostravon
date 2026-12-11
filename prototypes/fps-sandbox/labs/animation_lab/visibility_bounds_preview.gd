extends RefCounted
## Cohesive Animation Lab control for opt-in fitted visibility bounds.
## It owns the UI, state and lifecycle; all envelope fitting remains in
## HumanVisibilityBounds, and per-pose updates never rebuild the envelope.

const Bounds := preload("res://systems/character/animation/human_visibility_bounds.gd")

var toggle: CheckButton
var status: Label
var _lab: Control
var _bounds: RefCounted = Bounds.new()
var _controls_visible := false


func setup(lab: Control, sidebar: VBoxContainer, controls_visible: bool) -> void:
	_lab = lab
	_controls_visible = controls_visible
	toggle = CheckButton.new()
	toggle.text = "Fitted visibility bounds (A/B)"
	toggle.visible = controls_visible
	sidebar.add_child(toggle)
	toggle.toggled.connect(_on_toggled)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.visible = controls_visible
	sidebar.add_child(status)
	status.text = "Visibility bounds: off (raw AABB)"


func set_controls_visible(visible: bool) -> void:
	_controls_visible = visible
	if toggle != null:
		toggle.visible = visible
	if status != null:
		status.visible = visible


func _on_toggled(enabled: bool) -> void:
	set_enabled(enabled)


func set_enabled(enabled: bool) -> void:
	if toggle == null or _lab == null:
		return
	if enabled:
		var ok: bool = _bounds.enable(_lab.preview.model, _lab.appearance.adaptive_rig.skeleton)
		if not ok:
			toggle.set_pressed_no_signal(false)
			status.text = "Visibility bounds: unsupported layout · " + _bounds.error()
			return
		toggle.set_pressed_no_signal(true)
		status.text = "Visibility bounds: fitted · %d meshes · build %d" % [
			_bounds.mesh_count(), _bounds.build_count()]
	else:
		_bounds.disable()
		toggle.set_pressed_no_signal(false)
		status.text = "Visibility bounds: off (raw AABB)"


func morphology_changed() -> void:
	if not _bounds.enabled():
		return
	if not _bounds.rebuild():
		_bounds.disable()
		toggle.set_pressed_no_signal(false)
		status.text = "Visibility bounds: rebuild failed · " + _bounds.error()
		return
	status.text = "Visibility bounds: fitted · build %d" % _bounds.build_count()


func update_pose() -> void:
	if _bounds.enabled():
		_bounds.apply_current_pose()


func restore() -> void:
	_bounds.disable()
	if toggle != null:
		toggle.set_pressed_no_signal(false)
	if status != null:
		status.text = "Visibility bounds: off (raw AABB)"


func enabled() -> bool:
	return _bounds.enabled()


func build_count() -> int:
	return _bounds.build_count()


func status_text() -> String:
	return status.text if status != null else ""


func supported() -> bool:
	return _bounds.enabled() and _bounds.error().is_empty()
