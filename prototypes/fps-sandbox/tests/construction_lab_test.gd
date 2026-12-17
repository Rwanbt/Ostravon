extends SceneTree

## Targeted P0.1.1 compatibility checks for the isolated Construction Lab:
## modular profile validation, valid/invalid placement, typed refusals,
## collisions, snapping, rotation, chained pieces, workbench preservation and
## dismantling. Supersedes the P0.1 coordinates now that modular dimensions and
## anchors are the reference contract; workbench placement is unchanged.

const Catalog = preload("res://systems/construction/construction_catalog.gd")
const State = preload("res://systems/construction/construction_state.gd")
const Placement = preload("res://systems/construction/construction_placement.gd")
const Factory = preload("res://systems/construction/construction_piece_factory.gd")
const World = preload("res://labs/construction_lab/construction_world.gd")
const PROFILES_PATH := "res://systems/construction/construction_profiles.json"

var _checks: int = 0
var _failures: int = 0
var _catalog: ConstructionCatalog
var _state: ConstructionState
var _world: ConstructionWorld


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	_failures += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", message])


func _frames(count: int) -> void:
	for index in count:
		await physics_frame


func _run() -> void:
	create_timer(45.0).timeout.connect(func(): quit(1))
	_catalog = Catalog.new()
	if _catalog.load_file(PROFILES_PATH) != OK:
		push_error(_catalog.last_error)
		quit(1)
		return
	_world = World.new()
	root.add_child(_world)
	_state = State.new(_catalog)
	_world.setup(_catalog, _state)
	_world.build_environment()
	await _frames(3)
	_check_catalog()
	_check_preview_feedback()
	await _check_valid_and_invalid()
	await _check_collisions()
	await _check_snap_rotation_and_chain()
	await _check_dismantle()
	print("Construction Lab: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_catalog() -> void:
	_expect(_catalog.size() == 13, "Thirteen construction profiles load in P0.1.3")
	for profile_id: String in ["foundation", "floor", "small_floor", "wall", "half_wall",
			"post", "beam_1m", "beam_2m", "workbench"]:
		_expect(_catalog.contains(profile_id), "Profile exists: %s" % profile_id)
	_expect(is_equal_approx(_catalog.max_snap_distance(), 1.6), "Snap distance comes from the profile document")
	_expect(_catalog.rotation_steps() == 4, "Modular rotation uses four 90 degree steps")
	_expect(Factory.uses_model(_catalog.profile("workbench")), "The workbench reuses its existing GLB asset")
	var invalid := Catalog.new()
	_expect(invalid.load_json("{") != OK and not invalid.last_error.is_empty(), "Malformed JSON is rejected")
	_expect(invalid.load_json('{"schema_version":1,"profiles":[]}') != OK, "Empty profile list is rejected")
	_expect(invalid.load_json('{"schema_version":1,"profiles":[{"id":"x","display_name":"X","role":"post","base_size":[1,1,1],"ground_allowed":true,"primitive":"box","anchors":[]}]}') != OK,
		"Profile without anchors is rejected")


func _check_preview_feedback() -> void:
	var preview := Factory.build_preview(_catalog.profile("foundation"))
	root.add_child(preview)
	var meshes := _mesh_instances(preview)
	_expect(not meshes.is_empty(), "Provisional preview builds a visible mesh")
	if not meshes.is_empty():
		var valid_material := meshes[0].material_override as StandardMaterial3D
		_expect(valid_material != null and valid_material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA,
			"Preview is translucent before placement")
		_expect(valid_material != null and valid_material.albedo_color.g > valid_material.albedo_color.r,
			"Valid preview uses the green indicator")
		Factory.set_preview_valid(preview, false)
		var invalid_material := meshes[0].material_override as StandardMaterial3D
		_expect(invalid_material != null and invalid_material.albedo_color.r > invalid_material.albedo_color.g,
			"Invalid preview uses the red indicator")
	preview.queue_free()


func _check_valid_and_invalid() -> void:
	var ground_origin := Vector3(0.0, 5.0, 0.0)
	var down := Vector3.DOWN
	var beam_ground := _world.try_place("beam_2m", Vector3(-4.0, 5.0, 3.0), down)
	_expect(not bool(beam_ground.get("ok", false)) and str(beam_ground.get("reason", "")) == Placement.UNSUPPORTED_SURFACE,
		"A beam cannot be placed on the ground")
	var floor_ground := _world.try_place("floor", Vector3(-4.0, 5.0, 4.0), down)
	_expect(not bool(floor_ground.get("ok", false)) and str(floor_ground.get("reason", "")) == Placement.UNSUPPORTED_SURFACE,
		"A floor cannot be placed on the ground")
	_expect(_state.piece_count() == 0 and _state.next_uid() == State.INITIAL_UID,
		"Refusals allocate no uid and mutate nothing")
	var sky := _world.evaluate("foundation", ground_origin, Vector3.UP, 0)
	_expect(not bool(sky.get("ok", false)) and str(sky.get("reason", "")) == Placement.NO_TARGET,
		"Empty sky is refused as NO_TARGET")
	var far := _world.evaluate("foundation", Vector3(0.0, 10.0, 0.0), down, 0)
	_expect(not bool(far.get("ok", false)) and str(far.get("reason", "")) == Placement.OUT_OF_REACH,
		"A target beyond reach is refused as OUT_OF_REACH")

	var solution := _world.evaluate("foundation", ground_origin, down, 0)
	_expect(bool(solution.get("ok", false)) and bool(solution.get("has_transform", false)),
		"Foundation ground placement is valid")
	var placed := _world.try_place("foundation", ground_origin, down, 0)
	_expect(bool(placed.get("ok", false)) and int(placed.get("uid", 0)) == 1, "First placed piece receives uid 1")
	var transform: Transform3D = placed["transform"]
	_expect(_near(transform.origin, Vector3.ZERO), "Foundation sits at the aimed ground point")
	var record := _state.piece(1)
	_expect(str(record.get("profile_id", "")) == "foundation" and str(record.get("state", "")) == "placed",
		"State stores the placed profile")
	_expect(int(record.get("health", 0)) == 150 and is_equal_approx(float(record.get("length_scale", 0.0)), 1.0),
		"Future-facing health and length_scale fields are populated")
	_expect(_state.revision == 1 and _state.next_uid() == 2, "State revision and uid allocation advance once")
	await _frames(2)

	var wrong_anchor := _world.try_place("beam_2m", Vector3(0.99, 5.0, -0.99), down, 0)
	_expect(not bool(wrong_anchor.get("ok", false)) and str(wrong_anchor.get("reason", "")) == Placement.NO_COMPATIBLE_ANCHOR,
		"A beam is refused on a foundation corner that only accepts posts")
	_expect(_state.piece_count() == 1 and _state.next_uid() == 2, "Anchor refusal leaves the registry unchanged")


func _check_collisions() -> void:
	var down := Vector3.DOWN
	var obstacle := _world.evaluate("foundation", Vector3(6.6, 5.0, -3.0), down, 0)
	_expect(not bool(obstacle.get("ok", false)) and str(obstacle.get("reason", "")) == Placement.COLLISION,
		"A foundation overlapping a lab obstacle is refused for collision")
	_expect(bool(obstacle.get("has_transform", false)), "A collision refusal keeps its transform for the red preview")
	var before_uid := _state.next_uid()
	var refused := _world.try_place("foundation", Vector3(6.6, 5.0, -3.0), down, 0)
	_expect(not bool(refused.get("ok", false)) and _state.piece_count() == 1 and _state.next_uid() == before_uid,
		"Collision refusal creates no piece and no uid")
	var against_piece := _world.try_place("workbench", Vector3(1.2, 5.0, 0.0), down, 0)
	_expect(not bool(against_piece.get("ok", false)) and str(against_piece.get("reason", "")) == Placement.COLLISION,
		"A workbench overlapping the placed foundation is refused for collision")
	var stacked := _world.evaluate("foundation", Vector3(0.0, 5.0, 0.0), down, 0)
	_expect(bool(stacked.get("ok", false))
		and str(stacked.get("target_anchor", "")) == "top_center"
		and str(stacked.get("piece_anchor", "")) == "base"
		and _near((stacked.get("transform", Transform3D.IDENTITY) as Transform3D).origin,
			Vector3(0.0, 0.3, 0.0), 0.002),
		"Aiming a foundation at an existing foundation top stacks it exactly at +0.30 m")


func _check_snap_rotation_and_chain() -> void:
	var down := Vector3.DOWN
	var post_nw := _world.try_place("post", Vector3(-0.99, 5.0, -0.99), down, 0)
	_expect(bool(post_nw.get("ok", false)) and int(post_nw.get("uid", 0)) == 2,
		"Post snaps to foundation corner post_nw")
	_expect(str(post_nw.get("target_anchor", "")) == "post_nw" and str(post_nw.get("piece_anchor", "")) == "base",
		"Post reports the paired anchors post_nw -> base")
	_expect(_near((post_nw["transform"] as Transform3D).origin, Vector3(-1.0, 0.3, -1.0)),
		"Post origin matches the corner anchor position")
	await _frames(2)
	var post_se := _world.try_place("post", Vector3(0.99, 5.0, 0.99), down, 0)
	_expect(bool(post_se.get("ok", false)) and int(post_se.get("uid", 0)) == 3,
		"A second post snaps to the opposite foundation corner")
	await _frames(2)

	var beam_side := _world.try_place("beam_2m", Vector3(3.0, 2.69, 1.0), Vector3.LEFT, 0)
	_expect(bool(beam_side.get("ok", false)) and int(beam_side.get("uid", 0)) == 4,
		"Beam snaps to the side of the second post at beam level")
	_expect(str(beam_side.get("target_anchor", "")) == "beam_px" and str(beam_side.get("piece_anchor", "")) == "end_a",
		"Beam reports beam_px -> end_a")
	_expect(_near((beam_side["transform"] as Transform3D).origin, Vector3(2.0, 2.58, 1.0)),
		"Beam spans outward from the post centre line")
	await _frames(2)

	var floor_solution := _world.try_place("floor", Vector3(0.0, 5.0, 0.0), down, 0)
	_expect(bool(floor_solution.get("ok", false)) and int(floor_solution.get("uid", 0)) == 5,
		"Floor snaps to the foundation top centre")
	_expect(str(floor_solution.get("target_anchor", "")) == "top_center" and str(floor_solution.get("piece_anchor", "")) == "base",
		"Floor reports top_center -> base")
	_expect(_near((floor_solution["transform"] as Transform3D).origin, Vector3(0.0, 0.3, 0.0)),
		"Floor rests on the foundation top")
	await _frames(2)

	var wall_solution := _world.try_place("wall", Vector3(0.0, 2.0, -0.93), down, 0)
	_expect(bool(wall_solution.get("ok", false)) and int(wall_solution.get("uid", 0)) == 6,
		"Wall snaps to the floor north edge")
	_expect(_near((wall_solution["transform"] as Transform3D).origin, Vector3(0.0, 0.44, -0.93)),
		"Wall rests on the floor top edge")
	await _frames(2)
	_expect(_state.piece_count() == 6 and _world.piece_node_count() == 6,
		"Six chained pieces exist in state and scene")
	_expect(_state.contains(1) and _state.contains(2) and _state.contains(3) and _state.contains(4)
		and _state.contains(5) and _state.contains(6), "The chain keeps all six uids")

	var wall_zero := _world.evaluate("half_wall", Vector3(0.0, 2.0, 0.93), down, 0)
	var wall_rotated := _world.evaluate("half_wall", Vector3(0.0, 2.0, 0.93), down, 1)
	_expect(bool(wall_zero.get("ok", false)) and bool(wall_rotated.get("ok", false)),
		"Half-wall edge anchor is valid in both rotations")
	var zero_transform: Transform3D = wall_zero["transform"]
	var rotated_transform: Transform3D = wall_rotated["transform"]
	_expect(_near(zero_transform.origin, Vector3(-0.5, 0.44, 0.93))
		and _near(rotated_transform.origin, zero_transform.origin),
		"Rotated half-wall pivots around the snap anchor")
	_expect(absf((rotated_transform.basis * Vector3(1.0, 0.0, 0.0)).dot(Vector3.BACK)) > 0.99,
		"90 degree rotation turns the half-wall width toward Z")
	_expect(int(wall_rotated.get("rotation_steps", -1)) == 1 and is_equal_approx(float(wall_rotated.get("yaw_degrees", 0.0)), 90.0),
		"Rotation is reported as a discrete 90 degree step")
	var negative := _world.evaluate("half_wall", Vector3(0.0, 2.0, 0.93), down, -1)
	_expect(int(negative.get("rotation_steps", -1)) == 3 and is_equal_approx(float(negative.get("yaw_degrees", 0.0)), 270.0),
		"Negative rotation wraps deterministically to 270 degrees")

	var expected_basis := Basis(Vector3.UP, PI * 0.5)
	var workbench_yaw := _world.try_place("workbench", Vector3(-4.0, 5.0, 3.0), down, 1)
	_expect(bool(workbench_yaw.get("ok", false)) and int(workbench_yaw.get("uid", 0)) == 7,
		"The existing workbench asset places on the ground with rotation")
	var workbench_transform: Transform3D = workbench_yaw["transform"]
	_expect(_near(workbench_transform.origin, Vector3(-4.0, 0.0, 3.0))
		and (workbench_transform.basis * Vector3(1.0, 0.0, 0.0)).is_equal_approx(expected_basis * Vector3(1.0, 0.0, 0.0)),
		"Ground rotation pivots around the placement point")
	_expect(Factory.uses_model(_catalog.profile("workbench")), "Placed workbench keeps the existing GLB binding")


func _check_dismantle() -> void:
	var hit_origin := Vector3(0.0, 1.5, -3.0)
	var removed := _world.try_dismantle_aimed(hit_origin, Vector3(0.0, 0.0, 1.0))
	_expect(bool(removed.get("ok", false)) and int(removed.get("uid", 0)) == 6 and str(removed.get("profile_id", "")) == "wall",
		"Aimed dismantling removes the wall and reports its uid")
	_expect(not _state.contains(6) and _world.piece_node(6) == null, "Dismantled piece leaves state and scene")
	_expect(_state.piece_count() == 6 and _world.piece_node_count() == 6, "Other pieces are preserved after dismantling")
	var count_before := _state.piece_count()
	var replay := _world.try_dismantle(6)
	_expect(not bool(replay.get("ok", false)) and str(replay.get("reason", "")) == "UNKNOWN_PIECE"
		and _state.piece_count() == count_before, "Dismantling the same uid twice never double-removes")
	var ground := _world.try_dismantle_aimed(Vector3(4.0, 5.0, 4.0), Vector3.DOWN)
	_expect(not bool(ground.get("ok", false)) and str(ground.get("reason", "")) == "NOT_A_PIECE",
		"Aiming at the ground refuses dismantling")
	var replacement := _world.try_place("foundation", Vector3(4.0, 5.0, 4.0), Vector3.DOWN, 0)
	_expect(bool(replacement.get("ok", false)) and int(replacement.get("uid", 0)) == 8,
		"A new placement after dismantling receives a fresh uid")
	_expect(_state.contains(1) and _state.contains(2) and _state.contains(3) and _state.contains(4)
		and _state.contains(5) and _state.contains(7), "Unrelated pieces keep their identity")


func _near(a: Vector3, b: Vector3, epsilon: float = 0.01) -> bool:
	return a.distance_to(b) <= epsilon


func _mesh_instances(node: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		result.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		result.append_array(_mesh_instances(child))
	return result
