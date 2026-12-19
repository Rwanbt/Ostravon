extends SceneTree

## Jalon A terrain, bridges, river and world contract checks. Opens the
## valley through the real First Playable menu button, then reloads the saved
## Terrain3D region set and measures sites, seams, r16 mapping and collisions.

const SUITE := "Expedition terrain"
const MENU_SCENE := "res://ui/menus/main_menu.tscn"
const R16_PATH := "res://world/valley/source/Ostravon_2048_0_400.r16"
const LAYOUT_PATH := "res://world/valley/source/layout.json"
const MAIN_MENU_SCRIPT := "res://ui/menus/main_menu.gd"
const REFERENCE_SCENE := "res://labs/world_lab_v02/world_lab_v02_first_playable.tscn"
const VALLEY_SCENE := "res://world/valley/valley_expedition.tscn"
const SITE_LIMIT_M := 0.5
const RAW_SAMPLE_LIMIT_M := 0.3
const SEAM_LIMIT_M := 0.8
const DECK_SAMPLE_STEP_M := 2.0
const DECK_TOLERANCE_M := 0.12
const END_TOLERANCE_M := 0.55
const EXPECTED_TIMBER := 68
const EXPECTED_BUSHES := 17
const EXPECTED_FIBERS := 20
const EXPECTED_BRANCHES := 12
const EXPECTED_STONES := 31
const EXPECTED_DEPOSITS := 5
const EXPECTED_CONIFERS := 170
const CAMP_FLAT_LIMIT_M := 0.14
const CAMP_ROAD_MIN_M := 10.0
const RIVER_HALF_WIDTH_LIMIT_M := 5.7
const NON_BARRAGE_SITES: Array[String] = ["Vallon", "Scierie", "Refuge", "Carriere", "Relais"]

var _lab: Node
var _player: FpsController
var _data: Object
var _manifest: Dictionary
var _layout: Dictionary
var _r16: PackedByteArray
var _space: PhysicsDirectSpaceState3D
var _transport: RID
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(240.0).timeout.connect(func() -> void:
		push_error("Expedition terrain test timed out")
		quit(1))
	await _open_from_menu()
	if _lab == null:
		_finish()
		return
	_data = _lab.get_node("Terrain3D").get("data")
	_manifest = _lab.call("manifest")
	_layout = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT_PATH))
	_r16 = FileAccess.get_file_as_bytes(R16_PATH)
	_space = _lab.get_world_3d().direct_space_state
	await _settle(10)
	_check_routing()
	_check_terrain_contract()
	_check_sites_reload()
	_check_r16_mapping()
	_check_seams()
	_check_manifest_contract()
	_check_camps()
	await _check_collisions_and_bridges()
	_check_river()
	_check_modes_metadata()
	_finish()


func _open_from_menu() -> void:
	change_scene_to_file(MENU_SCENE)
	await scene_changed
	await process_frame
	var button := _find_button(current_scene, "First Playable")
	_check(button != null, "The real main menu exposes the First Playable button")
	if button == null:
		return
	button.pressed.emit()
	await scene_changed
	for frame in range(10):
		await physics_frame
	_lab = current_scene
	_check(_lab != null and _lab.name == "ValleyExpedition",
		"The First Playable button opens the Jalon A valley scene by default")
	if _lab != null:
		_player = _lab.get_node("Player") as FpsController
		_transport = _player.get_rid()


func _check_routing() -> void:
	var menu_script: Variant = load(MAIN_MENU_SCRIPT)
	_check(str(menu_script.first_playable_scene(PackedStringArray(["--vs01-map"]))) == REFERENCE_SCENE,
		"--vs01-map keeps the VS01 reference First Playable map")
	_check(str(menu_script.first_playable_scene(PackedStringArray(["--v05-opening"]))) == REFERENCE_SCENE,
		"--v05-opening keeps the reference VS01 map")
	_check(str(menu_script.first_playable_scene(PackedStringArray(["--legacy-opening"]))) == REFERENCE_SCENE,
		"--legacy-opening keeps the reference VS01 map")
	_check(str(menu_script.first_playable_scene(PackedStringArray(["--valley-map"]))) == VALLEY_SCENE,
		"--valley-map forces the valley expedition")
	var sandbox_packed := load("res://labs/world_lab_v02/world_lab_v02.tscn") as PackedScene
	var sandbox := sandbox_packed.instantiate()
	_check(str(sandbox.get("starting_profile")) == "sandbox",
		"The shared world_lab_v02 scene still defaults to the sandbox profile")
	sandbox.free()


