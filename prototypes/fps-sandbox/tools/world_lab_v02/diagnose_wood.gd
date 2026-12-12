extends SceneTree

const SCENE := "res://labs/world_lab_v02/world_lab_v02.tscn"
const AIM_HEIGHT := 1.4
const AXE_BINDING_INDEX := 5
const SWING_FRAMES := 48
const EXPECTED_VARIANTS := ["ostravon-pine", "ostravon-pin-eleve", "ostravon-pin-trapu"]
var _player: FpsController
var _world: WorldItemField
var _terrain_data: Object
var _bag: InventoryContainer
var _prompt: Label
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	create_timer(100.0).timeout.connect(func() -> void:
		push_error("Wood input diagnostic timed out")
		quit(1))
	if change_scene_to_file(SCENE) != OK:
		quit(1)
		return
	await scene_changed
	var scene := current_scene
	await frames(40)
	_player = scene.get_node("Player") as FpsController
	_world = scene.get("_world")
	_bag = scene.get("_bag")
	_prompt = scene.get_node("Hud/DepositPrompt") as Label
	_terrain_data = scene.get_node("Terrain3D").get("data")
	var presentation := _player.get_node("Presentation") as FpsPresentation
	var variants := {}
	var stock_ids := {}
	for child in scene.get_node("Resources").get_children():
		if child is PhysicalTimber:
			var tree := child as PhysicalTimber
			check(not stock_ids.has(tree.stock_instance_id), "unique stock id for " + tree.name)
			stock_ids[tree.stock_instance_id] = true
			if not variants.has(tree.contract_id):
				variants[tree.contract_id] = tree
			check(absf(tree.global_position.y - float(_terrain_data.call("get_height", tree.global_position))) < 0.03,
				"terrain anchor for " + tree.name)
	for contract_id in EXPECTED_VARIANTS:
		if not variants.has(contract_id):
			push_error("Missing tree: " + contract_id)
			quit(1)
			return
	var tree: PhysicalTimber = variants[EXPECTED_VARIANTS[0]]
	var equipment: InventoryToolEquipment = scene.get("_equipment")
	var overlay := scene.get_node("MiningInventory")
	var controls := _player.get_node("LocalInput") as LocalFpsInput
	var inventory_panel := overlay.get("_overlay") as Control
	send(key_binding(&"toggle_inventory"))
	check(inventory_panel.visible and not controls.is_captured(), "inventory opens and releases capture")
	send(key_binding(&"toggle_inventory"))
	check(not inventory_panel.visible and controls.is_captured(), "inventory closes and restores capture")
	send(key_binding(InputBindings.QUICKBAR_ACTIONS[AXE_BINDING_INDEX]))
	check(equipment.matches_tool("lab_axe"), "axe equipped via quickbar")
	for view in [FpsPresentation.CameraView.FIRST_PERSON, FpsPresentation.CameraView.THIRD_PERSON]:
		presentation.set_camera_view(view)
		await place(tree.global_position + Vector3(2.2, 0, 0))
		var camera := root.get_camera_3d()
		await aim(_player, camera, tree.global_position + Vector3.UP * AIM_HEIGHT)
		var before := tree.accepted_chops
		var mesh_before := tree.mesh_update_count
		var hit := _world.tool_hit(HarvestTransaction.REACH_METERS)
		print("VIEW ", view, " camera=", camera.get_path(), " sight=", _world.aim_sight(),
			" collider=", hit.get("collider"), " prompt=", _prompt.text)
		check(not tree.preview_contact().is_empty() and _prompt.text.begins_with("Pin"),
			"aim resolves timber and displays its prompt")
		click()
		await frames(8)
		check(tree.accepted_chops == before, "windup has no damage")
		await frames(40)
		print("CLICK ", before, " -> ", tree.accepted_chops,
			" overlay swing instance=", overlay.get("_strike_instance"))
		check(tree.accepted_chops == before + 1 and tree.mesh_update_count > mesh_before,
			"click increments damage and updates notch mesh")
		_player.apply_look(PI, 0.0)
		await frames(8)
		check(_world.tool_hit(HarvestTransaction.REACH_METERS).is_empty() and _prompt.text.is_empty(),
			"away from timber the ray misses and the HUD hides the prompt")
		before = tree.accepted_chops
		click()
		await frames(SWING_FRAMES)
		check(tree.accepted_chops == before, "click away deals no timber damage")
	for other: PhysicalTimber in variants.values():
		if other != tree:
			check(other.accepted_chops == 0, "neighbor unaffected: " + other.contract_id)
	await check_movement()
	await check_range(tree)
	for index in EXPECTED_VARIANTS.size():
		var variant: PhysicalTimber = variants[EXPECTED_VARIANTS[index]]
		presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON if index == 1
			else FpsPresentation.CameraView.FIRST_PERSON)
		await harvest_tree(variant)
	unload_current_scene()
	await process_frame
	await process_frame
	quit(1 if failures else 0)


func check_movement() -> void:
	var start := _player.global_position
	var move := key_binding(&"move_forward")
	move.pressed = true
	Input.parse_input_event(move)
	Input.flush_buffered_events()
	await frames(30)
	move.pressed = false
	Input.parse_input_event(move)
	Input.flush_buffered_events()
	check(_player.global_position.distance_to(start) > 0.3, "movement responds to the bound key")


func check_range(tree: PhysicalTimber) -> void:
	await place(tree.global_position + Vector3(4.0, 0, 0))
	await aim(_player, root.get_camera_3d(), tree.global_position + Vector3.UP)
	var before := tree.accepted_chops
	click()
	await frames(SWING_FRAMES)
	check(tree.accepted_chops == before, "out-of-reach click causes no damage")


