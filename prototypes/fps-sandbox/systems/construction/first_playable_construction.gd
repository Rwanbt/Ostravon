class_name FirstPlayableConstruction
extends Node3D

## Construction mode of the real solo First Playable.
##
## Reuses the P0.1.6.1 solver, world adapter, radial V2 and piece factory. The
## player pays each profile's requirements from the live bag on a confirmed
## placement; dismantling refunds only the recorded paid cost. Demo/recipe
## placements never pass through this controller and therefore refund nothing.

const Ledger = preload("res://systems/construction/construction_resource_ledger.gd")
const Threshold = preload("res://systems/construction/first_playable_threshold.gd")
const WorldP0161 = preload("res://labs/construction_lab/construction_world_p0161.gd")
const Radial = preload("res://ui/construction/construction_radial.gd")

const PROFILES_PATH := "res://systems/construction/construction_profiles_axis_v3_roof.json"
const HAMMER_ID := "primitive_hammer"
const WORKBENCH_PROFILE := "workbench"
const WORKBENCH_ITEM := "primitive_bench"
const DOOR_FRAME_PROFILE := "door_frame"
const DEFAULT_PROFILE := "foundation"
const BUILD_REACH_METERS := 4.0
const BENCH_INTERACT_REACH := 2.6
const CAMERA_REACH_MARGIN := 0.30
const BENCH_USAGE_RADIUS := 3.0
const BENCH_VERTICAL_RANGE := 2.0
const ACTOR_EYE_HEIGHT := 1.68
const GROUND_SAMPLE_GRID := 5
const GROUND_SAMPLE_INSET := 0.02
const GROUND_CLEARANCE := 0.012
const MAX_GROUND_LIFT := 0.24
# Assists declared sockets whose rim is visible but whose hit normal points
# sideways (ground-level roof/gable placement). The solver still builds the
# transform and validates every collision and cost rule.
const ANCHOR_ASSIST_RADIUS := 0.6
const RADIAL_LAYER := 17
const PREVIEW_ALPHA := 0.30
const MODE_LABELS: Dictionary = {
	ConstructionPlacement.MODE_SMART: "accrochage",
	ConstructionPlacement.MODE_GRID: "grille",
	ConstructionPlacement.MODE_FREE: "libre",
}
const REASON_LABELS: Dictionary = {
	ConstructionPlacement.NO_TARGET: "aucune cible",
	ConstructionPlacement.OUT_OF_REACH: "hors de portée",
	ConstructionPlacement.INVALID_PROFILE: "pièce inconnue",
	ConstructionPlacement.UNSUPPORTED_SURFACE: "surface non supportée",
	ConstructionPlacement.NO_COMPATIBLE_ANCHOR: "aucun accrochage compatible",
	ConstructionPlacement.NO_ANCHOR_IN_RANGE: "aucun accrochage à portée",
	ConstructionPlacement.COLLISION: "collision",
	"NOT_A_PIECE": "aucune pièce visée",
	"UNKNOWN_PIECE": "pièce inconnue",
	"HAMMER_REQUIRED": "marteau requis",
	"MISSING_RESOURCES": "ressources insuffisantes",
	"NO_COST": "coût non défini",
	"NOT_ACTIVE": "mode construction inactif",
	"INVENTORY_FULL": "sac plein ou trop lourd",
	"INVALID_SOLUTION": "placement invalide",
	"COST_NOT_COMMITTED": "débit impossible",
}

var _player: FpsController
var _controls: LocalFpsInput
var _equipment: InventoryToolEquipment
var _status: Label
var _items: ItemCatalog
var _catalog: ConstructionCatalog
var _state: ConstructionState
var _world: ConstructionWorld
var _ledger := Ledger.new()
var _radial: ConstructionRadial
var _preview: Node3D
var _preview_profile_id: String = ""
var _preview_valid: bool = false
var _active: bool = false
var _selected_profile: String = DEFAULT_PROFILE
var _yaw_steps: int = 0
var _anchor_cycle: int = 0
var _preferred_target_uid: int = 0
var _preferred_anchor: String = ""
var _mode: String = ConstructionPlacement.MODE_SMART
var _last_solution: Dictionary = {}
var _preview_reason: String = ""
var _hovered_uid: int = 0
var _threshold_queue: Array[Dictionary] = []


