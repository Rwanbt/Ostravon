extends SceneTree

## Shared real-input harness for the Jalon A expedition suites. Every action
## on the proof paths goes through real InputMap keys, mouse motion/click
## events and world interactions; only targeted refusal tests may pose the
## player directly (as existing VS01 suites do).

const MENU_SCENE := "res://ui/menus/main_menu.tscn"
const MENU_LABEL := "First Playable"
const VALLEY_SCENE_NAME := "ValleyExpedition"
const ROUTE_STEP_M := 8.0
const TIMEOUT_SECONDS := 900.0
const KEY_AXE_SLOT := KEY_5
const KEY_HAMMER_SLOT := KEY_7

var _lab: Node
var _player: FpsController
var _local: LocalFpsInput
var _world: WorldItemField
var _overlay: CanvasLayer
var _bag: InventoryContainer
var _equipment: InventoryToolEquipment
var _survival: Node
var _construction: FirstPlayableConstruction
var _crafting: CraftingPanel
var _merchant: MerchantShop
var _presentation: FpsPresentation
var _terrain_data: Object
var _manifest: Dictionary = {}
var _steps: ValleyBrokenSteps
var _depot: ValleyDepot
var _keys_down: Dictionary = {}
var _bad_drops: Dictionary = {}
var _harvested_trees: Dictionary = {}
var _checks := 0
var _failures := 0
var _physics_delta := 1.0 / 60.0


# --- Session setup ------------------------------------------------------------

func _open_valley_from_menu() -> bool:
	change_scene_to_file(MENU_SCENE)
	await scene_changed
	await process_frame
	var button := _find_button(current_scene, MENU_LABEL)
	_check(button != null, "The real main menu exposes the First Playable button")
	if button == null:
		return false
	button.pressed.emit()
	await scene_changed
	for frame in range(10):
		await physics_frame
	_lab = current_scene
	var opened := _lab != null and _lab.name == VALLEY_SCENE_NAME
	_check(opened, "The First Playable button opens the valley expedition (Jalon A)")
	if not opened:
		return false
	_check(str(_lab.get("starting_profile")) == "first_playable",
		"The valley starts the solo first_playable profile")
	await _bind_session()
	return true


func _bind_session() -> void:
	_close_background_pause()
	_player = _lab.get_node("Player") as FpsController
	_local = _player.get_node("LocalInput") as LocalFpsInput
	_world = _lab.get_node("MiningFragments") as WorldItemField
	_overlay = _lab.get_node("MiningInventory")
	_bag = _overlay.inventory_bag()
	_equipment = _overlay.tool_equipment()
	_survival = _lab.get_node("PrimitiveSurvival")
	_crafting = _lab.get_node("CraftingPanel") as CraftingPanel
	_construction = _lab.get_node("FirstPlayableConstruction") as FirstPlayableConstruction
	_merchant = _lab.get_node("Merchant") as MerchantShop
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_terrain_data = _lab.get_node("Terrain3D").get("data")
	_manifest = _lab.call("manifest")
	_steps = _lab.call("steps")
	_depot = _lab.call("depot")
	_physics_delta = get_root().get_physics_process_delta_time()
	if not _local.capture_changed.is_connected(_debug_capture_changed):
		_local.capture_changed.connect(_debug_capture_changed)
	for frame in range(6):
		await physics_frame


func _debug_capture_changed(captured: bool) -> void:
	print("DEBUG capture_changed=", captured, " physics_frame=", Engine.get_physics_frames(),
		" pos=", _player.global_position if _player != null else Vector3.ZERO)
	if not captured:
		print_stack()


# Focus loss in windowed tools pauses the game; suites resume so real inputs
# keep acting on the live session.
func _close_background_pause() -> void:
	if _lab == null:
		return
	var pause := _lab.get_node_or_null("PauseMenu")
	if pause != null:
		if bool(pause.call("is_open")):
			pause.call("resume")
	var local := _lab.get_node_or_null("Player/LocalInput")
	if local != null and not bool(local.call("is_captured")):
		local.call("set_capture", true)


# --- Frame and input helpers --------------------------------------------------

