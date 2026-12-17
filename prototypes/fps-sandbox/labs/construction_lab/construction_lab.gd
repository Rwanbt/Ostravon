extends Node3D

## Autonomous Construction Lab (P0.1.4).
##
## Not referenced by the main menu, First Playable or any shared scene. It
## evaluates the shared placement solver in three modes (smart anchor, magnetic
## grid, free placement), direct edge/end snapping, multi-level support,
## openings/stairs, the construction radial menu, collision validation,
## dismantling highlight and visual feedback before any shared integration.
## The existing FpsController scene can be toggled with V (player collisions on
## layers 8/16) while the fly camera remains the alternative build mode.
## F3 enables the optional anchor/pivot/collision/refusal debug overlay.

const PROFILES_PATH := "res://systems/construction/construction_profiles.json"
const LAB_MAX_STEP_HEIGHT := 0.46
const CONTROL_MODE_FREE := "FREE_CAMERA"
const CONTROL_MODE_FPS := "FPS"
const CONTROL_MODE_LABELS: Dictionary = {
	CONTROL_MODE_FREE: "Caméra libre",
	CONTROL_MODE_FPS: "Joueur FPS",
}
const RETICLE_COLOR_VALID := Color(0.42, 0.95, 0.58, 0.95)
const RETICLE_COLOR_INVALID := Color(1.0, 0.42, 0.36, 0.95)
const RETICLE_COLOR_HOVER := Color(1.0, 0.78, 0.24, 0.98)
const MOVE_SPEED := 6.0
const SPRINT_MULTIPLIER := 2.0
const MOUSE_SENSITIVITY := 0.0025
const MAX_PITCH := 1.48
const MAX_RAY_DISTANCE := 100.0
const BOUNDS_XZ := 14.0
const MIN_HEIGHT := 0.5
const MAX_HEIGHT := 12.0
const GRID_VISUAL_EXTENT := 9
const GRID_VISUAL_HEIGHT := 0.025
const SNAP_MARKER_RADIUS := 0.055
const MODE_LABELS: Dictionary = {
	ConstructionPlacement.MODE_SMART: "Accrochage intelligent",
	ConstructionPlacement.MODE_GRID: "Grille magnétique",
	ConstructionPlacement.MODE_FREE: "Placement libre",
}
const REASON_LABELS: Dictionary = {
	"NO_TARGET": "aucune cible",
	"OUT_OF_REACH": "hors de portée",
	"INVALID_PROFILE": "profil inconnu",
	"UNSUPPORTED_SURFACE": "surface non supportée",
	"NO_COMPATIBLE_ANCHOR": "aucun point d'accrochage compatible",
	"NO_ANCHOR_IN_RANGE": "aucun point d'accrochage à portée",
	"COLLISION": "collision",
	"NOT_A_PIECE": "aucune pièce visée",
	"UNKNOWN_PIECE": "pièce inconnue",
}

@export_group("Lab setup")
@export var profiles_path := PROFILES_PATH
@export var lab_title := "P0.1.4"
@export var prebuilt_cabin := false
@export var audit_scene := false
@export var start_in_fps := false
@export var player_spawn := Vector3(0.0, 0.0, 5.0)
@export var player_spawn_yaw_degrees := 0.0
@export var free_camera_start := Vector3(0.0, 2.4, 6.5)
@export var free_camera_yaw_degrees := 0.0
@export var free_camera_pitch_degrees := -16.0

