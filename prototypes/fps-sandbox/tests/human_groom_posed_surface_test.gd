extends SceneTree

const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const PoseFrame = preload("res://systems/character/human_pose_frame.gd")
const OFFSETS: Array[float] = [0.002,0.005,0.010,-0.002,-0.005,-0.010]
const CONTACT_STRIDE: int = 8
const ORACLE_STRIDE: int = 64
var checks: int = 0
var failures: int = 0
var _reference_script: GDScript
var _refresh_times: Array[float] = []
var _reference_refresh_times: Array[float] = []
var _cold_times: Array[float] = []
var _reference_cold_times: Array[float] = []
var _batch_times: Array[float] = []
var _reference_batch_times: Array[float] = []


func _initialize() -> void:
	_run.call_deferred()


func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)


func _run() -> void:
	# Optional immutable pre-change source snapshot for side-by-side exact
	# regression and timing. No extra production surface implementation.
	# Before changing body_pick_surface.gd, archive its source outside res://.
	# From fps-sandbox: GROOM_EAGER_REFERENCE=/absolute/path/to/archived.gd
	# godot --headless --path . --script res://tests/human_groom_posed_surface_test.gd
	# Without the flag, all ordinary independent geometry gates still run.
	var reference_path: String = OS.get_environment("GROOM_EAGER_REFERENCE")
	if not reference_path.is_empty():
		_reference_script = GDScript.new()
		_reference_script.source_code = FileAccess.get_file_as_string(reference_path)
		if _reference_script.source_code.is_empty() or _reference_script.reload()!=OK:
			printerr("Cannot load requested eager reference: ",reference_path)
			quit(1)
			return
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	if not appearance.bind_model(model) or not appearance.apply(dna):
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var skeleton: Skeleton3D = appearance.adaptive_rig.skeleton
	var roots := Roots.new()
	if not roots.load_canonical(body.mesh):
		quit(1)
		return
	var surface := Surface.new()
	for morphs: Dictionary in [{},{"height":-0.8,"head_width":0.6},{"height":0.8,"head_height":-0.45,"weight":0.45},{"gender":-0.7,"head_width":-0.6}]:
		dna = DNA.new()
		for key: String in morphs:
			expect(dna.set_morph(key,morphs[key]),"Valid fixture morph")
		expect(appearance.apply_anatomy(dna),"Apply morphology")
		_measure_morph(str(morphs),appearance,body,skeleton,surface,roots)
	var frame: PoseFrame = appearance.pose_frame()
	frame.rest[&"head"] = Transform3D.IDENTITY
	var revision: int = surface.geometry_revision()
	expect(not surface.refit_pose(frame),"Reject changed fitted rest")
	expect(surface.geometry_revision()>revision and not surface.is_rest_pose(),"Invalidation advances revision")
	expect(surface.surface_vertices().is_empty(),"Failed pose hides stale geometry")
	expect(surface.nearest_contact(Vector3(0,1.6,0.04)).is_empty(),"Failed pose hides stale contacts")
	expect(surface.occluded(Vector3.ZERO,Vector3.UP),"Failed pose occlusion fails closed")
	expect(surface.refit_pose(appearance.pose_frame()),"Recover with valid frame")
	expect(surface.reset_pose(),"Reset after recovery")
	var head_index: int = body.find_blend_shape_by_name("head_width_max")
	var old_value: float = body.get_blend_shape_value(head_index)
	body.set_blend_shape_value(head_index,0.12)
	expect(not surface.refit_pose(appearance.pose_frame()),"Reject changed mesh morphology even when rest unchanged")
	expect(not surface.reset_pose(),"Reject stale static morph on reset")
	body.set_blend_shape_value(head_index,old_value)
	expect(surface.refit_pose(appearance.pose_frame()),"Recover after restoring morph")
	model.queue_free()
	await process_frame
	if _reference_script!=null:
		print("Contact refresh comparison ms p50/p95/max lazy=",_percentiles(_refresh_times)," eager=",_percentiles(_reference_refresh_times)," first_query_us lazy=",_percentiles(_cold_times)," eager=",_percentiles(_reference_cold_times)," batch_ms lazy=",_percentiles(_batch_times)," eager=",_percentiles(_reference_batch_times))
	print("Human groom posed surface: %d passed, %d failed" % [checks-failures,failures])
	quit(0 if failures==0 else 1)