func _settle_frames(count: int) -> void:
	for frame in range(count):
		await physics_frame


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)
		await process_frame
	await physics_frame


func _click(button_index: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button_index
		event.pressed = pressed
		root.push_input(event)


func _set_action_key(action: StringName, down: bool) -> void:
	if bool(_keys_down.get(action, false)) == down:
		return
	_keys_down[action] = down
	var code := _action_key_code(action)
	if code == KEY_NONE:
		return
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _action_key_code(action: StringName) -> Key:
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey:
			return (event as InputEventKey).physical_keycode
	return KEY_NONE


func _release_strafe_keys() -> void:
	_set_action_key(&"move_left", false)
	_set_action_key(&"move_right", false)


func _release_move_keys() -> void:
	_set_action_key(&"move_forward", false)
	_set_action_key(&"move_backward", false)
	_release_strafe_keys()
	_set_action_key(&"sprint", false)


func _send_mouse_look(dx: float, dy: float) -> void:
	if not _local.is_captured():
		return
	var event := InputEventMouseMotion.new()
	event.screen_relative = Vector2(dx, dy)
	event.relative = Vector2(dx, dy)
	root.push_input(event)


func _radians_per_pixel() -> float:
	return deg_to_rad(maxf(_local.mouse_sensitivity, 0.001))


func _aim_at_world_point(target: Vector3) -> void:
	for attempt in range(16):
		var camera := _player.active_aim_camera()
		var forward := -camera.global_basis.z
		var desired := (target - camera.global_position).normalized()
		var yaw_error := wrapf(atan2(-desired.x, -desired.z)
			- atan2(-forward.x, -forward.z), -PI, PI)
		var pitch_error := atan2(desired.y, Vector2(desired.x, desired.z).length()) \
			- atan2(forward.y, Vector2(forward.x, forward.z).length())
		if absf(yaw_error) < 0.003 and absf(pitch_error) < 0.003:
			break
		_send_mouse_look(-yaw_error / _radians_per_pixel(), -pitch_error / _radians_per_pixel())
		await physics_frame
	await _settle_frames(2)


# --- Terrain and route helpers ------------------------------------------------

func _terrain_height(x: float, z: float) -> float:
	return float(_terrain_data.call("get_height", Vector3(x, 0.0, z)))


func _ground_point_xz(x: float, z: float) -> Vector3:
	return Vector3(x, _terrain_height(x, z) + 0.03, z)


func _flat_direction(vector: Vector3) -> Vector3:
	var flat := Vector3(vector.x, 0.0, vector.z)
	if flat.length_squared() < 0.001:
		return Vector3(0.0, 0.0, 1.0)
	return flat.normalized()


func _stand_point_around(target: Vector3, from: Vector3, distance: float) -> Vector3:
	var direction := _flat_direction(from - target)
	return _ground_point_xz(target.x + direction.x * distance, target.z + direction.z * distance)


func _route_points(route_key: String) -> Array[Vector3]:
	var points: Array[Vector3] = []
	for raw: Variant in (_manifest.get("roads", {}) as Dictionary).get(route_key, []):
		points.append(_vec3(raw))
	return points


func _route_waypoints(route_key: String, from_s: float, to_s: float, reverse := false) -> Array[Vector3]:
	var points := _route_points(route_key)
	var cumulative: Array[float] = [0.0]
	for index in range(points.size() - 1):
		cumulative.append(cumulative[index] + Vector2(points[index + 1].x - points[index].x,
			points[index + 1].z - points[index].z).length())
	var total: float = cumulative[cumulative.size() - 1]
	from_s = clampf(from_s, 0.0, total)
	to_s = clampf(to_s, 0.0, total)
	var count := maxi(1, int(ceil(absf(to_s - from_s) / ROUTE_STEP_M)))
	var waypoints: Array[Vector3] = []
	for step in range(count + 1):
		var fraction := float(step) / float(count)
		var s := lerpf(from_s, to_s, fraction)
		waypoints.append(_sample_route(points, cumulative, s))
	if reverse:
		waypoints.reverse()
	return waypoints


func _sample_route(points: Array[Vector3], cumulative: Array[float], s: float) -> Vector3:
	for index in range(points.size() - 1):
		if s <= cumulative[index + 1] or index == points.size() - 2:
			var length := cumulative[index + 1] - cumulative[index]
			var t := 0.0 if length <= 0.0001 else clampf((s - cumulative[index]) / length, 0.0, 1.0)
			var point := points[index].lerp(points[index + 1], t)
			return _ground_point_xz(point.x, point.z)
	return points[points.size() - 1]


func _walk_timeout(target: Vector3) -> int:
	var distance := _player.global_position.distance_to(target)
	return maxi(260, int(distance * 62.0) + 260)


func _walk_to(target: Vector3, stop_distance: float, timeout_frames: int) -> bool:
	_close_background_pause()
	var target_flat := Vector2(target.x, target.z)
	var start_flat := Vector2(_player.global_position.x, _player.global_position.z)
	var span := target_flat - start_flat
	var line_length := span.length()
	var line_dir := span / line_length if line_length > 0.001 else Vector2(0.0, -1.0)
	var line_right := Vector2(-line_dir.y, line_dir.x)
	_set_action_key(&"sprint", false)
	_set_action_key(&"move_forward", true)
	var last_position := _player.global_position
	var stuck_cycles := 0
	var arrived := false
	for frame in range(timeout_frames):
		var position := _player.global_position
		var flat := Vector2(position.x, position.z)
		var delta := target_flat - flat
		if delta.length() <= stop_distance:
			arrived = true
			break
		var desired_yaw := atan2(-delta.x, -delta.y)
		var error := wrapf(desired_yaw - _player.rotation.y, -PI, PI)
		if absf(error) > 0.015:
			_send_mouse_look(-error / _radians_per_pixel(), 0.0)
		# Real strafe keys keep the walker on the straight line to the waypoint:
		# narrow doorways, stairs and bridge decks stay centred.
		var cross_track := (flat - start_flat).dot(line_right)
		if cross_track > 0.06:
			_set_action_key(&"move_left", true)
			_set_action_key(&"move_right", false)
		elif cross_track < -0.06:
			_set_action_key(&"move_right", true)
			_set_action_key(&"move_left", false)
		else:
			_release_strafe_keys()
		await physics_frame
		# Ignore the first second of acceleration before judging progress.
		if frame >= 48 and frame % 24 == 0:
			var moved := position.distance_to(last_position)
			if moved < 0.18:
				stuck_cycles += 1
				if stuck_cycles >= 5:
					var pause := _lab.get_node_or_null("PauseMenu")
					print("DEBUG stuck captured=", _local.is_captured(), " suspended=", _local.get("_suspended"),
						" pause_open=", pause.call("is_open") if pause != null else "?",
						" mouse_mode=", Input.mouse_mode, " velocity=", _player.velocity,
						" floor=", _player.is_on_floor(), " pos=", _player.global_position)
					break
				await _sidestep(1.0 if stuck_cycles % 2 == 1 else -1.0)
				start_flat = Vector2(_player.global_position.x, _player.global_position.z)
			else:
				stuck_cycles = 0
			last_position = _player.global_position
	_set_action_key(&"move_forward", false)
	_set_action_key(&"sprint", false)
	_release_strafe_keys()
	await _settle_frames(6)
	if not arrived:
		print("EXPEDITION walk stopped pos=", _player.global_position, " target=", target,
			" distance=", _player.global_position.distance_to(target), " stuck=", stuck_cycles)
	return arrived


func _sidestep(side: float) -> void:
	var action: StringName = &"move_right" if side > 0.0 else &"move_left"
	_set_action_key(action, true)
	for frame in range(26):
		await physics_frame
	_set_action_key(action, false)
	await _settle_frames(3)


func _walk_waypoints(waypoints: Array[Vector3], label: String, stop_distance := 1.4) -> bool:
	for index in range(waypoints.size()):
		var waypoint := waypoints[index]
		var arrived := await _walk_to(waypoint, stop_distance, _walk_timeout(waypoint))
		if not arrived:
			print("EXPEDITION waypoint failed label=", label, " index=", index, "/", waypoints.size())
			return false
	print("EXPEDITION reached ", label, " pos=", _player.global_position)
	return true


func _walk_route(route_key: String, label: String, from_s := 0.0, to_s := -1.0,
		reverse := false) -> bool:
	var points := _route_points(route_key)
	var total := 0.0
	for index in range(points.size() - 1):
		total += Vector2(points[index + 1].x - points[index].x, points[index + 1].z - points[index].z).length()
	if to_s < 0.0:
		to_s = total
	var waypoints := _route_waypoints(route_key, from_s, to_s, reverse)
	return await _walk_waypoints(waypoints, label)


# --- World frames -------------------------------------------------------------

func _structure_local_to_world(frame_node: Node3D, local: Vector3) -> Vector3:
	return frame_node.global_transform * local


# --- Inventory helpers --------------------------------------------------------

func _count(item_id: String) -> int:
	var total := 0
	for index in range(_bag.capacity()):
		var stack := _bag.slot(index)
		if not stack.is_empty() and str(stack["item_id"]) == item_id:
			total += int(stack["quantity"])
	return total


func _visible_plank_count() -> int:
	var visible := 0
	for child: Node in _depot.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).visible:
			visible += 1
	return visible


