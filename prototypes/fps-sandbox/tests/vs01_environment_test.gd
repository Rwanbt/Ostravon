extends SceneTree

## VS01 environment contract: real Poly Haven nature layers, card conifers,
## distinct decorative tree metadata, Station 07 placement clear of gameplay
## trees/resources, Terrain3D palette, sky and collision sanity.
##
## Run after opening through the real menu:
##   godot --headless --path prototypes/fps-sandbox --fixed-fps 120 \
##       --script res://tests/vs01_environment_test.gd
## Optional user args: `-- --v05-opening` or `-- --legacy-opening` verify that
## the VS01 dressing stays unmounted in the preserved openings.

const MENU_SCENE := "res://ui/menus/main_menu.tscn"
const MENU_LABEL := "First Playable"
const Opening = preload("res://labs/world_lab_v02/first_playable_region.gd")
const Edge = preload("res://labs/world_lab_v02/forest_edge.gd")
const TRAIL_POINTS: Array[Vector2] = [Vector2(0, 0), Vector2(16, 16), Vector2(38, 32), Vector2(50, 36)]
const RUIN_SLAB := Rect2(-18.1, 19.5, 13.6, 8.0)
const RUIN_SIGHT_END := Vector2(-12.0, 19.5)
const VS01_NODES: Array[String] = ["Vs01Forest", "Vs01GroundCover", "Vs01Rocks", "Vs01Deadwood",
	"Vs01Industrial", "Vs01Colliders"]

var _lab: Node
var _checks := 0
var _failures := 0
var _legacy := false
var _spawn := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_legacy = OS.get_cmdline_user_args().has("--legacy-opening") \
		or OS.get_cmdline_user_args().has("--v05-opening")
	await _open_from_menu()
	if _lab == null:
		_finish()
		return
	_spawn = (_lab.get_node("Spawn") as Marker3D).global_position
	if _legacy:
		_check_legacy_absent()
		_finish()
		return
	_check_layers_and_contracts()
	_check_ground_cover_and_rocks()
	_check_station_clearance()
	_check_palette_sky_and_colliders()
	await _check_cover_reconcile()
	_finish()


func _open_from_menu() -> void:
	change_scene_to_file(MENU_SCENE)
	await scene_changed
	await process_frame
	var button := _find_button(current_scene, MENU_LABEL)
	_check(button != null, "The real menu exposes First Playable")
	if button == null:
		return
	button.pressed.emit()
	await scene_changed
	for frame in range(16):
		await physics_frame
	_lab = current_scene
	_check(_lab != null and _lab.name == "WorldLabV02FirstPlayable", "First Playable opens from the menu")


func _check_legacy_absent() -> void:
	for node_name: String in VS01_NODES:
		_check(_lab.get_node_or_null(node_name) == null, "%s stays unmounted in preserved openings" % node_name)
	var env := (_lab.get_node("WorldEnvironment") as WorldEnvironment).environment
	_check(env.sky == null or not env.sky.sky_material is PanoramaSkyMaterial,
		"Preserved openings keep their original procedural sky")


