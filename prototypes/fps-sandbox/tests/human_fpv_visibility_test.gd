extends SceneTree

const Fpv = preload("res://systems/character/animation/human_fpv_visibility.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const Retarget = preload("res://systems/character/animation/human_retarget.gd")
const Bridge = preload("res://systems/character/animation/human_live_pose_bridge.gd")
const VISUAL: PackedScene = preload("res://player/character_visual.tscn")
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
		appearance.apply(dna)
		_body_with_arms(appearance,model)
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

func _body_with_arms(appearance: Appearance, model: Node3D) -> void:
	var body: MeshInstance3D = appearance.body_mesh()
	var skeleton: Skeleton3D = appearance.adaptive_rig.skeleton
	skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()
	var torso := Fpv.new()
	var full := Fpv.new()
	if not expect(torso.prepare(body,Fpv.TORSO_LEGS) and full.prepare(body,Fpv.BODY_BELOW_NECK),"Prepare separate full candidate: "+full.reason):
		torso.clear()
		full.clear()
		return
	var report: Dictionary = full.status()
	print("FPV body partition: ",JSON.stringify(report))
	var source: ArrayMesh = body.mesh
	var original: Array = source.surface_get_arrays(0)
	var arrays: Array = full.node().mesh.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var source_indices: PackedInt32Array = original[Mesh.ARRAY_INDEX]
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var neutral: PackedVector3Array = original[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride: int = bones.size()/positions.size()
	var allowed: Array[String] = Fpv.ALLOWED.duplicate()
	allowed.append_array(Fpv.TORSO_JOINTS)
	allowed.append_array(Fpv.ARM_JOINTS)
	var valid := PackedByteArray()
	valid.resize(positions.size())
	var hands: Dictionary = {}
	for index: int in positions.size():
		var ok: bool = positions[index].y<=report.cutoff_m and neutral[index].y<=report.cutoff_m
		for slot: int in stride:
			var j: int = index*stride+slot
			if weights[j]>0.0:
				var name: String = body.skin.get_bind_name(bones[j])
				if name.is_empty():
					name = skeleton.get_bone_name(body.skin.get_bind_bone(bones[j]))
				ok = ok and allowed.has(name)
		valid[index] = int(ok)
	var expected := PackedInt32Array()
	for i: int in range(0,source_indices.size(),3):
		if valid[source_indices[i]] and valid[source_indices[i+1]] and valid[source_indices[i+2]]:
			expected.append_array(source_indices.slice(i,i+3))
	expect(indices==expected,"Exact triangle eligibility for complete source index buffer")
	for index: int in indices:
		for slot: int in stride:
			var j: int = index*stride+slot
			if weights[j]>0.0:
				var name: String = body.skin.get_bind_name(bones[j])
				if name.is_empty():
					name = skeleton.get_bone_name(body.skin.get_bind_bone(bones[j]))
				if name in ["hand_l","hand_r","index_03_l","index_03_r"]:
					hands[name] = true
	expect(hands.size()==4 and report.arms and report.arm_vertices>0,"Both hands and distal finger joints retained")
	var subset: PackedInt32Array = torso.node().mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var cursor: int = 0
	for i: int in range(0,indices.size(),3):
		if cursor<subset.size() and indices[i]==subset[cursor] and indices[i+1]==subset[cursor+1] and indices[i+2]==subset[cursor+2]:
			cursor += 3
	expect(cursor==subset.size() and indices.size()>subset.size(),"Torso triangles retained without change")
	expect(not report.cut_capped and report.indexed_cut_edges>0,"Open cut explicitly measured")
	expect(body.mesh==source and body.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]==source_indices,"Original mesh unchanged")
	var camera := Camera3D.new()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(camera)
	camera.make_current()
	camera.near = 0.05
	camera.fov = 75.0
	camera.position = Vector3(0,1.68,0)
	expect(full.update(camera,true),"Standing camera eligibility")
	# In rest pose the hand is outside the torso bounds. The new guard must
	# still reject when the camera intersects the hand's retained geometry.
	camera.position = skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("hand_l")).origin)
	expect(not full.update(camera,true) and full.reason=="near_plane_guard" and not full.node().visible,"Near hand rejected")
	expect(torso.update(camera,true),"Hand guard covers geometry outside torso")
	torso.clear()
	# Actual CharacterVisual animation tree and live bridge, not direct
	# bone rotations. Mirror the playable lab's ModelFacing hierarchy.
	var visual: CharacterVisual = VISUAL.instantiate()
	root.add_child(visual)
	visual.set_view(CharacterVisual.View.LOWER_BODY)
	visual.set_weapon_facing(false)
	model.reparent(visual.get_node("Body/RollPivot/ModelFacing"),false)
	model.transform = Transform3D.IDENTITY
	var bridge := Bridge.new()
	if expect(bridge.bind(visual.get_skeleton(),skeleton),"Bind live unarmed CharacterVisual"):
		var mesh: Mesh = full.node().mesh
		for spec: Array in [["Idle",CharacterVisual.Motion.GROUND,0.0,false,1.68],["Walk",CharacterVisual.Motion.GROUND,0.975,false,1.68],["Jog",CharacterVisual.Motion.GROUND,4.0,false,1.68],["Sprint",CharacterVisual.Motion.GROUND,7.0,true,1.68],["Crouch",CharacterVisual.Motion.CROUCH,0.75,false,0.98]]:
			camera.position = Vector3(0,spec[4],0)
			camera.rotation_degrees.x = -60.0
			var accepted: int = 0
			var consistent: bool = true
			var elapsed: int = 0
			var oracle_safe: bool = true
			var sampled_overlaps: int = 0
			var sampled_rejects: int = 0
			for i: int in 60:
				visual.present(spec[1],Vector3(0,0,-spec[2]),spec[3],0.0,1.0/60.0)
				consistent = bridge.apply() and consistent
				var started: int = Time.get_ticks_usec()
				var ok: bool = full.update(camera,true)
				elapsed += Time.get_ticks_usec()-started
				accepted += int(ok)
				consistent = consistent and full.node().visible==ok and (ok or full.reason=="near_plane_guard") and full.node().mesh==mesh
				if i%15==0:
					var overlap: bool = _skinned_triangle_overlap(body,skeleton,arrays,camera)
					oracle_safe = oracle_safe and (not ok or not overlap)
					sampled_overlaps += int(overlap)
					sampled_rejects += int(not ok)
			expect(consistent,"Live "+str(spec[0])+" safe eligibility and mesh reuse")
			expect(oracle_safe,"Independent skinned triangle bounds confirm accepted "+str(spec[0])+" samples")
			print("FPV full live ",spec[0]," clip=",visual.get_requested_clip()," eligible=",accepted,"/60 guard_mean_us=",elapsed/60.0," exact_triangle_aabb_overlap_samples=",sampled_overlaps,"/4 rejected_samples=",sampled_rejects,"/4")
	expect(not full.update(camera,false) and not full.node().visible,"Unsupported armed or acrobatic state fails closed")
	body.set_blend_shape_value(body.find_blend_shape_by_name("height_max"),0.4)
	expect(not full.update(camera,true) and not full.node().visible,"Full mode rejects stale morph")
	full.clear()
	model.reparent(root,false)
	visual.free()
	camera.free()

