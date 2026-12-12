extends SceneTree

## tree-v1 contract test: three trees, one code path.
##
## The shipped pine must keep the exact numbers it had before the contract
## existed; the two variants must build, chop, fall, settle and cut a log from
## their manifest alone. No camera, no inventory: the strike path is driven
## directly, the way the obstacle check already does it.

const IDS: Array[String] = ["ostravon-pine", "ostravon-pin-eleve", "ostravon-pin-trapu"]
## Values measured on ostravon-pine before the contract existed.
const LEGACY_AIM_RADIUS := 0.19
const LEGACY_TRUNK_TOP := 2.4
const LEGACY_FALL_OFFSET := Vector3(0.060719, 2.52, 0.040492)
const LEGACY_FALL_MASS := 104.0

var _checks := 0
var _failures := 0
var _scene: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(90.0).timeout.connect(func() -> void: quit(1))
	_scene = Node3D.new()
	root.add_child(_scene)
	# A flat floor: a falling trunk only settles once it reports a contact.
	var ground := StaticBody3D.new()
	var ground_shape := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(600.0, 1.0, 600.0)
	ground_shape.shape = ground_box
	ground.add_child(ground_shape)
	_scene.add_child(ground)
	ground.position = Vector3(0.0, -0.5, 0.0)
	await physics_frame

	# Each tree gets its own patch of ground: overlapping trunks would fall on
	# each other and never settle, which is not what this test is about.
	var index := 0
	for id in IDS:
		await _verify_contract(id, Vector3(index * 40.0, 0.0, 0.0))
		index += 1
	await _verify_independence(Vector3(140.0, 0.0, 0.0))
	await _verify_unknown_contract()
	_finish()


func _verify_contract(id: String, at: Vector3) -> void:
	var data := TreeContract.load_for(id)
	_check(not data.is_empty(), "%s: contract loads" % id)
	if data.is_empty():
		return
	_check(TreeContract.validate(data).is_empty(), "%s: contract validates" % id)
	var geometry: Dictionary = data["geometry"]
	var topology: Dictionary = data["topology"]
	if id != "ostravon-pine":
		_check(float(geometry["chop_zone"]["top_m"]) <= float(geometry["crown_start_m"]),
			"%s: chop band stays below the crown" % id)

	var tree := await _spawn(id, at)
	if tree == null:
		return
	_check(tree.contract_id == id, "%s: instance keeps its contract id" % id)
	_check(tree.display_name == str(data["display_name"]), "%s: display name comes from data" % id)
	_check(is_equal_approx(tree.trunk_top, float(geometry["chop_zone"]["top_m"])),
		"%s: chop zone top applied to the grid" % id)
	_check(is_equal_approx(tree.grid.top, tree.trunk_top), "%s: grid carries the same top" % id)
	_check(tree.fall_body_offset.distance_to(TreeContract.vector3(geometry["fall_body_offset_godot_m"])) < 1e-6,
		"%s: falling body offset from the manifest" % id)

	# Topology the cut-mesh reconstruction depends on.
	_check(tree._surface._heights.size() == int(topology["trunk_rings"]),
		"%s: trunk has %d rings (found %d)" % [id, topology["trunk_rings"], tree._surface._heights.size()])
	var sector_counts := {}
	for row in tree._surface._rings:
		sector_counts[row.size()] = true
	_check(sector_counts.size() == 1 and sector_counts.has(int(topology["trunk_sectors"])),
		"%s: every ring has %d sectors" % [id, topology["trunk_sectors"]])

	# Materials, pivot, collision, physics centre.
	var trunk: MeshInstance3D = tree._standing_trunk
	_check(trunk != null, "%s: named trunk node found" % id)
	if trunk != null:
		_check(trunk.mesh.get_surface_count() >= 2, "%s: trunk exposes bark and end grain" % id)
		for surface in trunk.mesh.get_surface_count():
			var material := trunk.mesh.surface_get_material(surface) as BaseMaterial3D
			_check(material != null and material.albedo_texture != null,
				"%s: surface %d carries a texture" % [id, surface])
		_check(absf(trunk.get_aabb().position.y) < 0.02, "%s: trunk sits on the ground pivot" % id)
	_check(tree._standing_collision.shape is ConcavePolygonShape3D
		and (tree._standing_collision.shape as ConcavePolygonShape3D).get_faces().size() > 0,
		"%s: trunk collision mirrors the mesh" % id)
	_check(absf(tree.fall_mass - LEGACY_FALL_MASS) > 0.001 or id == "ostravon-pine",
		"%s: mass uses the geometry caliper" % id)
	if id == "ostravon-pine":
		_check(is_equal_approx(tree.fall_mass, LEGACY_FALL_MASS),
			"legacy pine keeps its 104 kg fall mass")
	else:
		_check(not is_equal_approx(tree.fall_mass, LEGACY_FALL_MASS),
			"%s: fall mass scales with the trunk" % id)

	# Aim follows the real profile at the struck height.
	var low := tree._aim_radius_at(0.30)
	var high := tree._aim_radius_at(tree.trunk_top - 0.05)
	_check(low > 0.02 and high > 0.0, "%s: aim radius is positive" % id)
	if id == "ostravon-pine":
		_check(is_equal_approx(low, LEGACY_AIM_RADIUS) and is_equal_approx(high, LEGACY_AIM_RADIUS),
			"legacy pine keeps its pinned 0.19 m aim radius")
	else:
		_check(low > high + 0.005,
			"%s: aim narrows up the trunk (%.3f -> %.3f)" % [id, low, high])

	# Chop, fall, settle, cut.
	for hit in PhysicalTimber.CHOPS_TO_FELL:
		tree.call("_chop", tree.global_position + Vector3(-0.15, 0.52, 0.0), Vector3.LEFT)
	_check(tree.state == PhysicalTimber.State.FALLING, "%s: fourth chop releases the trunk" % id)
	var body := tree.get_node_or_null("FallingTrunk") as RigidBody3D
	_check(body != null and body.position.is_equal_approx(tree.fall_body_offset),
		"%s: falling body sits on its physics centre" % id)
	_check(tree.has_node("Stump"), "%s: stump stays in the world" % id)
	if body == null:
		return
	for frame in range(900):
		if tree.state == PhysicalTimber.State.FALLEN:
			break
		await physics_frame
	_check(tree.state == PhysicalTimber.State.FALLEN and body.freeze, "%s: trunk settles" % id)
	if tree.state != PhysicalTimber.State.FALLEN:
		return
	var local := Vector3(0.0,
		float(tree._split_height) + PhysicalTimber.MIN_LOG_LENGTH + 0.10 - tree.fall_body_offset.y, 0.0)
	tree.call("_cut_log", body.to_global(local), Vector3.UP)
	_check(tree.state == PhysicalTimber.State.LOG_READY and tree.has_node("CutLog"),
		"%s: one hit separates a log" % id)
	var log_body := tree.get_node_or_null("CutLog") as RigidBody3D
	if log_body != null:
		_check(log_body.mass > 1.0, "%s: log has a physical mass" % id)