func _check_layers_and_contracts() -> void:
	for node_name: String in VS01_NODES:
		_check(_lab.get_node_or_null(node_name) != null, "VS01 mounts %s in the default opening" % node_name)
	var forest := _lab.get_node_or_null("Vs01Forest") as Node3D
	if forest == null:
		return
	_check(str(forest.get_meta("tree_role", "")) == "decorative_visual"
		and str(forest.get_meta("harvest_contract", "x")) == "",
		"Vs01Forest declares the decorative visual role and owns no harvest contract")
	var records: Array = forest.get_meta("decorative_tree_records", [])
	var firs := 0
	var young := 0
	var fir_guide_count := 0
	var young_guide_count := 0
	var bad_role := 0
	var bad_harvest := 0
	var bad_spacing := 0
	var names := {}
	var timber_names := {}
	for child: Node in (_lab.get_node("Resources") as Node).get_children():
		if child is PhysicalTimber:
			timber_names[str(child.name)] = true
	for child: Node in forest.get_children():
		if not child is MultiMeshInstance3D:
			continue
		var field := child as MultiMeshInstance3D
		if str(field.name).contains("DecorativeFirs_"):
			fir_guide_count += field.multimesh.instance_count
		elif str(field.name).contains("DecorativeYoung_"):
			young_guide_count += field.multimesh.instance_count
	for record: Dictionary in records:
		if str(record.get("tree_role", "")) != "decorative_visual":
			bad_role += 1
		if not record.has("harvest_contract") or str(record["harvest_contract"]) != "" \
				or not bool(record.get("convertible", false)):
			bad_harvest += 1
		names[str(record["id"])] = true
		var pos: Array = record["position"]
		var rel := Vector2(float(pos[0]) - _spawn.x, float(pos[2]) - _spawn.z)
		var kind := str(record["kind"])
		if kind == "fir":
			firs += 1
			if _opening_clearance(rel) < 2.9 or _trail_clearance(rel) < 4.0 or RUIN_SLAB.grow(2.8).has_point(rel):
				bad_spacing += 1
			if _sight_distance(rel) < 6.2:
				bad_spacing += 1
		else:
			young += 1
			if _opening_clearance(rel) < 2.2 or _trail_clearance(rel) < 2.8 or RUIN_SLAB.grow(2.2).has_point(rel):
				bad_spacing += 1
	_check(firs >= 45 and fir_guide_count == firs, "VS01 plants %d lush card firs (guide=%d)" % [firs, fir_guide_count])
	_check(young >= 12 and young_guide_count == young, "VS01 plants %d young trees (guide=%d)" % [young, young_guide_count])
	_check(records.size() == firs + young and names.size() == records.size(),
		"Decorative tree records are unique and match the rendered guides")
	_check(bad_role == 0 and bad_harvest == 0, "Every decorative tree carries the visual role, empty harvest contract and convertible seam")
	for name: String in names:
		if timber_names.has(name):
			bad_harvest += 1
	_check(bad_harvest == 0, "Decorative tree ids never collide with PhysicalTimber resources")
	_check(bad_spacing == 0, "Decorative trees keep trail, resource, station, sight-wedge and clearing reservations")
	var tuned_cutout := 0
	for child: Node in forest.get_children():
		if child is MultiMeshInstance3D and str(child.name).contains("DecorativeFirs_"):
			var mesh := (child as MultiMeshInstance3D).multimesh.mesh
			for surface in mesh.get_surface_count():
				var material := mesh.surface_get_material(surface) as StandardMaterial3D
				if material != null and material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR \
						and material.cull_mode == BaseMaterial3D.CULL_DISABLED:
					tuned_cutout += 1
	_check(tuned_cutout >= 6, "Card fir needles render as double-sided alpha-scissor cutout")


func _check_ground_cover_and_rocks() -> void:
	var cover := _lab.get_node_or_null("Vs01GroundCover")
	var ferns := 0
	var moss := 0
	var total := 0
	var bad_cover_meta := 0
	for child: Node in cover.get_children():
		var field := child as MultiMeshInstance3D
		if field == null or field.multimesh == null:
			bad_cover_meta += 1
			continue
		var count := field.multimesh.instance_count
		total += count
		if str(field.name).begins_with("Ferns_"):
			ferns += count
		if str(field.name).begins_with("Moss_"):
			moss += count
		var roots: PackedVector2Array = field.get_meta("cover_roots", PackedVector2Array())
		if roots.size() != count or field.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF \
				or field.visibility_range_end > 46.01:
			bad_cover_meta += 1
		for index in range(0, roots.size(), 17):
			var rel := roots[index] - Vector2(_spawn.x, _spawn.z)
			if _opening_clearance(rel) < 1.55 or RUIN_SLAB.grow(0.1).has_point(rel):
				bad_cover_meta += 1
	_check(ferns >= 320, "Vs01GroundCover scatters %d real Poly Haven ferns" % ferns)
	_check(total >= 820 and moss >= 150, "Vs01GroundCover layers %d plants including %d moss clumps" % [total, moss])
	_check(bad_cover_meta == 0, "Ground cover batches are shadowless, fade before 46 m and keep opening resources/station slab clear")
	var rocks := _lab.get_node_or_null("Vs01Rocks")
	var big_rocks := 0
	var pebbles := 0
	for child: Node in rocks.get_children():
		if child is MultiMeshInstance3D:
			if str(child.name).begins_with("Pebbles_"):
				pebbles += (child as MultiMeshInstance3D).multimesh.instance_count
			else:
				big_rocks += (child as MultiMeshInstance3D).multimesh.instance_count
	_check(big_rocks >= 18 and pebbles >= 60, "Vs01Rocks places %d real mossy rocks/boulders and %d pebbles" % [big_rocks, pebbles])
	_check(_lab.get_node("Vs01Deadwood").get_child_count() >= 6, "Vs01Deadwood mounts dead trunks and branch debris")


