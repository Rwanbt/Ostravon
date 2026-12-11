extends SceneTree
## Experimental single joint reference on authored gathered curves.
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Dynamics = preload("res://systems/character/groom/simulation/guide_dynamics.gd")
const Solver = preload("res://systems/character/groom/simulation/xpbd_guide.gd")
const PoseFrame = preload("res://systems/character/human_pose_frame.gd")
const HANDLE: int = 4
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition


func _run() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	if not expect(appearance.bind_model(model) and appearance.apply(dna),"Canonical model"):
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var roots := Roots.new()
	if not expect(roots.load_canonical(body.mesh),"Canonical roots"):
		quit(1)
		return
	var fitted: Dictionary = roots.evaluate(body)
	var selected: Array[int] = _choose_roots(fitted)
	if not expect(selected.size()==2,"Nearby distinct crown roots"):
		quit(1)
		return
	var document: Set = _gathered_document(fitted,selected)
	if not expect(document.count()==2,"Authored gathered curves"):
		quit(1)
		return
	var saved: String = document.encode()
	var handles: Dictionary = {selected[0]:HANDLE,selected[1]:HANDLE}
	print("Attachment fixture ids=",selected," root_distance_mm=",fitted.positions[selected[0]].distance_to(fitted.positions[selected[1]])*1000.0)
	var static_surface := Surface.new()
	if not expect(static_surface.fit(body) and static_surface.prepare_contacts(),"Actual static mesh"):
		quit(1)
		return
	_check_validation(appearance,document,fitted,selected,handles)
	_run_static(appearance,document,fitted,selected,handles,static_surface)
	_run_posed(appearance,document,fitted,selected,handles,body,roots)
	_check_three_handles()
	expect(document.encode()==saved,"Authored gathered document unchanged")
	model.queue_free()
	await process_frame
	print("Human groom attachment: %d passed, %d failed" % [checks-failures,failures])
	quit(0 if failures==0 else 1)


static func _choose_roots(fitted: Dictionary) -> Array[int]:
	var a: int = 0
	for i: int in fitted.positions.size():
		if fitted.positions[i].y>fitted.positions[a].y:
			a = i
	var b: int = -1
	var best: float = INF
	for i: int in fitted.positions.size():
		var distance: float = fitted.positions[a].distance_to(fitted.positions[i])
		if distance<0.005 or distance>0.015 or fitted.normals[a].dot(fitted.normals[i])<0.95:
			continue
		var score: float = absf(distance-0.009)
		if score<best:
			best = score
			b = i
	var selected: Array[int] = []
	if b>=0:
		selected.assign([a,b])
	return selected


static func _gathered_document(fitted: Dictionary, selected: Array[int]) -> Set:
	var document := Set.new()
	var center: Vector3 = (fitted.positions[selected[0]]+fitted.positions[selected[1]])*0.5
	var outward: Vector3 = (fitted.normals[selected[0]]+fitted.normals[selected[1]]).normalized()
	var side: Vector3 = (fitted.positions[selected[1]]-fitted.positions[selected[0]]).normalized()
	var joint: Vector3 = center+outward*0.018
	for index: int in selected.size():
		var id: int = selected[index]
		var anchor := Transform3D(fitted.frames[id],fitted.positions[id])
		var pin: Vector3 = anchor*Vector3(0,0.003,0)
		var sign: float = -1.0 if index==0 else 1.0
		var world := PackedVector3Array([anchor.origin,pin,pin+outward*0.006+side*sign*0.003,joint+side*sign*0.004-outward*0.003,joint,joint+outward*0.006+side*sign*0.002,joint+outward*0.011+side*sign*0.003])
		var local: PackedVector3Array = anchor.affine_inverse()*world
		local[0] = Vector3.ZERO
		local[1] = Vector3(0,0.003,0)
		document.replace(id,local)
	return document


