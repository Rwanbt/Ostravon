extends SceneTree

const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Colliders = preload("res://systems/character/groom/anatomy/body_colliders.gd")
const GuideSet = preload("res://systems/character/groom/data/guide_set.gd")
const NaturalTexture = preload("res://systems/character/groom/curves/natural_texture.gd")
const Dynamics = preload("res://systems/character/groom/simulation/guide_dynamics.gd")
const PoseFrame = preload("res://systems/character/human_pose_frame.gd")
const DT: float = Dynamics.FIXED_DT
const FRAME_COUNT: int = 60
const WARMUP: int = 10
const ROOT_TOLERANCE: float = 0.0001
const LENGTH_RMS_TARGET: float = 1.0
const LENGTH_MAX_TARGET: float = 3.0
const PENETRATION_TARGET: float = 0.002
var checks: int = 0
var failures: int = 0
var _model: Node3D
var _appearance: Appearance
var _body: MeshInstance3D
var _skeleton: Skeleton3D
var _fitter := Colliders.new()
var _document := GuideSet.new()
var _fitted: Dictionary
var _selected: Array[int] = []
var _labels: Dictionary[int, String] = {}
var _dynamics := Dynamics.new()
var _studio_fixture: bool = OS.get_cmdline_user_args().has("--studio")
var _motion_fixture: bool = OS.get_cmdline_user_args().has("--motion")
var _settle_before_motion: bool = OS.get_cmdline_user_args().has("--settle-before-motion")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var dna := DNA.new()
	if not _setup(dna):
		_finish()
		return
	dna.groom.curves = _document
	var saved: String = JSON.stringify(dna.to_dictionary(), "", true, true)
	var encoded_curves: String = _document.encode()
	var decoded: RefCounted = DNA.from_dictionary(JSON.parse_string(saved))
	expect(decoded != null and JSON.stringify(decoded.to_dictionary(), "", true, true) == saved, "V8 saved DNA roundtrip")
	var frame: PoseFrame = _appearance.pose_frame()
	var colliders: Array[Dictionary] = _fitter.posed(frame)
	expect(_dynamics.configure(_document, _fitted, _selected), "Configure canonical guides")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var chain: bool = _dynamics._solvers[_selected[0]].use_chain_distance
	var iterations: int = _dynamics._solvers[_selected[0]].iterations
	var adaptive_limit: int = _dynamics._solvers[_selected[0]].adaptive_iteration_limit
	if args.has("--chain-distance"):
		chain = true
	elif args.has("--sequential-distance"):
		chain = false
	for arg: String in args:
		if arg.begins_with("--iterations="):
			iterations = int(arg.trim_prefix("--iterations="))
			adaptive_limit = 0
		elif arg.begins_with("--adaptive-limit="):
			adaptive_limit = int(arg.trim_prefix("--adaptive-limit="))
	if not expect(iterations > 0 and iterations <= 64 and (adaptive_limit == 0 or (adaptive_limit >= iterations and adaptive_limit <= 64)), "Valid test iteration count"):
		_finish()
		return
	# Test-only override of the concrete solver; production defaults untouched.
	for id: int in _dynamics.ids():
		_dynamics._solvers[id].use_chain_distance = chain
		_dynamics._solvers[id].iterations = iterations
		_dynamics._solvers[id].adaptive_iteration_limit = adaptive_limit
	print("Solver option: chain_distance=", chain, " iterations=", iterations, " adaptive_limit=", adaptive_limit)
	expect(_dynamics.advance(frame, colliders), "Initial zero-dt advance")
	expect(_matches_rest(frame), "Initial reset reproduces authored curves")
	_check_fixed_step()
	_check_pose_and_world()
	_measure_dynamics()
	expect(_document.encode() == encoded_curves and JSON.stringify(dna.to_dictionary(), "", true, true) == saved, "Saved DNA and rest curves byte-identical after all simulation")
	_finish()


