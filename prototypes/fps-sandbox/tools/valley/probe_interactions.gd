extends SceneTree

const MENU_SCENE := "res://ui/menus/main_menu.tscn"

var _lab: Node
var _player: FpsController
var _local: LocalFpsInput
var _world: WorldItemField
var _bag: InventoryContainer
var _data: Object
var _steps: ValleyBrokenSteps
var _depot: ValleyDepot
var _merchant: MerchantShop
var _prompt: Label
var _status: Label


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(120.0).timeout.connect(func() -> void:
		push_error("probe_interactions timeout")
		quit(1))
	change_scene_to_file(MENU_SCENE)
	await scene_changed
	await process_frame
	var button := _find_button(current_scene, "First Playable")
	button.pressed.emit()
	await scene_changed
	for frame in range(20):
		await physics_frame
	_lab = current_scene
	print("PROBE scene=", _lab.name)
	_player = _lab.get_node("Player") as FpsController
	_local = _player.get_node("LocalInput") as LocalFpsInput
	_world = _lab.get_node("MiningFragments") as WorldItemField
	_bag = _lab.get_node("MiningInventory").inventory_bag()
	_data = _lab.get_node("Terrain3D").get("data")
	_steps = _lab.call("steps")
	_depot = _lab.call("depot")
	_merchant = _lab.get_node("Merchant") as MerchantShop
	_prompt = _lab.get_node("Hud/DepositPrompt") as Label
	_status = _lab.get_node("Hud/Status") as Label
	print("PROBE start status=", _status.text)
	# --- Stairs front ---
	await _pose(Vector3(-554.6, 0, 314.3), Vector3(-557.1, 65.5, 314.25))
	var hit := _world.tool_hit(2.5)
	print("PROBE stair_hit=", _hit_name(hit), " prompt=[", _prompt.text, "]")
	await _key(KEY_E)
	print("PROBE stair_E1 status=[", _status.text, "] repaired=", _steps.is_repaired())
	_bag.grant_resource_unit("lab_wood", 640001)
	_bag.grant_resource_unit("lab_wood", 640002)
	print("PROBE bag wood=", _count("lab_wood"))
	await _pose(Vector3(-554.6, 0, 314.3), Vector3(-557.1, 65.5, 314.25))
	await _key(KEY_E)
	print("PROBE stair_E2 status=[", _status.text, "] repaired=", _steps.is_repaired(), " wood=", _count("lab_wood"))
	await _key(KEY_E)
	print("PROBE stair_E3 status=[", _status.text, "] repaired=", _steps.is_repaired(), " wood=", _count("lab_wood"))
	# --- Depot on platform ---
	var depot_pos := _depot.global_position
	print("PROBE depot_pos=", depot_pos, " stock=", _depot.stock_quantity())
	await _pose(Vector3(depot_pos.x + 1.35, depot_pos.y + 0.05, depot_pos.z + 1.05), depot_pos + Vector3(0, 0.35, 0))
	hit = _world.tool_hit(2.5)
	print("PROBE depot_hit=", _hit_name(hit), " prompt=[", _prompt.text, "] player=", _player.global_position)
	await _key(KEY_E)
	print("PROBE depot_E1 status=[", _status.text, "] stock=", _depot.stock_quantity(), " bag_wood=", _count("lab_wood"))
	await _key(KEY_E)
	print("PROBE depot_E2 status=[", _status.text, "] stock=", _depot.stock_quantity(), " bag_wood=", _count("lab_wood"))
	# --- Merchant ---
	var merchant_pos := _merchant.global_position
	print("PROBE merchant_pos=", merchant_pos)
	await _pose(Vector3(-27.1, 68.15, 302.3), merchant_pos + Vector3(0, 1.1, 0))
	print("PROBE merchant_can=", _merchant.can_interact(), " prompt=[", _prompt.text, "]", " hit=", _hit_name(_world.tool_hit(2.5)), " player=", _player.global_position)
	await _key(KEY_E)
	print("PROBE merchant_shop_open=", _merchant.is_shop_open(), " credits=", _merchant.economy().player_credits())
	await _key(KEY_ESCAPE)
	print("PROBE merchant_closed=", not _merchant.is_shop_open())
	# --- Walk up the repaired stairs for real ---
	await _teleport(Vector3(-554.6, 0, 314.3))
	var climbed := await _walk_to(Vector3(-557.6, 0, 314.25), 0.35, 260)
	print("PROBE stairs_climb arrived=", climbed, " pos=", _player.global_position)
	# --- Ramp bare-hand walk from its foot ---
	await _teleport(Vector3(-560.3, 0, 326.2))
	var ramp_walk := await _walk_to(Vector3(-560.3, 0, 311.5), 0.4, 520)
	print("PROBE ramp_walk arrived=", ramp_walk, " pos=", _player.global_position)
	print("PROBE DONE")
	quit(0)


