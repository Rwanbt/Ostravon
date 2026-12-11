extends SceneTree

const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const OFFSETS: Array[float] = [0.002,0.005,0.010,-0.002,-0.005,-0.010]
const ORACLE_STRIDE: int = 64
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)


func _run() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	if not appearance.bind_model(model) or not appearance.apply(dna):
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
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
		_measure_fixture(str(morphs),body,surface,roots)
	expect(not surface.fit(null),"Invalid refit rejected")
	expect(surface.nearest_contact(Vector3.ZERO).is_empty(),"Invalid refit invalidates contact tree")
	expect(surface.segment_contact(Vector3.ZERO,Vector3.UP).is_empty(),"Invalid refit invalidates crossing tree")
	_check_open_surface()
	_check_feature_cache_invalidation()
	model.queue_free()
	await process_frame
	print("Human groom surface contact: %d passed, %d failed" % [checks-failures,failures])
	quit(0 if failures==0 else 1)


func _measure_fixture(label: String, body: MeshInstance3D, surface: RefCounted, roots: RefCounted) -> void:
	var start: int = Time.get_ticks_usec()
	var fitted: bool = surface.fit(body)
	var fit_ms: float = (Time.get_ticks_usec()-start)/1000.0
	expect(fitted,"Real body BVH fit")
	if not fitted:
		return
	start = Time.get_ticks_usec()
	expect(surface.prepare_contacts(),"Warm up local topology")
	var warm_ms: float = (Time.get_ticks_usec()-start)/1000.0
	print("Contact fixture ",label," fit_ms=",fit_ms," topology_ms=",warm_ms," ",surface.contact_topology())
	var vertices: PackedVector3Array = _morphed_vertices(body)
	var indices: PackedInt32Array = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var scalp: Dictionary = roots.evaluate(body)
	expect(not scalp.is_empty(),"Actual morphed scalp")
	if scalp.is_empty():
		return
	var times: Array[float] = []
	var oracle_times: Array[float] = []
	for offset: float in OFFSETS:
		_measure_offsets(label,surface,scalp,offset,vertices,indices,times,oracle_times)
	print("Nearest timings ",label," accelerated_us p50/p95/max=",_percentiles(times)," brute_us p50/p95/max=",_percentiles(oracle_times))
	_measure_crossings(label,surface,scalp,vertices,indices)
	var far: Vector3 = scalp.positions[0]+scalp.normals[0]*0.1
	expect(surface.nearest_contact(far,0.03).is_empty(),"Distant point outside bounded search")
	var unsigned: Dictionary = surface.nearest_contact(far,0.2)
	expect(not unsigned.is_empty() and not unsigned.sign_reliable and is_nan(unsigned.signed_distance),"Distant nearest point is unsigned")


func _measure_offsets(label: String, surface: RefCounted, scalp: Dictionary, offset: float, vertices: PackedVector3Array, indices: PackedInt32Array, times: Array[float], oracle_times: Array[float]) -> void:
	var points: PackedVector3Array = scalp.positions
	var normals: PackedVector3Array = scalp.normals
	var correct: int = 0
	var uncertain: int = 0
	var wrong: int = 0
	var missing: int = 0
	var max_error: float = 0.0
	var max_offset_error: float = 0.0
	var min_alignment: float = 1.0
	for i: int in points.size():
		var query: Vector3 = points[i]+normals[i]*offset
		var start: int = Time.get_ticks_usec()
		var result: Dictionary = surface.nearest_contact(query)
		times.append(float(Time.get_ticks_usec()-start))
		if result.is_empty():
			missing += 1
			continue
		max_offset_error = maxf(max_offset_error,absf(result.distance-absf(offset)))
		min_alignment = minf(min_alignment,result.normal.dot(normals[i]))
		if not result.sign_reliable:
			uncertain += 1
		elif (result.signed_distance>0.0)==(offset>0.0):
			correct += 1
		else:
			wrong += 1
		if i%ORACLE_STRIDE==0:
			start = Time.get_ticks_usec()
			var expected: float = _brute_nearest(query,vertices,indices)
			oracle_times.append(float(Time.get_ticks_usec()-start))
			max_error = maxf(max_error,absf(result.distance-expected))
	expect(missing==0,"All normal offsets found "+label)
	expect(wrong==0,"No wrong reliable local signs "+label+" offset="+str(offset))
	expect(correct>points.size()*0.95,"Local sign coverage >95% "+label+" offset="+str(offset))
	expect(max_error<0.00002,"Accelerated nearest distance matches independent exhaustive oracle "+label)
	print("Offsets ",label," mm=",offset*1000.0," correct/uncertain/wrong/missing=",correct,"/",uncertain,"/",wrong,"/",missing," max_oracle_error_mm=",max_error*1000.0," max_offset_error_mm=",max_offset_error*1000.0," min_normal_dot=",min_alignment)