func configure(player: FpsController, controls: LocalFpsInput, bag: InventoryContainer,
		items: ItemCatalog, equipment: InventoryToolEquipment, status: Label,
		hud: CanvasLayer) -> Error:
	if player == null or controls == null or bag == null or items == null \
			or equipment == null or status == null or hud == null:
		return ERR_INVALID_PARAMETER
	var catalog := ConstructionCatalog.new()
	if catalog.load_file(PROFILES_PATH) != OK:
		push_error(catalog.last_error)
		return ERR_INVALID_DATA
	_player = player
	_controls = controls
	_items = items
	_equipment = equipment
	_status = status
	_catalog = catalog
	_state = ConstructionState.new(_catalog)
	if _ledger.configure(bag, items) != OK:
		return ERR_INVALID_PARAMETER
	_world = WorldP0161.new()
	_world.name = "ConstructionWorld"
	add_child(_world)
	_world.setup(_catalog, _state)
	_world.set_ground_predicate(func(collider: Object) -> bool: return collider is Terrain3D)
	if not _build_radial(hud):
		return ERR_CANT_CREATE
	return OK


func _build_radial(hud: CanvasLayer) -> bool:
	var canvas := CanvasLayer.new()
	canvas.name = "ConstructionCanvas"
	canvas.layer = RADIAL_LAYER
	hud.add_child(canvas)
	_radial = Radial.new()
	_radial.name = "ConstructionRadial"
	canvas.add_child(_radial)
	if _radial.configure(_catalog) != OK:
		push_error("Construction radial configuration failed")
		return false
	_radial.piece_selected.connect(_on_piece_selected)
	_radial.menu_closed.connect(_on_radial_closed)
	return true


