extends SceneTree

## Woody bush loop, driven through the real player inputs on the First Playable
## scene: two punches take the intact bush to partial and drop two branches, two
## more take it to exhausted and drop one, and a fifth punch yields nothing.
## The bush never moves, never gains a collider, and one branch is picked up with
## E to prove the world object is the real resource.

const PLAYABLE_SCENE := "res://labs/world_lab_v02/world_lab_v02_first_playable.tscn"
const PhysicalResource = preload("res://systems/inventory/physical_resource_body.gd")
const Bush = preload("res://systems/primitive/woody_bush.gd")

var _player: FpsController
var _world: WorldItemField
var _bag: InventoryContainer
var _survival: Node
var _bush: WoodyBush
var _spawn_origin := Vector3.ZERO
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(120.0).timeout.connect(func() -> void:
		push_error("Woody bush test timed out.")
		quit(1))
	change_scene_to_file(PLAYABLE_SCENE)
	await scene_changed
	await physics_frame
	await physics_frame
	var lab := current_scene
	_player = lab.get_node("Player")
	_world = lab.get_node("MiningFragments")
	var inventory = lab.get_node("MiningInventory")
	_bag = inventory.inventory_bag()
	_survival = lab.get_node("PrimitiveSurvival")
	_spawn_origin = _player.global_position
	_check(_survival.bush_count() == 5, "Five woody bushes are mounted")
	if _survival.bush_count() == 0:
		_finish()
		return
	_bush = _survival.bushes()[0]
	_check(_bush.state_id() == Bush.State.INTACT, "The bush starts intact")
	_check(_bush.hits_left() == 2, "Two punches are required for the first transition")
	_check(_fiber_plant_model_present(), "The fiber plant uses the delivered model")

	var position_before := _bush.global_position
	var shapes_before := _collision_count(_bush)
	var branches_before := _branch_count()
	await _aim_bush()
	await _punch()
	_check(_bush.state_id() == Bush.State.INTACT, "One punch is not enough")
	await _punch()
	_check(_bush.state_id() == Bush.State.PARTIAL, "Two punches reach the partial state")
	_check(_bush.hits_left() == 2, "The second transition needs two more punches")
	await _wait_branches(branches_before + 2)
	_check(_branch_count() == branches_before + 2, "The first transition drops two branches")
	_check(_bush.global_position.distance_to(position_before) < 0.001,
		"The bush does not move when it changes state")
	_check(_collision_count(_bush) == shapes_before, "No residual collision is added")
	_check(_bush.find_child("Rustle", false, false) != null, "A harvest sound is mounted")

	var picked := await _pickup_one_branch()
	_check(picked, "A dropped branch is picked up with E")
	_check(_branch_count() == branches_before + 1, "The picked branch leaves the world")

	await _aim_bush()
	await _punch()
	await _punch()
	_check(_bush.state_id() == Bush.State.EXHAUSTED, "Two more punches exhaust the bush")
	await _wait_branches(branches_before + 2)
	_check(_branch_count() == branches_before + 2, "The second transition drops one branch")

	await _punch()
	await _punch()
	await create_timer(0.6).timeout
	_check(_branch_count() == branches_before + 2, "An exhausted bush duplicates nothing")
	_check(_bush.global_position.distance_to(position_before) < 0.001,
		"The exhausted bush keeps its transform")
	_finish()


func _fiber_plant_model_present() -> bool:
	for child: Node in _survival.get_children():
		if child.has_method("take") and child.has_method("prompt_text"):
			return child.find_child("FiberPlant", true, false) != null
	return false


func _collision_count(bush: Node) -> int:
	var total := 0
	for child: Node in bush.get_children():
		if child is CollisionShape3D:
			total += 1
	return total


func _branch_count() -> int:
	var total := 0
	for child: Node in _world.get_children():
		if child is PhysicalResource and str(child.get("item_id")) == "primitive_branch":
			total += 1
	return total


func _pickup_one_branch() -> bool:
	var targets: Array[PhysicalResource] = []
	for child: Node in _world.get_children():
		if child is PhysicalResource and str((child as PhysicalResource).item_id) == "primitive_branch":
			targets.append(child as PhysicalResource)
	for target: PhysicalResource in targets.slice(0, 3):
		var center := target.global_position
		var outward := Vector3(center.x - _spawn_origin.x, 0.0,
			center.z - _spawn_origin.z).normalized()
		if outward.length_squared() < 0.01:
			outward = Vector3(0.0, 0.0, 1.0)
		for distance: float in [1.2, 1.8, 2.4]:
			for height: float in [0.06, 0.2, 0.35]:
				await _pose_aim(_stand_point(center - outward * distance),
					center + Vector3.UP * height)
				var aimed := _world.aimed_drop_id()
				if aimed == 0 or not _is_branch_drop(aimed):
					continue
				var before := _count("primitive_branch")
				await _key(KEY_E)
				await physics_frame
				await physics_frame
				if _count("primitive_branch") > before:
					return true
	return false


func _is_branch_drop(drop_id: int) -> bool:
	var registry: Variant = _world.get("_drops")
	if registry == null:
		return false
	var snapshot: Dictionary = registry.call("snapshot", drop_id)
	var stack: Dictionary = snapshot.get("stack", {})
	return str(stack.get("item_id", "")) == "primitive_branch"


func _aim_bush() -> void:
	var foot := _bush.global_position
	var outward := Vector3(foot.x - _player.global_position.x, 0.0,
		foot.z - _player.global_position.z).normalized()
	if outward.length_squared() < 0.01:
		outward = Vector3(0.0, 0.0, 1.0)
	await _pose_aim(_stand_point(foot - outward * 2.0), foot + Vector3.UP * 0.5)


func _punch() -> void:
	_click()
	await create_timer(0.8).timeout


func _wait_branches(target: int) -> void:
	for _frame in range(120):
		if _branch_count() >= target:
			return
		await create_timer(0.05).timeout


func _stand_point(flat: Vector3) -> Vector3:
	var from := Vector3(flat.x, flat.y + 6.0, flat.z)
	var to := Vector3(flat.x, flat.y - 14.0, flat.z)
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [_player.get_rid()])
	var ground := _player.get_world_3d().direct_space_state.intersect_ray(query)
	return Vector3(flat.x, float(ground["position"].y) + 0.02, flat.z) if not ground.is_empty() \
		else flat


func _pose_aim(position: Vector3, target: Vector3) -> void:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, position))
	_aim(target)
	await create_timer(0.2).timeout
	for _attempt in range(10):
		await create_timer(0.05).timeout
		var sight := _world.aim_sight()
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


func _click() -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)
		await process_frame


func _count(item_id: String) -> int:
	var total := 0
	for index in _bag.capacity():
		var stack := _bag.slot(index)
		if stack.get("item_id") == item_id:
			total += int(stack["quantity"])
	return total


func _finish() -> void:
	if current_scene != null:
		current_scene.free()
		await process_frame
	print("Woody bush: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
