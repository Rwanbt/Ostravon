extends SceneTree

## Real-scene control for V0.5.1 "La lisière du relais": opens the true First
## Playable through the main menu and checks the opening modes, the twenty
## added pines (ids 3149..3168), Terrain3D heights, residual colliders, the
## undergrowth batches and AABBs, the three added variants felled, cut and
## recovered with real inputs, a foundation rebuilt in the clearing, cover
## hidden under a forest foundation and restored on dismantling, plus sandbox
## and network preservation. Run with `-- --v05-opening` or `-- --legacy-opening`
## to check the preserved openings.

const MENU_SCENE := "res://ui/menus/main_menu.tscn"
const MENU_LABEL := "First Playable"
const Edge = preload("res://labs/world_lab_v02/forest_edge.gd")
const Opening = preload("res://labs/world_lab_v02/first_playable_region.gd")
const TimberPlan = preload("res://labs/world_lab_v02/first_playable_timber.gd")
const Land = preload("res://labs/world_lab/world_lab_terrain.gd")
const TIMEOUT_SECONDS := 420.0
const EDGE_COUNT := 20
const EDGE_FIRST_ID := 3149
const HISTORICAL_IDS := 48
const FIRST_STOCK_ID := 3101
const COVER_MARGIN := 0.22
const BUILD_REACH_MARGIN := 0.35

var _lab: Node
var _player: FpsController
var _local: LocalFpsInput
var _world: WorldItemField
var _bag: InventoryContainer
var _overlay: CanvasLayer
var _survival: Node
var _construction: FirstPlayableConstruction
var _crafting: CraftingPanel
var _equipment: InventoryToolEquipment
var _presentation: FpsPresentation
var _terrain_data: Object
var _spawn := Vector3.ZERO
var _legacy := false
var _v05 := false
var _v051 := false
var _checks := 0
var _failures := 0
var _next_grant_id := 9300


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(TIMEOUT_SECONDS).timeout.connect(func() -> void:
		push_error("First Playable V0.5.1 lisiere test timed out.")
		quit(1))
	var args := OS.get_cmdline_user_args()
	_legacy = args.has("--legacy-opening")
	_v05 = args.has("--v05-opening")
	_v051 = not _legacy and not _v05
	await _open_from_menu()
	if _lab == null:
		_finish()
		return
	_bind_session()
	_check_mode_presentation()
	_check_undergrowth()
	_check_timber_and_ids()
	_check_resource_views()
	if _v051:
		await _check_added_variants_felled()
		await _check_foundations_and_cover()
	else:
		_check_preserved_scene()
	await _check_sandbox_and_network()
	_finish()


func _open_from_menu() -> void:
	change_scene_to_file(MENU_SCENE)
	await scene_changed
	await process_frame
	var button := _find_button(current_scene, MENU_LABEL)
	_check(button != null, "The real main menu exposes First Playable")
	if button == null:
		return
	button.pressed.emit()
	await scene_changed
	for frame in range(8):
		await physics_frame
	_lab = current_scene
	_check(_lab != null and _lab.name == "WorldLabV02FirstPlayable",
		"First Playable opens from the main menu")


func _bind_session() -> void:
	_player = _lab.get_node("Player") as FpsController
	_local = _lab.get_node("Player/LocalInput") as LocalFpsInput
	_world = _lab.get_node("MiningFragments") as WorldItemField
	_overlay = _lab.get_node("MiningInventory") as CanvasLayer
	_bag = _overlay.inventory_bag()
	_equipment = _overlay.tool_equipment()
	_survival = _lab.get_node("PrimitiveSurvival")
	_construction = _lab.get_node("FirstPlayableConstruction") as FirstPlayableConstruction
	_crafting = _lab.get_node("CraftingPanel") as CraftingPanel
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_terrain_data = _lab.get_node("Terrain3D").get("data")
	_spawn = (_lab.get_node("Spawn") as Marker3D).global_position


func _check_mode_presentation() -> void:
	var pvp := _lab.get_node_or_null("PvpBlockout")
	_check((pvp != null) == _legacy, "PvP blockout presence matches the opening mode")
	var relay := _lab.get_node_or_null("Refuge/RidgeRelay")
	var verge := _lab.get_node_or_null("TrailVerge")
	var floor_cover := _lab.get_node_or_null("ForestFloor")
	_check((relay != null) == not _legacy and (verge != null) == not _legacy,
		"V0.5 relay and trail verge follow the V0.5 / V0.5.1 openings")
	_check((floor_cover != null) == _v051,
		"ForestFloor is mounted only in the default V0.5.1 opening")
	var env := (_lab.get_node("WorldEnvironment").environment) as Environment
	var sun := _lab.get_node("Sun") as DirectionalLight3D
	var fill := _lab.get_node("Fill") as DirectionalLight3D
	if _v051:
		_check(absf(env.ambient_light_energy - 0.69) < 0.001
			and absf(env.fog_density - 0.0025) < 0.0001
			and env.adjustment_enabled and absf(env.adjustment_saturation - 0.87) < 0.001
			and absf(env.adjustment_contrast - 1.04) < 0.001
			and absf(sun.light_energy - 1.25) < 0.001
			and absf(fill.light_energy - 0.20) < 0.001,
			"V0.5.1 applies its lighting grade")
		var forward_plus := RenderingServer.get_current_rendering_method() == "forward_plus"
		_check(env.ssao_enabled == forward_plus,
			"V0.5.1 enables SSAO only under Forward+")
	else:
		_check(absf(env.ambient_light_energy - 0.8) < 0.001
			and absf(env.fog_density - 0.0032) < 0.0001
			and not env.adjustment_enabled and not env.ssao_enabled
			and absf(sun.light_energy - 1.4) < 0.001
			and absf(fill.light_energy - 0.32) < 0.001,
			"V0.5.1 does not alter the V0.5 / V0.4.1 / sandbox lighting")
	var tiled := _is_pine_tiled()
	_check(tiled == _v051, "Pine 64 m cell tiling is active only in the default V0.5.1 solo opening")


