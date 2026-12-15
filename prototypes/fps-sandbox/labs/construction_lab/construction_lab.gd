extends Node3D

## Autonomous Construction Lab (P0.1).
##
## Not referenced by the main menu, First Playable or any shared scene. It
## exists to evaluate placement, snapping, rotation, collisions and dismantling
## with provisional profiles before any shared integration.

const PROFILES_PATH := "res://systems/construction/construction_profiles.json"
const MOVE_SPEED := 6.0
const SPRINT_MULTIPLIER := 2.0
const MOUSE_SENSITIVITY := 0.0025
const MAX_PITCH := 1.48
const MAX_RAY_DISTANCE := 100.0
const BOUNDS_XZ := 14.0
const MIN_HEIGHT := 0.5
const MAX_HEIGHT := 12.0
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

var _catalog: ConstructionCatalog
var _state: ConstructionState
var _world: ConstructionWorld
var _rig: Node3D
var _camera: Camera3D
var _hud: RichTextLabel
var _status: Label
var _preview: Node3D
var _preview_profile_id: String = ""
var _preview_valid: bool = false
var _has_preview: bool = false
var _selected_index: int = 0
var _yaw_steps: int = 0
var _yaw: float = 0.0
var _pitch: float = -0.28
var _mouse_captured: bool = false
var _last_solution: Dictionary = {}
var _last_action: String = "Prêt."


func _ready() -> void:
	_catalog = ConstructionCatalog.new()
	if _catalog.load_file(PROFILES_PATH) != OK:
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
	_rig.position = Vector3(0.0, 2.4, 6.5)
	_yaw = 0.0
	_pitch = -0.28
	_apply_look()
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	_build_hud()
	_set_mouse_captured(true)
	_select_profile(0)


func _apply_look() -> void:
	if _rig != null:
		_rig.rotation.y = _yaw
	if _camera != null:
		_camera.rotation.x = _pitch


func _process(delta: float) -> void:
	if _catalog == null or _world == null:
		return
	_move_camera(delta)
	_refresh_preview()
	_update_hud()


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
	if Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_E):
		move += Vector3.UP
	if Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_C):
		move -= Vector3.UP
	if move.length_squared() > 0.000001:
		move = move.normalized()
		var speed := MOVE_SPEED * (SPRINT_MULTIPLIER if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
		var position := _rig.global_position + move * speed * delta
		position.x = clampf(position.x, -BOUNDS_XZ, BOUNDS_XZ)
		position.z = clampf(position.z, -BOUNDS_XZ, BOUNDS_XZ)
		position.y = clampf(position.y, MIN_HEIGHT, MAX_HEIGHT)
		_rig.global_position = position


func _refresh_preview() -> void:
	var profile_id := _current_profile_id()
	if profile_id.is_empty():
		return
	var solution := _world.evaluate(profile_id, _camera.global_position, _ray_direction(), _yaw_steps, MAX_RAY_DISTANCE)
	_last_solution = solution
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


func _unhandled_input(event: InputEvent) -> void:
	if _catalog == null:
		return
	if event is InputEventMouseMotion and _mouse_captured:
		var motion := event as InputEventMouseMotion
		_yaw -= motion.relative.x * MOUSE_SENSITIVITY
		_pitch = clampf(_pitch - motion.relative.y * MOUSE_SENSITIVITY, -MAX_PITCH, MAX_PITCH)
		_apply_look()
		return
	if event is InputEventMouseButton and event.pressed:
		var button := event as InputEventMouseButton
		match button.button_index:
			MOUSE_BUTTON_LEFT:
				if not _mouse_captured:
					_set_mouse_captured(true)
				else:
					_place_selected()
			MOUSE_BUTTON_RIGHT:
				if _mouse_captured:
					_dismantle_aimed()
			MOUSE_BUTTON_WHEEL_UP:
				if _mouse_captured:
					_rotate(1)
			MOUSE_BUTTON_WHEEL_DOWN:
				if _mouse_captured:
					_rotate(-1)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		match key.physical_keycode:
			KEY_ESCAPE:
				_set_mouse_captured(not _mouse_captured)
			KEY_R:
				_rotate(-1 if key.shift_pressed else 1)
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
				_select_profile(int(key.physical_keycode - KEY_1))


func _place_selected() -> void:
	var profile_id := _current_profile_id()
	if profile_id.is_empty():
		return
	var result := _world.try_place(profile_id, _camera.global_position, _ray_direction(), _yaw_steps, MAX_RAY_DISTANCE)
	if bool(result.get("ok", false)):
		_last_action = "Posé : %s (uid %d)." % [_catalog.profile(profile_id)["display_name"], int(result["uid"])]
	else:
		_last_action = "Refusé : %s." % _reason_label(str(result.get("reason", "")))


func _dismantle_aimed() -> void:
	var result := _world.try_dismantle_aimed(_camera.global_position, _ray_direction(), MAX_RAY_DISTANCE)
	if bool(result.get("ok", false)):
		_last_action = "Démonté : %s (uid %d)." % [
			_catalog.profile(str(result.get("profile_id", ""))).get("display_name", "pièce"),
			int(result["uid"]),
		]
	else:
		_last_action = "Démontage refusé : %s." % _reason_label(str(result.get("reason", "")))


func _rotate(delta_steps: int) -> void:
	_yaw_steps = posmod(_yaw_steps + delta_steps, _catalog.rotation_steps())


func _select_profile(index: int) -> void:
	var ids := _catalog.ids()
	if ids.is_empty():
		return
	_selected_index = posmod(index, ids.size())
	_yaw_steps = 0


func _current_profile_id() -> String:
	if _catalog == null:
		return ""
	var ids := _catalog.ids()
	if ids.is_empty():
		return ""
	return ids[clampi(_selected_index, 0, ids.size() - 1)]


func _ray_direction() -> Vector3:
	return -_camera.global_transform.basis.z


func _set_mouse_captured(captured: bool) -> void:
	_mouse_captured = captured
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Hud"
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(16.0, 16.0)
	panel.custom_minimum_size = Vector2(640.0, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.05, 0.06, 0.78)
	style.set_content_margin_all(12.0)
	style.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	_hud = RichTextLabel.new()
	_hud.bbcode_enabled = true
	_hud.fit_content = true
	_hud.scroll_active = false
	_hud.custom_minimum_size = Vector2(616.0, 0.0)
	_hud.add_theme_font_size_override("normal_font_size", 15)
	column.add_child(_hud)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 15)
	column.add_child(_status)


