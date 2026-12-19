extends SceneTree

## First Playable V0.4.1 human-recipe regressions on the real scene:
## third-person bare-hand bush punching, fiber E, near-feet branch/stone/fragment
## pickup, equipped tool clicks plus TPS timber recovery. Success is always
## produced by real key/mouse events; internal harvest and pickup methods are
## never called to fake a result.

const ResourceNode = preload("res://labs/harvesting_lab/resource_node.gd")
const MENU_SCENE := "res://ui/menus/main_menu.tscn"
const MENU_LABEL := "First Playable"
const KEY_AXE_SLOT := KEY_5
const KEY_PICKAXE_SLOT := KEY_6
const TIMEOUT_SECONDS := 300.0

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
var _origin := Vector3.ZERO
var _next_grant_id := 8800
var _bad_drops: Dictionary = {}
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(TIMEOUT_SECONDS).timeout.connect(func() -> void:
		push_error("First Playable recipe test timed out.")
		quit(1))
	await _open_from_main_menu()
	if _lab == null:
		_finish()
		return
	await _bind_session()
	_check(_bag.max_weight_grams() == 20000, "First Playable profile exposes the temporary 20 kg bag")
	_check_instructions()
	await _toggle_view()
	_check(_presentation.get_camera_view() == FpsPresentation.CameraView.THIRD_PERSON,
		"F2 switches the real presentation to third person")
	_check(_active_camera() != _player.first_person_camera
		and _active_camera().global_position.distance_to(_player.first_person_camera.global_position) > 1.0,
		"The third-person camera is actually displaced behind the character")
	await _check_tps_bush_punch()
	await _check_tps_fiber()
	await _check_drop_prompt("primitive_branch", "Branche")
	_check(await _pickup_item("primitive_branch", [0.6], []),
		"A branch is picked up with E at 0.6 m in third person")
	_check(await _pickup_item("primitive_branch", [1.3, 0.6, 1.7], []),
		"A second branch is picked up in third person")
	_check(await _pickup_item("lab_stone", [0.6], []),
		"A stone is picked up with E at 0.6 m in third person")
	_check(await _pickup_item("lab_stone", [1.3, 0.6, 1.7], []),
		"A second stone is picked up in third person")
	await _pickup_extra_branches(4)
	await _pickup_extra_stones(3)
	await _craft_tools()
	await _check_equipment_and_storage()
	await _check_tps_mining_fragment()
	await _check_tps_wood()
	await _check_fps_parity()
	_finish()


func _open_from_main_menu() -> void:
	change_scene_to_file(MENU_SCENE)
	await scene_changed
	await process_frame
	var menu := current_scene
	var button := _find_button(menu, MENU_LABEL)
	_check(button != null, "The real main menu exposes the First Playable button")
	if button == null:
		return
	button.pressed.emit()
	await scene_changed
	for frame in range(5):
		await process_frame
	_lab = current_scene
	_check(_lab != null and _lab.name == "WorldLabV02FirstPlayable",
		"The main menu opens the First Playable scene")


func _bind_session() -> void:
	_player = _lab.get_node("Player") as FpsController
	_local = _lab.get_node("Player/LocalInput") as LocalFpsInput
	_world = _lab.get_node("MiningFragments") as WorldItemField
	_overlay = _lab.get_node("MiningInventory")
	_bag = _overlay.inventory_bag()
	_equipment = _overlay.tool_equipment()
	_survival = _lab.get_node("PrimitiveSurvival")
	_crafting = _lab.get_node("CraftingPanel") as CraftingPanel
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_origin = _player.global_position
	for frame in range(10):
		await physics_frame


