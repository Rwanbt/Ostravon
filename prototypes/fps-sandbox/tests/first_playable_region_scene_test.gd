extends SceneTree

## Real-scene control for V0.5 Le Sentier du Relais: PvP omission in solo V0.5,
## V0.4.1 legacy opening, planned resource positions/heights/collisions and
## readability of the first two objects, permanent-text removal, remapped
## Tab/K hint lasting four seconds, FPS/TPS parity, plus sandbox/network PvP.

const Region = preload("res://labs/world_lab_v02/first_playable_region.gd")
const MENU_SCENE := "res://ui/menus/main_menu.tscn"
const MENU_LABEL := "First Playable"
const TIMEOUT_SECONDS := 180.0

var _lab: Node
var _player: FpsController
var _local: LocalFpsInput
var _world: WorldItemField
var _bag: InventoryContainer
var _survival: Node
var _presentation: FpsPresentation
var _terrain_data: Object
var _legacy := false
var _spawn := Vector3.ZERO
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(TIMEOUT_SECONDS).timeout.connect(func() -> void:
		push_error("First Playable region scene test timed out.")
		quit(1))
	_legacy = OS.get_cmdline_user_args().has("--legacy-opening")
	await _open_from_menu()
	if _lab == null:
		_finish()
		return
	_bind_session()
	_check_presentation_mode()
	_check_resource_layout_and_readability()
	await _check_fps_tps_prompts()
	await _check_first_gain_hint_and_pickups()
	if not _legacy:
		await _check_sandbox_and_network_pvp()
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
	for frame in range(8):
		await physics_frame
	_lab = current_scene
	_check(_lab != null and _lab.name == "WorldLabV02FirstPlayable",
		"First Playable opens from the main menu")


func _bind_session() -> void:
	_player = _lab.get_node("Player") as FpsController
	_local = _lab.get_node("Player/LocalInput") as LocalFpsInput
	_world = _lab.get_node("MiningFragments") as WorldItemField
	_bag = (_lab.get_node("MiningInventory") as CanvasLayer).inventory_bag()
	_survival = _lab.get_node("PrimitiveSurvival")
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_terrain_data = _lab.get_node("Terrain3D").get("data")
	_spawn = (_lab.get_node("Spawn") as Marker3D).global_position


func _check_presentation_mode() -> void:
	var pvp := _lab.get_node_or_null("PvpBlockout")
	_check((pvp != null) == _legacy,
		"PvP blockout presence matches %s opening" % ("legacy" if _legacy else "V0.5"))
	_check((_lab.find_child("SpawnScreen", true, false) != null) == _legacy,
		"The spawn wall follows the opening mode")
	var relay := _lab.get_node_or_null("Refuge/RidgeRelay")
	var verge := _lab.get_node_or_null("TrailVerge")
	if _legacy:
		_check(relay == null and verge == null,
			"Legacy opening keeps the V0.4.1 scene without relay or verge grass")
		var instructions := _lab.get_node("Hud/Instructions") as Label
		var status := _lab.get_node("Hud/Status") as Label
		_check(instructions.visible and not status.text.is_empty(),
			"Legacy opening keeps the V0.4.1 instructions and status text")
		var visible_labels := 0
		for node: Node in _lab.find_children("*", "Label3D", true, false):
			if (node as Label3D).is_visible_in_tree():
				visible_labels += 1
		_check(visible_labels > 0, "Legacy opening keeps its historical world labels")
	else:
		_check(relay != null and relay.get_child_count() == 8,
			"V0.5 mounts the eight-part ridge relay on the refuge")
		_check(verge is MultiMeshInstance3D
			and (verge as MultiMeshInstance3D).multimesh.instance_count > 100,
			"V0.5 mounts one inexpensive trail verge MultiMesh")
		var instructions := _lab.get_node("Hud/Instructions") as Label
		var status := _lab.get_node("Hud/Status") as Label
		_check(not instructions.visible and status.text.is_empty(),
			"V0.5 starts with no permanent instruction or status text")
		var visible_label_nodes := 0
		for node: Node in _lab.find_children("*", "Label3D", true, false):
			if (node as Label3D).is_visible_in_tree():
				visible_label_nodes += 1
		_check(visible_label_nodes == 0, "V0.5 hides every permanent world Label3D")
		var relay_position := (relay as Node3D).position
		_check(is_equal_approx(relay_position.y, 2.96),
			"The relay legs are seated on the roof top, not inside the roof")