func _measure_crossings(label: String, surface: RefCounted, scalp: Dictionary, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var points: PackedVector3Array = scalp.positions
	var normals: PackedVector3Array = scalp.normals
	var times: Array[float] = []
	var oracle_times: Array[float] = []
	var misses: int = 0
	var unreliable: int = 0
	var wrong_direction: int = 0
	var outward_false: int = 0
	var max_error: float = 0.0
	for i: int in points.size():
		var outside: Vector3 = points[i]+normals[i]*0.005
		var inside: Vector3 = points[i]-normals[i]*0.005
		var started: int = Time.get_ticks_usec()
		var result: Dictionary = surface.segment_contact(outside,inside)
		times.append(float(Time.get_ticks_usec()-started))
		if result.is_empty():
			misses += 1
		elif not result.sign_reliable:
			unreliable += 1
		elif not result.entering:
			wrong_direction += 1
		if not surface.segment_contact(outside,points[i]+normals[i]*0.010).is_empty():
			outward_false += 1
		if i%ORACLE_STRIDE==0 and not result.is_empty():
			started = Time.get_ticks_usec()
			var expected: float = _brute_crossing(outside,inside,vertices,indices)
			oracle_times.append(float(Time.get_ticks_usec()-started))
			max_error = maxf(max_error,absf(result.fraction-expected)*outside.distance_to(inside))
	expect(misses==0 and wrong_direction==0,"Actual scalp crossings found and oriented "+label)
	expect(unreliable<points.size()*0.05,"Crossing sign coverage >95% "+label)
	expect(outward_false==0,"Outward segment stays clear "+label)
	expect(max_error<0.00002,"First crossing agrees with independent oracle "+label)
	print("Crossings ",label," misses/unreliable/wrong_direction/outward_false=",misses,"/",unreliable,"/",wrong_direction,"/",outward_false," max_oracle_error_mm=",max_error*1000.0," BVH_us p50/p95/max=",_percentiles(times)," brute_us=",_percentiles(oracle_times))


static func _percentiles(values: Array[float]) -> Array[float]:
	if values.is_empty():
		return []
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


## Exhaustive independent closest point: plane projection when inside;
## otherwise the nearest edge segment. No Voronoi formula or BVH.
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
		var signed_height: float = (point-a).dot(normal)
		if signed_height*signed_height>best:
			continue
		var projected: Vector3 = point-normal*signed_height
		if (b-a).cross(projected-a).dot(normal)>=0.0 and (c-b).cross(projected-b).dot(normal)>=0.0 and (a-c).cross(projected-c).dot(normal)>=0.0:
			best = minf(best,signed_height*signed_height)
		else:
			for edge: Array in [[a,b],[b,c],[c,a]]:
				var closest: Vector3 = Geometry3D.get_closest_point_to_segment(point,edge[0],edge[1])
				best = minf(best,point.distance_squared_to(closest))
	return sqrt(best)


## Independent double-sided Moller-Trumbore, reporting earliest fraction.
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


func _check_open_surface() -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0,0,0),Vector3(0,0.02,0),Vector3(0.02,0,0),Vector3(0,0,-0.01),Vector3(0,0.02,-0.01),Vector3(0.02,0,-0.01)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK,Vector3.BACK,Vector3.BACK,Vector3.BACK,Vector3.BACK,Vector3.BACK])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([3,4,5,0,1,2])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var body := MeshInstance3D.new()
	body.mesh = mesh
	var surface := Surface.new()
	expect(surface.fit(body),"Synthetic open surface fits")
	expect(surface.contact_topology().open_edges==6,"Open boundaries identified")
	var edge: Dictionary = surface.nearest_contact(Vector3(-0.002,0.005,0.002))
	expect(not edge.is_empty() and not edge.sign_reliable and is_nan(edge.signed_distance),"Open edge refuses sign")
	var inside: Vector3 = Vector3(0.005,0.005,0.005)
	var beyond: Vector3 = Vector3(0.005,0.005,-0.015)
	var first: Dictionary = surface.segment_contact(inside,beyond)
	expect(not first.is_empty() and absf(first.fraction-0.25)<0.00001 and first.entering,"First crossing independent of triangle order")
	var reverse: Dictionary = surface.segment_contact(beyond,inside)
	expect(not reverse.is_empty() and absf(reverse.fraction-0.25)<0.00001 and not reverse.entering,"Reverse earliest crossing")
	expect(surface.segment_contact(inside,Vector3(0.005,0.005,0.001)).is_empty(),"No crossing outside")
	expect(surface.segment_contact(inside,beyond,0.016).is_empty(),"Endpoint tolerance removes crossings")
	expect(surface.nearest_contact(Vector3.INF).is_empty(),"Invalid query rejected")
	body.free()


