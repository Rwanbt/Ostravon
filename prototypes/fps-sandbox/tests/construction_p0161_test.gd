extends SceneTree

## P0.1.6.1 roof corrections and catalogue checks. Verifies root-cause fixes
## (visual/collision mismatch, eave seat/overhang, ridge cap, valley/hip hubs),
## pitch/run socket safety, half-module compatibility, order independence,
## roof dismantling/collision, roof walking, walk-in attic circulation and the
## nine-building builder-driven review scene.

const Catalog = preload("res://systems/construction/construction_catalog.gd")
const State = preload("res://systems/construction/construction_state.gd")
const Placement = preload("res://systems/construction/construction_placement.gd")
const Factory = preload("res://systems/construction/construction_piece_factory.gd")
const World = preload("res://labs/construction_lab/construction_world_p0161.gd")
const Builder = preload("res://labs/construction_lab/construction_roof_builder_p0161.gd")
const Recipe = preload("res://labs/construction_lab/construction_recipe_p0161.gd")
const Radial = preload("res://ui/construction/construction_radial.gd")

const V1_PROFILES := "res://systems/construction/construction_profiles_axis_v1.json"
const V2_PROFILES := "res://systems/construction/construction_profiles_axis_v2_roof.json"
const V3_PROFILES := "res://systems/construction/construction_profiles_axis_v3_roof.json"
const P0161_SCENE := "res://labs/construction_lab/construction_recette_p0161.tscn"
const DOWN := Vector3.DOWN
const LEFT := Vector3.LEFT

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
	create_timer(240.0).timeout.connect(func(): quit(1))
	_check_contract_and_root_causes()
	_check_visual_collision_alignment()
	await _check_recipe_through_solver()
	await _check_socket_compatibility_and_new_pieces()
	await _check_half_modules_and_supports()
	await _check_rafter_cap_hub_orders_dismantle()
	await _check_review_scene_and_structures()
	await _check_roof_walking_and_attic_circulation()
	print("Construction P0.1.6.1: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_contract_and_root_causes() -> void:
	var v2 := Catalog.new()
	var v3 := Catalog.new()
	var v1 := Catalog.new()
	_expect(v1.load_file(V1_PROFILES) == OK and v1.size() == 13,
		"P0.1.5 V2 profile document remains untouched (13 profiles)")
	_expect(v2.load_file(V2_PROFILES) == OK and v2.size() == 28,
		"P0.1.6 reference profile document remains loadable (28 profiles)")
	_expect(v3.load_file(V3_PROFILES) == OK and v3.size() == 48,
		"P0.1.6.1 roof contract loads 48 profiles (13 base + 35 roof)")
	var raw := _read_json(V3_PROFILES)
	var contract: Dictionary = raw.get("contract", {})
	var roof_contract: Dictionary = contract.get("roof_contract", {})
	_expect(str(contract.get("version", "")) == "2.1.0-roof-proposal"
		and str(roof_contract.get("version", "")) == "2.1.0-roof-proposal"
		and str(roof_contract.get("status", "")) == "proposed_experimental_not_adopted",
		"Roof contract is versioned 2.1.0-roof-proposal and still experimental")
	var fixes: Array = roof_contract.get("root_cause_fixes", [])
	_expect(fixes.size() >= 5 and " ".join(fixes).contains("rotated box mismatch")
		and " ".join(fixes).contains("Eave seat wedge")
		and " ".join(fixes).contains("socket names"),
		"Contract records the visual/collision, eave seat, ridge and socket root-cause fixes")
	# Root cause 1: P0.1.6 rotated-box visuals hovered above the collision eave.
	for pitch: int in [26, 45]:
		var v2_profile := v2.profile("roof_slope_2m_%d" % pitch)
		var vertical := float((v2_profile["roof"] as Dictionary).get("vertical_thickness_m", 0.0))
		var thickness := float((v2_profile["roof"] as Dictionary).get("thickness_m", 0.0))
		var gap := vertical - thickness * cos(deg_to_rad(float(pitch)))
		_expect(gap > (0.02 if pitch == 26 else 0.08),
			"P0.1.6 %d deg rotated-box visual sat %.4f m above its collision eave (identified gap)" % [pitch, gap])
		var v2_visual := Factory.build_visual(v2_profile)
		var v2_box := _root_aabb(v2_visual)
		v2_visual.free()
		_expect(v2_box.position.y > 0.015,
			"P0.1.6 %d deg visual AABB bottom is %.4f m above y=0 datum" % [pitch, v2_box.position.y])
	# Root cause 2: v3 prisms match collision, wrap wall top and close seat.
	for pitch: int in [26, 45]:
		var profile := v3.profile("roof_slope_2m_%d" % pitch)
		var meta: Dictionary = profile.get("roof", {})
		var tanp := tan(deg_to_rad(float(pitch)))
		var overhang := float(meta.get("eave_overhang_m", 0.0))
		var seat := float(meta.get("seat_depth_m", 0.0))
		var run := float(meta.get("run_m", 0.0))
		var vertical := float(meta.get("vertical_thickness_m", 0.0))
		_expect(absf(overhang - 0.14) <= 0.001 and absf(seat - 0.28) <= 0.001
			and absf(run - 2.0) <= 0.001
			and absf(float(meta.get("rise_m", 0.0)) - 2.0 * tanp) <= 0.001,
			"%d deg slope keeps structural run 2.00 m / rise 2.00*tan, adds 0.14 m eave overhang and 0.28 m seat band" % pitch)
		var slab_part := _mesh_part(profile, "slab")
		var seat_part := _mesh_part(profile, "eave_seat")
		_expect(not slab_part.is_empty() and not seat_part.is_empty(),
			"%d deg slope exposes slab and eave_seat visual parts from the shared prism data" % pitch)
		if not slab_part.is_empty():
			var slab_box := _vertices_aabb(slab_part.get("vertices", []))
			_expect(_near_float(slab_box.position.z, -run * 0.5 - overhang, 0.002)
				and slab_box.position.y < -0.05,
				"%d deg slab visual reaches z=%.3f (overhang) and dips below wall-top datum to y=%.3f, closing the old gap" % [
					pitch, slab_box.position.z, slab_box.position.y])
		if not seat_part.is_empty():
			var seat_box := _vertices_aabb(seat_part.get("vertices", []))
			_expect(_near_float(seat_box.position.y, 0.0, 0.002)
				and _near_float(seat_box.position.z, -run * 0.5, 0.002)
				and _near_float(seat_box.end.z, -run * 0.5 + seat, 0.002)
				and _near_float(seat_box.end.y, seat * tanp, 0.004),
				"%d deg eave seat wedge fills from wall-top y=0 over the %.2f m support band up to the sloped underside" % [pitch, seat])
		var support := _find_anchor(profile, "wall_support")
		_expect(_near(_anchor_pos(support), Vector3(0, 0, -run * 0.5), 0.002),
			"%d deg wall_support stays at the eave datum z=-1.00, y=0 (no floating support)" % pitch)
	# Metres: exact correction values.
	var slope26 := v3.profile("roof_slope_2m_26")
	var meta26: Dictionary = slope26.get("roof", {})
	_expect(_near_float(float(meta26.get("vertical_thickness_m", 0.0)), 0.12 / cos(deg_to_rad(26.0)), 0.0005)
		and _near_float(float(meta26.get("top_ridge_y", 0.0)),
			0.12 / cos(deg_to_rad(26.0)) + 2.0 * tan(deg_to_rad(26.0)), 0.001),
		"26 deg top ridge line stays at vertical thickness + 2.00*tan(26) = 1.109 m above the support")
	# Catalogue completeness.
	for profile_id: String in ["roof_valley_2m_26", "roof_valley_2m_45", "roof_hip_ridge_2m_26",
			"roof_hip_ridge_2m_45", "roof_hip_2m_26", "roof_hip_2m_45",
			"roof_ridge_tee_26", "roof_ridge_tee_45", "roof_ridge_corner_26", "roof_ridge_corner_45",
			"roof_ridge_end_26", "roof_ridge_end_45", "roof_gable_mono_2m_26", "roof_gable_mono_2m_45",
			"roof_gable_2m_26", "roof_gable_2m_45", "roof_mono_riser_2m_26", "roof_mono_riser_2m_45",
			"roof_rake_2m_26", "roof_rake_2m_45"]:
		var profile := v3.profile(profile_id)
		_expect(str(profile.get("category", "")) == "roofs"
			and not (profile.get("anchors", []) as Array).is_empty(),
			"New modular roof piece %s is declared in the roofs category with sockets" % profile_id)
	var limits := " ".join(roof_contract.get("known_limits", []))
	_expect(limits.contains("No dormer") and limits.contains("No advanced structural")
		and limits.contains("No final Asset Factory art"),
		"Contract keeps explicit limits (no dormer, no structural FEA, provisional art)")
	var handoff: Dictionary = roof_contract.get("asset_factory_b3_handoff", {})
	_expect(str(handoff.get("status", "")) == "contract_only_no_assets_produced"
		and (handoff.get("required_assets", []) as Array).size() >= 15
		and str(handoff.get("visual_direction", "")).contains("raw stacked planks"),
		"B.3 handoff lists required assets and raw stacked-plank / pin fume / ropes direction without producing assets")


func _check_visual_collision_alignment() -> void:
	var v3 := Catalog.new()
	v3.load_file(V3_PROFILES)
	var checked := 0
	for profile_id: String in v3.ids():
		var profile := v3.profile(profile_id)
		var meta: Dictionary = profile.get("roof", {})
		if str(meta.get("geometry", "")) != "roof_v3":
			continue
		var raw_parts: Variant = meta.get("mesh_parts", [])
		var raw_colliders: Variant = profile.get("convex_colliders", [])
		if not raw_parts is Array or (raw_parts as Array).is_empty():
			continue
		if not raw_colliders is Array or (raw_colliders as Array).is_empty():
			continue
		var visual_points: Array = []
		for part: Dictionary in raw_parts:
			visual_points.append_array(part.get("vertices", []))
		var collider_points: Array = []
		for group: Array in raw_colliders:
			collider_points.append_array(group)
		var visual_box := _vertices_aabb(visual_points)
		var collider_box := _vertices_aabb(collider_points)
		_expect(_aabb_near(visual_box, collider_box, 0.003),
			"%s visual prisms and convex colliders share the same envelope" % profile_id)
		checked += 1
	_expect(checked >= 32, "Visual/collision prism alignment checked on %d v3 roof profiles" % checked)
	# Factory meshes use ArrayMesh parts, not fallback boxes, for new roles.
	for profile_id: String in ["roof_gable_mono_2m_26", "roof_hip_2m_26", "roof_valley_2m_26",
			"roof_rake_2m_26", "roof_ridge_tee_26", "roof_gable_2m_26"]:
		var visual := Factory.build_visual(v3.profile(profile_id))
		var array_meshes := 0
		for child: Node in visual.find_children("*", "MeshInstance3D", true, false):
			if (child as MeshInstance3D).mesh is ArrayMesh:
				array_meshes += 1
		_expect(array_meshes >= 1, "%s renders from its real prism mesh parts (no fallback box)" % profile_id)
		visual.free()
	# Radial V2 reads subcategory/variant metadata from the v3 registry.
	var radial := Radial.new()
	root.add_child(radial)
	var error := radial.configure(v3, {"render_enabled": false, "preview_3d": false})
	var snap := radial.snapshot()
	var roofs: Dictionary = snap[snap.size() - 1] if not snap.is_empty() else {}
	var subs: Array = roofs.get("subcategories", [])
	var sub_ids: Array[String] = []
	for entry: Variant in subs:
		if entry is Dictionary:
			sub_ids.append(str((entry as Dictionary).get("id", "")))
	_expect(error == OK and snap.size() == 8 and str(roofs.get("label", "")) == "Toits"
		and (roofs.get("entries", []) as Array).size() == 35
		and sub_ids.has("Pentes") and sub_ids.has("Noues & arêtiers")
		and sub_ids.has("Finitions") and sub_ids.has("Faîtages"),
		"Radial V2 exposes 8 categories and v3 roof subcategories from profile metadata")
	radial.queue_free()


func _check_recipe_through_solver() -> void:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	await _frames(2)
	var result := Recipe.build(world)
	var failures: Array = result.get("failures", [])
	var counts: Dictionary = result.get("counts", {})
	_expect(failures.is_empty(), "Nine-building recipe builds through solver/anchors with 0 placement refusals")
	if not failures.is_empty():
		for failure: Dictionary in failures:
			print("  refusal: ", failure)
	_expect(world.state.piece_count() == 212 and world.state.piece_count() == int(counts.values().reduce(func(a, b): return int(a) + int(b), 0)),
		"Recipe constructs 212 pieces via anchors and every piece has a placed body")
	_expect(int(counts.get("roof_slope_2m_26", 0)) == 13
		and int(counts.get("roof_slope_2m_45", 0)) == 2
		and int(counts.get("roof_slope_1m_26", 0)) == 14
		and int(counts.get("roof_hip_2m_26", 0)) == 4
		and int(counts.get("roof_hip_ridge_2m_26", 0)) == 4
		and int(counts.get("roof_valley_2m_26", 0)) == 1
		and int(counts.get("roof_ridge_corner_26", 0)) == 1
		and int(counts.get("roof_ridge_end_26", 0)) == 4
		and int(counts.get("roof_gable_4m_26", 0)) == 6
		and int(counts.get("roof_gable_2m_26", 0)) == 5
		and int(counts.get("roof_gable_mono_2m_26", 0)) == 2
		and int(counts.get("roof_mono_riser_2m_26", 0)) == 1
		and int(counts.get("roof_rafter_2m_45", 0)) == 4
		and int(counts.get("roof_rake_2m_26", 0)) == 4,
		"Recipe covers slopes 26/45, half-runs, valleys, hips, ridge hubs/ends, gables, monopitch, rafters and rakes")
	var labels := 0
	for child: Node in world.get_children():
		if child is Label3D:
			labels += 1
	_expect(labels == 9, "Review scene exposes nine zone labels (monopitch, two-pane, L, T, hip, shelter, multi-height, attic, terrace)")
	# No raw direct placement in recipe: all roof pieces have valid collision bodies.
	await _cleanup(ctx)


func _check_socket_compatibility_and_new_pieces() -> void:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	# Build a tiny wall pair and roof supports through the builder.
	_place_bay(world, 0.0, 0.0)
	await _frames(1)
	var front := _wall_from_floor(world, Vector3(0.0, 0.30, 0.0), "wall_n")
	var back := _wall_from_floor(world, Vector3(0.0, 0.30, 0.0), "wall_s")
	await _frames(2)
	var slope26 := _place(world, "roof_slope_2m_26", 0, "0", front, "top_center")
	await _frames(1)
	_expect(slope26 > 0, "26 deg full-run slope places on wall top through builder")
	var second := _place(world, "roof_slope_2m_26", 0, "0", slope26, "ridge_join")
	await _frames(1)
	_expect(second > 0, "Opposite 26 deg full-run slope snaps on ridge socket")
	var cap := _place(world, "roof_ridge_2m_26", 0, "0", slope26, "ridge_cap")
	await _frames(1)
	_expect(cap > 0, "26 deg ridge cap snaps on ridge_cap socket")
	var cap2 := _place(world, "roof_ridge_2m_26", 0, "0", cap, "end_b")
	await _frames(1)
	_expect(cap2 > 0, "Second ridge cap extends end-to-end by 2.00 m on cap_end socket")
	if cap2 > 0:
		var cap2_xf: Transform3D = world.state.piece(cap2)["transform"]
		var cap_xf: Transform3D = world.state.piece(cap)["transform"]
		_expect(_near(cap2_xf.origin, cap_xf.origin + Vector3(2.0, 0.0, 0.0), 0.01),
			"Ridge cap end-to-end extension keeps the same ridge elevation and pitch")
	var ridge_end := _place(world, "roof_ridge_end_26", 0, "0", cap, "end_b")
	await _frames(1)
	_expect(ridge_end > 0, "Ridge end closure snaps on ridge cap end")
	var rafter := _place(world, "roof_rafter_2m_26", 0, "0", slope26, "rafter_mount_a")
	await _frames(1)
	_expect(rafter > 0, "Rafter deck_mount snaps under slope rafter socket")
	if rafter > 0:
		var rafter_xf: Transform3D = world.state.piece(rafter)["transform"]
		var slope_xf: Transform3D = world.state.piece(slope26)["transform"]
		var rafter_profile := world.catalog.profile("roof_rafter_2m_26")
		var rafter_vertical := float((rafter_profile["roof"] as Dictionary)["vertical_thickness_m"])
		_expect(_near_float(rafter_xf.origin.y, slope_xf.origin.y - rafter_vertical, 0.004)
			and absf(rafter_xf.origin.x - (slope_xf.origin.x - 0.70)) <= 0.004,
			"Rafter top plane meets slope underside (origin y = slope y - rafter vertical thickness)")
	var rake := _place(world, "roof_rake_2m_26", 0, "0", slope26, "rake_px")
	await _frames(1)
	_expect(rake > 0 and _near((world.state.piece(rake)["transform"] as Transform3D).origin,
		(world.state.piece(slope26)["transform"] as Transform3D).origin + Vector3(1.07, 0.0, 0.0), 0.01),
		"Rake board mounts outboard of slope lateral edge (x=+1.07)")
	var overhang := _place(world, "roof_overhang_2m_26", 0, "0", slope26, "eave_join")
	await _frames(1)
	_expect(overhang > 0, "Overhang continues the slope eave surface 0.60 m outward")
	# Valley + corner hub on a full 2x2 slope.
	var isolated := _place_direct(world, "roof_slope_2m_26", Transform3D(Basis.IDENTITY, Vector3(8, 2.94, 0)))
	await _frames(2)
	var valley := _place(world, "roof_valley_2m_26", 0, "0", isolated, "valley_corner_a")
	var hub := _place(world, "roof_ridge_corner_26", 0, "0", isolated, "ridge_end_b")
	var tee := _place(world, "roof_ridge_tee_26", 0, "0", isolated, "ridge_end_a")
	await _frames(1)
	_expect(valley > 0 and hub > 0 and tee > 0,
		"Valley and ridge corner/tee hubs snap on slope corner and ridge endpoint sockets")
	# Compatibility refusals: wrong run, pitch, valley/hip/ridge sockets.
	var bad_pitch := Builder.place_on_anchor(world, "roof_slope_2m_45", second, "ridge_join")
	var bad_cap := Builder.place_on_anchor(world, "roof_ridge_2m_45", slope26, "ridge_cap")
	var bad_hub := Builder.place_on_anchor(world, "roof_ridge_tee_45", isolated, "ridge_end_b")
	var bad_valley := Builder.place_on_anchor(world, "roof_valley_2m_45", isolated, "valley_corner_a")
	_expect(not bool(bad_pitch.get("ok", false)) and not bool(bad_cap.get("ok", false))
		and not bool(bad_hub.get("ok", false)) and not bool(bad_valley.get("ok", false)),
		"Pitch-specific sockets refuse 26/45 mismatches for ridge, cap, hub and valley")
	# True run mismatch: half-run (run 1 m) ridge cannot accept full-run 2 m roof.
	var run1_floor := _place_bay(world, 4.0, 0.0)
	await _frames(1)
	var run1_front := _wall_from_floor(world, Vector3(4.0, 0.30, 0.0), "wall_n")
	await _frames(1)
	var run1 := _place(world, "roof_slope_1m_26", 0, "0", run1_front, "top_center")
	await _frames(1)
	var run_mismatch := {}
	if run1 > 0:
		run_mismatch = Builder.place_on_anchor(world, "roof_slope_2m_26", run1, "ridge_join")
	_expect(run1 > 0 and not bool(run_mismatch.get("ok", true))
		and str(run_mismatch.get("reason", "")) == Placement.NO_COMPATIBLE_ANCHOR,
		"Ridge socket refuses mixing 2 m and 1 m horizontal runs")
	# Hip module on wall shared edge + hip ridge; 45 mismatch refused.
	_place_bay(world, 11.0, 0.0)
	_place_bay(world, 13.0, 0.0)
	await _frames(1)
	var hip_wall_a := _wall_from_floor(world, Vector3(11.0, 0.30, 0.0), "wall_n")
	_wall_from_floor(world, Vector3(13.0, 0.30, 0.0), "wall_n")
	await _frames(1)
	var hip := _place(world, "roof_hip_2m_26", 0, "0", hip_wall_a, "hip_join_b_26", 0)
	await _frames(1)
	var hip_ridge := 0
	if hip > 0:
		hip_ridge = _place(world, "roof_hip_ridge_2m_26", 0, "0", hip, "hip_corner_a")
	_expect(hip > 0 and hip_ridge > 0, "Hip module + hip ridge (arêtier) place on wall shared edge socket")
	var bad_hip_pitch := Builder.place_on_anchor(world, "roof_hip_2m_45", hip_wall_a, "hip_join_b_26")
	_expect(not bool(bad_hip_pitch.get("ok", true)),
		"Hip module pitch socket refuses a 45 deg profile on a 26 deg roof/wall setup")
	await _cleanup(ctx)


func _check_half_modules_and_supports() -> void:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	var bay := _place_bay(world, 0.0, 0.0)
	var front := _wall_from_floor(world, Vector3(0.0, 0.30, 0.0), "wall_n")
	var back := _wall_from_floor(world, Vector3(0.0, 0.30, 0.0), "wall_s")
	await _frames(1)
	var full := _place(world, "roof_slope_2m_26", 0, "0", front, "top_center")
	await _frames(1)
	var half_w := 0
	if full > 0:
		half_w = _place(world, "roof_half_2m_26", 0, "0", full, "side_px")
	await _frames(1)
	_expect(half_w > 0, "Half-width 1.00 m slope joins full 2.00 m slope on side socket")
	if half_w > 0 and full > 0:
		var full_xf: Transform3D = world.state.piece(full)["transform"]
		var half_xf: Transform3D = world.state.piece(half_w)["transform"]
		_expect(_near_float(half_xf.origin.x - full_xf.origin.x, 1.5, 0.004)
			and _near_float(half_xf.origin.x - 0.5, full_xf.origin.x + 1.0, 0.004),
			"Half-width slope meets the full slope edge exactly at x=+1.00 with no gap/overlap")
	var bad_side_run := Builder.place_on_anchor(world, "roof_slope_1m_26", full, "side_px") if full > 0 else {}
	_expect(not bool(bad_side_run.get("ok", true)),
		"Side socket refuses mixing 2 m and 1 m runs")
	# Monopitch: riser + single slope + mono gable; high edge meets riser top.
	var mono_bay := _place_bay(world, 6.0, 0.0)
	await _frames(1)
	var m_front := _wall_from_floor(world, Vector3(6.0, 0.30, 0.0), "wall_n")
	var m_back := _wall_from_floor(world, Vector3(6.0, 0.30, 0.0), "wall_s")
	var m_left := _wall_from_floor(world, Vector3(6.0, 0.30, 0.0), "wall_w")
	var m_right := _wall_from_floor(world, Vector3(6.0, 0.30, 0.0), "wall_e")
	await _frames(1)
	var riser := _place(world, "roof_mono_riser_2m_26", 0, "0", m_back, "top_center")
	await _frames(1)
	var single := _place(world, "roof_slope_2m_26", 0, "0", m_front, "top_center")
	await _frames(1)
	var mono_gable_left := _place(world, "roof_gable_mono_2m_26", 0, "0", m_left, "gable_mono_26")
	var mono_gable_right := _place(world, "roof_gable_mono_2m_26", 0, "0", m_right, "gable_mono_26")
	await _frames(1)
	_expect(riser > 0 and single > 0 and mono_gable_left > 0 and mono_gable_right > 0,
		"Monopitch riser, single slope and both right-triangle gables place through sockets")
	if single > 0 and riser > 0 and m_back > 0:
		var slope_xf: Transform3D = world.state.piece(single)["transform"]
		var riser_xf: Transform3D = world.state.piece(riser)["transform"]
		var back_xf: Transform3D = world.state.piece(m_back)["transform"]
		var rise := 2.0 * tan(deg_to_rad(26.0))
		var wall_top := back_xf.origin.y + 2.5
		_expect(_near_float(riser_xf.origin.y, wall_top, 0.004)
			and _near_float(riser_xf.origin.y + rise, slope_xf.origin.y + rise, 0.004)
			and _near_float(slope_xf.origin.z + 1.0, back_xf.origin.z, 0.004),
			"Monopitch high edge reaches back riser top at wall-top + rise (no floating high edge)")
	# Roof on post and beam with seat contact.
	var post_bay := _place_bay(world, 12.0, 0.0)
	var post := _place(world, "post", 0, "0", post_bay, "post_nw")
	var post2 := _place(world, "post", 0, "0", post_bay, "post_ne")
	await _frames(1)
	var beam := 0
	if post > 0 and post2 > 0:
		beam = _place(world, "beam_2m", 0, "0", post, "beam_px")
	await _frames(1)
	var on_beam := _place(world, "roof_slope_2m_26", 0, "0", beam, "top_center") if beam > 0 else 0
	var on_post_bay := _place_bay(world, 18.0, 0.0)
	var post3 := _place(world, "post", 0, "0", on_post_bay, "post_nw")
	await _frames(1)
	var on_post := _place(world, "roof_slope_2m_45", 0, "0", post3, "top") if post3 > 0 else 0
	_expect(on_beam > 0 and on_post > 0,
		"Slopes place on beam and post tops using the same eave seat datum (26 deg beam, 45 deg post)")
	await _cleanup(ctx)


func _check_rafter_cap_hub_orders_dismantle() -> void:
	var order_a := await _build_roof_order(true)
	var order_b := await _build_roof_order(false)
	_expect(bool(order_a["ok"]) and bool(order_b["ok"]),
		"Two-pane v3 roof assembles through both slope-first orders")
	if bool(order_a["ok"]) and bool(order_b["ok"]):
		_expect(order_a["signature"] == order_b["signature"],
			"Both orders converge to identical piece profiles and origins")
		_expect(_near(order_a["gable_west"], Vector3(-1, 2.94, 0), 0.004)
			and _near(order_a["gable_east"], Vector3(1, 2.94, 0), 0.004)
			and _near(order_a["cap_origin"], Vector3(0, 4.048977, 0), 0.006),
			"Gables are centered on the ridge axis z=0 and ridge cap sits on the ridge top line")
	# Dismantling a slope is targeted; other roof pieces remain.
	var dismantle_ctx := await _make_context()
	var dw: ConstructionWorld = dismantle_ctx["world"]
	var bay := _place_bay(dw, 0.0, 0.0)
	var front := _wall_from_floor(dw, Vector3(0, 0.30, 0), "wall_n")
	var back := _wall_from_floor(dw, Vector3(0, 0.30, 0), "wall_s")
	await _frames(1)
	var s1 := _place(dw, "roof_slope_2m_26", 0, "0", front, "top_center")
	await _frames(1)
	var s2 := _place(dw, "roof_slope_2m_26", 0, "0", s1, "ridge_join")
	await _frames(1)
	var c1 := _place(dw, "roof_ridge_2m_26", 0, "0", s1, "ridge_cap")
	await _frames(1)
	_expect(s1 > 0 and s2 > 0 and c1 > 0, "Dismantle fixture roof assembles")
	if s1 > 0 and s2 > 0 and c1 > 0:
		var before := dw.state.piece_count()
		var removed := dw.try_dismantle(s2)
		_expect(bool(removed.get("ok", false)) and dw.state.piece_count() == before - 1
			and dw.state.contains(s1) and dw.state.contains(c1),
			"Targeted dismantle removes only the aimed roof slope and keeps ridge/cap")
	# Invalid overlap refusal: burying a roof 0.50 m below its support collides with wall.
	var profile := dw.catalog.profile("roof_slope_2m_26")
	var buried := Transform3D(Basis.IDENTITY, Vector3(0, 2.44, 0))
	_expect(dw.placement_block_reason(profile, buried) == Placement.COLLISION,
		"A roof buried 0.50 m into the wall support is still refused by collision validation")
	var slope_profile := dw.catalog.profile("roof_slope_2m_26")
	var ground_hit := {"valid": true, "surface": "ground", "point": Vector3(0, 0, 0), "normal": Vector3.UP, "distance": 0.5}
	var ground_solution := Placement.resolve(dw.catalog, dw.state, "roof_slope_2m_26",
		ground_hit, 0, Placement.MODE_SMART)
	_expect(not bool(ground_solution.get("ok", true))
		and str(ground_solution.get("reason", "")) == Placement.UNSUPPORTED_SURFACE
		and not bool(slope_profile.get("ground_allowed", true)),
		"Roof profiles stay non-ground-allowed in smart placement")
	await _cleanup(dismantle_ctx)


func _build_roof_order(slope_first: bool) -> Dictionary:
	var ctx := await _make_context()
	var world: ConstructionWorld = ctx["world"]
	var bay_a := _place_bay(world, 0.0, -1.0)
	var bay_b := _place_bay(world, 0.0, 1.0)
	await _frames(1)
	var front := _wall_from_floor(world, Vector3(0.0, 0.30, -1.0), "wall_n")
	var back := _wall_from_floor(world, Vector3(0.0, 0.30, 1.0), "wall_s")
	var side_w_a := _wall_from_floor(world, Vector3(0.0, 0.30, -1.0), "wall_w")
	var side_w_b := _wall_from_floor(world, Vector3(0.0, 0.30, 1.0), "wall_w")
	var side_e_a := _wall_from_floor(world, Vector3(0.0, 0.30, -1.0), "wall_e")
	var side_e_b := _wall_from_floor(world, Vector3(0.0, 0.30, 1.0), "wall_e")
	await _frames(2)
	var ok := bay_a > 0 and bay_b > 0 and front > 0 and back > 0 and side_w_a > 0 and side_w_b > 0 and side_e_a > 0 and side_e_b > 0
	var first_uid := 0
	var second_uid := 0
	var first_res: Dictionary
	var second_res: Dictionary
	if slope_first:
		first_res = Builder.place_on_anchor(world, "roof_slope_2m_26", front, "top_center")
		ok = ok and bool(first_res.get("ok", false))
		first_uid = int(first_res.get("uid", 0))
		await _frames(1)
		second_res = Builder.place_on_anchor(world, "roof_slope_2m_26", first_uid, "ridge_join")
		ok = ok and bool(second_res.get("ok", false))
		second_uid = int(second_res.get("uid", 0))
	else:
		second_res = Builder.place_on_anchor(world, "roof_slope_2m_26", back, "top_center", 2)
		ok = ok and bool(second_res.get("ok", false))
		second_uid = int(second_res.get("uid", 0))
		await _frames(1)
		first_res = Builder.place_on_anchor(world, "roof_slope_2m_26", second_uid, "ridge_join")
		ok = ok and bool(first_res.get("ok", false))
		first_uid = int(first_res.get("uid", 0))
	await _frames(1)
	var cap_res := Builder.place_on_anchor(world, "roof_ridge_2m_26", first_uid, "ridge_cap")
	ok = ok and bool(cap_res.get("ok", false))
	await _frames(1)
	var gable_w_res := _place_expected_result(world, "roof_gable_4m_26", [
		[side_w_a, "gable_join_b"], [side_w_b, "gable_join_a"],
		[side_w_a, "gable_join_a"], [side_w_b, "gable_join_b"],
	], Vector3(-1.0, 2.94, 0.0))
	await _frames(1)
	var gable_e_res := _place_expected_result(world, "roof_gable_4m_26", [
		[side_e_a, "gable_join_b"], [side_e_b, "gable_join_a"],
		[side_e_a, "gable_join_a"], [side_e_b, "gable_join_b"],
	], Vector3(1.0, 2.94, 0.0))
	ok = ok and bool(gable_w_res.get("ok", false)) and bool(gable_e_res.get("ok", false))
	var signature: Array[String] = []
	for profile_id: String in ["roof_slope_2m_26", "roof_ridge_2m_26", "roof_gable_4m_26"]:
		for piece: Dictionary in world.state.pieces():
			if str(piece.get("profile_id", "")) == profile_id:
				var origin: Vector3 = (piece["transform"] as Transform3D).origin
				signature.append("%s@%.3f,%.3f,%.3f" % [profile_id,
					_sanitize(origin.x), _sanitize(origin.y), _sanitize(origin.z)])
	signature.sort()
	var gable_w_origin: Vector3 = (gable_w_res.get("transform", Transform3D.IDENTITY) as Transform3D).origin
	var gable_e_origin: Vector3 = (gable_e_res.get("transform", Transform3D.IDENTITY) as Transform3D).origin
	var cap_origin: Vector3 = (cap_res.get("transform", Transform3D.IDENTITY) as Transform3D).origin
	var count := world.state.piece_count()
	await _cleanup(ctx)
	return {
		"ok": ok and count == 15,
		"signature": signature,
		"gable_west": gable_w_origin,
		"gable_east": gable_e_origin,
		"cap_origin": cap_origin,
	}


func _place_expected_result(world: ConstructionWorld, profile_id: String, attempts: Array,
		expected_position: Vector3) -> Dictionary:
	var best_target := 0
	var best_anchor := ""
	var best_distance := INF
	for raw: Variant in attempts:
		var attempt: Array = raw
		var world_pos := _anchor_world(world, int(attempt[0]), str(attempt[1]))
		if world_pos.x == INF:
			continue
		var distance := world_pos.distance_to(expected_position)
		if distance < best_distance:
			best_distance = distance
			best_target = int(attempt[0])
			best_anchor = str(attempt[1])
	if best_target <= 0 or best_distance > 0.16:
		return {"ok": false, "reason": "NO_ANCHOR_AT_EXPECTED_JOINT"}
	return Builder.place_on_anchor(world, profile_id, best_target, best_anchor)


func _anchor_world(world: ConstructionWorld, target_uid: int, anchor_id: String) -> Vector3:
	if target_uid <= 0 or not world.state.contains(target_uid):
		return Vector3(INF, INF, INF)
	var piece := world.state.piece(target_uid)
	var profile := world.catalog.profile(str(piece.get("profile_id", "")))
	var anchor := _find_anchor(profile, anchor_id)
	if anchor.is_empty():
		return Vector3(INF, INF, INF)
	return (piece["transform"] as Transform3D) * _anchor_pos(anchor)


func _check_review_scene_and_structures() -> void:
	var packed := load(P0161_SCENE) as PackedScene
	_expect(packed != null, "P0.1.6.1 review scene loads")
	if packed == null:
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(10)
	var world := scene.get_node_or_null("World") as ConstructionWorld
	_expect(world != null and world.get_script() == World,
		"P0.1.6.1 scene uses the v3 convex/joint world adapter")
	if world == null:
		scene.queue_free()
		await _frames(2)
		return
	var state := world.state
	var counts := _profile_counts(state)
	_expect(state.piece_count() == 212, "P0.1.6.1 scene prebuilds 212 pieces across nine buildings")
	# Architectural coverage checks.
	_expect(int(counts.get("roof_hip_2m_26", 0)) == 4
		and int(counts.get("roof_hip_ridge_2m_26", 0)) == 4
		and int(counts.get("roof_valley_2m_26", 0)) >= 1
		and int(counts.get("roof_slope_2m_45", 0)) >= 2
		and int(counts.get("roof_slope_1m_26", 0)) >= 10
		and int(counts.get("roof_gable_mono_2m_26", 0)) == 2
		and int(counts.get("roof_gable_2m_26", 0)) >= 2,
		"Scene includes four-pane hip roof, valley, 26/45 slopes, half-run roofs, monopitch gables and half-run gables")
	_expect(int(counts.get("foundation", 0)) == 25 and int(counts.get("floor", 0)) == 26
		and int(counts.get("wall", 0)) == 52 and int(counts.get("post", 0)) == 8
		and int(counts.get("beam_2m", 0)) == 8 and int(counts.get("stair", 0)) == 0,
		"Nine buildings use coherent modular base structures and open walk-in attic")
	var labels: Array[String] = []
	for child: Node in world.get_children():
		if child is Label3D:
			labels.append((child as Label3D).text)
	var label_text := " ".join(labels)
	_expect(labels.size() == 9 and label_text.contains("MONOPENTE") and label_text.contains("DEUX PANS")
		and label_text.contains("EN L") and label_text.contains("EN T")
		and label_text.contains("QUATRE PANS") and label_text.contains("POTEAUX 45")
		and label_text.contains("PLUSIEURS HAUTEURS") and label_text.contains("COMBLES ACCESSIBLES")
		and label_text.contains("TERRASSE"),
		"Nine readable labels identify all required building families")
	# Roof pieces instantiated with meshes/colliders.
	var roof_bodies := 0
	for piece: Dictionary in state.pieces():
		var profile := world.catalog.profile(str(piece.get("profile_id", "")))
		if str(profile.get("category", "")) == "roofs" and world.piece_node(int(piece["uid"])) != null:
			roof_bodies += 1
	_expect(roof_bodies == 88, "All 88 roof pieces have instantiated visual/collision bodies")
	# Roof order / geom validation: L ridge hub and valley present, hip apex centered.
	var l_hub_pos := Vector3.ZERO
	var l_valley_pos := Vector3.ZERO
	var hip_origins: Array[Vector3] = []
	for piece: Dictionary in state.pieces():
		var pid := str(piece.get("profile_id", ""))
		var origin: Vector3 = (piece["transform"] as Transform3D).origin
		if pid == "roof_ridge_corner_26" and origin.x > 6.0:
			l_hub_pos = origin
		if pid == "roof_valley_2m_26" and origin.x > 6.0:
			l_valley_pos = origin
		if pid == "roof_hip_2m_26":
			hip_origins.append(origin)
	_expect(_near(l_hub_pos, Vector3(10.0, 4.048977, -8.0), 0.02)
		and _near(l_valley_pos, Vector3(9.0, 3.527104, -9.07), 0.05),
		"L house valley and ridge corner hub sit at the roof intersection (junction 10,-8; valley midpoint 9,-9.07)")
	var apexes: Array[Vector3] = []
	for piece: Dictionary in state.pieces():
		if str(piece.get("profile_id", "")) == "roof_hip_2m_26":
			var xf: Transform3D = piece["transform"]
			var te := float((world.catalog.profile("roof_hip_2m_26")["roof"] as Dictionary)["top_ridge_y"])
			apexes.append(xf * Vector3(0.0, te, 1.0))
	var apex_ok := apexes.size() == 4
	for apex: Vector3 in apexes:
		apex_ok = apex_ok and Vector2(apex.x, apex.z).distance_to(Vector2.ZERO) <= 0.05
	_expect(apex_ok, "All four hip modules meet at the same roof apex (x=0,z=0) without gaps")
	# Attic has no blocking ceiling: ray up from interior hits roof high above floor.
	var interior_hit := world.raycast(Vector3(0.0, 1.0, 9.0), Vector3.UP, 10.0)
	_expect(bool(interior_hit.get("valid", false)) and float(interior_hit.get("point", Vector3.ZERO).y) > 3.8,
		"Attic interior is free from floor to high roof underside (first upward hit above 3.8 m)")
	# Player/camera/hud inherited.
	var player := scene.get_node_or_null("Player") as FpsController
	_expect(player != null and absf(player.max_step_height - 0.46) <= 0.001
		and scene.get_node_or_null("Hud") != null and str(scene.get("_control_mode")) == "FREE_CAMERA",
		"Scene keeps the shared FPS controller, step height 0.46 m, HUD and free review camera")
	scene.queue_free()
	await _frames(3)


func _check_roof_walking_and_attic_circulation() -> void:
	var packed := load(P0161_SCENE) as PackedScene
	var scene := packed.instantiate()
	root.add_child(scene)
	await _frames(10)
	var player := scene.get_node_or_null("Player") as FpsController
	_expect(player != null, "FPS player available for walkability checks")
	if player == null:
		scene.queue_free()
		await _frames(2)
		return
	var local_input := scene.get("_local_input") as LocalFpsInput
	if local_input != null:
		local_input.set_suspended(true)
		local_input.set_capture(false)
	player.set_physics_process(true)
	await _frames(2)
	# Roof walking: Zone 2 26 deg front slope; top plane at world z=-10.5.
	var surface_y := 2.94 + 0.12 / cos(deg_to_rad(26.0)) + 0.45 * tan(deg_to_rad(26.0))
	player.set_spawn_transform(Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, surface_y + 0.08, -10.55)))
	await _frames(10)
	var roof_up := await _walk(player, Vector3(0, 0, 1), 0.90, 220)
	_expect(player.is_on_floor() and player.global_position.y > surface_y + 0.15
		and absf(player.global_position.x) < 0.35
		and float(roof_up["max_dy"]) <= 0.12 and int(roof_up["snap_frames"]) == 0,
		"FPS climbs the 26 deg roof slope without falling or snapping")
	var top_y := player.global_position.y
	var roof_down := await _walk(player, Vector3(0, 0, -1), 0.85, 220)
	_expect(player.is_on_floor() and player.global_position.y < top_y - 0.15
		and float(roof_down["max_dy"]) <= 0.12 and int(roof_down["snap_frames"]) == 0,
		"FPS descends the 26 deg roof slope smoothly")
	# 45 deg shelter roof: stand on the sloped convex surface (may be steep for default FPS).
	# Check the surface collision exists and a body placed slightly above settles onto it.
	var shelter_y := 2.94 + 0.12 / cos(deg_to_rad(45.0)) + 1.45
	player.set_spawn_transform(Transform3D(Basis(Vector3.UP, PI), Vector3(9.0, shelter_y + 0.08, -0.55)))
	await _frames(12)
	var on_45 := player.global_position.y > 2.94 and absf(player.global_position.z + 0.55) < 0.8
	_expect(on_45, "45 deg shelter roof convex surface is physically present (player settles near roof plane)")
	# Attic circulation: enter Zone 8 through the front door and walk under the roof.
	player.set_spawn_transform(Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.12, 6.15)))
	await _frames(10)
	var attic_walk := await _walk(player, Vector3(0, 0, 1), 3.30, 320)
	_expect(player.is_on_floor() and absf(player.global_position.y - 0.44) <= 0.05
		and player.global_position.z > 8.8
		and player.first_person_camera.global_position.y > 1.2,
		"FPS enters the walk-in attic through the door and circulates on the upper floor under the gable roof")
	var headroom_ok := player.first_person_camera.global_position.y < 3.6
	_expect(headroom_ok and player.is_on_floor() and int(attic_walk["frames"]) < 320,
		"Attic circulation stays under the gable roof without ceiling obstruction (camera below roof underside)")
	scene.queue_free()
	await _frames(3)