func _setup(dna: RefCounted) -> bool:
	_model = MODEL.instantiate()
	root.add_child(_model)
	_appearance = Appearance.new()
	if not expect(_appearance.bind_model(_model) and _appearance.apply(dna), "Bind real canonical human"):
		return false
	_body = _appearance.body_mesh()
	_skeleton = _appearance.adaptive_rig.skeleton
	var roots := Roots.new()
	if not expect(roots.load_canonical(_body.mesh), "Load canonical root table"):
		return false
	_fitted = roots.evaluate(_body)
	if not expect(_fitted.has("frames") and _fitted.positions.size() == GuideSet.ROOT_COUNT and _fitted.frames.size() == GuideSet.ROOT_COUNT, "Evaluate canonical positions and follicle frames"):
		return false
	if not expect(_fitter.fit(_body, _appearance.pose_frame()), "Fit anatomical collision envelope"):
		return false
	if _studio_fixture:
		return _setup_studio()
	# Anatomical targets are fixed independently of contact penetration.
	# Two roots per style, one on each side.
	for spec: Dictionary in [
		{"label": "long_back_l", "target": Vector3(0.035, 1.59, -0.035), "length": 0.26, "direction": Vector3(0.08, -1.0, -0.35)},
		{"label": "long_back_r", "target": Vector3(-0.035, 1.59, -0.035), "length": 0.26, "direction": Vector3(-0.08, -1.0, -0.35)},
		{"label": "fringe_l", "target": Vector3(0.035, 1.60, 0.11), "length": 0.13, "direction": Vector3(0.08, -1.0, 0.45)},
		{"label": "fringe_r", "target": Vector3(-0.035, 1.60, 0.11), "length": 0.13, "direction": Vector3(-0.08, -1.0, 0.45)},
		{"label": "shoulder_l", "target": Vector3(0.075, 1.55, 0.025), "length": 0.32, "direction": Vector3(0.4, -1.0, 0.0)},
		{"label": "shoulder_r", "target": Vector3(-0.075, 1.55, 0.025), "length": 0.32, "direction": Vector3(-0.4, -1.0, 0.0)}
	]:
		var id: int = _nearest_root(spec.target)
		var basis: Basis = _fitted.frames[id]
		var local_direction: Vector3 = basis.inverse() * spec.direction
		var points: PackedVector3Array = NaturalTexture.generate(spec.length, 0, local_direction, 4200 + id)
		if not expect(_document.replace(id, points), "Author straight texture: " + spec.label):
			return false
		_selected.append(id)
		_labels[id] = spec.label
		print("Fixture ", spec.label, " root=", id, " body-local=", _fitted.positions[id], " length_m=", spec.length, " points=", points.size())
	return true


func _setup_studio() -> bool:
	# Capture script generates 96 guides (stride 8) and clears the brush
	# selection. The lab selects evenly spaced indices for its four-guide sample.
	var stride: int = 8
	var count: int = GuideSet.ROOT_COUNT / stride
	for index: int in 4:
		var id: int = floori(float(index) * count / 4) * stride
		var basis: Basis = _fitted.frames[id]
		var points: PackedVector3Array = NaturalTexture.generate(0.32, 0, basis.inverse() * Vector3.DOWN, id + 31891)
		if not expect(_document.replace(id, points), "Author exact studio guide %d" % id):
			return false
		_selected.append(id)
		_labels[id] = "studio_%d" % id
		var pin: Vector3 = _anchor(id, _appearance.pose_frame()) * points[1]
		var length: float = points[1].distance_to(points[2])
		var colliders: Array[Dictionary] = _fitter.posed(_appearance.pose_frame())
		var depth: float = Colliders.point_penetration(pin, colliders)
		print("Studio id=", id, " pin_depth_mm=", depth*1000.0, " edge_mm=", length*1000.0, " unavoidable_stretch_lower_bound_pct=", maxf(0.0, depth/length-1.0)*100.0)
	return true