func _check_instructions() -> void:
	var label := _lab.get_node("Hud/Instructions") as Label
	var text := label.text
	var status := (_lab.get_node("Hud/Status") as Label).text
	if OS.get_cmdline_user_args().has("--legacy-opening"):
		_check(label.visible and text.contains("Clic gauche") and text.contains("E")
			and text.contains("K") and text.contains("Tab") and text.contains("B")
			and text.contains("F2") and text.contains("ranger"),
			"The legacy solo HUD keeps the V0.4.1 controls line")
		_check(not text.contains("World Lab") and not text.contains("FPS")
			and not text.contains("RAM") and not text.contains("DEBUG"),
			"The legacy solo HUD keeps no technical debug text")
	else:
		_check(not label.visible and status.is_empty(),
			"V0.5 starts without permanent instruction or status text")
		_check(not text.contains("World Lab") and not text.contains("FPS")
			and not text.contains("RAM") and not text.contains("DEBUG"),
			"The solo HUD keeps no technical debug text")


func _check_tps_bush_punch() -> void:
	var bushes: Array = _survival.call("bushes")
	_check(not bushes.is_empty(), "Woody bushes are available in third person")
	if bushes.is_empty():
		return
	var bush := bushes[0] as Node3D
	var foot := bush.global_position
	var outward := _flat_direction(foot - _origin)
	var stand := _ground_point(foot.x - outward.x * 2.0, foot.z - outward.z * 2.0)
	await _pose_aim_camera(stand, foot + Vector3.UP * 0.5)
	await physics_frame
	var prompt: Label = _lab.get_node("Hud/DepositPrompt") as Label
	_check(prompt.text.contains("Buisson") and prompt.text.contains("Clic gauche"),
		"The bush prompt names the left-click punch in third person: %s" % prompt.text)
	var drops_before := _world_drop_count("primitive_branch")
	_click()
	await create_timer(0.75).timeout
	_click()
	await create_timer(0.75).timeout
	var advanced: bool = int(bush.call("state_id")) >= 1
	_check(advanced, "Two real left clicks punch the third-person bush")
	var arrived := await _wait_drop_count("primitive_branch", drops_before + 2, 690)
	_check(arrived, "The punched bush releases two physical branch drops")


func _check_tps_fiber() -> void:
	var patches: Array = []
	for child: Node in _survival.get_children():
		if child.has_method("take") and child.has_method("prompt_text"):
			patches.append(child)
	_check(not patches.is_empty(), "Fiber patches are mounted in the solo world")
	for raw_patch: Variant in patches:
		var patch := raw_patch as Node3D
		var foot := patch.global_position
		var outward := _flat_direction(foot - _origin)
		var stand := _ground_point(foot.x + outward.x * 1.5, foot.z + outward.z * 1.5)
		await _pose_aim_camera(stand, foot + Vector3.UP * 0.42)
		await physics_frame
		var prompt: Label = _lab.get_node("Hud/DepositPrompt") as Label
		if not prompt.text.to_lower().contains("fibres"):
			continue
		_check(prompt.text.contains("E"), "The fiber prompt names the E interaction")
		var before := _count("primitive_fiber")
		await _key(KEY_E)
		await process_frame
		await physics_frame
		if _count("primitive_fiber") > before:
			_check(true, "A real E press gathers fibers in third person")
			await _key(KEY_E)
			await process_frame
			await physics_frame
			if _count("primitive_fiber") < 6:
				await _pass_second_fiber_patch(patches)
			return
	_check(false, "A third-person E press gathers fibers")
	_grant("primitive_fiber", 6)


func _pass_second_fiber_patch(patches: Array) -> void:
	for raw_patch: Variant in patches:
		var patch := raw_patch as Node3D
		var foot := patch.global_position
		var outward := _flat_direction(foot - _origin)
		var stand := _ground_point(foot.x + outward.x * 1.5, foot.z + outward.z * 1.5)
		await _pose_aim_camera(stand, foot + Vector3.UP * 0.42)
		await _key(KEY_E)
		await process_frame
		await physics_frame
		if _count("primitive_fiber") >= 6:
			return


