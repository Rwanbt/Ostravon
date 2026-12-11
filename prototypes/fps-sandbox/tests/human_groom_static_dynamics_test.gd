extends SceneTree

const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const StaticContact = preload("res://systems/character/groom/simulation/static_surface_contact.gd")
const Solver = preload("res://systems/character/groom/simulation/xpbd_guide.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const NaturalTexture = preload("res://systems/character/groom/curves/natural_texture.gd")
const Dynamics = preload("res://systems/character/groom/simulation/guide_dynamics.gd")
const Colliders = preload("res://systems/character/groom/anatomy/body_colliders.gd")
const FRAME_COUNT: int = 60
var checks: int = 0
var failures: int = 0
var _cached_queries: bool = not OS.get_cmdline_user_args().has("--uncached")


func _initialize() -> void:
	_run.call_deferred()


func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", message)
	return condition


func _run() -> void:
	if OS.get_cmdline_user_args().has("--posed"):
		_run_posed()
		return
	_synthetic_crossing()
	_check_unknown_depth()
	_check_cache_safety()
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	if not expect(appearance.bind_model(model) and appearance.apply(dna), "Bind real canonical model"):
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var roots := Roots.new()
	if not expect(roots.load_canonical(body.mesh), "Canonical root table"):
		quit(1)
		return
	var fitted: Dictionary = roots.evaluate(body)
	var surface := Surface.new()
	var started: int = Time.get_ticks_usec()
	if not expect(surface.fit(body) and surface.prepare_contacts(), "Fit actual rest mesh contacts"):
		quit(1)
		return
	print("Static surface fit + topology ms=", float(Time.get_ticks_usec() - started)/1000.0)
	var fitter := Colliders.new()
	var frame = appearance.pose_frame()
	expect(fitter.fit(body, frame), "Capsule comparator fit")
	for fixture: Dictionary in [
		{"ids": [384], "length": 0.06},
		{"ids": [384], "length": 0.32},
		{"ids": [0,192,384,576], "length": 0.32},
		{"ids": [384], "length": 0.04, "penetrating": true}
	]:
		_measure_fixture(appearance, fitted, surface, fitter.posed(frame), fixture)
	# A fresh morph must be fitted on both root and triangle data; the old
	# neutral BVH cannot qualify contacts for the modified mesh.
	if expect(dna.set_morph("head_width", 0.4) and appearance.apply_anatomy(dna), "Apply actual head morphology"):
		var morphed: Dictionary = roots.evaluate(body)
		var morphed_surface := Surface.new()
		var morphed_frame = appearance.pose_frame()
		if expect(not morphed.is_empty() and morphed_surface.fit(body) and morphed_surface.prepare_contacts() and fitter.fit(body, morphed_frame), "Refit morphed roots and contact surface"):
			_measure_fixture(appearance, morphed, morphed_surface, fitter.posed(morphed_frame), {"ids":[384], "length":0.06, "morph":"head_width=0.4"})
	model.queue_free()
	await process_frame
	print("Static groom dynamics: %d passed, %d failed" % [checks-failures, failures])
	quit(0 if failures == 0 else 1)


## Explicit optional one-guide pose diagnostic, separate from the identical
## 60-substep static performance fixtures.
func _run_posed() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	if not expect(appearance.bind_model(model) and appearance.apply(dna), "Bind real posed human"):
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var roots := Roots.new()
	var surface := Surface.new()
	var initial_frame = appearance.pose_frame()
	if not expect(roots.load_canonical(body.mesh) and surface.fit(body) and surface.prepare_skin(body,initial_frame), "Dedicated fitted/prepared skinned surface"):
		quit(1)
		return
	var fitted: Dictionary = roots.evaluate(body)
	var document := Set.new()
	var skeleton: Skeleton3D = appearance.adaptive_rig.skeleton
	var head: int = skeleton.find_bone(&"head")
	var initial_rotation: Quaternion = skeleton.get_bone_pose_rotation(head)
	# Select the root with largest actual skin-vs-rigid discrepancy at the
	# test peak yaw, independently of collision or solver performance.
	skeleton.set_bone_pose_rotation(head,initial_rotation*Quaternion(Vector3.UP,0.45))
	skeleton.force_update_all_bone_transforms()
	var calibration_frame = appearance.pose_frame()
	if not expect(surface.refit_pose(calibration_frame), "Refit calibration yaw"):
		quit(1)
		return
	var calibration: Dictionary = surface.evaluate_roots(roots.triangles,roots.weights)
	var id: int = 0
	var discrepancy: float = -1.0
	for index: int in fitted.positions.size():
		var error: float = calibration.positions[index].distance_to(calibration_frame.skin_transform(&"head")*fitted.positions[index])
		if error > discrepancy:
			id = index
			discrepancy = error
	skeleton.set_bone_pose_rotation(head,initial_rotation)
	skeleton.force_update_all_bone_transforms()
	if not expect(surface.reset_pose(), "Return to unskinned fit before enabling posed mode"):
		quit(1)
		return
	initial_frame = appearance.pose_frame()
	print("Posed fixture selected root=",id," max calibration rigid difference mm=",discrepancy*1000.0)
	var basis: Basis = fitted.frames[id]
	expect(document.replace(id,NaturalTexture.generate(0.06,0,basis.inverse()*Vector3.DOWN,id+31891)), "Authored posed guide")
	var saved: String = document.encode()
	var dynamics := Dynamics.new()
	var selected: Array[int] = [id]
	if not expect(dynamics.configure(document,fitted,selected) and dynamics.enable_posed_surface(surface,roots.triangles,roots.weights) and dynamics.advance(initial_frame,[]), "Configure and reset posed diagnostic"):
		quit(1)
		return
	expect(dynamics.posed_surface_enabled() and not dynamics.static_surface_enabled() and dynamics.static_surface_metrics().is_empty(), "Modes remain mutually exclusive")
	expect(not surface.is_rest_pose() and not dynamics.posed_surface_metrics().is_empty(), "Rest skin refit is explicit posed mode")
	var refit: Array[float] = []
	var prepare: Array[float] = []
	var evaluate: Array[float] = []
	var solve: Array[float] = []
	var total: Array[float] = []
	var peak: Dictionary = {"max_segment_error_pct":0.0,"rms_segment_error_pct":0.0,"free_depth_m":0.0,"pinned_depth_m":0.0,"free_crossings":0,"free_unknown_sign":0,"free_beyond_sign_band":0,"free_no_nearest":0,"free_unknown_crossings":0}
	var maximum_pin_error: float = 0.0
	var maximum_rigid_difference: float = 0.0
	var max_root_motion: float = 0.0
	var starting_root: Vector3 = dynamics.points(id)[0]
	var final: Dictionary = {}
	var capped: int = 0
	for index: int in 12:
		var yaw: float = sin(float(index+1)*TAU/24.0)*0.45
		skeleton.set_bone_pose_rotation(head,initial_rotation*Quaternion(Vector3.UP,yaw))
		skeleton.force_update_all_bone_transforms()
		var frame = appearance.pose_frame(Dynamics.FIXED_DT)
		var revision: int = surface.geometry_revision()
		if not expect(dynamics.advance(frame,[]) and dynamics.last_steps==1, "One exact posed step"):
			quit(1)
			return
		expect(surface.geometry_revision()==revision+1, "Exactly one geometry refit per caller frame")
		final = dynamics.posed_surface_metrics()
		if not expect(not final.is_empty() and final.valid, "Actual posed postsolve metrics"):
			quit(1)
			return
		var actual_roots: Dictionary = surface.evaluate_roots(roots.triangles,roots.weights)
		var anchor := Transform3D(actual_roots.frames[id],actual_roots.positions[id])
		var points: PackedVector3Array = dynamics.points(id)
		var rest: PackedVector3Array = document.points(id)
		maximum_pin_error = maxf(maximum_pin_error,points[0].distance_to(anchor*rest[0]))
		maximum_pin_error = maxf(maximum_pin_error,points[1].distance_to(anchor*rest[1]))
		maximum_rigid_difference = maxf(maximum_rigid_difference,actual_roots.positions[id].distance_to(frame.skin_transform(&"head")*fitted.positions[id]))
		max_root_motion = maxf(max_root_motion,starting_root.distance_to(points[0]))
		for key: String in peak:
			peak[key] = maxf(peak[key],final[key])
		refit.append(final.refit_ms)
		prepare.append(final.contact_prepare_ms)
		evaluate.append(final.root_evaluate_ms)
		solve.append(final.solve_ms)
		total.append(final.total_ms)
		capped += final.capped_solves
		expect(final.total_ms+0.001>=final.refit_ms+final.contact_prepare_ms+final.root_evaluate_ms+final.solve_ms, "Total accounts for pose work and solve")
	print("Posed one-guide yaw peak=",peak," final=",final," cap_hits=",capped)
	print("Posed timings p50/p95/max ms refit=",_percentiles(refit)," contact_prepare=",_percentiles(prepare)," roots=",_percentiles(evaluate)," solve=",_percentiles(solve)," total=",_percentiles(total))
	print("Posed max root error mm=",maximum_pin_error*1000.0," rigid approximation difference mm=",maximum_rigid_difference*1000.0," root motion mm=",max_root_motion*1000.0)
	expect(maximum_pin_error<=0.0001 and max_root_motion>0.001, "Pinned roots follow exact moving triangles")
	expect(maximum_rigid_difference>0.0001, "Fixture distinguishes actual skinning from rigid head approximation")
	expect(peak.max_segment_error_pct<=3.0 and peak.rms_segment_error_pct<=1.0, "Original posed length gates")
	expect(peak.free_depth_m<=0.002, "Original posed local penetration gate")
	expect(final.free_crossings==0, "No measured final free crossing")
	expect(document.encode()==saved, "Posed diagnostic leaves document immutable")
	var snapshot: PackedVector3Array = dynamics.points(id)
	expect(not dynamics.enable_static_surface(surface), "Static mode rejects skinned snapshot")
	# An external mesh revision invalidates the diagnostic rather than
	# silently mixing old guide anchors with another surface.
	expect(surface.reset_pose() and dynamics.posed_surface_metrics().is_empty(), "External geometry revision invalidates posed metrics")
	expect(not dynamics.advance(appearance.pose_frame(Dynamics.FIXED_DT),[]) and dynamics.points(id)==snapshot, "No advancement on stale mesh revision")
	dynamics.disable_posed_surface()
	expect(not dynamics.posed_surface_enabled() and dynamics.posed_surface_metrics().is_empty(), "Disable posed mode")
	expect(dynamics.enable_static_surface(surface), "Explicitly enable reset rest surface")
	skeleton.set_bone_pose_rotation(head,initial_rotation*Quaternion(Vector3.UP,0.2))
	skeleton.force_update_all_bone_transforms()
	expect(not dynamics.advance(appearance.pose_frame(Dynamics.FIXED_DT),[]), "Static mode still rejects articulated pose")
	skeleton.set_bone_pose_rotation(head,initial_rotation)
	skeleton.force_update_all_bone_transforms()
	expect(dynamics.advance(appearance.pose_frame(),[]) and not dynamics.static_surface_metrics().is_empty(), "Static mode can reset neutral pose")
	model.queue_free()
	print("Posed groom dynamics: %d passed, %d failed" % [checks-failures,failures])
	quit(0 if failures==0 else 1)


func _synthetic_crossing() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(0.012, 0.020, 0.020)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.surface_get_arrays(0))
	var body := MeshInstance3D.new()
	body.mesh = mesh
	root.add_child(body)
	var surface := Surface.new()
	var contact := StaticContact.new()
	if not expect(surface.fit(body) and contact.bind(surface), "Closed box exact contact"):
		body.queue_free()
		return
	contact.use_query_cache = _cached_queries
	# Both endpoints of the last segment are exterior, but its interior
	# traverses the box. Earlier guide points and the pins are outside.
	var rest := PackedVector3Array([Vector3(-0.035,0.008,0), Vector3(-0.025,0.008,0), Vector3(-0.012,0.008,0), Vector3(0.012,0.008,0)])
	var solver := Solver.new()
	solver.initialize(rest)
	solver.use_chain_distance = true
	solver.iterations = 16
	var before: Dictionary = contact.measure(solver.positions, Solver.PINNED_POINTS)
	expect(before.free_crossings == 1 and before.free_penetrating_points == 0, "Both-outside crossing identified before solve")
	for i: int in 4:
		expect(solver.step_static_surface(1.0/120.0, Transform3D.IDENTITY, Vector3.ZERO, contact), "Synthetic mesh step")
	var after: Dictionary = contact.measure(solver.positions, Solver.PINNED_POINTS)
	print("Box crossing before=", before, " after=", after)
	expect(solver.positions[0] == rest[0] and solver.positions[1] == rest[1], "Mesh correction preserves pins")
	expect(solver.positions[2] != rest[2] or solver.positions[3] != rest[3], "Crossing triggers real correction")
	expect(after.free_crossings == 0, "Both-outside crossing resolved")
	# Point penetration with a reliable local sign must also be detected.
	var inside := Vector3(0.004,0.0,0.0)
	var nearest: Dictionary = surface.nearest_contact(inside)
	expect(not nearest.is_empty() and nearest.sign_reliable and nearest.signed_distance < 0.0, "Reliable interior point")
	solver.reset()
	solver.positions[2] = inside
	expect(contact.measure(solver.positions, Solver.PINNED_POINTS).free_depth_m > 0.001, "Actual free vertex penetration measured")
	solver.step_static_surface(1.0/120.0, Transform3D.IDENTITY, Vector3.ZERO, contact)
	expect(contact.measure(solver.positions, Solver.PINNED_POINTS).free_depth_m < 0.001, "Reliable interior point projected")
	body.queue_free()


