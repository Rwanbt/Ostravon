extends SceneTree

const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Colliders = preload("res://systems/character/groom/anatomy/body_colliders.gd")
const TOLERANCE: float = 0.0015
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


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
	for morphs: Dictionary in [{}, {"height": -0.8, "head_width": 0.6}, {"height": 0.8, "head_height": -0.45, "weight": 0.45}, {"gender": -0.7, "head_width": -0.6}]:
		dna = DNA.new()
		for key: String in morphs:
			expect(dna.set_morph(key, morphs[key]), "Fixture morphology")
		expect(appearance.apply_anatomy(dna), "Apply anatomy")
		_measure_fixture(str(morphs), body, surface, roots)
		_diagnose_clearance(str(morphs), body, appearance.pose_frame(), surface, roots)
	expect(not surface.fit(null), "Reject null fit")
	expect(surface.occluded(Vector3.ZERO, Vector3.UP), "Failed fit clears stale tree")
	expect(surface.fit(body), "Recovery after invalid fit")
	expect(surface.occluded(Vector3.INF, Vector3.ZERO), "Nonfinite origin fails closed")
	expect(surface.occluded(Vector3.ZERO, Vector3.UP, -1.0), "Negative tolerance fails closed")
	expect(not surface.occluded(Vector3.ZERO, Vector3.ZERO), "Zero-length valid query")
	_check_thin_triangle()
	model.queue_free()
	await process_frame
	print("Human groom pick surface: %d passed, %d failed" % [checks - failures, failures])
	quit(0 if failures == 0 else 1)


func _measure_fixture(label: String, body: MeshInstance3D, surface: RefCounted, roots: RefCounted) -> void:
	var start: int = Time.get_ticks_usec()
	var fitted: bool = surface.fit(body)
	var fit_ms: float = (Time.get_ticks_usec() - start) / 1000.0
	expect(fitted, "Fit real full body: " + label)
	if not fitted:
		return
	var arrays: Array = body.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = _morphed_vertices(body)
	var canonical: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var scalp: Dictionary = roots.evaluate(body)
	expect(not scalp.is_empty(), "Real morphed scalp")
	if scalp.is_empty():
		return
	var points: PackedVector3Array = scalp.positions
	var center := Vector3.ZERO
	for point: Vector3 in points:
		center += point
	center /= points.size()
	var origins: Array[Vector3] = [center + Vector3(0,0,0.65), center + Vector3(0,0,-0.65), center + Vector3(0,0.65,0), Vector3(0.12,-0.45,0.045), center + Vector3(0.55,0.08,0.20)]
	var names: Array[String] = ["front", "back", "top", "below", "oblique"]
	var timings: Array[float] = []
	var reference_times: Array[float] = []
	var below_only: int = 0
	var mismatch: int = 0
	for view: int in origins.size():
		var blocked: int = 0
		var clear: int = 0
		for i: int in range(0,points.size(),16):
			var point: Vector3 = points[i]
			start = Time.get_ticks_usec()
			var actual: bool = surface.occluded(origins[view], point, TOLERANCE)
			timings.append(float(Time.get_ticks_usec() - start))
			start = Time.get_ticks_usec()
			var expected: bool = _baseline(origins[view], point, TOLERANCE, vertices, indices)
			reference_times.append(float(Time.get_ticks_usec() - start))
			if actual != expected:
				mismatch += 1
			if expected:
				blocked += 1
				if view == 3 and not _baseline(origins[view], point, TOLERANCE, vertices, indices, canonical):
					below_only += 1
			else:
				clear += 1
		print("Pick ", label, " ", names[view], " blocked/clear=", blocked, "/", clear)
		if view < 3:
			expect(blocked > 0 and clear > 0, "Both sides of scalp tested: " + names[view] + label)
	# Actual scalp targets that the previous upper-only tree missed are a
	# stronger regression fixture than a hand-authored lower-body endpoint.
	expect(below_only > 0, "Below-camera rays require full body: " + label)
	expect(mismatch == 0, "BVH agrees with independent full-body triangles: " + label)
	timings.sort()
	reference_times.sort()
	print("Pick fixture ", label, " triangles=", indices.size()/3, " fit_ms=", fit_ms, " rays=", timings.size(), " mismatches=", mismatch, " below_only=", below_only, " BVH_us p50/p95/max=", timings[timings.size()/2], "/", timings[floori(timings.size()*0.95)], "/", timings[-1], " brute_us p50/p95/max=", reference_times[reference_times.size()/2], "/", reference_times[floori(reference_times.size()*0.95)], "/", reference_times[-1])