func _exit_tree() -> void:
	if _controls != null:
		_controls.set_look_suspended(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _active:
		if _radial != null and _radial.is_open():
			_radial.cancel_menu()
		_clear_hover()
		_hide_preview()


# --- Public state -----------------------------------------------------------

func world() -> ConstructionWorld:
	return _world


func catalog() -> ConstructionCatalog:
	return _catalog


func state() -> ConstructionState:
	return _state


func ledger() -> Ledger:
	return _ledger


func selected_profile_id() -> String:
	return _selected_profile


func is_active() -> bool:
	return _active


func is_radial_open() -> bool:
	return _radial != null and _radial.is_open()


func last_solution() -> Dictionary:
	return _last_solution


func preview_valid() -> bool:
	return _preview_valid


func has_hammer() -> bool:
	if _equipment == null:
		return false
	return str(_equipment.active_tool().get("item_id", "")) == HAMMER_ID


func can_build_now() -> bool:
	return has_hammer() or _ledger.quantity_of(WORKBENCH_ITEM) > 0


# Player-facing E interaction: the aimed placed workbench opens crafting.
func aimed_workbench_uid() -> int:
	if _state == null or _player == null or _world == null or not is_inside_tree():
		return 0
	var hit := _world.raycast(_camera_origin(), _view_direction(),
		_camera_reach(BENCH_INTERACT_REACH), [_player.get_rid()])
	if not bool(hit.get("valid", false)) or str(hit.get("surface", "")) != "piece":
		return 0
	var uid := int(hit.get("piece_uid", 0))
	if uid <= 0 or not _state.contains(uid):
		return 0
	var body := _world.piece_node(uid)
	if body == null or str(body.get_meta("profile_id", "")) != WORKBENCH_PROFILE:
		return 0
	var point: Vector3 = hit.get("point", Vector3.ZERO)
	var eye := _player_eye()
	if eye.distance_to(point) > BENCH_INTERACT_REACH:
		return 0
	var sight_direction := (point - eye).normalized()
	var sight := PhysicsRayQueryParameters3D.create(eye, point + sight_direction * 0.05,
		ConstructionWorld.QUERY_MASK, [_player.get_rid()])
	if get_world_3d().direct_space_state.intersect_ray(sight).get("collider") != body:
		return 0
	return uid


func is_workbench_aimed() -> bool:
	return aimed_workbench_uid() > 0


# Station gate re-evaluated on every crafting query and commit.
func has_nearby_workbench() -> bool:
	if _state == null or _player == null:
		return false
	var origin := _player.global_position
	for piece: Dictionary in _state.pieces():
		if str(piece.get("profile_id", "")) != WORKBENCH_PROFILE:
			continue
		var transform_value: Transform3D = piece["transform"]
		if absf(origin.y - transform_value.origin.y) > BENCH_VERTICAL_RANGE:
			continue
		var dx := origin.x - transform_value.origin.x
		var dz := origin.z - transform_value.origin.z
		if dx * dx + dz * dz <= BENCH_USAGE_RADIUS * BENCH_USAGE_RADIUS:
			return true
	return false


# --- Build mode -------------------------------------------------------------

func enter_build_mode(open_picker: bool = true) -> bool:
	if _active:
		return true
	if _controls == null or not _controls.is_captured():
		return false
	if not can_build_now():
		_report("Marteau requis pour construire — ou fabriquez un établi.")
		return false
	_active = true
	if not has_hammer():
		_selected_profile = WORKBENCH_PROFILE
	elif _selected_profile.is_empty() or not _catalog.contains(_selected_profile):
		_selected_profile = DEFAULT_PROFILE
	_yaw_steps = 0
	_anchor_cycle = 0
	_preferred_target_uid = 0
	_preferred_anchor = ""
	if open_picker:
		_open_radial()
	else:
		_report("Construction : %s." % _profile_name(_selected_profile))
	return true


func exit_build_mode(report: bool = true) -> void:
	if _radial != null and _radial.is_open():
		_radial.cancel_menu()
	if not _active:
		return
	_active = false
	_clear_hover()
	_hide_preview()
	_preferred_target_uid = 0
	_preferred_anchor = ""
	_anchor_cycle = 0
	if report:
		_report("Construction quittée.")


func select_profile(profile_id: String) -> bool:
	if _catalog == null or not _catalog.contains(profile_id):
		return false
	_selected_profile = profile_id
	_yaw_steps = 0
	_anchor_cycle = 0
	_preferred_target_uid = 0
	_preferred_anchor = ""
	return true


func open_piece_picker() -> bool:
	if not _active or _radial == null or _radial.is_open():
		return false
	_open_radial()
	return true


func _open_radial() -> void:
	if _radial == null or _radial.is_open():
		return
	_clear_hover()
	_hide_preview()
	_controls.set_look_suspended(true)
	_radial.open_menu(_selected_profile)


func _on_radial_closed() -> void:
	if _controls != null:
		_controls.set_look_suspended(false)


func _on_piece_selected(profile_id: String) -> void:
	if not has_hammer() and profile_id != WORKBENCH_PROFILE:
		_report("Marteau requis — posez d'abord l'établi.")
		return
	if select_profile(profile_id):
		_report("Pièce : %s." % _profile_name(profile_id))


# --- Input ------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if _radial != null and _radial.is_open():
		_radial.handle_input(event)
		get_viewport().set_input_as_handled()
		return
	if _controls == null or not _controls.is_captured():
		return
	if event is InputEventKey:
		_handle_key(event as InputEventKey)
		return
	if not _active or not (event is InputEventMouseButton):
		return
	var button := event as InputEventMouseButton
	if not button.pressed:
		return
	match button.button_index:
		MOUSE_BUTTON_LEFT:
			try_place_current()
			get_viewport().set_input_as_handled()
		MOUSE_BUTTON_RIGHT:
			try_dismantle_aimed()
			get_viewport().set_input_as_handled()
		MOUSE_BUTTON_WHEEL_UP:
			_rotate(1)
			get_viewport().set_input_as_handled()
		MOUSE_BUTTON_WHEEL_DOWN:
			_rotate(-1)
			get_viewport().set_input_as_handled()


func _handle_key(event: InputEventKey) -> void:
	if not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_B:
			if not _active:
				if enter_build_mode(true):
					get_viewport().set_input_as_handled()
			else:
				open_piece_picker()
				get_viewport().set_input_as_handled()
		KEY_X:
			if _active:
				exit_build_mode()
				get_viewport().set_input_as_handled()
		KEY_R:
			if _active:
				_rotate(-1 if event.shift_pressed else 1)
				get_viewport().set_input_as_handled()
		KEY_M:
			if _active:
				_cycle_mode()
				get_viewport().set_input_as_handled()


func _rotate(delta_steps: int) -> void:
	_yaw_steps = posmod(_yaw_steps + delta_steps, _rotation_steps())
	_anchor_cycle = 0


func _rotation_steps() -> int:
	if _catalog == null or not _catalog.contains(_selected_profile):
		return 1
	return _catalog.profile_rotation_steps(_catalog.profile(_selected_profile),
		_mode == ConstructionPlacement.MODE_FREE)


func _cycle_mode() -> void:
	var index := ConstructionPlacement.MODES.find(_mode)
	_mode = ConstructionPlacement.MODES[(index + 1) % ConstructionPlacement.MODES.size()]
	_anchor_cycle = 0
	_preferred_target_uid = 0
	_preferred_anchor = ""
	_yaw_steps = posmod(_yaw_steps, _rotation_steps())
	_report("Placement : %s." % str(MODE_LABELS.get(_mode, _mode)))


# --- Frame update and preview ----------------------------------------------

func _process(_delta: float) -> void:
	if not _active:
		return
	if _radial != null and _radial.is_open():
		return
	if not _controls.is_captured():
		_clear_hover()
		_hide_preview()
		return
	if not can_build_now():
		exit_build_mode(false)
		_report("Marteau requis — construction quittée.")
		return
	_update_hover()
	_refresh_preview()


func _physics_process(_delta: float) -> void:
	if _threshold_queue.is_empty():
		return
	var frame := Engine.get_physics_frames()
	var waiting: Array[Dictionary] = []
	for entry: Dictionary in _threshold_queue:
		if frame < int(entry["due_frame"]):
			waiting.append(entry)
			continue
		_attach_threshold_once(int(entry["uid"]))
	_threshold_queue = waiting


func _attach_threshold_once(uid: int) -> void:
	if not _state.contains(uid):
		return
	var body := _world.piece_node(uid) as StaticBody3D
	if body == null or not is_instance_valid(body):
		return
	if not Threshold.attach(body):
		_report("Seuil non posé : dégagez le cadre ou choisissez un terrain plus plat.")


func _update_hover() -> void:
	var hit := _world.raycast(_camera_origin(), _view_direction(), _camera_reach(BUILD_REACH_METERS),
		[_player.get_rid()])
	var uid := 0
	if bool(hit.get("valid", false)) and str(hit.get("surface", "")) == "piece":
		uid = int(hit.get("piece_uid", 0))
		if not _state.contains(uid):
			uid = 0
	_set_hover(uid)


func _set_hover(uid: int) -> void:
	if _hovered_uid == uid:
		return
	_hovered_uid = uid
	_world.set_hovered_piece(uid)


func _clear_hover() -> void:
	_set_hover(0)


func _refresh_preview() -> void:
	var profile_id := _selected_profile
	var profile := _catalog.profile(profile_id)
	var solution := _evaluate_current(profile_id)
	_last_solution = solution
	_remember_solution(solution)
	if _preview == null or _preview_profile_id != profile_id:
		if _preview != null:
			remove_child(_preview)
			_preview.queue_free()
		_preview = ConstructionPieceFactory.build_preview(profile)
		add_child(_preview)
		_preview_profile_id = profile_id
		_preview_valid = false
	var reason := _placement_rule_refusal(profile_id, profile)
	if reason.is_empty():
		reason = _solution_refusal(profile, solution)
	_preview_reason = reason
	var valid := reason.is_empty()
	var has_transform := bool(solution.get("has_transform", false))
	if has_transform:
		_preview.global_transform = solution["transform"]
	if valid != _preview_valid:
		ConstructionPieceFactory.set_preview_valid(_preview, valid)
		_preview_valid = valid
	_preview.visible = has_transform


# Solver evaluation plus a bounded terrain lift for ground pieces: the real
# terrain is sloped, so the flat footprint sits on the highest sampled point
# instead of clipping into the uphill side. The lift is applied to the ground
# hit before solving, so the shared solver still produces the transform.
func _evaluate_current(profile_id: String) -> Dictionary:
	var origin := _camera_origin()
	var direction := _view_direction()
	var hit := _world.raycast(origin, direction, _camera_reach(BUILD_REACH_METERS),
		[_player.get_rid()])
	if bool(hit.get("valid", false)):
		hit["distance"] = _player_eye().distance_to(hit["point"])
	var profile := _catalog.profile(profile_id)
	if not bool(hit.get("valid", false)) or str(hit.get("surface", "")) != "ground":
		return _evaluate_piece_hit(profile_id, profile, hit)
	if bool(profile.get("ground_allowed", false)):
		hit = _lift_ground_hit(profile_id, profile, hit)
	var solution := ConstructionPlacement.resolve(_catalog, _state, profile_id, hit,
		_yaw_steps, _mode, _placement_options())
	if bool(solution.get("ok", false)):
		var blocked := _world.placement_block_reason(profile, solution["transform"])
		if not blocked.is_empty():
			solution["ok"] = false
			solution["reason"] = blocked
			solution["blocked"] = true
		elif hit.has("ground_lift"):
			solution["ground_lift"] = hit["ground_lift"]
	return solution


func _evaluate_piece_hit(profile_id: String, profile: Dictionary, hit: Dictionary) -> Dictionary:
	var origin := _camera_origin()
	var direction := _view_direction()
	var solution := _world.evaluate(profile_id, origin, direction, _yaw_steps,
		_camera_reach(BUILD_REACH_METERS), _mode, _placement_options())
	if bool(solution.get("ok", false)):
		return solution
	var reason := str(solution.get("reason", ""))
	if str(hit.get("surface", "")) == "piece" \
			and (reason == ConstructionPlacement.NO_COMPATIBLE_ANCHOR
				or reason == ConstructionPlacement.NO_ANCHOR_IN_RANGE):
		var assisted := _anchor_assist(profile_id, profile, hit)
		if not assisted.is_empty():
			return assisted
	return solution


func _anchor_assist(profile_id: String, profile: Dictionary, hit: Dictionary) -> Dictionary:
	if not _state.contains(int(hit.get("piece_uid", 0))):
		return {}
	var hit_point: Vector3 = hit.get("point", Vector3.ZERO)
	var hit_distance := float(hit.get("distance", hit_point.distance_to(_camera_origin())))
	var candidate_role := str(profile.get("role", ""))
	var candidates: Array[Dictionary] = []
	for piece: Dictionary in _state.pieces():
		var target_uid := int(piece.get("uid", 0))
		var target_profile := _catalog.profile(str(piece.get("profile_id", "")))
		var target_role := str(target_profile.get("role", ""))
		if not _profile_accepts_role(profile, target_role):
			continue
		var target_transform: Transform3D = piece["transform"]
		for raw_anchor: Variant in target_profile.get("anchors", []):
			if not raw_anchor is Dictionary:
				continue
			var anchor: Dictionary = raw_anchor
			if not _anchor_accepts_role(anchor, candidate_role):
				continue
			var local_position := _vector3(anchor.get("position", []))
			var world_position := target_transform * local_position
			var distance := hit_point.distance_to(world_position)
			if distance > ANCHOR_ASSIST_RADIUS:
				continue
			var world_normal := (target_transform.basis
				* _vector3(anchor.get("normal", [])).normalized()).normalized()
			candidates.append({
				"target_uid": target_uid,
				"anchor_position": world_position,
				"anchor_normal": world_normal,
				"distance": distance,
			})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["distance"]) < float(b["distance"]))
	for candidate: Dictionary in candidates:
		var pseudo_hit := {
			"valid": true,
			"surface": "piece",
			"piece_uid": int(candidate["target_uid"]),
			"point": candidate["anchor_position"],
			"normal": candidate["anchor_normal"],
			"distance": hit_distance,
		}
		var solution := ConstructionPlacement.resolve(_catalog, _state, profile_id, pseudo_hit,
			_yaw_steps, _mode, _placement_options())
		if not bool(solution.get("ok", false)):
			continue
		if not _world.placement_block_reason(profile, solution["transform"]).is_empty():
			continue
		solution["anchor_assist"] = true
		return solution
	return {}