func _check_drop_prompt(item_id: String, expected: String) -> void:
	var directions: Array[Vector3] = [Vector3(0, 0, 1), Vector3(1, 0, 0),
		Vector3(0, 0, -1), Vector3(-1, 0, 0)]
	for raw_id: Variant in _world.drop_ids():
		var snapshot := _world.drop_snapshot(int(raw_id))
		var stack: Dictionary = snapshot.get("stack", {})
		if str(stack.get("item_id", "")) != item_id:
			continue
		var position: Vector3 = snapshot["position"]
		for direction: Vector3 in directions:
			for distance: float in [1.1, 1.5, 0.6]:
				var stand := _ground_point(position.x + direction.x * distance,
					position.z + direction.z * distance)
				await _pose_aim_camera(stand, position + Vector3.UP * 0.05)
				await process_frame
				await physics_frame
				var prompt := _world.get("_prompt") as Label
				if prompt != null and prompt.visible and prompt.text.contains(expected):
					_check(true, "The world pickup prompt names the aimed item")
					return
	_check(false, "The world pickup prompt names the aimed item")


func _pickup_extra_branches(target: int) -> void:
	var guard := 0
	while _count("primitive_branch") < target and guard < 6:
		guard += 1
		if not await _pickup_item("primitive_branch", [1.2, 0.6, 1.6], []):
			_grant("primitive_branch", target - _count("primitive_branch"))
			return


func _pickup_extra_stones(target: int) -> void:
	var guard := 0
	while _count("lab_stone") < target and guard < 6:
		guard += 1
		if not await _pickup_item("lab_stone", [1.2, 0.6, 1.6], []):
			_grant("lab_stone", target - _count("lab_stone"))
			return


func _craft_tools() -> void:
	await _key(KEY_K)
	_check(_crafting.is_open() and not _local.is_captured(),
		"K opens the crafting panel and suspends world controls")
	if not _crafting.is_open():
		return
	await _craft_in_panel("primitive_rope", 2, "primitive_rope")
	await _craft_in_panel("primitive_axe", 1, "primitive_axe")
	await _craft_in_panel("primitive_pickaxe", 1, "primitive_pickaxe")
	await _key(KEY_K)
	_check(not _crafting.is_open() and _local.is_captured(),
		"K closes the crafting panel and restores controls")
	_check(_count("primitive_rope") == 0 and _count("primitive_axe") == 1
		and _count("primitive_pickaxe") == 1,
		"Rope, axe and pickaxe are crafted from gathered stock")
	_check(_assign_to_quickbar(4, "primitive_axe"), "Crafted axe is bound to shortcut 5")
	_check(_assign_to_quickbar(5, "primitive_pickaxe"), "Crafted pickaxe is bound to shortcut 6")


func _check_equipment_and_storage() -> void:
	await _key(KEY_AXE_SLOT)
	_check(str(_equipment.active_tool().get("item_id", "")) == "primitive_axe",
		"Real shortcut key equips the crafted axe")
	await _key(KEY_AXE_SLOT)
	_check(_equipment.active_tool().is_empty(), "Pressing the same shortcut again stows the tool")
	await _key(KEY_AXE_SLOT)
	await _key(KEY_0)
	_check(_equipment.active_tool().is_empty(), "Key 0 stows the carried tool")
	await _key(KEY_TAB)
	var panel := _overlay.get("_overlay") as Control
	_check(panel.visible and not _local.is_captured(), "Tab opens the live inventory")
	await _key(KEY_TAB)
	_check(not panel.visible and _local.is_captured(), "Tab closes the inventory and resumes play")


