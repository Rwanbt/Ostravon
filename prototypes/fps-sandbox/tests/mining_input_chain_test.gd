extends SceneTree

# End-to-end input chain: real key and mouse events drive the lab, both
# minerals, both camera views. Stone needs one click per cell, iron three, and
# the recovered fragment keeps its physical identity through a drop round trip.

const ResourceNode = preload("res://labs/harvesting_lab/resource_node.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")
const PhysicalResource = preload("res://systems/inventory/physical_resource_body.gd")

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(120.0).timeout.connect(func() -> void: quit(1))
	change_scene_to_file("res://labs/harvesting_lab/mining_lab.tscn")
	await scene_changed
	await _frames(3)
	var lab := current_scene
	var player := lab.get_node("Player") as FpsController
	var local := player.get_node("LocalInput") as LocalFpsInput
	var inventory := lab.get_node("MiningInventory")
	var bag: Bag = inventory.inventory_bag()
	var world := lab.get_node("MiningFragments") as WorldItemField
	var view := lab.get("_view") as Node3D
	var weapon := player.get_node("GunplayWeapon") as GunplayWeapon
	local.set_capture(true)
	_key(KEY_1)
	await _frames(2)
	_check(weapon.equipped, "1 equips the test firearm")
	_key(KEY_6)
	await _frames(2)
	_check(inventory.tool_equipment().matches_tool("lab_pickaxe") and not weapon.equipped
		and view.is_visible_in_tree(), "6 visibly equips the pickaxe and stows the firearm")
	_key(KEY_0)
	await _frames(2)
	_check(not view.visible and not weapon.equipped, "0 holsters the pickaxe")
	_key(KEY_6)
	await _frames(2)
	# Stone, first and third person: one click detaches one cell.
	var stone := lab.get_node("Resources").get_child(0) as ResourceNode
	player.global_position = stone.global_position + Vector3(0, 0.05, 2.0)
	player.rotation.y = 0.0
	player.get_node("ViewPivot").rotation.x = -0.28
	await _frames(8)
	if not player.first_person_camera.current:
		_view_key()
		await _frames(18)
	_check(player.first_person_camera.current, "First-person camera active")
	await _strike_once(stone, view, "first person")
	_view_key()
	await _frames(30)
	_check(not player.first_person_camera.current, "Third-person camera active after view shortcut")
	await _strike_once(stone, view, "third person")
	if not player.first_person_camera.current:
		_view_key()
		await _frames(18)
	await _wait_for_item(world, "lab_stone", 2)
	var stone_pickup := await _pickup_fragment(world, bag, player, "lab_stone", 1000)
	await _roundtrip(world, bag, "lab_stone", stone_pickup)
	# Iron, first person then third person: three clicks on the same cell.
	var iron := lab.get_node("Resources").get_child(2) as ResourceNode
	await _mine_iron(iron, lab, world, player, view, "Cell_18", "first person")
	_view_key()
	await _frames(30)
	_check(not player.first_person_camera.current, "Third-person camera active for iron")
	await _mine_iron(iron, lab, world, player, view, "Cell_19", "third person")
	if not player.first_person_camera.current:
		_view_key()
		await _frames(18)
	await _wait_for_item(world, "lab_iron_ore", 2)
	var first_iron := await _pickup_fragment(world, bag, player, "lab_iron_ore", 750)
	await _wait_for_item(world, "lab_iron_ore", 1)
	var second_iron := await _pickup_fragment(world, bag, player, "lab_iron_ore", 750)
	_check(_total_quantity(bag, "lab_iron_ore") == 2
		and _stack_count(bag, "lab_iron_ore") == 1,
		"Both iron fragments stack automatically in one slot")
	if not first_iron.is_empty() and not second_iron.is_empty():
		_check(int(second_iron["instance_id"]) == int(first_iron["instance_id"]),
			"The second iron merge keeps the first instance")
		first_iron["weight"] = second_iron["weight"]
		first_iron["quantity"] = second_iron["quantity"]
		await _roundtrip(world, bag, "lab_iron_ore", first_iron)
	_key(KEY_TAB)
	await _frames(3)
	var overlay := inventory.get("_overlay") as Control
	_check(overlay.visible and not local.is_captured(), "Tab opens the live inventory")
	_key(KEY_TAB)
	await _frames(3)
	_check(not overlay.visible and local.is_captured(), "Tab resumes play")
	# Targeting: a real click on the residual base or into empty air must not
	# damage a cell, in first and third person.
	await _check_targeting(lab, world, player, stone, iron)
	# Let Godot process the stopped audio players before quitting the engine.
	unload_current_scene()
	await process_frame
	await process_frame
	print("Mining input chain: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_targeting(lab: Node, world: WorldItemField, player: FpsController,
		stone: ResourceNode, iron: ResourceNode) -> void:
	if not player.first_person_camera.current:
		_view_key()
		await _frames(18)
	await _expect_base_inert(lab, world, player, stone, "stone in first person")
	await _expect_base_inert(lab, world, player, iron, "iron in first person")
	await _expect_air_inert(lab, world, player, iron, "first person")
	_view_key()
	await _frames(30)
	_check(not player.first_person_camera.current,
		"Third-person camera active for targeting")
	await _expect_base_inert(lab, world, player, stone, "stone in third person")
	await _expect_base_inert(lab, world, player, iron, "iron in third person")
	await _expect_air_inert(lab, world, player, iron, "third person")
	_view_key()
	await _frames(18)


