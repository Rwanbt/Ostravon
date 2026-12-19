extends SceneTree

## First Playable solo profile: the crafted primitive pickaxe and the bought
## lab pickaxe both work through real clicks on stone and iron. An empty hand
## cannot damage a deposit. The sandbox pickaxe path stays covered elsewhere.

const PLAYABLE_SCENE := "res://labs/world_lab_v02/world_lab_v02_first_playable.tscn"
const ResourceNode = preload("res://labs/harvesting_lab/resource_node.gd")
const Craft = preload("res://systems/crafting/craft_transaction.gd")

var _player: FpsController
var _world: WorldItemField
var _overlay: CanvasLayer
var _bag: InventoryContainer
var _checks := 0
var _failures := 0
var _next_instance := 9100


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(180.0).timeout.connect(func() -> void:
		push_error("First Playable pickaxe test timed out.")
		quit(1))
	change_scene_to_file(PLAYABLE_SCENE)
	await scene_changed
	for frame in range(5):
		await physics_frame
	var lab := current_scene
	_player = lab.get_node("Player")
	_world = lab.get_node("MiningFragments")
	_overlay = lab.get_node("MiningInventory")
	_bag = _overlay.inventory_bag()
	var survival := lab.get_node("PrimitiveSurvival")
	var stone := _deposit(lab, "lab_stone")
	var iron := _deposit(lab, "lab_iron_ore")
	_check(stone != null and iron != null, "The solo session exposes stone and iron")
	if stone == null or iron == null:
		_finish()
		return
	_check(_bag.weight_grams() == 0 and _overlay.tool_equipment().active_tool().is_empty(),
		"The solo profile starts empty-handed")

	# Refusal without a pickaxe: a real bare-hand click detaches no cell.
	var bare := await _aim_deposit(lab, stone)
	_check(bare.get("collider") == stone, "The stone deposit is aimed before the bare-hand click")
	var before_bare := stone.deposit.remaining()
	_click()
	await create_timer(0.7).timeout
	_check(stone.deposit.remaining() == before_bare,
		"A bare-hand click cannot damage a deposit")

	# Tool crafted in the solo profile: branch + stone + fiber -> pickaxe.
	_grant("primitive_branch", 2)
	_grant("lab_stone", 2)
	_grant("primitive_fiber", 3)
	_check(int(survival.call("craft", "primitive_rope")) == Craft.Result.ACCEPTED,
		"The solo profile crafts a rope from fibers")
	_check(int(survival.call("craft", "primitive_pickaxe")) == Craft.Result.ACCEPTED,
		"The solo profile crafts a primitive pickaxe")
	_check(_count("primitive_pickaxe") == 1, "The crafted pickaxe is in the bag")
	_check(await _equip_pickaxe("primitive_pickaxe"),
		"The crafted pickaxe is equipped on the tool shortcut")

	# A real click on stone detaches one cell.
	var stone_hit := await _aim_deposit(lab, stone)
	_check(stone_hit.get("collider") == stone, "A stone cell is the crafted pickaxe target")
	var before_stone := stone.deposit.remaining()
	await _swing()
	_check(stone.deposit.remaining() == before_stone - 1,
		"The crafted pickaxe detaches one stone cell with a real click")

	# Three real clicks on the same iron cell: the first two resist.
	var iron_target := await _aim_deposit(lab, iron)
	_check(iron_target.get("collider") == iron,
		"An iron cell is the crafted pickaxe target")
	var before_iron := iron.deposit.remaining()
	var shapes: Dictionary = iron.get("_shape_cells")
	var iron_shape := int(iron_target.get("shape", -1))
	_check(shapes.has(iron_shape), "The aimed iron hit resolves to a cell shape")
	for click in range(3):
		await _swing()
		if click < 2:
			_check(iron.deposit.remaining() == before_iron,
				"Iron resists crafted pickaxe click %d" % (click + 1))
			_check(int(iron.cell_state(iron_target["position"], iron_shape)["progress"]) == click + 1,
				"Crafted pickaxe click %d damages the aimed iron cell" % (click + 1))
	_check(iron.deposit.remaining() == before_iron - 1,
		"Three crafted pickaxe clicks detach one iron cell")

	# Pickaxe bought from the merchant: lab_pickaxe stays accepted.
	_key(KEY_0)
	await physics_frame
	var bought_slot := _bag.first_free_slot()
	var bought_instance := _next_instance
	_next_instance += 1
	_check(bought_slot >= 0 and _bag.insert(bought_slot, bought_instance,
		"lab_pickaxe", 1) == InventoryContainer.Result.ACCEPTED,
		"The bought lab pickaxe enters the bag")
	_check(await _equip_pickaxe("lab_pickaxe"),
		"The bought pickaxe is equipped on the tool shortcut")
	var bought_hit := await _aim_deposit(lab, stone)
	_check(bought_hit.get("collider") == stone, "A stone cell is the bought pickaxe target")
	var before_bought := stone.deposit.remaining()
	await _swing()
	_check(stone.deposit.remaining() == before_bought - 1,
		"The bought pickaxe detaches one stone cell with a real click")
	_finish()


