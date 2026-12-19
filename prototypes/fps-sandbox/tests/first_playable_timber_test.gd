extends SceneTree

## Solo First Playable timber pilot: 42 existing pines become physical trees
## appended after the six historical ones, with no manifest edit, no duplicate
## id, no stale decorative collider and no over-dense new clearing. Since
## V0.5.1 the default opening appends twenty more pines (ids 3149..3168); the
## V0.5 (`--v05-opening`) and V0.4.1 (`--legacy-opening`) openings keep 48.

const Forest = preload("res://labs/world_lab_v02/first_playable_timber.gd")
const Edge = preload("res://labs/world_lab_v02/forest_edge.gd")
const Region = preload("res://labs/world_lab_v02/first_playable_region.gd")
const Land = preload("res://labs/world_lab/world_lab_terrain.gd")
const Timber = preload("res://systems/harvesting/physical_timber.gd")
const TreeContract = preload("res://systems/harvesting/tree_contract.gd")
const ResourceNodeScript = preload("res://labs/harvesting_lab/resource_node.gd")
const MANIFEST := "res://labs/world_lab_v02/placement_manifest_v02.json"
const FIRST_STOCK_INSTANCE_ID := 3101
const SELECTED_TREE_COUNT := 42
const TOTAL_TREE_COUNT := 48
const EDGE_TREE_COUNT := 20
const EDGE_FIRST_STOCK_INSTANCE_ID := 3149
const TOTAL_PLACEMENTS := 458
const ORIGINAL_PINE_COUNT := 380
const MIN_NEW_TREE_SPACING := 9.0
const MIN_EDGE_TREE_SPACING := 4.0
const MIN_EDGE_RESOURCE_CLEARANCE := 3.0
const MIN_EDGE_NEAR_COUNT := 8
const EDGE_MAX_SLOPE := 0.3

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(180.0).timeout.connect(func() -> void:
		push_error("First Playable timber test timed out.")
		quit(1))
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	var rows: Array = doc["placements"]
	_check_manifest_and_pilot(rows)
	change_scene_to_file("res://labs/world_lab_v02/world_lab_v02_first_playable.tscn")
	await scene_changed
	await process_frame
	for _frame in range(4):
		await physics_frame
	var lab := current_scene
	_check_scene(lab, rows, Edge.enabled())
	if current_scene != null:
		current_scene.free()
		await process_frame
	print("First Playable timber: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)


func _check_manifest_and_pilot(rows: Array) -> void:
	var old_timber := rows.filter(func(row: Dictionary) -> bool: return row["kind"] == "timber")
	var old_pines := rows.filter(func(row: Dictionary) -> bool: return row["kind"] == "pine")
	_check(rows.size() == TOTAL_PLACEMENTS, "The manifest keeps all 458 placements")
	_check(old_timber.size() == 6 and old_pines.size() == ORIGINAL_PINE_COUNT,
		"The shared manifest keeps six timber and 380 pines")
	var solo := Forest.prepare(rows)
	var trees := solo.filter(func(row: Dictionary) -> bool: return row["kind"] == "timber")
	var pines := solo.filter(func(row: Dictionary) -> bool: return row["kind"] == "pine")
	_check(trees.size() == TOTAL_TREE_COUNT, "Solo prepares 48 harvestable trees")
	_check(pines.size() == ORIGINAL_PINE_COUNT - SELECTED_TREE_COUNT,
		"The 42 converted pines leave the decorative pool")
	_check(trees.slice(0, 6) == old_timber,
		"The six historical trees keep their order, ids and contracts")
	_check(Forest.prepare(solo) == solo, "The solo timber transform is idempotent")
	_check(Forest.TREES.size() == SELECTED_TREE_COUNT, "Exactly 42 pine ids are selected")
	var ids := {}
	var contracts := {}
	for row: Dictionary in solo:
		ids[row["id"]] = int(ids.get(row["id"], 0)) + 1
	_check(ids.size() == rows.size() and not ids.values().has(2),
		"Every placement id stays unique after conversion")
	for raw_id: String in Forest.TREES:
		var index := int(Forest.TREES[raw_id])
		_check(index >= 0 and index < Forest.CONTRACTS.size(), "Pine %s maps to a declared contract" % raw_id)
		contracts[Forest.CONTRACTS[index]] = int(contracts.get(Forest.CONTRACTS[index], 0)) + 1
	_check(contracts.size() == 3 and Forest.CONTRACTS.size() == 3,
		"All three tree models are represented")
	var new_trees := trees.slice(6)
	_check(_min_spacing(new_trees) >= MIN_NEW_TREE_SPACING,
		"New physical trees stay at least 9 m apart (min %.2f m)" % _min_spacing(new_trees))
	var cross_spacing := _min_cross_spacing(new_trees, old_timber)
	_check(cross_spacing >= MIN_NEW_TREE_SPACING,
		"New trees keep at least 9 m from the six historical trees (min %.2f m)" % cross_spacing)
	var obstacle_distance := _min_other_placement_distance(solo)
	_check(obstacle_distance >= 1.2,
		"Selected pines keep clear of logs, stumps, rocks and deposits (min %.2f m)" % obstacle_distance)


func _check_scene(lab: Node, rows: Array, edge: bool) -> void:
	var resources := lab.get_node("Resources")
	var timber_nodes: Array[PhysicalTimber] = []
	var deposit_count := 0
	for child: Node in resources.get_children():
		if child is PhysicalTimber:
			timber_nodes.append(child as PhysicalTimber)
		elif child is ResourceNodeScript:
			deposit_count += 1
	_check(deposit_count == 12, "The twelve mining deposits are still mounted")
	var expected_total := TOTAL_TREE_COUNT + (EDGE_TREE_COUNT if edge else 0)
	_check(timber_nodes.size() == expected_total,
		"%d PhysicalTimber nodes are mounted (got %d)" % [expected_total, timber_nodes.size()])
	var prepared_by_id := {}
	for row: Dictionary in Forest.prepare(rows):
		if row["kind"] == "timber":
			prepared_by_id[str(row["id"])] = row
	var solo_with_edge := Forest.prepare(rows)
	var edge_planned := true
	if edge:
		var spawn_position: Vector3 = (lab.get_node("Spawn") as Marker3D).position
		var height_sample := Callable(lab.get_node("Terrain3D").get("data"), "get_height")
		edge_planned = Edge.add_trees(solo_with_edge, spawn_position, height_sample)
	_check(edge_planned, "The twenty edge pines plan on the real Terrain3D heights")
	var edge_by_id := {}
	for row: Dictionary in solo_with_edge:
		if row["kind"] == "timber" and str(row["id"]).begins_with("edge_pine_"):
			edge_by_id[str(row["id"])] = row
	var stock_ids := {}
	var names := {}
	var contract_counts := {}
	var historical_nodes: Array[PhysicalTimber] = []
	var added_nodes: Array[PhysicalTimber] = []
	for tree: PhysicalTimber in timber_nodes:
		stock_ids[tree.stock_instance_id] = true
		names[tree.name] = true
		if str(tree.name).begins_with("edge_pine_"):
			added_nodes.append(tree)
		else:
			historical_nodes.append(tree)
			contract_counts[tree.contract_id] = int(contract_counts.get(tree.contract_id, 0)) + 1
	_check(historical_nodes.size() == TOTAL_TREE_COUNT,
		"The 48 historical PhysicalTimber nodes stay mounted")
	for tree: PhysicalTimber in historical_nodes:
		var row: Dictionary = prepared_by_id.get(str(tree.name), {})
		_check(not row.is_empty(), "Physical tree %s maps to a solo manifest row" % tree.name)
		if row.is_empty():
			continue
		var expected := Vector3(float(row["position"][0]), float(row["center_height"]),
			float(row["position"][2]))
		_check(tree.global_position.distance_to(expected) < 0.01,
			"%s sits at its terrain center height" % tree.name)
		_check(tree.contract_id == str(row["tree_contract"]),
			"%s uses its planned contract" % tree.name)
		_check(TreeContract.validate(TreeContract.load_for(tree.contract_id, true)).is_empty(),
			"%s contract and models are available" % tree.name)
	var sorted_stock: Array = stock_ids.keys()
	sorted_stock.sort()
	var expected_stock: Array = []
	for index in range(expected_total):
		expected_stock.append(FIRST_STOCK_INSTANCE_ID + index)
	_check(sorted_stock == expected_stock,
		"Stock instance ids cover 3101 to %d exactly once" % (FIRST_STOCK_INSTANCE_ID + expected_total - 1))
	_check(names.size() == expected_total, "Physical tree node names are unique")
	for contract_id: String in Forest.CONTRACTS:
		_check(int(contract_counts.get(contract_id, 0)) > 0,
			"Historical physical trees use contract %s" % contract_id)
	# Converted trees have no leftover decorative collider; the 338 decorative
	# pines keep theirs.
	var tree_collisions := lab.get_node_or_null("TreeCollisions")
	_check(tree_collisions != null and tree_collisions.get_child_count() == ORIGINAL_PINE_COUNT - SELECTED_TREE_COUNT,
		"TreeCollisions drops the 42 converted shapes and keeps 338")
	if tree_collisions != null:
		var stale := 0
		for pine_id: String in Forest.TREES:
			if tree_collisions.get_node_or_null("%sShape" % pine_id) != null:
				stale += 1
		_check(stale == 0, "None of the 42 converted pines keeps a static trunk collider")
	var spacing_pairs := _mounted_spacing(historical_nodes)
	_check(spacing_pairs.x >= MIN_NEW_TREE_SPACING,
		"Mounted new trees keep 9 m among themselves (min %.2f m)" % spacing_pairs.x)
	_check(spacing_pairs.y >= MIN_NEW_TREE_SPACING,
		"Mounted new trees keep 9 m from the historical trees (min %.2f m)" % spacing_pairs.y)
	if not edge:
		_check(added_nodes.is_empty(), "This opening adds no edge pine")
		return
	_check(added_nodes.size() == EDGE_TREE_COUNT, "The default V0.5.1 opening mounts the 20 edge pines")
	var land := Land.new()
	var mapped := 0
	var heights_ok := 0
	var trunk_bodies := 0
	var collision_residual := 0
	var near := 0
	var clearance := INF
	var gap := INF
	var slope := 0.0
	var edge_contracts := {}
	for tree: PhysicalTimber in added_nodes:
		var row: Dictionary = edge_by_id.get(str(tree.name), {})
		if row.is_empty():
			continue
		mapped += 1
		if tree.contract_id == str(row["tree_contract"]):
			edge_contracts[tree.contract_id] = int(edge_contracts.get(tree.contract_id, 0)) + 1
		var expected := Vector3(float(row["position"][0]), float(row["position"][1]),
			float(row["position"][2]))
		if tree.global_position.distance_to(expected) < 0.01:
			heights_ok += 1
		var trunk := tree.get_node_or_null("StandingTrunk") as StaticBody3D
		if trunk != null and trunk.get_child_count() > 0:
			trunk_bodies += 1
		if tree_collisions != null and tree_collisions.get_node_or_null("%sShape" % tree.name) != null:
			collision_residual += 1
		var point := Vector2(tree.global_position.x, tree.global_position.z)
		slope = maxf(slope, land.slope_at(point.x, point.y))
		if point.distance_to(Vector2(0.0, 12.0)) < 20.0:
			near += 1
		for other: PhysicalTimber in timber_nodes:
			if other != tree:
				gap = minf(gap, point.distance_to(Vector2(other.global_position.x,
					other.global_position.z)))
		for group: Array in Region.POINTS.values():
			for item: Vector2 in group:
				clearance = minf(clearance, point.distance_to(item + Vector2(0.0, 12.0)))
	_check(mapped == EDGE_TREE_COUNT, "Every edge pine maps to an appended edge_pine row")
	_check(heights_ok == EDGE_TREE_COUNT, "Every edge pine stands on its Terrain3D height")
	_check(edge_contracts.size() == 3, "The edge pines cover all three tree contracts")
	_check(trunk_bodies == EDGE_TREE_COUNT, "Every edge pine owns a standing trunk body")
	_check(collision_residual == 0, "No edge pine keeps a residual decorative collider")
	_check(near >= MIN_EDGE_NEAR_COUNT and clearance >= MIN_EDGE_RESOURCE_CLEARANCE
		and gap >= MIN_EDGE_TREE_SPACING and slope <= EDGE_MAX_SLOPE,
		"Edge pines stay near the departure, clear of resources and trees on gentle ground (near=%d clearance=%.2f gap=%.2f slope=%.3f)"
		% [near, clearance, gap, slope])


func _min_spacing(trees: Array) -> float:
	var best := INF
	for first in range(trees.size()):
		var a: Array = trees[first]["position"]
		for second in range(first + 1, trees.size()):
			var b: Array = trees[second]["position"]
			best = minf(best, Vector2(float(a[0]) - float(b[0]), float(a[2]) - float(b[2])).length())
	return best


func _min_cross_spacing(first_group: Array, second_group: Array) -> float:
	var best := INF
	for first: Dictionary in first_group:
		var a: Array = first["position"]
		for second: Dictionary in second_group:
			var b: Array = second["position"]
			best = minf(best, Vector2(float(a[0]) - float(b[0]), float(a[2]) - float(b[2])).length())
	return best


func _min_other_placement_distance(solo: Array) -> float:
	var best := INF
	for raw_tree: Variant in solo:
		if not raw_tree is Dictionary:
			continue
		var tree: Dictionary = raw_tree
		if str(tree.get("kind", "")) != "timber" or str(tree.get("id", "")).begins_with("timber_"):
			continue
		var a: Array = tree["position"]
		for raw_other: Variant in solo:
			if not raw_other is Dictionary:
				continue
			var other: Dictionary = raw_other
			if str(other.get("kind", "")) in ["pine", "timber"]:
				continue
			var b: Array = other["position"]
			best = minf(best, Vector2(float(a[0]) - float(b[0]), float(a[2]) - float(b[2])).length())
	return best


func _mounted_spacing(trees: Array[PhysicalTimber]) -> Vector2:
	var best_new := INF
	var best_old := INF
	for first in range(trees.size()):
		for second in range(first + 1, trees.size()):
			var a := trees[first]
			var b := trees[second]
			var distance := Vector2(a.global_position.x - b.global_position.x,
				a.global_position.z - b.global_position.z).length()
			var a_new := not str(a.name).begins_with("timber_")
			var b_new := not str(b.name).begins_with("timber_")
			if a_new and b_new:
				best_new = minf(best_new, distance)
			elif a_new or b_new:
				best_old = minf(best_old, distance)
	return Vector2(best_new, best_old)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