# Aim from the real sight origin at the residual base, then click for real.
func _expect_base_inert(lab: Node, world: WorldItemField, player: FpsController,
		node: ResourceNode, perspective: String) -> void:
	var base := node.find_child("Base", true, false) as MeshInstance3D
	if base == null:
		_check(false, "Residual base present " + perspective)
		return
	var box: AABB = base.global_transform * base.get_aabb()
	var shapes: Dictionary = node.get("_shape_cells")
	var point := await _base_aim(lab, world, player, node, box, shapes)
	if not point.is_finite():
		_check(false, "Residual base aimable " + perspective)
		return
	var probe: Dictionary = lab.call("_deposit_hit")
	_check(probe.get("collider") == node
		and not shapes.has(int(probe.get("shape", -1))),
		"The residual base is aimed " + perspective)
	var reserve := node.deposit.remaining()
	var visible := node.fragments_visible()
	var damage := _damage_total(node)
	_click()
	await _frames(45)
	_check(node.deposit.remaining() == reserve and node.fragments_visible() == visible
		and _damage_total(node) == damage,
		"A residual-base strike damages no cell " + perspective)


# Search the exposed faces of the base for a real sight line: the third-person
# camera sometimes overflies the front edge and hits the cells instead.
func _base_aim(lab: Node, world: WorldItemField, player: FpsController,
		node: ResourceNode, box: AABB, shapes: Dictionary) -> Vector3:
	var first_person := player.first_person_camera.current
	var lateral := 0.0 if first_person else 0.55
	var forward := 1.1 if first_person else 1.4
	var xs: Array[float] = [box.get_center().x, box.position.x + 0.08, box.end.x - 0.08]
	var zs: Array[float] = [box.end.z - 0.08, box.get_center().z]
	var ys: Array[float] = [box.end.y - 0.01, box.end.y - 0.04]
	for x: float in xs:
		for z: float in zs:
			for y: float in ys:
				var point := Vector3(x, y, z)
				await _aim_point(world, player, point, lateral, forward, first_person)
				var probe: Dictionary = lab.call("_deposit_hit")
				if probe.get("collider") == node \
						and not shapes.has(int(probe.get("shape", -1))):
					return point
	return Vector3.INF


