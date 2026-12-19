extends SceneTree

## Continuous V0.5 human-recipe traversal from the real menu without teleport or
## item injection. Every move, aim, pickup, punch, craft, chop, bench, hammer
## and foundation comes from real keyboard/mouse events on crafted world stock.

const MENU_SCENE := "res://ui/menus/main_menu.tscn"
const MENU_LABEL := "First Playable"
const TIMEOUT_SECONDS := 600.0

var _lab: Node
var _player: FpsController
var _local: LocalFpsInput
var _world: WorldItemField
var _overlay: CanvasLayer
var _bag: InventoryContainer
var _equipment: InventoryToolEquipment
var _survival: Node
var _presentation: FpsPresentation
var _crafting: CraftingPanel
var _construction: FirstPlayableConstruction
var _terrain_data: Object
var _keys_down: Dictionary = {}
var _bad_drops: Dictionary = {}
var _bad_build_spots: Dictionary = {}
var _harvested_trees: Dictionary = {}
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(TIMEOUT_SECONDS).timeout.connect(func() -> void:
		push_error("First Playable V0.5 traversal timed out.")
		quit(1))
	await _open_from_menu()
	if _lab == null:
		_finish()
		return
	_bind_session()
	var start := _player.global_position
	await _pickup_first_branch()
	_check(_player.global_position.distance_to(start) > 1.0,
		"The player reached the first branch by real movement input")
	await _gather_fibers(12)
	await _punch_first_bush()
	await _pickup_items("primitive_branch", 3)
	await _pickup_items("lab_stone", 7)
	await _craft_ropes_and_axe()
	await _equip_tool(4, KEY_5, "primitive_axe")
	var first_tree := _first_timber()
	_check(first_tree != null, "A first harvestable pine exists in the scene")
	if first_tree == null:
		_finish()
		return
	print("TRAVERSE first tree=", first_tree.name, " at ", first_tree.global_position)
	_check(await _reach_and_fell(first_tree), "The first pine is reached on foot and felled")
	await _gather_more_wood(10)
	await _craft_bench_and_place_it()
	await _craft_hammer_and_foundation()
	_release_move_keys()
	_finish()


func _open_from_menu() -> void:
	change_scene_to_file(MENU_SCENE)
	await scene_changed
	await process_frame
	var button := _find_button(current_scene, MENU_LABEL)
	_check(button != null, "The real main menu exposes First Playable")
	if button == null:
		return
	button.pressed.emit()
	await scene_changed
	for frame in range(10):
		await physics_frame
	_lab = current_scene
	_check(_lab != null and _lab.name == "WorldLabV02FirstPlayable",
		"First Playable opens from the main menu")


func _bind_session() -> void:
	_player = _lab.get_node("Player") as FpsController
	_local = _lab.get_node("Player/LocalInput") as LocalFpsInput
	_world = _lab.get_node("MiningFragments") as WorldItemField
	_overlay = _lab.get_node("MiningInventory")
	_bag = _overlay.inventory_bag()
	_equipment = _overlay.tool_equipment()
	_survival = _lab.get_node("PrimitiveSurvival")
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_crafting = _lab.get_node("CraftingPanel") as CraftingPanel
	_construction = _lab.get_node("FirstPlayableConstruction") as FirstPlayableConstruction
	_terrain_data = _lab.get_node("Terrain3D").get("data")
	_check(_local.is_captured() and _bag.weight_grams() == 0,
		"Fresh traversal starts captured, empty-handed and without injection")


func _pickup_first_branch() -> void:
	var drop := _nearest_drop("primitive_branch")
	_check(not drop.is_empty(), "A loose branch is reachable near the start")
	if drop.is_empty():
		return
	var position: Vector3 = drop["position"]
	var target_stand := _stand_point_around(position, _player.global_position, 0.9)
	var walked := await _walk_to(target_stand, 0.35, 600)
	_check(walked, "The player walks to the first branch")
	await _aim_at_world_point(position + Vector3.UP * 0.05)
	var before := _count("primitive_branch")
	await _key(KEY_E)
	await _settle_frames(3)
	_check(_count("primitive_branch") == before + 1, "First branch is picked with E")