var _catalog: ConstructionCatalog
var _state: ConstructionState
var _world: ConstructionWorld
var _rig: Node3D
var _camera: Camera3D
var _player: FpsController
var _local_input: LocalFpsInput
var _control_mode: String = CONTROL_MODE_FREE
var _hud: RichTextLabel
var _status: Label
var _radial: ConstructionRadial
var _reticle_bars: Array[ColorRect] = []
var _debug_overlay: ConstructionDebugOverlay
var _debug_enabled: bool = false
var _preview: Node3D
var _preview_profile_id: String = ""
var _preview_valid: bool = false
var _has_preview: bool = false
var _snap_marker: MeshInstance3D
var _grid_mesh: MeshInstance3D
var _grid_immediate: ImmediateMesh
var _grid_material: StandardMaterial3D
var _selected_index: int = 0
var _yaw_steps: int = 0
var _anchor_cycle: int = 0
var _preferred_target_uid: int = 0
var _preferred_anchor: String = ""
var _hovered_uid: int = 0
var _mode: String = ConstructionPlacement.MODE_SMART
var _yaw: float = 0.0
var _pitch: float = -0.28
var _mouse_captured: bool = false
var _last_solution: Dictionary = {}
var _last_action: String = "Prêt."


func _ready() -> void:
	_catalog = ConstructionCatalog.new()
	if _catalog.load_file(profiles_path) != OK:
		push_error(_catalog.last_error)
		_build_hud()
		_update_hud_error(_catalog.last_error)
		set_process(false)
		return
	_state = ConstructionState.new(_catalog)
	_world = get_node("World") as ConstructionWorld
	_world.setup(_catalog, _state)
	_world.build_environment()
	_rig = get_node("CameraRig") as Node3D
	_camera = _rig.get_node("Camera") as Camera3D
	_rig.position = free_camera_start
	_yaw = deg_to_rad(free_camera_yaw_degrees)
	_pitch = clampf(deg_to_rad(free_camera_pitch_degrees), -MAX_PITCH, MAX_PITCH)
	_apply_look()
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	_build_visual_helpers()
	_build_hud()
	_select_profile(0)
	_setup_player()
	_populate_recipe()
	_debug_overlay = ConstructionDebugOverlay.new()
	_debug_overlay.name = "ConstructionDebugOverlay"
	add_child(_debug_overlay)
	_apply_control_mode(CONTROL_MODE_FPS if start_in_fps else CONTROL_MODE_FREE)


func _populate_recipe() -> void:
	if audit_scene:
		ConstructionRecipeP014.build(_world)
	elif prebuilt_cabin:
		ConstructionRecipe.build(_world)


func _setup_player() -> void:
	_player = get_node_or_null("Player") as FpsController
	if _player == null:
		push_error("Construction Lab requires the existing FpsPlayer scene instance")
		return
	_local_input = _player.get_node_or_null("LocalInput") as LocalFpsInput
	if _local_input == null:
		push_error("Construction Lab Player requires the existing LocalFpsInput")
		return
	_player.collision_layer = ConstructionLayers.PLAYER
	_player.collision_mask = ConstructionLayers.WORLD | ConstructionLayers.CONSTRUCTIONS
	# Modular decks sit 0.44 m above terrain (foundation 0.30 + floor 0.14).
	# Raising only this lab instance's step height keeps door thresholds natural
	# without a cabin-specific porch hack or changing the shared FpsController.
	_player.max_step_height = LAB_MAX_STEP_HEIGHT
	_player.set_physics_process(false)
	_disable_lab_weapon()
	var spawn_basis := Basis(Vector3.UP, deg_to_rad(player_spawn_yaw_degrees))
	_player.set_spawn_transform(Transform3D(spawn_basis, player_spawn))
	var visual := _player.get_node_or_null("CharacterVisual") as Node3D
	if visual != null:
		visual.visible = false


func _disable_lab_weapon() -> void:
	var weapon := _player.get_node_or_null("GunplayWeapon") as GunplayWeapon
	if weapon == null:
		return
	weapon.firearms_enabled = false
	weapon.set_physics_process(false)
	weapon.set_process(false)
	var weapon_input := weapon.get_node_or_null("Input")
	if weapon_input != null:
		weapon_input.set_physics_process(false)
		weapon_input.set_process_unhandled_input(false)
		weapon_input.set_process(false)
	var visual := weapon.get_node_or_null("Visual")
	if visual is Node3D:
		(visual as Node3D).visible = false
	if visual != null:
		visual.set_process(false)