func _profile_accepts_role(profile: Dictionary, role: String) -> bool:
	for raw_anchor: Variant in profile.get("anchors", []):
		if raw_anchor is Dictionary and _anchor_accepts_role(raw_anchor as Dictionary, role):
			return true
	return false


func _anchor_accepts_role(anchor: Dictionary, role: String) -> bool:
	for accepted: Variant in anchor.get("accepts", []):
		if str(accepted) == role:
			return true
	return false


func _vector3(raw: Variant) -> Vector3:
	if not raw is Array or (raw as Array).size() != 3:
		return Vector3.ZERO
	var values: Array = raw
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


func _lift_ground_hit(profile_id: String, profile: Dictionary, hit: Dictionary) -> Dictionary:
	var raw := ConstructionPlacement.resolve(_catalog, _state, profile_id, hit,
		_yaw_steps, _mode, _placement_options())
	if not bool(raw.get("ok", false)):
		return hit
	var transform_value: Transform3D = raw["transform"]
	var highest := _highest_ground_under(profile, transform_value)
	var lift := highest - transform_value.origin.y + GROUND_CLEARANCE
	if lift <= 0.0 or lift > MAX_GROUND_LIFT:
		return hit
	hit["point"] = (hit["point"] as Vector3) + Vector3.UP * lift
	hit["ground_lift"] = lift
	return hit


