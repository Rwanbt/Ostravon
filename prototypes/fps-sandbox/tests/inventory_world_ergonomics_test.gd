extends SceneTree

## P0.8.2 interaction ergonomics, on the real movement lab scene.
## Covers the targeted highlight, the small-object aim assist (without bypassing
## reach or obstacles), the reduced prompt, the absence of permanent labels, the
## ground contact, the actor-overlap refusal, the drop-zone feedback and the
## pickup feedback. State authority stays in InventoryWorldDrops.

const Bag = preload("res://systems/inventory/inventory_container.gd")

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(func() -> void:
		push_error("Inventory ergonomics test timed out.")
		quit(1))
	change_scene_to_file("res://labs/movement_lab/movement_lab.tscn")
	await scene_changed
	await process_frame
	await physics_frame
	await physics_frame
	var overlay := _find(current_scene, "inventory_overlay.gd")
	var world := _find(current_scene, "world_item_field.gd")
	var player := _find(current_scene, "fps_controller.gd")
	_expect(overlay != null and world != null and player != null, "Scene nodes are available")
	if overlay == null or world == null or player == null:
		_finish()
		return
	var camera: Camera3D = player.get("first_person_camera")
	camera.make_current()
	var bag: Bag = overlay.get("_bag")
	var bandage: Dictionary = world.call("drop_snapshot", 1)
	var bodies: Dictionary = world.get("_bodies")
	var materials: Dictionary = world.get("_materials")
	var axe_id: int = bag.slot(0)["instance_id"]

	# Requirement 4: no permanent world label, the prompt identifies the item.
	var unlabelled := true
	for child in world.get_children():
		if not child.has_meta("world_drop_id"):
			continue
		for sub in child.get_children():
			if sub is Label3D:
				unlabelled = false
	_expect(unlabelled, "Ground items carry no permanent label")

	# Requirement 1: discrete highlight on the aimed item.
	_aim_at(camera, bandage["position"])
	_expect(world.call("update_aim") == 1, "Exact aim resolves the bandage")
	_expect(world.get("_highlighted") == 1, "Aimed item is highlighted")
	_expect(materials[1].emission_energy_multiplier > 0.0, "Highlight uses a discrete emission")

	# Requirement 3: name, quantity and key only.
	world.call("_process", 0.016)
	var prompt: Label = world.get("_prompt")
	_expect(prompt.visible and prompt.text.contains("Bandage") and prompt.text.contains("×5"),
		"Prompt shows the name and quantity")
	_expect(not prompt.text.contains("Ramasser"), "Prompt carries no verb")

	# Requirement 2: small-object tolerance that does not skip the ray rules.
	_aim_at(camera, bandage["position"])
	var right := camera.global_basis.x
	_aim_at(camera, bandage["position"] + right * 0.24)
	var direct: Dictionary = world.call("_ray", camera.global_position,
		camera.global_position - camera.global_basis.z * 2.5)
	_expect(direct.get("collider") != bodies[1], "Near miss does not touch the body")
	_expect(world.call("aimed_drop_id") == 1, "Aim assist keeps the small target")

	# An obstacle between the eye and the item must defeat the assist.
	var blocker := _blocker(camera)
	current_scene.add_child(blocker)
	blocker.global_position = camera.global_position - camera.global_basis.z * 1.0
	for _frame in range(2):
		await physics_frame
	_aim_at(camera, bandage["position"])
	_expect(world.call("aimed_drop_id") == 0, "Obstacle blocks the assisted aim")
	_expect(world.call("update_aim") == 0, "Blocked aim resolves nothing")
	_expect(materials[1].emission_energy_multiplier == 0.0, "Blocked aim clears the highlight")
	blocker.queue_free()
	for _frame in range(2):
		await physics_frame

	# Requirement 6: contact placement, no float, no penetration.
	_aim_floor(camera)
	var placement: Dictionary = world.call("aimed_placement")
	_expect(not placement.is_empty(), "A clear floor placement is found")
	if not placement.is_empty():
		var y: float = placement["position"].y
		_expect(absf(y - 0.152) < 0.01, "Dropped box rests on the floor (y=%.3f)" % y)
		_expect(y - 0.15 >= 0.0, "Dropped box does not penetrate the floor")
	_expect(world.call("can_drop_aimed", bag, axe_id), "Floor placement is reported as possible")

	# The actor occupies the space: the same probe must refuse it.
	_aim_down(camera)
	_expect(not world.call("can_drop_aimed", bag, axe_id), "Placement on the actor is refused")

	# Requirement 7: the explicit zone distinguishes both outcomes before release,
	# and the backdrop never accepts a release at all.
	var zone: Node = overlay.get("_ground_drop")
	var backdrop: Node = overlay.get("_drop_zone")
	var payload := {"quick": false, "index": 0, "id": axe_id}
	var hint: Label = zone.get("_hint")
	_aim_floor(camera)
	_expect(zone.call("_can_drop_data", Vector2.ZERO, payload), "Explicit zone accepts a possible drop")
	_expect(hint.visible and hint.text.to_upper().contains("DÉPOSER"),
		"Possible drop shows its hint")
	_expect(hint.size.x > 0.0 and hint.size.y > 0.0,
		"Drop hint has a drawable layout (%.0fx%.0f)" % [hint.size.x, hint.size.y])
	_aim_down(camera)
	_expect(not zone.call("_can_drop_data", Vector2.ZERO, payload),
		"Drop zone refuses an impossible drop")
	_expect(hint.visible and hint.text.to_upper().contains("IMPOSSIBLE"),
		"Impossible drop shows its hint")
	zone.call("_reset")
	_expect(hint.visible, "Target keeps its label after the feedback clears")
	_aim_floor(camera)
	_expect(not backdrop.call("_can_drop_data", Vector2.ZERO, payload),
		"Backdrop refuses a release so no drop is accidental")
	backdrop.call("_reset")

	# Requirement 5: pickup feedback and body release.
	_aim_at(camera, bandage["position"])
	_expect(world.call("pickup_aimed", bag) == 1, "Pickup succeeds from the reticle")
	_expect(world.call("drop_count") == 2, "Picked item leaves the world")
	var toast: String = world.get("_toast")
	_expect(toast.contains("Bandage") and toast.contains("＋"), "Pickup feedback names the item")
	_expect(float(world.get("_toast_remaining")) > 0.0, "Pickup feedback is transient")
	_expect(world.get("_highlighted") == 0, "Pickup clears the highlight")
	for _frame in range(20):
		await process_frame
	var freed := true
	for child in world.get_children():
		if child.has_meta("world_drop_id") and int(child.get_meta("world_drop_id")) == 1:
			freed = false
	_expect(freed, "Pickup pop animation releases the body")
	_finish()


func _blocker(camera: Camera3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3.ONE
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	return body


func _aim_at(camera: Camera3D, target: Vector3) -> void:
	camera.look_at(target, Vector3.UP)


func _aim_floor(camera: Camera3D) -> void:
	camera.look_at(camera.global_position + Vector3(0.0, -1.6, -1.2), Vector3.UP)


func _aim_down(camera: Camera3D) -> void:
	camera.look_at(camera.global_position + Vector3(0.0, -1.6, -0.05), Vector3.UP)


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
	print("Inventory ergonomics: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