func _measure_morph(label: String, appearance: RefCounted, body: MeshInstance3D, skeleton: Skeleton3D, surface: RefCounted, roots: RefCounted) -> void:
	skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()
	var started: int = Time.get_ticks_usec()
	var revision: int = surface.geometry_revision()
	var fitted: bool = surface.fit(body)
	var fit_ms: float = (Time.get_ticks_usec()-started)/1000.0
	expect(fitted,"Static BVH fit "+label)
	if not fitted:
		return
	expect(surface.is_rest_pose() and surface.geometry_revision()>revision,"Fit enters static mode and advances revision")
	started = Time.get_ticks_usec()
	var prepared: bool = surface.prepare_skin(body,appearance.pose_frame())
	var skin_ms: float = (Time.get_ticks_usec()-started)/1000.0
	expect(prepared,"Actual skin bind validation "+label)
	if not prepared:
		return
	started = Time.get_ticks_usec()
	expect(surface.prepare_contacts(),"Warm up static contact topology")
	var warm_ms: float = (Time.get_ticks_usec()-started)/1000.0
	var rest_vertices: PackedVector3Array = surface.surface_vertices()
	var rest_roots: Dictionary = roots.evaluate(body)
	var indices: PackedInt32Array = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var morphed: PackedVector3Array = _morphed_vertices(body)
	var node_count: int = surface._nodes.size()
	var topology: Dictionary = surface.contact_topology()
	var reference: RefCounted
	if _reference_script!=null:
		reference = _reference_script.new()
		if not reference.fit(body) or not reference.prepare_skin(body,appearance.pose_frame()) or not reference.prepare_contacts():
			expect(false,"Reference fixture setup")
			return
	print("Posed surface morphology ",label," vertices=",rest_vertices.size()," triangles=",indices.size()/3," nodes=",node_count," fit_ms=",fit_ms," skin_prepare_ms=",skin_ms," static_contacts_ms=",warm_ms," topology=",topology)
	for yaw: float in [0.0,35.0,-60.0]:
		_set_pose(skeleton,yaw)
		var frame: PoseFrame = appearance.pose_frame(1.0/60.0)
		var tag: String = label+" yaw="+str(yaw)
		_measure_pose(tag,yaw,body,skeleton,frame,surface,roots,rest_roots,morphed,indices,node_count,reference)
	# Exercise body-world transform independence with the same local pose.
	var model: Node3D = body.get_parent_node_3d()
	var previous: Transform3D = model.transform
	var before: PackedVector3Array = surface.surface_vertices()
	model.position += Vector3(3.0,1.0,-2.0)
	model.rotate_y(0.3)
	skeleton.force_update_all_bone_transforms()
	expect(surface.refit_pose(appearance.pose_frame()),"Refit after body world motion")
	var translated: PackedVector3Array = surface.surface_vertices()
	expect(_maximum_difference(before,translated)<0.00001,"Body-local geometry independent of world movement")
	model.transform = previous
	skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()
	revision = surface.geometry_revision()
	expect(surface.reset_pose(),"Reset to static morph")
	expect(surface.is_rest_pose() and surface.geometry_revision()>revision,"Reset restores static mode and advances revision")
	expect(surface.surface_vertices()==rest_vertices,"Reset exact static vertices")
	expect(surface.evaluate_roots(roots.triangles,roots.weights).positions==rest_roots.positions,"Reset exact static roots")