func _check_station_clearance() -> void:
	var station := _lab.get_node_or_null("Vs01Industrial/PumpingStation07") as Node3D
	_check(station != null, "Station 07 is mounted under Vs01Industrial")
	if station != null:
		_check(absf(station.global_position.x - (_spawn.x - 12.0)) < 0.05
			and absf(station.global_position.z - (_spawn.z + 23.5)) < 0.05,
			"Station 07 stands in the cleared opening west of the trail")
		var data: Object = _lab.get_node("Terrain3D").get("data")
		var ground := float(data.call("get_height", Vector3(_spawn.x - 12.0, 0.0, _spawn.z + 23.5)))
		_check(absf(station.global_position.y - (ground + 0.55)) < 0.03,
			"Station slab sits at the authored lift above Terrain3D")
	var timbers: Array[Vector2] = []
	for child: Node in (_lab.get_node("Resources") as Node).get_children():
		if child is PhysicalTimber:
			var p := (child as Node3D).global_position
			timbers.append(Vector2(p.x - _spawn.x, p.z - _spawn.z))
	for pin: Vector2 in Edge.PINS:
		timbers.append(pin)
	var inside := 0
	for point: Vector2 in timbers:
		if RUIN_SLAB.grow(0.15).has_point(point):
			inside += 1
	_check(inside == 0, "No harvestable edge or manifest tree grows through the station footprint")
	var collider_shapes := 0
	var station_shapes := 0
	for child: Node in (_lab.get_node("Vs01Colliders") as Node).get_children():
		if child is CollisionShape3D and (child as CollisionShape3D).shape is BoxShape3D:
			collider_shapes += 1
			var box := ((child as CollisionShape3D).shape as BoxShape3D).size
			if box.y > 1.8 and (child as Node3D).position.y > 0.2 and (child as Node3D).position.y < 5.0:
				station_shapes += 1
	_check(collider_shapes >= 90, "VS01 adds %d simplified box colliders for visible trunks, rocks, logs and the station" % collider_shapes)
	_check(station_shapes >= 5, "Station columns/colliders are physically represented")


