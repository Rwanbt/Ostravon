extends SceneTree

# Cell deposit in the real scene: the struck cell is the one that goes, only
# exposed cells can be struck, the volume shrinks, the collisions follow, and
# the reserve is exactly the cell count.

const ResourceNode = preload("res://labs/harvesting_lab/resource_node.gd")

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(120.0).timeout.connect(func() -> void:
		push_error("Mining cell test timed out.")
		quit(1))
	change_scene_to_file("res://labs/harvesting_lab/mining_lab.tscn")
	await scene_changed
	await process_frame
	await process_frame
	var lab := current_scene
	_expect(int(lab.get("_equipment").call("equip", 5)) == 0, "Pickaxe equipped for controlled impacts")
	var nodes := _deposits(lab)
	if nodes.size() != 3:
		_expect(false, "Deposits spawned")
		_finish()
		return
	var cells: ResourceNode = nodes[0]
	var reference: ResourceNode = nodes[1]
	var iron: ResourceNode = nodes[2]
	var world = lab.get_node("MiningFragments")
	_expect(cells.fragment_count() == 24, "Twenty-four stone cells")
	_expect(reference.fragment_count() == 10, "The older stone deposit stays as reference")
	_expect(iron.fragment_count() == 23, "Twenty-three iron cells")
	_expect(iron.strikes_per_cell == 3, "Iron keeps its three strikes per cell")
	_expect(cells.deposit.capacity() == cells.fragment_count(), "Reserve equals the stone cell count")
	_expect(iron.deposit.capacity() == iron.fragment_count(), "Reserve equals the iron cell count")
	_expect(iron.unsupported_count() == 0, "No iron cell starts without support")
	# Impact and destroyed cell correspond, from several directions.
	var destroyed := 0
	for direction: Vector3 in [Vector3(0, 1.2, 1.4), Vector3(1.4, 1.0, 0), Vector3(-1.4, 1.0, 0.2)]:
		var impact: Vector3 = cells.global_position + Vector3(0, 1.1, 0) + direction * 0.15
		var before := cells.fragments_visible()
		_strike(lab, cells, impact)
		_expect(cells.fragments_visible() == before - 1, "Exactly one cell goes per strike")
		destroyed += 1
	_expect(cells.deposit.remaining() == cells.fragment_count() - destroyed,
		"The reserve follows the destroyed cells")
	# Collisions follow: the rock is still solid where nothing was destroyed.
	_expect(_blocked(lab, cells, Vector3(0, 1.1, 0)) >= 0, "Collision still covers the rock")
	# Partial damage is kept per cell and produces nothing until detachment.
	cells.strikes_per_cell = 3
	var target := cells.global_position + Vector3(0, 1.1, 0.7)
	_strike(lab, cells, target)
	var progress := int(cells.cell_state(target, -1)["progress"])
	_expect(progress == 1, "A damaged cell holds its progress")
	_strike(lab, cells, cells.global_position + Vector3(1.2, 1.0, 0))
	_expect(int(cells.cell_state(target, -1)["progress"]) == 1, "Progress survives aiming elsewhere")
	var before := cells.fragments_visible()
	_strike(lab, cells, target)
	_strike(lab, cells, target)
	_expect(cells.fragments_visible() == before - 1, "The final strike detaches the damaged cell")
	# Mining the foot of the deposit collapses what lost its support.
	cells.strikes_per_cell = 1
	_expect(cells.unsupported_count() == 0, "No cell is left without support")
	var standing := cells.fragments_visible()
	var collapsed := false
	for cell_index: int in _lowest_indices(cells, 16):
		var visible_before := cells.fragments_visible()
		_strike_cell(lab, cells, cell_index)
		if cells.fragments_visible() < visible_before - 1:
			collapsed = true
		_expect(cells.unsupported_count() == 0, "Nothing stays without support after a collapse")
		# The geometry itself, checked independently of the support graph: this
		# is the playtest defect the previous tests could not see.
		_expect(_floating_cells(lab, cells) == 0, "No visible cell floats above empty space")
	_expect(collapsed, "A foot strike collapses the cells it orphans")
	_expect(cells.fragments_visible() < standing, "The foot is exploited")
	_expect(cells.deposit.remaining() == cells.fragments_visible(),
		"One resource per destroyed or collapsed cell")
	_expect(_enlarged(lab, world), "Detached material is enlarged")
	# Exhaustion: every cell is gone, the rubble base stays, nothing returns.
	cells.strikes_per_cell = 1
	# Each remaining cell is selected explicitly, as a real collision hit would
	# report its shape index. A fixed point would stop resolving once the cells
	# under it are gone, which is the corrected gameplay behaviour.
	var guard := 0
	while cells.fragments_visible() > 0 and guard < 60:
		_strike_cell(lab, cells, _visible_indices(cells)[0])
		guard += 1
	_expect(cells.deposit.is_depleted() and cells.fragments_visible() == 0,
		"Every cell can be destroyed")
	_expect(cells.base_visible(), "The rubble base survives the exploitation")
	_expect(cells.deposit.remaining() == 0, "The reserve is spent")
	_strike(lab, cells, cells.global_position + Vector3(0, 1.1, 0.6), 0)
	_expect(cells.deposit.remaining() == 0, "Nothing beyond the reserve")
	cells.advance(1000.0)
	_expect(cells.deposit.is_depleted() and cells.fragments_visible() == 0,
		"No automatic regeneration")
	# Every destroyed stone cell produced a reachable resource like all the others.
	_expect(await _wait_for_drops(world, 24), "Every destroyed stone cell produced a resource")
	# Iron uses the same cellular system: three strikes per cell and the same
	# support graph. Working the foot from one side to the other eventually
	# orphans a cell, which must come down without hanging or duplicating.
	var iron_sequence: Array[Vector3] = [
		_cell_centre(iron, "Cell_21"), _cell_centre(iron, "Cell_22"),
		_cell_centre(iron, "Cell_18"), _cell_centre(iron, "Cell_19"),
		_cell_centre(iron, "Cell_15"), _cell_centre(iron, "Cell_11"),
		_cell_centre(iron, "Cell_16"), _cell_centre(iron, "Cell_20"),
		_cell_centre(iron, "Cell_17"), _cell_centre(iron, "Cell_14"),
		_cell_centre(iron, "Cell_09"),
	]
	var iron_collapsed := false
	var iron_detached := 0
	for iron_target: Vector3 in iron_sequence:
		var visible_before := iron.fragments_visible()
		for strike in range(iron.strikes_per_cell):
			_strike(lab, iron, iron_target)
		var lost := visible_before - iron.fragments_visible()
		_expect(lost >= 1, "An iron cell detaches on its third strike")
		iron_detached += lost
		if lost > 1:
			iron_collapsed = true
		_expect(iron.unsupported_count() == 0, "No iron cell stays without support")
		_expect(_floating_cells(lab, iron) == 0, "No visible iron cell floats above empty space")
		if iron_collapsed:
			break
	_expect(iron_collapsed, "The iron foot strike collapses the cells it orphans")
	_expect(iron_detached > 1, "The iron collapse takes more than the struck cell")
	_expect(iron.deposit.remaining() == iron.fragments_visible(),
		"One iron resource per destroyed or collapsed cell")
	_expect(await _wait_for_drops(world, 24 + iron_detached),
		"Every iron cell produced a resource")
	_expect(_falling_count(lab) == 0, "Nothing left to simulate")
	_finish()