func _toggle_control_mode() -> void:
	_apply_control_mode(CONTROL_MODE_FPS if _control_mode == CONTROL_MODE_FREE else CONTROL_MODE_FREE)


func _apply_control_mode(mode: String) -> void:
	if mode != CONTROL_MODE_FPS:
		mode = CONTROL_MODE_FREE
	_control_mode = mode
	if _control_mode == CONTROL_MODE_FPS and _player != null and _local_input != null:
		_mouse_captured = false
		_player.set_physics_process(true)
		var visual := _player.get_node_or_null("CharacterVisual") as Node3D
		if visual != null:
			visual.visible = true
		_local_input.set_suspended(false)
		_local_input.activate()
		_player.first_person_camera.make_current()
		_anchor_cycle = 0
		_last_action = "Mode joueur FPS (V pour caméra libre)."
		return
	if _local_input != null:
		if _local_input.is_captured():
			_local_input.set_capture(false)
		_local_input.set_suspended(true)
	if _player != null:
		_player.set_move_intent(Vector2.ZERO, false, false)
		_player.set_physics_process(false)
		var visual := _player.get_node_or_null("CharacterVisual") as Node3D
		if visual != null:
			visual.visible = false
	if _camera != null:
		_camera.make_current()
	_set_mouse_captured(true)
	_last_action = "Mode caméra libre (V pour joueur FPS)."


func _build_visual_helpers() -> void:
	_snap_marker = MeshInstance3D.new()
	_snap_marker.name = "SnapPointMarker"
	var sphere := SphereMesh.new()
	sphere.radius = SNAP_MARKER_RADIUS
	sphere.height = SNAP_MARKER_RADIUS * 2.0
	sphere.radial_segments = 10
	sphere.rings = 5
	_snap_marker.mesh = sphere
	var marker_material := StandardMaterial3D.new()
	marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker_material.albedo_color = Color(1.0, 0.86, 0.25, 0.95)
	_snap_marker.material_override = marker_material
	_snap_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_snap_marker.visible = false
	add_child(_snap_marker)
	_grid_mesh = MeshInstance3D.new()
	_grid_mesh.name = "MagneticGrid"
	_grid_immediate = ImmediateMesh.new()
	_grid_mesh.mesh = _grid_immediate
	_grid_material = StandardMaterial3D.new()
	_grid_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_grid_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_grid_material.albedo_color = Color(0.78, 0.86, 0.96, 0.24)
	_grid_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_grid_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grid_mesh.visible = false
	add_child(_grid_mesh)


func _apply_look() -> void:
	if _rig != null:
		_rig.rotation.y = _yaw
	if _camera != null:
		_camera.rotation.x = _pitch


func _process(delta: float) -> void:
	if _catalog == null or _world == null:
		return
	if _radial != null and _radial.is_open():
		return
	if _control_mode == CONTROL_MODE_FREE:
		_move_camera(delta)
	_update_hover()
	_refresh_preview()
	_update_grid_visual()
	_update_hud()
	if _debug_enabled and _debug_overlay != null:
		_debug_overlay.rebuild(_catalog, _state, _current_profile_id(), _last_solution)