func _is_pine_tiled() -> bool:
	var vegetation := _lab.get_node_or_null("Vegetation")
	if vegetation == null:
		return false
	for child: Node in vegetation.get_children():
		var parts := str(child.name).split("_")
		if parts.size() >= 5 and parts[0] == "pine":
			return true
	return false


func _check_undergrowth() -> void:
	var floor_cover := _lab.get_node_or_null("ForestFloor")
	if floor_cover == null:
		_check(_lab.get_node_or_null("TrailVerge") is MultiMeshInstance3D or _legacy,
			"Undergrowth stays unmounted in preserved openings")
		return
	# Headless rendering does not keep MultiMesh instance buffers: plant poses
	# are verified from the transforms recorded before submission to the engine,
	# and also from the live buffer whenever a real renderer is attached.
	var real_render := DisplayServer.get_name() != "headless"
	var batches := floor_cover.get_child_count()
	var plants := 0
	var bad_mesh := 0
	var bad_shadow := 0
	var bad_range := 0
	var bad_aabb := 0
	var height_errors := 0
	var reserved_plants := 0
	var probe_failures := 0
	var readback_mismatch := 0
	for node: Node in floor_cover.get_children():
		var field := node as MultiMeshInstance3D
		if field == null or field.multimesh == null or field.material_override == null:
			bad_mesh += 1
			continue
		var batch := field.multimesh
		plants += batch.instance_count
		if batch.mesh == null or batch.mesh.get_surface_count() != 1:
			bad_mesh += 1
		if field.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			bad_shadow += 1
		if not is_equal_approx(field.visibility_range_end_margin, 6.0) \
				or field.visibility_range_end > 46.01:
			bad_range += 1
		var bounds := field.custom_aabb
		if bounds.size.x < 1.0 or bounds.size.y < 0.3 or bounds.size.x > 80.0 \
				or bounds.size.z > 80.0:
			bad_aabb += 1
		var roots: PackedVector2Array = field.get_meta("cover_roots")
		var originals: Array = field.get_meta("cover_local")
		if roots.size() != batch.instance_count or originals.size() != batch.instance_count:
			bad_aabb += 1
		for index in originals.size():
			var local: Transform3D = originals[index]
			var world := field.position + local.origin
			var ground := float(_terrain_data.call("get_height", Vector3(world.x, 0.0, world.z)))
			if absf(world.y + 0.04 - ground) > 0.01:
				height_errors += 1
			if Edge._reserved(Vector2(world.x - _spawn.x, world.z - _spawn.z)):
				reserved_plants += 1
			if not bounds.has_point(local.origin):
				probe_failures += 1
			if index % 11 == 0 and not bounds.encloses(local * batch.mesh.get_aabb()):
				bad_aabb += 1
			if real_render and not batch.get_instance_transform(index).is_equal_approx(local):
				readback_mismatch += 1
	_check(batches >= 80 and batches <= 140 and plants >= 2500,
		"Undergrowth fills %d cell batches with %d plants" % [batches, plants])
	_check(bad_mesh == 0 and bad_shadow == 0 and bad_range == 0,
		"Undergrowth batches are single-surface, shadowless and fade before 46 m")
	_check(bad_aabb == 0 and probe_failures == 0 and readback_mismatch == 0,
		"Every undergrowth AABB encloses its plants and stays cell sized")
	_check(height_errors == 0, "Every plant root sits 0.04 m under the Terrain3D height")
	_check(reserved_plants == 0, "No plant intrudes on the trail, clearing or opening resources")
	var materials := {}
	for node: Node in floor_cover.get_children():
		var field := node as MultiMeshInstance3D
		if field != null:
			materials[field.material_override.get_instance_id()] = true
	_check(materials.size() == 1, "All undergrowth batches share one wind shader material")


