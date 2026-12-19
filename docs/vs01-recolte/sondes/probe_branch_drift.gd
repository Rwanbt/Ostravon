extends SceneTree

var _lab: Node
var _player: FpsController
var _world: WorldItemField


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://ui/menus/main_menu.tscn")
	await scene_changed
	await process_frame
	_find_button(current_scene, "First Playable").pressed.emit()
	await scene_changed
	for frame in range(12):
		await process_frame
	_lab = current_scene
	_player = _lab.get_node("Player") as FpsController
	_world = _lab.get_node("MiningFragments") as WorldItemField
	var marks := [30, 90, 180, 300, 420, 540, 720]
	var frame_now := 0
	for mark: int in marks:
		while frame_now < mark:
			await physics_frame
			frame_now += 1
		var text := "FRAME %d" % mark
		for raw_id: Variant in _world.drop_ids():
			var drop_id := int(raw_id)
			var snap := _world.drop_snapshot(drop_id)
			var stack: Dictionary = snap.get("stack", {})
			if str(stack.get("item_id", "")) != "primitive_branch":
				continue
			var pos: Vector3 = snap["position"]
			text += " | id%d=(%.2f,%.2f,%.2f)" % [drop_id, pos.x, pos.y, pos.z]
		print(text)
	# Which branch drops are aimable from a stand 1.2m south (toward spawn) at frame 720?
	for raw_id: Variant in _world.drop_ids():
		var drop_id := int(raw_id)
		var snap := _world.drop_snapshot(drop_id)
		var stack: Dictionary = snap.get("stack", {})
		if str(stack.get("item_id", "")) != "primitive_branch":
			continue
		var pos: Vector3 = snap["position"]
		var stand := _ground_point(pos.x, pos.z + 1.2)
		_player.set_spawn_transform(Transform3D(Basis.IDENTITY, stand))
		await physics_frame
		await physics_frame
		await _aim(pos + Vector3.UP * 0.05)
		var aimed := _world.aimed_drop_id()
		var prompt := _world.get("_prompt") as Label
		print("AIM id%d pos=(%.2f,%.2f,%.2f) aimed=%d prompt='%s' visible=%s" % [drop_id, pos.x, pos.y, pos.z,
			aimed, prompt.text, str(prompt.visible)])
	quit(0)


func _aim(point: Vector3) -> void:
	for attempt in range(16):
		var camera := _player.active_aim_camera()
		var forward := -camera.global_basis.z
		var desired := (point - camera.global_position).normalized()
		var yaw_error := wrapf(atan2(-desired.x, -desired.z) - atan2(-forward.x, -forward.z), -PI, PI)
		var pitch_error := atan2(desired.y, Vector2(desired.x, desired.z).length()) \
			- atan2(forward.y, Vector2(forward.x, forward.z).length())
		if absf(yaw_error) < 0.002 and absf(pitch_error) < 0.002:
			break
		_player.apply_look(yaw_error, pitch_error)
		await physics_frame
	for frame in range(2):
		await physics_frame
		await process_frame


func _ground_point(x: float, z: float) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 40.0, z), Vector3(x, -40.0, z),
		ConstructionLayers.WORLD | ConstructionLayers.CONSTRUCTIONS, [_player.get_rid()])
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		return (hit["position"] as Vector3) + Vector3.UP * 0.02
	return Vector3(x, 0.02, z)


func _find_button(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.contains(needle):
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button(child, needle)
		if found != null:
			return found
	return null