func _world_drop_count(item_id: String) -> int:
	var total := 0
	for raw_id: Variant in _world.drop_ids():
		var snapshot := _world.drop_snapshot(int(raw_id))
		var stack: Dictionary = snapshot.get("stack", {})
		if str(stack.get("item_id", "")) == item_id:
			total += 1
	return total


func _nearest_drop(item_id: String) -> Dictionary:
	var best: Dictionary = {}
	var best_distance := INF
	for raw_id: Variant in _world.drop_ids():
		var drop_id := int(raw_id)
		if _bad_drops.has(drop_id):
			continue
		var snapshot := _world.drop_snapshot(drop_id)
		var stack: Dictionary = snapshot.get("stack", {})
		if str(stack.get("item_id", "")) != item_id:
			continue
		var position: Vector3 = snapshot["position"]
		var distance := Vector2(position.x - _player.global_position.x,
			position.z - _player.global_position.z).length()
		if distance < best_distance:
			best_distance = distance
			best = {"id": drop_id, "position": position}
	return best


func _pickup_nearest_item(item_id: String) -> bool:
	var drop := _nearest_drop(item_id)
	if drop.is_empty():
		return false
	var drop_id := int(drop["id"])
	var position: Vector3 = drop["position"]
	var directions: Array[Vector3] = [Vector3(0, 0, 1), Vector3(1, 0, 0),
		Vector3(0, 0, -1), Vector3(-1, 0, 0)]
	directions.push_front(_flat_direction(_player.global_position - position))
	for direction: Vector3 in directions:
		var stand := _ground_point_xz(position.x + direction.x * 0.95, position.z + direction.z * 0.95)
		await _walk_to(stand, 0.35, minf(_walk_timeout(stand), 420))
		await _aim_at_world_point(position + Vector3.UP * 0.05)
		var before := _count(item_id)
		await _key(KEY_E)
		await _settle_frames(2)
		if _count(item_id) > before and not _world.drop_ids().has(drop_id):
			return true
	_bad_drops[drop_id] = true
	return false