func _highest_ground_under(profile: Dictionary, transform_value: Transform3D) -> float:
	var size := ConstructionPieceFactory.profile_size(profile)
	var span_x := maxf(0.0, size.x * 0.5 - GROUND_SAMPLE_INSET)
	var span_z := maxf(0.0, size.z * 0.5 - GROUND_SAMPLE_INSET)
	var space := _world.get_world_3d().direct_space_state
	var best := -INF
	var exclude: Array[RID] = [_player.get_rid()]
	for ix in range(GROUND_SAMPLE_GRID):
		var u := float(ix) / float(GROUND_SAMPLE_GRID - 1)
		for iz in range(GROUND_SAMPLE_GRID):
			var v := float(iz) / float(GROUND_SAMPLE_GRID - 1)
			var local := Vector3(lerpf(-span_x, span_x, u), 0.0, lerpf(-span_z, span_z, v))
			var world_point := transform_value * local
			var top := Vector3(world_point.x, transform_value.origin.y + 3.0, world_point.z)
			var bottom := Vector3(world_point.x, transform_value.origin.y - 3.0, world_point.z)
			var query := PhysicsRayQueryParameters3D.create(top, bottom,
				ConstructionWorld.WORLD_COLLISION_LAYER, exclude)
			query.collide_with_areas = false
			query.collide_with_bodies = true
			var hit := space.intersect_ray(query)
			if hit.is_empty() or not _world.is_natural_ground(hit.get("collider") as Object):
				continue
			best = maxf(best, float((hit["position"] as Vector3).y))
	return best