func _check_timber_and_ids() -> void:
	var resources := _lab.get_node("Resources")
	var timbers: Array[PhysicalTimber] = []
	for child: Node in resources.get_children():
		if child is PhysicalTimber:
			timbers.append(child as PhysicalTimber)
	var expected_total := HISTORICAL_IDS + (EDGE_COUNT if _v051 else 0)
	_check(timbers.size() == expected_total,
		"The real scene mounts %d harvestable trees (got %d)" % [expected_total, timbers.size()])
	var historical: Array[PhysicalTimber] = []
	var added: Array[PhysicalTimber] = []
	var stock_ids := {}
	var duplicates := 0
	for tree: PhysicalTimber in timbers:
		if stock_ids.has(tree.stock_instance_id):
			duplicates += 1
		stock_ids[tree.stock_instance_id] = str(tree.name)
		if str(tree.name).begins_with("edge_pine_"):
			added.append(tree)
		else:
			historical.append(tree)
	_check(duplicates == 0, "All harvestable trees own unique stock instance ids")
	var historical_stock: Array = []
	for tree: PhysicalTimber in historical:
		historical_stock.append(tree.stock_instance_id)
	historical_stock.sort()
	var expected_historical: Array = []
	for index in HISTORICAL_IDS:
		expected_historical.append(FIRST_STOCK_ID + index)
	_check(historical_stock == expected_historical,
		"The 48 historical trees keep stock ids 3101..3148 exactly once")
	var raw: Array = JSON.parse_string(FileAccess.get_file_as_string(
		"res://labs/world_lab_v02/placement_manifest_v02.json")).placements
	var prepared_timber := {}
	for row: Dictionary in TimberPlan.prepare(raw):
		if row["kind"] == "timber":
			prepared_timber[str(row["id"])] = row
	var historical_match := 0
	for tree: PhysicalTimber in historical:
		var row: Dictionary = prepared_timber.get(str(tree.name), {})
		if not row.is_empty() and tree.contract_id == str(row["tree_contract"]) \
				and tree.global_position.distance_to(Vector3(float(row["position"][0]),
					float(row["center_height"]), float(row["position"][2]))) < 0.01:
			historical_match += 1
	_check(historical_match == HISTORICAL_IDS,
		"All 48 historical trees keep their id, contract and terrain height")
	if not _v051:
		_check(added.is_empty(), "V0.5 / V0.4.1 openings add no harvestable tree")
		return
	_check(added.size() == EDGE_COUNT, "V0.5.1 mounts the twenty added pines")
	var edge_stock: Array = []
	for tree: PhysicalTimber in added:
		edge_stock.append(tree.stock_instance_id)
	edge_stock.sort()
	var expected_edge: Array = []
	for index in EDGE_COUNT:
		expected_edge.append(EDGE_FIRST_ID + index)
	_check(edge_stock == expected_edge, "The twenty added pines own stock ids 3149..3168 exactly once")
	var foreign := {}
	for raw_id: Variant in _world.drop_ids():
		foreign[int(raw_id)] = "drop"
		var snapshot := _world.drop_snapshot(int(raw_id))
		var stack: Dictionary = snapshot.get("stack", {})
		foreign[int(stack.get("instance_id", 0))] = "drop_stack"
	for index in _bag.capacity():
		var stack := _bag.slot(index)
		if not stack.is_empty():
			foreign[int(stack.get("instance_id", 0))] = "bag"
	var collisions := 0
	for index in EDGE_COUNT:
		if foreign.has(EDGE_FIRST_ID + index):
			collisions += 1
	var spaces_sorted := EDGE_FIRST_ID > FIRST_STOCK_ID + HISTORICAL_IDS - 1 \
		and EDGE_FIRST_ID + EDGE_COUNT - 1 < 5000 and EDGE_FIRST_ID + EDGE_COUNT - 1 < 698976
	_check(collisions == 0 and spaces_sorted,
		"Added ids 3149..3168 collide with no drop, bag, mining (100+), survival (5000+) or merchant (698976+) id")
	var land := Land.new()
	var names_ok := 0
	var pins_ok := 0
	var heights_ok := 0
	var contracts := {}
	var near := 0
	var clearance := INF
	var gap := INF
	var slope := 0.0
	var other_positions: Array[Vector2] = []
	for row: Dictionary in TimberPlan.prepare(raw):
		if row["kind"] in ["pine", "timber"]:
			other_positions.append(Vector2(float(row["position"][0]), float(row["position"][2])))
	for i in EDGE_COUNT:
		var tree_name := "edge_pine_%02d" % i
		var tree: PhysicalTimber = null
		for candidate: PhysicalTimber in added:
			if str(candidate.name) == tree_name:
				tree = candidate
				break
		if tree == null:
			continue
		names_ok += 1
		var pins: Vector2 = Edge.PINS[i]
		var expected_flat := Vector2(_spawn.x + pins.x, _spawn.z + pins.y)
		var point := Vector2(tree.global_position.x, tree.global_position.z)
		if point.distance_to(expected_flat) < 0.02:
			pins_ok += 1
		var ground := float(_terrain_data.call("get_height", Vector3(point.x, 0.0, point.y)))
		if absf(tree.global_position.y - ground) < 0.01 \
				and absf(tree.global_position.y - land.height_at(point.x, point.y)) < 1.2:
			heights_ok += 1
		contracts[tree.contract_id] = int(contracts.get(tree.contract_id, 0)) + 1
		slope = maxf(slope, land.slope_at(point.x, point.y))
		if point.distance_to(Vector2(_spawn.x, _spawn.z)) < 20.0:
			near += 1
		for other: Vector2 in other_positions:
			gap = minf(gap, point.distance_to(other))
		for group: Array in Opening.POINTS.values():
			for drop: Vector2 in group:
				clearance = minf(clearance, point.distance_to(drop + Vector2(_spawn.x, _spawn.z)))
	_check(names_ok == EDGE_COUNT and pins_ok == EDGE_COUNT,
		"The added trees edge_pine_00..19 stand at the twenty planned offsets")
	_check(heights_ok == EDGE_COUNT, "Every added tree sits on the Terrain3D height at its XZ")
	_check(contracts.size() == 3 and int(contracts.get("ostravon-pin-eleve", 0)) > 0
		and int(contracts.get("ostravon-pine", 0)) > 0 and int(contracts.get("ostravon-pin-trapu", 0)) > 0,
		"All three tree variants are represented among the added pines")
	_check(near >= 8 and clearance >= 3.0 and gap >= 4.0 and slope <= 0.3,
		"Added trees keep near>=8 (%d), clearance>=3 (%.2f m), gap>=4 (%.2f m), slope %.3f"
		% [near, clearance, gap, slope])
	var collisions_node := _lab.get_node_or_null("TreeCollisions")
	_check(collisions_node != null and collisions_node.get_child_count() == 338,
		"TreeCollisions keeps exactly the 338 decorative pines")
	var stale := 0
	for i in EDGE_COUNT:
		if collisions_node != null and collisions_node.get_node_or_null("edge_pine_%02dShape" % i) != null:
			stale += 1
	for pine_id: String in TimberPlan.TREES:
		if collisions_node != null and collisions_node.get_node_or_null("%sShape" % pine_id) != null:
			stale += 1
	var deco_instances := _decorative_pine_count(_lab.get_node("Vegetation"))
	_check(stale == 0 and deco_instances == 338,
		"No converted or added pine keeps a static collider and 338 decorative pines stay drawn (%d)" % deco_instances)
	var bodies_ok := 0
	for tree: PhysicalTimber in added:
		var trunk := tree.get_node_or_null("StandingTrunk") as StaticBody3D
		if trunk != null and trunk.get_child_count() > 0:
			bodies_ok += 1
	_check(bodies_ok == EDGE_COUNT, "Each added pine owns one standing trunk body with a collision shape")