func _collect_drop_item(item_id: String, target: int) -> bool:
	var guard := 0
	while _count(item_id) < target and guard < 24:
		guard += 1
		if not await _pickup_nearest_item(item_id):
			if _nearest_drop(item_id).is_empty():
				break
			continue
	return _count(item_id) >= target


func _nearest_fiber_patch(excluded: Dictionary = {}) -> Node3D:
	var best: Node3D = null
	var best_distance := INF
	for child: Node in _survival.get_children():
		if not child.has_method("take") or not child.has_method("prompt_text"):
			continue
		if excluded.has(child.get_instance_id()):
			continue
		if int(child.call("remaining")) <= 0:
			continue
		var node := child as Node3D
		var distance := node.global_position.distance_to(_player.global_position)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func _collect_fiber(target: int) -> bool:
	var excluded := {}
	var guard := 0
	while _count("primitive_fiber") < target and guard < 48:
		guard += 1
		var patch := _nearest_fiber_patch(excluded)
		if patch == null:
			break
		var position := patch.global_position
		var stand := _stand_point_around(position, _player.global_position, 1.35)
		await _walk_to(stand, 0.4, minf(_walk_timeout(stand), 700))
		await _aim_at_world_point(position + Vector3.UP * 0.42)
		var before := _count("primitive_fiber")
		await _key(KEY_E)
		await _settle_frames(2)
		if _count("primitive_fiber") <= before:
			excluded[patch.get_instance_id()] = true
		elif int(patch.call("remaining")) <= 0:
			excluded[patch.get_instance_id()] = true
	print("EXPEDITION fibers=", _count("primitive_fiber"), "/", target)
	return _count("primitive_fiber") >= target