func _solution_refusal(profile: Dictionary, solution: Dictionary) -> String:
	if not bool(solution.get("ok", false)) or not bool(solution.get("has_transform", false)):
		return str(solution.get("reason", "INVALID_SOLUTION"))
	if not _within_player_reach(solution):
		return ConstructionPlacement.OUT_OF_REACH
	var transform_value: Transform3D = solution["transform"]
	return _world.placement_block_reason(profile, transform_value)


func _remember_solution(solution: Dictionary) -> void:
	if bool(solution.get("ok", false)) and str(solution.get("target_kind", "")) == "anchor":
		_preferred_target_uid = int(solution.get("target_uid", 0))
		_preferred_anchor = str(solution.get("target_anchor", ""))
	else:
		_preferred_target_uid = 0
		_preferred_anchor = ""


func _hide_preview() -> void:
	if _preview != null:
		_preview.visible = false
	_preview_valid = false
	_preview_reason = ""


func _placement_options() -> Dictionary:
	return {
		"preferred_target_uid": _preferred_target_uid,
		"preferred_anchor": _preferred_anchor,
		"anchor_cycle": _anchor_cycle,
	}


func _camera_origin() -> Vector3:
	return _player.active_aim_camera().global_position


func _view_direction() -> Vector3:
	return -_player.active_aim_camera().global_transform.basis.z


func _camera_reach(reach: float) -> float:
	return _camera_origin().distance_to(_player_eye()) + reach + CAMERA_REACH_MARGIN


func _player_eye() -> Vector3:
	return _player.global_position + Vector3.UP * ACTOR_EYE_HEIGHT