# Aim well above the deposit, where no collision or cell exists, then click.
func _expect_air_inert(lab: Node, world: WorldItemField, player: FpsController,
		node: ResourceNode, perspective: String) -> void:
	var first_person := player.first_person_camera.current
	var lateral := 0.0 if first_person else 0.55
	var origin_at := node.global_position + Vector3(0, 0, 2.0)
	await _aim_point(world, player, origin_at, lateral, 0.0, first_person)
	var target := node.global_position + Vector3(0, 6.0, 0)
	for iteration in range(4):
		var sight: Dictionary = world.aim_sight()
		var origin: Vector3 = sight.get("origin", player.first_person_camera.global_position)
		var horizontal := Vector2(target.x - origin.x, target.z - origin.z).length()
		var down := atan2(origin.y - target.y, horizontal)
		var pivot := -down if first_person else -(down - deg_to_rad(11.0))
		player.get_node("ViewPivot").rotation.x = pivot
		await _frames(3)
	var probe: Dictionary = lab.call("_deposit_hit")
	_check(probe.is_empty(), "Empty air is not a target " + perspective)
	var reserve := node.deposit.remaining()
	var damage := _damage_total(node)
	_click()
	await _frames(45)
	_check(node.deposit.remaining() == reserve and _damage_total(node) == damage,
		"A strike in empty air damages nothing " + perspective)


func _damage_total(node: ResourceNode) -> int:
	var total := 0
	var damage: Dictionary = node.get("_damage")
	for value: Variant in damage.values():
		total += int(value)
	return total


# One real left click: the windup precedes impact, which detaches one cell.
func _strike_once(node: ResourceNode, view: Node3D, perspective: String) -> void:
	_check(view.is_visible_in_tree(), "Pickaxe is presented in " + perspective)
	var remaining := node.deposit.remaining()
	_click()
	await _frames(3)
	_check(node.deposit.remaining() == remaining, "Windup precedes impact in " + perspective)
	await _frames(40)
	_check(node.deposit.remaining() < remaining, "Left click destroys a cell in " + perspective)


# Three real left clicks on an exposed iron cell: the first two land without
# detaching anything, the third detaches exactly one cell.
func _mine_iron(iron: ResourceNode, lab: Node, world: WorldItemField,
		player: FpsController, view: Node3D, cell_name: String,
		perspective: String) -> void:
	_check(view.is_visible_in_tree(), "Pickaxe is presented in " + perspective)
	var target := _cell_centre(iron, cell_name)
	var first_person := player.first_person_camera.current
	# Lateral shoulder offset: the ray leaves the character at the shoulder, not
	# at the eye, so stand that much aside to put the ray on the cell.
	var lateral := 0.0 if first_person else 0.55
	# Reach is measured from the first-person eye: the shoulder shift moves the
	# eye sideways, so stand a little closer to keep the cell inside 2.5 m.
	var forward := 2.0 if first_person else 1.6
	await _aim_point(world, player, target, lateral, forward, first_person)
	var probe: Dictionary = lab.call("_deposit_hit")
	var shapes: Dictionary = iron.get("_shape_cells")
	var shape := int(probe.get("shape", -1))
	if probe.get("collider") != iron or not shapes.has(shape):
		_check(false, "An iron cell is the real " + perspective + " target")
		return
	_check(true, "An iron cell is the real " + perspective + " target")
	var start := iron.deposit.remaining()
	for click in range(iron.strikes_per_cell):
		_click()
		await _frames(3)
		if click < iron.strikes_per_cell - 1:
			_check(iron.deposit.remaining() == start,
				"Iron resists click %d in %s" % [click + 1, perspective])
		await _frames(42)
		if click < iron.strikes_per_cell - 1:
			_check(int(iron.cell_state(probe["position"], shape)["progress"]) == click + 1,
				"Click %d damages the aimed cell in %s" % [click + 1, perspective])
	_check(iron.deposit.remaining() == start - 1,
		"Three clicks detach the iron cell in " + perspective)


