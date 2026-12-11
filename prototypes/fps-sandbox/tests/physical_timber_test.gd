extends SceneTree

var _player: FpsController
var _timber: PhysicalTimber
var _bag: InventoryContainer
var _overlay: CanvasLayer
var _world: WorldItemField
var _checks := 0
var _failures := 0
var _captures := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(35.0).timeout.connect(func() -> void: quit(1))
	var args := OS.get_cmdline_user_args()
	if args.has("--captures"):
		_captures = args[args.find("--captures") + 1]
	change_scene_to_file("res://labs/movement_lab/movement_lab.tscn")
	await scene_changed
	if not _captures.is_empty():
		root.size = Vector2i(1152, 648)
	await physics_frame
	_player = current_scene.get_node("Player")
	_timber = current_scene.get_node("PhysicalTimber")
	_world = current_scene.get_node("WorldItemField")
	_overlay = _find_inventory(current_scene)
	_bag = _overlay.get("_bag")
	_player.get_node("Presentation").set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	var foot := _timber.global_position
	var cut := foot + Vector3.UP * 0.47
	# Left and right of the player's front, 45 degrees apart: neighbouring
	# sectors that still read as one side each.
	var left := foot + Vector3(-0.632, 0.04, 1.525)
	var right := foot + Vector3(0.632, 0.04, 1.525)
	var initial_wood := _wood()

	_pose(foot + Vector3(0, 0.04, 3.8), cut)
	_key(KEY_6)
	await _swing()
	_check(_timber.accepted_chops == 0, "Axe cannot hit from outside reach")

	await _pose_aim(left, cut)
	_key(KEY_9)
	await _swing()
	_check(_timber.accepted_chops == 0, "Pickaxe cannot chop this tree")

	_key(KEY_6)
	_click()
	await create_timer(0.13).timeout
	_check(_timber.accepted_chops == 0, "Swing windup does not apply the impact")
	var blocker := _block_between(cut)
	await create_timer(0.53).timeout
	_check(_timber.accepted_chops == 0, "Obstacle inserted during windup blocks the impact")
	blocker.free()

	_click()
	await create_timer(0.14).timeout
	_click()
	await create_timer(0.52).timeout
	_check(_timber.accepted_chops == 1, "Two inputs inside the cadence give one accepted hit")
	var first_cells := _cells_snapshot()
	_click()
	_key(KEY_0)
	await create_timer(0.66).timeout
	_check(_timber.accepted_chops == 1, "Holstering before impact cancels the strike")

	_key(KEY_6)
	# Second hit: third person, higher up on the trunk.
	_player.get_node("Presentation").set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	await _pose_aim(foot + Vector3(0, 0.04, 1.9), foot + Vector3(0.0, 1.2, 0.0))
	await _swing()
	_check(_timber.accepted_chops == 2, "Third person strikes land on the trunk")
	var second_cell := _new_cell(first_cells)
	_check(second_cell >= 0, "The second hit opens its own cell")
	# Third hit: first person, the right side after the left side of hit one.
	_player.get_node("Presentation").set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	await _pose_aim(right, cut)
	await _swing()
	_check(_timber.accepted_chops == 3, "The right side takes the third hit")
	_check(_wood() == initial_wood,
		"Progressive chopping has no inventory reward before cutting and pickup")
	_check_localisation(first_cells)
	var points_before := _cells_snapshot()
	await _capture("01-entaille")
	# Fourth hit: the forgiving aim passes just beside the left side, cover
	# first and then gone, so the only difference between the two swings is
	# the obstacle.
	var left_side := foot + Vector3(-0.2687, 0.6, -0.0117)
	await _pose_aim(left, left_side)
	var tolerant_before := _timber.tolerant_hits
	var cover := _block_between(left_side)
	await _swing()
	_check(_timber.accepted_chops == 3 and _timber.tolerant_hits == tolerant_before,
		"An obstacle blocks the forgiving aim")
	cover.free()
	await _swing()
	_check(_timber.accepted_chops == 4 and _timber.tolerant_hits == tolerant_before + 1,
		"The same near miss lands once the cover is gone")
	var body := _timber.get_node_or_null("FallingTrunk") as RigidBody3D
	_check(_timber.state == PhysicalTimber.State.FALLING and body != null,
		"Fourth hit releases a rigid body")
	_check(_timber.grid.damaged_cells() == 4, "Every strike opens its own cell")
	_check(_points_unchanged(points_before), "No recorded damage ever moves")
	_check_fall_bias(foot)
	_check(_timber.has_node("Stump"), "The stump remains in the world")
	if body == null:
		_finish()
		return
	await create_timer(0.65).timeout
	_check(body.global_basis.y.dot(Vector3.UP) < 0.94, "The falling trunk visibly tilts")
	_pose(foot + Vector3(3.1, 0.04, 4.1), foot + Vector3.UP * 1.7)
	await _capture("02-chute")
	for frame in range(600):
		if _timber.state == PhysicalTimber.State.FALLEN:
			break
		await physics_frame
	_check(_timber.state == PhysicalTimber.State.FALLEN and body.freeze,
		"Body comes to rest with collision and is ready to cut")
	if _timber.state != PhysicalTimber.State.FALLEN:
		_finish()
		return

	var cut_point := body.to_global(Vector3(0, -0.75, 0))
	var flank := Vector3.UP.cross(body.global_basis.y).normalized()
	_pose(Vector3(cut_point.x, 0.04, cut_point.z) + flank * 1.32, cut_point)
	await _swing()
	var log_body := _timber.get_node_or_null("CutLog") as RigidBody3D
	_check(_timber.state == PhysicalTimber.State.LOG_READY and log_body != null,
		"One axe hit separates a dynamic log from the stopped trunk")
	_check(is_instance_valid(body) and body.freeze, "The upper trunk stays in its settled pose")
	if log_body != null:
		_check(log_body.global_position.distance_to(cut_point) < 0.9,
			"The recoverable wood comes from the struck section")
	_check(_wood() == initial_wood, "Cut stock stays in the world before recovery")
	if log_body == null:
		_finish()
		return
	_aim(log_body.global_position)
	await physics_frame
	await _capture("03-troncon")
	var fillers := _fill_weight()
	_check(_bag.max_weight_grams() - _bag.weight_grams() < 500, "Weight refusal fixture is full")
	_key(KEY_E)
	_check(_timber.state == PhysicalTimber.State.LOG_READY and _wood() == initial_wood,
		"Refused pickup keeps both inventory and cut stock intact")
	for index in fillers:
		_bag.remove(index)
	_key(KEY_0)
	_key(KEY_E)
	_key(KEY_E)
	await physics_frame
	_check(_timber.state == PhysicalTimber.State.EXHAUSTED and _wood() == initial_wood + 1,
		"Two pickup inputs grant exactly one wood unit, even with axe stowed")
	await process_frame
	_check(_timber.has_node("Stump") and not _timber.has_node("CutLog"),
		"Pickup removes only the recoverable log")
	_check(is_instance_valid(body), "Recovery preserves the rest of the original trunk")
	_verify_active_drop()
	await _verify_obstacle_arrests_trunk(foot + Vector3(14, 0, 9))
	_finish()


