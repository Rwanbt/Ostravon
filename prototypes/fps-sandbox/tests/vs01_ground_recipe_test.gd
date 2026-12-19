extends "res://tests/first_playable_rectte_test.gd"

## VS01 ground-harvest recipe coverage beyond the patch's basic E test:
## remapped interact key and prompt, FPS/TPS single-instance harvest, wall and
## full-bag refusals, classic pickup/merchant/workbench priority, real ground
## resources in existing recipes, and foundation cover restoring only the
## intact instance. Setup may move the player and stock the bag; every harvest
## and interaction result comes from real key or mouse events.

const KEY_FOUNDATION_SLOT := KEY_7
const KEY_FORCE := KEY_F

var _construction: FirstPlayableConstruction
var _merchant: MerchantShop
var _remap_defaults: Dictionary = {}
var _zero_before_remap := 0


func _run() -> void:
	create_timer(TIMEOUT_SECONDS).timeout.connect(func() -> void:
		push_error("VS01 ground recipe test timed out.")
		quit(1))
	await _open_from_main_menu()
	if _lab == null:
		_finish()
		return
	await _bind_session()
	_construction = _lab.get_node("FirstPlayableConstruction") as FirstPlayableConstruction
	_merchant = _lab.get_node("Merchant") as MerchantShop
	_check(_bag.weight_grams() == 0 and _equipment.active_tool().is_empty(),
		"The VS01 recipe starts with empty hands and an empty bag")
	_check(_remap_interact_to_force(), "InputBindings remaps interact to a free physical key")
	await _check_fps_harvest()
	await _check_tps_harvest()
	await _toggle_view()
	_check(_presentation.get_camera_view() == FpsPresentation.CameraView.FIRST_PERSON,
		"F2 returns to first person after the TPS VS01 harvest")
	await _check_wall_refusal()
	await _check_recipes_from_ground_stock()
	await _check_classic_pickup_priority()
	await _check_workbench_priority()
	await _check_merchant_priority()
	await _check_foundation_cover()
	await _check_full_bag_refusal()
	InputBindings.apply_custom(_remap_defaults)
	_finish()


func _remap_interact_to_force() -> bool:
	_remap_defaults = InputBindings.capture_custom({})
	var event := InputEventKey.new()
	event.physical_keycode = KEY_FORCE
	InputBindings.rebind(&"interact", event)
	var events := InputBindings.action_events(&"interact", InputBindings.Device.KEYBOARD_MOUSE)
	return not events.is_empty() and events[0] is InputEventKey \
		and (events[0] as InputEventKey).physical_keycode == KEY_FORCE \
		and InputBindings.key_label(&"interact") == "F"


func _check_fps_harvest() -> void:
	var fiber_before := _count("primitive_fiber")
	var stone_before := _count("lab_stone")
	var zero_before := _ground_zero_count()
	var nettle := await _collect_from_ground("Vs01GroundCover", "primitive_fiber", "Ortie", "cueillir")
	_check(not nettle.is_empty(), "FPS: an intact VS01 nettle is aimed with the remapped prompt")
	if not nettle.is_empty():
		_check(_count("primitive_fiber") == fiber_before + 1, "FPS: one F press adds exactly one fiber")
		_check(_instance_is_harvested(nettle), "FPS: only the aimed nettle instance disappears")
		_check(_ground_zero_count() == zero_before + 1, "FPS: the nettle harvest zeroes exactly one instance")
	var pebble := await _collect_from_ground("Vs01Rocks", "lab_stone", "Galet", "ramasser")
	_check(not pebble.is_empty(), "FPS: an intact VS01 pebble is aimed with the remapped prompt")
	if not pebble.is_empty():
		_check(_count("lab_stone") == stone_before + 1, "FPS: one F press adds exactly one stone")
		_check(_instance_is_harvested(pebble), "FPS: only the aimed pebble instance disappears")
		_check(_ground_zero_count() == zero_before + 2, "FPS: the pebble harvest zeroes exactly one instance")