func _punch_bush(bush_index: int, hits: int) -> bool:
	var bushes: Array = _survival.call("bushes")
	if bush_index < 0 or bush_index >= bushes.size():
		return false
	var bush := bushes[bush_index] as Node3D
	var position := bush.global_position
	var stand := _stand_point_around(position, _player.global_position, 2.0)
	await _walk_to(stand, 0.4, minf(_walk_timeout(stand), 700))
	await _aim_at_world_point(position + Vector3.UP * 0.5)
	for hit in range(hits):
		_click()
		await create_timer(0.78).timeout
	return true


# --- Crafting and construction helpers ----------------------------------------

func _open_crafting_panel() -> bool:
	await _key(KEY_K)
	return _crafting.is_open()


func _close_crafting_panel() -> bool:
	await _key(KEY_K)
	return not _crafting.is_open() and _local.is_captured()


func _craft_in_panel(recipe_id: String, quantity: int, expected_item: String) -> bool:
	var cards: Dictionary = _crafting.get("_cards")
	var card := cards.get(recipe_id) as Button
	if card == null:
		print("EXPEDITION missing recipe card ", recipe_id)
		return false
	var before := _count(expected_item)
	card.pressed.emit()
	await process_frame
	var spin := _crafting.get("_quantity") as SpinBox
	spin.value = quantity
	await process_frame
	var craft_button := _crafting.get("_craft") as Button
	if craft_button == null or craft_button.disabled:
		return false
	craft_button.pressed.emit()
	var guard := 0
	while not (_crafting.get("_pending") as Dictionary).is_empty() and guard < 3600:
		await process_frame
		guard += 1
	await process_frame
	return _count(expected_item) >= before + quantity


func _equip_tool(slot: int, key: Key, item_id: String) -> bool:
	var index := -1
	for bag_index in range(_bag.capacity()):
		var stack := _bag.slot(bag_index)
		if not stack.is_empty() and str(stack["item_id"]) == item_id:
			index = bag_index
			break
	if index < 0:
		return false
	var payload: Dictionary = _overlay.call("_payload", false, index)
	if payload.is_empty():
		return false
	if not bool(_overlay.call("_drop", true, slot, payload, false)):
		return false
	await _key(key)
	return str(_equipment.active_tool().get("item_id", "")) == item_id