# Independent geometric check: something must occupy the volume right under
# the foot of every visible cell, or the cell is hanging in the air. A shape
# probe, not a ray: the supporting cell usually contains the foot point.
func _floating_cells(lab: Node, node: ResourceNode) -> int:
	var count := 0
	for foot: Vector3 in node.visible_cell_feet():
		var centre: Vector3 = node.to_global(foot)
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.18, 0.12, 0.18)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = Transform3D(Basis.IDENTITY, centre - Vector3.UP * 0.08)
		query.collision_mask = 1
		query.collide_with_bodies = true
		if (lab.get_world_3d().direct_space_state.intersect_shape(query, 4) as Array).is_empty():
			count += 1
	return count


# Centre of the authored cell, which is exactly the impact resolution point.
func _cell_centre(node: ResourceNode, cell_name: String) -> Vector3:
	var cell := node.find_child(cell_name, true, false) as Node3D
	return cell.global_position if cell != null else node.global_position


func _strike(lab: Node, node: ResourceNode, impact: Vector3, shape := -1) -> void:
	var player = lab.get("_player")
	player.global_position = node.global_position + Vector3(0, 0.2, 1.2)
	lab.call("_extract", {"collider": node, "position": impact, "normal": Vector3(0, 0, 1),
		"shape": shape})