func _nearest_root(target: Vector3) -> int:
	var best: float = INF
	var id: int = -1
	for index: int in _fitted.positions.size():
		if _selected.has(index):
			continue
		var distance: float = target.distance_squared_to(_fitted.positions[index])
		if distance < best:
			id = index
			best = distance
	return id


func _anchor(id: int, frame: PoseFrame) -> Transform3D:
	return (frame.skin_transform(&"head") * Transform3D(_fitted.frames[id], _fitted.positions[id])).orthonormalized()


func _matches_rest(frame: PoseFrame) -> bool:
	for id: int in _selected:
		var expected: PackedVector3Array = _anchor(id, frame) * _document.points(id)
		var actual: PackedVector3Array = _dynamics.points(id)
		if actual.size() != expected.size():
			return false
		for i: int in actual.size():
			if actual[i].distance_to(expected[i]) > ROOT_TOLERANCE:
				return false
	return true


func _root_error(frame: PoseFrame) -> float:
	var error: float = 0.0
	for id: int in _selected:
		var current: PackedVector3Array = _dynamics.points(id)
		var rest: PackedVector3Array = _document.points(id)
		for index: int in 2:
			error = maxf(error, current[index].distance_to(_anchor(id, frame) * rest[index]))
	return error


func _advance(dt: float) -> bool:
	var frame: PoseFrame = _appearance.pose_frame(dt)
	return _dynamics.advance(frame, _fitter.posed(frame))


func _check_fixed_step() -> void:
	expect(_advance(DT * 0.5) and _dynamics.last_steps == 0, "Half step accumulated without integration")
	expect(_advance(DT * 0.5) and _dynamics.last_steps == 1, "Two half steps produce exactly one fixed step")
	var dropped_before: float = _dynamics.dropped_seconds
	expect(_advance(0.1) and _dynamics.last_steps == Dynamics.MAX_STEPS, "Large dt limited to fixed-step cap")
	expect(absf(_dynamics.dropped_seconds - dropped_before - (0.1 - DT * Dynamics.MAX_STEPS)) < 0.000001, "Dropped excess time accounted")
	expect(_advance(0.0) and _dynamics.last_steps == 0 and _matches_rest(_appearance.pose_frame()), "Zero dt resets rest pose and clears accumulated time")
	expect(_advance(DT * 0.5) and _dynamics.last_steps == 0, "Reset clears accumulator")
	expect(_advance(0.0), "Reset before pose checks")


func _check_pose_and_world() -> void:
	var head: int = _skeleton.find_bone(&"head")
	var initial_rotation: Quaternion = _skeleton.get_bone_pose_rotation(head)
	var id: int = _selected[0]
	var before: Vector3 = _dynamics.points(id)[0]
	_skeleton.set_bone_pose_rotation(head, initial_rotation * Quaternion(Vector3.UP, deg_to_rad(25.0)))
	_skeleton.force_update_all_bone_transforms()
	expect(_advance(DT), "Head rotation advances simulation")
	var posed: PoseFrame = _appearance.pose_frame()
	expect(_root_error(posed) <= ROOT_TOLERANCE and before.distance_to(_dynamics.points(id)[0]) > 0.001, "Pinned roots follow real rotated skeleton")
	var old_world: Vector3 = _body.global_transform * _dynamics.points(id)[-1]
	_model.position += Vector3(0.04, 0.0, 0.0)
	expect(_advance(DT * 0.5) and _dynamics.last_steps == 0, "Small world translation transports existing state before next step")
	var new_world: Vector3 = _body.global_transform * _dynamics.points(id)[-1]
	expect(old_world.distance_to(new_world) <= ROOT_TOLERANCE, "Unintegrated free tip retains world position on body translation")
	expect(_advance(DT * 0.5) and _root_error(_appearance.pose_frame()) <= ROOT_TOLERANCE, "Next step follows translated attachment")
	_model.position += Vector3(Dynamics.TELEPORT_M + 0.1, 0.0, 0.0)
	expect(_advance(DT) and _dynamics.last_steps == 0 and _matches_rest(_appearance.pose_frame()), "Large body teleport resets rather than stretching guides")
	_model.position = Vector3.ZERO
	_skeleton.set_bone_pose_rotation(head, initial_rotation)
	_skeleton.force_update_all_bone_transforms()
	expect(_advance(0.0) and _matches_rest(_appearance.pose_frame()), "Neutral reset restores authored state")