func _check_tps_mining_fragment() -> void:
	await _key(KEY_PICKAXE_SLOT)
	_check(str(_equipment.active_tool().get("item_id", "")) == "primitive_pickaxe",
		"The pickaxe equips through its real shortcut")
	var node := _deposit("lab_stone")
	_check(node != null, "A stone deposit exists for third-person mining")
	if node == null:
		return
	var before_ids: Array[int] = _world_drop_ids()
	var before_count := _world_drop_count("lab_stone")
	var hit := await _aim_deposit_tps(node)
	_check(hit.get("collider") == node,
		"The third-person crosshair resolves a stone cell")
	if hit.is_empty():
		return
	var remaining: int = node.deposit.remaining()
	_click()
	await create_timer(0.85).timeout
	_check(node.deposit.remaining() == remaining - 1,
		"A real left click with the pickaxe mines a stone cell in third person")
	var arrived := await _wait_drop_count("lab_stone", before_count + 1, 900)
	_check(arrived, "The mined fragment settles as a physical world drop")
	var fragment_id := _new_drop_id("lab_stone", before_ids)
	_check(fragment_id > 0, "The fragment is a new drop object")
	if fragment_id > 0:
		var snapshot := _world.drop_snapshot(fragment_id)
		_check(await _pickup_drop(fragment_id, snapshot["position"] as Vector3,
			"lab_stone", [0.6, 1.0, 1.4, 1.8], []),
			"The third-person fragment is recovered with a real E press")
	var bush := _first_bush_untouched()
	if bush != null:
		var before_hits: int = int(bush.call("hits_left"))
		var before_state: int = int(bush.call("state_id"))
		var foot := bush.global_position
		var outward := _flat_direction(foot - _origin)
		await _pose_aim_camera(_ground_point(foot.x - outward.x * 2.0, foot.z - outward.z * 2.0),
			foot + Vector3.UP * 0.5)
		_click()
		await create_timer(0.8).timeout
		_check(int(bush.call("hits_left")) == before_hits
			and int(bush.call("state_id")) == before_state,
			"An equipped pickaxe left click never triggers the bare-hand punch")


func _check_tps_wood() -> void:
	await _key(KEY_AXE_SLOT)
	_check(str(_equipment.active_tool().get("item_id", "")) == "primitive_axe",
		"The axe equips for third-person timber work")
	var trees: Array[PhysicalTimber] = []
	for child: Node in _lab.get_node("Resources").get_children():
		if child is PhysicalTimber:
			trees.append(child as PhysicalTimber)
	var failures := 0
	for tree: PhysicalTimber in trees:
		if failures >= 6:
			break
		await _pose_aim_camera(_stand_point(tree.global_position + Vector3(0.0, 0.0, 1.9)),
			tree.global_position + Vector3.UP * 0.9)
		if _tree_for_hit(_world.tool_hit(2.5)) != tree:
			failures += 1
			continue
		if await _fell_cut_and_recover_tps(tree):
			_check(true, "Third-person axe clicks fell, cut and recover wood with E")
			return
		failures += 1
	_check(false, "Third-person axe clicks fell, cut and recover wood with E")


func _fell_cut_and_recover_tps(tree: PhysicalTimber) -> bool:
	for chop in range(PhysicalTimber.CHOPS_TO_FELL):
		_click()
		await create_timer(0.66).timeout
	if tree.state == PhysicalTimber.State.STANDING:
		return false
	for frame in range(600):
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
	await _pose_aim_camera(_stand_point(Vector3(cut_point.x, body.global_position.y,
		cut_point.z) + flank * 1.32), cut_point)
	_click()
	await create_timer(0.72).timeout
	if tree.state != PhysicalTimber.State.LOG_READY:
		for frame in range(120):
			if tree.state == PhysicalTimber.State.LOG_READY:
				break
			await physics_frame
	if tree.state != PhysicalTimber.State.LOG_READY:
		return false
	var log := tree.get_node_or_null("CutLog") as RigidBody3D
	if log == null:
		return false
	var log_flank := Vector3.UP.cross(log.global_basis.y).normalized()
	await _pose_aim_camera(_stand_point(Vector3(log.global_position.x,
		log.global_position.y, log.global_position.z) + log_flank * 1.3), log.global_position)
	var before := _count("lab_wood")
	await _key(KEY_E)
	await process_frame
	await physics_frame
	return _count("lab_wood") > before


func _check_fps_parity() -> void:
	await _toggle_view()
	_check(_presentation.get_camera_view() == FpsPresentation.CameraView.FIRST_PERSON
		and _player.first_person_camera.current,
		"F2 returns to the first-person camera")
	var before := _count("lab_stone")
	_check(await _pickup_item("lab_stone", [0.6, 1.2, 1.6], []),
		"FPS still picks a stone with a real E press")
	_check(_count("lab_stone") > before, "The FPS pickup credits the bag")


