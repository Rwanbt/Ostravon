extends SceneTree

const Fpv = preload("res://systems/character/animation/human_fpv_visibility.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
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