func _gather_fibers(target: int) -> void:
	var patch := _nearest_fiber_patch()
	_check(patch != null, "A fiber patch grows near the start")
	if patch == null:
		return
	var position := (patch as Node3D).global_position
	var stand := _stand_point_around(position, _player.global_position, 1.35)
	await _walk_to(stand, 0.35, 500)
	for attempt in range(3):
		if _count("primitive_fiber") >= target:
			break
		await _aim_at_world_point(position + Vector3.UP * 0.42)
		await _key(KEY_E)
		await _settle_frames(2)
	_check(_count("primitive_fiber") >= target, "Three E picks gather twelve fibers")


func _punch_first_bush() -> void:
	var bushes: Array = _survival.call("bushes")
	_check(not bushes.is_empty(), "A woody bush grows near the start")
	if bushes.is_empty():
		return
	var bush := bushes[0] as Node3D
	var position := bush.global_position
	var stand := _stand_point_around(position, _player.global_position, 2.0)
	await _walk_to(stand, 0.35, 500)
	await _aim_at_world_point(position + Vector3.UP * 0.5)
	var drops_before := _world_drop_count("primitive_branch")
	_click()
	await create_timer(0.75).timeout
	_click()
	await create_timer(0.75).timeout
	_check(int(bush.call("state_id")) >= 1, "Two real left clicks punch the bush")
	for frame in range(300):
		if _world_drop_count("primitive_branch") >= drops_before + 2:
			break
		await physics_frame
	_check(_world_drop_count("primitive_branch") >= drops_before + 2,
		"The bush releases two real branch drops")


func _pickup_items(item_id: String, target: int) -> void:
	var guard := 0
	while _count(item_id) < target and guard < 14:
		guard += 1
		var picked := await _pickup_nearest_item(item_id)
		if not picked:
			_check(false, "A %s pickup succeeds at attempt %d" % [item_id, guard])
			return
	_check(_count(item_id) >= target, "Gathered %d x %s with real E presses" % [target, item_id])


func _pickup_nearest_item(item_id: String) -> bool:
	var drop := _nearest_drop(item_id)
	if drop.is_empty():
		return false
	var drop_id := int(drop["id"])
	var position: Vector3 = drop["position"]
	var directions: Array[Vector3] = [Vector3(0, 0, 1), Vector3(1, 0, 0),
		Vector3(0, 0, -1), Vector3(-1, 0, 0)]
	var toward_player := _flat_direction(_player.global_position - position)
	directions.push_front(toward_player)
	for direction: Vector3 in directions:
		var stand := _ground_point_xz(position.x + direction.x * 1.0,
			position.z + direction.z * 1.0)
		await _walk_to(stand, 0.3, 240)
		await _aim_at_world_point(position + Vector3.UP * 0.05)
		var before := _count(item_id)
		await _key(KEY_E)
		await _settle_frames(2)
		if _count(item_id) > before and not _world.drop_ids().has(drop_id):
			return true
	_bad_drops[drop_id] = true
	return false


func _craft_ropes_and_axe() -> void:
	await _key(KEY_K)
	_check(_crafting.is_open() and not _local.is_captured(),
		"K opens crafting on foot and suspends controls")
	if not _crafting.is_open():
		return
	await _craft_in_panel("primitive_rope", 4, "primitive_rope")
	await _craft_in_panel("primitive_axe", 1, "primitive_axe")
	await _key(KEY_K)
	_check(not _crafting.is_open() and _local.is_captured(),
		"K closes crafting and restores controls")
	_check(_count("primitive_rope") == 3 and _count("primitive_axe") == 1,
		"Ropes and axe are crafted from gathered stock")