func _verify_obstacle_arrests_trunk(foot: Vector3) -> void:
	var obstacle := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.75, 1.4, 2.8)
	shape.shape = box
	obstacle.add_child(shape)
	current_scene.add_child(obstacle)
	obstacle.global_position = foot + Vector3(2.7, 0.7, 0)
	var tree := PhysicalTimber.new()
	current_scene.add_child(tree)
	tree.global_position = foot
	await physics_frame
	for hit in PhysicalTimber.CHOPS_TO_FELL:
		tree.call("_chop", foot + Vector3(-0.15, 0.52, 0), Vector3.LEFT)
	var body := tree.get_node("FallingTrunk") as RigidBody3D
	for frame in range(600):
		if tree.state == PhysicalTimber.State.FALLEN:
			break
		await physics_frame
	_check(tree.state == PhysicalTimber.State.FALLEN and body.freeze,
		"The trunk can settle against an obstacle")
	_check(body.global_basis.y.dot(Vector3.UP) > 0.15,
		"The obstacle supports the trunk above a flat floor pose")


func _points_unchanged(before: Dictionary) -> bool:
	for cell in before:
		if _timber.grid.point(int(cell)).distance_to(before[cell]) > 0.0001:
			return false
	return true


func _check_fall_bias(foot: Vector3) -> void:
	var grid := _timber.grid
	var expected := Vector3.ZERO
	for cell in _damaged_cells():
		var world := _timber.to_global(grid.point(cell))
		var radial := Vector3(world.x - foot.x, 0.0, world.z - foot.z)
		if radial.is_zero_approx():
			continue
		expected += radial.normalized() * grid.damage(cell)
	if expected.is_zero_approx():
		_check(false, "The damaged zone has a direction")
		return
	expected = expected.normalized()
	_check(_timber.fall_bias.length() > 0.9, "The fall bias is a unit direction")
	_check(_timber.fall_bias.dot(expected) > 0.95,
		"The trunk follows the damage weighted direction")


func _cells_snapshot() -> Dictionary:
	var out := {}
	for cell in _damaged_cells():
		out[cell] = _timber.grid.point(cell)
	return out


func _damaged_cells() -> Array[int]:
	var cells: Array[int] = []
	for cell in range(_timber.grid.cell_count()):
		if _timber.grid.damage(cell) > 0.0:
			cells.append(cell)
	return cells


func _new_cell(before: Dictionary) -> int:
	for cell in _damaged_cells():
		if not before.has(cell):
			return cell
	return -1


