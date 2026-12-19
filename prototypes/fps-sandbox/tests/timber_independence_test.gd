extends SceneTree

## Two harvestable trees in one session, driven through the real input events.
## Felling tree A, cutting its log and leaving it on the ground must never stop
## tree B from being felled and cut: identities, physical states and recovery
## transactions stay per tree. Also checks that an uncollected log does not
## swallow a strike aimed at another trunk.

const PLAYABLE_SCENE := "res://labs/world_lab_v02/world_lab_v02_first_playable.tscn"
const Bag = preload("res://systems/inventory/inventory_container.gd")
const Timber = preload("res://systems/harvesting/physical_timber.gd")
const PhysicalResource = preload("res://systems/inventory/physical_resource_body.gd")

var _player: FpsController
var _world: WorldItemField
var _bag: InventoryContainer
var _overlay: CanvasLayer
var _checks := 0
var _failures := 0
var _contact_hits := 0
var _captures := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(180.0).timeout.connect(func() -> void:
		push_error("Timber independence test timed out.")
		quit(1))
	var args := OS.get_cmdline_user_args()
	if args.has("--captures"):
		_captures = args[args.find("--captures") + 1]
	change_scene_to_file(PLAYABLE_SCENE)
	await scene_changed
	if not _captures.is_empty():
		root.size = Vector2i(1280, 720)
	await physics_frame
	await physics_frame
	var lab := current_scene
	_player = lab.get_node("Player")
	_world = lab.get_node("MiningFragments")
	_overlay = lab.get_node("MiningInventory")
	_bag = _overlay.inventory_bag()
	var survival := lab.get_node("PrimitiveSurvival")
	var weapon := _player.get_node("GunplayWeapon") as GunplayWeapon
	weapon.strike_contact.connect(func() -> void: _contact_hits += 1)
	_check(weapon != null and not weapon.firearms_enabled, "The session starts unarmed")
	_grant_prerequisites(survival)
	_bind_crafted_axe()

	var trees := _trees(lab)
	_check(trees.size() >= 2, "The session exposes at least two harvestable trees")
	if trees.size() < 2:
		_finish()
		return
	var first: PhysicalTimber = trees[0]
	var second: PhysicalTimber = trees[1]
	_check(first.stock_instance_id != second.stock_instance_id,
		"Two trees own distinct stock identities")

	# Bare-hand strike: an adult tree must refuse it, the bush owns this yield.
	await _capture("00-spawn")
	await _bare_tree_refused(first)
	await _key(KEY_6)

	await _fell_and_cut(first)
	_check(first.state == Timber.State.LOG_READY, "The first tree is felled and cut")
	var first_log := first.get_node_or_null("CutLog") as RigidBody3D
	_check(first_log != null, "The first log stays in the world")
	_check(_wood() == 0, "An uncollected log credits no wood")
	await _capture("03-first-log")

	# First loop: the previous log is collected, then the next tree is worked.
	await _pose_aim(_stand_point(_flank_point(first_log)), first_log.global_position)
	await _key(KEY_E)
	await physics_frame
	_check(first.state == Timber.State.EXHAUSTED and _wood() == 1,
		"The first log is recovered with the real interaction input")
	_check(_equipment().active_tool().get("item_id", "") == "primitive_axe",
		"Recovering a log keeps the axe equipped")

	# Second tree, worked after a full recovery.
	await _fell_and_cut(second)
	_check(second.state == Timber.State.LOG_READY,
		"The second tree is felled and cut after collecting the first log")
	var second_log := second.get_node_or_null("CutLog") as RigidBody3D
	_check(second_log != null and second_log != first_log,
		"Each tree owns its own recoverable log")
	_check(first.state == Timber.State.EXHAUSTED, "The first tree stays exhausted")
	_check(_wood() == 1, "The second uncollected log credits no wood")
	await _capture("04-two-logs")
	_finish()


func _grant_prerequisites(survival: Node) -> void:
	_bag.grant_resource_unit("primitive_fiber", 9001)
	_bag.grant_resource_unit("primitive_fiber", 9002)
	_bag.grant_resource_unit("primitive_fiber", 9003)
	_check(int(survival.call("craft", "primitive_rope")) == 0, "A rope is crafted")
	_bag.grant_resource_unit("primitive_branch", 9010)
	_bag.grant_resource_unit("primitive_branch", 9011)
	_bag.grant_resource_unit("lab_stone", 9012)
	_check(int(survival.call("craft", "primitive_axe")) == 0, "The primitive axe is crafted")


func _bind_crafted_axe() -> void:
	var index := _first_of("primitive_axe")
	if index < 0:
		_check(false, "The crafted axe is in the bag")
		return
	var instance := int(_bag.slot(index).get("instance_id", 0))
	var quickbar: InventoryQuickbar = _overlay.get("_quickbar")
	_check(quickbar != null and quickbar.bind_slot(5, instance) == InventoryQuickbar.Result.ACCEPTED,
		"The crafted axe is bound to the tool shortcut")