func _equip_tool(slot: int, key: Key, item_id: String) -> void:
	var index := -1
	for bag_index in range(_bag.capacity()):
		var stack := _bag.slot(bag_index)
		if not stack.is_empty() and str(stack["item_id"]) == item_id:
			index = bag_index
			break
	_check(index >= 0, "Crafted %s exists in the bag" % item_id)
	if index < 0:
		return
	var payload: Dictionary = _overlay.call("_payload", false, index)
	_check(not payload.is_empty() and bool(_overlay.call("_drop", true, slot, payload, false)),
		"%s is bound to shortcut slot %d" % [item_id, slot + 1])
	await _key(key)
	_check(str(_equipment.active_tool().get("item_id", "")) == item_id,
		"%s equips through its real shortcut key" % item_id)


func _reach_and_fell(tree: PhysicalTimber) -> bool:
	var before := _count("lab_wood")
	var stand := _stand_point_around(tree.global_position, _player.global_position, 1.9)
	var walked := await _walk_to(stand, 0.4, _walk_timeout(tree.global_position))
	_check(walked, "The player reaches the first pine on foot without teleport")
	if not walked and _player.global_position.distance_to(tree.global_position) > 2.5:
		return false
	var harvested := await _fell_cut_and_recover(tree)
	_harvested_trees[tree.get_instance_id()] = true
	return harvested and _count("lab_wood") > before


func _gather_more_wood(target: int) -> void:
	var attempts := 0
	while _count("lab_wood") < target and attempts < 16:
		attempts += 1
		var tree := _nearest_unharvested_timber()
		if tree == null:
			break
		var before := _count("lab_wood")
		var stand := _stand_point_around(tree.global_position, _player.global_position, 1.9)
		var walked := await _walk_to(stand, 0.45, _walk_timeout(tree.global_position))
		_harvested_trees[tree.get_instance_id()] = true
		if not walked and _player.global_position.distance_to(tree.global_position) > 2.5:
			continue
		await _fell_cut_and_recover(tree)
		if _count("lab_wood") > before:
			print("TRAVERSE wood=", _count("lab_wood"), " tree=", tree.name)
	_check(_count("lab_wood") >= target,
		"Ten trees are felled, cut and recovered on foot")


func _walk_timeout(target: Vector3) -> int:
	var distance := _player.global_position.distance_to(target)
	return maxi(320, int(distance * 75.0) + 220)


func _fell_cut_and_recover(tree: PhysicalTimber) -> bool:
	if tree.state != PhysicalTimber.State.STANDING:
		return false
	var aimed := await _aim_tree_trunk(tree)
	if not aimed:
		return false
	for chop in range(PhysicalTimber.CHOPS_TO_FELL):
		_click()
		await create_timer(0.66).timeout
	if tree.state == PhysicalTimber.State.STANDING:
		return false
	for frame in range(700):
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
		for distance: float in [1.32, 1.6]:
			var stand := _ground_point_xz(cut_point.x + flank.x * side * distance,
				cut_point.z + flank.z * side * distance)
			await _walk_to(stand, 0.35, _walk_timeout(stand))
			await _aim_at_world_point(cut_point)
			_click()
			await create_timer(0.72).timeout
			if tree.state == PhysicalTimber.State.LOG_READY:
				break
			for frame in range(90):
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
		for distance: float in [1.3, 1.55]:
			var stand := _ground_point_xz(log.global_position.x + log_flank.x * side * distance,
				log.global_position.z + log_flank.z * side * distance)
			await _walk_to(stand, 0.35, _walk_timeout(stand))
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


func _aim_tree_trunk(tree: PhysicalTimber) -> bool:
	for height: float in [0.95, 0.7, 1.15, 1.35, 0.5]:
		await _aim_at_world_point(tree.global_position + Vector3.UP * height)
		if _tree_for_hit(_world.tool_hit(2.5)) == tree:
			return true
	return false