func _check_validation(appearance: RefCounted, document: Set, fitted: Dictionary, selected: Array[int], handles: Dictionary) -> void:
	var dynamics := Dynamics.new()
	expect(dynamics.configure(document,fitted,selected),"Validation configure")
	expect(not dynamics.attachment_enabled() and dynamics.attachment_metrics().is_empty(),"Attachment opt-in")
	expect(not dynamics.enable_attachment({selected[0]:HANDLE}),"Single guide rejected")
	expect(not dynamics.enable_attachment({selected[0]:1,selected[1]:HANDLE}),"Pinned handle rejected")
	expect(not dynamics.enable_attachment({selected[0]:64,selected[1]:HANDLE}),"Out-of-range handle rejected")
	expect(not dynamics.enable_attachment({selected[0]:NAN,selected[1]:HANDLE}),"Nonfinite index rejected")
	expect(not dynamics.enable_attachment({selected[0]:4.0,selected[1]:HANDLE}),"Noninteger index rejected")
	expect(not dynamics.enable_attachment({selected[0]:HANDLE,999:HANDLE}),"Unselected guide rejected")
	expect(not dynamics.enable_attachment({selected[0]:2,selected[1]:HANDLE}),"Ungathered authored handles rejected")
	var saved_anchor: Transform3D = dynamics._follicles[selected[0]]
	var nonfinite_anchor: Transform3D = saved_anchor
	nonfinite_anchor.origin = Vector3.INF
	dynamics._follicles[selected[0]] = nonfinite_anchor
	expect(not dynamics.enable_attachment(handles),"Nonfinite authored anchor rejected")
	dynamics._follicles[selected[0]] = saved_anchor
	expect(dynamics.enable_attachment(handles),"Gathered handles accepted")
	expect(not dynamics.enable_attachment({selected[0]:1,selected[1]:HANDLE}) and dynamics.attachment_enabled(),"Invalid request preserves attachment")
	expect(dynamics.reset(appearance.pose_frame()),"Gathered reset")
	var original: PackedVector3Array = dynamics.points(selected[0])
	# Fault injection: separate the configured anchor beyond both chain reaches.
	# This is a geometric rejection test, not an actual animation fixture.
	var anchor: Transform3D = dynamics._follicles[selected[1]]
	anchor.origin += Vector3.RIGHT
	dynamics._follicles[selected[1]] = anchor
	var clear_colliders: Array[Dictionary] = [{"a":Vector3(10,10,10),"b":Vector3(10,10,10),"radius":0.01}]
	expect(not dynamics.advance(appearance.pose_frame(Dynamics.FIXED_DT),clear_colliders),"Unreachable joint rejected before solve")
	expect(dynamics.points(selected[0])==original and not dynamics.attachment_metrics().valid and dynamics.attachment_metrics().last_attempt.reason=="unreachable","Unreachable failure leaves state and reason")
	expect(dynamics.configure(document,fitted,selected) and not dynamics.attachment_enabled(),"Reconfigure clears opt-in")
	expect(dynamics.enable_attachment(handles) and dynamics.reset(appearance.pose_frame()),"Reset for collision conflict")
	var before_a: PackedVector3Array = dynamics.points(selected[0])
	var before_b: PackedVector3Array = dynamics.points(selected[1])
	var obstacle: Array[Dictionary] = [{"a":fitted.positions[selected[0]],"b":fitted.positions[selected[0]],"radius":0.2}]
	expect(not dynamics.advance(appearance.pose_frame(Dynamics.FIXED_DT),obstacle),"Impossible collision conflict rejected by bounded solve")
	var metrics: Dictionary = dynamics.attachment_metrics()
	expect(not metrics.valid and not metrics.converged and metrics.last_attempt.reason=="iteration_cap","Failed solve explicitly invalid")
	expect(metrics.last_attempt.has("max_segment_error_pct") and metrics.last_attempt.has("free_depth_m") and metrics.last_attempt.has("max_pair_distance_m"),"Failed attempt exposes independent error metrics")
	expect(metrics.last_attempt.measurements_complete,"Failed attempt measured every selected guide")
	expect(dynamics.points(selected[0])==before_a and dynamics.points(selected[1])==before_b,"Failed substep restores both guide states")
	expect(dynamics.metrics(obstacle).is_empty(),"No valid collision report on rejected step")
	print("Impossible joint attempt ",metrics.last_attempt)
	dynamics.disable_attachment()
	expect(not dynamics.attachment_enabled() and dynamics.attachment_metrics().is_empty(),"Disable clears joint state")