func _measure_dynamics() -> void:
	var times: Array[float] = []
	var peak: Dictionary = {"max_segment_error_pct": 0.0, "rms_segment_error_pct": 0.0, "max_penetration_m": 0.0, "pinned_exception_max_m": 0.0}
	var final: Dictionary = {}
	var root_error: float = 0.0
	var free_point_peak: float = 0.0
	var iteration_total: int = 0
	var iteration_peak: int = 0
	var capped_total: int = 0
	var guide_metrics: Dictionary = {}
	var initial_tip: Vector3 = _dynamics.points(_selected[0])[-1]
	var head: int = _skeleton.find_bone(&"head")
	var initial_rotation: Quaternion = _skeleton.get_bone_pose_rotation(head)
	var settle_frames: int = FRAME_COUNT if _motion_fixture and _settle_before_motion else 0
	var frame_count: int = FRAME_COUNT + settle_frames
	for index: int in frame_count:
		if _motion_fixture and index >= settle_frames:
			_skeleton.set_bone_pose_rotation(head, initial_rotation * Quaternion(Vector3.UP, sin(float(index - settle_frames + 1) * 2.0 * DT * 2.0) * 0.45))
			_skeleton.force_update_all_bone_transforms()
		var frame: PoseFrame = _appearance.pose_frame(2.0 * DT)
		var colliders: Array[Dictionary] = _fitter.posed(frame)
		if not expect(_dynamics.advance(frame, colliders) and _dynamics.last_steps == 2, "Two fixed substeps frame %d" % index):
			return
		var metric: Dictionary = _dynamics.metrics(colliders)
		if metric.is_empty():
			expect(false, "Finite solver metrics")
			return
		for key: String in peak:
			peak[key] = maxf(peak[key], metric[key])
		root_error = maxf(root_error, _root_error(frame))
		for id: int in _selected:
			var guide: Dictionary = guide_metrics.get(id, {})
			guide_metrics[id] = _measure_guide(id, colliders, guide)
			free_point_peak = maxf(free_point_peak, guide_metrics[id].peak_free_vertex_mm / 1000.0)
		if index >= settle_frames + WARMUP:
			times.append(_dynamics.last_solve_ms)
		final = metric
		iteration_total += _dynamics.last_iterations
		iteration_peak = maxi(iteration_peak, _dynamics.last_iterations)
		capped_total += _dynamics.last_capped_solves
	times.sort()
	print("Dynamics: ", frame_count, " frames, ", times.size(), " timed frames after warmup; ", _selected.size(), " guides, motion=", _motion_fixture, ", settle_frames=", settle_frames, ", 2 substeps/frame; p50/p95/max ms=", _percentile(times, 0.5), "/", _percentile(times, 0.95), "/", times[-1])
	print("Peak metrics: ", peak, " root_error_mm=", root_error * 1000.0, " free_vertex_penetration_mm=", free_point_peak * 1000.0)
	print("Final metrics: ", final)
	print("Iterations: mean per guide/substep=", float(iteration_total)/(frame_count*_selected.size()*2), " max total/frame=", iteration_peak, " capped solves=", capped_total)
	var fully_free_peak: float = 0.0
	for id: int in _selected:
		print("Guide ", _labels[id], " root=", id, ": ", guide_metrics[id])
		fully_free_peak = maxf(fully_free_peak, guide_metrics[id].peak_free_segment_mm)
		if _labels[id].begins_with("shoulder"):
			expect(absf(guide_metrics[id].min_shoulder_clearance_mm) <= PENETRATION_TARGET * 1000.0, "Shoulder fixture actually reaches collision envelope: " + _labels[id])
	expect(root_error <= ROOT_TOLERANCE, "Root error <=0.1 mm throughout")
	expect(initial_tip.distance_to(_dynamics.points(_selected[0])[-1]) > 0.001, "Real body simulation changes free tip position")
	expect(peak.rms_segment_error_pct <= LENGTH_RMS_TARGET, "Peak RMS segment error <=1%")
	expect(peak.max_segment_error_pct <= LENGTH_MAX_TARGET, "Peak maximum segment error <=3%")
	expect(peak.max_penetration_m <= PENETRATION_TARGET, "Peak actionable segment penetration <=2 mm")
	expect(free_point_peak <= PENETRATION_TARGET, "Peak independent free vertex penetration <=2 mm")
	expect(fully_free_peak <= PENETRATION_TARGET * 1000.0, "Peak independent fully free segment penetration <=2 mm")
	expect(final.rms_segment_error_pct <= LENGTH_RMS_TARGET and final.max_segment_error_pct <= LENGTH_MAX_TARGET, "Final segment length within targets")
	expect(final.max_penetration_m <= PENETRATION_TARGET, "Final actionable penetration <=2 mm")
	# Pinned penetration is deliberately reported separately, never counted as
	# a success or used to excuse a free vertex or fully dynamic edge.