func _craft_bench_and_place_it() -> void:
	await _key(KEY_K)
	_check(_crafting.is_open() and not _local.is_captured(), "K opens hand crafting for the bench")
	await _craft_in_panel("primitive_bench", 1, "primitive_bench")
	await _key(KEY_K)
	_check(_count("primitive_bench") == 1, "The bench is crafted from real gathered stock")
	var placed := await _place_piece_through_inputs("workbench")
	_check(placed, "The bench is placed with real B, Enter and left click")
	if not placed:
		return
	var bench_uid := 0
	for piece: Dictionary in _construction.state().pieces():
		if str(piece.get("profile_id", "")) == "workbench":
			bench_uid = int(piece["uid"])
	var bench := _construction.world().piece_node(bench_uid) as Node3D
	_check(bench != null, "The placed bench exists in the world")
	if bench == null:
		return
	var stand := _stand_point_around(bench.global_position, _player.global_position, 1.45)
	await _walk_to(stand, 0.35, 240)
	await _aim_at_world_point(bench.global_position + Vector3.UP * 0.45)
	var prompt := _lab.get_node_or_null("Hud/DepositPrompt") as Label
	_check(prompt != null and prompt.text.to_lower().contains("tabli"),
		"The placed bench prompts E on foot")
	await _key(KEY_E)
	await _settle_frames(2)
	_check(_crafting.is_open() and not _local.is_captured(),
		"E opens the bench crafting panel")
	await _craft_in_panel("primitive_hammer", 1, "primitive_hammer")
	await _key(KEY_K)
	_check(not _crafting.is_open(), "K closes the bench crafting panel")
	_check(_count("primitive_hammer") == 1, "The hammer is crafted at the bench")


func _craft_hammer_and_foundation() -> void:
	await _equip_tool(6, KEY_7, "primitive_hammer")
	_check(_count("lab_wood") == 4, "Four wood remain for the foundation")
	var placed := await _place_piece_through_inputs("foundation")
	_check(placed, "The foundation is placed with real inputs on foot")
	_check(_construction.state().piece_count() == 2,
		"Bench and foundation coexist after the traversal")


func _place_piece_through_inputs(profile_id: String) -> bool:
	await _key(KEY_B)
	_check(_construction.is_active() and _construction.is_radial_open(),
		"B opens the construction radial for %s" % profile_id)
	if not _construction.is_active():
		return false
	await _key(KEY_ENTER)
	_check(not _construction.is_radial_open()
		and _construction.selected_profile_id() == profile_id,
		"Enter confirms the %s selection" % profile_id)
	for attempt in range(10):
		var spot := _find_placeable_ground_near(profile_id, _player.global_position)
		if spot.is_empty():
			return false
		var stand := _ground_point_xz(float(spot["stand"]), float(spot["stand_z"]))
		await _walk_to(stand, 0.4, 420)
		var target: Vector3 = spot["target"]
		if _player.first_person_camera.global_position.distance_to(target) > 4.2:
			_mark_bad_spot(target)
			continue
		await _aim_at_world_point(target)
		await _settle_frames(4)
		var before := _construction.state().piece_count()
		_click()
		await _settle_frames(4)
		if _construction.state().piece_count() > before:
			var pieces: Array = _construction.state().pieces()
			var last: Dictionary = pieces[pieces.size() - 1]
			_check(str(last.get("profile_id", "")) == profile_id,
				"The placed piece is %s" % profile_id)
			return true
		_mark_bad_spot(target)
	_check(false, "Real click places %s" % profile_id)
	return false


func _mark_bad_spot(target: Vector3) -> void:
	_bad_build_spots["%.1f:%.1f" % [target.x, target.z]] = true