func _verify_independence(at: Vector3) -> void:
	var first := await _spawn("ostravon-pin-eleve", at)
	var second := await _spawn("ostravon-pin-trapu", at + Vector3(40.0, 0.0, 0.0))
	if first == null or second == null:
		return
	first.stock_instance_id = 3001
	second.stock_instance_id = 3002
	first.call("_chop", first.global_position + Vector3(-0.15, 0.52, 0.0), Vector3.LEFT)
	first.call("_chop", first.global_position + Vector3(-0.15, 0.52, 0.0), Vector3.LEFT)
	_check(first.accepted_chops == 2 and second.accepted_chops == 0,
		"two trees keep separate chop counts")
	_check(first.grid.total_damage() > 0.0 and second.grid.total_damage() == 0.0,
		"two trees keep separate damage grids")
	_check(first.stock_instance_id != second.stock_instance_id,
		"two trees reserve distinct stock instance ids")
	_check(first.contract_id != second.contract_id, "two trees keep their own contract")
	first.free()
	second.free()


func _verify_unknown_contract() -> void:
	_check(TreeContract.load_for("ostravon-not-a-tree", true).is_empty(),
		"an unknown contract is refused instead of built")
	# A missing chop zone or a drift between the models must also be refused.
	var broken := TreeContract.load_for("ostravon-pin-eleve", true).duplicate(true)
	broken["geometry"].erase("fall_body_offset_godot_m")
	_check(not TreeContract.validate(broken).is_empty(),
		"a contract without a falling body offset is refused")
	broken = TreeContract.load_for("ostravon-pin-eleve", true).duplicate(true)
	broken["models"]["standing"] = "res://assets/environment/forestry/nope.glb"
	_check(not TreeContract.validate(broken).is_empty(),
		"a contract pointing at a missing model is refused")


func _spawn(id: String, at: Vector3) -> PhysicalTimber:
	var tree := PhysicalTimber.new()
	tree.name = "Tree_" + id
	tree.position = at
	if tree.configure_tree(id) != OK:
		_check(false, "%s: contract configures an instance" % id)
		tree.free()
		return null
	_scene.add_child(tree)
	await physics_frame
	return tree


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	push_error(message)


func _finish() -> void:
	print("Tree contract: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures else 0)