func _within_player_reach(solution: Dictionary) -> bool:
	var raw_point: Variant = solution.get("snap_point", null)
	var point := Vector3.ZERO
	if raw_point is Vector3:
		point = raw_point
	else:
		var raw_transform: Variant = solution.get("transform", null)
		if not raw_transform is Transform3D:
			return false
		point = (raw_transform as Transform3D).origin
	return _player_eye().distance_to(point) <= BUILD_REACH_METERS


# --- Placement and dismantling ---------------------------------------------

func try_place_current() -> Dictionary:
	if not _active or _radial == null or _radial.is_open() or not _controls.is_captured():
		return {"ok": false, "reason": "NOT_ACTIVE"}
	var profile_id := _selected_profile
	var solution := _evaluate_current(profile_id)
	_last_solution = solution
	var result := commit_placement(profile_id, solution)
	if not bool(result.get("ok", false)):
		_report("Posé refusé : %s." % _reason_text(str(result.get("reason", ""))))
	return result


# Authority-style commit: rule, geometry and reach checks all run before any
# state, node or bag mutation.
func commit_placement(profile_id: String, solution: Dictionary) -> Dictionary:
	if not _active:
		return _placement_refusal(profile_id, "NOT_ACTIVE", solution)
	if _catalog == null or not _catalog.contains(profile_id):
		return _placement_refusal(profile_id, ConstructionPlacement.INVALID_PROFILE, solution)
	var profile := _catalog.profile(profile_id)
	var rule_refusal := _placement_rule_refusal(profile_id, profile)
	if not rule_refusal.is_empty():
		return _placement_refusal(profile_id, rule_refusal, solution)
	if not bool(solution.get("ok", false)) or not bool(solution.get("has_transform", false)):
		return _placement_refusal(profile_id,
			str(solution.get("reason", "INVALID_SOLUTION")), solution)
	if not _within_player_reach(solution):
		return _placement_refusal(profile_id, ConstructionPlacement.OUT_OF_REACH, solution)
	var transform_value: Transform3D = solution["transform"]
	var blocked := _world.placement_block_reason(profile, transform_value)
	if not blocked.is_empty():
		return _placement_refusal(profile_id, blocked, solution)
	var requirements := Ledger.requirements_from_profile(profile)
	var placed := _state.place(profile_id, transform_value)
	if not bool(placed.get("ok", false)):
		return _placement_refusal(profile_id, str(placed.get("reason", "INVALID_PROFILE")), solution)
	var uid := int(placed["uid"])
	_world.add_piece_node(uid, profile_id, transform_value)
	if not _ledger.debit(requirements):
		_world.try_dismantle(uid)
		return _placement_refusal(profile_id, "COST_NOT_COMMITTED", solution)
	_ledger.record_paid(uid, requirements)
	var result := _after_piece_placed(uid, profile_id, solution, requirements)
	return result


func _after_piece_placed(uid: int, profile_id: String, solution: Dictionary,
		requirements: Array) -> Dictionary:
	var result := solution.duplicate(true)
	result["ok"] = true
	result["uid"] = uid
	result["profile_id"] = profile_id
	result["cost"] = requirements.duplicate(true)
	_anchor_cycle = 0
	if profile_id == DOOR_FRAME_PROFILE:
		_threshold_queue.append({"uid": uid, "due_frame": Engine.get_physics_frames() + 1})
	elif profile_id == WORKBENCH_PROFILE:
		_selected_profile = DEFAULT_PROFILE
		if not has_hammer():
			exit_build_mode(false)
			_report("Établi posé — approchez-vous et ouvrez la fabrication (E ou K).")
			return result
	_report("Posé : %s." % _profile_name(profile_id))
	return result


func _placement_rule_refusal(profile_id: String, profile: Dictionary) -> String:
	if profile_id != WORKBENCH_PROFILE and not has_hammer():
		return "HAMMER_REQUIRED"
	var requirements := Ledger.requirements_from_profile(profile)
	if requirements.is_empty():
		return "NO_COST"
	if not _ledger.can_afford(requirements):
		return "MISSING_RESOURCES"
	return ""