func _check_resource_views() -> void:
	_check(_survival.call("bush_count") == 5 and _survival.call("fiber_patch_count") == 6
		and _survival.call("loose_branch_count") == 4 and _world_drop_count("lab_stone") == 14,
		"The 29 planned opening resources stay unchanged")
	var floor_cover := _lab.get_node_or_null("ForestFloor")
	if floor_cover == null:
		return
	var points: Array[Vector2] = []
	for family: Array in Opening.POINTS.values():
		for offset: Vector2 in family:
			points.append(Vector2(_spawn.x + offset.x, _spawn.z + offset.y))
	var nearest := INF
	for node: Node in floor_cover.get_children():
		var field := node as MultiMeshInstance3D
		if field == null:
			continue
		var roots: PackedVector2Array = field.get_meta("cover_roots")
		for root: Vector2 in roots:
			for point: Vector2 in points:
				nearest = minf(nearest, root.distance_to(point))
	_check(nearest >= 1.49, "Opening resources keep a %.2f m clear ring against undergrowth" % nearest)
	var first_branch := _first_drop_point("primitive_branch")
	var first_fiber := _first_fiber_point()
	var eye := _spawn + Vector3.UP * 1.68
	_check(_clear_sight(eye, first_branch + Vector3.UP * 0.05, _first_branch_body()),
		"The first branch stays visible from the spawn in V0.5.1")
	_check(_clear_sight(eye, first_fiber + Vector3.UP * 0.42, _first_fiber_node()),
		"The first fiber plant stays visible from the spawn in V0.5.1")


func _check_preserved_scene() -> void:
	_check(_lab.get_node_or_null("ForestFloor") == null and not _is_pine_tiled(),
		"Preserved openings keep the untiled V0.5 vegetation without undergrowth")
	_check(_crafting != null and _construction != null and _survival != null,
		"Preserved openings keep crafting, construction and primitive survival")
	var raw: Array = JSON.parse_string(FileAccess.get_file_as_string(
		"res://labs/world_lab_v02/placement_manifest_v02.json")).placements
	_check(raw.size() == 458, "The shared placement manifest stays untouched at 458 rows")


func _check_added_variants_felled() -> void:
	_bag.grant_resource_unit("primitive_fiber", _next_grant_id)
	_next_grant_id += 1
	_bag.grant_resource_unit("primitive_fiber", _next_grant_id)
	_next_grant_id += 1
	_bag.grant_resource_unit("primitive_fiber", _next_grant_id)
	_next_grant_id += 1
	_check(int(_survival.call("craft", "primitive_rope")) == 0, "Setup crafts a rope")
	for unit in 2:
		_bag.grant_resource_unit("primitive_branch", _next_grant_id)
		_next_grant_id += 1
	_bag.grant_resource_unit("lab_stone", _next_grant_id)
	_next_grant_id += 1
	_check(int(_survival.call("craft", "primitive_axe")) == 0, "Setup crafts the primitive axe")
	_check(await _bind_and_equip("primitive_axe", 5),
		"The crafted axe is bound to a shortcut slot and equipped with its real key")
	var resources := _lab.get_node("Resources")
	var targets := {}
	for contract_id: String in TimberPlan.CONTRACTS:
		for child: Node in resources.get_children():
			if child is PhysicalTimber and str(child.name).begins_with("edge_pine_") \
					and (child as PhysicalTimber).contract_id == contract_id:
				targets[contract_id] = child as PhysicalTimber
				break
	for contract_id: String in TimberPlan.CONTRACTS:
		var tree: PhysicalTimber = targets.get(contract_id)
		_check(tree != null, "An added %s pine is available to fell" % contract_id)
		if tree == null:
			continue
		var wood_before := _count("lab_wood")
		var completed := await _fell_cut_and_recover(tree)
		var stump := tree.get_node_or_null("Stump")
		_check(completed and tree.state == PhysicalTimber.State.EXHAUSTED
			and _count("lab_wood") == wood_before + 1 and stump != null
			and stump.get_child_count() >= 2,
			"Added %s (%s) fells, keeps its stump, cuts its log and yields wood" % [tree.name, contract_id])