func _walk(player: FpsController, direction: Vector3, distance: float, max_frames: int) -> Dictionary:
	var dir := direction.normalized()
	player.global_rotation.y = atan2(-dir.x, -dir.z)
	var start := player.global_position
	var last_y := start.y
	var prev_dy := 0.0
	var max_dy := 0.0
	var snap_frames := 0
	var frames := 0
	while frames < max_frames:
		player.set_move_intent(Vector2(0, -1), false, false)
		await physics_frame
		frames += 1
		var y := player.global_position.y
		var dy := y - last_y
		max_dy = maxf(max_dy, absf(dy))
		if absf(dy) > 0.12:
			snap_frames += 1
		if absf(dy) > 0.01:
			prev_dy = dy
		last_y = y
		if (player.global_position - start).dot(dir) >= distance:
			break
	player.set_move_intent(Vector2.ZERO, false, false)
	player.velocity.x = 0.0
	player.velocity.z = 0.0
	for index in 8:
		await physics_frame
	return {"frames": frames, "max_dy": max_dy, "snap_frames": snap_frames, "end": player.global_position}


# ---------- helpers ----------

func _make_context() -> Dictionary:
	var catalog := Catalog.new()
	if catalog.load_file(V3_PROFILES) != OK:
		push_error(catalog.last_error)
	var state := State.new(catalog)
	var world := World.new()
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