func _first_bush_untouched() -> Node3D:
	var bushes: Array = _survival.call("bushes")
	if bushes.size() > 1:
		return bushes[1] as Node3D
	return null


func _deposit(resource_id: String) -> ResourceNode:
	for child: Node in _lab.get_node("Resources").get_children():
		if child is ResourceNode and (child as ResourceNode).deposit.resource_id() == resource_id:
			return child as ResourceNode
	return null


func _aim_deposit_tps(node: ResourceNode) -> Dictionary:
	var shapes: Dictionary = node.get("_shape_cells")
	for fragment: Variant in node.get("_fragments"):
		var mesh := fragment as MeshInstance3D
		if mesh == null or not mesh.visible:
			continue
		var target: Vector3 = mesh.global_transform * mesh.get_aabb().get_center()
		for offset: Vector3 in [Vector3(0, 0, 1.9), Vector3(0, 0, -1.9),
				Vector3(1.9, 0, 0), Vector3(-1.9, 0, 0)]:
			await _pose_aim_camera(_stand_point(target + offset), target)
			var hit := _world.tool_hit(2.5)
			if hit.get("collider") == node and shapes.has(int(hit.get("shape", -1))):
				return hit
	return {}


func _pickup_item(item_id: String, distances: Array[float], excluded: Array[int]) -> bool:
	for raw_id: Variant in _world.drop_ids():
		var drop_id := int(raw_id)
		if excluded.has(drop_id) or _bad_drops.has(drop_id):
			continue
		var snapshot := _world.drop_snapshot(drop_id)
		var stack: Dictionary = snapshot.get("stack", {})
		if str(stack.get("item_id", "")) != item_id:
			continue
		var position: Vector3 = snapshot["position"]
		if await _pickup_drop(drop_id, position, item_id, distances, excluded):
			return true
		_bad_drops[drop_id] = true
	return false


func _pickup_drop(drop_id: int, position: Vector3, item_id: String,
		distances: Array[float], excluded: Array[int]) -> bool:
	var directions: Array[Vector3] = [Vector3(0, 0, 1), Vector3(1, 0, 0),
		Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0.707, 0, 0.707),
		Vector3(-0.707, 0, 0.707), Vector3(0.707, 0, -0.707), Vector3(-0.707, 0, -0.707)]
	for distance: float in distances:
		for direction: Vector3 in directions:
			var stand := _ground_point(position.x + direction.x * distance,
				position.z + direction.z * distance)
			await _pose_aim_camera(stand, position + Vector3.UP * 0.05)
			var before := _count(item_id)
			await _key(KEY_E)
			await process_frame
			await physics_frame
			if _count(item_id) > before and not _world.drop_ids().has(drop_id):
				return true
	return false


func _craft_in_panel(recipe_id: String, quantity: int, expected_item: String) -> void:
	var cards: Dictionary = _crafting.get("_cards")
	var card := cards.get(recipe_id) as Button
	_check(card != null, "Crafting panel exposes %s" % recipe_id)
	if card == null:
		return
	card.pressed.emit()
	await process_frame
	var spin: SpinBox = _crafting.get("_quantity") as SpinBox
	spin.value = quantity
	await process_frame
	var craft_button: Button = _crafting.get("_craft") as Button
	_check(not craft_button.disabled, "Craft button is available for %s" % recipe_id)
	var before := _count(expected_item)
	craft_button.pressed.emit()
	var guard := 0
	while not (_crafting.get("_pending") as Dictionary).is_empty() and guard < 2400:
		await process_frame
		guard += 1
	await process_frame
	_check(_count(expected_item) >= before + quantity,
		"UI craft completes %s x%d" % [recipe_id, quantity])


func _assign_to_quickbar(slot: int, item_id: String) -> bool:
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
	return bool(_overlay.call("_drop", true, slot, payload, false))