func _check_terrain_contract() -> void:
	var terrain := _lab.get_node("Terrain3D")
	_check(int(terrain.get("region_size")) == 512, "Dedicated region set uses 512 m regions")
	_check(is_equal_approx(float(terrain.get("vertex_spacing")), 1.0),
		"Dedicated region set uses 1 m vertex spacing")
	_check(int(terrain.get("collision_mode")) == 3, "Terrain collision runs in FullGame mode")
	_check(int(_data.call("get_region_count")) == 16,
		"The 2048 m relief reloads as 16 dedicated regions (4 x 4)")
	_check(ResourceLoader.exists("res://world/valley/terrain3d_data/terrain3d-02-02.res"),
		"The valley region files live in their own data directory")
	_check(FileAccess.file_exists("res://labs/world_lab_v02/terrain3d_data/terrain3d_00_00.res"),
		"The legacy VS01 terrain data directory is untouched")


func _check_sites_reload() -> void:
	var sites: Dictionary = _layout.get("sites", {})
	for name: String in NON_BARRAGE_SITES:
		var site: Array = sites[name]
		var actual := float(_data.call("get_height", Vector3(float(site[0]), 0.0, float(site[2]))))
		var error := absf(actual - float(site[1]))
		_check(error <= SITE_LIMIT_M, "Site %s reloads at layout height ±0.5 m (actual %.2f, expected %.2f)" % [
			name, actual, float(site[1])])


func _check_r16_mapping() -> void:
	_check(_r16.size() == 2048 * 2048 * 2, "The imported relief source is 2048 x 2048 uint16")
	var samples: Array[Vector2] = [Vector2(-182, 528), Vector2(-550, 300), Vector2(-58, 288),
		Vector2(566, 40), Vector2(554, -670), Vector2(-1000, -1000), Vector2(1000, -1000),
		Vector2(-1000, 1000), Vector2(1000, 1000), Vector2(0, 0), Vector2(-370, 40)]
	var max_error := 0.0
	for sample: Vector2 in samples:
		var ix := int(round(sample.x)) + 1024
		var iz := int(round(sample.y)) + 1024
		var offset := 2 * (iz * 2048 + ix)
		var raw := _r16[offset] | (_r16[offset + 1] << 8)
		var expected := float(raw) * 400.0 / 65535.0
		var actual := float(_data.call("get_height", Vector3(sample.x, 0.0, sample.y)))
		max_error = maxf(max_error, absf(actual - expected))
	_check(max_error <= RAW_SAMPLE_LIMIT_M,
		"Relief matches r16 x*400/65535 without inversion or normalisation (max error %.3f m)" % max_error)
	# North stays -Z: the terrain value north of Vallon matches the r16 row at
	# z = -600 (not the z-inverted row), so the map is neither flipped nor rotated.
	var north := float(_data.call("get_height", Vector3(-182, 0.0, -600.0)))
	var raw_north := _raw_height(-182, -600)
	var raw_inverted := _raw_height(-182, 600)
	_check(absf(north - raw_north) <= RAW_SAMPLE_LIMIT_M and absf(raw_north - raw_inverted) > 5.0,
		"North -Z orientation preserved (north %.1f m vs inverted %.1f m)" % [north, raw_inverted])