func _teleport(flat: Vector3) -> void:
	var ground := float(_data.call("get_height", Vector3(flat.x, 0.0, flat.z)))
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(flat.x, ground + 0.05, flat.z)))
	for frame in range(6):
		await physics_frame


func _walk_to(target: Vector3, stop_distance: float, timeout_frames: int) -> bool:
	var target_flat := Vector2(target.x, target.z)
	_set_action_key(&"move_forward", true)
	var last_position := _player.global_position
	var stuck := 0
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
		if frame % 30 == 0:
			if position.distance_to(last_position) < 0.15:
				stuck += 1
				if stuck >= 4:
					break
			else:
				stuck = 0
			last_position = _player.global_position
	_set_action_key(&"move_forward", false)
	for frame in range(8):
		await physics_frame
	return arrived


var _keys_down := {}


func _set_action_key(action: StringName, down: bool) -> void:
	if bool(_keys_down.get(action, false)) == down:
		return
	_keys_down[action] = down
	var code := KEY_NONE
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey:
			code = (event as InputEventKey).physical_keycode
			break
	if code == KEY_NONE:
		return
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _send_mouse_look(dx: float, dy: float) -> void:
	if not _local.is_captured():
		return
	var event := InputEventMouseMotion.new()
	event.screen_relative = Vector2(dx, dy)
	event.relative = Vector2(dx, dy)
	root.push_input(event)


func _radians_per_pixel() -> float:
	return deg_to_rad(maxf(_local.mouse_sensitivity, 0.001))


func _pose(flat: Vector3, target: Vector3) -> void:
	var ground := float(_data.call("get_height", Vector3(flat.x, 0.0, flat.z)))
	var stand_y := ground + 0.03
	if flat.y > 1.0:
		stand_y = flat.y
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(flat.x, stand_y, flat.z)))
	for frame in range(4):
		await physics_frame
	for iteration in range(24):
		await physics_frame
		var camera := _player.active_aim_camera()
		var forward := -camera.global_basis.z
		var desired := (target - camera.global_position).normalized()
		var yaw_error := wrapf(atan2(-desired.x, -desired.z) - atan2(-forward.x, -forward.z), -PI, PI)
		var pitch_error := atan2(desired.y, Vector2(desired.x, desired.z).length()) \
			- atan2(forward.y, Vector2(forward.x, forward.z).length())
		if absf(yaw_error) < 0.002 and absf(pitch_error) < 0.002:
			break
		_player.apply_look(yaw_error, pitch_error)
	for frame in range(4):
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
	await physics_frame


func _count(item_id: String) -> int:
	var total := 0
	for index in range(_bag.capacity()):
		var stack := _bag.slot(index)
		if not stack.is_empty() and str(stack["item_id"]) == item_id:
			total += int(stack["quantity"])
	return total


func _hit_name(hit: Dictionary) -> String:
	var collider := hit.get("collider") as Node
	return str(collider.name) if collider != null else "-"


func _find_button(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.contains(needle):
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button(child, needle)
		if found != null:
			return found
	return null
