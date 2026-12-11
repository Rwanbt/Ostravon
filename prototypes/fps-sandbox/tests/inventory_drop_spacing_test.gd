extends SceneTree

## Successive drops at the same aim have to find room: no overlap, still in
## reach, and never a lost or duplicated stack.

const Bag = preload("res://systems/inventory/inventory_container.gd")

const DROPS := 3
const REACH_METERS: float = 2.5
const DROP_SIZE := Vector3(0.30, 0.30, 0.30)

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(40.0).timeout.connect(func() -> void:
		push_error("Drop spacing test timed out.")
		quit(1))
	change_scene_to_file("res://labs/movement_lab/movement_lab.tscn")
	await scene_changed
	await physics_frame
	await physics_frame
	var world := _find(current_scene, "world_item_field.gd")
	var overlay := _find(current_scene, "inventory_overlay.gd")
	var player := _find(current_scene, "fps_controller.gd")
	_expect(world != null and overlay != null and player != null, "Scene nodes are available")
	if world == null or overlay == null or player == null:
		_finish()
		return
	var bag: Bag = overlay.get("_bag")
	var camera: Camera3D = player.get("first_person_camera")
	camera.make_current()
	await physics_frame
	camera.look_at(camera.global_position + Vector3(0.0, -1.6, -1.6), Vector3.UP)
	# Whole stacks only: take the first three stacks the bag holds.
	var ids: Array[int] = []
	for slot in range(bag.capacity()):
		var stack := bag.slot(slot)
		if stack.is_empty():
			continue
		ids.append(int(stack["instance_id"]))
		if ids.size() == DROPS:
			break
	var before: int = world.call("drop_count")
	var placed: Array[Vector3] = []
	for instance_id in ids:
		var drop_id: int = world.call("drop_aimed", bag, instance_id)
		if drop_id <= 0:
			break
		placed.append(world.call("drop_snapshot", drop_id)["position"])
	_expect(placed.size() == DROPS, "Three drops land from the same aim (%d)" % placed.size())
	_expect(world.call("drop_count") == before + placed.size(), "No drop was lost or duplicated")
	for instance_id in ids:
		_expect(bag.find_instance(instance_id) < 0,
			"Stack %d left the bag exactly once" % instance_id)
	for index in range(placed.size()):
		_expect(placed[index].distance_to(camera.global_position) <= REACH_METERS,
			"Drop %d stays in reach" % index)
		for other in range(index):
			# Axis aligned boxes only penetrate when every horizontal axis overlaps.
			var delta: Vector3 = placed[index] - placed[other]
			_expect(absf(delta.x) >= DROP_SIZE.x or absf(delta.z) >= DROP_SIZE.z,
				"Drop %d does not penetrate drop %d" % [index, other])
	_finish()


func _find(node: Node, suffix: String) -> Node:
	var script := node.get_script() as Script
	if script != null and script.resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found := _find(child, suffix)
		if found != null:
			return found
	return null


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)


func _finish() -> void:
	print("Drop spacing: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
