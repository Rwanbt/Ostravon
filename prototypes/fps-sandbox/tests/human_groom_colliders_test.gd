extends SceneTree

const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Colliders = preload("res://systems/character/groom/anatomy/body_colliders.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const PoseFrame = preload("res://systems/character/human_pose_frame.gd")
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	if not appearance.bind_model(model) or not appearance.apply(dna):
		printerr("Cannot bind canonical human")
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var fitter := Colliders.new()
	var roots := Roots.new()
	if not roots.load_canonical(body.mesh):
		printerr("Cannot load canonical roots")
		quit(1)
		return
	var neutral_frame: PoseFrame = appearance.pose_frame()
	if not fitter.fit(body, neutral_frame):
		printerr("Cannot fit neutral colliders")
		quit(1)
		return
	var neutral: Array[Dictionary] = fitter.posed(neutral_frame)
	expect(neutral.size() == Colliders.TEMPLATES.size(), "All anatomical regions")
	expect(fitter.fit(body, neutral_frame) and fitter.posed(neutral_frame) == neutral, "Deterministic refit")
	_measure_fixture("neutral", body, neutral, roots)
	_pose_fixture(appearance, body, fitter, neutral)
	for morphs: Dictionary in [{"height": -0.8, "head_width": 0.6}, {"height": 0.8, "head_height": -0.45, "weight": 0.45}, {"gender": -0.7, "head_width": -0.6}]:
		dna = DNA.new()
		for key: String in morphs:
			expect(dna.set_morph(key, morphs[key]), "Valid fixture morph")
		expect(appearance.apply_anatomy(dna), "Refit body morphology")
		var frame: PoseFrame = appearance.pose_frame()
		expect(fitter.posed(frame).is_empty(), "Reject stale rest frame")
		expect(fitter.fit(body, frame), "Fit morphed colliders")
		var posed: Array[Dictionary] = fitter.posed(frame)
		expect(posed.size() == neutral.size() and posed != neutral, "Colliders follow morphology")
		if not posed.is_empty():
			_measure_fixture(str(morphs), body, posed, roots)
	_check_segment_queries()
	model.queue_free()
	await process_frame
	print("Human groom colliders: %d passed, %d failed" % [checks - failures, failures])
	quit(0 if failures == 0 else 1)


func _measure_fixture(label: String, body: MeshInstance3D, colliders: Array[Dictionary], roots: RefCounted) -> void:
	var canonical: PackedVector3Array = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var vertices: PackedVector3Array = _morphed_vertices(body, canonical)
	var indices: PackedInt32Array = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var samples: int = 0
	var max_gap: float = 0.0
	for index: int in vertices.size():
		if Colliders.covers_canonical(canonical[index]):
			max_gap = maxf(max_gap, _surface_distance(vertices[index], colliders))
			samples += 1
	expect(samples > 3000 and max_gap <= 0.00001, "Selected skin vertices enclosed: " + label)
	var triangle_gap: float = 0.0
	for index: int in range(0, indices.size(), 3):
		var a: int = indices[index]
		var b: int = indices[index + 1]
		var c: int = indices[index + 2]
		if Colliders.covers_canonical(canonical[a]) and Colliders.covers_canonical(canonical[b]) and Colliders.covers_canonical(canonical[c]):
			triangle_gap = maxf(triangle_gap, _surface_distance((vertices[a] + vertices[b] + vertices[c]) / 3.0, colliders))
	var root_depths: Array[float] = []
	var regional_excess: Dictionary = {}
	var root_data: Dictionary = roots.evaluate(body)
	expect(not root_data.is_empty(), "Actual scalp roots evaluated")
	for point: Vector3 in root_data.get("positions", PackedVector3Array()):
		root_depths.append(Colliders.point_penetration(point, colliders))
		for collider: Dictionary in colliders:
			var depth: float = maxf(0.0, -_surface_distance(point, [collider]))
			regional_excess[collider.region] = maxf(regional_excess.get(collider.region, 0.0), depth * 1000.0)
	root_depths.sort()
	if not root_depths.is_empty():
		print("Collider fixture ", label, ": vertices=", samples, " max vertex gap mm=", max_gap * 1000.0, " triangle-centroid gap mm=", triangle_gap * 1000.0, " root excess p50/p95/max mm=", root_depths[root_depths.size() / 2] * 1000.0, "/", root_depths[floori(root_depths.size() * 0.95)] * 1000.0, "/", root_depths[-1] * 1000.0)
		print("Root regional max excess mm: ", regional_excess)
	expect(triangle_gap <= 0.002, "Triangle centroid coverage within 2 mm: " + label)


func _morphed_vertices(body: MeshInstance3D, canonical: PackedVector3Array) -> PackedVector3Array:
	var vertices: PackedVector3Array = canonical.duplicate()
	var active: Array[int] = []
	for index: int in body.mesh.get_blend_shape_count():
		if not is_zero_approx(body.get_blend_shape_value(index)):
			active.append(index)
	if active.is_empty():
		return vertices
	var mesh: ArrayMesh = body.mesh as ArrayMesh
	var blends: Array = mesh.surface_get_blend_shape_arrays(0)
	for shape: int in active:
		var target: PackedVector3Array = blends[shape][Mesh.ARRAY_VERTEX]
		var weight: float = body.get_blend_shape_value(shape)
		for index: int in canonical.size():
			if Colliders.covers_canonical(canonical[index]):
				var delta: Vector3 = target[index] - canonical[index] if mesh.get_blend_shape_mode() == Mesh.BLEND_SHAPE_MODE_NORMALIZED else target[index]
				vertices[index] += delta * weight
	return vertices


func _pose_fixture(appearance: RefCounted, body: MeshInstance3D, fitter: RefCounted, neutral: Array[Dictionary]) -> void:
	var skeleton: Skeleton3D = appearance.adaptive_rig.skeleton
	for item: Array in [[&"head", Vector3.UP, 35.0], [&"neck_01", Vector3.RIGHT, 15.0], [&"clavicle_l", Vector3.FORWARD, 20.0], [&"upperarm_l", Vector3.RIGHT, 30.0]]:
		var index: int = skeleton.find_bone(item[0])
		skeleton.set_bone_pose_rotation(index, skeleton.get_bone_pose_rotation(index) * Quaternion(item[1], deg_to_rad(item[2])))
	skeleton.force_update_all_bone_transforms()
	var frame: PoseFrame = appearance.pose_frame(1.0 / 60.0)
	var colliders: Array[Dictionary] = fitter.posed(frame)
	expect(colliders.size() == neutral.size(), "Pose retains anatomical regions")
	if colliders.is_empty():
		return
	var head_transform: Transform3D = frame.skin_transform(&"head")
	expect(colliders[0].a.distance_to(head_transform * neutral[0].a) < 0.00001 and colliders[0].a.distance_to(neutral[0].a) > 0.001, "Crown follows head in body space")
	var shoulder: int = colliders.size() - 2
	expect(colliders[shoulder].a.distance_to(frame.skin_transform(&"clavicle_l") * neutral[shoulder].a) < 0.00001 and colliders[shoulder].b.distance_to(frame.skin_transform(&"upperarm_l") * neutral[shoulder].b) < 0.00001, "Shoulder spans articulated bones")
	_measure_skinned_gap(body, skeleton, frame, colliders)
	skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()
	expect(fitter.posed(appearance.pose_frame())[0].a.distance_to(neutral[0].a) < 0.00001, "Pose reset is reversible")


func _measure_skinned_gap(body: MeshInstance3D, skeleton: Skeleton3D, frame: PoseFrame, colliders: Array[Dictionary]) -> void:
	var arrays: Array = body.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride: int = bones.size() / vertices.size()
	var transforms: Array[Transform3D] = []
	for bind: int in body.skin.get_bind_count():
		var name: StringName = body.skin.get_bind_name(bind)
		if name.is_empty():
			name = skeleton.get_bone_name(body.skin.get_bind_bone(bind))
		transforms.append(frame.skin_transform(name))
	var gaps: Array[float] = []
	for index: int in vertices.size():
		if not Colliders.covers_canonical(vertices[index]):
			continue
		var point := Vector3.ZERO
		for influence: int in stride:
			var offset: int = index * stride + influence
			if weights[offset] > 0.0:
				point += (transforms[bones[offset]] * vertices[index]) * weights[offset]
		gaps.append(maxf(0.0, _surface_distance(point, colliders)))
	gaps.sort()
	expect(not gaps.is_empty() and is_finite(gaps[-1]), "Independent linear skinning fixture")
	print("Posed skin vertex gap p95/max mm=", gaps[floori(gaps.size() * 0.95)] * 1000.0, "/", gaps[-1] * 1000.0, " (analytical approximation; no continuous pose guarantee)")


func _surface_distance(point: Vector3, colliders: Array[Dictionary]) -> float:
	var distance: float = INF
	for collider: Dictionary in colliders:
		var a: Vector3 = collider.a
		var b: Vector3 = collider.b
		var closest: Vector3 = a if a.is_equal_approx(b) else Geometry3D.get_closest_point_to_segment(point, a, b)
		distance = minf(distance, closest.distance_to(point) - collider.radius)
	return distance


func _check_segment_queries() -> void:
	var sphere: Array[Dictionary] = [{"a": Vector3.ZERO, "b": Vector3.ZERO, "radius": 0.1}]
	expect(is_equal_approx(Colliders.segment_penetration(Vector3.LEFT, Vector3.RIGHT, sphere), 0.1), "Crossing detected with both endpoints outside")
	expect(is_zero_approx(Colliders.segment_penetration(Vector3(0, 0.2, 0), Vector3(1, 0.2, 0), sphere)), "Outside sphere segment")
	var capsule: Array[Dictionary] = [{"a": Vector3.DOWN, "b": Vector3.UP, "radius": 0.1}]
	expect(is_equal_approx(Colliders.segment_penetration(Vector3.LEFT, Vector3.RIGHT, capsule), 0.1), "Crossing capsule axes")
	expect(is_equal_approx(Colliders.segment_penetration(Vector3.ZERO, Vector3.ZERO, capsule), 0.1), "Degenerate strand segment")