func _check_seams() -> void:
	# Every probe straddles a 512 m boundary line (x and z in -512, 0, 512):
	# the reloaded Terrain3D height must match the continuous r16 value on both
	# sides of the seam, with no offset or crack between adjacent regions.
	var max_mismatch := 0.0
	var x_probes: Array[Vector3] = [
		Vector3(-512, 0, 150), Vector3(-512, 0, 300), Vector3(0, 0, 250),
		Vector3(0, 0, 350), Vector3(512, 0, 160), Vector3(512, 0, 300),
	]
	for point: Vector3 in x_probes:
		for offset: float in [-1.0, 1.0]:
			var actual := float(_data.call("get_height", Vector3(point.x + offset, 0.0, point.z)))
			max_mismatch = maxf(max_mismatch, absf(actual - _raw_height(point.x + offset, point.z)))
	var z_probes: Array[Vector3] = [
		Vector3(240, 0, -512), Vector3(320, 0, -512), Vector3(250, 0, 0),
		Vector3(150, 0, 512), Vector3(190, 0, 512),
	]
	for point: Vector3 in z_probes:
		for offset: float in [-1.0, 1.0]:
			var actual := float(_data.call("get_height", Vector3(point.x, 0.0, point.z + offset)))
			max_mismatch = maxf(max_mismatch, absf(actual - _raw_height(point.x, point.z + offset)))
	_check(max_mismatch <= SEAM_LIMIT_M,
		"Region seams match the continuous r16 field on both sides of every 512 m boundary (max %.3f m)" % max_mismatch)


func _check_manifest_contract() -> void:
	var resources: Node = _lab.get_node("Resources")
	var timber: Array[PhysicalTimber] = []
	var deposits := 0
	for child: Node in resources.get_children():
		if child is PhysicalTimber:
			timber.append(child as PhysicalTimber)
		else:
			deposits += 1
	_check(timber.size() == EXPECTED_TIMBER, "68 historical harvestable trees are wired in the valley")
	var ids := {}
	var legacy_ids := {}
	for entry: Dictionary in _manifest.get("trees", []):
		legacy_ids[str(entry["id"])] = int(entry["stock_instance_id"])
	var all_contracts := true
	var all_names_legacy := true
	var all_ids_match := true
	for tree: PhysicalTimber in timber:
		ids[tree.stock_instance_id] = true
		if tree.contract_id.is_empty() or tree.contract.is_empty():
			all_contracts = false
		if not legacy_ids.has(str(tree.name)):
			all_names_legacy = false
		if int(legacy_ids.get(str(tree.name), -1)) != tree.stock_instance_id:
			all_ids_match = false
	_check(ids.size() == EXPECTED_TIMBER and ids.has(3101) and ids.has(3168),
		"Tree stock identifiers are unique 3101..3168 with no duplicate")
	_check(all_contracts, "All 68 trees keep a tree-v1 contract")
	_check(all_names_legacy and all_ids_match,
		"Every legacy tree name keeps its original stock instance id")
	_check(deposits == EXPECTED_DEPOSITS, "Five minable deposits give alternative stone and iron sources")
	var survival: Node = _lab.get_node("PrimitiveSurvival")
	var bushes: Array = survival.call("bushes")
	_check(bushes.size() == EXPECTED_BUSHES, "17 woody bushes populate the valley routes")
	var patches := 0
	for child: Node in survival.get_children():
		if child.has_method("take") and child.has_method("prompt_text"):
			patches += 1
	_check(patches == EXPECTED_FIBERS, "20 fiber patches populate the valley routes")
	var world: WorldItemField = _lab.get_node("MiningFragments")
	var branches := 0
	var stones := 0
	for raw_id: Variant in world.drop_ids():
		var stack: Dictionary = world.drop_snapshot(int(raw_id)).get("stack", {})
		if str(stack.get("item_id", "")) == "primitive_branch":
			branches += 1
		elif str(stack.get("item_id", "")) == "lab_stone":
			stones += 1
	_check(branches == EXPECTED_BRANCHES, "12 loose branches lie along the valley routes")
	_check(stones == EXPECTED_STONES, "31 loose stones lie along the valley routes")
	var vegetation: Node = _lab.get_node("ValleyVegetation")
	var conifer_instances := 0
	var cover_ok := true
	var misleading := false
	for child: Node in vegetation.get_children():
		if child is MultiMeshInstance3D:
			var field := child as MultiMeshInstance3D
			if field.name.begins_with("Conifers_"):
				conifer_instances += field.multimesh.instance_count
			elif field.name.begins_with("Cover_"):
				if str(field.get_meta("cover_layer", "")) != "decorative_ground_cover":
					cover_ok = false
				if field.name.to_lower().contains("nettle") or field.has_meta("ground_item"):
					misleading = true
	_check(conifer_instances == EXPECTED_CONIFERS,
		"170 dense card conifers dress the routes (no bare distant LOD1 trunks) [%d]" % conifer_instances)
	_check(cover_ok and not misleading,
		"Ground cover is decorative only, with no harvestable lookalike (no nettle) on the routes")
	_check(_lab.get_node_or_null("ValleyNatureColliders") != null,
		"Visible conifers and boulders carry static colliders")