func _check_three_handles() -> void:
	var document := Set.new()
	var positions := PackedVector3Array([Vector3(-0.009,0,0),Vector3(0.009,0,0),Vector3(0,0,0.009)])
	var frames: Array[Basis] = [Basis.IDENTITY,Basis.IDENTITY,Basis.IDENTITY]
	var fitted: Dictionary = {"positions":positions,"frames":frames}
	var selected: Array[int] = [2,0,1]
	var joint := Vector3(0,0.017,0)
	for id: int in selected:
		var local_joint: Vector3 = joint-positions[id]
		var local_mid: Vector3 = local_joint*0.5+Vector3(0,0,-0.002)
		expect(document.replace(id,PackedVector3Array([Vector3.ZERO,Vector3.UP*0.003,local_mid,local_joint,local_joint+Vector3.UP*0.008])),"Three-handle authored guide")
	var dynamics := Dynamics.new()
	var control := Dynamics.new()
	var frame := PoseFrame.new()
	frame.rest[&"head"] = Transform3D.IDENTITY
	frame.pose[&"head"] = Transform3D.IDENTITY
	if not expect(dynamics.configure(document,fitted,selected) and dynamics.enable_attachment({2:3,0:3,1:3}) and dynamics.reset(frame),"Three-way gathered joint"):
		return
	if not expect(control.configure(document,fitted,selected) and control.enable_attachment({0:3,1:3,2:3}) and control.reset(frame),"Reordered attachment"):
		return
	var colliders: Array[Dictionary] = [{"a":Vector3(10,10,10),"b":Vector3(10,10,10),"radius":0.01}]
	frame.delta_seconds = Dynamics.FIXED_DT*0.5
	expect(dynamics.advance(frame,colliders) and control.advance(frame,colliders) and not dynamics.attachment_metrics().valid,"Fractional frame not presented as qualified substep")
	expect(dynamics.metrics(colliders).is_empty(),"Unstepped joint has no qualified collision metrics")
	for i: int in 20:
		frame.delta_seconds = Dynamics.FIXED_DT
		if not expect(dynamics.advance(frame,colliders) and control.advance(frame,colliders),"Three-way bounded solve"):
			print("Three-way failure ",dynamics.attachment_metrics())
			return
		var joint_metrics: Dictionary = dynamics.attachment_metrics()
		var geometry: Dictionary = dynamics.metrics(colliders)
		expect(joint_metrics.valid and joint_metrics.converged and joint_metrics.handles==3,"Three-way residual qualified")
		expect(geometry.max_segment_error_pct<=Solver.ADAPTIVE_LENGTH_MAX*100.0 and geometry.rms_segment_error_pct<=Solver.ADAPTIVE_LENGTH_RMS*100.0 and geometry.max_penetration_m<=Solver.ADAPTIVE_CONTACT_M,"Three-way length/contact gates")
		for id: int in selected:
			expect(dynamics.points(id)==control.points(id),"Handle insertion order independent")


func _run_static(appearance: RefCounted, document: Set, fitted: Dictionary, selected: Array[int], handles: Dictionary, surface: Surface) -> void:
	var dynamics := Dynamics.new()
	var control := Dynamics.new()
	if not expect(dynamics.configure(document,fitted,selected) and dynamics.enable_attachment(handles) and dynamics.enable_static_surface(surface) and dynamics.reset(appearance.pose_frame()),"Attached static exact surface"):
		return
	if not expect(control.configure(document,fitted,selected) and control.enable_static_surface(surface) and control.reset(appearance.pose_frame()),"Independent unbound control"):
		return
	var initial_center: Vector3 = dynamics.attachment_metrics().barycenter
	var peak: Dictionary = _peak()
	var times: Array[float] = []
	var control_max: float = 0.0
	var movement: float = 0.0
	for i: int in 60:
		var frame = appearance.pose_frame(Dynamics.FIXED_DT)
		if not expect(dynamics.advance(frame,[]),"Attached static substep "+str(i)):
			print("Static failure ",dynamics.attachment_metrics())
			return
		if not expect(control.advance(frame,[]),"Unbound static control "+str(i)):
			return
		var joint: Dictionary = dynamics.attachment_metrics()
		var actual: Dictionary = dynamics.static_surface_metrics()
		if not expect(not actual.is_empty() and joint.valid and joint.converged,"Static qualified metrics"):
			return
		_accumulate(peak,actual,joint)
		control_max = maxf(control_max,control.points(selected[0])[HANDLE].distance_to(control.points(selected[1])[HANDLE]))
		movement = maxf(movement,joint.barycenter.distance_to(initial_center))
		times.append(dynamics.last_solve_ms)
		_check_pins(dynamics,document,fitted,selected,frame)
	expect(movement>0.0001,"Gravity moves joint barycenter; no fixed world pin")
	_check_peak(peak,"static")
	expect(control_max>0.0005,"Unattached handles separate under dynamics")
	print("Static attached peak=",peak," centroid_motion_mm=",movement*1000.0," control_separation_mm=",control_max*1000.0," solve_ms p50/p95=",_percentiles(times))