func _fell_cut_and_recover(tree: PhysicalTimber) -> bool:
	if tree.state != PhysicalTimber.State.STANDING:
		return false
	var foot := tree.global_position
	var aimed := false
	for direction: Vector3 in [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)]:
		var stand := _stand_point(foot + direction * 2.0)
		await _pose_aim(stand, foot + Vector3.UP * 0.95)
		if _tree_for_hit(_world.tool_hit(2.5)) == tree:
			aimed = true
			break
	if not aimed:
		print("FELL ", tree.name, " stopped: trunk not aimed")
		return false
	for chop in range(PhysicalTimber.CHOPS_TO_FELL):
		_click()
		await create_timer(0.68).timeout
	if tree.state == PhysicalTimber.State.STANDING:
		print("FELL ", tree.name, " stopped: standing after chops=", tree.accepted_chops)
		return false
	for frame in range(900):
		if tree.state == PhysicalTimber.State.FALLEN:
			break
		await physics_frame
	if tree.state != PhysicalTimber.State.FALLEN:
		print("FELL ", tree.name, " stopped: not settled state=", tree.state)
		return false
	var body := tree.get_node_or_null("FallingTrunk") as RigidBody3D
	if body == null:
		print("FELL ", tree.name, " stopped: no falling body")
		return false
	var cut_point := body.to_global(Vector3(0.0, -0.75, 0.0))
	var flank := Vector3.UP.cross(body.global_basis.y).normalized()
	var cut := false
	for side: float in [1.0, -1.0]:
		for distance: float in [1.32, 1.6]:
			var stand := _stand_point(Vector3(cut_point.x, body.global_position.y, cut_point.z)
				+ flank * side * distance)
			await _pose_aim(stand, cut_point)
			_click()
			await create_timer(0.72).timeout
			for frame in range(120):
				if tree.state == PhysicalTimber.State.LOG_READY:
					break
				await physics_frame
			if tree.state == PhysicalTimber.State.LOG_READY:
				cut = true
				break
		if cut:
			break
	if not cut or tree.state != PhysicalTimber.State.LOG_READY:
		print("FELL ", tree.name, " stopped: log not cut state=", tree.state)
		return false
	var log := tree.get_node_or_null("CutLog") as RigidBody3D
	if log == null:
		print("FELL ", tree.name, " stopped: no cut log")
		return false
	var log_flank := Vector3.UP.cross(log.global_basis.y).normalized()
	for side: float in [1.0, -1.0]:
		for distance: float in [1.3, 1.55]:
			var stand := _stand_point(Vector3(log.global_position.x, log.global_position.y,
				log.global_position.z) + log_flank * side * distance)
			await _pose_aim(stand, log.global_position)
			if _world.tool_hit(2.5).get("collider") != log:
				continue
			var before := _count("lab_wood")
			await _key(KEY_E)
			for frame in range(3):
				await physics_frame
			if _count("lab_wood") > before:
				return true
	print("FELL ", tree.name, " stopped: log not recovered")
	return false


func _check_foundations_and_cover() -> void:
	# Tools are not resources: grant the hammer stack directly as test setup.
	var hammer_slot := _bag.first_free_slot()
	var granted := hammer_slot >= 0 and _bag.insert(hammer_slot, _next_grant_id,
		"primitive_hammer", 1) == InventoryContainer.Result.ACCEPTED
	_next_grant_id += 1
	_bag.grant_resource_unit("lab_wood", _next_grant_id)
	_next_grant_id += 1
	_check(granted and await _bind_and_equip("primitive_hammer", 6),
		"Setup binds and equips a hammer with its real key for the foundation checks")
	# 1) Foundation in the clearing (reserved from undergrowth).
	var clearing_center := Vector2(_spawn.x + 38.0, _spawn.z + 32.0)
	var clearing_spot := _find_placeable_ground("foundation", clearing_center, 9.0, _clearing_centers(clearing_center))
	var cleared := await _place_foundation(clearing_spot)
	_check(cleared, "A foundation is rebuilt in the clearing through real B, Enter and click")
	if cleared:
		var piece := _last_piece()
		var stats := _cover_stats(_footprint_of(piece))
		_check(stats["hidden"] == 0 and stats["expected"] == 0,
			"The clearing foundation hides no undergrowth because the clearing stays reserved")
		var dismantled := _construction.dismantle_piece(int(piece["uid"]))
		_check(bool(dismantled.get("ok", false)) and _construction.state().piece_count() == 0
			and _count("primitive_hammer") == 1,
			"The clearing foundation dismantles and refunds its materials")
		await process_frame
		await process_frame
	# 2) Foundation over undergrowth outside the reserve: hide then restore.
	var forest_spot := _find_forest_cover_spot()
	_check(not forest_spot.is_empty(), "A buildable forest spot exists over procedural cover")
	if forest_spot.is_empty():
		return
	var placed_cover := await _place_foundation(forest_spot)
	_check(placed_cover, "A foundation is placed over forest cover through real inputs")
	if not placed_cover:
		return
	var piece := _last_piece()
	var footprint := _footprint_of(piece)
	await process_frame
	await process_frame
	await physics_frame
	var covered := _cover_stats(footprint)
	_check(covered["hidden"] > 0 and covered["hidden"] == covered["expected"]
		and covered["mismatch"] == 0,
		"The forest foundation hides the %d cover plants under its footprint" % covered["hidden"])
	var dismantled := _construction.dismantle_piece(int(piece["uid"]))
	await process_frame
	await process_frame
	await physics_frame
	var restored := _cover_stats(footprint)
	if not bool(dismantled.get("ok", false)) or restored["hidden"] != 0 \
			or restored["expected"] != covered["expected"] or restored["restore_mismatch"] != 0 \
			or _construction.state().piece_count() != 0 or _count("lab_wood") != 4:
		print("RESTORE DBG dismantled=", dismantled.get("ok"), " covered=", covered,
			" restored=", restored, " pieces=", _construction.state().piece_count(),
			" wood=", _count("lab_wood"), " renderer=", DisplayServer.get_name())
	_check(bool(dismantled.get("ok", false)) and restored["hidden"] == 0
		and restored["expected"] == covered["expected"] and restored["restore_mismatch"] == 0
		and _construction.state().piece_count() == 0 and _count("lab_wood") == 4,
		"Dismantling restores every hidden cover plant unchanged and refunds the foundation")