func _check_palette_sky_and_colliders() -> void:
	var terrain := _lab.get_node("Terrain3D")
	var assets: Variant = terrain.get("assets")
	var texture_list: Array = assets.get("texture_list")
	_check(texture_list.size() == 3, "The terrain keeps three compatible texture slots")
	if texture_list.size() == 3:
		var first := texture_list[0] as Terrain3DTextureAsset
		var second := texture_list[1] as Terrain3DTextureAsset
		var third := texture_list[2] as Terrain3DTextureAsset
		_check(first.get_albedo_texture().resource_path.contains("vs01/terrain/forest_floor_albedo.jpg")
			and second.get_albedo_texture().resource_path.contains("vs01/terrain/wet_earth_albedo.jpg")
			and third.get_albedo_texture().resource_path.contains("vs01/terrain/rock_albedo.jpg"),
			"Terrain3D uses the VS01 mossy floor, wet earth and lichen rock palette")
	var env := (_lab.get_node("WorldEnvironment") as WorldEnvironment).environment
	_check(env.sky != null and env.sky.sky_material is PanoramaSkyMaterial
		and (env.sky.sky_material as PanoramaSkyMaterial).panorama.resource_path.contains("misty_pines_2k.hdr"),
		"The default opening uses the forest HDRI sky")
	_check(absf(env.fog_light_energy - 0.75) < 0.01 and env.glow_enabled,
		"VS01 adds misty fog energy and subtle atmospheric glow while keeping the graded V0.5.1 values")
	var spawn_inside := false
	for child: Node in (_lab.get_node("Vs01Colliders") as Node).get_children():
		if child is CollisionShape3D and (child as CollisionShape3D).shape is BoxShape3D:
			var shape := child as CollisionShape3D
			var box := (shape.shape as BoxShape3D).size
			for family: Array in Opening.POINTS.values():
				for drop: Vector2 in family:
					var local := Vector2(drop.x + _spawn.x, drop.y + _spawn.z)
					var rel := local - Vector2(shape.global_position.x, shape.global_position.z)
					if absf(rel.x) < box.x * 0.45 and absf(rel.y) < box.z * 0.45:
						spawn_inside = true
	_check(not spawn_inside, "No VS01 box collider swallows an opening resource pickup")


func _check_cover_reconcile() -> void:
	var cover := _lab.get_node_or_null("Vs01GroundCover") as Node3D
	if cover == null or cover.get_child_count() == 0:
		_check(false, "Vs01GroundCover exists for construction hiding")
		return
	var field := cover.get_child(0) as MultiMeshInstance3D
	var roots: PackedVector2Array = field.get_meta("cover_roots")
	var originals: Array = field.get_meta("cover_local")
	var probe := roots[0]
	var footprint := {"center": probe, "axis_x": Vector2(1, 0), "axis_z": Vector2(0, 1), "half": Vector2(0.8, 0.8)}
	var real_render := DisplayServer.get_name() != "headless"
	var batch := field.multimesh
	var original_pose: Transform3D = originals[0]
	var hidden := Edge.reconcile_cover(cover, [footprint])
	var real_hidden_ok := true
	if real_render:
		var hidden_pose := batch.get_instance_transform(0)
		real_hidden_ok = hidden_pose.basis.x.length_squared() + hidden_pose.basis.y.length_squared() \
			+ hidden_pose.basis.z.length_squared() < 0.000001
	_check(hidden >= 1 and (field.get_meta("cover_hidden") as PackedByteArray)[0] == 1 and real_hidden_ok,
		"VS01 real flora hides under a construction footprint")
	Edge.reconcile_cover(cover, [])
	var restored: PackedByteArray = field.get_meta("cover_hidden")
	var restored_ok := restored.size() == roots.size()
	for flag in restored:
		if flag != 0:
			restored_ok = false
	if real_render:
		var restored_pose := batch.get_instance_transform(0)
		if restored_pose.origin.distance_to(original_pose.origin) > 0.001 \
				or not restored_pose.basis.is_equal_approx(original_pose.basis):
			restored_ok = false
	_check(restored_ok and (field.get_meta("cover_local") as Array).size() == originals.size(),
		"VS01 real flora restores unchanged after footprint removal")
	await process_frame


func _trail_clearance(point: Vector2) -> float:
	var best := INF
	for index in range(TRAIL_POINTS.size() - 1):
		best = minf(best, point.distance_to(
			Geometry2D.get_closest_point_to_segment(point, TRAIL_POINTS[index], TRAIL_POINTS[index + 1])))
	return best


func _opening_clearance(point: Vector2) -> float:
	var best := INF
	for family: Array in Opening.POINTS.values():
		for drop: Vector2 in family:
			best = minf(best, point.distance_to(drop))
	return best


func _sight_distance(point: Vector2) -> float:
	return point.distance_to(Geometry2D.get_closest_point_to_segment(point, Vector2.ZERO, RUIN_SIGHT_END))


func _find_button(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.contains(needle):
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button(child, needle)
		if found != null:
			return found
	return null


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
	print("VS01 environment: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
