extends SceneTree

# Extraction and resource accounting with controlled impact points.
# Player inputs and camera wiring are covered by mining_input_chain_test.

const ResourceNode = preload("res://labs/harvesting_lab/resource_node.gd")
const Bag = preload("res://systems/inventory/inventory_container.gd")

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(90.0).timeout.connect(func() -> void:
		push_error("Mining lab test timed out.")
		quit(1))
	change_scene_to_file("res://labs/harvesting_lab/mining_lab.tscn")
	await scene_changed
	await process_frame
	await process_frame
	var lab := current_scene
	_expect(int(lab.get("_equipment").call("equip", 5)) == 0, "Pickaxe equipped for controlled impacts")
	_expect(lab.get("_ready_for_input") == true, "Lab initialized")
	var nodes := _deposits(lab)
	_expect(nodes.size() == 3, "Three deposits spawned")
	if nodes.size() != 3:
		_finish()
		return
	var stone: ResourceNode = nodes[0]
	var iron: ResourceNode = nodes[2]
	var bag = lab.get("_bag")
	var initial_weight := int(bag.call("weight_grams"))
	var world = lab.get_node("MiningFragments")
	_expect(stone.strikes_per_cell == 1 and iron.strikes_per_cell == 3,
		"Resistance differs between stone and iron")
	_expect(stone.fragment_count() == 24 and iron.fragment_count() == 23, "Cell counts")
	_expect(_deposits(lab)[1].fragment_count() == 10, "The older stone deposit stays as reference")
	_expect(stone.deposit.capacity() == stone.fragment_count() \
		and iron.deposit.capacity() == iron.fragment_count(), "Reserve matches the cells")
	_expect(_blocks_player(lab, stone), "The deposit blocks the player")
	# Stone: one valid strike, one resource on the ground.
	_strike(lab, stone, _point(stone, 0.0, 1.1, 0.4))
	_expect(stone.deposit.remaining() == 23, "One unit per detached stone cell")
	_expect(stone.fragments_visible() == 23, "One cell disappears")
	_expect(await _wait_for_drops(world, 1), "The material falls and becomes a world object")
	_expect(_reachable(_drop_position(world, 0), stone), "The resource lands outside the rock")
	_expect(int(bag.call("weight_grams")) == initial_weight, "Extraction never credits the bag")
	# Iron: three strikes on the same cell, nothing before the last one.
	var first := _cell_centre(iron, "Cell_21")
	var second := _cell_centre(iron, "Cell_18")
	_strike(lab, iron, first)
	_strike(lab, iron, first)
	_expect(iron.deposit.remaining() == 23 and int(world.call("drop_count")) == 1,
		"A partially damaged iron cell produces nothing")
	# Changing impact zone keeps the damage of every cell.
	_strike(lab, iron, second)
	_expect(int(iron.cell_state(first)["progress"]) == 2,
		"Damage is kept when the player aims elsewhere")
	_expect(int(iron.cell_state(second)["progress"]) == 1,
		"Each cell owns its damage")
	_strike(lab, iron, first)
	_strike(lab, iron, second)
	_strike(lab, iron, second)
	_expect(await _wait_for_drops(world, 3), "Both iron cells fall")
	_expect(iron.deposit.remaining() == 21 and int(world.call("drop_count")) == 3,
		"One resource per detached iron cell")
	_expect(iron.fragments_visible() == 21, "Two iron cells detached")
	# Recovery is still a separate step, credited once per fragment.
	var stone_drop := _find_drop(world, "lab_stone")
	_expect(stone_drop != 0, "The stone fragment waits on the ground")
	if stone_drop == 0:
		_finish()
		return
	_expect(bool(world.call("request_pickup", bag, stone_drop)), "Recovery credits the bag")
	_expect(not world.call("request_pickup", bag, stone_drop), "A fragment is credited once")
	_expect(int(bag.call("weight_grams")) == initial_weight + 1000,
		"Exactly one stone fragment weighs")
	# Two iron fragments are credited and merge into one inventory slot.
	var iron_drops := _find_drops(world, "lab_iron_ore")
	_expect(iron_drops.size() == 2, "Two iron fragments wait on the ground")
	var iron_before := _total_quantity(bag, "lab_iron_ore")
	for drop_id: int in iron_drops:
		_expect(bool(world.call("request_pickup", bag, drop_id)), "Each iron fragment is recovered")
	_expect(int(bag.call("weight_grams")) == initial_weight + 1000 + 1500,
		"Two iron fragments weigh 750 g each")
	_expect(_total_quantity(bag, "lab_iron_ore") == iron_before + 2,
		"Both iron fragments are credited")
	_expect(_stack_count(bag, "lab_iron_ore") == 1 \
		and _total_quantity(bag, "lab_iron_ore") == 2,
		"Automatic stacking keeps the two iron units in a single slot")
	# Exhaustion is final: no unit beyond the reserve, no return. Each cell is
	# selected explicitly, as a real collision hit would report it.
	var guard := 0
	while stone.fragments_visible() > 0 and guard < 40:
		_strike_cell(lab, stone, _visible_indices(stone)[0])
		guard += 1
	await _wait_for_stable(world)
	_expect(stone.deposit.is_depleted() and stone.deposit.remaining() == 0, "Reserve is finite")
	_expect(stone.fragments_visible() == 0 and stone.base_visible(), "Only the rubble base remains")
	var exhausted := int(world.call("drop_count"))
	_strike(lab, stone, _point(stone, 0.0, 1.1, 0.4))
	_expect(int(world.call("drop_count")) == exhausted, "An exhausted deposit yields nothing")
	stone.advance(1000.0)
	_expect(stone.deposit.is_depleted() and stone.fragments_visible() == 0,
		"Mining deposits never regenerate on their own")
	_finish()