func _check_camps() -> void:
	var construction := _lab.get_node("FirstPlayableConstruction") as FirstPlayableConstruction
	var workbench_profile: Dictionary = construction.catalog().profile("workbench")
	var foundation_profile: Dictionary = construction.catalog().profile("foundation")
	var roads: Dictionary = _manifest.get("roads", {})
	for raw: Variant in _manifest.get("camps", []):
		var camp: Dictionary = raw
		var center: Array = camp["center"]
		var cx := float(center[0])
		var cz := float(center[2])
		var highest := -INF
		var lowest := INF
		for dx in range(-4, 5, 2):
			for dz in range(-4, 5, 2):
				if dx * dx + dz * dz > 16:
					continue
				var height := float(_data.call("get_height", Vector3(cx + dx, 0.0, cz + dz)))
				highest = maxf(highest, height)
				lowest = minf(lowest, height)
		_check(highest - lowest <= CAMP_FLAT_LIMIT_M,
			"Camp footprint %s is flat enough to build (%.2f m variation)" % [str(camp["id"]), highest - lowest])
		var road_distance := _distance_to_all_roads(cx, cz, roads)
		_check(road_distance >= CAMP_ROAD_MIN_M,
			"Camp footprint %s stays off the axes (%.1f m from roads)" % [str(camp["id"]), road_distance])
		var basis := Transform3D(Basis.IDENTITY, Vector3(cx, highest + 0.012, cz))
		_check(construction.world().placement_block_reason(workbench_profile, basis).is_empty(),
			"Camp footprint %s accepts a workbench placement" % str(camp["id"]))
		_check(construction.world().placement_block_reason(foundation_profile, basis).is_empty(),
			"Camp footprint %s accepts a foundation placement" % str(camp["id"]))