func _check_tps_harvest() -> void:
	await _toggle_view()
	_check(_presentation.get_camera_view() == FpsPresentation.CameraView.THIRD_PERSON,
		"F2 switches to third person for the repeated VS01 harvest")
	var fiber_before := _count("primitive_fiber")
	var stone_before := _count("lab_stone")
	var zero_before := _ground_zero_count()
	var nettle := await _collect_from_ground("Vs01GroundCover", "primitive_fiber", "Ortie", "cueillir")
	_check(not nettle.is_empty(), "TPS: an intact VS01 nettle is aimed with the remapped prompt")
	if not nettle.is_empty():
		_check(_count("primitive_fiber") == fiber_before + 1 and _instance_is_harvested(nettle),
			"TPS: one F press adds one fiber and removes only its instance")
	var pebble := await _collect_from_ground("Vs01Rocks", "lab_stone", "Galet", "ramasser")
	_check(not pebble.is_empty(), "TPS: an intact VS01 pebble is aimed with the remapped prompt")
	if not pebble.is_empty():
		_check(_count("lab_stone") == stone_before + 1 and _instance_is_harvested(pebble),
			"TPS: one F press adds one stone and removes only its instance")
	_check(_ground_zero_count() == zero_before + 2, "TPS: each repeated harvest zeroes exactly one instance")


func _check_wall_refusal() -> void:
	var target := await _find_aimed_instance("Vs01Rocks", "lab_stone", "Galet", [])
	_check(not target.is_empty(), "An intact pebble can be aimed before raising a test wall")
	if target.is_empty():
		return
	var camera := _active_camera()
	var aim_point: Vector3 = target["point"]
	var origin := camera.global_position
	var midpoint := origin.lerp(aim_point, 0.72)
	var wall := StaticBody3D.new()
	wall.name = "GroundRecipeTestWall"
	wall.collision_layer = 1
	wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.4, 2.0, 0.16)
	shape.shape = box
	wall.add_child(shape)
	_lab.add_child(wall)
	wall.global_position = midpoint
	wall.look_at(aim_point, Vector3.UP)
	for frame in range(3):
		await physics_frame
		await process_frame
	var prompt := _lab.get_node("Hud/DepositPrompt") as Label
	_check(not prompt.text.begins_with("Galet"), "A wall between the eye and the pebble hides the Galet prompt")
	var before := _count("lab_stone")
	var zero_before := _ground_zero_count()
	await _key(KEY_FORCE)
	await physics_frame
	_check(_count("lab_stone") == before and _ground_zero_count() == zero_before
		and not _instance_is_harvested(target), "F behind a wall refuses the ground harvest")
	wall.queue_free()
	for frame in range(6):
		await physics_frame
		await process_frame
	_check(prompt.text.begins_with("Galet") and prompt.text.contains("F"),
		"Removing the wall brings the Galet remapped prompt back (%s)" % prompt.text)


func _check_recipes_from_ground_stock() -> void:
	# One more ground fiber brings the stock to three, enough for rope.
	var extra := await _collect_from_ground("Vs01GroundCover", "primitive_fiber", "Ortie", "cueillir")
	_check(not extra.is_empty() and _count("primitive_fiber") >= 3, "Ground nettles supply fibers for existing recipes")
	var branches_before := _count("primitive_branch")
	_check(await _pickup_classic_drop("primitive_branch"), "A classic branch is picked up with the remapped F key")
	_check(_count("primitive_branch") == branches_before + 1, "Classic branch pickup credits the bag")
	_check(await _pickup_classic_drop("primitive_branch"), "A second classic branch is picked up with F")
	await _key(KEY_K)
	_check(_crafting.is_open(), "K opens the existing crafting panel from the ground-harvested stock")
	if not _crafting.is_open():
		return
	var fiber_before := _count("primitive_fiber")
	var stone_before := _count("lab_stone")
	var rope_before := _count("primitive_rope")
	var axe_before := _count("primitive_axe")
	await _craft_in_panel("primitive_rope", 1, "primitive_rope")
	_check(_count("primitive_fiber") == fiber_before - 3 and _count("primitive_rope") == rope_before + 1,
		"Ground-harvested fibers are consumed by the existing rope recipe")
	await _craft_in_panel("primitive_axe", 1, "primitive_axe")
	_check(_count("lab_stone") == stone_before - 1 and _count("primitive_axe") == axe_before + 1,
		"Ground-harvested stones are consumed by the existing primitive axe recipe")
	await _key(KEY_K)
	_check(not _crafting.is_open(), "K closes the crafting panel after the ground recipes")