func _move_camera(delta: float) -> void:
	var move := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move -= _rig.global_transform.basis.z
	if Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move += _rig.global_transform.basis.z
	if Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move += _rig.global_transform.basis.x
	if Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move -= _rig.global_transform.basis.x
	if Input.is_physical_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_E):
		move += Vector3.UP
	if Input.is_physical_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_C):
		move -= Vector3.UP
	if move.length_squared() > 0.000001:
		move = move.normalized()
		var speed := MOVE_SPEED * (SPRINT_MULTIPLIER if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
		var position := _rig.global_position + move * speed * delta
		position.x = clampf(position.x, -BOUNDS_XZ, BOUNDS_XZ)
		position.z = clampf(position.z, -BOUNDS_XZ, BOUNDS_XZ)
		position.y = clampf(position.y, MIN_HEIGHT, MAX_HEIGHT)
		_rig.global_position = position


func _active_camera() -> Camera3D:
	if _control_mode == CONTROL_MODE_FPS and _player != null:
		return _player.first_person_camera
	return _camera


func _build_pointer_active() -> bool:
	if _control_mode == CONTROL_MODE_FREE:
		return _mouse_captured
	return _local_input != null and _local_input.is_captured()


func _update_hover() -> void:
	if not _build_pointer_active():
		_hovered_uid = 0
		if _world != null:
			_world.set_hovered_piece(0)
		return
	var hit := _world.raycast(_active_camera().global_position, _ray_direction(), MAX_RAY_DISTANCE)
	var uid := 0
	if bool(hit.get("valid", false)) and str(hit.get("surface", "")) == "piece":
		uid = int(hit.get("piece_uid", 0))
		if not _state.contains(uid):
			uid = 0
	_hovered_uid = uid
	_world.set_hovered_piece(uid)


func _placement_options() -> Dictionary:
	return {
		"preferred_target_uid": _preferred_target_uid,
		"preferred_anchor": _preferred_anchor,
		"anchor_cycle": _anchor_cycle,
	}


func _refresh_preview() -> void:
	var profile_id := _current_profile_id()
	if profile_id.is_empty():
		return
	var solution := _world.evaluate(profile_id, _active_camera().global_position, _ray_direction(),
		_yaw_steps, MAX_RAY_DISTANCE, _mode, _placement_options())
	_last_solution = solution
	if bool(solution.get("ok", false)) and str(solution.get("target_kind", "")) == "anchor":
		_preferred_target_uid = int(solution.get("target_uid", 0))
		_preferred_anchor = str(solution.get("target_anchor", ""))
	elif str(solution.get("target_kind", "")) != "anchor":
		_preferred_target_uid = 0
		_preferred_anchor = ""
	if _preview == null or _preview_profile_id != profile_id:
		if _preview != null:
			remove_child(_preview)
			_preview.queue_free()
		_preview = ConstructionPieceFactory.build_preview(_catalog.profile(profile_id))
		add_child(_preview)
		_preview_profile_id = profile_id
		_preview_valid = not bool(solution.get("ok", false))
	var valid := bool(solution.get("ok", false))
	_has_preview = bool(solution.get("has_transform", false))
	_preview.visible = _has_preview
	if _has_preview:
		_preview.global_transform = solution["transform"]
	if valid != _preview_valid:
		ConstructionPieceFactory.set_preview_valid(_preview, valid)
		_preview_valid = valid
	_update_snap_marker(solution)


func _update_snap_marker(solution: Dictionary) -> void:
	var target_kind := str(solution.get("target_kind", ""))
	var show_marker := _has_preview and (target_kind == "anchor" or _mode == ConstructionPlacement.MODE_GRID)
	_snap_marker.visible = show_marker
	if show_marker:
		var point: Variant = solution.get("snap_point", null)
		if point is Vector3:
			_snap_marker.global_position = point


func _update_grid_visual() -> void:
	if _mode != ConstructionPlacement.MODE_GRID:
		_grid_mesh.visible = false
		return
	var active_camera := _active_camera()
	var reference := Vector3(active_camera.global_position.x, 0.0, active_camera.global_position.z)
	var frame := _world.grid_frame(reference)
	var origin: Vector3 = frame.get("origin", Vector3.ZERO)
	var frame_yaw := float(frame.get("yaw", 0.0))
	var rotation_basis := Basis(Vector3.UP, frame_yaw)
	var step := _catalog.grid_step()
	var half := float(GRID_VISUAL_EXTENT)
	var line_start := -half * step
	var line_end := half * step
	_grid_immediate.clear_surfaces()
	_grid_immediate.surface_begin(Mesh.PRIMITIVE_LINES, _grid_material)
	for index in range(-GRID_VISUAL_EXTENT, GRID_VISUAL_EXTENT + 1):
		var coordinate := float(index) * step
		var a := origin + rotation_basis * Vector3(line_start, GRID_VISUAL_HEIGHT, coordinate)
		var b := origin + rotation_basis * Vector3(line_end, GRID_VISUAL_HEIGHT, coordinate)
		_grid_immediate.surface_add_vertex(a)
		_grid_immediate.surface_add_vertex(b)
		var c := origin + rotation_basis * Vector3(coordinate, GRID_VISUAL_HEIGHT, line_start)
		var d := origin + rotation_basis * Vector3(coordinate, GRID_VISUAL_HEIGHT, line_end)
		_grid_immediate.surface_add_vertex(c)
		_grid_immediate.surface_add_vertex(d)
	_grid_immediate.surface_end()
	_grid_mesh.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if _catalog == null:
		return
	if _radial != null and _radial.is_open():
		_radial.handle_input(event)
		return
	var fps_captured := _control_mode == CONTROL_MODE_FPS \
		and _local_input != null and _local_input.is_captured()
	if event is InputEventMouseMotion and _control_mode == CONTROL_MODE_FREE and _mouse_captured:
		var motion := event as InputEventMouseMotion
		_yaw -= motion.relative.x * MOUSE_SENSITIVITY
		_pitch = clampf(_pitch - motion.relative.y * MOUSE_SENSITIVITY, -MAX_PITCH, MAX_PITCH)
		_anchor_cycle = 0
		_apply_look()
		return
	if event is InputEventMouseButton and event.pressed:
		var button := event as InputEventMouseButton
		if _control_mode == CONTROL_MODE_FPS and not fps_captured:
			if button.button_index == MOUSE_BUTTON_RIGHT:
				_last_action = "Démontage indisponible : souris libérée (Échap)."
			return
		var build_captured := fps_captured if _control_mode == CONTROL_MODE_FPS else _mouse_captured
		match button.button_index:
			MOUSE_BUTTON_LEFT:
				if _control_mode == CONTROL_MODE_FREE and not _mouse_captured:
					_set_mouse_captured(true)
				elif build_captured:
					_place_selected()
			MOUSE_BUTTON_RIGHT:
				if build_captured:
					_dismantle_aimed()
				elif _control_mode == CONTROL_MODE_FREE:
					_last_action = "Démontage indisponible : souris libérée (Échap)."
			MOUSE_BUTTON_WHEEL_UP:
				if build_captured:
					_rotate(1)
			MOUSE_BUTTON_WHEEL_DOWN:
				if build_captured:
					_rotate(-1)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		match key.physical_keycode:
			KEY_ESCAPE:
				if _control_mode == CONTROL_MODE_FREE:
					_set_mouse_captured(not _mouse_captured)
			KEY_V:
				_toggle_control_mode()
			KEY_T:
				if _control_mode == CONTROL_MODE_FREE:
					_teleport_player_to_camera()
			KEY_F3:
				_toggle_debug()
			KEY_M:
				_cycle_mode()
			KEY_B:
				_toggle_radial()
			KEY_R:
				_rotate(-1 if key.shift_pressed else 1)
			KEY_TAB:
				_cycle_anchor(-1 if key.shift_pressed else 1)
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
				_select_profile(int(key.physical_keycode - KEY_1))


func _place_selected() -> void:
	var profile_id := _current_profile_id()
	if profile_id.is_empty():
		return
	var active_camera := _active_camera()
	var result := _world.try_place(profile_id, active_camera.global_position, _ray_direction(),
		_yaw_steps, MAX_RAY_DISTANCE, _mode, _placement_options())
	if bool(result.get("ok", false)):
		_last_action = "Posé : %s (uid %d)." % [_catalog.profile(profile_id)["display_name"], int(result["uid"])]
		_anchor_cycle = 0
	else:
		_last_action = "Refusé : %s." % _reason_label(str(result.get("reason", "")))


func _dismantle_aimed() -> void:
	_update_hover()
	if _hovered_uid == 0:
		_last_action = "Démontage refusé : aucune pièce visée."
		return
	var uid := _hovered_uid
	var result := _world.try_dismantle(uid)
	if bool(result.get("ok", false)):
		_last_action = "Démonté : %s (uid %d)." % [
			_catalog.profile(str(result.get("profile_id", ""))).get("display_name", "pièce"),
			int(result["uid"]),
		]
		_preferred_target_uid = 0
		_preferred_anchor = ""
		_world.set_hovered_piece(0)
		_hovered_uid = 0
	else:
		_last_action = "Démontage refusé : %s." % _reason_label(str(result.get("reason", "")))


func _toggle_radial() -> void:
	if _radial == null:
		return
	if _radial.is_open():
		_radial.cancel_menu()
		return
	_anchor_cycle = 0
	_hovered_uid = 0
	if _world != null:
		_world.set_hovered_piece(0)
	if _control_mode == CONTROL_MODE_FPS and _local_input != null:
		_local_input.set_suspended(true)
	_radial.open_menu(_current_profile_id())
	_last_action = "Menu radial."


func _on_radial_closed() -> void:
	if _control_mode == CONTROL_MODE_FPS and _local_input != null:
		_local_input.set_suspended(false)


func _teleport_player_to_camera() -> void:
	if _control_mode != CONTROL_MODE_FREE or _player == null or _rig == null:
		return
	var target := Vector3(
		clampf(_rig.global_position.x, -BOUNDS_XZ + 0.5, BOUNDS_XZ - 0.5),
		0.1,
		clampf(_rig.global_position.z, -BOUNDS_XZ + 0.5, BOUNDS_XZ - 0.5)
	)
	_player.set_spawn_transform(Transform3D(Basis(Vector3.UP, _yaw), target))
	_apply_control_mode(CONTROL_MODE_FPS)


func _toggle_debug() -> void:
	_debug_enabled = not _debug_enabled
	if _debug_overlay != null:
		_debug_overlay.visible = _debug_enabled
		if _debug_enabled:
			_debug_overlay.rebuild(_catalog, _state, _current_profile_id(), _last_solution)
	_last_action = "Debug %s (F3)." % ("activé" if _debug_enabled else "désactivé")


func _on_radial_piece_selected(profile_id: String) -> void:
	if _catalog == null:
		return
	var index := _catalog.ids().find(profile_id)
	if index < 0:
		return
	_select_profile(index)
	_last_action = "Pièce : %s." % str(_catalog.profile(profile_id).get("display_name", profile_id))


func _cycle_mode() -> void:
	var index := ConstructionPlacement.MODES.find(_mode)
	_mode = ConstructionPlacement.MODES[(index + 1) % ConstructionPlacement.MODES.size()]
	_anchor_cycle = 0
	_preferred_target_uid = 0
	_preferred_anchor = ""
	_normalize_rotation()
	_last_action = "Mode : %s." % str(MODE_LABELS.get(_mode, _mode))


func _cycle_anchor(delta: int) -> void:
	if str(_last_solution.get("target_kind", "")) != "anchor":
		return
	var count := int(_last_solution.get("candidate_count", 1))
	if count <= 1:
		_anchor_cycle = 0
		return
	_anchor_cycle = posmod(_anchor_cycle + delta, count)
	_last_action = "Ancre %d/%d." % [_anchor_cycle + 1, count]


func _rotate(delta_steps: int) -> void:
	_yaw_steps = posmod(_yaw_steps + delta_steps, _rotation_steps())
	_anchor_cycle = 0


func _rotation_steps() -> int:
	var profile_id := _current_profile_id()
	if _catalog == null or profile_id.is_empty():
		return 1
	return _catalog.profile_rotation_steps(_catalog.profile(profile_id),
		_mode == ConstructionPlacement.MODE_FREE)


func _normalize_rotation() -> void:
	_yaw_steps = posmod(_yaw_steps, _rotation_steps())


func _select_profile(index: int) -> void:
	var ids := _catalog.ids()
	if ids.is_empty():
		return
	_selected_index = posmod(index, ids.size())
	_yaw_steps = 0
	_anchor_cycle = 0
	_preferred_target_uid = 0
	_preferred_anchor = ""


func _current_profile_id() -> String:
	if _catalog == null:
		return ""
	var ids := _catalog.ids()
	if ids.is_empty():
		return ""
	return ids[clampi(_selected_index, 0, ids.size() - 1)]


func _ray_direction() -> Vector3:
	return -_active_camera().global_transform.basis.z


func _set_mouse_captured(captured: bool) -> void:
	_mouse_captured = captured
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Hud"
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(14.0, 14.0)
	panel.custom_minimum_size = Vector2(560.0, 0.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.05, 0.06, 0.68)
	style.set_content_margin_all(10.0)
	style.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)
	_hud = RichTextLabel.new()
	_hud.bbcode_enabled = true
	_hud.fit_content = true
	_hud.scroll_active = false
	_hud.custom_minimum_size = Vector2(540.0, 0.0)
	_hud.add_theme_font_size_override("normal_font_size", 13)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_hud)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 13)
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_status)
	_build_reticle(layer)
	_radial = ConstructionRadial.new()
	_radial.name = "ConstructionRadial"
	layer.add_child(_radial)
	var radial_error := _radial.configure(_catalog)
	if radial_error != OK:
		push_error("ConstructionRadial configuration failed: %d" % radial_error)
	_radial.piece_selected.connect(_on_radial_piece_selected)
	_radial.menu_closed.connect(_on_radial_closed)