func _run_posed(appearance: RefCounted, document: Set, fitted: Dictionary, selected: Array[int], handles: Dictionary, body: MeshInstance3D, roots: RefCounted) -> void:
	var surface := Surface.new()
	var initial_frame = appearance.pose_frame()
	if not expect(surface.fit(body) and surface.prepare_skin(body,initial_frame),"Dedicated posed surface"):
		return
	var dynamics := Dynamics.new()
	if not expect(dynamics.configure(document,fitted,selected) and dynamics.enable_attachment(handles) and dynamics.enable_posed_surface(surface,roots.triangles,roots.weights) and dynamics.reset(initial_frame),"Attached posed reset"):
		return
	var skeleton: Skeleton3D = appearance.adaptive_rig.skeleton
	var head: int = skeleton.find_bone(&"head")
	var initial_rotation: Quaternion = skeleton.get_bone_pose_rotation(head)
	var initial_center: Vector3 = dynamics.attachment_metrics().barycenter
	var initial_root: Vector3 = dynamics.points(selected[0])[0]
	var peak: Dictionary = _peak()
	var root_motion: float = 0.0
	var motion: float = 0.0
	var times: Array[float] = []
	for i: int in 18:
		var angle: float = sin(float(i+1)*TAU/36.0)*0.25
		skeleton.set_bone_pose_rotation(head,initial_rotation*Quaternion(Vector3.UP,angle))
		skeleton.force_update_all_bone_transforms()
		var frame = appearance.pose_frame(Dynamics.FIXED_DT)
		if not expect(dynamics.advance(frame,[]),"Attached posed substep "+str(i)):
			print("Posed failure ",dynamics.attachment_metrics())
			break
		var joint: Dictionary = dynamics.attachment_metrics()
		var actual: Dictionary = dynamics.posed_surface_metrics()
		if not expect(not actual.is_empty() and joint.valid and joint.converged,"Posed qualified metrics"):
			break
		_accumulate(peak,actual,joint)
		var evaluated: Dictionary = surface.evaluate_roots(roots.triangles,roots.weights)
		for id: int in selected:
			var anchor := Transform3D(evaluated.frames[id],evaluated.positions[id])
			var points: PackedVector3Array = dynamics.points(id)
			var rest: PackedVector3Array = document.points(id)
			expect(points[0].distance_to(anchor*rest[0])<=0.000001 and points[1].distance_to(anchor*rest[1])<=0.000001,"Exact skinned root pins")
		root_motion = maxf(root_motion,dynamics.points(selected[0])[0].distance_to(initial_root))
		motion = maxf(motion,joint.barycenter.distance_to(initial_center))
		times.append(dynamics.last_total_ms)
	skeleton.set_bone_pose_rotation(head,initial_rotation)
	skeleton.force_update_all_bone_transforms()
	expect(times.size()==18 and root_motion>0.001 and motion>0.001,"Joint and roots move with actual head pose")
	_check_peak(peak,"posed")
	print("Posed attached peak=",peak," centroid_motion_mm=",motion*1000.0," root_motion_mm=",root_motion*1000.0," total_ms p50/p95=",_percentiles(times))


func _check_pins(dynamics: RefCounted, document: Set, fitted: Dictionary, selected: Array[int], frame: RefCounted) -> void:
	for id: int in selected:
		var anchor: Transform3D = (frame.skin_transform(&"head")*Transform3D(fitted.frames[id],fitted.positions[id])).orthonormalized()
		var points: PackedVector3Array = dynamics.points(id)
		var rest: PackedVector3Array = document.points(id)
		expect(points[0].distance_to(anchor*rest[0])<=0.000001 and points[1].distance_to(anchor*rest[1])<=0.000001,"Exact static root pins")


static func _peak() -> Dictionary:
	return {"max_pair_distance_m":0.0,"max_residual_m":0.0,"rms_residual_m":0.0,"max_segment_error_pct":0.0,"rms_segment_error_pct":0.0,"free_depth_m":0.0,"free_crossings":0,"free_unknown_sign":0,"free_beyond_sign_band":0,"free_no_nearest":0,"free_unknown_crossings":0,"pinned_depth_m":0.0,"capped_solves":0}


static func _accumulate(peak: Dictionary, actual: Dictionary, joint: Dictionary) -> void:
	for key: String in peak:
		if joint.has(key):
			peak[key] = maxf(peak[key],joint[key])
		else:
			peak[key] = maxf(peak[key],actual[key])


func _check_peak(peak: Dictionary, label: String) -> void:
	expect(peak.max_pair_distance_m<=Dynamics.ATTACHMENT_TOLERANCE_M,label+" joint residual gate")
	expect(peak.max_segment_error_pct<=Solver.ADAPTIVE_LENGTH_MAX*100.0 and peak.rms_segment_error_pct<=Solver.ADAPTIVE_LENGTH_RMS*100.0,label+" existing length gates")
	expect(peak.free_depth_m<=Solver.ADAPTIVE_CONTACT_M and peak.free_crossings==0,label+" existing local contact gates")
	expect(peak.free_unknown_sign==0 and peak.free_unknown_crossings==0,label+" no ambiguous local contacts")
	expect(peak.capped_solves==0,label+" no rejected capped solves")


static func _percentiles(values: Array[float]) -> Vector2:
	if values.is_empty():
		return Vector2.INF
	values.sort()
	return Vector2(values[values.size()/2],values[floori(values.size()*0.95)])