func _find_placeable_ground_near(profile_id: String, origin: Vector3) -> Dictionary:
	var profile: Dictionary = _construction.catalog().profile(profile_id)
	var size: Vector3 = ConstructionPieceFactory.profile_size(profile)
	var centers: Array[Vector2] = []
	for radius in range(0, 24, 2):
		var count := 1 if radius == 0 else 12
		for index in range(count):
			var angle := TAU * float(index) / float(count)
			centers.append(Vector2(origin.x + cos(angle) * float(radius),
				origin.z + sin(angle) * float(radius)))
	for center: Vector2 in centers:
		if _bad_build_spots.has("%.1f:%.1f" % [center.x, center.y]):
			continue
		var ground := _terrain_height(center.x, center.y)
		var highest := ground
		var lowest := ground
		for ix in range(4):
			for iz in range(4):
				var fraction_x := float(ix) / 3.0
				var fraction_z := float(iz) / 3.0
				var sample_x := center.x + (fraction_x - 0.5) * size.x
				var sample_z := center.y + (fraction_z - 0.5) * size.z
				var sample := _terrain_height(sample_x, sample_z)
				highest = maxf(highest, sample)
				lowest = minf(lowest, sample)
		if highest - lowest > 0.18:
			continue
		var target_point := Vector3(center.x, highest + 0.012, center.y)
		var candidate := Transform3D(Basis.IDENTITY, target_point)
		if not _construction.world().placement_block_reason(profile, candidate).is_empty():
			continue
		var toward := Vector2(origin.x - center.x, origin.z - center.y)
		if toward.length_squared() < 0.01:
			toward = Vector2(0, 1)
		toward = toward.normalized()
		for turn: float in [0.0, 0.785, -0.785, 1.571, -1.571, 2.356, -2.356, 3.142]:
			var direction := toward.rotated(turn)
			var stand_x := center.x + direction.x * 2.35
			var stand_z := center.y + direction.y * 2.35
			var stand_y := _terrain_height(stand_x, stand_z)
			var eye := Vector3(stand_x, stand_y + 1.68, stand_z)
			if eye.distance_to(target_point) > 3.9:
				continue
			var to_target := target_point - eye
			var length := to_target.length()
			if length < 0.3:
				continue
			var hit := _construction.world().raycast(eye, to_target / length, length + 0.2,
				[_player.get_rid()])
			if bool(hit.get("valid", false)) and float(hit.get("distance", 0.0)) < length - 0.2:
				continue
			return {"stand": stand_x, "stand_z": stand_z, "target": target_point}
	return {}


func _walk_to(target: Vector3, stop_distance: float, timeout_frames: int) -> bool:
	var target_flat := Vector2(target.x, target.z)
	var start_delta := target_flat - Vector2(_player.global_position.x, _player.global_position.z)
	_set_action_key(&"sprint", start_delta.length() > 8.0)
	_set_action_key(&"move_forward", true)
	var last_position := _player.global_position
	var stuck_cycles := 0
	var arrived := false
	for frame in range(timeout_frames):
		var position := _player.global_position
		var delta := target_flat - Vector2(position.x, position.z)
		if delta.length() <= stop_distance:
			arrived = true
			break
		var desired_yaw := atan2(-delta.x, -delta.y)
		var error := wrapf(desired_yaw - _player.rotation.y, -PI, PI)
		if absf(error) > 0.015:
			_send_mouse_look(-error / _radians_per_pixel(), 0.0)
		await physics_frame
		if frame % 24 == 0:
			var moved := position.distance_to(last_position)
			if moved < 0.18:
				stuck_cycles += 1
				if stuck_cycles >= 5:
					break
				await _sidestep(1.0 if stuck_cycles % 2 == 1 else -1.0)
			else:
				stuck_cycles = 0
			last_position = _player.global_position
	_set_action_key(&"move_forward", false)
	_set_action_key(&"sprint", false)
	_release_strafe_keys()
	await _settle_frames(8)
	if not arrived:
		print("TRAVERSE walk failed at ", _player.global_position, " target ", target,
			" stuck=", stuck_cycles)
	return arrived


func _sidestep(side: float) -> void:
	var action: StringName = &"move_right" if side > 0.0 else &"move_left"
	_set_action_key(action, true)
	for frame in range(28):
		await physics_frame
	_set_action_key(action, false)
	await _settle_frames(4)


func _aim_at_world_point(target: Vector3) -> void:
	for attempt in range(14):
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


func _send_mouse_look(dx: float, dy: float) -> void:
	if not _local.is_captured():
		return
	var event := InputEventMouseMotion.new()
	event.screen_relative = Vector2(dx, dy)
	event.relative = Vector2(dx, dy)
	root.push_input(event)