func _update_hud_error(message: String) -> void:
	if _hud != null:
		_hud.text = "[b]Ostravon — Construction Lab[/b]\n[color=#ff7777]Profils invalides : %s[/color]" % message


func _update_hud() -> void:
	if _hud == null:
		return
	var ids := _catalog.ids()
	var selected := _current_profile_id()
	var names: Array[String] = []
	for index in ids.size():
		var label := "[%d] %s" % [index + 1, _catalog.profile(ids[index])["display_name"]]
		if ids[index] == selected:
			label = "[color=#ffd27f][b]%s[/b][/color]" % label
		names.append(label)
	var valid := bool(_last_solution.get("ok", false))
	var reason := _reason_label(str(_last_solution.get("reason", "")))
	var yaw_degrees := int(_last_solution.get("yaw_degrees", float(_yaw_steps) * rad_to_deg(_catalog.rotation_step_radians())))
	var target := "sol"
	if str(_last_solution.get("target_kind", "")) == "anchor":
		target = "uid %d · %s → %s" % [
			int(_last_solution.get("target_uid", 0)),
			str(_last_solution.get("target_anchor", "")),
			str(_last_solution.get("piece_anchor", "")),
		]
	_hud.text = "\n".join([
		"[b]Ostravon — Construction Lab (P0.1)[/b]",
		"Pièces : " + "   ".join(names),
		"Sélection : [b]%s[/b]   Rotation : %d° (R / Maj+R / molette)" % [selected, yaw_degrees],
		"Aimantation : %s   Pièces posées : %d" % [target, _state.piece_count()],
		"Dernière action : %s" % _last_action,
		"[color=#9fb3c8]ZQSD/WASD + souris : vol · Espace/E : monter · Ctrl/C : descendre · Maj : rapide · Clic gauche : poser · Clic droit : démonter · Échap : libérer la souris[/color]",
	])
	_status.text = "PLACEMENT VALIDE" if valid else "PLACEMENT INVALIDE : %s" % reason
	_status.add_theme_color_override("font_color", Color(0.35, 0.95, 0.5) if valid else Color(1.0, 0.4, 0.35))


func _reason_label(reason: String) -> String:
	return str(REASON_LABELS.get(reason, reason))