# Place the character and settle the pitch on a point using the real sight
# origin. The third-person spring arm moves as the pivot rotates, so one pass is
# not enough; the extra 11 degree camera tilt is compensated here.
func _aim_point(world: WorldItemField, player: FpsController, point: Vector3,
		lateral: float, forward: float, first_person: bool) -> void:
	player.global_position = Vector3(point.x - lateral, 0.05, point.z + forward)
	player.rotation.y = 0.0
	player.get_node("ViewPivot").rotation.x = 0.0
	await _frames(6)
	for iteration in range(5):
		var sight: Dictionary = world.aim_sight()
		var origin: Vector3 = sight.get("origin", player.first_person_camera.global_position)
		var horizontal := Vector2(point.x - origin.x, point.z - origin.z).length()
		var down := atan2(origin.y - point.y, horizontal)
		var pivot := -down if first_person else -(down - deg_to_rad(11.0))
		player.get_node("ViewPivot").rotation.x = pivot
		await _frames(3)


# Real E pickup of one aimed drop. The fragment keeps its authored size and
# collision, and a second E cannot credit it again.
func _pickup_fragment(world: WorldItemField, bag: Bag, player: FpsController,
		item_id: String, grams: int) -> Dictionary:
	var target_id := _find_drop(world, item_id)
	_check(target_id != 0, "A %s fragment waits on the ground" % item_id)
	if target_id == 0:
		return {}
	var position: Vector3 = world.drop_snapshot(target_id)["position"]
	player.global_position = position + Vector3(0, 0.04, 1.15)
	player.rotation.y = 0.0
	await _frames(5)
	var eye := player.first_person_camera.global_position
	player.get_node("ViewPivot").rotation.x = atan2(position.y - eye.y, 1.15)
	await _frames(4)
	# A second fragment can occlude the target. Track the actual hit before E,
	# so the stale-ID probe can never collect the other fragment itself.
	var drop_id := world.aimed_drop_id()
	var snapshot := world.drop_snapshot(drop_id)
	var stack_at_hit: Dictionary = snapshot.get("stack", {})
	var correct_item: bool = stack_at_hit.get("item_id", "") == item_id
	_check(correct_item, "The pickup sight targets %s" % item_id)
	if not correct_item:
		return {}
	position = snapshot["position"]
	var extracted := world.get("_bodies")[drop_id] as PhysicalResource
	var dimensions := extracted.bounds
	var collision := _collision(extracted)
	var before := bag.weight_grams()
	_key(KEY_E)
	await _frames(4)
	_check(world.drop_snapshot(drop_id).is_empty() and bag.weight_grams() == before + grams,
		"E credits exactly %d g of %s" % [grams, item_id])
	_check(not world.request_pickup(bag, drop_id) and bag.weight_grams() == before + grams,
		"A stale fragment ID cannot credit the bag twice")
	# A second press on the original sight line can legitimately pick up a
	# different fragment as nearby bodies settle. Isolate the empty-sight
	# input check from the stale-ID transaction check above.
	player.get_node("ViewPivot").rotation.x = deg_to_rad(80.0)
	await _frames(4)
	_check(world.aimed_drop_id() == 0, "Retry sight contains no other fragment")
	var remaining_ids := world.drop_ids()
	_key(KEY_E)
	await _frames(4)
	_check(bag.weight_grams() == before + grams and world.drop_ids() == remaining_ids,
		"E cannot credit the same fragment twice")
	var stack := _find_stack(bag, item_id)
	_check(not stack.is_empty(), "The %s pickup appears in the bag" % item_id)
	return {
		"instance_id": int(stack.get("instance_id", 0)),
		"dimensions": dimensions,
		"collision": collision,
		"weight": bag.weight_grams(),
		"quantity": _total_quantity(bag, item_id),
		"position": position,
	}