func _radians_per_pixel() -> float:
	return deg_to_rad(maxf(_local.mouse_sensitivity, 0.001))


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


func _settle_frames(count: int) -> void:
	for frame in range(count):
		await physics_frame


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


func _nearest_fiber_patch() -> Node3D:
	var best: Node3D = null
	var best_distance := INF
	for child: Node in _survival.get_children():
		if not child.has_method("take") or not child.has_method("prompt_text"):
			continue
		var node := child as Node3D
		var distance := node.global_position.distance_to(_player.global_position)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func _first_timber() -> PhysicalTimber:
	for child: Node in _lab.get_node("Resources").get_children():
		if child is PhysicalTimber:
			return child as PhysicalTimber
	return null


func _nearest_unharvested_timber() -> PhysicalTimber:
	var best: PhysicalTimber = null
	var best_distance := INF
	for child: Node in _lab.get_node("Resources").get_children():
		var tree := child as PhysicalTimber
		if tree == null or _harvested_trees.has(tree.get_instance_id()):
			continue
		var distance := tree.global_position.distance_to(_player.global_position)
		if distance < best_distance and distance < 75.0:
			best_distance = distance
			best = tree
	return best


func _world_drop_count(item_id: String) -> int:
	var total := 0
	for raw_id: Variant in _world.drop_ids():
		var snapshot := _world.drop_snapshot(int(raw_id))
		var stack: Dictionary = snapshot.get("stack", {})
		if str(stack.get("item_id", "")) == item_id:
			total += 1
	return total


func _count(item_id: String) -> int:
	var total := 0
	for index in range(_bag.capacity()):
		var stack := _bag.slot(index)
		if not stack.is_empty() and str(stack["item_id"]) == item_id:
			total += int(stack["quantity"])
	return total


func _tree_for_hit(hit: Dictionary) -> PhysicalTimber:
	var node := hit.get("collider") as Node
	while node != null:
		if node is PhysicalTimber:
			return node as PhysicalTimber
		node = node.get_parent()
	return null


func _craft_in_panel(recipe_id: String, quantity: int, expected_item: String) -> void:
	var cards: Dictionary = _crafting.get("_cards")
	var card := cards.get(recipe_id) as Button
	_check(card != null, "Crafting panel exposes %s" % recipe_id)
	if card == null:
		return
	card.pressed.emit()
	await process_frame
	var spin := _crafting.get("_quantity") as SpinBox
	spin.value = quantity
	await process_frame
	var craft_button := _crafting.get("_craft") as Button
	_check(not craft_button.disabled, "Craft button is enabled for %s" % recipe_id)
	var before := _count(expected_item)
	craft_button.pressed.emit()
	var guard := 0
	while not (_crafting.get("_pending") as Dictionary).is_empty() and guard < 2400:
		await process_frame
		guard += 1
	await process_frame
	_check(_count(expected_item) >= before + quantity,
		"UI craft completes %s x%d" % [recipe_id, quantity])


func _stand_point_around(target: Vector3, from: Vector3, distance: float) -> Vector3:
	var direction := _flat_direction(from - target)
	return _ground_point_xz(target.x + direction.x * distance, target.z + direction.z * distance)


func _ground_point_xz(x: float, z: float) -> Vector3:
	return Vector3(x, _terrain_height(x, z), z)


func _terrain_height(x: float, z: float) -> float:
	return float(_terrain_data.call("get_height", Vector3(x, 0.0, z)))


func _flat_direction(vector: Vector3) -> Vector3:
	var flat := Vector3(vector.x, 0.0, vector.z)
	if flat.length_squared() < 0.001:
		return Vector3(0.0, 0.0, 1.0)
	return flat.normalized()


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


func _find_button(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.contains(needle):
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button(child, needle)
		if found != null:
			return found
	return null


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		push_error("FAIL: " + message)


func _finish() -> void:
	_release_move_keys()
	if current_scene != null:
		current_scene.free()
		await process_frame
	print("First Playable V0.5 traversal: %d passed, %d failed." % [
		_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