func harvest_tree(tree: PhysicalTimber) -> void:
	var name := tree.contract_id
	var wood_before := wood_quantity()
	await place(tree.global_position + Vector3(2.0, 0, 0))
	var aim_point := tree.global_position + Vector3.UP * minf(tree.trunk_top * 0.7, AIM_HEIGHT)
	await aim(_player, root.get_camera_3d(), aim_point)
	var standing := tree.get_node("StandingTrunk") as StaticBody3D
	var hit := _world.tool_hit(HarvestTransaction.REACH_METERS)
	if hit.get("collider") != standing:
		check(false, name + " standing trunk in reach")
		return
	var damage_before := tree.accepted_chops
	var cell := tree.grid.cell_at(standing.to_local(hit["position"]))
	while tree.state == PhysicalTimber.State.STANDING:
		await aim(_player, root.get_camera_3d(), aim_point)
		var before := tree.accepted_chops
		click()
		await frames(SWING_FRAMES)
		if tree.accepted_chops != before + 1:
			check(false, name + " click damages its own trunk")
			return
	check(tree.accepted_chops == PhysicalTimber.CHOPS_TO_FELL and tree.accepted_chops > damage_before,
		name + " reaches felling through mouse clicks")
	check(cell >= 0 and tree.grid.damage(cell) > 0.0, name + " entaille at aimed cell")
	check(wood_quantity() == wood_before, name + " felling grants no wood")
	await cut_and_recover(tree, wood_before)


func cut_and_recover(tree: PhysicalTimber, wood_before: int) -> void:
	var name := tree.contract_id
	var body := tree.get_node_or_null("FallingTrunk") as RigidBody3D
	for frame in range(900):
		if tree.state == PhysicalTimber.State.FALLEN:
			break
		await physics_frame
	if tree.state != PhysicalTimber.State.FALLEN or body == null or not body.freeze:
		check(false, name + " falls and settles on terrain")
		return
	check(true, name + " falls and settles on terrain")
	var cut_height: float = tree.get("_split_height") + 1.15
	var surface: Variant = tree.get("_surface")
	var cut_point := body.to_global(surface.center(cut_height) - tree.fall_body_offset)
	var flank := Vector3.UP.cross(body.global_basis.y).normalized()
	if not await target_body(body, cut_point, flank):
		check(false, name + " cutting zone under reticle")
		return
	send(key_binding(&"interact"))
	check(tree.state == PhysicalTimber.State.FALLEN and wood_quantity() == wood_before,
		name + " E cannot recover whole trunk")
	check(_prompt.text.contains("débiter"), name + " cut prompt")
	click()
	await frames(SWING_FRAMES)
	var log_body := tree.get_node_or_null("CutLog") as RigidBody3D
	if tree.state != PhysicalTimber.State.LOG_READY or log_body == null:
		check(false, name + " axe separates recoverable log")
		return
	check(wood_quantity() == wood_before, name + " cut stock stays in world")
	if not await target_body(log_body, log_body.global_position, flank):
		check(false, name + " cut log under reticle")
		return
	check(_prompt.text.contains("récupérer"), name + " pickup prompt")
	send(key_binding(&"interact"))
	send(key_binding(&"interact"))
	await frames(3)
	check(tree.state == PhysicalTimber.State.EXHAUSTED and wood_quantity() == wood_before + 1,
		name + " E transfers exactly one unit across two presses")
	check(tree.has_node("Stump") and is_instance_valid(body) and not tree.has_node("CutLog"),
		name + " recovery removes only the cut log")


func target_body(body: RigidBody3D, point: Vector3, flank: Vector3) -> bool:
	for offset in [flank * 1.35, -flank * 1.35, flank * 0.95, -flank * 0.95]:
		await place(point + offset)
		await aim(_player, root.get_camera_3d(), point)
		var hit := _world.tool_hit(HarvestTransaction.REACH_METERS)
		if hit.get("collider") == body:
			return true
	return false


func place(position: Vector3) -> void:
	var ground := float(_terrain_data.call("get_height", position))
	_player.global_position = Vector3(position.x, ground + 0.1, position.z)
	_player.velocity = Vector3.ZERO
	await frames(12)


func wood_quantity() -> int:
	var quantity := 0
	for index in _bag.capacity():
		var item := _bag.slot(index)
		if item.get("item_id") == "lab_wood":
			quantity += int(item["quantity"])
	return quantity


func aim(player: FpsController, camera: Camera3D, target: Vector3) -> void:
	# Presentation smooths the shoulder camera, so solve against its settled pose.
	for attempt in 8:
		var direction := target - camera.global_position
		var forward := -camera.global_basis.z
		var yaw := atan2(-direction.x, -direction.z) - atan2(-forward.x, -forward.z)
		var pitch := forward.angle_to(Vector3.UP) - direction.angle_to(Vector3.UP)
		player.apply_look(wrapf(yaw, -PI, PI), pitch)
		await frames(5)


func key_binding(action: StringName) -> InputEventKey:
	for binding in InputMap.action_get_events(action):
		if binding is InputEventKey:
			return binding.duplicate() as InputEventKey
	push_error("Missing keyboard binding for %s" % action)
	return InputEventKey.new()


func click() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	send(event)


func send(binding: InputEvent) -> void:
	var press := binding.duplicate() as InputEvent
	press.pressed = true
	Input.parse_input_event(press)
	var release := press.duplicate() as InputEvent
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()


func frames(count: int) -> void:
	for frame in count:
		await physics_frame


func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1