func _check_classic_pickup_priority() -> void:
	await _toggle_view()
	_check(_presentation.get_camera_view() == FpsPresentation.CameraView.THIRD_PERSON,
		"F2 toggles the view used for the pickup-priority check")
	var zero_before := _ground_zero_count()
	var branch_before := _count("primitive_branch")
	var picked := await _pickup_classic_drop("primitive_branch")
	_check(picked and _count("primitive_branch") == branch_before + 1,
		"Classic branch pickup still succeeds in third person with the remapped key")
	_check(_ground_zero_count() == zero_before,
		"Ground harvesting never steals the classic pickup press")
	await _toggle_view()


func _check_workbench_priority() -> void:
	_check(_insert_item("primitive_bench"), "The workbench priority check has a real bench item in the bag")
	await _key(KEY_B)
	_check(bool(_construction.is_active()) and bool(_construction.is_radial_open()),
		"B opens construction before placing a workbench for the priority check")
	if not bool(_construction.is_radial_open()):
		return
	await _key(KEY_ENTER)
	_check(str(_construction.call("selected_profile_id")) == "workbench",
		"Enter selects the workbench profile while hands are empty")
	var pieces_before: int = _construction.state().piece_count()
	var spot := _find_placeable_ground("workbench", [])
	_check(not spot.is_empty(), "A placeable ground spot exists for the workbench priority check")
	if spot.is_empty():
		return
	await _pose_aim_camera(spot["stand"] as Vector3, spot["target"] as Vector3)
	_click()
	for frame in range(6):
		await physics_frame
	_check(_construction.state().piece_count() == pieces_before + 1 and _count("primitive_bench") == 0,
		"A real click places the workbench for the priority check")
	if _construction.state().piece_count() != pieces_before + 1:
		return
	var pieces: Array = _construction.state().pieces()
	var bench_uid := int((pieces[pieces.size() - 1] as Dictionary)["uid"])
	var body := _construction.world().piece_node(bench_uid) as StaticBody3D
	_check(await _aim_piece(body), "The placed workbench body can be aimed at")
	var zero_before := _ground_zero_count()
	await _key(KEY_FORCE)
	await physics_frame
	_check(_crafting.is_open(), "F on the aimed workbench opens crafting instead of harvesting ground stock")
	_check(_ground_zero_count() == zero_before, "The workbench priority press consumes no ground resource")
	if _crafting.is_open():
		await _key(KEY_K)


func _check_merchant_priority() -> void:
	var merchant_position := _merchant.global_position
	var stand := Vector3(merchant_position.x - 1.8, merchant_position.y + 0.15, merchant_position.z)
	_player.rotation.y = 0.0
	await _pose_aim_camera(stand, merchant_position + Vector3.UP * 1.1)
	_check(bool(_merchant.can_interact()), "The Refuge merchant is aimed for the priority check")
	if not bool(_merchant.can_interact()):
		return
	var zero_before := _ground_zero_count()
	await _key(KEY_FORCE)
	await physics_frame
	_check(bool(_merchant.is_shop_open()), "F on the aimed merchant opens the shop before any ground harvest")
	_check(_ground_zero_count() == zero_before, "The merchant priority press consumes no ground resource")
	if bool(_merchant.is_shop_open()):
		await _key(KEY_ESCAPE)
	_check(not bool(_merchant.is_shop_open()) and _local.is_captured(), "Escape closes the merchant shop and restores controls")


