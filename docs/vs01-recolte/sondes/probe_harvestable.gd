extends SceneTree

const SPAWN := Vector2(0.0, 12.0)
const LAYERS := [["Vs01GroundCover", "Nettles_"], ["Vs01Rocks", "Pebbles_"]]

var _lab: Node
var _player: FpsController
var _presentation: FpsPresentation
var _local: LocalFpsInput
var _survival: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://ui/menus/main_menu.tscn")
	await scene_changed
	await process_frame
	_find_button(current_scene, "First Playable").pressed.emit()
	await scene_changed
	for frame in range(30):
		await process_frame
	_lab = current_scene
	_player = _lab.get_node("Player") as FpsController
	_local = _player.get_node("LocalInput") as LocalFpsInput
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_survival = _lab.get_node("PrimitiveSurvival")
	if not _local.is_captured():
		_local.set_capture(true)
	InputBindings.restore_defaults()
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F
	InputBindings.rebind(&"interact", event)
	for view in ["FPS", "TPS"]:
		_presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON if view == "FPS"
			else FpsPresentation.CameraView.THIRD_PERSON)
		for frame in range(8):
			await physics_frame
			await process_frame
		for layer_spec in LAYERS:
			for child in (_lab.get_node(str(layer_spec[0])) as Node).get_children():
				var field := child as MultiMeshInstance3D
				if field == null or not field.has_meta("ground_item"):
					continue
				var item := str(field.get_meta("ground_item"))
				var poses: Array = field.get_meta("cover_local")
				for index in poses.size():
					var pose: Transform3D = poses[index]
					if pose.basis.x.is_zero_approx():
						continue
					var box: AABB = (field.global_transform * pose) * field.multimesh.mesh.get_aabb()
					var center := box.get_center()
					var flat := Vector2(center.x, center.z)
					var distance_to_spawn := flat.distance_to(SPAWN)
					if distance_to_spawn > 15.0:
						continue
					var toward := (SPAWN - flat).normalized()
					var dirs: Array[Vector2] = [toward, toward.rotated(PI * 0.5), toward.rotated(-PI * 0.5),
						toward.rotated(PI), toward.rotated(PI * 0.25), toward.rotated(-PI * 0.25),
						toward.rotated(PI * 0.75), toward.rotated(-PI * 0.75)]
					var good: Array[String] = []
					for radius: float in [1.15, 0.95, 0.8, 1.35]:
						for dir_index in dirs.size():
							var stand := _ground_point(flat.x + dirs[dir_index].x * radius, flat.y + dirs[dir_index].y * radius)
							if await _try(stand, center, field, index, item):
								good.append("d%d@%.2f" % [dir_index, radius])
					if not good.is_empty():
						print("OK %s %s %s idx=%d item=%s center=%s flat=%s spawn_dist=%.1f good=%s" % [
							view, str(layer_spec[0]), str(field.name), index, item, str(center), str(flat),
							distance_to_spawn, ",".join(good)])
	quit(0)


func _try(stand: Vector3, center: Vector3, field: MultiMeshInstance3D, index: int, item: String) -> bool:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, stand))
	await physics_frame
	await physics_frame
	await _aim(center)
	for frame in range(3):
		await physics_frame
		await process_frame
	var prompt := _lab.get_node("Hud/DepositPrompt") as Label
	var label := "Ortie" if item == "primitive_fiber" else "Galet"
	var verb := "cueillir" if item == "primitive_fiber" else "ramasser"
	var current: Variant = _survival.call("_ground_target")
	return prompt.text.begins_with(label) and prompt.text.contains(verb) and prompt.text.contains("F") \
		and current is Dictionary and not (current as Dictionary).is_empty() \
		and (current as Dictionary).get("field") == field and int((current as Dictionary).get("index", -1)) == index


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