func _set_pose(skeleton: Skeleton3D, yaw: float) -> void:
	skeleton.reset_bone_poses()
	if not is_zero_approx(yaw):
		# Choose the local head axis corresponding to body Y in the bind pose.
		var head: int = skeleton.find_bone(&"head")
		var axis: Vector3 = skeleton.get_bone_global_rest(head).basis.inverse()*Vector3.UP
		skeleton.set_bone_pose_rotation(head,skeleton.get_bone_pose_rotation(head)*Quaternion(axis.normalized(),deg_to_rad(yaw)))
		var neck: int = skeleton.find_bone(&"neck_01")
		skeleton.set_bone_pose_rotation(neck,skeleton.get_bone_pose_rotation(neck)*Quaternion(Vector3.RIGHT,deg_to_rad(12.0)))
		var arm: int = skeleton.find_bone(&"upperarm_l")
		skeleton.set_bone_pose_rotation(arm,skeleton.get_bone_pose_rotation(arm)*Quaternion(Vector3.RIGHT,deg_to_rad(25.0)))
	skeleton.force_update_all_bone_transforms()


func _measure_pose(tag: String, yaw: float, body: MeshInstance3D, skeleton: Skeleton3D, frame: PoseFrame, surface: RefCounted, roots: RefCounted, rest_roots: Dictionary, morphed: PackedVector3Array, indices: PackedInt32Array, node_count: int, reference: RefCounted) -> void:
	var revision: int = surface.geometry_revision()
	var started: int = Time.get_ticks_usec()
	var refitted: bool = surface.refit_pose(frame)
	var refit_ms: float = (Time.get_ticks_usec()-started)/1000.0
	expect(refitted,"Pose refit "+tag)
	if not refitted:
		return
	expect(not surface.is_rest_pose() and surface.geometry_revision()>revision,"Refit enters skinned mode and advances revision")
	revision = surface.geometry_revision()
	expect(surface._nodes.size()==node_count,"BVH topology retained "+tag)
	var posed: PackedVector3Array = surface.surface_vertices()
	started = Time.get_ticks_usec()
	var expected: PackedVector3Array = _independent_skin(body,skeleton,morphed)
	var oracle_skin_ms: float = (Time.get_ticks_usec()-started)/1000.0
	var maximum: float = _maximum_difference(posed,expected)
	expect(maximum<0.00001,"All skinned vertices match actual inverse-bind formula "+tag)
	started = Time.get_ticks_usec()
	expect(surface.prepare_contacts(),"Refresh posed geometric normals "+tag)
	expect(surface.geometry_revision()==revision,"Contact warmup does not change geometry revision")
	var contacts_ms: float = (Time.get_ticks_usec()-started)/1000.0
	var actual_roots: Dictionary = surface.evaluate_roots(roots.triangles,roots.weights)
	expect(not actual_roots.is_empty(),"Exact posed roots available "+tag)
	if actual_roots.is_empty():
		return
	var root_error: float = 0.0
	var root_normal_error: float = 0.0
	var rigid_error: float = 0.0
	var movement: float = 0.0
	var head_transform: Transform3D = frame.skin_transform(&"head")
	for i: int in roots.weights.size():
		var a: Vector3 = expected[roots.triangles[i*3]]
		var b: Vector3 = expected[roots.triangles[i*3+1]]
		var c: Vector3 = expected[roots.triangles[i*3+2]]
		var w: Vector3 = roots.weights[i]
		var point: Vector3 = a*w.x+b*w.y+c*w.z
		var normal: Vector3 = (c-a).cross(b-a).normalized()
		root_error = maxf(root_error,point.distance_to(actual_roots.positions[i]))
		root_normal_error = maxf(root_normal_error,normal.distance_to(actual_roots.normals[i]))
		rigid_error = maxf(rigid_error,point.distance_to(head_transform*rest_roots.positions[i]))
		movement = maxf(movement,point.distance_to(rest_roots.positions[i]))
	expect(root_error<0.00001 and root_normal_error<0.0001,"Barycentric root and geometric normal match oracle "+tag)
	expect(is_zero_approx(yaw) or movement>0.02,"Actual head pose moves scalp "+tag)
	if reference!=null:
		_compare_eager(tag,surface,reference,frame,actual_roots,contacts_ms)
	print("Pose ",tag," refit_ms=",refit_ms," contact_refresh_ms=",contacts_ms," independent_skin_ms=",oracle_skin_ms," vertex_max_error_mm=",maximum*1000.0," root_max_error_mm=",root_error*1000.0," root_normal_error=",root_normal_error," rigid_head_max_error_mm=",rigid_error*1000.0," root_movement_max_mm=",movement*1000.0)
	_measure_contacts(tag,surface,actual_roots,expected,indices)
	_measure_body_contacts(tag,surface,morphed,expected,indices)
	print("Posed topology ",tag," ",surface.contact_topology())