func _check_resource_layout_and_readability() -> void:
	_check(_survival.bush_count() == 5 and _survival.fiber_patch_count() == 6
		and _survival.loose_branch_count() == 4,
		"The primitive quotas stay unchanged")
	_check(_world_drop_count("lab_stone") == 14, "Fourteen loose stones are world drops")
	if not _legacy:
		_check(_matches_plan("branch", _branch_positions()), "Branches sit at plan offsets")
		_check(_matches_plan("stone", _stone_positions()), "Stones sit at plan offsets")
		_check(_matches_plan("fiber", _fiber_positions()), "Fiber patches sit at plan offsets")
		_check(_matches_plan("bush", _bush_positions()), "Bushes sit at plan offsets")
		var first_branch := _first_branch_point()
		var first_fiber := _first_fiber_position()
		_check(_height_matches(first_branch, 0.16), "First branch sits at its planned ground height")
		_check(_height_matches(first_fiber, 0.0), "First fiber plant sits on its planned ground")
		_check(_first_branch_has_collision() and _first_fiber_has_collision(),
			"The first branch and fiber plant expose real collisions")
		_check(_has_clear_sight(_player.first_person_camera.global_position,
			first_branch, _first_branch_body()),
			"The first branch is visible in line of sight from the spawn")
		_check(_has_clear_sight(_player.first_person_camera.global_position,
			first_fiber + Vector3.UP * 0.42, _first_fiber_node()),
			"The first fiber plant is visible in line of sight from the spawn")


func _check_fps_tps_prompts() -> void:
	var branch_position := _first_branch_point()
	_check(await _branch_prompt_visible(branch_position, false),
		"FPS aim exposes the branch pickup prompt")
	await _key(KEY_F2)
	_check(_presentation.get_camera_view() == FpsPresentation.CameraView.THIRD_PERSON,
		"Real F2 switches to the character camera")
	_check(await _branch_prompt_visible(branch_position, true),
		"TPS aim exposes the same branch pickup prompt")
	if not _legacy:
		await _pose_at_spawn_looking_at(Vector3(50, 2.3, 48), false)
		_check(_relay_in_view(false), "The relay silhouette is visible from departure in FPS")
		await _pose_at_spawn_looking_at(Vector3(50, 2.3, 48), true)
		_check(_relay_in_view(true) and _active_camera() != _player.first_person_camera,
			"The relay silhouette is visible from departure in TPS")


func _check_first_gain_hint_and_pickups() -> void:
	var preferences := root.get_node_or_null("Preferences") as PlayerPreferences
	if not _legacy and preferences != null:
		preferences.rebind(&"toggle_inventory", _key_event(KEY_I))
		preferences.rebind(&"toggle_crafting", _key_event(KEY_J))
	var instructions := _lab.get_node("Hud/Instructions") as Label
	var branch_position := _first_branch_point()
	var branch_stand := _ground_point(branch_position.x, branch_position.z + 0.8)
	await _pose_aim_camera(branch_stand, branch_position + Vector3.UP * 0.05, false)
	var branch_before := _count("primitive_branch")
	await _key(KEY_E)
	await process_frame
	await physics_frame
	_check(_count("primitive_branch") == branch_before + 1,
		"Real E picks the first planned branch")
	if not _legacy:
		await process_frame
		_check(instructions.visible and instructions.text.contains("Sac")
			and instructions.text.contains("Fabriquer") and instructions.text.contains("I")
			and instructions.text.contains("J") and not instructions.text.contains("Tab")
			and not instructions.text.contains("K"),
			"The first gain shows the remapped Tab/K hint: %s" % instructions.text)
		await create_timer(4.2).timeout
		_check(not instructions.visible, "The Tab/K hint hides after four seconds")
	else:
		_check(instructions.visible and instructions.text.contains("Clic gauche"),
			"Legacy opening keeps the full V0.4.1 instruction line after a gain")
	var fiber_position := _first_fiber_position()
	var fiber_stand := _ground_point(fiber_position.x + 1.5, fiber_position.z)
	await _pose_aim_camera(fiber_stand, fiber_position + Vector3.UP * 0.42, false)
	var fiber_before := _count("primitive_fiber")
	await _key(KEY_E)
	await process_frame
	await physics_frame
	_check(_count("primitive_fiber") >= fiber_before + 1,
		"Real E gathers the first planned fiber plant")
	if not _legacy:
		await create_timer(0.3).timeout
		_check(not instructions.visible, "A later gain never repeats the Tab/K hint")
	if preferences != null:
		preferences.reset_controls()