## Directional clearance from an actual scalp root, not a signed distance.
## Ignore the first 0.25 mm to avoid counting the anchor's own surface.
func _diagnose_clearance(label: String, body: MeshInstance3D, frame: RefCounted, surface: RefCounted, roots: RefCounted) -> void:
	var fitter := Colliders.new()
	if not fitter.fit(body, frame):
		expect(false, "Fit proxy for clearance diagnosis")
		return
	var colliders: Array[Dictionary] = fitter.posed(frame)
	var data: Dictionary = roots.evaluate(body)
	if colliders.is_empty() or data.is_empty():
		expect(false, "Clearance inputs available")
		return
	var points: PackedVector3Array = data.positions
	var normals: PackedVector3Array = data.normals
	for distance: float in [0.002, 0.005, 0.010, 0.020, 0.030]:
		var exact_crossings: int = 0
		var proxy_only: int = 0
		var maximum_proxy_depth: float = 0.0
		for i: int in points.size():
			var start: Vector3 = points[i] + normals[i] * 0.00025
			var tip: Vector3 = points[i] + normals[i] * distance
			if surface.occluded(start, tip, 0.0):
				exact_crossings += 1
				continue
			var depth: float = Colliders.point_penetration(tip, colliders)
			if depth > 0.0:
				proxy_only += 1
				maximum_proxy_depth = maxf(maximum_proxy_depth, depth)
		print("Directional clearance ", label, " offset_mm=", distance*1000.0, " roots=", points.size(), " real_crossings=", exact_crossings, " proxy_only_tip=", proxy_only, " max_proxy_depth_mm=", maximum_proxy_depth*1000.0)


func _check_thin_triangle() -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(0.0002,0,0), Vector3(0,0.0002,0)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var body := MeshInstance3D.new()
	body.mesh = mesh
	var surface := Surface.new()
	expect(surface.fit(body), "Fit submillimetre triangle")
	var center := Vector3(0.00005,0.00005,0)
	var above: Vector3 = center + Vector3.BACK*0.01
	var below: Vector3 = center + Vector3.FORWARD*0.01
	expect(surface.occluded(above, below, 0.0), "Submillimetre triangle crossing")
	expect(surface.occluded(below, above, 0.0), "Reverse winding crossing")
	expect(not surface.occluded(above, center, 0.0015), "Ignore target endpoint tolerance")
	expect(not surface.occluded(above+Vector3.RIGHT*0.001, below+Vector3.RIGHT*0.001, 0.0), "Near miss remains clear")
	body.free()


func _morphed_vertices(body: MeshInstance3D) -> PackedVector3Array:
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
			var delta: Vector3 = target[index] - neutral[index] if mesh.get_blend_shape_mode() == Mesh.BLEND_SHAPE_MODE_NORMALIZED else target[index]
			vertices[index] += delta * weight
	return vertices


## Double-sided Moller-Trumbore, independent of Godot Geometry3D and BVH.
## Optional canonical array reproduces the previous upper-only triangle filter.
static func _baseline(origin: Vector3, point: Vector3, tolerance: float, vertices: PackedVector3Array, indices: PackedInt32Array, canonical: PackedVector3Array = PackedVector3Array()) -> bool:
	var ray: Vector3 = point - origin
	var distance: float = ray.length()
	if distance <= tolerance:
		return false
	var direction: Vector3 = ray / distance
	var limit: float = distance - tolerance
	for offset: int in range(0,indices.size(),3):
		var a: int = indices[offset]
		var b: int = indices[offset+1]
		var c: int = indices[offset+2]
		if not canonical.is_empty() and maxf(canonical[a].y,maxf(canonical[b].y,canonical[c].y)) < 1.10:
			continue
		if _ray_triangle(origin,direction,limit,vertices[a],vertices[b],vertices[c]):
			return true
	return false


static func _ray_triangle(origin: Vector3, direction: Vector3, limit: float, a: Vector3, b: Vector3, c: Vector3) -> bool:
	var edge1: Vector3 = b-a
	var edge2: Vector3 = c-a
	var cross: Vector3 = direction.cross(edge2)
	var det: float = edge1.dot(cross)
	if absf(det) < 0.000000000001:
		return false
	var inverse: float = 1.0/det
	var offset: Vector3 = origin-a
	var u: float = offset.dot(cross)*inverse
	if u < 0.0 or u > 1.0:
		return false
	var q: Vector3 = offset.cross(edge1)
	var v: float = direction.dot(q)*inverse
	if v < 0.0 or u+v > 1.0:
		return false
	var distance: float = edge2.dot(q)*inverse
	return distance > 0.0 and distance < limit