func _measure_guide(id: int, colliders: Array[Dictionary], guide: Dictionary) -> Dictionary:
	var points: PackedVector3Array = _dynamics.points(id)
	var rest: PackedVector3Array = _document.points(id)
	if guide.is_empty():
		guide = {"peak_length_pct": 0.0, "peak_segment": -1, "final_length_pct": 0.0, "peak_free_vertex_mm": 0.0, "peak_free_segment_mm": 0.0, "peak_root_adjacent_mm": 0.0, "min_shoulder_clearance_mm": INF, "final_shoulder_clearance_mm": INF}
	guide.final_length_pct = 0.0
	guide.final_shoulder_clearance_mm = INF
	for i: int in range(2, points.size()):
		var depth: float = Colliders.point_penetration(points[i], colliders)
		guide.peak_free_vertex_mm = maxf(guide.peak_free_vertex_mm, depth * 1000.0)
		var ratio: float = absf(points[i].distance_to(points[i - 1]) / rest[i].distance_to(rest[i - 1]) - 1.0) * 100.0
		guide.final_length_pct = maxf(guide.final_length_pct, ratio)
		if ratio > guide.peak_length_pct:
			guide.peak_length_pct = ratio
			guide.peak_segment = i - 1
		var segment_depth: float = Colliders.segment_penetration(points[i - 1], points[i], colliders) * 1000.0
		if i == 2:
			guide.peak_root_adjacent_mm = maxf(guide.peak_root_adjacent_mm, segment_depth)
		else:
			guide.peak_free_segment_mm = maxf(guide.peak_free_segment_mm, segment_depth)
			for collider: Dictionary in colliders:
				if not String(collider.region).begins_with("shoulder"):
					continue
				var closest: PackedVector3Array = Geometry3D.get_closest_points_between_segments(points[i - 1], points[i], collider.a, collider.b)
				var clearance: float = (closest[0].distance_to(closest[1]) - float(collider.radius)) * 1000.0
				guide.final_shoulder_clearance_mm = minf(guide.final_shoulder_clearance_mm, clearance)
	guide.min_shoulder_clearance_mm = minf(guide.min_shoulder_clearance_mm, guide.final_shoulder_clearance_mm)
	return guide


func _percentile(sorted: Array[float], fraction: float) -> float:
	return sorted[clampi(ceili(sorted.size() * fraction) - 1, 0, sorted.size() - 1)]


func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", message)
	return ok


func _finish() -> void:
	if is_instance_valid(_model):
		_model.queue_free()
	print("Human groom dynamics: %d passed, %d failed" % [checks - failures, failures])
	quit(0 if failures == 0 else 1)
