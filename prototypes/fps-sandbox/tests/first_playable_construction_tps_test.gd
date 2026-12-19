extends SceneTree

## Third-person construction reachability from the real menu scene: K crafts the
## workbench from setup ingredients, B opens the radial, Enter confirms, a real
## left click places it and E on the placed workbench opens the crafting panel.
## Only setup grants feed the bag; no harvest or pickup call fakes a success.

const MENU_SCENE := "res://ui/menus/main_menu.tscn"
const MENU_LABEL := "First Playable"
const TIMEOUT_SECONDS := 180.0
# The bench takes 4 s of game time; wait on elapsed game time so the guard is
# independent of the --fixed-fps value declared in scenarios.txt.
const CRAFT_WAIT_SECONDS := 15.0

var _lab: Node
var _player: FpsController
var _local: LocalFpsInput
var _bag: InventoryContainer
var _overlay: CanvasLayer
var _construction: FirstPlayableConstruction
var _crafting: CraftingPanel
var _terrain_data: Object
var _presentation: FpsPresentation
var _next_grant_id := 9200
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(TIMEOUT_SECONDS).timeout.connect(func() -> void:
		push_error("First Playable TPS construction test timed out.")
		quit(1))
	change_scene_to_file(MENU_SCENE)
	await scene_changed
	await process_frame
	var button := _find_button(current_scene, MENU_LABEL)
	_check(button != null, "The main menu exposes the First Playable entry")
	if button == null:
		_finish()
		return
	button.pressed.emit()
	await scene_changed
	for frame in range(5):
		await process_frame
	_lab = current_scene
	_player = _lab.get_node("Player") as FpsController
	_local = _lab.get_node("Player/LocalInput") as LocalFpsInput
	_overlay = _lab.get_node("MiningInventory")
	_bag = _overlay.inventory_bag()
	_construction = _lab.get_node("FirstPlayableConstruction") as FirstPlayableConstruction
	_crafting = _lab.get_node("CraftingPanel") as CraftingPanel
	_terrain_data = _lab.get_node("Terrain3D").get("data")
	_presentation = _player.get_node("Presentation") as FpsPresentation
	for frame in range(8):
		await physics_frame
	await _toggle_view()
	_check(_presentation.get_camera_view() == FpsPresentation.CameraView.THIRD_PERSON
		and _active_camera() != _player.first_person_camera,
		"Construction is exercised through the displaced third-person camera")
	await _craft_bench_through_ui()
	if _count("primitive_bench") != 1:
		_finish()
		return
	await _place_bench_through_inputs()
	await _open_bench_with_e()
	_finish()


func _craft_bench_through_ui() -> void:
	_grant("lab_wood", 6)
	_grant("lab_stone", 4)
	_grant("primitive_rope", 2)
	_check(_bag.weight_grams() == 7300, "Bench ingredients weigh 7.3 kg in the 20 kg bag")
	await _key(KEY_K)
	_check(_crafting.is_open() and not _local.is_captured(),
		"K opens the crafting panel in third person")
	if not _crafting.is_open():
		return
	var cards: Dictionary = _crafting.get("_cards")
	var card := cards.get("primitive_bench") as Button
	_check(card != null, "The crafting panel exposes the bench card")
	if card == null:
		return
	card.pressed.emit()
	await process_frame
	var spin := _crafting.get("_quantity") as SpinBox
	spin.value = 1
	await process_frame
	var craft_button := _crafting.get("_craft") as Button
	_check(not craft_button.disabled, "The bench craft button is enabled")
	craft_button.pressed.emit()
	var waited := 0.0
	while not (_crafting.get("_pending") as Dictionary).is_empty() and waited < CRAFT_WAIT_SECONDS:
		await process_frame
		waited += root.get_process_delta_time()
	await process_frame
	_check(_count("primitive_bench") == 1, "The bench item is crafted through the real panel")
	await _key(KEY_K)
	_check(not _crafting.is_open() and _local.is_captured(),
		"K closes the crafting panel and restores controls")
	_check(bool(_construction.can_build_now()), "The bench item unlocks construction")


func _place_bench_through_inputs() -> void:
	var spot := _find_placeable_ground("workbench")
	_check(not spot.is_empty(), "A clear ground spot exists for the workbench")
	if spot.is_empty():
		return
	await _pose_aim_camera(spot["stand"] as Vector3, spot["target"] as Vector3)
	await _key(KEY_B)
	_check(_construction.is_active() and _construction.is_radial_open()
		and _construction.selected_profile_id() == "workbench",
		"B opens the construction radial with the bench selected")
	await _key(KEY_ENTER)
	_check(not _construction.is_radial_open(), "Enter confirms the bench from the radial")
	await _settle_preview()
	_click()
	for frame in range(5):
		await physics_frame
	_check(_construction.state().piece_count() == 1,
		"A real left click places the workbench in third person")
	_check(_count("primitive_bench") == 0 and not _construction.is_active(),
		"Bench placement debits the item once and exits build mode")