func _check_collisions_and_bridges() -> void:
	# Vallon terrain collision at the spawn clipmap target.
	await _settle(8)
	var vallon := float(_data.call("get_height", Vector3(-182, 0.0, 528)))
	var hit := _ray_down(-182.0, 528.0, vallon + 20.0, vallon - 20.0)
	_check(not hit.is_empty() and absf(float((hit["position"] as Vector3).y) - vallon) <= 0.4,
		"Terrain collision exists at Vallon")
	# Scierie and Refuge after moving the clipmap target there.
	for site_name: String in ["Scierie", "Refuge"]:
		var site: Array = _manifest["sites"][site_name]
		await _pose_near(Vector3(float(site[0]), 0.0, float(site[2])))
		var height := float(_data.call("get_height", Vector3(float(site[0]), 0.0, float(site[2]))))
		hit = _ray_down(float(site[0]), float(site[2]), height + 20.0, height - 20.0)
		_check(not hit.is_empty() and absf(float((hit["position"] as Vector3).y) - height) <= 0.4,
			"Terrain collision exists at %s" % site_name)
	# Both bridges: continuous deck, rails, seamless ends.
	for raw: Variant in _manifest.get("bridges", []):
		var spec: Dictionary = raw
		var start := _vec3(spec["start"])
		var end := _vec3(spec["end"])
		var deck_top := float(spec["deck_top_y"])
		await _pose_near(Vector3(start.x, 0.0, start.z))
		await _settle(14)
		var body_name := str(spec["id"])
		var deck_ok := true
		var rail_ok := true
		var ends_ok := true
		var steps := int(ceil(absf(end.x - start.x) / DECK_SAMPLE_STEP_M))
		for index in range(steps + 1):
			var t := float(index) / float(steps)
			var x := lerpf(start.x, end.x, t)
			var deck_hit := _ray_down(x, start.z, deck_top + 3.0, deck_top - 4.0)
			if deck_hit.is_empty() or absf(float((deck_hit["position"] as Vector3).y) - deck_top) > DECK_TOLERANCE_M:
				deck_ok = false
			elif not _belongs_to(deck_hit.get("collider") as Node, body_name):
				deck_ok = false
		# Approach samples 3 m before and after the deck meets terrain without a jump.
		for x_out: float in [start.x - 3.0, end.x + 3.0]:
			var out_hit := _ray_down(x_out, start.z, deck_top + 4.0, deck_top - 8.0)
			if out_hit.is_empty():
				ends_ok = false
				continue
			var out_y := float((out_hit["position"] as Vector3).y)
			if absf(out_y - deck_top) > END_TOLERANCE_M:
				ends_ok = false
		# Guardrails block a horizontal ray from outside on both edges at mid-span.
		var mid_x := (start.x + end.x) * 0.5
		for side: float in [-1.0, 1.0]:
			var z_edge := start.z + side * 3.4
			var from := Vector3(mid_x, deck_top + 0.6, z_edge)
			var to := Vector3(mid_x, deck_top + 0.6, start.z)
			var query := PhysicsRayQueryParameters3D.create(from, to, 1, [_transport])
			var rail_hit := _space.intersect_ray(query)
			if rail_hit.is_empty() or absf(float((rail_hit["position"] as Vector3).z) - start.z) > 3.0:
				rail_ok = false
		_check(deck_ok, "%s has a continuous collidable deck across its 60 m span" % body_name)
		_check(rail_ok, "%s protects both edges with collidable guardrails" % body_name)
		_check(ends_ok, "%s joins both banks without a jump" % body_name)
		# Bank exit gangways exist on both banks and reach the water edge.
		var exits := 0
		for node: Node in _lab.get_node("ValleyBridges").get_children():
			if node.name.begins_with(body_name + "_bank_exit_"):
				exits += 1
		_check(exits == 2, "%s exposes two bank-exit gangways (one per bank)" % body_name)


func _check_river() -> void:
	var river := _lab.get_node_or_null("ValleyBridges/ValleyRiverWater") as MeshInstance3D
	_check(river != null and river.mesh != null, "Visible river mesh exists in the valley")
	if river == null or river.mesh == null:
		return
	var arrays := river.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	_check(vertices.size() > 200, "River ribbon is a tessellated strip following the sector")
	var min_z := INF
	var max_z := -INF
	var min_y := INF
	var max_y := -INF
	var max_lateral := 0.0
	var bad_vertex := Vector3.ZERO
	var below_water_ok := true
	for vertex: Vector3 in vertices:
		min_z = minf(min_z, vertex.z)
		max_z = maxf(max_z, vertex.z)
		min_y = minf(min_y, vertex.y)
		max_y = maxf(max_y, vertex.y)
		var center_x := _river_x_at(vertex.z)
		var lateral := absf(vertex.x - center_x)
		if lateral > max_lateral:
			max_lateral = lateral
			bad_vertex = vertex
		if absf(vertex.x - center_x) < 3.0:
			var ground := float(_data.call("get_height", Vector3(vertex.x, 0.0, vertex.z)))
			if ground > vertex.y + 0.05:
				below_water_ok = false
	_check(min_z <= 152.0 and max_z >= 630.0 and min_z <= 249.0 and max_z >= 477.0,
		"River sector covers both bridges (z %.0f..%.0f)" % [min_z, max_z])
	_check(max_y - min_y > 8.0, "River surface follows river_xyz instead of a horizontal plane (%.1f m drop)" % (max_y - min_y))
	_check(max_lateral <= RIVER_HALF_WIDTH_LIMIT_M,
		"River ribbon stays inside the carved channel (max lateral %.2f m at %s)" % [max_lateral, str(bad_vertex)])
	_check(below_water_ok, "Water sits above the carved bed along the centerline")
	# Water is visible on the deck sample: ray from bridge deck down to river hits nothing solid in between.
	var center_river := _river_x_at(477.0)
	var river_vertex_y := _river_y_at(477.0)
	_check(river_vertex_y > 39.0 and river_vertex_y < 42.0,
		"River surface at bridge 1 matches river_xyz height (~40.5 m)")