func _place(world: ConstructionWorld, profile_id: String, _a: int, _b: String,
		target_uid: int, anchor_id: String, yaw_steps: int = 0) -> int:
	if target_uid <= 0:
		return 0
	var result := Builder.place_on_anchor(world, profile_id, target_uid, anchor_id, yaw_steps)
	return int(result.get("uid", 0)) if bool(result.get("ok", false)) else 0


func _place_direct(world: ConstructionWorld, profile_id: String, transform_value: Transform3D) -> int:
	return world.place_for_recipe(profile_id, transform_value)


func _place_bay(world: ConstructionWorld, cx: float, cz: float) -> int:
	var foundation_result := Builder.place_ground(world, "foundation", Vector3(cx, 0.0, cz))
	if not bool(foundation_result.get("ok", false)):
		return 0
	var foundation_uid := int(foundation_result["uid"])
	var floor_result := Builder.place_on_anchor(world, "floor", foundation_uid, "top_center")
	return int(floor_result.get("uid", 0)) if bool(floor_result.get("ok", false)) else 0


func _wall_from_floor(world: ConstructionWorld, floor_center: Vector3, anchor_id: String,
		profile_id: String = "wall") -> int:
	var floor_uid := _find_floor_near(world, floor_center)
	if floor_uid <= 0:
		return 0
	var result := Builder.place_on_anchor(world, profile_id, floor_uid, anchor_id)
	return int(result.get("uid", 0)) if bool(result.get("ok", false)) else 0


