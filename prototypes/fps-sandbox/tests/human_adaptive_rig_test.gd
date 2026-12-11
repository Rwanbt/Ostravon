extends SceneTree

const DNA = preload("res://systems/character/human_dna.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const Retarget = preload("res://systems/character/animation/human_retarget.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const LAB: PackedScene = preload("res://labs/animation_lab/animation_lab.tscn")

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
	var other: Node3D = MODEL.instantiate()
	root.add_child(model)
	root.add_child(other)
	var appearance: RefCounted = Appearance.new()
	expect(appearance.bind_model(model), "Bind rig and all five skinned meshes")
	var rig: RefCounted = appearance.adaptive_rig
	var skeleton: Skeleton3D = rig.skeleton
	var body: MeshInstance3D = model.find_child("HumanBody", true, false)
	var other_body: MeshInstance3D = other.find_child("HumanBody", true, false)
	var other_rig: Skeleton3D = other.find_children("*","Skeleton3D",true,false)[0]
	var pelvis: int = skeleton.find_bone("pelvis")
	var neutral: Transform3D = skeleton.get_bone_global_rest(pelvis)
	var dna: RefCounted = DNA.new()
	expect(appearance.apply(dna), "Neutral fit")
	_check_fit(model, skeleton, body)
	var variants: Array[Dictionary] = [
		{"height":-0.65,"weight":0.45,"gender":-0.55},
		{"height":0.55,"muscle":0.7,"shoulders":0.5},
		{"proportions":0.6,"head_width":0.5,"chin_width":-0.5,"asym_skull_top":0.4},
		{"height":-1.0}, {"height":1.0},
	]
	for values: Dictionary in variants:
		dna = DNA.new()
		for key: String in values:
			dna.set_morph(key, values[key])
		expect(appearance.apply(dna), "Apply morphology " + str(values))
		_check_fit(model,skeleton,body)
		print("FIT ", values, " pelvis=",skeleton.get_bone_global_rest(pelvis).origin,
			" ground_offset=",rig.ground_offset," usec=",rig.last_fit_usec)
	expect(neutral.origin.distance_to(skeleton.get_bone_global_rest(pelvis).origin)>0.05, "Height moves pelvis landmark")
	expect(other_rig.get_bone_global_rest(pelvis).is_equal_approx(neutral), "Second skeleton remains neutral")
	expect(body.skin != other_body.skin, "Inverse binds are instance-local")
	var retarget: RefCounted = Retarget.new()
	expect(retarget.bind(root,skeleton), "53-bone donor mapping and hierarchy")
	dna = DNA.new()
	dna.set_morph("height",0.35)
	dna.set_morph("weight",0.4)
	expect(appearance.apply(dna), "Fitted animated character without groom backend")
	var donor: Skeleton3D = retarget.get("_source")
	var map: Array = retarget.get("_mapping")
	var clip_count: int = 0
	for clip: String in retarget.clips():
		expect(retarget.select_clip(StringName(clip)), "Select " + clip)
		clip_count += 1
		for phase: float in [0.0,0.25,0.5,0.75,1.0]:
			expect(retarget.sample(retarget._length*phase), "Sample " + clip)
			for i: int in skeleton.get_bone_count():
				var local: Transform3D = skeleton.get_bone_pose(i)
				var pose: Transform3D = skeleton.get_bone_global_pose(i)
				expect(pose.is_finite() and absf(pose.basis.determinant()-1.0)<0.001, "Finite rigid pose")
				if i != pelvis:
					expect(local.origin.distance_to(skeleton.get_bone_rest(i).origin)<0.0001, "Preserve fitted joint offset")
				if skeleton.get_bone_parent(i)>=0:
					var direction: Vector3 = donor.get_bone_global_pose(map[i]).basis.y.normalized()
					expect(pose.basis.y.normalized().dot(direction)>0.999, "Retarget bone direction")
	var frame: RefCounted = appearance.pose_frame()
	expect(frame.skin_transform(&"head").is_equal_approx(rig.head_skin_transform()), "Pose frame matches animated head")
	retarget.rest()
	expect(appearance.pose_frame().skin_transform(&"head").is_equal_approx(Transform3D.IDENTITY), "Rest frame identity")
	_check_fit(model,skeleton,body)
	dna = DNA.new()
	expect(appearance.apply(dna), "Restore neutral appearance")
	expect(skeleton.get_bone_global_rest(pelvis).is_equal_approx(neutral), "Neutral rest restored")
	model.queue_free()
	other.queue_free()
	retarget.get("_donor").queue_free()
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	expect(lab.ready_to_sample and lab.appearance.groom_backend()==null, "Independent animation lab")
	lab.select_clip(2)
	var preview: RefCounted = lab.retarget
	expect(preview != null and not preview.selected_clip().is_empty(), "Lab retarget preview")
	if preview != null:
		lab.scrub(0.4)
		expect(is_equal_approx(preview.time_seconds(),preview.duration_seconds()*0.4), "Lab phase scrub")
		(lab.morph_controls["height"] as HSlider).value = 0.3
		expect(is_equal_approx(preview.time_seconds(),preview.duration_seconds()*0.4), "Preserve phase when refitting")
		lab.select_clip(0)
		expect(preview.selected_clip().is_empty(), "Restore rest pose")
	lab.queue_free()
	await process_frame
	print("Human adaptive rig: %d passed, %d failed; %d clips sampled" % [checks-failures,failures,clip_count])
	quit(0 if failures==0 else 1)


func _check_fit(model: Node3D,skeleton: Skeleton3D,body: MeshInstance3D) -> void:
	for node: Node in model.find_children("*","MeshInstance3D",true,false):
		var part: MeshInstance3D = node as MeshInstance3D
		if part.skin == null:
			continue
		for i: int in part.skin.get_bind_count():
			var bone: int = skeleton.find_bone(part.skin.get_bind_name(i))
			var transform: Transform3D = skeleton.get_bone_global_pose(bone)*part.skin.get_bind_pose(i)
			expect(transform.is_equal_approx(Transform3D.IDENTITY), "Rest skin does not double-deform")
	var mesh: ArrayMesh = body.mesh
	var base: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var mixed: PackedVector3Array = base.duplicate()
	var shapes: Array = mesh.surface_get_blend_shape_arrays(0)
	for i: int in shapes.size():
		var w: float = body.get_blend_shape_value(i)
		if is_zero_approx(w):
			continue
		var vertices: PackedVector3Array = shapes[i][Mesh.ARRAY_VERTEX]
		for j: int in vertices.size():
			var delta: Vector3 = vertices[j]
			if mesh.get_blend_shape_mode()==Mesh.BLEND_SHAPE_MODE_NORMALIZED:
				delta -= base[j]
			mixed[j] += delta*w
	var bottom: float = INF
	for p: Vector3 in mixed:
		bottom = minf(bottom,(body.global_transform*p).y)
	expect(absf(bottom)<0.00015, "Ground contact on actual morphed vertices: " + str(bottom))