func _check_unknown_depth() -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.1
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.surface_get_arrays(0))
	var body := MeshInstance3D.new()
	body.mesh = mesh
	root.add_child(body)
	var surface := Surface.new()
	var contact := StaticContact.new()
	if not expect(surface.fit(body) and contact.bind(surface), "Deep-unknown fixture surface"):
		body.queue_free()
		return
	var points := PackedVector3Array([Vector3(0.06,0,0), Vector3(0.055,0,0), Vector3.ZERO, Vector3(0.025,0,0), Vector3(0.10,0,0)])
	var metrics: Dictionary = contact.measure(points, Solver.PINNED_POINTS)
	expect(metrics.free_no_nearest == 2, "Deep interior and distant exterior both explicitly unclassified")
	expect(metrics.free_beyond_sign_band == 1, "Nearest beyond reliable local sign band separately counted")
	expect(metrics.free_crossings > 0, "Crossings still measured when point sign unknown")
	print("Deep-unknown fixture metrics=",metrics)
	body.queue_free()


func _check_cache_safety() -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.1
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.surface_get_arrays(0))
	var body := MeshInstance3D.new()
	body.mesh = mesh
	root.add_child(body)
	var surface := Surface.new()
	var contact := StaticContact.new()
	if not expect(surface.fit(body) and contact.bind(surface), "Cache safety box"):
		body.queue_free()
		return
	contact.use_query_cache = true
	contact.begin_step(4)
	var a := Vector3(0.10,0,0)
	var b := Vector3(0.11,0,0)
	expect(contact._solve_nearest(2,a).is_empty() and contact._solve_nearest(3,b).is_empty(), "Far nearest queries have no result")
	expect(contact._solve_segment(a,b,2,3).is_empty() and contact.last_segment_skipped==1, "Distance certificate excludes short distant segment")
	var moved := Vector3(-0.10,0,0)
	var crossing: Dictionary = contact._solve_segment(a,moved,2,3)
	var exact: Dictionary = surface.segment_contact(a,moved)
	expect(not crossing.is_empty() and crossing==exact, "Large endpoint motion invalidates segment certificate")
	var inside := Vector3(0.048,0,0)
	var local: Dictionary = contact._solve_nearest(2,inside)
	expect(not local.is_empty() and local.sign_reliable and local.signed_distance<0.0, "Large point motion invalidates no-nearest certificate")
	expect(local==surface.nearest_contact(inside), "Tightened nearest radius preserves exact nearest")
	contact._solve_nearest(2,inside)
	var before: int = contact.last_nearest_queries
	contact._solve_nearest(2,inside)
	expect(contact.last_nearest_queries==before, "Identical coordinate reuses exact query")
	var beyond := Vector3(0.025,0,0)
	contact._solve_nearest(2,beyond)
	contact._solve_nearest(2,beyond+Vector3(0.0001,0,0))
	var reported: Dictionary = contact.measure(PackedVector3Array([a,b,beyond,inside]),Solver.PINNED_POINTS)
	expect(reported.free_beyond_sign_band==1 and reported.free_penetrating_points==1, "Measurements do not reuse skipped projection classification")
	contact.begin_step(4)
	expect(contact.last_nearest_queries==0 and contact._distance_lower_bound(2,inside)==0.0, "Next substep invalidates all certificates")
	body.queue_free()


