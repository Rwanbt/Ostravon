extends RefCounted
## Small, bounded CPU diagnostic. Persistent rest curves never become simulation
## state. Each solver is in body-local metres; head transform drives the anchors.
const Solver = preload("res://systems/character/groom/simulation/xpbd_guide.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const PoseFrame = preload("res://systems/character/human_pose_frame.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const StaticContact = preload("res://systems/character/groom/simulation/static_surface_contact.gd")
const FIXED_DT: float = 1.0/120.0
const MAX_STEPS: int = 2
const MAX_GUIDES: int = 12
const TELEPORT_M: float = 0.6
const ATTACHMENT_TOLERANCE_M: float = 0.0005
const ATTACHMENT_REACH_MARGIN_M: float = 0.000001
var _solvers: Dictionary[int, Solver] = {}
var _follicles: Dictionary[int, Transform3D] = {}
var _previous_world: Transform3D = Transform3D.IDENTITY
var _previous_head_position: Vector3 = Vector3.ZERO
var _accumulator: float = 0.0
var _initialized: bool = false
var _static_contact: StaticContact
var _posed_mode: bool = false
var _surface_revision: int = -1
var _mesh_state_valid: bool = false
var _posed_ids: Array[int] = []
var _posed_triangles: PackedInt32Array
var _posed_weights: PackedVector3Array
var _posed_anchors: Dictionary[int, Transform3D] = {}
var _parameters: Dictionary = Set.DEFAULT_PARAMETERS.duplicate()
var dropped_seconds: float = 0.0
var last_solve_ms: float = 0.0
var last_steps: int = 0
var last_iterations: int = 0
var last_capped_solves: int = 0
var last_static_queries: Dictionary = {}
var last_refit_ms: float = 0.0
var last_contact_prepare_ms: float = 0.0
var last_root_evaluate_ms: float = 0.0
var last_total_ms: float = 0.0
var _attachment_handles: Dictionary[int,int] = {}
var _attachment_ids: Array[int] = []
var _attachment_attempt: Dictionary = {}
var _attachment_state_valid: bool = false

func configure(document: Set, fitted: Dictionary, selected: Array[int]) -> bool:
	if document == null or selected.is_empty() or selected.size()>MAX_GUIDES or not fitted.has("frames") or not fitted.has("positions"):
		return false
	var next_solvers: Dictionary[int, Solver] = {}
	var next_follicles: Dictionary[int, Transform3D] = {}
	var parameters: Dictionary = document.parameters()
	for id: int in selected:
		if id<0 or id>=fitted.positions.size() or id>=fitted.frames.size() or next_solvers.has(id):
			return false
		var solver := Solver.new()
		if not solver.initialize(document.points(id)):
			return false
		solver.bend_compliance = lerpf(0.00006,0.000001,parameters.stiffness)*parameters.relative_weight
		solver.use_chain_distance = true
		solver.iterations = 8
		solver.adaptive_iteration_limit = 32
		next_solvers[id] = solver
		next_follicles[id] = Transform3D(fitted.frames[id],fitted.positions[id])
	_solvers = next_solvers
	_follicles = next_follicles
	_parameters = parameters
	_attachment_handles.clear()
	_attachment_ids.clear()
	_attachment_attempt.clear()
	_attachment_state_valid = false
	_clear_mesh_mode()
	_initialized = false
	_accumulator = 0.0
	dropped_seconds = 0.0
	return true

func update_parameters(document: Set) -> bool:
	if document == null:
		return false
	_parameters = document.parameters()
	for solver: Solver in _solvers.values():
		solver.bend_compliance = lerpf(0.00006,0.000001,_parameters.stiffness)*_parameters.relative_weight
	return true

func ids() -> Array[int]:
	var result: Array[int] = []
	result.assign(_solvers.keys())
	result.sort()
	return result


## One experimental joint between free control points of selected guides.
## The authored curves must already be gathered at these handles. No target
## position is stored; equal-mass projection follows their moving centroid.
## Invalid requests leave the existing configuration unchanged.
func enable_attachment(handles: Dictionary) -> bool:
	if handles.size()<2 or handles.size()>_solvers.size():
		return false
	var candidate: Dictionary[int,int] = {}
	var authored: Array[Vector3] = []
	for id: Variant in handles:
		if not id is int or not _solvers.has(id):
			return false
		var handle: Variant = handles[id]
		if not handle is int or handle<Solver.PINNED_POINTS or handle>=_solvers[id].rest.size():
			return false
		var anchor: Transform3D = _follicles[id]
		if not anchor.is_finite() or anchor.basis.determinant()<=0.000001:
			return false
		var point: Vector3 = anchor.orthonormalized()*_solvers[id].rest[handle]
		if not point.is_finite():
			return false
		authored.append(point)
		candidate[id] = handle
	if _pair_residual(authored)>ATTACHMENT_TOLERANCE_M:
		return false
	_attachment_handles = candidate
	_attachment_ids.assign(candidate.keys())
	_attachment_ids.sort()
	_attachment_attempt.clear()
	_attachment_state_valid = false
	_initialized = false
	_mesh_state_valid = false
	_accumulator = 0.0
	return true


func disable_attachment() -> void:
	if _attachment_handles.is_empty():
		return
	_attachment_handles.clear()
	_attachment_ids.clear()
	_attachment_attempt.clear()
	_attachment_state_valid = false
	_initialized = false
	_mesh_state_valid = false
	_accumulator = 0.0


func attachment_enabled() -> bool:
	return not _attachment_handles.is_empty()


## Separate from length/collision diagnostics. A failed bounded solve
## reports attempted residual/gates, never claims the rolled-back state
## is a successful coupled step.
func attachment_metrics() -> Dictionary:
	if not attachment_enabled():
		return {}
	var result: Dictionary = _attachment_residual()
	result["valid"] = _attachment_state_valid and _initialized and is_finite(result.max_pair_distance_m) and (_static_contact==null or (_mesh_state_valid and _static_contact.surface.geometry_revision()==_surface_revision))
	result["converged"] = result.valid and result.max_pair_distance_m<=ATTACHMENT_TOLERANCE_M
	result["last_attempt"] = _attachment_attempt.duplicate(true)
	return result


func _attachment_residual() -> Dictionary:
	var points: Array[Vector3] = []
	var center := Vector3.ZERO
	for id: int in _attachment_ids:
		var point: Vector3 = _solvers[id].positions[_attachment_handles[id]]
		if not point.is_finite() or not is_finite(point.length_squared()):
			return {"handles":_attachment_ids.size(),"barycenter":Vector3.INF,"max_residual_m":INF,"rms_residual_m":INF,"max_pair_distance_m":INF,"tolerance_m":ATTACHMENT_TOLERANCE_M}
		points.append(point)
		center += point
	center /= float(points.size())
	var maximum: float = 0.0
	var squared: float = 0.0
	for point: Vector3 in points:
		var distance: float = point.distance_to(center)
		maximum = maxf(maximum,distance)
		squared += distance*distance
	return {"handles":points.size(),"barycenter":center,"max_residual_m":maximum,"rms_residual_m":sqrt(squared/points.size()),"max_pair_distance_m":_pair_residual(points),"tolerance_m":ATTACHMENT_TOLERANCE_M}


static func _pair_residual(points: Array[Vector3]) -> float:
	var maximum: float = 0.0
	for a: int in points.size():
		if not points[a].is_finite():
			return INF
		for b: int in range(a+1,points.size()):
			maximum = maxf(maximum,points[a].distance_to(points[b]))
	return maximum


## Necessary (not sufficient) pairwise reachability of chain endpoint
## shells around their second pinned points. The bounded solve decides
## feasibility with all length and contact constraints.
func _attachment_reachable(frame: PoseFrame) -> bool:
	var pins: Array[Vector3] = []
	var minimums: Array[float] = []
	var maximums: Array[float] = []
	for id: int in _attachment_ids:
		var solver: Solver = _solvers[id]
		var anchor: Transform3D = _anchor(id,frame)
		if not anchor.is_finite() or anchor.basis.determinant()<=0.000001:
			return false
		var pin: Vector3 = anchor*solver.rest[Solver.PINNED_POINTS-1]
		if not pin.is_finite():
			return false
		var reach: float = 0.0
		var longest: float = 0.0
		for i: int in range(Solver.PINNED_POINTS-1,_attachment_handles[id]):
			var length: float = solver.rest[i].distance_to(solver.rest[i+1])
			if not is_finite(length):
				return false
			reach += length
			longest = maxf(longest,length)
		pins.append(pin)
		maximums.append(reach)
		minimums.append(maxf(0.0,2.0*longest-reach))
	for a: int in pins.size():
		for b: int in range(a+1,pins.size()):
			var distance: float = pins[a].distance_to(pins[b])
			if distance>maximums[a]+maximums[b]+ATTACHMENT_REACH_MARGIN_M or minimums[a]>distance+maximums[b]+ATTACHMENT_REACH_MARGIN_M or minimums[b]>distance+maximums[a]+ATTACHMENT_REACH_MARGIN_M:
				return false
	return true


func _attachment_fail(reason: String) -> bool:
	_attachment_attempt = {"converged":false,"reason":reason}
	_attachment_state_valid = false
	_initialized = false
	_mesh_state_valid = false
	return false

## Explicit diagnostic mode. Caller owns the morphology fit; configure again
## after anatomy changes and bind a freshly fitted surface.
func enable_static_surface(surface: Surface) -> bool:
	if _solvers.is_empty() or surface == null or not surface.is_rest_pose():
		return false
	var candidate := StaticContact.new()
	if not candidate.bind(surface):
		return false
	_clear_mesh_mode()
	_static_contact = candidate
	_surface_revision = surface.geometry_revision()
	_initialized = false
	_accumulator = 0.0
	return true

func disable_static_surface() -> void:
	if not _posed_mode:
		_clear_mesh_mode()
		_initialized = false
		_accumulator = 0.0

func static_surface_enabled() -> bool:
	return _static_contact != null and not _posed_mode


## Dedicated mesh must have been fit and prepare_skin called by the caller.
## Full canonical root arrays are indexed by guide ID; only selected roots
## need evaluating each frame. Reject mismatched configured bind geometry.
func enable_posed_surface(surface: Surface, triangles: PackedInt32Array, weights: PackedVector3Array) -> bool:
	if _solvers.is_empty() or surface == null or not surface.is_rest_pose() or weights.size() != Set.ROOT_COUNT or triangles.size() != weights.size()*3:
		return false
	var selected: Array[int] = ids()
	var selected_triangles := PackedInt32Array()
	var selected_weights := PackedVector3Array()
	for id: int in selected:
		selected_triangles.append_array(triangles.slice(id*3,id*3+3))
		selected_weights.append(weights[id])
	var roots: Dictionary = surface.evaluate_roots(selected_triangles, selected_weights)
	if roots.is_empty() or roots.positions.size()!=selected.size() or roots.frames.size()!=selected.size():
		return false
	for index: int in selected.size():
		var anchor := Transform3D(roots.frames[index],roots.positions[index])
		if not anchor.is_equal_approx(_follicles[selected[index]]):
			return false
	var candidate := StaticContact.new()
	if not candidate.bind(surface):
		return false
	_clear_mesh_mode()
	_static_contact = candidate
	_posed_mode = true
	_surface_revision = surface.geometry_revision()
	_posed_ids = selected
	_posed_triangles = selected_triangles
	_posed_weights = selected_weights
	_initialized = false
	_accumulator = 0.0
	return true


func disable_posed_surface() -> void:
	if _posed_mode:
		_clear_mesh_mode()
		_initialized = false
		_accumulator = 0.0


func posed_surface_enabled() -> bool:
	return _static_contact != null and _posed_mode


func _clear_mesh_mode() -> void:
	_static_contact = null
	_posed_mode = false
	_surface_revision = -1
	_mesh_state_valid = false
	_posed_ids.clear()
	_posed_triangles.clear()
	_posed_weights.clear()
	_posed_anchors.clear()
	last_refit_ms = 0.0
	last_contact_prepare_ms = 0.0
	last_root_evaluate_ms = 0.0
	last_total_ms = 0.0


func _prepare_mesh_frame(frame: PoseFrame) -> bool:
	_mesh_state_valid = false
	if _static_contact == null:
		return true
	var surface: Surface = _static_contact.surface
	if surface.geometry_revision() != _surface_revision:
		return false
	if not _posed_mode:
		return surface.is_rest_pose() and _static_pose(frame) and _static_contact.ready()
	# One exact geometry snapshot per caller frame. Both substeps, if any,
	# query that snapshot; no interpolation/continuous-collision claim.
	var started: int = Time.get_ticks_usec()
	var refitted: bool = surface.refit_pose(frame)
	last_refit_ms = float(Time.get_ticks_usec()-started)/1000.0
	_surface_revision = surface.geometry_revision()
	if not refitted:
		return false
	started = Time.get_ticks_usec()
	var ready: bool = surface.prepare_contacts()
	last_contact_prepare_ms = float(Time.get_ticks_usec()-started)/1000.0
	if not ready:
		return false
	started = Time.get_ticks_usec()
	var roots: Dictionary = surface.evaluate_roots(_posed_triangles,_posed_weights)
	if roots.is_empty() or roots.positions.size()!=_posed_ids.size() or roots.frames.size()!=_posed_ids.size():
		return false
	var anchors: Dictionary[int,Transform3D] = {}
	for index: int in _posed_ids.size():
		var anchor := Transform3D(roots.frames[index],roots.positions[index])
		if not anchor.is_finite() or anchor.basis.determinant()<=0.000001:
			return false
		anchors[_posed_ids[index]] = anchor.orthonormalized()
	_posed_anchors = anchors
	last_root_evaluate_ms = float(Time.get_ticks_usec()-started)/1000.0
	return true

static func _static_pose(frame: PoseFrame) -> bool:
	if frame.rest.is_empty() or frame.rest.size() != frame.pose.size():
		return false
	for bone: StringName in frame.rest:
		if not frame.pose.has(bone) or not frame.rest[bone].is_finite() or not frame.pose[bone].is_finite() or not frame.rest[bone].is_equal_approx(frame.pose[bone]):
			return false
	return true

func points(id: int) -> PackedVector3Array:
	if not _solvers.has(id):
		return PackedVector3Array()
	return _solvers[id].positions.duplicate()

static func _valid_frame(frame: PoseFrame) -> bool:
	return frame != null and frame.rest.has(&"head") and frame.pose.has(&"head") and frame.body_world_transform.is_finite() and absf(frame.body_world_transform.basis.determinant())>0.000001 and frame.rest[&"head"].is_finite() and absf(frame.rest[&"head"].basis.determinant())>0.000001 and frame.pose[&"head"].is_finite()

func _anchor(id: int, frame: PoseFrame) -> Transform3D:
	if _posed_mode:
		return _posed_anchors[id]
	var transform: Transform3D = frame.skin_transform(&"head")*_follicles[id]
	return transform.orthonormalized()

func reset(frame: PoseFrame) -> bool:
	var started: int = Time.get_ticks_usec()
	_attachment_state_valid = false
	if not _valid_frame(frame) or _solvers.is_empty():
		return false
	if not _prepare_mesh_frame(frame):
		return false
	var ok: bool = _reset_prepared(frame)
	last_total_ms = float(Time.get_ticks_usec()-started)/1000.0
	return ok


func _reset_prepared(frame: PoseFrame) -> bool:
	if attachment_enabled():
		if not _attachment_reachable(frame):
			return _attachment_fail("unreachable")
		var gathered: Array[Vector3] = []
		for id: int in _attachment_ids:
			gathered.append(_anchor(id,frame)*_solvers[id].rest[_attachment_handles[id]])
		if _pair_residual(gathered)>ATTACHMENT_TOLERANCE_M:
			return _attachment_fail("reset_pose_not_gathered")
		for id: int in _solvers:
			var anchor: Transform3D = _anchor(id,frame)
			if not anchor.is_finite() or anchor.basis.determinant()<=0.000001:
				return _attachment_fail("invalid_anchor")
		_attachment_attempt = {"converged":true,"reason":"authored_reset"}
	for id: int in _solvers:
		if not _solvers[id].reset(_anchor(id,frame)):
			return false
	_previous_world = frame.body_world_transform
	_previous_head_position = frame.pose[&"head"].origin
	_accumulator = 0.0
	last_steps = 0
	last_iterations = 0
	last_capped_solves = 0
	last_solve_ms = 0.0
	last_static_queries = {}
	_initialized = true
	_attachment_state_valid = attachment_enabled()
	_mesh_state_valid = _static_contact != null
	return true

func advance(frame: PoseFrame, colliders: Array[Dictionary]) -> bool:
	var total_started: int = Time.get_ticks_usec()
	_attachment_state_valid = false
	if not _valid_frame(frame) or not is_finite(frame.delta_seconds) or frame.delta_seconds<0.0 or _solvers.is_empty():
		return false
	if _static_contact == null and colliders.is_empty():
		return false
	if _static_contact != null and not colliders.is_empty():
		return false
	if not _prepare_mesh_frame(frame):
		return false
	if attachment_enabled() and not _attachment_reachable(frame):
		return _attachment_fail("unreachable")
	if not _initialized or frame.delta_seconds==0.0:
		var ok: bool = _reset_prepared(frame)
		last_total_ms = float(Time.get_ticks_usec()-total_started)/1000.0
		return ok
	if frame.body_world_transform.origin.distance_to(_previous_world.origin)>TELEPORT_M or frame.pose[&"head"].origin.distance_to(_previous_head_position)>0.3:
		var ok: bool = _reset_prepared(frame)
		last_total_ms = float(Time.get_ticks_usec()-total_started)/1000.0
		return ok
	var started: int = Time.get_ticks_usec()
	var world_delta: Transform3D = frame.body_world_transform.affine_inverse()*_previous_world
	if not world_delta.is_equal_approx(Transform3D.IDENTITY):
		for solver: Solver in _solvers.values():
			if not solver.transform_state(world_delta.orthonormalized()):
				return false
	_previous_world = frame.body_world_transform
	_previous_head_position = frame.pose[&"head"].origin
	_accumulator += frame.delta_seconds
	var maximum: float = FIXED_DT*MAX_STEPS
	if _accumulator>maximum:
		dropped_seconds += _accumulator-maximum
		_accumulator = maximum
	var gravity: Vector3 = frame.body_world_transform.basis.orthonormalized().inverse()*Vector3.DOWN*9.81*_parameters.gravity_scale
	last_steps = 0
	last_iterations = 0
	last_capped_solves = 0
	last_static_queries = {}
	if _static_contact != null:
		last_static_queries = {"nearest":0,"segment":0,"nearest_skipped":0,"segment_skipped":0}
	while _accumulator+0.000000001>=FIXED_DT and last_steps<MAX_STEPS:
		if attachment_enabled():
			if not _step_attached(frame,gravity,colliders):
				last_solve_ms = float(Time.get_ticks_usec()-started)/1000.0
				last_total_ms = float(Time.get_ticks_usec()-total_started)/1000.0
				return false
			_accumulator = maxf(0.0,_accumulator-FIXED_DT)
			last_steps += 1
			continue
		for id: int in _solvers:
			var solver: Solver = _solvers[id]
			var anchor: Transform3D = _anchor(id,frame)
			var stepped: bool = solver.step_static_surface(FIXED_DT,anchor,gravity,_static_contact) if _static_contact != null else solver.step_colliders(FIXED_DT,anchor,gravity,colliders)
			if not stepped:
				return false
			if _static_contact != null:
				last_static_queries.nearest += _static_contact.last_nearest_queries
				last_static_queries.segment += _static_contact.last_segment_queries
				last_static_queries.nearest_skipped += _static_contact.last_nearest_skipped
				last_static_queries.segment_skipped += _static_contact.last_segment_skipped
			last_iterations += _solvers[id].last_iterations
			if _solvers[id].adaptive_iteration_limit > 0 and not _solvers[id].last_converged:
				last_capped_solves += 1
		_accumulator = maxf(0.0,_accumulator-FIXED_DT)
		last_steps += 1
	last_solve_ms = float(Time.get_ticks_usec()-started)/1000.0
	# A fractional caller frame may update the mesh without stepping roots.
	# Do not present stale guide geometry as a qualified posed measurement.
	_mesh_state_valid = _static_contact != null and (not _posed_mode or last_steps>0)
	_attachment_state_valid = attachment_enabled() and last_steps>0
	last_total_ms = float(Time.get_ticks_usec()-total_started)/1000.0
	return true


## Synchronized bounded Gauss-Seidel: joint projection, then ordinary
## per-guide bending/stretch/contact passes. Separate contact certificates
## per guide; never share the mutable substep cache across guides.
func _step_attached(frame: PoseFrame, gravity: Vector3, colliders: Array[Dictionary]) -> bool:
	var states: Dictionary[int,Dictionary] = {}
	var selected: Array[int] = ids()
	var budget: int = 0
	var minimum: int = 0
	for id: int in selected:
		var solver: Solver = _solvers[id]
		var contact: StaticContact
		if _static_contact!=null:
			contact = StaticContact.new()
			contact.use_query_cache = _static_contact.use_query_cache
			if not contact.bind(_static_contact.surface):
				return _reject_attached(states,"contact_bind_failed")
		var state: Dictionary = solver.begin_coupled_step(FIXED_DT,_anchor(id,frame),gravity,colliders,contact)
		if state.is_empty():
			return _reject_attached(states,"invalid_step")
		states[id] = state
		budget = maxi(budget,maxi(solver.iterations,solver.adaptive_iteration_limit))
		minimum = maxi(minimum,solver.iterations)
	var converged: bool = false
	for pass_index: int in budget:
		var center: Vector3 = _attachment_residual().barycenter
		if not center.is_finite():
			return _reject_attached(states,"nonfinite_joint")
		for id: int in _attachment_ids:
			_solvers[id].positions[_attachment_handles[id]] = center
		for id: int in selected:
			var solver: Solver = _solvers[id]
			if not solver.iterate_coupled_step(states[id]):
				return _reject_attached(states,"distance_solve_failed")
			solver.last_iterations = pass_index+1
		if pass_index+1<minimum or ((pass_index+1)%2!=0 and pass_index+1!=budget):
			continue
		converged = _attachment_residual().max_pair_distance_m<=ATTACHMENT_TOLERANCE_M
		for id: int in selected:
			if not _solvers[id].coupled_converged(states[id]):
				converged = false
		if converged:
			break
	_attachment_attempt = _attachment_residual()
	_attachment_attempt["converged"] = converged
	_attachment_attempt["reason"] = "solved" if converged else "iteration_cap"
	for id: int in selected:
		var solver: Solver = _solvers[id]
		solver.last_converged = converged
		last_iterations += solver.last_iterations
		var contact: StaticContact = states[id].contact
		if contact!=null:
			last_static_queries.nearest += contact.last_nearest_queries
			last_static_queries.segment += contact.last_segment_queries
			last_static_queries.nearest_skipped += contact.last_nearest_skipped
			last_static_queries.segment_skipped += contact.last_segment_skipped
	if not converged:
		last_capped_solves += selected.size()
		return _reject_attached(states,"iteration_cap")
	for id: int in selected:
		if not _solvers[id].finish_coupled_step(states[id]):
			return _reject_attached(states,"nonfinite_result")
	return true


func _reject_attached(states: Dictionary[int,Dictionary], reason: String) -> bool:
	# Record attempted errors before rolling back; no unqualified correction
	# is published as a successful step.
	_attachment_attempt = _attachment_residual()
	_attachment_attempt["converged"] = false
	_attachment_attempt["reason"] = reason
	var max_length: float = 0.0
	var rms_squared: float = 0.0
	var count: int = 0
	var depth: float = 0.0
	var crossings: int = 0
	var unknown: int = 0
	var beyond: int = 0
	var no_nearest: int = 0
	var measured_guides: int = 0
	var pinned_depth: float = 0.0
	var unknown_crossings: int = 0
	for id: int in states:
		var solver: Solver = _solvers[id]
		if not solver._valid_state():
			max_length = INF
			depth = INF
			continue
		measured_guides += 1
		for i: int in range(1,solver.rest.size()):
			var error: float = absf(solver.positions[i].distance_to(solver.positions[i-1])/solver.rest[i].distance_to(solver.rest[i-1])-1.0)*100.0
			max_length = maxf(max_length,error)
			rms_squared += error*error
			count += 1
		var contact: StaticContact = states[id].contact
		if contact!=null:
			var measured: Dictionary = contact.measure(solver.positions,Solver.PINNED_POINTS)
			depth = maxf(depth,measured.free_depth_m)
			crossings += measured.free_crossings
			unknown += measured.free_unknown_sign
			beyond += measured.free_beyond_sign_band
			no_nearest += measured.free_no_nearest
			pinned_depth = maxf(pinned_depth,measured.pinned_depth_m)
			unknown_crossings += measured.free_unknown_crossings
		else:
			var measured: Dictionary = solver.penetration_metrics(states[id].colliders)
			depth = maxf(depth,measured.max_penetration_m)
			pinned_depth = maxf(pinned_depth,measured.pinned_exception_max_m)
	_attachment_attempt.merge({"measurements_complete":measured_guides==_solvers.size(),"measured_guides":measured_guides,"max_segment_error_pct":max_length,"rms_segment_error_pct":sqrt(rms_squared/maxi(1,count)),"free_depth_m":depth,"pinned_depth_m":pinned_depth,"free_crossings":crossings,"free_unknown_sign":unknown,"free_beyond_sign_band":beyond,"free_no_nearest":no_nearest,"free_unknown_crossings":unknown_crossings})
	for id: int in states:
		_solvers[id].rollback_coupled_step(states[id])
	_initialized = false
	_attachment_state_valid = false
	_mesh_state_valid = false
	return false


func metrics(colliders: Array[Dictionary]) -> Dictionary:
	if _static_contact != null or (attachment_enabled() and not _attachment_state_valid):
		return {}
	var max_segment: float = 0.0
	var sum_squared: float = 0.0
	var count: int = 0
	var penetration: float = 0.0
	var pinned: float = 0.0
	for solver: Solver in _solvers.values():
		var contact: Dictionary = solver.penetration_metrics(colliders)
		if not contact.valid:
			return {}
		penetration = maxf(penetration,contact.max_penetration_m)
		pinned = maxf(pinned,contact.pinned_exception_max_m)
		for index: int in range(1,solver.rest.size()):
			var ratio: float = absf(solver.positions[index].distance_to(solver.positions[index-1])/solver.rest[index].distance_to(solver.rest[index-1])-1.0)*100.0
			max_segment = maxf(max_segment,ratio)
			sum_squared += ratio*ratio
			count += 1
	return {"guides":_solvers.size(),"max_segment_error_pct":max_segment,"rms_segment_error_pct":sqrt(sum_squared/maxi(1,count)),"max_penetration_m":penetration,"pinned_exception_max_m":pinned,"solve_ms":last_solve_ms,"dropped_seconds":dropped_seconds,"iterations":last_iterations,"capped_solves":last_capped_solves}


## Surface-only measurements; no global inside/outside or capsule clearance.
func static_surface_metrics() -> Dictionary:
	if not static_surface_enabled():
		return {}
	return _mesh_metrics()


func posed_surface_metrics() -> Dictionary:
	if not posed_surface_enabled():
		return {}
	var result: Dictionary = _mesh_metrics()
	if result.is_empty():
		return result
	result.merge({"refit_ms":last_refit_ms,"contact_prepare_ms":last_contact_prepare_ms,"root_evaluate_ms":last_root_evaluate_ms,"total_ms":last_total_ms})
	return result


func _mesh_metrics() -> Dictionary:
	if _static_contact == null or not _initialized or not _mesh_state_valid or (attachment_enabled() and not _attachment_state_valid) or _static_contact.surface.geometry_revision()!=_surface_revision or not _static_contact.ready():
		return {}
	var result: Dictionary = {}
	var maximum: float = 0.0
	var squared: float = 0.0
	var count: int = 0
	for solver: Solver in _solvers.values():
		var contact: Dictionary = _static_contact.measure(solver.positions, Solver.PINNED_POINTS)
		if not contact.valid:
			return {}
		for key: String in contact:
			if key == "valid":
				continue
			if key.ends_with("_depth_m"):
				result[key] = maxf(result.get(key, 0.0), contact[key])
			else:
				result[key] = int(result.get(key, 0)) + int(contact[key])
		for index: int in range(1,solver.rest.size()):
			var ratio: float = absf(solver.positions[index].distance_to(solver.positions[index-1])/solver.rest[index].distance_to(solver.rest[index-1])-1.0)*100.0
			maximum = maxf(maximum, ratio)
			squared += ratio * ratio
			count += 1
	result.merge({"valid":true,"guides":_solvers.size(),"max_segment_error_pct":maximum,"rms_segment_error_pct":sqrt(squared/maxi(1,count)),"solve_ms":last_solve_ms,"dropped_seconds":dropped_seconds,"iterations":last_iterations,"capped_solves":last_capped_solves})
	return result