func _check_foundation_cover() -> void:
	# Use the placed workbench as an occupied piece; foundation logic stays real.
	if await _equipped_hammer():
		_check(true, "A crafted-ready hammer is bound and equipped for the foundation check")
	else:
		_check(false, "The hammer is equipped for the foundation check")
		return
	var pair := _find_ground_pair_for_foundation()
	_check(not pair.is_empty(), "Two intact ground instances fit under one foundation footprint")
	if pair.is_empty():
		return
	var first: Dictionary = pair["first"]
	var second: Dictionary = pair["second"]
	var spot: Dictionary = pair["spot"]
	# Harvest the first instance with a real F press.
	var harvested := await _collect_instance(first)
	_check(harvested and _instance_is_harvested(first), "The first instance is harvested before the foundation is built")
	_check(not _instance_is_harvested(second) and not bool(second["hidden"]),
		"The second ground instance stays intact before the foundation is built")
	var wood_before := _count("lab_wood")
	var pieces_before: int = _construction.state().piece_count()
	await _pose_aim_camera(spot["stand"] as Vector3, spot["target"] as Vector3)
	await _key(KEY_B)
	if not bool(_construction.is_radial_open()):
		_check(false, "The foundation radial opens before placement")
		return
	await _key(KEY_ENTER)
	_check(str(_construction.call("selected_profile_id")) == "foundation",
		"The hammer radial selects the foundation for the cover check")
	for frame in range(8):
		await physics_frame
	_click()
	for frame in range(8):
		await physics_frame
		await process_frame
	_check(_construction.state().piece_count() == pieces_before + 1 and _count("lab_wood") == wood_before - 4,
		"A real click places the foundation covering both ground instances")
	if _construction.state().piece_count() != pieces_before + 1:
		return
	var pieces: Array = _construction.state().pieces()
	var piece: Dictionary = pieces[pieces.size() - 1]
	var uid := int(piece["uid"])
	var footprint := _footprint_of_piece(piece)
	_check(_inside_footprint(first, footprint) and _inside_footprint(second, footprint),
		"The placed foundation footprint really covers both ground instances")
	await process_frame
	await process_frame
	await physics_frame
	_check(_hidden(first) and _hidden(second), "The foundation cover hides both covered ground instances")
	_check(_instance_is_harvested(first) and not _instance_is_harvested(second),
		"The harvested instance stays gone while the intact instance is only hidden under the cover")
	var body := _construction.world().piece_node(uid) as StaticBody3D
	_check(await _aim_piece(body), "The placed foundation can be aimed at for a real dismantle click")
	_click(MOUSE_BUTTON_RIGHT)
	for frame in range(8):
		await physics_frame
		await process_frame
	_check(not _construction.state().contains(uid) and _count("lab_wood") == wood_before,
		"A real right click dismantles the foundation and refunds its wood")
	await _key(KEY_X)
	_check(not bool(_construction.is_active()), "X exits placement mode after dismantling the foundation")
	_check(not _hidden(first) and not _hidden(second), "Dismantling removes both cover flags")
	_check(_instance_is_harvested(first) and not _instance_is_harvested(second),
		"Only the intact ground instance returns after dismantling; the harvested one does not resurrect")
	var bag_before := _bag_weight()
	if not _instance_is_harvested(second):
		var collected := await _collect_instance(second)
		_check(collected and _bag_weight() > bag_before and _instance_is_harvested(second),
			"The restored intact instance can still be harvested after dismantling")
	_check(_instance_is_harvested(first), "The previously harvested instance remains unavailable after the restored one is taken")