# Binds the tool to a shortcut slot, then equips it through the real number
# key so the inventory overlay refreshes the held tool view like a player.
func _bind_and_equip(item_id: String, slot: int) -> bool:
	var bag_index := -1
	for index in _bag.capacity():
		var stack := _bag.slot(index)
		if not stack.is_empty() and str(stack["item_id"]) == item_id:
			bag_index = index
			break
	if bag_index < 0:
		return false
	var payload: Dictionary = _overlay.call("_payload", false, bag_index)
	if payload.is_empty() or not bool(_overlay.call("_drop", true, slot, payload, false)):
		return false
	await _key(KEY_1 + slot)
	return str(_equipment.active_tool().get("item_id", "")) == item_id


func _clearing_centers(center: Vector2) -> Array[Vector2]:
	var centers: Array[Vector2] = []
	for radius in range(0, 10, 1):
		var count := 1 if radius == 0 else 16
		for index in range(count):
			var angle := TAU * float(index) / float(count)
			centers.append(center + Vector2(cos(angle), sin(angle)) * float(radius))
	return centers


func _find_forest_cover_spot() -> Dictionary:
	var floor_cover := _lab.get_node_or_null("ForestFloor")
	if floor_cover == null:
		return {}
	var centers: Array[Vector2] = []
	for node: Node in floor_cover.get_children():
		var field := node as MultiMeshInstance3D
		if field == null:
			continue
		var roots: PackedVector2Array = field.get_meta("cover_roots")
		for index in range(0, roots.size(), 23):
			var root := roots[index]
			var offset := Vector2(root.x - _spawn.x, root.y - _spawn.z)
			if offset.length() > 26.0 or offset.length() < 6.0 or Edge._reserved(offset):
				continue
			centers.append(Vector2(roundf(root.x), roundf(root.y)))
	centers.sort_custom(func(first: Vector2, second: Vector2) -> bool:
		return first.distance_to(Vector2(_spawn.x, _spawn.z)) < second.distance_to(Vector2(_spawn.x, _spawn.z)))
	return _find_placeable_ground("foundation", Vector2(_spawn.x, _spawn.z), 0.0, centers)


func _find_placeable_ground(profile_id: String, _center: Vector2, _radius: float,
		centers: Array[Vector2]) -> Dictionary:
	var profile: Dictionary = _construction.catalog().profile(profile_id)
	var size: Vector3 = ConstructionPieceFactory.profile_size(profile)
	for center: Vector2 in centers:
		if center.distance_to(Vector2(_spawn.x, _spawn.z)) < 2.2:
			continue
		var ground := _ground_point(center.x, center.y)
		var highest := -INF
		var lowest := INF
		for ix in range(4):
			for iz in range(4):
				var sample_x := center.x + (float(ix) / 3.0 - 0.5) * size.x
				var sample_z := center.y + (float(iz) / 3.0 - 0.5) * size.z
				var height := _terrain_height(sample_x, sample_z)
				highest = maxf(highest, height)
				lowest = minf(lowest, height)
		if highest - lowest > 0.26:
			continue
		var candidate := Transform3D(Basis.IDENTITY, Vector3(center.x, highest + 0.012, center.y))
		if not _construction.world().placement_block_reason(profile, candidate).is_empty():
			continue
		for direction: Vector2 in [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0)]:
			var stand := _ground_point(center.x + direction.x * 2.3, center.y + direction.y * 2.3)
			var eye := stand + Vector3.UP * 1.68
			var target := Vector3(center.x, ground.y, center.y)
			var to_target := target - eye
			if to_target.length() > 3.9 - BUILD_REACH_MARGIN:
				continue
			var direction3 := to_target.normalized()
			var hit := _construction.world().raycast(eye, direction3, to_target.length() + 0.2,
				[_player.get_rid()])
			if bool(hit.get("valid", false)) and float(hit.get("distance", 0.0)) < to_target.length() - 0.2:
				continue
			return {"stand": stand, "target": target, "center": center}
	return {}


func _place_foundation(spot: Dictionary) -> bool:
	if spot.is_empty():
		return false
	await _pose_aim(spot["stand"] as Vector3, spot["target"] as Vector3)
	await _key(KEY_B)
	if not (_construction.is_active() and _construction.is_radial_open()):
		return false
	await _key(KEY_ENTER)
	if _construction.is_radial_open() or _construction.selected_profile_id() != "foundation":
		return false
	for frame in range(8):
		await physics_frame
	var before := _construction.state().piece_count()
	_click()
	for frame in range(6):
		await physics_frame
	await process_frame
	return _construction.state().piece_count() == before + 1