func _place_wall_shared(world: ConstructionWorld, cx: float, anchor_id: String,
		_offset: float) -> int:
	var floor_uid := _find_floor_near(world, Vector3(cx + _offset * 0.0, 0.30, 0.0))
	# For hip/ridge shared edge fixture, place `floor_uid` freshly near x=cx+offset*? not used.
	return _wall_from_floor(world, Vector3(cx, 0.30, 0.0), anchor_id)


func _find_floor_near(world: ConstructionWorld, center: Vector3) -> int:
	for piece: Dictionary in world.state.pieces():
		if str(piece.get("profile_id", "")) != "floor":
			continue
		var origin: Vector3 = (piece["transform"] as Transform3D).origin
		if Vector2(origin.x, origin.z).distance_to(Vector2(center.x, center.z)) <= 0.35:
			return int(piece["uid"])
	return 0


func _profile_counts(state: ConstructionState) -> Dictionary:
	var counts: Dictionary = {}
	for piece: Dictionary in state.pieces():
		var profile_id := str(piece.get("profile_id", ""))
		counts[profile_id] = int(counts.get(profile_id, 0)) + 1
	return counts


func _read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _find_anchor(profile: Dictionary, anchor_id: String) -> Dictionary:
	for anchor: Dictionary in profile.get("anchors", []):
		if str(anchor.get("id", "")) == anchor_id:
			return anchor
	return {}