func _bare_tree_refused(tree: PhysicalTimber) -> void:
	var foot := tree.global_position
	await _pose_aim(_stand_point(foot + Vector3(0.0, 0.0, 1.9)), foot + Vector3.UP * 0.6)
	var branches_before := _branch_drops()
	var contacts_before := _contact_hits
	await _capture("01-punch-aim")
	_click()
	await create_timer(0.14).timeout
	await _capture("02-punch-contact")
	await create_timer(0.56).timeout
	_check(_branch_drops() == branches_before,
		"An adult tree yields no branch to a bare hand")
	_check(_contact_hits == contacts_before + 1, "The punch still lands its contact beat")
	_check(_wood() == 0, "A refused bare-hand punch credits nothing")


func _branch_drops() -> int:
	var total := 0
	for child: Node in _world.get_children():
		if child is PhysicalResource and str(child.get("item_id")) == "primitive_branch":
			total += 1
	return total


func _fell_and_cut(tree: PhysicalTimber) -> void:
	var foot := tree.global_position
	var approach := Vector3(0.0, 0.0, 1.9)
	await _pose_aim(_stand_point(foot + approach), foot + Vector3.UP * 0.9)
	for chop in range(Timber.CHOPS_TO_FELL):
		await _swing()
	_check(tree.state == Timber.State.FALLING or tree.state == Timber.State.FALLEN,
		"%s reaches the falling state" % tree.name)
	for frame in range(600):
		if tree.state == Timber.State.FALLEN:
			break
		await physics_frame
	_check(tree.state == Timber.State.FALLEN, "%s comes to rest" % tree.name)
	if tree.state != Timber.State.FALLEN:
		return
	var body := tree.get_node_or_null("FallingTrunk") as RigidBody3D
	if body == null:
		_check(false, "%s keeps a fallen body" % tree.name)
		return
	var cut_point := body.to_global(Vector3(0, -0.75, 0))
	var flank := Vector3.UP.cross(body.global_basis.y).normalized()
	await _pose_aim(_stand_point(Vector3(cut_point.x, body.global_position.y, cut_point.z)
		+ flank * 1.32), cut_point)
	await _swing()


# Trees sit on slopes, so a fixed horizontal offset can put the player metres
# below the trunk band. Probe the real ground under the approach point instead.
func _stand_point(flat: Vector3) -> Vector3:
	var from := Vector3(flat.x, flat.y + 6.0, flat.z)
	var to := Vector3(flat.x, flat.y - 14.0, flat.z)
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [_player.get_rid()])
	var ground := _player.get_world_3d().direct_space_state.intersect_ray(query)
	return Vector3(flat.x, float(ground["position"].y) + 0.02, flat.z) if not ground.is_empty() \
		else flat


func _flank_point(log: RigidBody3D) -> Vector3:
	var flank := Vector3.UP.cross(log.global_basis.y).normalized()
	return Vector3(log.global_position.x, log.global_position.y, log.global_position.z) + flank * 1.3


func _trees(lab: Node) -> Array[PhysicalTimber]:
	var found: Array[PhysicalTimber] = []
	for child: Node in lab.get_node("Resources").get_children():
		if child is PhysicalTimber:
			found.append(child as PhysicalTimber)
	return found


func _equipment() -> InventoryToolEquipment:
	return _overlay.tool_equipment()


func _wood() -> int:
	var quantity := 0
	for index in _bag.capacity():
		var stack := _bag.slot(index)
		if stack.get("item_id") == "lab_wood":
			quantity += int(stack["quantity"])
	return quantity


func _first_of(item_id: String) -> int:
	for index in _bag.capacity():
		if _bag.slot(index).get("item_id") == item_id:
			return index
	return -1


func _pose_aim(position: Vector3, target: Vector3) -> void:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, position))
	_aim(target)
	# Real windows run at a different frame rate than headless; let the camera
	# rig settle before solving, then solve against the live sight line.
	await create_timer(0.2).timeout
	for attempt in range(10):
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


func _key(code: Key, repetitions: int = 1) -> void:
	for repeat in range(repetitions):
		for pressed in [true, false]:
			var event := InputEventKey.new()
			event.keycode = code
			event.physical_keycode = code
			event.pressed = pressed
			root.push_input(event)
			await process_frame


func _click() -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event)


func _swing() -> void:
	_click()
	await create_timer(0.66).timeout


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)


func _capture(filename: String) -> void:
	if _captures.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null:
		_check(false, "Capture %s failed" % filename)
		return
	_check(image.save_png(_captures.path_join(filename + ".png")) == OK,
		"Saved " + filename)


func _finish() -> void:
	if current_scene != null:
		current_scene.free()
		await process_frame
	print("Timber independence: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