func _open_bench_with_e() -> void:
	var bench_uid := 0
	for piece: Dictionary in _construction.state().pieces():
		if str(piece.get("profile_id", "")) == "workbench":
			bench_uid = int(piece["uid"])
	_check(bench_uid > 0, "The placed workbench has a construction record")
	if bench_uid <= 0:
		return
	var bench := _construction.world().piece_node(bench_uid) as Node3D
	_check(bench != null, "The placed workbench has a world body")
	if bench == null:
		return
	var aimed := false
	for direction: Vector3 in [Vector3(0, 0, 1), Vector3(1, 0, 0),
			Vector3(0, 0, -1), Vector3(-1, 0, 0)]:
		var stand := _ground_point(bench.global_position.x + direction.x * 1.45,
			bench.global_position.z + direction.z * 1.45)
		await _pose_aim_camera(stand, bench.global_position + Vector3.UP * 0.45)
		await physics_frame
		var prompt := _lab.get_node_or_null("Hud/DepositPrompt") as Label
		if prompt != null and prompt.text.to_lower().contains("tabli"):
			aimed = true
			break
	_check(aimed, "The placed workbench prompts E in third person")
	await _key(KEY_E)
	await process_frame
	await physics_frame
	_check(_crafting.is_open() and not _local.is_captured(),
		"E on the placed workbench opens the crafting panel in third person")
	await _key(KEY_K)
	_check(not _crafting.is_open() and _local.is_captured(),
		"K closes the bench panel and restores controls")


func _find_placeable_ground(profile_id: String) -> Dictionary:
	var profile: Dictionary = _construction.catalog().profile(profile_id)
	var size: Vector3 = ConstructionPieceFactory.profile_size(profile)
	var occupied: Array[Vector3] = []
	for piece: Dictionary in _construction.state().pieces():
		occupied.append((piece["transform"] as Transform3D).origin)
	var centers: Array[Vector2] = []
	for grid in range(-10, 11):
		for zgrid in range(0, 19):
			centers.append(Vector2(float(grid), float(zgrid)))
	centers.sort_custom(func(first: Vector2, second: Vector2) -> bool:
		return first.distance_to(Vector2(0.0, 12.0)) < second.distance_to(Vector2(0.0, 12.0)))
	for center: Vector2 in centers:
		if center.distance_to(Vector2(0.0, 12.0)) < 1.8:
			continue
		var near_piece := false
		for origin: Vector3 in occupied:
			if Vector2(origin.x, origin.z).distance_to(center) < 2.4:
				near_piece = true
				break
		if near_piece:
			continue
		var ground := _ground_point(center.x, center.y)
		var highest := -INF
		for ix in range(3):
			for iz in range(3):
				var sample_x := center.x + lerpf(-0.5, 0.5, float(ix) * 0.5) * size.x
				var sample_z := center.y + lerpf(-0.5, 0.5, float(iz) * 0.5) * size.z
				highest = maxf(highest, _ground_height(sample_x, sample_z))
		var candidate := Transform3D(Basis.IDENTITY,
			Vector3(center.x, highest + 0.012, center.y))
		if not _construction.world().placement_block_reason(profile, candidate).is_empty():
			continue
		for direction: Vector2 in [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1),
				Vector2(-1, 0)]:
			var stand := _ground_point(center.x + direction.x * 2.2,
				center.y + direction.y * 2.2)
			if (stand + Vector3.UP * 1.68).distance_to(Vector3(center.x, ground.y, center.y)) <= 3.9:
				return {"stand": stand, "target": Vector3(center.x, ground.y, center.y)}
	return {}


func _settle_preview() -> void:
	for frame in range(8):
		await physics_frame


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
	var pitch_offset := deg_to_rad(-11.0) if camera != _player.first_person_camera else 0.0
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


func _ground_point(x: float, z: float) -> Vector3:
	var from := Vector3(x, 40.0, z)
	var to := Vector3(x, -40.0, z)
	var query := PhysicsRayQueryParameters3D.create(from, to,
		ConstructionLayers.WORLD | ConstructionLayers.CONSTRUCTIONS, [_player.get_rid()])
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		return (hit["position"] as Vector3) + Vector3.UP * 0.02
	return Vector3(x, _ground_height(x, z) + 0.02, z)


func _ground_height(x: float, z: float) -> float:
	return float(_terrain_data.call("get_height", Vector3(x, 0.0, z)))


func _grant(item_id: String, quantity: int) -> void:
	for unit in range(quantity):
		_next_grant_id += 1
		_bag.grant_resource_unit(item_id, _next_grant_id)


func _count(item_id: String) -> int:
	var total := 0
	for index in range(_bag.capacity()):
		var stack := _bag.slot(index)
		if not stack.is_empty() and str(stack["item_id"]) == item_id:
			total += int(stack["quantity"])
	return total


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
	print("First Playable TPS construction: %d passed, %d failed." % [
		_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