func _check_full_bag_refusal() -> void:
	var max_weight: int = _bag.max_weight_grams()
	var guard := 0
	while _bag.weight_grams() + 1000 <= max_weight and guard < 60:
		_next_grant_id += 1
		if _bag.grant_resource_unit("lab_stone", _next_grant_id) != InventoryContainer.Result.ACCEPTED:
			break
		guard += 1
	guard = 0
	while _bag.weight_grams() + 40 <= max_weight and guard < 60:
		_next_grant_id += 1
		if _bag.grant_resource_unit("primitive_fiber", _next_grant_id) != InventoryContainer.Result.ACCEPTED:
			break
		guard += 1
	_check(max_weight - _bag.weight_grams() >= 0 and max_weight - _bag.weight_grams() < 40,
		"The bag is filled within one fiber of its 20 kg limit for the refusal check (%d/%d g)" % [_bag.weight_grams(), max_weight])
	for item: Dictionary in [{"layer": "Vs01GroundCover", "id": "primitive_fiber", "label": "Ortie"},
			{"layer": "Vs01Rocks", "id": "lab_stone", "label": "Galet"}]:
		var target := await _find_aimed_instance(str(item["layer"]), str(item["id"]), str(item["label"]), [])
		_check(not target.is_empty(), "An intact %s remains aimed while the bag is full" % str(item["label"]))
		if target.is_empty():
			continue
		var count_before := _count(str(item["id"]))
		var weight_before := _bag.weight_grams()
		var zero_before := _ground_zero_count()
		await _key(KEY_FORCE)
		await physics_frame
		var prompt := _lab.get_node("Hud/DepositPrompt") as Label
		var status := _lab.get_node("Hud/Status") as Label
		_check(_count(str(item["id"])) == count_before and _bag.weight_grams() == weight_before
			and _ground_zero_count() == zero_before and not _instance_is_harvested(target),
			"Full bag refuses the aimed %s harvest" % str(item["label"]))
		_check(status.text.contains("Ramassage impossible") and prompt.text.begins_with(str(item["label"])),
			"Full bag reports the refusal and keeps the %s prompt visible" % str(item["label"]))


# --- Ground instance helpers -------------------------------------------------

func _ground_instances(layer_name: String, item_id: String, skip: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var layer := _lab.get_node_or_null(layer_name)
	if layer == null:
		return result
	for child: Node in layer.get_children():
		var field := child as MultiMeshInstance3D
		if field == null or str(field.get_meta("ground_item", "")) != item_id:
			continue
		var poses: Array = field.get_meta("cover_local")
		var hidden: PackedByteArray = field.get_meta("cover_hidden")
		for index in poses.size():
			var key := "%d:%d" % [field.get_instance_id(), index]
			if key in skip:
				continue
			var pose: Transform3D = poses[index]
			if pose.basis.x.is_zero_approx() or (index < hidden.size() and hidden[index]):
				continue
			var box: AABB = (field.global_transform * pose) * field.multimesh.mesh.get_aabb()
			var center := box.get_center()
			result.append({"field": field, "index": index, "key": key, "item": item_id,
				"point": center, "flat": Vector2(center.x, center.z),
				"hidden": false})
	return result


func _all_intact_ground() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	result.append_array(_ground_instances("Vs01GroundCover", "primitive_fiber", []))
	result.append_array(_ground_instances("Vs01Rocks", "lab_stone", []))
	return result


func _label_for_item(item_id: String) -> String:
	return "Ortie" if item_id == "primitive_fiber" else "Galet"


func _aim_at_point(point: Vector3, prompt_label: String, verb: String,
		expected: Dictionary = {}) -> Dictionary:
	var directions: Array[Vector3] = [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0),
		Vector3(-1, 0, 0), Vector3(0.707, 0, 0.707), Vector3(-0.707, 0, 0.707),
		Vector3(0.707, 0, -0.707), Vector3(-0.707, 0, -0.707)]
	var prompt := _lab.get_node("Hud/DepositPrompt") as Label
	for distance: float in [1.15, 1.35, 0.95, 1.55]:
		for direction: Vector3 in directions:
			var stand := _ground_point(point.x + direction.x * distance, point.z + direction.z * distance)
			await _pose_aim_camera(stand, point)
			await physics_frame
			if not (prompt.text.begins_with(prompt_label) and prompt.text.contains(verb) \
					and prompt.text.contains("F")):
				continue
			if not expected.is_empty():
				var current: Variant = _survival.call("_ground_target")
				if not current is Dictionary or (current as Dictionary).is_empty():
					continue
				if (current as Dictionary).get("field") != expected["field"] \
						or int((current as Dictionary).get("index", -1)) != int(expected["index"]):
					continue
			return {"point": point, "stand": stand, "prompt": prompt.text}
	return {}