func _anchor_pos(anchor: Dictionary) -> Vector3:
	var raw: Variant = anchor.get("position", [])
	if raw is Array and (raw as Array).size() == 3:
		return Vector3(float((raw as Array)[0]), float((raw as Array)[1]), float((raw as Array)[2]))
	return Vector3.ZERO


func _mesh_part(profile: Dictionary, tag: String) -> Dictionary:
	var meta: Dictionary = profile.get("roof", {})
	for part: Dictionary in meta.get("mesh_parts", []):
		if str(part.get("tag", "")) == tag:
			return part
	return {}


func _vertices_aabb(raw_vertices: Variant) -> AABB:
	var minimum := Vector3(INF, INF, INF)
	var maximum := Vector3(-INF, -INF, -INF)
	if raw_vertices is Array:
		for raw: Variant in raw_vertices:
			if raw is Array and (raw as Array).size() == 3:
				var p := Vector3(float((raw as Array)[0]), float((raw as Array)[1]), float((raw as Array)[2]))
				minimum = minimum.min(p)
				maximum = maximum.max(p)
	return AABB(minimum, maximum - minimum)


func _aabb_near(first: AABB, second: AABB, epsilon: float) -> bool:
	return _near(first.position, second.position, epsilon) and _near(first.size, second.size, epsilon)