func _build_reticle(layer: CanvasLayer) -> void:
	var reticle := Control.new()
	reticle.name = "Reticle"
	reticle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(reticle)
	var color := Color(1.0, 1.0, 1.0, 0.88)
	for vertical in [true, false]:
		var bar := ColorRect.new()
		bar.color = color
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_reticle_bars.append(bar)
		bar.anchor_left = 0.5
		bar.anchor_top = 0.5
		bar.anchor_right = 0.5
		bar.anchor_bottom = 0.5
		if vertical:
			bar.offset_left = -1.0
			bar.offset_right = 1.0
			bar.offset_top = -9.0
			bar.offset_bottom = 9.0
		else:
			bar.offset_left = -9.0
			bar.offset_right = 9.0
			bar.offset_top = -1.0
			bar.offset_bottom = 1.0
		reticle.add_child(bar)


func _update_hud_error(message: String) -> void:
	if _hud != null:
		_hud.text = "[b]Ostravon — Construction Lab[/b]\n[color=#ff7777]Profils invalides : %s[/color]" % message


func _update_hud() -> void:
	if _hud == null:
		return
	var selected := _current_profile_id()
	var valid := bool(_last_solution.get("ok", false))
	var reason := _reason_label(str(_last_solution.get("reason", "")))
	var profile := _catalog.profile(selected)
	var step_degrees := int(round(_catalog.profile_rotation_step_degrees(profile,
		_mode == ConstructionPlacement.MODE_FREE)))
	var yaw_degrees := int(round(float(_last_solution.get("yaw_degrees",
		float(_yaw_steps) * float(step_degrees)))))
	var target := "sol"
	var target_kind := str(_last_solution.get("target_kind", ""))
	if target_kind == "anchor":
		target = "uid %d · %s → %s" % [
			int(_last_solution.get("target_uid", 0)),
			str(_last_solution.get("target_anchor", "")),
			str(_last_solution.get("piece_anchor", "")),
		]
		var count := int(_last_solution.get("candidate_count", 1))
		if count > 1:
			target += "  [%d/%d]" % [int(_last_solution.get("candidate_index", 0)) + 1, count]
	elif target_kind == "grid":
		target = "grille (origine uid %d)" % int(_last_solution.get("target_uid", 0))
	elif target_kind == "free":
		target = "placement libre"
	var dismantle_target := "aucune"
	if _hovered_uid != 0 and _state.contains(_hovered_uid):
		var piece := _state.piece(_hovered_uid)
		var hovered_piece_name := str(_catalog.profile(str(piece.get("profile_id", ""))).get("display_name", "pièce"))
		dismantle_target = "[color=#ffd27f][b]uid %d — %s[/b][/color]" % [_hovered_uid, hovered_piece_name]
	var piece_name := str(profile.get("display_name", selected))
	var lines: Array[String] = [
		"[b]Ostravon — Construction Lab (%s)[/b]" % lab_title,
		"Vue : [b]%s[/b] (V)  ·  Pièce : [b]%s[/b]  ·  Mode : [b]%s[/b] (M)  ·  Rotation : %d° (pas %d°, R)  ·  Posées : %d" % [
			str(CONTROL_MODE_LABELS.get(_control_mode, _control_mode)), piece_name,
			str(MODE_LABELS.get(_mode, _mode)), yaw_degrees, step_degrees, _state.piece_count()],
		"Cible : %s  ·  Démontage visé : %s" % [target, dismantle_target],
		"Dernière action : %s" % _last_action,
		"[color=#9fb3c8]B radial · V vue · T joueur ici · F3 debug · 1–9 · Tab ancre · G poser · D démonter · Échap souris[/color]",
	]
	if _debug_enabled:
		lines.append(_debug_hud_line())
	_hud.text = "\n".join(lines)
	_status.text = "PLACEMENT VALIDE" if valid else "PLACEMENT INVALIDE : %s" % reason
	_status.add_theme_color_override("font_color", Color(0.35, 0.95, 0.5) if valid else Color(1.0, 0.4, 0.35))
	_refresh_reticle_color(valid)