func _deposits(lab: Node) -> Array:
	var nodes: Array = []
	for child in lab.get_node("Resources").get_children():
		if child is ResourceNode:
			nodes.append(child)
	return nodes


func _point(node: ResourceNode, x: float, y: float, z: float) -> Vector3:
	return node.global_position + Vector3(x, y, z)


# Centre of the authored cell, which is exactly the impact resolution point.
func _cell_centre(node: ResourceNode, cell_name: String) -> Vector3:
	var cell := node.find_child(cell_name, true, false) as Node3D
	return cell.global_position if cell != null else node.global_position


func _find_drop(world: Node, item_id: String) -> int:
	var ids := _find_drops(world, item_id)
	return ids[0] if not ids.is_empty() else 0


func _find_drops(world: Node, item_id: String) -> Array[int]:
	var found: Array[int] = []
	for id: Variant in world.call("drop_ids"):
		var drop_id := int(id)
		var stack: Dictionary = world.call("drop_snapshot", drop_id).get("stack", {})
		if str(stack.get("item_id", "")) == item_id:
			found.append(drop_id)
	return found


func _total_quantity(bag: Bag, item_id: String) -> int:
	var total := 0
	for index in bag.capacity():
		var stack: Dictionary = bag.slot(index)
		if not stack.is_empty() and str(stack.get("item_id", "")) == item_id:
			total += int(stack.get("quantity", 0))
	return total


func _stack_count(bag: Bag, item_id: String) -> int:
	var count := 0
	for index in bag.capacity():
		var stack: Dictionary = bag.slot(index)
		if not stack.is_empty() and str(stack.get("item_id", "")) == item_id:
			count += 1
	return count


func _strike(lab: Node, node: ResourceNode, impact: Vector3, shape := -1) -> void:
	var player = lab.get("_player")
	player.global_position = node.global_position + Vector3(0, 0.2, 1.2)
	lab.call("_extract", {"collider": node, "position": impact, "normal": Vector3(0, 0, 1),
		"shape": shape})


# Controlled mechanics strike on a chosen cell: the reachable impact point keeps
# the lab's reach check valid while the shape reports the exact cell, as a real
# collision hit does.
func _strike_cell(lab: Node, node: ResourceNode, index: int) -> void:
	var shape := -1
	var shapes: Dictionary = node.get("_shape_cells")
	for key: int in shapes:
		if int(shapes[key]) == index:
			shape = key
			break
	_strike(lab, node, node.global_position + Vector3(0, 0.8, 1.0), shape)


func _visible_indices(node: ResourceNode) -> Array[int]:
	var result: Array[int] = []
	var fragments: Array = node.get("_fragments")
	for index in fragments.size():
		if fragments[index].visible:
			result.append(index)
	return result


func _blocks_player(lab: Node, node: ResourceNode) -> bool:
	var from := node.global_position + Vector3(0, 1.0, 3.0)
	var to := node.global_position + Vector3(0, 1.0, -3.0)
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [])
	var hit: Dictionary = lab.get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.get("collider") == node


# Reachable means on the floor and outside the rock the player cannot enter.
func _reachable(placed: Vector3, node: ResourceNode) -> bool:
	var flat := Vector2(placed.x - node.global_position.x, placed.z - node.global_position.z)
	return placed.y < 0.4 and flat.length() > 0.8 and flat.length() < 3.0


func _drop_position(world: Node, index: int) -> Vector3:
	var drop_ids: Array = world.call("drop_ids")
	if index >= drop_ids.size():
		return Vector3.ZERO
	var snapshot: Dictionary = world.call("drop_snapshot", drop_ids[index])
	return snapshot.get("position", Vector3.ZERO)


func _wait_for_drops(world: Node, count: int) -> bool:
	for frame in 600:
		if int(world.call("drop_count")) >= count:
			return true
		await physics_frame
	return false


# Every falling fragment has settled and become a world object.
func _wait_for_stable(world: Node) -> void:
	var last := int(world.call("drop_count"))
	var quiet := 0
	for frame in 600:
		await physics_frame
		var now := int(world.call("drop_count"))
		quiet = quiet + 1 if now == last else 0
		last = now
		if quiet > 90:
			return


func _finish() -> void:
	# Let Godot process the stopped audio players before quitting the engine.
	unload_current_scene()
	await process_frame
	await process_frame
	print("Mining lab: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