func _find_placeable_ground_near(profile_id: String, origin: Vector3,
		max_radius := 24.0, facing_origin: Vector3 = Vector3.INF) -> Dictionary:
	var profile: Dictionary = _construction.catalog().profile(profile_id)
	var size: Vector3 = ConstructionPieceFactory.profile_size(profile)
	var toward_anchor := origin if facing_origin == Vector3.INF else facing_origin
	for radius in range(0, int(max_radius) + 1, 2):
		var count := 1 if radius == 0 else 14
		for index in range(count):
			var angle := TAU * float(index) / float(count)
			var center := Vector2(origin.x + cos(angle) * float(radius),
				origin.z + sin(angle) * float(radius))
			var ground := _terrain_height(center.x, center.y)
			var highest := ground
			var lowest := ground
			for ix in range(5):
				for iz in range(5):
					var fraction_x := float(ix) / 4.0
					var fraction_z := float(iz) / 4.0
					var sample := _terrain_height(center.x + (fraction_x - 0.5) * size.x,
						center.y + (fraction_z - 0.5) * size.z)
					highest = maxf(highest, sample)
					lowest = minf(lowest, sample)
			if highest - lowest > 0.22:
				continue
			var target_point := Vector3(center.x, highest + 0.012, center.y)
			var candidate := Transform3D(Basis.IDENTITY, target_point)
			if not _construction.world().placement_block_reason(profile, candidate).is_empty():
				continue
			var toward := Vector2(toward_anchor.x - center.x, toward_anchor.z - center.y)
			if toward.length_squared() < 0.01:
				toward = Vector2(0, 1)
			toward = toward.normalized()
			for turn: float in [0.0, 0.785, -0.785, 1.571, -1.571, 2.356, -2.356, 3.142]:
				var direction := toward.rotated(turn)
				var stand_x := center.x + direction.x * 2.3
				var stand_z := center.y + direction.y * 2.3
				var stand_y := _terrain_height(stand_x, stand_z)
				var eye := Vector3(stand_x, stand_y + 1.68, stand_z)
				if eye.distance_to(target_point) > 3.9:
					continue
				var to_target := target_point - eye
				var length := to_target.length()
				if length < 0.3:
					continue
				var hit := _construction.world().raycast(eye, to_target / length, length + 0.22,
					[_player.get_rid()])
				if bool(hit.get("valid", false)) and float(hit.get("distance", 0.0)) < length - 0.22:
					continue
				return {"stand": Vector3(stand_x, stand_y, stand_z), "target": target_point}
	return {}


func _place_piece_through_inputs(profile_id: String, origin: Vector3,
		max_radius := 5.0) -> bool:
	await _key(KEY_B)
	if not _construction.is_active() or not _construction.is_radial_open():
		return false
	await _key(KEY_ENTER)
	if _construction.is_radial_open() or _construction.selected_profile_id() != profile_id:
		return false
	for attempt in range(10):
		var spot := _find_placeable_ground_near(profile_id, origin, max_radius)
		if spot.is_empty():
			return false
		var stand: Vector3 = spot["stand"]
		await _walk_to(stand, 0.4, minf(_walk_timeout(stand), 900))
		var target: Vector3 = spot["target"]
		await _aim_at_world_point(target)
		await _settle_frames(4)
		var before := _construction.state().piece_count()
		_click()
		await _settle_frames(5)
		if _construction.state().piece_count() > before:
			return true
	return false


# --- Timber helpers -----------------------------------------------------------

func _nearest_unharvested_timber(max_distance: float = 90.0) -> PhysicalTimber:
	var best: PhysicalTimber = null
	var best_distance := INF
	for child: Node in _lab.get_node("Resources").get_children():
		var tree := child as PhysicalTimber
		if tree == null or _harvested_trees.has(tree.get_instance_id()):
			continue
		if tree.state != PhysicalTimber.State.STANDING:
			continue
		var distance := tree.global_position.distance_to(_player.global_position)
		if distance < best_distance and distance <= max_distance:
			best_distance = distance
			best = tree
	return best


func _tree_for_hit(hit: Dictionary) -> PhysicalTimber:
	var node := hit.get("collider") as Node
	while node != null:
		if node is PhysicalTimber:
			return node as PhysicalTimber
		node = node.get_parent()
	return null


func _aim_tree_trunk(tree: PhysicalTimber) -> bool:
	for height: float in [0.95, 0.7, 1.15, 1.35, 0.5, 1.55]:
		await _aim_at_world_point(tree.global_position + Vector3.UP * height)
		if _tree_for_hit(_world.tool_hit(2.5)) == tree:
			return true
	return false