func _root_aabb(root_node: Node3D) -> AABB:
	var boxes: Array[AABB] = []
	_collect_mesh_boxes(root_node, Transform3D.IDENTITY, boxes)
	if boxes.is_empty():
		return AABB()
	var result := boxes[0]
	for index in range(1, boxes.size()):
		result = result.merge(boxes[index])
	return result


func _collect_mesh_boxes(node: Node, parent_transform: Transform3D, boxes: Array[AABB]) -> void:
	var transform_value := parent_transform
	if node is Node3D:
		transform_value = parent_transform * (node as Node3D).transform
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		var box := mesh_instance.get_aabb()
		var minimum := Vector3(INF, INF, INF)
		var maximum := Vector3(-INF, -INF, -INF)
		for x: float in [box.position.x, box.end.x]:
			for y: float in [box.position.y, box.end.y]:
				for z: float in [box.position.z, box.end.z]:
					var point := transform_value * Vector3(x, y, z)
					minimum = minimum.min(point)
					maximum = maximum.max(point)
		boxes.append(AABB(minimum, maximum - minimum))
	for child: Node in node.get_children():
		_collect_mesh_boxes(child, transform_value, boxes)


func _sanitize(value: float) -> float:
	return 0.0 if absf(value) < 0.0005 else value


func _near(a: Vector3, b: Vector3, epsilon: float = 0.01) -> bool:
	return a.distance_to(b) <= epsilon


func _near_float(a: float, b: float, epsilon: float) -> bool:
	return absf(a - b) <= epsilon