func _check_sandbox_and_network_pvp() -> void:
	change_scene_to_file("res://labs/world_lab_v02/world_lab_v02.tscn")
	await scene_changed
	for frame in range(4):
		await physics_frame
	var sandbox := current_scene
	_check(sandbox.get_node_or_null("PvpBlockout") != null,
		"The sandbox profile keeps the PvP blockout")
	_check(sandbox.find_child("SpawnScreen", true, false) != null,
		"The sandbox keeps the spawn wall")
	var packed := load("res://labs/world_lab_v02/world_lab_v02.tscn") as PackedScene
	var network_lab := packed.instantiate()
	network_lab.call("configure_network_mode")
	root.add_child(network_lab)
	for frame in range(8):
		await physics_frame
	_check(bool(network_lab.get("network_ready")), "The network World Lab map initializes")
	_check(network_lab.get_node_or_null("PvpBlockout") != null,
		"The network map keeps the PvP blockout")
	_check(network_lab.find_child("SpawnScreen", true, false) != null,
		"The network map keeps the spawn wall")
	network_lab.queue_free()
	await process_frame
	await process_frame


func _matches_plan(family: String, positions: Array[Vector3]) -> bool:
	var offsets: Array = Region.POINTS[family]
	if positions.size() != offsets.size():
		return false
	for offset: Vector2 in offsets:
		var expected := Vector3(_spawn.x + offset.x, 0.0, _spawn.z + offset.y)
		var found := false
		for position: Vector3 in positions:
			if Vector2(position.x - expected.x, position.z - expected.z).length() < 0.12:
				found = true
				break
		if not found:
			return false
	return true


func _branch_positions() -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for raw_id: Variant in _world.drop_ids():
		var snapshot := _world.drop_snapshot(int(raw_id))
		var stack: Dictionary = snapshot.get("stack", {})
		if str(stack.get("item_id", "")) == "primitive_branch":
			positions.append(snapshot["position"] as Vector3)
	return positions


func _stone_positions() -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for raw_id: Variant in _world.drop_ids():
		var snapshot := _world.drop_snapshot(int(raw_id))
		var stack: Dictionary = snapshot.get("stack", {})
		if str(stack.get("item_id", "")) == "lab_stone":
			positions.append(snapshot["position"] as Vector3)
	return positions


func _fiber_positions() -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for node: Node in _fiber_nodes():
		positions.append((node as Node3D).global_position)
	return positions


func _bush_positions() -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for raw: Variant in _survival.call("bushes"):
		positions.append((raw as Node3D).global_position)
	return positions


func _fiber_nodes() -> Array[Node]:
	var nodes: Array[Node] = []
	for child: Node in _survival.get_children():
		if child.has_method("take") and child.has_method("prompt_text"):
			nodes.append(child)
	return nodes


func _first_branch_id() -> int:
	var expected := Vector3(_spawn.x + Region.POINTS["branch"][0].x, 0.0,
		_spawn.z + Region.POINTS["branch"][0].y)
	var best := 0
	var best_distance := INF
	for raw_id: Variant in _world.drop_ids():
		var drop_id := int(raw_id)
		var snapshot := _world.drop_snapshot(drop_id)
		var stack: Dictionary = snapshot.get("stack", {})
		if str(stack.get("item_id", "")) != "primitive_branch":
			continue
		var position: Vector3 = snapshot["position"]
		var distance := Vector2(position.x - expected.x, position.z - expected.z).length()
		if distance < best_distance:
			best_distance = distance
			best = drop_id
	return best


func _first_branch_point() -> Vector3:
	return _world.drop_snapshot(_first_branch_id())["position"] as Vector3


func _first_branch_body() -> PhysicsBody3D:
	return _world.get("_bodies")[_first_branch_id()] as PhysicsBody3D