func _measure_fixture(appearance: Appearance, fitted: Dictionary, surface: Surface, colliders: Array[Dictionary], fixture: Dictionary) -> void:
	var document := Set.new()
	var selected: Array[int] = []
	selected.assign(fixture.ids)
	for id: int in selected:
		var frame: Basis = fitted.frames[id]
		var points: PackedVector3Array = NaturalTexture.generate(fixture.length,0,frame.inverse()*Vector3.DOWN,id+31891)
		if fixture.get("penetrating", false):
			# Deliberate rest curve crossing the real scalp twice, with a
			# near-surface interior point and an exterior second pin.
			points = PackedVector3Array([Vector3.ZERO, Vector3(0,0.004,0), Vector3(0.004,-0.003,0), Vector3(0.012,0.005,0), Vector3(0.018,0.012,0), Vector3(0.024,0.018,0)])
		expect(document.replace(id, points), "Authored fixture guide")
	var encoded: String = document.encode()
	var dynamics := Dynamics.new()
	if not expect(dynamics.configure(document, fitted, selected), "Configure fixture"):
		return
	expect(not dynamics.static_surface_enabled(), "Capsules remain default")
	if not expect(dynamics.enable_static_surface(surface) and dynamics.advance(appearance.pose_frame(), []), "Enable and reset static mesh mode"):
		return
	dynamics._static_contact.use_query_cache = _cached_queries
	expect(dynamics.metrics(colliders).is_empty(), "Static diagnostics cannot masquerade as capsule metrics")
	expect(not dynamics.advance(appearance.pose_frame(Dynamics.FIXED_DT), colliders), "Reject mixed capsule and mesh contacts")
	var before: Dictionary = dynamics.static_surface_metrics()
	expect(not before.is_empty() and before.valid, "Initial actual surface metrics available")
	if fixture.get("penetrating", false):
		expect(before.free_depth_m > 0.001 and before.free_crossings >= 1, "Real scalp has deliberate initial penetration and crossing")
	var times: Array[float] = []
	var measure_times: Array[float] = []
	var peak: Dictionary = {"max_segment_error_pct":0.0,"rms_segment_error_pct":0.0,"free_depth_m":0.0,"pinned_depth_m":0.0,"free_crossings":0,"free_unknown_sign":0,"free_beyond_sign_band":0,"free_no_nearest":0,"free_unknown_crossings":0}
	var final: Dictionary = {}
	var capped: int = 0
	var query_totals: Dictionary = {"nearest":0,"segment":0,"nearest_skipped":0,"segment_skipped":0}
	var trajectory := HashingContext.new()
	trajectory.start(HashingContext.HASH_SHA256)
	for i: int in FRAME_COUNT:
		if not expect(dynamics.advance(appearance.pose_frame(Dynamics.FIXED_DT), []), "Actual static step %d" % i):
			return
		times.append(dynamics.last_solve_ms)
		var started: int = Time.get_ticks_usec()
		final = dynamics.static_surface_metrics()
		measure_times.append(float(Time.get_ticks_usec()-started)/1000.0)
		if not expect(not final.is_empty() and final.valid, "Finite postsolve metrics"):
			return
		for key: String in peak:
			peak[key] = maxf(peak[key], final[key])
		capped += dynamics.last_capped_solves
		for key: String in query_totals:
			query_totals[key] += dynamics.last_static_queries.get(key, 0)
		for id: int in selected:
			var anchor := Transform3D(fitted.frames[id],fitted.positions[id])
			var points: PackedVector3Array = dynamics.points(id)
			var rest: PackedVector3Array = document.points(id)
			trajectory.update(points.to_byte_array())
			expect(points[0].distance_to(anchor*rest[0]) <= 0.0001 and points[1].distance_to(anchor*rest[1]) <= 0.0001,"Pins remain fixed")
	print("Static fixture ", fixture, " initial=", before)
	print("Static fixture ", fixture, " peak=", peak, " final=", final, " capped solves=", capped)
	print("Static fixture timing ms p50/p95/max=", _percentiles(times), " measurement p50/p95/max=", _percentiles(measure_times), " single substep/frame n=",FRAME_COUNT)
	print("Static query comparison cached=", _cached_queries, " totals=", query_totals, " trajectory_sha256=", trajectory.finish().hex_encode())
	expect(peak.max_segment_error_pct <= 3.0 and peak.rms_segment_error_pct <= 1.0, "Original length gates on static diagnostic")
	expect(peak.free_depth_m <= 0.002, "Reliable local free point depth <=2 mm")
	expect(final.free_crossings == 0, "No measured remaining free segment crossing")
	if fixture.get("penetrating", false):
		expect(final.free_depth_m < before.free_depth_m and final.free_crossings < before.free_crossings, "Actual scalp penetration and crossings reduced")
	expect(document.encode() == encoded, "Document immutable")
	var skeleton: Skeleton3D = appearance.adaptive_rig.skeleton
	var head: int = skeleton.find_bone(&"head")
	var initial: Quaternion = skeleton.get_bone_pose_rotation(head)
	skeleton.set_bone_pose_rotation(head, initial * Quaternion(Vector3.UP, 0.2))
	skeleton.force_update_all_bone_transforms()
	var snapshot: PackedVector3Array = dynamics.points(selected[0])
	expect(not dynamics.advance(appearance.pose_frame(Dynamics.FIXED_DT), []) and dynamics.points(selected[0]) == snapshot, "Reject articulated pose without moving simulation")
	skeleton.set_bone_pose_rotation(head, initial)
	skeleton.force_update_all_bone_transforms()
	dynamics.disable_static_surface()
	expect(not dynamics.static_surface_enabled() and dynamics.static_surface_metrics().is_empty(), "Disable static contact")
	expect(dynamics.advance(appearance.pose_frame(), colliders) and not dynamics.metrics(colliders).is_empty(), "Capsule mode resets correctly")


func _percentiles(values: Array[float]) -> Vector3:
	values.sort()
	return Vector3(values[ceili(values.size()*0.5)-1],values[ceili(values.size()*0.95)-1],values[-1])
