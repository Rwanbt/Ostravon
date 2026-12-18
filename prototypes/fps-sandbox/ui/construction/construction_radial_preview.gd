class_name ConstructionRadialPreview
extends SubViewportContainer

## Enlarged live 3D preview shown in the radial centre: the real piece visual
## rendered with the shared isometric stage and turned slowly around Y. The
## rotation can be disabled for tests or performance; headless runs keep the
## rotation state alive without building any viewport or visual node.

const Stage = preload("res://ui/construction/construction_radial_stage.gd")
const Metadata = preload("res://ui/construction/construction_radial_metadata.gd")

const ROTATION_DEGREES_PER_SECOND := 15.0
const PREVIEW_VIEWPORT_SIZE := 192

var _viewport: SubViewport
var _camera: Camera3D
var _pivot: Node3D
var _visual: Node3D
var _current_key := ""
var _rotation_enabled := true
var _render_enabled := true
var _active := false
var _setup_done := false
var _angle_degrees := 0.0


func setup(render_enabled: bool = true, rotation_enabled: bool = true) -> void:
	_render_enabled = render_enabled
	_rotation_enabled = rotation_enabled
	if _setup_done:
		clear_preview()
		return
	_setup_done = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if not _can_render():
		return
	stretch = true
	stretch_shrink = 1
	_viewport = SubViewport.new()
	_viewport.name = "PreviewViewport"
	_viewport.size = Vector2i(PREVIEW_VIEWPORT_SIZE, PREVIEW_VIEWPORT_SIZE)
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.gui_disable_input = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_viewport.add_child(Stage.build_environment())
	for light: DirectionalLight3D in Stage.build_lights():
		_viewport.add_child(light)
	_camera = Stage.build_camera()
	_viewport.add_child(_camera)
	_pivot = Node3D.new()
	_pivot.name = "PreviewPivot"
	_pivot.rotation.y = deg_to_rad(_angle_degrees)
	_viewport.add_child(_pivot)


func show_profile(profile: Dictionary) -> void:
	if profile.is_empty():
		clear_preview()
		return
	var key := Metadata.thumbnail_hash(profile)
	if key == _current_key:
		return
	clear_preview()
	_current_key = key
	_angle_degrees = 0.0
	if _pivot == null:
		return
	var visual := ConstructionPieceFactory.build_visual(profile)
	var bounds_info := Stage.visual_bounds(visual)
	if not bool(bounds_info["found"]) or not Stage.frame_camera(_camera,
			bounds_info["bounds"], Stage.ISO_ELEVATION_DEGREES, Stage.ISO_AZIMUTH_DEGREES,
			Stage.ROTATING_MARGIN, true):
		visual.free()
		return
	_visual = visual
	_pivot.add_child(_visual)
	_pivot.rotation.y = 0.0


func clear_preview() -> void:
	if _visual != null and is_instance_valid(_visual):
		if _visual.get_parent() == _pivot:
			_pivot.remove_child(_visual)
		_visual.queue_free()
	_visual = null
	_current_key = ""


func set_active(active: bool) -> void:
	_active = active
	set_process(active)
	_apply_render_mode()
	visible = active and is_rendering()


func set_rotation_enabled(enabled: bool) -> void:
	_rotation_enabled = enabled


func is_rotation_enabled() -> bool:
	return _rotation_enabled


func set_render_enabled(enabled: bool) -> void:
	_render_enabled = enabled
	_apply_render_mode()
	visible = _active and is_rendering()


func is_setup() -> bool:
	return _setup_done


func rotation_angle_degrees() -> float:
	return _angle_degrees


func is_rendering() -> bool:
	return _active and _can_render() and _viewport != null


func has_visual() -> bool:
	return _visual != null


func _can_render() -> bool:
	return _render_enabled and Stage.rendering_available()


func _apply_render_mode() -> void:
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS \
			if _active and is_rendering() else SubViewport.UPDATE_DISABLED


func _process(delta: float) -> void:
	if not _active or not _rotation_enabled:
		return
	_angle_degrees = fposmod(_angle_degrees + ROTATION_DEGREES_PER_SECOND * delta, 360.0)
	if _pivot != null:
		_pivot.rotation.y = deg_to_rad(_angle_degrees)