func _last_piece() -> Dictionary:
	var pieces: Array = _construction.state().pieces()
	return pieces[pieces.size() - 1] if not pieces.is_empty() else {}


func _footprint_of(piece: Dictionary) -> Dictionary:
	var profile: Dictionary = _construction.catalog().profile(str(piece.get("profile_id", "")))
	var size: Vector3 = ConstructionPieceFactory.profile_size(profile)
	var pose: Transform3D = piece["transform"]
	var axis_x := Vector3(pose.basis.x.x, 0.0, pose.basis.x.z).normalized()
	var axis_z := Vector3(pose.basis.z.x, 0.0, pose.basis.z.z).normalized()
	return {"center": Vector2(pose.origin.x, pose.origin.z),
		"axis_x": Vector2(axis_x.x, axis_x.z), "axis_z": Vector2(axis_z.x, axis_z.z),
		"half": Vector2(size.x * 0.5 + COVER_MARGIN, size.z * 0.5 + COVER_MARGIN)}


func _cover_stats(footprint: Dictionary) -> Dictionary:
	var floor_cover := _lab.get_node_or_null("ForestFloor")
	var expected := 0
	var hidden_count := 0
	var mismatch := 0
	var restore_mismatch := 0
	if floor_cover == null:
		return {"expected": 0, "hidden": 0, "mismatch": 0, "restore_mismatch": 0}
	var real_render := DisplayServer.get_name() != "headless"
	for node: Node in floor_cover.get_children():
		var field := node as MultiMeshInstance3D
		if field == null:
			continue
		var roots: PackedVector2Array = field.get_meta("cover_roots")
		var originals: Array = field.get_meta("cover_local")
		var hidden: PackedByteArray = field.get_meta("cover_hidden")
		var batch := field.multimesh
		for index in roots.size():
			var inside := Edge._inside_any(roots[index], [footprint])
			var flag := hidden.size() == roots.size() and hidden[index] == 1
			if inside:
				expected += 1
			if flag:
				hidden_count += 1
			if inside != flag:
				mismatch += 1
			if real_render:
				var pose := batch.get_instance_transform(index)
				var collapsed := pose.basis.x.length_squared() + pose.basis.y.length_squared() \
					+ pose.basis.z.length_squared() < 0.000001
				if inside != collapsed:
					mismatch += 1
				# MultiMesh stores single-precision transforms; compare the
				# restored pose with a 1 mm tolerance against the double record.
				var original: Transform3D = originals[index]
				if not collapsed and (pose.origin.distance_to(original.origin) > 0.001
						or not pose.basis.is_equal_approx(original.basis)):
					restore_mismatch += 1
	return {"expected": expected, "hidden": hidden_count, "mismatch": mismatch,
		"restore_mismatch": restore_mismatch}


func _decorative_pine_count(vegetation: Node) -> int:
	var groups := {}
	for child: Node in vegetation.get_children():
		var node_name := str(child.name)
		if not node_name.begins_with("pine_"):
			continue
		var key := node_name
		if node_name.ends_with("_tree"):
			key = node_name.trim_suffix("_tree")
		elif node_name.ends_with("_Trunk_intact"):
			key = node_name.trim_suffix("_Trunk_intact")
		else:
			continue
		groups[key] = (child as MultiMeshInstance3D).multimesh.instance_count
	var total := 0
	for count: int in groups.values():
		total += count
	return total


func _check_sandbox_and_network() -> void:
	change_scene_to_file("res://labs/world_lab_v02/world_lab_v02.tscn")
	await scene_changed
	for frame in range(4):
		await physics_frame
	var sandbox := current_scene
	var sandbox_timber := 0
	var sandbox_edge := 0
	if sandbox != null:
		for child: Node in sandbox.get_node("Resources").get_children():
			if child is PhysicalTimber:
				sandbox_timber += 1
				if str(child.name).begins_with("edge_pine_"):
					sandbox_edge += 1
	var sandbox_env := (sandbox.get_node("WorldEnvironment").environment) as Environment \
		if sandbox != null else null
	_check(sandbox != null and sandbox.get_node_or_null("PvpBlockout") != null
		and sandbox.get_node_or_null("ForestFloor") == null and sandbox_edge == 0
		and sandbox_timber == 6 and sandbox_env != null
		and absf(sandbox_env.ambient_light_energy - 0.8) < 0.001 and not sandbox_env.ssao_enabled,
		"The sandbox keeps its PvP blockout, six historical trees, untiled forest and lighting")
	var sandbox_vegetation := sandbox.get_node_or_null("Vegetation") if sandbox != null else null
	_check(sandbox_vegetation != null and _is_tiled(sandbox_vegetation) == false,
		"The sandbox vegetation keeps its original untiled pine groups")
	var packed := load("res://labs/world_lab_v02/world_lab_v02.tscn") as PackedScene
	var network_lab := packed.instantiate()
	network_lab.call("configure_network_mode")
	root.add_child(network_lab)
	for frame in range(8):
		await physics_frame
	var network_edge := 0
	var network_timber := 0
	for child: Node in network_lab.get_node("Resources").get_children():
		if child is PhysicalTimber:
			network_timber += 1
		if str(child.name).begins_with("edge_pine_"):
			network_edge += 1
	var network_env := (network_lab.get_node("WorldEnvironment").environment) as Environment
	_check(bool(network_lab.get("network_ready"))
		and network_lab.get_node_or_null("PvpBlockout") != null
		and network_lab.get_node_or_null("ForestFloor") == null and network_edge == 0
		and network_timber == 6
		and network_env != null and absf(network_env.ambient_light_energy - 0.8) < 0.001
		and not _is_tiled(network_lab.get_node("Vegetation")),
		"The network map keeps its PvP blockout, six historical trees, untiled pines, lighting and no forest edge")
	network_lab.queue_free()
	await process_frame
	await process_frame