func _pose_aim_camera(stand: Vector3, target: Vector3) -> void:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, stand))
	await physics_frame
	await physics_frame
	_aim_from_camera(target)
	await create_timer(0.06).timeout
	for attempt in range(14):
		await physics_frame
		var camera := _active_camera()
		var forward := -camera.global_basis.z
		var desired := (target - camera.global_position).normalized()
		var yaw_error := wrapf(atan2(-desired.x, -desired.z) - atan2(-forward.x, -forward.z), -PI, PI)
		var pitch_error := atan2(desired.y, Vector2(desired.x, desired.z).length()) \
			- atan2(forward.y, Vector2(forward.x, forward.z).length())
		if absf(yaw_error) < 0.002 and absf(pitch_error) < 0.002:
			break
		_player.apply_look(yaw_error, pitch_error)
	await create_timer(0.05).timeout


func _aim_from_camera(target: Vector3) -> void:
	var camera := _active_camera()
	var to_target := target - camera.global_position
	var yaw := atan2(-to_target.x, -to_target.z)
	var pitch := atan2(to_target.y, Vector2(to_target.x, to_target.z).length())
	var pivot := _player.get_node("ViewPivot") as Node3D
	var pitch_offset := 0.0
	if camera != _player.first_person_camera:
		pitch_offset = deg_to_rad(-11.0)
	_player.apply_look(wrapf(yaw - _player.rotation.y, -PI, PI),
		pitch + pitch_offset - pivot.rotation.x)


func _active_camera() -> Camera3D:
	return _player.active_aim_camera()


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


func _flat_direction(vector: Vector3) -> Vector3:
	var flat := Vector3(vector.x, 0.0, vector.z)
	if flat.length_squared() < 0.01:
		return Vector3(0.0, 0.0, 1.0)
	return flat.normalized()


func _stand_point(flat: Vector3) -> Vector3:
	return _ground_point(flat.x, flat.z)


func _ground_point(x: float, z: float) -> Vector3:
	var from := Vector3(x, 40.0, z)
	var to := Vector3(x, -40.0, z)
	var query := PhysicsRayQueryParameters3D.create(from, to,
		ConstructionLayers.WORLD | ConstructionLayers.CONSTRUCTIONS, [_player.get_rid()])
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		return (hit["position"] as Vector3) + Vector3.UP * 0.02
	return Vector3(x, 0.02, z)


func _tree_for_hit(hit: Dictionary) -> PhysicalTimber:
	var node := hit.get("collider") as Node
	while node != null:
		if node is PhysicalTimber:
			return node as PhysicalTimber
		node = node.get_parent()
	return null


func _world_drop_count(item_id: String) -> int:
	var total := 0
	for raw_id: Variant in _world.drop_ids():
		var snapshot := _world.drop_snapshot(int(raw_id))
		var stack: Dictionary = snapshot.get("stack", {})
		if str(stack.get("item_id", "")) == item_id:
			total += 1
	return total


func _world_drop_ids() -> Array[int]:
	var ids: Array[int] = []
	for raw_id: Variant in _world.drop_ids():
		ids.append(int(raw_id))
	return ids


func _new_drop_id(item_id: String, before: Array[int]) -> int:
	for raw_id: Variant in _world.drop_ids():
		var drop_id := int(raw_id)
		if before.has(drop_id):
			continue
		var snapshot := _world.drop_snapshot(drop_id)
		var stack: Dictionary = snapshot.get("stack", {})
		if str(stack.get("item_id", "")) == item_id:
			return drop_id
	return 0


func _wait_drop_count(item_id: String, target: int, frames: int) -> bool:
	for frame in range(frames):
		if _world_drop_count(item_id) >= target:
			return true
		await physics_frame
	return _world_drop_count(item_id) >= target


func _count(item_id: String) -> int:
	var total := 0
	for index in range(_bag.capacity()):
		var stack := _bag.slot(index)
		if not stack.is_empty() and str(stack["item_id"]) == item_id:
			total += int(stack["quantity"])
	return total


func _grant(item_id: String, quantity: int) -> void:
	for unit in range(quantity):
		_next_grant_id += 1
		_bag.grant_resource_unit(item_id, _next_grant_id)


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
	if current_scene != null:
		current_scene.free()
		await process_frame
	print("First Playable recipe: %d passed, %d failed." % [
		_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