func _fell_cut_and_recover(tree: PhysicalTimber) -> bool:
	if tree.state != PhysicalTimber.State.STANDING:
		return false
	if not await _aim_tree_trunk(tree):
		return false
	for chop in range(PhysicalTimber.CHOPS_TO_FELL):
		_click()
		await create_timer(0.66).timeout
	if tree.state == PhysicalTimber.State.STANDING:
		return false
	for frame in range(900):
		if tree.state == PhysicalTimber.State.FALLEN:
			break
		await physics_frame
	if tree.state != PhysicalTimber.State.FALLEN:
		return false
	var body := tree.get_node_or_null("FallingTrunk") as RigidBody3D
	if body == null:
		return false
	var cut_point := body.to_global(Vector3(0.0, -0.75, 0.0))
	var flank := Vector3.UP.cross(body.global_basis.y).normalized()
	for side: float in [1.0, -1.0]:
		for distance: float in [1.32, 1.6, 1.85]:
			var stand := _ground_point_xz(cut_point.x + flank.x * side * distance,
				cut_point.z + flank.z * side * distance)
			await _walk_to(stand, 0.35, minf(_walk_timeout(stand), 420))
			await _aim_at_world_point(cut_point)
			_click()
			await create_timer(0.72).timeout
			if tree.state == PhysicalTimber.State.LOG_READY:
				break
			for frame in range(100):
				if tree.state == PhysicalTimber.State.LOG_READY:
					break
				await physics_frame
			if tree.state == PhysicalTimber.State.LOG_READY:
				break
		if tree.state == PhysicalTimber.State.LOG_READY:
			break
	if tree.state != PhysicalTimber.State.LOG_READY:
		return false
	var log := tree.get_node_or_null("CutLog") as RigidBody3D
	if log == null:
		return false
	var log_flank := Vector3.UP.cross(log.global_basis.y).normalized()
	for side: float in [1.0, -1.0]:
		for distance: float in [1.3, 1.55, 1.85]:
			var stand := _ground_point_xz(log.global_position.x + log_flank.x * side * distance,
				log.global_position.z + log_flank.z * side * distance)
			await _walk_to(stand, 0.35, minf(_walk_timeout(stand), 420))
			await _aim_at_world_point(log.global_position)
			var hit := _world.tool_hit(2.5)
			if hit.get("collider") != log:
				continue
			var before := _count("lab_wood")
			await _key(KEY_E)
			await _settle_frames(2)
			if _count("lab_wood") > before:
				return true
	return false


func _fell_tree_on_foot(tree: PhysicalTimber) -> bool:
	var stand := _stand_point_around(tree.global_position, _player.global_position, 1.9)
	var walked := await _walk_to(stand, 0.45, _walk_timeout(tree.global_position) + 900)
	_harvested_trees[tree.get_instance_id()] = true
	if not walked and _player.global_position.distance_to(tree.global_position) > 2.6:
		return false
	return await _fell_cut_and_recover(tree)


# --- View toggle and merchant helpers -----------------------------------------

func _toggle_view() -> void:
	var code := KEY_F2
	for event: InputEvent in InputMap.action_get_events(&"toggle_character_view"):
		if event is InputEventKey:
			code = (event as InputEventKey).physical_keycode
			break
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)
		await process_frame
	await physics_frame
	await process_frame


func _ensure_view(third_person: bool) -> bool:
	var is_third := _presentation.get_camera_view() == FpsPresentation.CameraView.THIRD_PERSON
	if is_third != third_person:
		await _toggle_view()
	var camera := _player.active_aim_camera()
	return (camera != _player.first_person_camera) == third_person


func _walk_into_refuge_to_merchant() -> bool:
	var frame := _lab.get_node("ValleyRefuge") as Node3D
	var stops: Array[float] = [0.35, 0.3, 0.3, 0.4]
	var waypoints: Array[Vector3] = [
		_porch_point(frame, Vector3(0.0, 0.0, 7.6)),
		_porch_point(frame, Vector3(0.0, 0.0, 5.0)),
		frame.global_transform * Vector3(0.0, 0.05, 2.4),
		frame.global_transform * Vector3(2.3, 0.05, 0.3),
	]
	for index in range(waypoints.size()):
		var waypoint := waypoints[index]
		if not await _walk_to(waypoint, stops[index], _walk_timeout(waypoint) + 300):
			print("EXPEDITION waypoint failed label=refuge merchant stand index=", index)
			return false
	print("EXPEDITION reached refuge merchant stand pos=", _player.global_position)
	return true


func _porch_point(frame: Node3D, local: Vector3) -> Vector3:
	var flat := frame.global_transform * local
	return Vector3(flat.x, _terrain_height(flat.x, flat.z) + 0.08, flat.z)