func _find_aimed_instance(layer_name: String, item_id: String, prompt_label: String, skip: Array) -> Dictionary:
	var verb := "cueillir" if item_id == "primitive_fiber" else "ramasser"
	var instances := _ground_instances(layer_name, item_id, skip)
	instances.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
		return (first["point"] as Vector3).distance_squared_to(_origin) < (second["point"] as Vector3).distance_squared_to(_origin))
	for instance: Dictionary in instances:
		var aim := await _aim_at_point(instance["point"] as Vector3, prompt_label, verb, instance)
		if not aim.is_empty():
			instance["stand"] = aim["stand"]
			instance["prompt"] = aim["prompt"]
			return instance
	return {}


func _collect_from_ground(layer_name: String, item_id: String, prompt_label: String, verb: String) -> Dictionary:
	var target := await _find_aimed_instance(layer_name, item_id, prompt_label, [])
	if target.is_empty():
		return {}
	var count_before := _count(item_id)
	await _key(KEY_FORCE)
	await physics_frame
	if _count(item_id) != count_before + 1 or not _instance_is_harvested(target):
		return {}
	return target


func _collect_instance(target: Dictionary) -> bool:
	var prompt_label := _label_for_item(str(target["item"]))
	var verb := "cueillir" if str(target["item"]) == "primitive_fiber" else "ramasser"
	var aim := await _aim_at_point(target["point"] as Vector3, prompt_label, verb, target)
	if aim.is_empty():
		return false
	var before := _count(str(target["item"]))
	await _key(KEY_FORCE)
	await physics_frame
	return _count(str(target["item"])) == before + 1 and _instance_is_harvested(target)


func _instance_is_harvested(target: Dictionary) -> bool:
	var field: MultiMeshInstance3D = target["field"]
	var poses: Array = field.get_meta("cover_local")
	return (poses[int(target["index"])] as Transform3D).basis.x.is_zero_approx()


func _hidden(target: Dictionary) -> bool:
	var field: MultiMeshInstance3D = target["field"]
	var hidden: PackedByteArray = field.get_meta("cover_hidden")
	return int(target["index"]) < hidden.size() and hidden[int(target["index"])] == 1


func _ground_zero_count() -> int:
	var total := 0
	for layer_name: String in ["Vs01GroundCover", "Vs01Rocks"]:
		for child: Node in _lab.get_node(layer_name).get_children():
			var field := child as MultiMeshInstance3D
			if field == null or not field.has_meta("ground_item"):
				continue
			for pose: Transform3D in (field.get_meta("cover_local") as Array):
				if pose.basis.x.is_zero_approx():
					total += 1
	return total


func _bag_weight() -> int:
	return _bag.weight_grams()


# --- Classic drop / workbench / foundation helpers ---------------------------