func _compare_eager(tag: String, surface: RefCounted, reference: RefCounted, frame: PoseFrame, scalp: Dictionary, contacts_ms: float) -> void:
	if not reference.refit_pose(frame):
		expect(false,"Reference refit "+tag)
		return
	var started: int = Time.get_ticks_usec()
	expect(reference.prepare_contacts(),"Reference refresh "+tag)
	var eager_ms: float = (Time.get_ticks_usec()-started)/1000.0
	_refresh_times.append(contacts_ms)
	_reference_refresh_times.append(eager_ms)
	var query: Vector3 = scalp.positions[0]+scalp.normals[0]*0.002
	started = Time.get_ticks_usec()
	var lazy_first: Dictionary = surface.nearest_contact(query)
	var lazy_us: float = Time.get_ticks_usec()-started
	started = Time.get_ticks_usec()
	var eager_first: Dictionary = reference.nearest_contact(query)
	var eager_us: float = Time.get_ticks_usec()-started
	_cold_times.append(lazy_us+contacts_ms*1000.0)
	_reference_cold_times.append(eager_us+eager_ms*1000.0)
	var mismatches: int = 0 if _same_contact(lazy_first,eager_first) else 1
	# Identical full sampled pose query batch. Time the query only, not the
	# independent oracle or comparison overhead. Warmup and first hit separate.
	var lazy_total: int = 0
	var eager_total: int = 0
	var points: PackedVector3Array = scalp.positions
	var normals: PackedVector3Array = scalp.normals
	for i: int in range(0,points.size(),CONTACT_STRIDE):
		for offset: float in OFFSETS:
			query = points[i]+normals[i]*offset
			started = Time.get_ticks_usec()
			var actual: Dictionary = surface.nearest_contact(query)
			lazy_total += Time.get_ticks_usec()-started
			started = Time.get_ticks_usec()
			var expected: Dictionary = reference.nearest_contact(query)
			eager_total += Time.get_ticks_usec()-started
			if not _same_contact(actual,expected):
				mismatches += 1
		for end_offset: float in [-0.005,0.010]:
			var outside: Vector3 = points[i]+normals[i]*0.005
			var end: Vector3 = points[i]+normals[i]*end_offset
			started = Time.get_ticks_usec()
			var actual: Dictionary = surface.segment_contact(outside,end)
			lazy_total += Time.get_ticks_usec()-started
			started = Time.get_ticks_usec()
			var expected: Dictionary = reference.segment_contact(outside,end)
			eager_total += Time.get_ticks_usec()-started
			if not _same_contact(actual,expected):
				mismatches += 1
	_batch_times.append(contacts_ms+(lazy_total+lazy_us)/1000.0)
	_reference_batch_times.append(eager_ms+(eager_total+eager_us)/1000.0)
	expect(mismatches==0,"Exact eager/lazy query equivalence "+tag)
	# Compare every face, edge and vertex feature, including uncertain features
	# not encountered in the scalp trajectory. Kept outside benchmark timing.
	var feature_mismatches: int = 0
	var barycentrics: Array[Vector3] = [Vector3(0.2,0.3,0.5),Vector3(0.5,0.5,0),Vector3(0,0.5,0.5),Vector3(0.5,0,0.5),Vector3(1,0,0),Vector3(0,1,0),Vector3(0,0,1)]
	for face: int in surface._triangles.size()/3:
		for bary: Vector3 in barycentrics:
			var actual: Dictionary = surface._feature_normal(face,bary)
			var expected: Dictionary = reference._feature_normal(face,bary)
			if actual.reliable!=expected.reliable or actual.normal!=expected.normal:
				feature_mismatches += 1
	expect(feature_mismatches==0,"Every face/edge/vertex feature equals eager "+tag)
	expect(surface.contact_topology()==reference.contact_topology(),"Complete topology diagnostic equivalence "+tag)
	print("Eager comparison ",tag," query_mismatches=",mismatches," feature_mismatches=",feature_mismatches," refresh_ms lazy/eager=",contacts_ms,"/",eager_ms," first_query_us incl_refresh=",_cold_times[-1],"/",_reference_cold_times[-1]," batch_ms incl_refresh=",_batch_times[-1],"/",_reference_batch_times[-1])


