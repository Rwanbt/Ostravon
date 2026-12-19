extends SceneTree

## P0.1.5/B.2 experimental checks: pilot kit compliant with the V2 axis-2m
## contract (selected by Scott, reviewing pending joint Erwan validation).
## Verifies profiles/models/shared materials, actual placement through the
## P0.1.5 solver, technical overlays (exposed rims, post-free corner trims),
## independent rope props, the complete cabin scene and FPS entry/stairs.
## Human artistic/functional validation remains separate.

const Catalog = preload("res://systems/construction/construction_catalog.gd")
const State = preload("res://systems/construction/construction_state.gd")
const Placement = preload("res://systems/construction/construction_placement.gd")
const Factory = preload("res://systems/construction/construction_piece_factory.gd")
const WorldB2 = preload("res://labs/construction_lab/construction_world_b2.gd")
const MaterialLibrary = preload("res://labs/construction_lab/construction_material_library_b2.gd")
const B2_PROFILES := "res://systems/construction/construction_profiles_b2.json"
const V2_PROFILES := "res://systems/construction/construction_profiles_axis_v1.json"
const B2_SCENE := "res://labs/construction_lab/construction_recette_b2.tscn"
const B2_DIR := "res://assets/environment/construction/b2"
const DOWN := Vector3.DOWN
const LEFT := Vector3.LEFT
const RIGHT := Vector3.RIGHT
const FORWARD := Vector3.FORWARD
const BACK := Vector3.BACK