## Independent CPU reference of actual blended vertices. This is diagnostic
## only: per-triangle AABBs can still overestimate intersection.
func _skinned_triangle_overlap(body: MeshInstance3D, skeleton: Skeleton3D, arrays: Array, camera: Camera3D) -> bool:
	var to_camera: Transform3D = camera.get_camera_transform().affine_inverse()
	var transforms: Array[Transform3D] = []
	for i: int in body.skin.get_bind_count():
		var bone: int = body.skin.get_bind_bone(i)
		var name: String = body.skin.get_bind_name(i)
		if not name.is_empty():
			bone = skeleton.find_bone(name)
		transforms.append(to_camera*skeleton.global_transform*skeleton.get_bone_global_pose(bone)*body.skin.get_bind_pose(i))
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var stride: int = bones.size()/vertices.size()
	var posed := PackedVector3Array()
	posed.resize(vertices.size())
	for i: int in vertices.size():
		var position: Vector3 = Vector3.ZERO
		for slot: int in stride:
			var j: int = i*stride+slot
			if weights[j]>0.0:
				position += (transforms[bones[j]]*vertices[i])*weights[j]
		posed[i] = position
	var size: Vector2 = camera.get_viewport().get_visible_rect().size
	var guarded := AABB(Vector3.ZERO,Vector3.ZERO)
	for corner: Vector2 in [Vector2.ZERO,Vector2(size.x,0),Vector2(0,size.y),size]:
		guarded = guarded.expand(to_camera*camera.project_position(corner,camera.near))
	guarded = guarded.grow(Fpv.CAMERA_MARGIN_M)
	for i: int in range(0,indices.size(),3):
		var box := AABB(posed[indices[i]],Vector3.ZERO)
		box = box.expand(posed[indices[i+1]]).expand(posed[indices[i+2]])
		if box.intersects(guarded):
			return true
	return false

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