static func _same_contact(a: Dictionary,b: Dictionary) -> bool:
	if a.size()!=b.size():
		return false
	for key: String in a:
		if not b.has(key):
			return false
		if a[key] is float and is_nan(a[key]):
			if not (b[key] is float and is_nan(b[key])):
				return false
		elif a[key]!=b[key]:
			return false
	return true


## Geometry checks beyond the scalp; sign confidence is reported, not used
## as proof that the full deformed body is a watertight solid.
func _measure_body_contacts(tag: String, surface: RefCounted, rest: PackedVector3Array, posed: PackedVector3Array, indices: PackedInt32Array) -> void:
	var targets: Array[Vector3] = [Vector3(0.20,1.31,0.07),Vector3(-0.20,1.31,0.07),Vector3(0.32,1.15,0.02),Vector3(0,1.20,-0.05),Vector3(0.10,0.65,0.0)]
	var max_error: float = 0.0
	var crossing_error: float = 0.0
	var unknown: int = 0
	for target: Vector3 in targets:
		var best: float = INF
		var chosen: int = -1
		for i: int in range(0,indices.size(),3):
			var center: Vector3 = (rest[indices[i]]+rest[indices[i+1]]+rest[indices[i+2]])/3.0
			var distance: float = center.distance_squared_to(target)
			if distance<best:
				best = distance
				chosen = i
		var a: Vector3 = posed[indices[chosen]]
		var b: Vector3 = posed[indices[chosen+1]]
		var c: Vector3 = posed[indices[chosen+2]]
		var normal: Vector3 = (c-a).cross(b-a).normalized()
		var point: Vector3 = (a+b+c)/3.0
		var outside: Vector3 = point+normal*0.002
		var inside: Vector3 = point-normal*0.002
		var contact: Dictionary = surface.nearest_contact(outside)
		var crossing: Dictionary = surface.segment_contact(outside,inside)
		if contact.is_empty() or crossing.is_empty():
			max_error = INF
			continue
		if not contact.sign_reliable or not crossing.sign_reliable:
			unknown += 1
		max_error = maxf(max_error,absf(contact.distance-_brute_nearest(outside,posed,indices)))
		crossing_error = maxf(crossing_error,absf(crossing.fraction-_brute_crossing(outside,inside,posed,indices))*outside.distance_to(inside))
	expect(max_error<0.00002 and crossing_error<0.00002,"Body/arm/leg posed queries match independent geometry "+tag)
	print("Posed body contacts ",tag," samples=",targets.size()," unknown=",unknown," oracle_max_distance_mm=",max_error*1000.0," oracle_max_crossing_mm=",crossing_error*1000.0)