func _deposit(lab: Node, resource_id: String) -> ResourceNode:
	for child: Node in lab.get_node("Resources").get_children():
		if child is ResourceNode and child.deposit.resource_id() == resource_id:
			return child as ResourceNode
	return null


func _grant(item_id: String, quantity: int) -> void:
	for unit in range(quantity):
		var instance := _next_instance
		_next_instance += 1
		var result: int = _bag.grant_resource_unit(item_id, instance)
		_check(result == InventoryContainer.Result.ACCEPTED,
			"Granted test setup %s %d" % [item_id, unit])


func _count(item_id: String) -> int:
	var total := 0
	for index in _bag.capacity():
		var stack := _bag.slot(index)
		if stack.get("item_id", "") == item_id:
			total += int(stack["quantity"])
	return total


func _first_of(item_id: String) -> Dictionary:
	for index in _bag.capacity():
		var stack := _bag.slot(index)
		if stack.get("item_id", "") == item_id:
			return stack
	return {}


func _equip_pickaxe(item_id: String) -> bool:
	var stack := _first_of(item_id)
	if stack.is_empty():
		return false
	var quickbar: InventoryQuickbar = _overlay.get("_quickbar")
	if quickbar == null or quickbar.bind_slot(5, int(stack["instance_id"])) != InventoryQuickbar.Result.ACCEPTED:
		return false
	_key(KEY_6)
	await physics_frame
	await physics_frame
	return _overlay.tool_equipment().active_tool().get("item_id", "") == item_id


func _aim_deposit(lab: Node, node: ResourceNode) -> Dictionary:
	var shapes: Dictionary = node.get("_shape_cells")
	for fragment in node.get("_fragments"):
		var mesh := fragment as MeshInstance3D
		if mesh == null or not mesh.visible:
			continue
		var target: Vector3 = mesh.global_transform * mesh.get_aabb().get_center()
		await _pose_aim(_stand_point(target), target)
		var hit: Dictionary = lab.call("_deposit_hit")
		if hit.get("collider") == node and shapes.has(int(hit.get("shape", -1))):
			return hit
	var fallback := node.global_position + Vector3(0.0, 1.0, 0.0)
	await _pose_aim(_stand_point(fallback), fallback)
	return lab.call("_deposit_hit")


func _stand_point(target: Vector3) -> Vector3:
	var from := Vector3(target.x, target.y + 2.5, target.z + 1.9)
	var to := Vector3(target.x, target.y - 6.0, target.z + 1.9)
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [_player.get_rid()])
	var ground := _player.get_world_3d().direct_space_state.intersect_ray(query)
	return Vector3(from.x, float(ground["position"].y) + 0.02, from.z) if not ground.is_empty() \
		else Vector3(from.x, target.y, from.z)


func _pose_aim(position: Vector3, target: Vector3) -> void:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, position))
	_aim(target)
	await create_timer(0.1).timeout
	for attempt in range(10):
		await create_timer(0.03).timeout
		var sight: Dictionary = _world.aim_sight()
		if sight.is_empty():
			continue
		var forward: Vector3 = sight["forward"]
		var desired: Vector3 = (target - sight["origin"]).normalized()
		var yaw_error := wrapf(atan2(-desired.x, -desired.z) - atan2(-forward.x, -forward.z), -PI, PI)
		var pitch_error := atan2(desired.y, Vector2(desired.x, desired.z).length()) \
			- atan2(forward.y, Vector2(forward.x, forward.z).length())
		if absf(yaw_error) < 0.004 and absf(pitch_error) < 0.004:
			return
		_player.apply_look(yaw_error, pitch_error)


func _aim(target: Vector3) -> void:
	var to_target := target - _player.first_person_camera.global_position
	var yaw := atan2(-to_target.x, -to_target.z)
	var pitch := atan2(to_target.y, Vector2(to_target.x, to_target.z).length())
	var pivot := _player.get_node("ViewPivot") as Node3D
	_player.apply_look(wrapf(yaw - _player.rotation.y, -PI, PI), pitch - pivot.rotation.x)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)


func _click() -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event)


func _swing() -> void:
	_click()
	await create_timer(0.7).timeout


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
	print("First Playable pickaxe: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