func _walk_out_of_refuge() -> bool:
	var frame := _lab.get_node("ValleyRefuge") as Node3D
	var steps: Array[Dictionary] = [
		{"to": frame.global_transform * Vector3(0.0, 0.05, 2.4), "stop": 0.3},
		{"to": _porch_point(frame, Vector3(0.0, 0.0, 5.0)), "stop": 0.3},
		{"to": _porch_point(frame, Vector3(0.0, 0.0, 7.8)), "stop": 0.4},
		{"to": _ground_point_xz(-48.0, 294.0), "stop": 1.2},
		{"to": _ground_point_xz(-58.0, 288.0), "stop": 1.2},
	]
	for index in range(steps.size()):
		var waypoint: Vector3 = steps[index]["to"]
		if not await _walk_to(waypoint, float(steps[index]["stop"]), _walk_timeout(waypoint) + 300):
			print("EXPEDITION waypoint failed label=leave refuge index=", index)
			return false
	return true


func _walk_to_refuge_merchant_from_yard() -> bool:
	var frame := _lab.get_node("ValleyRefuge") as Node3D
	var yard: Array[Vector3] = [_ground_point_xz(-48.0, 294.0), _porch_point(frame, Vector3(0.0, 0.0, 7.6))]
	if not await _walk_waypoints(yard, "refuge porch", 0.6):
		return false
	return await _walk_into_refuge_to_merchant()


func _open_merchant() -> bool:
	var merchant_pos := _merchant.global_position
	await _aim_at_world_point(merchant_pos + Vector3.UP * 1.1)
	await _settle_frames(3)
	if not _merchant.can_interact():
		return false
	await _key(KEY_E)
	await _settle_frames(2)
	return _merchant.is_shop_open()


func _close_merchant() -> bool:
	await _key(KEY_ESCAPE)
	await _settle_frames(2)
	return not _merchant.is_shop_open() and _local.is_captured()


func _merchant_trade(buying: bool, item_id: String, quantity: int) -> bool:
	var panel := _lab.find_child("MerchantPanel", true, false)
	if panel == null:
		return false
	var buttons: Dictionary = panel.get("_stock_buttons") if buying else panel.get("_player_buttons")
	var entry := buttons.get(item_id) as Button
	if entry == null:
		return false
	entry.pressed.emit()
	await process_frame
	var plus := _find_button_in(panel.get("_quantity_row") as Node, "+")
	for step in range(quantity - 1):
		if plus == null:
			return false
		plus.pressed.emit()
		await process_frame
	var action := _find_button(panel, "ACHETER" if buying else "VENDRE")
	if action == null:
		return false
	action.pressed.emit()
	await process_frame
	await process_frame
	return true


func _find_button_in(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.strip_edges() == needle:
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button_in(child, needle)
		if found != null:
			return found
	return null


func _find_button(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.contains(needle):
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button(child, needle)
		if found != null:
			return found
	return null


# --- Targeted refusal pose helper (only for non-proof edge suites) ------------

func _pose_aim_camera(stand: Vector3, target: Vector3) -> void:
	_close_background_pause()
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, stand))
	for frame in range(4):
		await physics_frame
	await _aim_at_world_point(target)
	await create_timer(0.08).timeout
	await _settle_frames(3)


func _prompt_text() -> String:
	var prompt := _lab.get_node_or_null("Hud/DepositPrompt") as Label if _lab != null else null
	return prompt.text if prompt != null else ""


func _status_text() -> String:
	var status := _lab.get_node_or_null("Hud/Status") as Label if _lab != null else null
	return status.text if status != null else ""


func _vec3(raw: Variant) -> Vector3:
	if not raw is Array or (raw as Array).size() < 3:
		return Vector3.ZERO
	var values: Array = raw
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


# --- Reporting ----------------------------------------------------------------

func _mark(label: String) -> void:
	print("MARK ", label, " process_frames=", Engine.get_process_frames())


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		push_error("FAIL: " + message)


func _finish(suite_name: String) -> void:
	_release_move_keys()
	if current_scene != null:
		current_scene.free()
		await process_frame
	print("%s: %d passed, %d failed." % [suite_name, _checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