## Deliberately split a welded duplicate in a synthetic posed snapshot.
## Real HM08 fixtures never split a seam; this is a fault-injection test of
## lazy feature confidence and invalidation, not another skinning fixture.
func _check_feature_cache_invalidation() -> void:
	var corners: Array[Vector3] = [Vector3(1,1,1)*0.01,Vector3(-1,-1,1)*0.01,Vector3(-1,1,-1)*0.01,Vector3(1,-1,-1)*0.01]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for face: Array in [[0,1,2],[0,3,1],[0,2,3],[1,3,2]]:
		var a: Vector3 = corners[face[0]]
		var b: Vector3 = corners[face[1]]
		var c: Vector3 = corners[face[2]]
		var normal: Vector3 = (c-a).cross(b-a).normalized()
		if normal.dot(a+b+c)<0.0:
			var temp: Vector3 = b
			b = c
			c = temp
			normal = -normal
		for vertex: Vector3 in [a,b,c]:
			indices.append(vertices.size())
			vertices.append(vertex)
			normals.append(normal)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var body := MeshInstance3D.new()
	body.mesh = mesh
	var surface := Surface.new()
	expect(surface.fit(body) and surface.prepare_contacts(),"Closed seam fixture fits")
	var before: Dictionary = surface.contact_topology()
	expect(before.open_edges==0 and before.nonmanifold_edges==0 and before.split_welded_vertices==0,"Closed welded tetra topology")
	var edge_bary := Vector3(0.5,0.5,0)
	var vertex_bary := Vector3(1,0,0)
	var face_bary := Vector3(0.2,0.3,0.5)
	var initial_edge: Dictionary = surface._feature_normal(0,edge_bary)
	var initial_vertex: Dictionary = surface._feature_normal(0,vertex_bary)
	expect(initial_edge.reliable and initial_vertex.reliable,"Closed seam edge and vertex reliable")
	var split: int = -1
	for i: int in range(3,vertices.size()):
		if vertices[i]==vertices[0]:
			split = i
			break
	expect(split>=0,"Duplicate seam vertex found")
	if split<0:
		body.free()
		return
	var deformed: PackedVector3Array = surface.surface_vertices()
	deformed[split] += Vector3(0,0,0.0001)
	surface._vertices = deformed
	surface._posed_normals = surface._reference_normals
	surface._contacts_ready = false
	surface._refit_bounds()
	expect(surface.prepare_contacts(),"Split seam pose cache initialized")
	# Query first, before global diagnostic can populate the cache.
	expect(not surface._feature_normal(0,edge_bary).reliable,"Split seam invalidates edge confidence lazily")
	expect(not surface._feature_normal(0,vertex_bary).reliable,"Split seam invalidates vertex confidence lazily")
	expect(surface._feature_normal(0,face_bary).reliable,"Unchanged face interior retains local confidence")
	expect(surface.contact_topology().split_welded_vertices==1,"Diagnostic detects exact seam split count")
	expect(surface.reset_pose() and surface.prepare_contacts(),"Reset invalidates posed feature cache")
	var reset_edge: Dictionary = surface._feature_normal(0,edge_bary)
	var reset_vertex: Dictionary = surface._feature_normal(0,vertex_bary)
	expect(reset_edge.reliable==initial_edge.reliable and reset_edge.normal==initial_edge.normal and reset_vertex.reliable==initial_vertex.reliable and reset_vertex.normal==initial_vertex.normal,"Reset recovers identical pseudonormals and reliability")
	print("Seam cache reset: initial=",initial_edge,"/",initial_vertex," reset=",reset_edge,"/",reset_vertex)
	expect(surface.contact_topology()==before,"Reset recovers topology diagnostic")
	body.free()