func try_dismantle_aimed() -> Dictionary:
	if not _active or _radial == null or _radial.is_open() or not _controls.is_captured():
		return _dismantle_refusal(0, "NOT_ACTIVE")
	var hit := _world.raycast(_camera_origin(), _view_direction(), BUILD_REACH_METERS,
		[_player.get_rid()])
	if not bool(hit.get("valid", false)):
		return _dismantle_refusal(0, ConstructionPlacement.NO_TARGET)
	if str(hit.get("surface", "")) != "piece":
		return _dismantle_refusal(0, "NOT_A_PIECE")
	return dismantle_piece(int(hit.get("piece_uid", 0)))


func dismantle_piece(uid: int) -> Dictionary:
	if not _state.contains(uid):
		return _dismantle_refusal(uid, "UNKNOWN_PIECE")
	var owed: Array = []
	if _ledger.has_paid_cost(uid):
		owed = _ledger.paid_cost(uid)
		if not _ledger.can_refund(owed):
			_report("Sac plein ou trop lourd — démontage impossible.")
			return _dismantle_refusal(uid, "INVENTORY_FULL")
	var removed := _world.try_dismantle(uid)
	if not bool(removed.get("ok", false)):
		return _dismantle_refusal(uid, str(removed.get("reason", "UNKNOWN_PIECE")))
	var refunded: Array = []
	if not owed.is_empty():
		var recorded := _ledger.take_paid(uid)
		if _ledger.refund(recorded):
			refunded = recorded
		else:
			push_error("Validated construction refund failed for uid %d" % uid)
	var profile_id := str(removed.get("profile_id", ""))
	_after_piece_removed(uid, profile_id, refunded)
	return {"ok": true, "uid": uid, "profile_id": profile_id, "refunded": refunded}


func _after_piece_removed(uid: int, profile_id: String, refunded: Array) -> void:
	if _hovered_uid == uid:
		_set_hover(0)
	if _preferred_target_uid == uid:
		_preferred_target_uid = 0
		_preferred_anchor = ""
	_anchor_cycle = 0
	if refunded.is_empty():
		_report("Démonté : %s — pièce non payée, aucun remboursement." % _profile_name(profile_id))
	else:
		_report("Démonté : %s — matériaux rendus." % _profile_name(profile_id))


func _placement_refusal(profile_id: String, reason: String, solution: Dictionary) -> Dictionary:
	var result := solution.duplicate(true)
	result["ok"] = false
	result["profile_id"] = profile_id
	result["reason"] = reason
	return result


func _dismantle_refusal(uid: int, reason: String) -> Dictionary:
	_report("Démontage refusé : %s." % _reason_text(reason))
	return {"ok": false, "uid": uid, "reason": reason}


# --- Contextual prompt ------------------------------------------------------

func prompt_text() -> String:
	if not _active:
		return ""
	if _radial != null and _radial.is_open():
		return "Choisissez une pièce — molette : variante · clic gauche : confirmer · B / Échap : fermer"
	if not _controls.is_captured():
		return ""
	var profile := _catalog.profile(_selected_profile)
	var requirements := Ledger.requirements_from_profile(profile)
	var cost := _cost_text(requirements)
	var refusal := _placement_rule_refusal(_selected_profile, profile)
	if refusal.is_empty():
		refusal = _preview_reason
	if not refusal.is_empty():
		return "%s — %s" % [_profile_name(_selected_profile), _reason_text(refusal)]
	return "Poser : %s (%s) · clic gauche · B pièces · R tourner · X quitter" % [
		_profile_name(_selected_profile), cost]


func _cost_text(requirements: Array) -> String:
	if requirements.is_empty():
		return "gratuit"
	var parts: Array[String] = []
	for raw: Variant in requirements:
		var entry: Dictionary = raw
		var item_id := str(entry["item_id"])
		var definition := _items.definition(item_id)
		var label := str(definition.get("display_name", item_id))
		parts.append("%s ×%d" % [label, int(entry["quantity"])])
	return " · ".join(parts)


func _profile_name(profile_id: String) -> String:
	if _catalog == null or not _catalog.contains(profile_id):
		return profile_id
	return str(_catalog.profile(profile_id).get("display_name", profile_id))


func _reason_text(reason: String) -> String:
	return str(REASON_LABELS.get(reason, reason))


func _report(message: String) -> void:
	if _status != null:
		_status.text = message
