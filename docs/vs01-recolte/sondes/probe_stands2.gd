extends SceneTree

const TARGETS := {
	"pebble_fps": ["Vs01Rocks", "Pebbles_rock_07", 35],
	"pebble_tps": ["Vs01Rocks", "Pebbles_rock_09", 4],
	"nettle_extra": ["Vs01GroundCover", "Nettles_nettle_tall_a", 24],
	"nettle_fps": ["Vs01GroundCover", "Nettles_nettle_tall_a", 4],
	"pebble_other": ["Vs01Rocks", "Pebbles_rock_07", 11],
}

var _lab: Node
var _player: FpsController
var _local: LocalFpsInput
var _world: WorldItemField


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
	_world = _lab.get_node("MiningFragments") as WorldItemField
	if not _local.is_captured():
		_local.set_capture(true)
	for frame in range(6):
		await physics_frame
		await process_frame
	for key in TARGETS:
		await _debug(key)
	quit(0)


func _debug(key: String) -> void:
	var spec: Array = TARGETS[key]
	var field := (_lab.get_node(str(spec[0])) as Node).get_node(str(spec[1])) as MultiMeshInstance3D
	var poses: Array = field.get_meta("cover_local")
	var index := int(spec[2])
	var box: AABB = (field.global_transform * (poses[index] as Transform3D)) * field.multimesh.mesh.get_aabb()
	var point := box.get_center()
	var stand := _ground_point(point.x, point.z + 1.15)
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, stand))
	await physics_frame
	await physics_frame
	await _aim(point)
	for frame in range(3):
		await physics_frame
		await process_frame
	var sight: Dictionary = _world.call("aim_sight")
	var origin: Vector3 = sight["origin"]
	var eye: Vector3 = sight["eye"]
	var query_origin := PhysicsRayQueryParameters3D.create(origin, point, WorldItemField.PICKUP_MASK, [_player.get_rid()])
	var query_eye := PhysicsRayQueryParameters3D.create(eye, point, WorldItemField.PICKUP_MASK, [_player.get_rid()])
	var hit_origin := _player.get_world_3d().direct_space_state.intersect_ray(query_origin)
	var hit_eye := _player.get_world_3d().direct_space_state.intersect_ray(query_eye)
	var prompt := _lab.get_node("Hud/DepositPrompt") as Label
	print("DBG %s idx=%d point=%s stand=%s terrain_h=%.3f player=%s box=%s" % [key, index, str(point),
		str(stand), _terrain(point.x, point.z), str(_player.global_position), str(box)])
	print("  sight origin=%s eye=%s origin_dist=%.3f eye_dist=%.3f" % [str(origin), str(eye),
		origin.distance_to(point), eye.distance_to(point)])
	print("  hit_origin=", _hit_text(hit_origin, origin, point), " hit_eye=", _hit_text(hit_eye, eye, point))
	print("  prompt='", prompt.text, "' target=", _lab.get_node("PrimitiveSurvival").call("_ground_target"),
		" visible_o=", _world.ground_point_visible(origin, point), " visible_e=", _world.ground_point_visible(eye, point))
	# Sweep eye height at the stand to see whether terrain clipping explains it.
	for lift: float in [0.25, 0.5, 1.0]:
		var lifted := point + Vector3.UP * lift
		var ho := _player.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(origin, lifted, WorldItemField.PICKUP_MASK, [_player.get_rid()]))
		print("  lift=%.2f clear_origin=%s" % [lift, str(ho.is_empty())])


func _hit_text(hit: Dictionary, from: Vector3, to: Vector3) -> String:
	if hit.is_empty():
		return "CLEAR (dist=%.3f)" % from.distance_to(to)
	var collider: Object = hit.get("collider")
	var name := "?"
	if collider is Node:
		name = str((collider as Node).name)
		var parent := (collider as Node).get_parent()
		if parent != null:
			name = str(parent.name) + "/" + name
	return "HIT %s at %s (%.3f/%.3f)" % [name, str(hit.get("position")), from.distance_to(hit["position"]), from.distance_to(to)]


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
	for frame in range(3):
		await physics_frame
		await process_frame


func _ground_point(x: float, z: float) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 40.0, z), Vector3(x, -40.0, z),
		ConstructionLayers.WORLD | ConstructionLayers.CONSTRUCTIONS, [_player.get_rid()])
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		return (hit["position"] as Vector3) + Vector3.UP * 0.02
	return Vector3(x, 0.02, z)


func _terrain(x: float, z: float) -> float:
	var data: Object = _lab.get_node("Terrain3D").get("data")
	return float(data.call("get_height", Vector3(x, 0.0, z)))


func _find_button(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.contains(needle):
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button(child, needle)
		if found != null:
			return found
	return null