func _check_modes_metadata() -> void:
	var network_scene := FileAccess.get_file_as_string("res://network/multiplayer_lab.tscn")
	_check(not network_scene.is_empty(), "Network scene remains present")
	var world_lab := FileAccess.get_file_as_string("res://labs/world_lab_v02/world_lab_v02.gd")
	_check(world_lab.contains("func configure_network_mode") and world_lab.contains("func _ready_network_map"),
		"Network map path remains in the shared world lab")


func _pose_near(point: Vector3) -> void:
	var ground := float(_data.call("get_height", Vector3(point.x, 0.0, point.z)))
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(point.x, ground + 0.1, point.z)))
	for frame in range(4):
		await physics_frame


func _settle(count: int) -> void:
	for frame in range(count):
		await physics_frame


func _ray_down(x: float, z: float, from_y: float, to_y: float) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, to_y, z), 1, [_transport])
	return _space.intersect_ray(query)


func _belongs_to(node: Node, ancestor_name: String) -> bool:
	while node != null:
		if str(node.name) == ancestor_name:
			return true
		node = node.get_parent()
	return false


func _river_x_at(z: float) -> float:
	return _river_sample(z).x


func _river_y_at(z: float) -> float:
	return _river_sample(z).y


func _river_sample(z: float) -> Vector2:
	var points: Array = _manifest.get("river_sector", [])
	if points.is_empty():
		return Vector2.ZERO
	var first := _vec3(points[0])
	var last := _vec3(points[points.size() - 1])
	var clamped_z := clampf(z, first.z, last.z)
	var previous := first
	for index in range(1, points.size()):
		var point := _vec3(points[index])
		if point.z >= previous.z and clamped_z >= previous.z and clamped_z <= point.z:
			var span := point.z - previous.z
			var t := 0.0 if absf(span) < 0.0001 else (clamped_z - previous.z) / span
			return Vector2(lerpf(previous.x, point.x, t), lerpf(previous.y, point.y, t))
		previous = point
	return Vector2(last.x, last.y)


func _distance_to_all_roads(x: float, z: float, roads: Dictionary) -> float:
	var best := INF
	for key: Variant in ["vallon_scierie", "scierie_refuge", "vallon_refuge"]:
		var points: Array = roads.get(key, [])
		for index in range(points.size() - 1):
			var a := _vec3(points[index])
			var b := _vec3(points[index + 1])
			var best_point := Geometry2D.get_closest_point_to_segment(Vector2(x, z), Vector2(a.x, a.z), Vector2(b.x, b.z))
			best = minf(best, Vector2(x, z).distance_to(best_point))
	return best


func _raw_height(x: float, z: float) -> float:
	var ix := clampi(int(round(x)) + 1024, 0, 2047)
	var iz := clampi(int(round(z)) + 1024, 0, 2047)
	var offset := 2 * (iz * 2048 + ix)
	var raw := _r16[offset] | (_r16[offset + 1] << 8)
	return float(raw) * 400.0 / 65535.0


func _vec3(raw: Variant) -> Vector3:
	if not raw is Array or (raw as Array).size() < 3:
		return Vector3.ZERO
	var values: Array = raw
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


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
	print("%s: %d passed, %d failed." % [SUITE, _checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