func _debug_hud_line() -> String:
	var raw_reason := str(_last_solution.get("reason", ""))
	var target_uid := int(_last_solution.get("target_uid", 0))
	var target_anchor := str(_last_solution.get("target_anchor", ""))
	var piece_anchor := str(_last_solution.get("piece_anchor", ""))
	var distance_value: Variant = _last_solution.get("snap_distance", null)
	var distance_text := "n/a" if distance_value == null else "%.3f" % float(distance_value)
	return "[color=#7fe3ff]DEBUG F3 : motif=%s (%s) · cible uid=%d %s → %s · candidats=%d/%d · ancre=%s · slot=%s · dist=%s[/color]" % [
		raw_reason,
		_reason_label(raw_reason),
		target_uid,
		target_anchor if not target_anchor.is_empty() else "-",
		piece_anchor if not piece_anchor.is_empty() else "-",
		int(_last_solution.get("candidate_index", 0)) + 1,
		int(_last_solution.get("candidate_count", 0)),
		int(_last_solution.get("candidate_anchor_count", 0)),
		str(bool(_last_solution.get("slot_aim", false))),
		distance_text,
	]


func _refresh_reticle_color(valid: bool) -> void:
	var color := RETICLE_COLOR_VALID if valid else RETICLE_COLOR_INVALID
	if _hovered_uid != 0:
		color = RETICLE_COLOR_HOVER
	for bar: ColorRect in _reticle_bars:
		bar.color = color


func _reason_label(reason: String) -> String:
	return str(REASON_LABELS.get(reason, reason))