var _checks: int = 0
var _failures: int = 0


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
	create_timer(180.0).timeout.connect(func(): quit(1))
	_check_contract_and_profiles()
	_check_manifest_and_materials()
	await _check_pilot_placement_and_overlays()
	await _check_b2_scene_and_fps()
	print("Construction B.2: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_contract_and_profiles() -> void:
	var v2_raw := _read_json(V2_PROFILES)
	var contract: Dictionary = v2_raw.get("contract", {})
	_expect(str(contract.get("version", "")) == "2.0.0-review"
		and str(contract.get("status", "")) == "reviewing"
		and str(contract.get("pending", "")).contains("Erwan"),
		"V2 contract is ready for joint review (2.0.0-review, reviewing, Erwan pending)")
	var b2_raw := _read_json(B2_PROFILES)
	_expect(str(b2_raw.get("contract", {}).get("version", "")) == "2.0.0-review",
		"B.2 profiles inherit the reviewing V2 contract")
	var catalog := Catalog.new()
	_expect(catalog.load_file(B2_PROFILES) == OK, "B.2 integration profiles load")
	_expect(catalog.size() == 15, "B.2 profile set adds two wall variants to the 13 V2 profiles")
	var produced_ids := ["foundation", "floor", "wall", "wall_vertical", "wall_halflog",
		"post", "beam_1m", "beam_2m"]
	var provisional_ids := ["small_floor", "half_wall", "workbench", "door_frame",
		"window_wall", "stair", "floor_opening"]
	for profile_id: String in produced_ids:
		var profile := catalog.profile(profile_id)
		var model_path := str(profile.get("model", ""))
		_expect(str(profile.get("visual_kit", "")) == "b2_pilot"
			and not model_path.is_empty() and ResourceLoader.exists(model_path)
			and Factory.uses_model(profile),
			"%s uses an existing B.2 pilot GLB visual" % profile_id)
	for profile_id: String in provisional_ids:
		var profile := catalog.profile(profile_id)
		var model_path := str(profile.get("model", ""))
		var provisional_ok := str(profile.get("visual_kit", "")) == "provisional_p015"
		if profile_id != "workbench":
			provisional_ok = provisional_ok and model_path.is_empty()
		_expect(provisional_ok, "%s stays explicitly marked provisional (P0.1.5 visual)" % profile_id)
	var wall := catalog.profile("wall")
	for variant_id: String in ["wall_vertical", "wall_halflog"]:
		var variant := catalog.profile(variant_id)
		_expect(str(variant.get("role", "")) == "wall"
			and _same_vector(variant.get("base_size", []), wall.get("base_size", []))
			and _same_anchors(variant.get("anchors", []), wall.get("anchors", []))
			and _same_collision(variant, wall),
			"%s keeps the exact wall dimensions, anchors and collision boxes" % variant_id)
	# Provisional external anchors/behaviour of the V2 JSON snapshot still match b2 raw contract section.
	var b2_profiles: Dictionary = {}
	for profile: Dictionary in b2_raw.get("profiles", []):
		b2_profiles[str(profile.get("id", ""))] = profile
	var common: Array[String] = ["foundation", "floor", "small_floor", "wall", "half_wall", "post",
		"beam_1m", "beam_2m", "workbench", "door_frame", "window_wall", "stair", "floor_opening"]
	var shared_contract := true
	for profile_id: String in common:
		var v2_profile: Dictionary = b2_profiles.get(profile_id, {})
		var original: Dictionary = {}
		for candidate: Dictionary in v2_raw.get("profiles", []):
			if str(candidate.get("id", "")) == profile_id:
				original = candidate
				break
		if original.is_empty() or not _same_vector(v2_profile.get("base_size", []), original.get("base_size", [])) \
				or not _same_anchors(v2_profile.get("anchors", []), original.get("anchors", [])) \
				or not _same_collision(v2_profile, original):
			shared_contract = false
	_expect(shared_contract, "All 13 inherited profiles keep identical V2 dimensions, anchors and collisions")


func _check_manifest_and_materials() -> void:
	var manifest_path := B2_DIR + "/materials/materials_manifest.json"
	var manifest := _read_json(manifest_path)
	var materials: Dictionary = manifest.get("materials", {})
	_expect(materials.size() == 5 and int(manifest.get("total_texture_bytes", 0)) > 0
		and int(manifest.get("total_texture_bytes", 0)) < 2500000,
		"Material manifest lists five shared 512 px materials under 2.5 MB of source maps")
	var licenses_ok := true
	for material_name: String in ["b2_pine_smoked", "b2_pine_worn", "b2_end_grain", "b2_bark", "b2_hemp_rope"]:
		var entry: Dictionary = materials.get(material_name, {})
		var maps: Dictionary = entry.get("maps", {})
		if maps.size() != 4:
			licenses_ok = false
		for map_entry: Variant in maps.values():
			var file_name := str((map_entry as Dictionary).get("file", "")).get_file()
			var path := "%s/materials/%s/%s" % [B2_DIR, material_name, file_name]
			if not ResourceLoader.exists(path):
				licenses_ok = false
	_expect(licenses_ok, "All five B.2 materials expose baseColor/normal/roughness/AO maps in the project")
	var validation := _read_json(B2_DIR + "/validation.json")
	_expect(str(validation.get("status", "")) == "passed"
		and int(validation.get("assets_checked", 0)) == 12
		and int(validation.get("total_triangles", 0)) > 0,
		"Independent B.2 GLB+Godot validation passed for all 12 asset/technical GLBs")
	var library := MaterialLibrary.new()
	var stats := library.get_stats()
	_expect(int(stats.get("materials", 0)) == 5 and int(stats.get("materials_with_textures", 0)) == 5
		and int(stats.get("shared_textures", 0)) == 20 and int(stats.get("resolution_px", 0)) == 512,
		"Shared B.2 material library loads 5 materials and 20 textures at 512 px")
	var probe := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	var embedded := StandardMaterial3D.new()
	embedded.resource_name = "b2_pine_smoked"
	mesh.material = embedded
	probe.mesh = mesh
	root.add_child(probe)
	var applied := library.apply_to(probe)
	var override := probe.get_surface_override_material(0) as StandardMaterial3D
	_expect(applied == 1 and override != null and override == library.material("b2_pine_smoked"),
		"Material library replaces embedded GLB material with the shared StandardMaterial3D")
	probe.queue_free()


func _check_pilot_placement_and_overlays() -> void:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	var foundation := world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	var floor_piece := world.try_place("floor", Vector3(0, 5, 0), DOWN)
	_expect(bool(foundation.ok) and _near(foundation.transform.origin, Vector3(0, 0, 0), 0.003)
		and bool(floor_piece.ok) and _near(floor_piece.transform.origin, Vector3(0, 0.30, 0), 0.003),
		"B.2 foundation and floor place through the P0.1.5 solver at V2 datums")
	var overlays := _overlay_counts(world)
	_expect(int(overlays.get("rim_pieces", 0)) == 8 and int(overlays.get("corner_trims", 0)) == 0,
		"Standalone B.2 foundation+floor expose four rims each (8 rim overlays, no corner trim)")
	_expect(_body_shared_overrides(world, int(foundation.get("uid", 0))) > 0
		and _body_shared_overrides(world, int(floor_piece.get("uid", 0))) > 0,
		"Placed B.2 foundation/floor surfaces use shared material overrides")
	var north := world.try_place("wall", Vector3(0, 1.65, -3.0), BACK)
	var west := world.try_place("wall_halflog", Vector3(-3.0, 1.65, 0.0), RIGHT)
	_expect(bool(north.ok) and _near(north.transform.origin, Vector3(0, 0.44, -1.0), 0.003)
		and bool(west.ok) and _near(west.transform.origin, Vector3(-1, 0.44, 0.0), 0.003),
		"B.2 wall variants A and C place by vertical slot on the V2 axis edge")
	overlays = _overlay_counts(world)
	_expect(int(overlays.get("corner_trims", 0)) == 1,
		"Post-free perpendicular A/C walls create one technical corner trim overlay")
	var post := world.try_place("post", Vector3(-0.99, 5, -0.99), DOWN)
	_expect(bool(post.ok) and _near(post.transform.origin, Vector3(-1, 0.44, -1), 0.003),
		"B.2 post places on the corner grid node through the solver")
	overlays = _overlay_counts(world)
	_expect(int(overlays.get("corner_trims", 0)) == 0,
		"Adding the corner post removes the post-free corner trim overlay")
	world.try_dismantle(int(post.get("uid", 0)))
	await _frames(1)
	overlays = _overlay_counts(world)
	_expect(int(overlays.get("corner_trims", 0)) == 1,
		"Dismantling the post restores the technical corner trim overlay")
	await _cleanup(ctx)

	# Each remaining produced profile through real placement.
	for variant_id: String in ["wall_vertical"]:
		var variant_ctx := await _make_context()
		var variant_world: ConstructionWorld = variant_ctx["world"]
		variant_world.try_place("foundation", Vector3(0, 5, 0), DOWN)
		variant_world.try_place("floor", Vector3(0, 5, 0), DOWN)
		var placed := variant_world.try_place(variant_id, Vector3(0, 1.65, -3.0), BACK)
		_expect(bool(placed.ok) and _near(placed.transform.origin, Vector3(0, 0.44, -1.0), 0.003)
			and str(placed.target_anchor) == "wall_n",
			"%s places through the vertical wall slot with the same anchors" % variant_id)
		_expect(_body_shared_overrides(variant_world, int(placed.get("uid", 0))) > 0,
			"%s visual receives shared B.2 materials" % variant_id)
		await _cleanup(variant_ctx)

	var beam_ctx := await _make_context()
	var beam_world: ConstructionWorld = beam_ctx["world"]
	beam_world.try_place("foundation", Vector3(0, 5, 0), DOWN)
	beam_world.try_place("floor", Vector3(0, 5, 0), DOWN)
	beam_world.try_place("post", Vector3(-0.99, 5, -0.99), DOWN)
	var beam2 := beam_world.try_place("beam_2m", Vector3(0.0, 2.83, -1.0), LEFT)
	var beam1 := beam_world.try_place("beam_1m", Vector3(-1.04, 2.83, 0.0), FORWARD)
	_expect(bool(beam2.ok) and _near(beam2.transform.origin, Vector3(0.0, 2.72, -1.0), 0.004)
		and bool(beam1.ok) and _near(beam1.transform.origin, Vector3(-1.0, 2.72, -0.5), 0.004),
		"B.2 beams 2 m and 1 m attach to the same post through the solver")
	await _cleanup(beam_ctx)
	var catalog := Catalog.new()
	catalog.load_file(B2_PROFILES)
	_expect(not catalog.contains("rope_lashing")
		and not bool(_read_json(B2_PROFILES).get("b2_integration", {}).get("rope_dynamic_assembly", true)),
		"Independent rope prototype has no placement profile and no dynamic assembly system")


func _check_b2_scene_and_fps() -> void:
	var packed := load(B2_SCENE) as PackedScene
	_expect(packed != null, "P0.1.5/B.2 pilot scene loads")
	if packed == null:
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(8)
	var world := scene.get_node_or_null("World") as ConstructionWorld
	_expect(world != null and world.has_method("b2_overlay_counts"),
		"B.2 scene uses the axis V2 + B.2 visual world adapter")
	if world == null:
		scene.queue_free()
		await _frames(2)
		return
	var state := world.state
	_expect(state.piece_count() == 143, "B.2 scene prebuilds 143 contract pieces (cabin + stations)")
	var counts := _profile_counts(state)
	_expect(int(counts.get("foundation", 0)) == 23 and int(counts.get("floor", 0)) == 26
		and int(counts.get("wall", 0)) == 9 and int(counts.get("wall_vertical", 0)) == 12
		and int(counts.get("wall_halflog", 0)) == 13 and int(counts.get("half_wall", 0)) == 2
		and int(counts.get("post", 0)) == 38 and int(counts.get("beam_2m", 0)) == 9
		and int(counts.get("beam_1m", 0)) == 1 and int(counts.get("door_frame", 0)) == 3
		and int(counts.get("window_wall", 0)) == 5 and int(counts.get("stair", 0)) == 1
		and int(counts.get("floor_opening", 0)) == 1,
		"Scene counts include all 3 B.2 wall variants, pilot kit and provisional pieces")
	var labels := 0
	for child: Node in world.get_children():
		if child is Label3D:
			labels += 1
	_expect(labels == 7, "B.2 scene shows seven zone labels")
	var rope_props := 0
	var rope_shared := false
	for node: Node in world.find_children("B2RopeProp_*", "", true, false):
		rope_props += 1
		if _shared_override_count(node) > 0:
			rope_shared = true
	_expect(rope_props == 8 and rope_shared,
		"Eight static independent rope prototypes are placed at post joints with shared materials")
	var free_zone_piece := false
	for piece: Dictionary in state.pieces():
		var origin: Vector3 = (piece["transform"] as Transform3D).origin
		if origin.x < -2.5 and origin.z > 7.5 and origin.y < 6.0:
			free_zone_piece = true
	_expect(not free_zone_piece, "Free-build zone remains empty in the B.2 scene")
	var overlay_counts := _overlay_counts(world)
	_expect(int(overlay_counts.get("corner_trims", 0)) > 0
		and int(overlay_counts.get("rim_pieces", 0)) > 0,
		"B.2 scene exposes technical corner trims and exposed-rim overlays")
	var mat_stats: Dictionary = world.call("b2_material_stats")
	_expect(int(mat_stats.get("materials", 0)) == 5 and int(mat_stats.get("shared_textures", 0)) == 20,
		"B.2 world exposes the shared 5-material / 20-texture library")
	var player := scene.get_node_or_null("Player") as FpsController
	_expect(player != null and absf(player.max_step_height - 0.46) <= 0.001
		and _near(player.global_position, Vector3(2.0, 0.0, -4.4), 0.05),
		"B.2 scene keeps the shared FPS controller at spawn with lab step height 0.46 m")
	var hud := scene.get_node_or_null("Hud") as CanvasLayer
	_expect(hud != null and hud.visible, "B.2 scene exposes inherited radial/HUD controls")
	if player != null:
		var local_input := scene.get("_local_input") as LocalFpsInput
		if local_input != null:
			local_input.set_suspended(true)
			local_input.set_capture(false)
		await _frames(4)
		player.set_spawn_transform(Transform3D(Basis(Vector3.UP, PI), Vector3(2.0, 0.0, -4.4)))
		await _frames(6)
		await _walk_axis(player, Vector3(0, 0, 1), 4.65, 300)
		_expect(player.global_position.z > 0.0 and absf(player.global_position.y - 0.44) <= 0.04
			and player.is_on_floor() and absf(player.last_jump_airtime) <= 0.001,
			"B.2 cabin entry from ground through the provisional door works without jumping")
		await _walk_axis(player, Vector3(-1, 0, 0), 2.0, 180)
		var up := await _walk_axis(player, Vector3(0, 0, 1), 5.15, 420)
		_expect(player.global_position.y >= 3.04 and player.is_on_floor()
			and float(up["max_dy"]) <= 0.085 and float(up["max_camera_dy"]) <= 0.09
			and int(up["snap_frames"]) == 0 and int(up["reversals"]) <= 2
			and absf(player.last_jump_airtime) <= 0.001,
			"B.2 cabin stair ascent stays smooth through the pilot kit posts")
		await _walk_axis(player, Vector3(1, 0, 0), 2.25, 180)
		await _walk_axis(player, Vector3(-1, 0, 0), 2.25, 180)
		var down := await _walk_axis(player, Vector3(0, 0, -1), 5.15, 420)
		_expect(absf(player.global_position.y - 0.44) <= 0.04 and player.is_on_floor()
			and float(down["max_dy"]) <= 0.085 and float(down["max_camera_dy"]) <= 0.09
			and int(down["snap_frames"]) == 0 and int(down["reversals"]) <= 2,
			"B.2 cabin stair descent stays smooth without snaps")
	scene.queue_free()
	await _frames(3)


func _make_context() -> Dictionary:
	var catalog := Catalog.new()
	if catalog.load_file(B2_PROFILES) != OK:
		push_error(catalog.last_error)
	var state := State.new(catalog)
	var world := WorldB2.new()
	root.add_child(world)
	world.setup(catalog, state)
	world.build_environment()
	await _frames(2)
	return {"catalog": catalog, "state": state, "world": world}


func _cleanup(ctx: Dictionary) -> void:
	var world: Node = ctx["world"]
	if world != null and is_instance_valid(world):
		world.queue_free()
	await _frames(1)


func _overlay_counts(world: ConstructionWorld) -> Dictionary:
	if world.has_method("b2_overlay_counts"):
		var value: Variant = world.call("b2_overlay_counts")
		if value is Dictionary:
			return value as Dictionary
	return {}


func _profile_counts(state: ConstructionState) -> Dictionary:
	var counts: Dictionary = {}
	for piece: Dictionary in state.pieces():
		var profile_id := str(piece.get("profile_id", ""))
		counts[profile_id] = int(counts.get(profile_id, 0)) + 1
	return counts


func _body_shared_overrides(world: ConstructionWorld, uid: int) -> int:
	if uid <= 0:
		return 0
	return _shared_override_count(world.piece_node(uid))


func _shared_override_count(node: Node) -> int:
	if node == null:
		return 0
	var count := 0
	for candidate: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := candidate as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in range(mesh_instance.mesh.get_surface_count()):
			var override := mesh_instance.get_surface_override_material(surface) as StandardMaterial3D
			if override != null and override.resource_name.begins_with("b2_"):
				count += 1
	return count


func _read_json(path: String) -> Dictionary:
	var content := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(content)
	if parsed is Dictionary:
		return parsed
	return {}


func _same_vector(a: Variant, b: Variant) -> bool:
	if not a is Array or not b is Array or (a as Array).size() != (b as Array).size():
		return false
	for index in range((a as Array).size()):
		if absf(float((a as Array)[index]) - float((b as Array)[index])) > 0.0005:
			return false
	return true


func _same_anchors(first: Variant, second: Variant) -> bool:
	if not first is Array or not second is Array or (first as Array).size() != (second as Array).size():
		return false
	for index in range((first as Array).size()):
		var a: Dictionary = (first as Array)[index]
		var b: Dictionary = (second as Array)[index]
		if str(a.get("id", "")) != str(b.get("id", "")) \
				or not _same_vector(a.get("position", []), b.get("position", [])) \
				or not _same_vector(a.get("normal", []), b.get("normal", [])) \
				or not _same_strings(a.get("accepts", []), b.get("accepts", [])):
			return false
	return true


func _same_strings(first: Variant, second: Variant) -> bool:
	if not first is Array or not second is Array or (first as Array).size() != (second as Array).size():
		return false
	for index in range((first as Array).size()):
		if str((first as Array)[index]) != str((second as Array)[index]):
			return false
	return true


func _same_collision(first: Dictionary, second: Dictionary) -> bool:
	var a_boxes: Array = first.get("collision_boxes", [])
	var b_boxes: Array = second.get("collision_boxes", [])
	if a_boxes.size() != b_boxes.size():
		return false
	for index in range(a_boxes.size()):
		var a: Dictionary = a_boxes[index]
		var b: Dictionary = b_boxes[index]
		if not _same_vector(a.get("center", []), b.get("center", [])) \
				or not _same_vector(a.get("size", []), b.get("size", [])):
			return false
	return true


func _walk_axis(player: FpsController, direction: Vector3, distance: float,
		max_frames: int) -> Dictionary:
	var dir := direction.normalized()
	player.global_rotation.y = atan2(-dir.x, -dir.z)
	var start := player.global_position
	var last_y := start.y
	var last_cam_y := player.first_person_camera.global_position.y
	var prev_dy := 0.0
	var max_dy := 0.0
	var max_camera_dy := 0.0
	var reversals := 0
	var snap_frames := 0
	var frames := 0
	while frames < max_frames:
		player.set_move_intent(Vector2(0, -1), false, false)
		await physics_frame
		frames += 1
		var y := player.global_position.y
		var cam_y := player.first_person_camera.global_position.y
		var dy := y - last_y
		var cam_dy := cam_y - last_cam_y
		max_dy = maxf(max_dy, absf(dy))
		max_camera_dy = maxf(max_camera_dy, absf(cam_dy))
		if absf(dy) > 0.12:
			snap_frames += 1
		if absf(dy) > 0.01 and absf(prev_dy) > 0.01 and signf(dy) != signf(prev_dy):
			reversals += 1
		if absf(dy) > 0.01:
			prev_dy = dy
		last_y = y
		last_cam_y = cam_y
		if (player.global_position - start).dot(dir) >= distance:
			break
	player.set_move_intent(Vector2.ZERO, false, false)
	player.velocity.x = 0.0
	player.velocity.z = 0.0
	for index in 10:
		await physics_frame
	return {
		"frames": frames, "start": start, "end": player.global_position,
		"max_dy": max_dy, "max_camera_dy": max_camera_dy,
		"reversals": reversals, "snap_frames": snap_frames,
	}


func _near(a: Vector3, b: Vector3, epsilon: float = 0.01) -> bool:
	return a.distance_to(b) <= epsilon