# Controlled mechanics strike on a chosen cell: the reachable impact point keeps
# the lab's reach check valid while the shape reports the exact cell, as a real
# collision hit does.
func _strike_cell(lab: Node, node: ResourceNode, index: int) -> void:
	var shape := -1
	var shapes: Dictionary = node.get("_shape_cells")
	for key: int in shapes:
		if int(shapes[key]) == index:
			shape = key
			break
	_strike(lab, node, node.global_position + Vector3(0, 0.8, 1.0), shape)


func _visible_indices(node: ResourceNode) -> Array[int]:
	var result: Array[int] = []
	var fragments: Array = node.get("_fragments")
	for index in fragments.size():
		if fragments[index].visible:
			result.append(index)
	return result


# Lowest visible cells first: this is the foot of the deposit, whatever the
# authored ids.
func _lowest_indices(node: ResourceNode, count: int) -> Array[int]:
	var rows: Array = []
	var fragments: Array = node.get("_fragments")
	for index in fragments.size():
		if not fragments[index].visible:
			continue
		var box: AABB = fragments[index].global_transform * fragments[index].get_aabb()
		rows.append([box.position.y, index])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var result: Array[int] = []
	for row: Array in rows.slice(0, count):
		result.append(int(row[1]))
	return result


func _enlarged(lab: Node, world: Node) -> bool:
	for parent in [lab, world]:
		for child in parent.get_children():
			if not child is RigidBody3D:
				continue
			# The factor scales the geometry and its shapes, never the body.
			for part in (child as Node).get_children():
				if part is Node3D and (part as Node3D).scale.x > 1.4:
					return true
	return false


func _deposits(lab: Node) -> Array:
	var nodes: Array = []
	for child in lab.get_node("Resources").get_children():
		if child is ResourceNode:
			nodes.append(child)
	return nodes


func _blocked(lab: Node, node: ResourceNode, offset: Vector3) -> int:
	var from := node.global_position + offset + Vector3(0, 0, 3.0)
	var to := node.global_position + offset - Vector3(0, 0, 3.0)
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [])
	var hit: Dictionary = lab.get_world_3d().direct_space_state.intersect_ray(query)
	return int(hit.get("shape", -1)) if not hit.is_empty() else -1


func _falling_count(lab: Node) -> int:
	var count := 0
	for child in lab.get_children():
		if str(child.name).begins_with("FallingFragment"):
			count += 1
	return count


func _wait_for_drops(world: Node, count: int) -> bool:
	for frame in 1800:
		if int(world.call("drop_count")) >= count and int(world.call("drop_count")) > 0:
			return true
		await physics_frame
	return false


func _finish() -> void:
	# Let Godot process the stopped audio players before quitting the engine.
	unload_current_scene()
	await process_frame
	await process_frame
	print("Mining cell: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
