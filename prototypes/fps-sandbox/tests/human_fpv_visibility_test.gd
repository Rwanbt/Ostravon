extends SceneTree

const Fpv = preload("res://systems/character/animation/human_fpv_visibility.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const Retarget = preload("res://systems/character/animation/human_retarget.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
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
	dna.set_morph("height",0.15)
	if expect(appearance.bind_model(model) and appearance.apply(dna),"Actual fitted human"):
		_exercise(appearance)
		appearance.apply(dna)
		_torso(appearance)
	model.free()
	print("Human FPV visibility: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _exercise(appearance: Appearance) -> void:
	var body: MeshInstance3D = appearance.body_mesh()
	var skeleton: Skeleton3D = appearance.adaptive_rig.skeleton
	var source: ArrayMesh = body.mesh
	var original: Array = source.surface_get_arrays(0)
	var original_indices: PackedInt32Array = original[Mesh.ARRAY_INDEX]
	var fpv := Fpv.new()
	if not expect(fpv.prepare(body),"Prepare real lower geometry: "+fpv.reason):
		return
	print("FPV partition: ",JSON.stringify(fpv.status()))
	var node: MeshInstance3D = fpv.node()
	expect(not node.visible and body.visible and node.get_parent()==body.get_parent(),"Hidden independent sibling")
	expect(node.skin==body.skin and node.get_node(node.skeleton)==skeleton and node.material_override==body.get_active_material(0),"Shared fitted rig and skin material")
	var arrays: Array = node.mesh.surface_get_arrays(0)
	var kept: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride: int = bones.size()/vertices.size()
	var cutoff: float = skeleton.get_bone_global_rest(skeleton.find_bone("pelvis")).origin.y+0.06
	var valid: bool = true
	for index: int in kept:
		valid = valid and vertices[index].y<=cutoff+0.00001
		for slot: int in stride:
			var j: int = index*stride+slot
			if weights[j]>0.0:
				var name: String = body.skin.get_bind_name(bones[j])
				if name.is_empty():
					name = skeleton.get_bone_name(body.skin.get_bind_bone(bones[j]))
				valid = valid and Fpv.ALLOWED.has(name)
	expect(valid and kept.size()<original_indices.size() and kept.size()>300,"No retained triangle has head/torso/arm influence")
	expect(body.mesh==source and source.surface_get_arrays(0)[Mesh.ARRAY_INDEX]==original_indices and node.mesh.get_blend_shape_count()==0,"Source unchanged, fixed morph mesh")
	var camera := Camera3D.new()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(camera)
	camera.make_current()
	camera.position = Vector3(0,1.65,0)
	camera.near = 0.05
	expect(fpv.update(camera,true) and node.visible,"Standing eye position permitted")
	var derived: Mesh = node.mesh
	var thigh: int = skeleton.find_bone("thigh_l")
	skeleton.set_bone_pose_rotation(thigh,skeleton.get_bone_pose_rotation(thigh)*Quaternion(Vector3.RIGHT,0.2))
	skeleton.force_update_all_bone_transforms()
	var posed: bool = fpv.update(camera,true)
	expect(posed and node.mesh==derived,"Pose reuses derived mesh: "+fpv.reason)
	camera.position = Vector3(0,0.4,0)
	expect(not fpv.update(camera,true) and not node.visible and fpv.reason=="near_plane_guard","Near leg guard")
	camera.position = Vector3(0,1.65,0)
	expect(not fpv.update(camera,false) and not node.visible,"Ineligible motion hides")
	var recovered: bool = fpv.update(camera,true)
	expect(recovered,"Reeligible motion recovers: "+fpv.reason)
	var index: int = body.find_blend_shape_by_name("height_max")
	body.set_blend_shape_value(index,0.3)
	expect(not fpv.update(camera,true) and not node.visible,"Changed morphology invalidates")
	fpv.clear()
	expect(fpv.node()==null and not is_instance_valid(node) and body.visible,"Clear only owned geometry")
	camera.free()

func _torso(appearance: Appearance) -> void:
	var body: MeshInstance3D = appearance.body_mesh()
	var skeleton: Skeleton3D = appearance.adaptive_rig.skeleton
	skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()
	var legs := Fpv.new()
	var torso := Fpv.new()
	if not expect(legs.prepare(body) and torso.prepare(body,Fpv.TORSO_LEGS),"Both isolated candidates: "+torso.reason):
		legs.clear()
		torso.clear()
		return
	var report: Dictionary = torso.status()
	print("FPV torso partition: ",JSON.stringify(report))
	var leg_indices: PackedInt32Array = legs.node().mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var arrays: Array = torso.node().mesh.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride: int = bones.size()/vertices.size()
	var triangle_set: Dictionary = {}
	var valid: bool = true
	var spine: bool = false
	for i: int in range(0,indices.size(),3):
		triangle_set[Vector3i(indices[i],indices[i+1],indices[i+2])] = true
	for index: int in indices:
		valid = valid and vertices[index].y<=report.cutoff_m+0.00001
		for slot: int in stride:
			var j: int = index*stride+slot
			if weights[j]>0.0:
				var name: String = body.skin.get_bind_name(bones[j])
				if name.is_empty():
					name = skeleton.get_bone_name(body.skin.get_bind_bone(bones[j]))
				valid = valid and (Fpv.ALLOWED.has(name) or Fpv.TORSO_JOINTS.has(name))
				spine = spine or Fpv.TORSO_JOINTS.has(name)
	var nested: bool = true
	for i: int in range(0,leg_indices.size(),3):
		nested = nested and triangle_set.has(Vector3i(leg_indices[i],leg_indices[i+1],leg_indices[i+2]))
	expect(valid and spine and nested and indices.size()>leg_indices.size(),"Torso adds spine geometry, retains legs, excludes head/neck/arms")
	expect(report.torso and not report.arms and not legs.status().torso,"Explicit opt-in contract")
	var camera := Camera3D.new()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(camera)
	camera.make_current()
	camera.near = 0.05
	camera.position = Vector3(0,1.68,0)
	var accepted: int = 0
	for pitch: float in [0.0,-30.0,-60.0,-85.0]:
		camera.rotation_degrees.x = pitch
		var ok: bool = torso.update(camera,true)
		accepted += int(ok)
		print("Torso pitch ",pitch," eligible=",ok," reason=",torso.reason)
	expect(accepted==4,"Standing eye pitch sweep permits torso")
	var mesh: Mesh = torso.node().mesh
	var spine_index: int = skeleton.find_bone("spine_02")
	skeleton.set_bone_pose_rotation(spine_index,skeleton.get_bone_pose_rotation(spine_index)*Quaternion(Vector3.RIGHT,0.12))
	skeleton.force_update_all_bone_transforms()
	expect(torso.update(camera,true) and torso.node().mesh==mesh,"Resident torso follows pose")
	camera.position = Vector3(0,1.15,0)
	camera.rotation_degrees.x = 0
	expect(not torso.update(camera,true) and torso.reason=="near_plane_guard" and not torso.node().visible,"Camera inside torso fails closed")
	camera.position = Vector3(0,1.68,0)
	expect(not torso.update(camera,false) and not torso.node().visible,"Caller disallows unsupported/armed pose")
	expect(torso.update(camera,true),"Torso recovers after guard")
	# Real donor samples, nominal controller eye heights (1.8/1.1 - 0.12m).
	# Diagnostic eligibility only; not a full playable camera-effects test.
	var retarget := Retarget.new()
	if expect(retarget.bind(root,skeleton),"Bind actual donor for torso eligibility sweep"):
		for clip: StringName in [&"Walk",&"Crouch_Fwd"]:
			if not expect(retarget.select_clip(clip),"Select "+str(clip)):
				continue
			camera.position = Vector3(0,0.98 if clip==&"Crouch_Fwd" else 1.68,0)
			camera.fov = 75.0
			camera.rotation_degrees.x = -60.0
			var eligible: int = 0
			var consistent: bool = true
			for i: int in 8:
				consistent = retarget.sample(retarget.duration_seconds()*float(i)/8.0) and consistent
				var ok: bool = torso.update(camera,true)
				eligible += int(ok)
				consistent = consistent and torso.node().visible==ok and (ok or torso.reason=="near_plane_guard")
			expect(consistent,"Donor pose sweep fail-closed: "+str(clip))
			print("Torso donor eligibility ",clip,": ",eligible,"/8")
		retarget._donor.free()
	body.set_blend_shape_value(body.find_blend_shape_by_name("height_max"),0.4)
	expect(not torso.update(camera,true) and not torso.node().visible,"Torso invalidates changed morph")
	expect(not torso.prepare(body,99) and torso.node()==null,"Unknown mode fails closed")
	legs.clear()
	torso.clear()
	camera.free()