func _is_tiled(vegetation: Node) -> bool:
	for child: Node in vegetation.get_children():
		var parts := str(child.name).split("_")
		if parts.size() >= 5 and parts[0] == "pine":
			return true
	return false


func _ground_point(x: float, z: float) -> Vector3:
	var from := Vector3(x, 50.0, z)
	var to := Vector3(x, -50.0, z)
	var query := PhysicsRayQueryParameters3D.create(from, to,
		ConstructionLayers.WORLD | ConstructionLayers.CONSTRUCTIONS, [_player.get_rid()])
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		return (hit["position"] as Vector3) + Vector3.UP * 0.02
	return Vector3(x, _terrain_height(x, z) + 0.02, z)


func _stand_point(flat: Vector3) -> Vector3:
	return _ground_point(flat.x, flat.z)


func _terrain_height(x: float, z: float) -> float:
	return float(_terrain_data.call("get_height", Vector3(x, 0.0, z)))


func _pose_aim(stand: Vector3, target: Vector3) -> void:
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, stand))
	var to_target := target - _player.first_person_camera.global_position
	var yaw := atan2(-to_target.x, -to_target.z)
	var pitch := atan2(to_target.y, Vector2(to_target.x, to_target.z).length())
	var pivot := _player.get_node("ViewPivot") as Node3D
	_player.apply_look(wrapf(yaw - _player.rotation.y, -PI, PI), pitch - pivot.rotation.x)
	# Let the camera rig settle, then solve against the live sight line so the
	# real click lands where the world aim ray actually points.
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


func _first_drop_point(item_id: String) -> Vector3:
	var expected := Vector3(_spawn.x + Opening.POINTS["branch"][0].x, 0.0,
		_spawn.z + Opening.POINTS["branch"][0].y)
	var best := Vector3.ZERO
	var best_distance := INF
	for raw_id: Variant in _world.drop_ids():
		var snapshot := _world.drop_snapshot(int(raw_id))
		var stack: Dictionary = snapshot.get("stack", {})
		if str(stack.get("item_id", "")) != item_id:
			continue
		var position: Vector3 = snapshot["position"]
		var distance := Vector2(position.x - expected.x, position.z - expected.z).length()
		if distance < best_distance:
			best_distance = distance
			best = position
	return best


func _first_branch_body() -> PhysicsBody3D:
	var point := _first_drop_point("primitive_branch")
	for raw_id: Variant in _world.drop_ids():
		var snapshot := _world.drop_snapshot(int(raw_id))
		var stack: Dictionary = snapshot.get("stack", {})
		if str(stack.get("item_id", "")) == "primitive_branch" \
				and (snapshot["position"] as Vector3).distance_to(point) < 0.01:
			return (_world.get("_bodies") as Dictionary).get(int(raw_id)) as PhysicsBody3D
	return null


func _first_fiber_node() -> Node3D:
	var expected := Vector3(_spawn.x + Opening.POINTS["fiber"][0].x, 0.0,
		_spawn.z + Opening.POINTS["fiber"][0].y)
	var best: Node3D = null
	var best_distance := INF
	for child: Node in _survival.get_children():
		if not (child.has_method("take") and child.has_method("prompt_text")) or not child is Node3D:
			continue
		var position := (child as Node3D).global_position
		var distance := Vector2(position.x - expected.x, position.z - expected.z).length()
		if distance < best_distance:
			best_distance = distance
			best = child as Node3D
	return best


func _first_fiber_point() -> Vector3:
	var node := _first_fiber_node()
	return node.global_position if node != null else Vector3.ZERO


func _clear_sight(origin: Vector3, target: Vector3, collider: Object) -> bool:
	if collider == null:
		return false
	var excluded: Array[RID] = [_player.get_rid()]
	var direction := (target - origin).normalized()
	var query := PhysicsRayQueryParameters3D.create(origin, target + direction * 0.12,
		1 | 4 | ConstructionLayers.CONSTRUCTIONS, excluded)
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and hit.get("collider") == collider


func _tree_for_hit(hit: Dictionary) -> PhysicalTimber:
	var node := hit.get("collider") as Node
	while node != null:
		if node is PhysicalTimber:
			return node as PhysicalTimber
		node = node.get_parent()
	return null


func _world_drop_count(item_id: String) -> int:
	var total := 0
	for raw_id: Variant in _world.drop_ids():
		var snapshot := _world.drop_snapshot(int(raw_id))
		var stack: Dictionary = snapshot.get("stack", {})
		if str(stack.get("item_id", "")) == item_id:
			total += 1
	return total


func _count(item_id: String) -> int:
	var total := 0
	for index in range(_bag.capacity()):
		var stack := _bag.slot(index)
		if not stack.is_empty() and str(stack["item_id"]) == item_id:
			total += int(stack["quantity"])
	return total


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)
		await process_frame
	await physics_frame


func _click() -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		root.push_input(event)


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
	print("First Playable V0.5.1 lisiere: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