# Drop and re-pick the same instance three times: size, collision transform,
# layers and total weight must survive the round trip unchanged.
func _roundtrip(world: WorldItemField, bag: Bag, item_id: String,
		pickup: Dictionary) -> void:
	if pickup.is_empty():
		return
	for cycle in range(3):
		var redeposit := world.request_drop(bag, int(pickup["instance_id"]),
			(pickup["position"] as Vector3) + Vector3(3, 0.5, 0))
		_check(redeposit > 0, "The %s stack can be dropped" % item_id)
		if redeposit <= 0:
			return
		var body := world.get("_bodies")[redeposit] as PhysicalResource
		_check(body != null and body.bounds == pickup["dimensions"]
			and _collision(body) == pickup["collision"]
			and body.scale == Vector3.ONE
			and body.collision_layer == PhysicalResource.RESOURCE_LAYER
			and body.collision_mask == PhysicalResource.WORLD_LAYER | PhysicalResource.RESOURCE_LAYER,
			"Redeposit preserves %s size and collision" % item_id)
		_check(world.request_pickup(bag, redeposit) and bag.weight_grams() == int(pickup["weight"])
			and _total_quantity(bag, item_id) == int(pickup["quantity"]),
			"Round trip preserves the %s weight and quantity" % item_id)
		await _frames(2)


# Both camera passes launch a fragment. A late landing would change the drop IDs
# during the empty-sight retry even when the inventory stayed unchanged.
func _wait_for_item(world: WorldItemField, item_id: String, count: int) -> void:
	for frame in range(900):
		var found := 0
		for drop_id in world.drop_ids():
			var stack: Dictionary = world.drop_snapshot(drop_id).get("stack", {})
			if str(stack.get("item_id", "")) == item_id:
				found += 1
		if found >= count:
			return
		await physics_frame
	_check(false, "Timed out waiting for %d settled %s drops" % [count, item_id])


func _find_drop(world: WorldItemField, item_id: String) -> int:
	for drop_id in world.drop_ids():
		var stack: Dictionary = world.drop_snapshot(drop_id).get("stack", {})
		if str(stack.get("item_id", "")) == item_id:
			return drop_id
	return 0


func _find_stack(bag: Bag, item_id: String) -> Dictionary:
	for index in bag.capacity():
		var stack := bag.slot(index)
		if not stack.is_empty() and str(stack.get("item_id", "")) == item_id:
			return stack
	return {}


func _total_quantity(bag: Bag, item_id: String) -> int:
	var total := 0
	for index in bag.capacity():
		var stack := bag.slot(index)
		if not stack.is_empty() and str(stack.get("item_id", "")) == item_id:
			total += int(stack.get("quantity", 0))
	return total


func _stack_count(bag: Bag, item_id: String) -> int:
	var count := 0
	for index in bag.capacity():
		var stack := bag.slot(index)
		if not stack.is_empty() and str(stack.get("item_id", "")) == item_id:
			count += 1
	return count


func _cell_centre(node: ResourceNode, cell_name: String) -> Vector3:
	var cell := node.find_child(cell_name, true, false) as MeshInstance3D
	if cell == null:
		return node.global_position
	var box: AABB = cell.global_transform * cell.get_aabb()
	return box.get_center()


func _collision(body: PhysicalResource) -> Array:
	var result := []
	for child in body.get_children():
		if child is CollisionShape3D:
			result.append([child.transform, child.shape.get_debug_mesh().get_aabb()])
	return result


func _click() -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	Input.parse_input_event(press)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	Input.parse_input_event(release)


func _view_key() -> void:
	for binding in InputMap.action_get_events(&"toggle_character_view"):
		if binding is InputEventKey:
			_key(binding.physical_keycode if binding.physical_keycode != 0 else binding.keycode)
			return


func _key(code: Key) -> void:
	var press := InputEventKey.new()
	press.physical_keycode = code
	press.keycode = code
	press.pressed = true
	get_root().push_input(press)
	var release := InputEventKey.new()
	release.physical_keycode = code
	release.keycode = code
	get_root().push_input(release)


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