func _first_branch_has_collision() -> bool:
	var body := _first_branch_body()
	return body != null and body.collision_layer != 0 and body.get_child_count() > 0


func _first_fiber_node() -> Node3D:
	var expected := Vector3(_spawn.x + Region.POINTS["fiber"][0].x, 0.0,
		_spawn.z + Region.POINTS["fiber"][0].y)
	var best: Node3D = null
	var best_distance := INF
	for node: Node in _fiber_nodes():
		var candidate := node as Node3D
		var position := candidate.global_position
		var distance := Vector2(position.x - expected.x, position.z - expected.z).length()
		if distance < best_distance:
			best_distance = distance
			best = candidate
	return best


func _first_fiber_position() -> Vector3:
	return _first_fiber_node().global_position


func _first_fiber_has_collision() -> bool:
	var node := _first_fiber_node()
	if node == null:
		return false
	for child: Node in node.get_children():
		if child is CollisionShape3D:
			return true
	return false


func _height_matches(position: Vector3, offset: float) -> bool:
	var ground := float(_terrain_data.call("get_height", Vector3(position.x, 0.0, position.z)))
	return absf(position.y - (ground + offset)) < 0.15 and position.y > -12.0


func _has_clear_sight(origin: Vector3, target: Vector3, collider: Object) -> bool:
	var excluded: Array[RID] = [_player.get_rid()]
	var direction := (target - origin).normalized()
	var query := PhysicsRayQueryParameters3D.create(origin, target + direction * 0.12,
		1 | 4 | ConstructionLayers.CONSTRUCTIONS, excluded)
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.get("collider") == collider


func _relay_in_view(_third_person: bool) -> bool:
	var relay := _lab.get_node_or_null("Refuge/RidgeRelay") as Node3D
	if relay == null:
		return false
	var camera := _active_camera()
	var beacon := relay.global_transform * Vector3(0, 7.7, 0)
	return camera.current and camera.is_position_in_frustum(beacon)


func _branch_prompt_visible(branch_position: Vector3, third_person: bool) -> bool:
	var directions: Array[Vector3] = [Vector3(0, 0, 1), Vector3(1, 0, 0),
		Vector3(0, 0, -1), Vector3(-1, 0, 0)]
	for direction: Vector3 in directions:
		for distance: float in [1.2, 1.5, 0.8]:
			var stand := _ground_point(branch_position.x + direction.x * distance,
				branch_position.z + direction.z * distance)
			await _pose_aim_camera(stand, branch_position + Vector3.UP * 0.05, false)
			await process_frame
			await physics_frame
			var prompt := _world.get("_prompt") as Label
			if prompt != null and prompt.visible and prompt.text.contains("Branche") \
					and (third_person or _presentation.get_camera_view()
						== FpsPresentation.CameraView.FIRST_PERSON):
				return true
	return false


func _pose_at_spawn_looking_at(target: Vector3, third_person: bool) -> void:
	_player.set_spawn_transform(_lab.get_node("Spawn").global_transform)
	_presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON if third_person \
		else FpsPresentation.CameraView.FIRST_PERSON)
	for frame in range(4):
		await physics_frame
	for iteration in range(16):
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
	for frame in range(4):
		await process_frame


func _pose_aim_camera(stand: Vector3, target: Vector3, force_first_person: bool = false) -> void:
	if force_first_person:
		_presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, stand))
	for frame in range(2):
		await physics_frame
	for iteration in range(16):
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
	for frame in range(3):
		await physics_frame


func _active_camera() -> Camera3D:
	return _player.active_aim_camera()


func _ground_point(x: float, z: float) -> Vector3:
	var from := Vector3(x, 50.0, z)
	var to := Vector3(x, -50.0, z)
	var query := PhysicsRayQueryParameters3D.create(from, to,
		ConstructionLayers.WORLD | ConstructionLayers.CONSTRUCTIONS, [_player.get_rid()])
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		return (hit["position"] as Vector3) + Vector3.UP * 0.02
	return Vector3(x, float(_terrain_data.call("get_height", Vector3(x, 0.0, z))) + 0.02, z)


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


func _key_event(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)
		await process_frame
	await physics_frame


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
	print("First Playable region scene: %d passed, %d failed." % [
		_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