func _measure_contacts(tag: String, surface: RefCounted, scalp: Dictionary, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var points: PackedVector3Array = scalp.positions
	var normals: PackedVector3Array = scalp.normals
	var timings: Array[float] = []
	var crossing_times: Array[float] = []
	var wrong: int = 0
	var unknown: int = 0
	var missing: int = 0
	var crossing_bad: int = 0
	var outward_false: int = 0
	var max_distance_error: float = 0.0
	var max_crossing_error: float = 0.0
	var near_count: int = 0
	for i: int in range(0,points.size(),CONTACT_STRIDE):
		for offset: float in OFFSETS:
			var query: Vector3 = points[i]+normals[i]*offset
			var started: int = Time.get_ticks_usec()
			var contact: Dictionary = surface.nearest_contact(query)
			timings.append(float(Time.get_ticks_usec()-started))
			near_count += 1
			if contact.is_empty():
				missing += 1
				continue
			if not contact.sign_reliable:
				unknown += 1
			elif (contact.signed_distance>0.0)!=(offset>0.0):
				wrong += 1
			if i%ORACLE_STRIDE==0 and absf(offset)==0.005:
				max_distance_error = maxf(max_distance_error,absf(contact.distance-_brute_nearest(query,vertices,indices)))
		var outside: Vector3 = points[i]+normals[i]*0.005
		var inside: Vector3 = points[i]-normals[i]*0.005
		var started: int = Time.get_ticks_usec()
		var crossing: Dictionary = surface.segment_contact(outside,inside)
		crossing_times.append(float(Time.get_ticks_usec()-started))
		if crossing.is_empty() or not crossing.sign_reliable or not crossing.entering:
			crossing_bad += 1
		elif i%ORACLE_STRIDE==0:
			var fraction: float = _brute_crossing(outside,inside,vertices,indices)
			max_crossing_error = maxf(max_crossing_error,absf(fraction-crossing.fraction)*outside.distance_to(inside))
		if not surface.segment_contact(outside,points[i]+normals[i]*0.010).is_empty():
			outward_false += 1
	expect(missing==0 and wrong==0,"Posed contact signs no false reliable result "+tag)
	expect(unknown<near_count*0.05,"Posed local sign coverage >95% "+tag)
	expect(crossing_bad==0 and outward_false==0,"Posed scalp crossings "+tag)
	expect(max_distance_error<0.00002 and max_crossing_error<0.00002,"Posed BVH matches independent full mesh oracle "+tag)
	print("Posed contacts ",tag," nearest=",near_count," missing/unknown/wrong=",missing,"/",unknown,"/",wrong," crossing_count=",crossing_times.size()," bad/outward_false=",crossing_bad,"/",outward_false," oracle_max_distance_mm=",max_distance_error*1000.0," oracle_max_crossing_mm=",max_crossing_error*1000.0," nearest_us p50/p95/max=",_percentiles(timings)," crossing_us=",_percentiles(crossing_times))


static func _maximum_difference(a: PackedVector3Array, b: PackedVector3Array) -> float:
	if a.size()!=b.size() or a.is_empty():
		return INF
	var result: float = 0.0
	for i: int in a.size():
		result = maxf(result,a[i].distance_to(b[i]))
	return result


static func _percentiles(values: Array[float]) -> Array[float]:
	values.sort()
	return [values[values.size()/2],values[floori(values.size()*0.95)],values[-1]]


static func _morphed_vertices(body: MeshInstance3D) -> PackedVector3Array:
	var mesh: ArrayMesh = body.mesh as ArrayMesh
	var neutral: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var vertices: PackedVector3Array = neutral.duplicate()
	var blends: Array = mesh.surface_get_blend_shape_arrays(0)
	for shape: int in blends.size():
		var weight: float = body.get_blend_shape_value(shape)
		if is_zero_approx(weight):
			continue
		var target: PackedVector3Array = blends[shape][Mesh.ARRAY_VERTEX]
		for index: int in neutral.size():
			var delta: Vector3 = target[index]-neutral[index] if mesh.get_blend_shape_mode()==Mesh.BLEND_SHAPE_MODE_NORMALIZED else target[index]
			vertices[index] += delta*weight
	return vertices


## Independent of HumanPoseFrame and helper: use live skeleton global pose,
## actual Skin inverse binds, and convert from skeleton to body space.
static func _independent_skin(body: MeshInstance3D, skeleton: Skeleton3D, morphed: PackedVector3Array) -> PackedVector3Array:
	var arrays: Array = body.mesh.surface_get_arrays(0)
	var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride: int = joints.size()/morphed.size()
	var to_body: Transform3D = body.global_transform.affine_inverse()*skeleton.global_transform
	var matrices: Array[Transform3D] = []
	for bind: int in body.skin.get_bind_count():
		var name: StringName = body.skin.get_bind_name(bind)
		var bone: int = skeleton.find_bone(name) if not name.is_empty() else body.skin.get_bind_bone(bind)
		matrices.append(skeleton.get_bone_global_pose(bone)*body.skin.get_bind_pose(bind))
	var result := PackedVector3Array()
	result.resize(morphed.size())
	for i: int in morphed.size():
		var point := Vector3.ZERO
		for j: int in stride:
			var weight: float = weights[i*stride+j]
			if weight>0.0:
				point += (matrices[joints[i*stride+j]]*morphed[i])*weight
		result[i] = to_body*point
	return result


static func _brute_nearest(point: Vector3, vertices: PackedVector3Array, indices: PackedInt32Array) -> float:
	var best: float = INF
	for offset: int in range(0,indices.size(),3):
		var a: Vector3 = vertices[indices[offset]]
		var b: Vector3 = vertices[indices[offset+1]]
		var c: Vector3 = vertices[indices[offset+2]]
		var raw: Vector3 = (b-a).cross(c-a)
		if raw.length()<=0.000000000001:
			continue
		var normal: Vector3 = raw.normalized()
		var height: float = (point-a).dot(normal)
		if height*height>best:
			continue
		var projected: Vector3 = point-normal*height
		if (b-a).cross(projected-a).dot(normal)>=0.0 and (c-b).cross(projected-b).dot(normal)>=0.0 and (a-c).cross(projected-c).dot(normal)>=0.0:
			best = minf(best,height*height)
		else:
			for edge: Array in [[a,b],[b,c],[c,a]]:
				var closest: Vector3 = Geometry3D.get_closest_point_to_segment(point,edge[0],edge[1])
				best = minf(best,point.distance_squared_to(closest))
	return sqrt(best)


static func _brute_crossing(start: Vector3, end: Vector3, vertices: PackedVector3Array, indices: PackedInt32Array) -> float:
	var ray: Vector3 = end-start
	var length: float = ray.length()
	var direction: Vector3 = ray/length
	var best: float = length
	for offset: int in range(0,indices.size(),3):
		var a: Vector3 = vertices[indices[offset]]
		var edge1: Vector3 = vertices[indices[offset+1]]-a
		var edge2: Vector3 = vertices[indices[offset+2]]-a
		var cross: Vector3 = direction.cross(edge2)
		var det: float = edge1.dot(cross)
		if absf(det)<0.000000000001:
			continue
		var relative: Vector3 = start-a
		var u: float = relative.dot(cross)/det
		if u<0.0 or u>1.0:
			continue
		var q: Vector3 = relative.cross(edge1)
		var v: float = direction.dot(q)/det
		if v<0.0 or u+v>1.0:
			continue
		var hit: float = edge2.dot(q)/det
		if hit>0.0 and hit<best:
			best = hit
	return best/length if best<length else INF