func _check_localisation(first_cells: Dictionary) -> void:
	var grid := _timber.grid
	var cells := _damaged_cells()
	_check(cells.size() == 3, "Three hits open three distinct cells")
	var sectors := {}
	var bands := {}
	var adjacent := false
	var isolated := false
	for cell in cells:
		var point := grid.point(cell)
		var angle := atan2(point.z, point.x)
		sectors[int(floor((angle + PI) / TAU * grid.sectors)) % grid.sectors] = true
		bands[int(point.y / TrunkDamageGrid.TRUNK_TOP * grid.bands)] = true
		_check(_cut_recedes_from(point), "The bark collider recedes at the recorded impact")
		if grid.group_damage(cell) > grid.damage(cell) + 0.001:
			adjacent = true
		if is_equal_approx(grid.group_damage(cell), grid.damage(cell)):
			isolated = true
	_check(not first_cells.is_empty() and cells.size() == first_cells.size() + 2,
		"Each new hit opens its own cell")
	_check(sectors.size() >= 2, "Hits land on different sides of the trunk")
	_check(bands.size() >= 2, "Hits land at two different heights")
	var struck_left := false
	var struck_right := false
	for cell in cells:
		var offset := _timber.to_global(grid.point(cell)).x - _timber.global_position.x
		struck_left = struck_left or offset < -0.04
		struck_right = struck_right or offset > 0.04
	_check(struck_left and struck_right, "Hits land on the left and the right side")
	_check(adjacent, "A neighbouring cut joins the damaged zone")
	_check(isolated, "A distant cut stays on its own")
	_check(_timber.mesh_update_count >= 3 and _timber.mesh_update_max_usec < 50000,
		"Notch updates stay cheap")
	print("Notch updates: count=%d total=%dus max=%dus" % [
		_timber.mesh_update_count, _timber.mesh_update_usec, _timber.mesh_update_max_usec])
	var bias := grid.damage_bias()
	_check(bias.length() > 0.9, "The damaged zone carries a direction")


func _cut_recedes_from(point: Vector3) -> bool:
	var radial := Vector3(point.x, 0.0, point.z).normalized()
	var start := _timber.to_global(point + radial * 0.25)
	var end := _timber.to_global(point - radial * 0.20)
	var test := PhysicsRayQueryParameters3D.create(start, end, 1, [_player.get_rid()])
	var contact := _timber.get_world_3d().direct_space_state.intersect_ray(test)
	return contact.get("collider") == _timber.get_node("StandingTrunk") \
		and Vector3(contact["position"]).distance_to(start) > 0.26


func _verify_active_drop() -> void:
	_key(KEY_6)
	var before := _world.drop_count()
	_aim(_player.global_position + Vector3(0.5, 0, 0.8))
	var equipment: InventoryToolEquipment = _overlay.get("_equipment")
	_check(equipment.matches_tool("lab_axe"), "Axe is active before the deposit")
	_overlay.call("_drop_world", {"quick": false, "index": _bag.find_instance(1), "id": 1})
	_check(_bag.find_instance(1) < 0 and equipment.active_tool().is_empty()
		and _world.drop_count() == before + 1, "Dropping equipped axe clears equipment and creates one drop")


func _fill_weight() -> Array[int]:
	var filled: Array[int] = []
	var id := 4000
	while _bag.max_weight_grams() - _bag.weight_grams() >= 500:
		var spare := _bag.max_weight_grams() - _bag.weight_grams()
		var index := _bag.first_free_slot()
		var kind := "lab_stone" if spare >= 1000 else "lab_bandage"
		var qty := mini(20, floori(spare / 1000.0)) if spare >= 1000 else 5
		if _bag.insert(index, id, kind, qty) != InventoryContainer.Result.ACCEPTED:
			break
		id += 1
		filled.append(index)
	return filled


func _wood() -> int:
	var quantity := 0
	for index in _bag.capacity():
		var stack := _bag.slot(index)
		if stack.get("item_id") == "lab_wood":
			quantity += int(stack["quantity"])
	return quantity


func _find_inventory(node: Node) -> CanvasLayer:
	if node is CanvasLayer and node.has_method("attach_forestry"):
		return node
	for child in node.get_children():
		var found := _find_inventory(child)
		if found != null:
			return found
	return null


func _block_between(target: Vector3) -> StaticBody3D:
	var blocker := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.44, 0.44, 0.44)
	shape.shape = box
	blocker.add_child(shape)
	current_scene.add_child(blocker)
	blocker.global_position = _player.first_person_camera.global_position.lerp(target, 0.52)
	return blocker


func _pose(position: Vector3, target: Vector3) -> void:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, position))
	_aim(target)


# The naive look solves from the first person eye, but camera effects and the
# shoulder camera shift the live ray by a few degrees. Iterate against the
# sight line until the active ray passes through the target.
func _pose_aim(position: Vector3, target: Vector3) -> void:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, position))
	_aim(target)
	# A teleport makes the first person camera spend a frame re-centring its eye
	# over the body, while the shoulder camera owns a lateral offset afterwards.
	# Solving before that settles aims from an eye the strike will not use, so
	# let the camera reach its resting place first.
	for frame in range(3):
		await physics_frame
	for attempt in range(8):
		await process_frame
		await process_frame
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


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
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
	await create_timer(0.66).timeout


func _capture(filename: String) -> void:
	if _captures.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image != null and image.get_size() == Vector2i(1152, 648), "Capture is 1152 Ã— 648")
	if image != null:
		_check(image.save_png(_captures.path_join(filename + ".png")) == OK, "Saved " + filename)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _finish() -> void:
	print("Physical timber: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures else 0)