func _pickup_classic_drop(item_id: String) -> bool:
	for raw_id: Variant in _world.drop_ids():
		var drop_id := int(raw_id)
		var snapshot := _world.drop_snapshot(drop_id)
		var stack: Dictionary = snapshot.get("stack", {})
		if str(stack.get("item_id", "")) != item_id:
			continue
		var center: Vector3 = snapshot["position"]
		for direction: Vector3 in [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
			for distance: float in [1.15, 1.45, 0.85, 1.75]:
				var stand := _ground_point(center.x + direction.x * distance, center.z + direction.z * distance)
				await _pose_aim_camera(stand, center + Vector3.UP * 0.05)
				await physics_frame
				if _world.aimed_drop_id() != drop_id:
					continue
				var before := _count(item_id)
				await _key(KEY_FORCE)
				await physics_frame
				await physics_frame
				if _count(item_id) == before + 1 and not _world.drop_ids().has(drop_id):
					return true
	return false


func _insert_item(item_id: String) -> bool:
	var slot := _bag.first_free_slot()
	if slot < 0 or _bag.insert(slot, _next_grant_id, item_id, 1) != InventoryContainer.Result.ACCEPTED:
		return false
	_next_grant_id += 1
	return true


func _equipped_hammer() -> bool:
	if not _insert_item("primitive_hammer"):
		return false
	_grant("lab_wood", 4)
	var bag_index := -1
	for index in range(_bag.capacity()):
		var stack := _bag.slot(index)
		if not stack.is_empty() and str(stack["item_id"]) == "primitive_hammer":
			bag_index = index
			break
	if bag_index < 0:
		return false
	var payload: Dictionary = _overlay.call("_payload", false, bag_index)
	if payload.is_empty() or not bool(_overlay.call("_drop", true, _foundation_slot(), payload, false)):
		return false
	await _key(KEY_1 + _foundation_slot())
	return str(_equipment.active_tool().get("item_id", "")) == "primitive_hammer"


func _foundation_slot() -> int:
	return 6


func _ground_height(x: float, z: float) -> float:
	var data: Object = _lab.get_node("Terrain3D").get("data")
	return float(data.call("get_height", Vector3(x, 0.0, z)))


func _find_ground_pair_for_foundation() -> Dictionary:
	var profile: Dictionary = _construction.catalog().profile("foundation")
	var size: Vector3 = ConstructionPieceFactory.profile_size(profile)
	var instances := _all_intact_ground()
	instances.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
		return (first["point"] as Vector3).distance_squared_to(_origin) < (second["point"] as Vector3).distance_squared_to(_origin))
	var half := Vector2(size.x * 0.5 + 0.18, size.z * 0.5 + 0.18)
	var candidates: Array[Dictionary] = []
	for first_index in instances.size():
		var first: Dictionary = instances[first_index]
		var a: Vector3 = first["point"]
		for second_index in range(first_index + 1, instances.size()):
			var second: Dictionary = instances[second_index]
			var b: Vector3 = second["point"]
			if absf(a.x - b.x) > size.x * 0.92 or absf(a.z - b.z) > size.z * 0.92:
				continue
			var spread := Vector2(a.x - b.x, a.z - b.z).length()
			candidates.append({"first": first, "second": second, "spread": spread,
				"mid": Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5)})
	candidates.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		return float(left["spread"]) < float(right["spread"]))
	var tested := 0
	for candidate: Dictionary in candidates:
		if tested >= 80:
			break
		var first: Dictionary = candidate["first"]
		var second: Dictionary = candidate["second"]
		var a: Vector3 = first["point"]
		var b: Vector3 = second["point"]
		var cx_min := maxf(a.x, b.x) - half.x
		var cx_max := minf(a.x, b.x) + half.x
		var cz_min := maxf(a.z, b.z) - half.y
		var cz_max := minf(a.z, b.z) + half.y
		if cx_min > cx_max or cz_min > cz_max:
			continue
		var centers: Array[Vector2] = []
		for ix in 3:
			for iz in 3:
				centers.append(Vector2(lerpf(cx_min, cx_max, float(ix) * 0.5), lerpf(cz_min, cz_max, float(iz) * 0.5)))
		centers.append(candidate["mid"] as Vector2)
		tested += 1
		var spot := _find_placeable_ground("foundation", centers)
		if spot.is_empty():
			continue
		var footprint := _footprint_for(spot["center"] as Vector2, size)
		if _inside_footprint(first, footprint) and _inside_footprint(second, footprint):
			return {"first": first, "second": second, "spot": spot}
	return {}


func _footprint_for(center: Vector2, size: Vector3) -> Dictionary:
	return {"center": center, "axis_x": Vector2(1, 0), "axis_z": Vector2(0, 1),
		"half": Vector2(size.x * 0.5 + 0.22, size.z * 0.5 + 0.22)}


func _footprint_of_piece(piece: Dictionary) -> Dictionary:
	var profile: Dictionary = _construction.catalog().profile(str(piece.get("profile_id", "")))
	var size: Vector3 = ConstructionPieceFactory.profile_size(profile)
	var pose: Transform3D = piece["transform"]
	var axis_x := Vector3(pose.basis.x.x, 0.0, pose.basis.x.z).normalized()
	var axis_z := Vector3(pose.basis.z.x, 0.0, pose.basis.z.z).normalized()
	return {"center": Vector2(pose.origin.x, pose.origin.z),
		"axis_x": Vector2(axis_x.x, axis_x.z), "axis_z": Vector2(axis_z.x, axis_z.z),
		"half": Vector2(size.x * 0.5 + 0.22, size.z * 0.5 + 0.22)}


func _inside_footprint(instance: Dictionary, footprint: Dictionary) -> bool:
	var point: Vector2 = instance["flat"]
	var offset: Vector2 = point - (footprint["center"] as Vector2)
	var half: Vector2 = footprint["half"]
	return absf(offset.dot(footprint["axis_x"])) <= half.x and absf(offset.dot(footprint["axis_z"])) <= half.y


func _find_placeable_ground(profile_id: String, preferred: Array[Vector2]) -> Dictionary:
	var profile: Dictionary = _construction.catalog().profile(profile_id)
	var size: Vector3 = ConstructionPieceFactory.profile_size(profile)
	var centers: Array[Vector2] = []
	for point: Vector2 in preferred:
		centers.append(point)
	if preferred.is_empty():
		var origin_flat := Vector2(_origin.x, _origin.z)
		for radius in range(0, 11, 1):
			var count := 1 if radius == 0 else 16
			for index in range(count):
				var angle := TAU * float(index) / float(count)
				centers.append(origin_flat + Vector2(cos(angle), sin(angle)) * float(radius))
	var preferred_mode := not preferred.is_empty()
	for center: Vector2 in centers:
		if not preferred_mode and center.distance_to(Vector2(_origin.x, _origin.z)) < 1.8:
			continue
		var ground := _ground_point(center.x, center.y)
		var highest := -INF
		var lowest := INF
		for ix in range(4):
			for iz in range(4):
				var sample_x := center.x + (float(ix) / 3.0 - 0.5) * size.x
				var sample_z := center.y + (float(iz) / 3.0 - 0.5) * size.z
				var height := _ground_height(sample_x, sample_z)
				highest = maxf(highest, height)
				lowest = minf(lowest, height)
		if highest - lowest > 0.26:
			continue
		var candidate := Transform3D(Basis.IDENTITY, Vector3(center.x, highest + 0.012, center.y))
		if not _construction.world().placement_block_reason(profile, candidate).is_empty():
			continue
		for direction: Vector2 in [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0)]:
			var stand := _ground_point(center.x + direction.x * 2.3, center.y + direction.y * 2.3)
			var eye := stand + Vector3.UP * 1.68
			var target := Vector3(center.x, ground.y, center.y)
			var to_target := target - eye
			if to_target.length() > 3.55:
				continue
			var hit := _construction.world().raycast(eye, to_target.normalized(), to_target.length() + 0.2,
				[_player.get_rid()])
			if bool(hit.get("valid", false)) and float(hit.get("distance", 0.0)) < to_target.length() - 0.2:
				continue
			return {"stand": stand, "target": target, "center": center}
	return {}


func _aim_piece(body: StaticBody3D) -> bool:
	if body == null:
		return false
	for direction: Vector3 in [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)]:
		var stand := _ground_point(body.global_position.x + direction.x * 1.8,
			body.global_position.z + direction.z * 1.8)
		await _pose_aim_camera(stand, body.global_position + Vector3.UP * 0.25)
		var exclude: Array[RID] = [_player.get_rid()]
		var camera := _active_camera()
		var hit: Dictionary = _construction.world().raycast(
			camera.global_position, -camera.global_basis.z, 4.0, exclude)
		if str(hit.get("surface", "")) == "piece" and bool(_construction.state().contains(int(hit.get("piece_uid", 0)))):
			return true
	return false


func _finish() -> void:
	InputBindings.apply_custom(_remap_defaults)
	if current_scene != null:
		current_scene.free()
		await process_frame
	print("VS01 ground recipe: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
