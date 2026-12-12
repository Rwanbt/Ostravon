extends RefCounted
## Experimental fixed-morphology FPV skin. Original avatar and
## CharacterVisual remain untouched. Caller chooses eligible motion and hides
## the full avatar (including face/hair) separately. Never a weapon-arm rig.
const MAX_VERTICES: int = 32768
const MAX_INDICES: int = 196608
const MAX_SHAPES: int = 512
const ALLOWED: Array[String] = ["pelvis","thigh_l","calf_l","foot_l","ball_l","thigh_r","calf_r","foot_r","ball_r"]
const LEGS: int = 0
const TORSO_LEGS: int = 1
const TORSO_JOINTS: Array[String] = ["spine_01","spine_02","spine_03"]
const NECK_MARGIN_M: float = 0.08
const CAMERA_MARGIN_M: float = 0.025
const SkinSurface = preload("res://systems/character/groom/anatomy/body_skin_surface.gd")
var _body: MeshInstance3D
var _skeleton: Skeleton3D
var _source: ArrayMesh
var _skin: Skin
var _mesh_node: MeshInstance3D
var _morphs: PackedFloat32Array
var _binds: Dictionary = {}
var _boxes: Dictionary = {}
var _stats: Dictionary = {}
var _mode: int = LEGS
var reason: String = ""

func node() -> MeshInstance3D:
	return _mesh_node if is_instance_valid(_mesh_node) else null

func status() -> Dictionary:
	var result: Dictionary = _stats.duplicate()
	result.reason = reason
	result.visible = is_instance_valid(_mesh_node) and _mesh_node.visible
	return result

## Derive a separate index buffer. All three vertices of a retained triangle
## must be below the anatomical cutoff and exclusively weighted to the
## permitted joints. The default legs path remains unchanged. The torso
## candidate excludes clavicles, arms, neck and head, even at tiny weights.
## Mixed boundary triangles are dropped, not stretched or collapsed.
func prepare(body: MeshInstance3D, mode: int = LEGS) -> bool:
	clear()
	if mode not in [LEGS,TORSO_LEGS]:
		return _reject("mode_unsupported")
	if not is_instance_valid(body) or not body.is_inside_tree() or not body.mesh is ArrayMesh or body.mesh.get_surface_count()!=1 or body.skin==null:
		return _reject("body_unsupported")
	var skeleton: Skeleton3D = body.get_node_or_null(body.skeleton) as Skeleton3D
	if skeleton==null or not body.global_transform.is_equal_approx(skeleton.global_transform):
		return _reject("bind_space_unsupported")
	var mesh: ArrayMesh = body.mesh
	if mesh.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES or mesh.get_blend_shape_count()>MAX_SHAPES:
		return _reject("surface_unsupported")
	var arrays: Array = mesh.surface_get_arrays(0)
	if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or not arrays[Mesh.ARRAY_INDEX] is PackedInt32Array or not arrays[Mesh.ARRAY_BONES] is PackedInt32Array or not arrays[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array:
		return _reject("skin_arrays_unsupported")
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	if vertices.is_empty() or vertices.size()>MAX_VERTICES or indices.is_empty() or indices.size()>MAX_INDICES or indices.size()%3!=0 or bones.size()!=weights.size():
		return _reject("geometry_budget")
	var stride: int = bones.size()/vertices.size()
	if stride not in [4,8] or stride*vertices.size()!=bones.size():
		return _reject("skin_stride")
	var pelvis: int = skeleton.find_bone("pelvis")
	if pelvis<0:
		return _reject("pelvis_missing")
	var names: Array[String] = []
	var binds: Dictionary = {}
	for index: int in body.skin.get_bind_count():
		var bone: int = body.skin.get_bind_bone(index)
		var name: String = body.skin.get_bind_name(index)
		if not name.is_empty():
			bone = skeleton.find_bone(name)
		if bone<0 or bone>=skeleton.get_bone_count():
			return _reject("bind_missing")
		name = skeleton.get_bone_name(bone)
		var bind_pose: Transform3D = body.skin.get_bind_pose(index)
		var rest: Transform3D = skeleton.get_bone_global_rest(bone)
		if not bind_pose.is_finite() or not (rest*bind_pose).is_equal_approx(Transform3D.IDENTITY):
			return _reject("bind_mismatch")
		names.append(name)
		binds[index] = {"bone":bone,"bind":bind_pose,"rest":rest}
	# Snapshot actual morphology, including normals and tangents. Use the
	# same normalized/relative blend convention as the imported foundation.
	var morphs: PackedFloat32Array = SkinSurface.morph_weights(body)
	var baked: Array = _bake_arrays(mesh,arrays,morphs)
	if baked.is_empty():
		return _reject("morph_unsupported")
	var fitted: PackedVector3Array = baked[Mesh.ARRAY_VERTEX]
	var cutoff: float = skeleton.get_bone_global_rest(pelvis).origin.y+0.06
	var allowed_names: Array[String] = ALLOWED.duplicate()
	if mode==TORSO_LEGS:
		var neck: int = skeleton.find_bone("neck_01")
		if neck<0:
			return _reject("neck_missing")
		for name: String in TORSO_JOINTS:
			if skeleton.find_bone(name)<0:
				return _reject("spine_missing")
		var upper: float = skeleton.get_bone_global_rest(neck).origin.y-NECK_MARGIN_M
		if not is_finite(upper) or upper<=cutoff+0.10:
			return _reject("torso_cutoff_invalid")
		cutoff = upper
		allowed_names.append_array(TORSO_JOINTS)
	var allowed := PackedByteArray()
	allowed.resize(vertices.size())
	for i: int in vertices.size():
		var eligible: bool = vertices[i].is_finite() and fitted[i].is_finite() and vertices[i].y<=cutoff and fitted[i].y<=cutoff
		var sum: float = 0.0
		for slot: int in stride:
			var j: int = i*stride+slot
			var weight: float = weights[j]
			if not is_finite(weight) or weight<0.0 or (weight>0.0 and (bones[j]<0 or bones[j]>=names.size())):
				return _reject("invalid_weights")
			sum += weight
			if weight>0.0 and not allowed_names.has(names[bones[j]]):
				eligible = false
		if absf(sum-1.0)>0.001:
			return _reject("unnormalized_weights")
		allowed[i] = int(eligible)
	var kept := PackedInt32Array()
	var used: Dictionary = {}
	for i: int in range(0,indices.size(),3):
		var a: int = indices[i]
		var b: int = indices[i+1]
		var c: int = indices[i+2]
		if mini(a,mini(b,c))<0 or maxi(a,maxi(b,c))>=vertices.size():
			return _reject("invalid_index")
		if allowed[a] and allowed[b] and allowed[c]:
			kept.append_array(PackedInt32Array([a,b,c]))
			used[a] = true
			used[b] = true
			used[c] = true
	if kept.size()<300 or kept.size()>=indices.size():
		return _reject("empty_or_unpartitioned")
	var boxes: Dictionary = {}
	for i: int in used:
		for slot: int in stride:
			var j: int = i*stride+slot
			if weights[j]<=0.0:
				continue
			var index: int = bones[j]
			boxes[index] = boxes[index].expand(fitted[i]) if boxes.has(index) else AABB(fitted[i],Vector3.ZERO)
	baked[Mesh.ARRAY_INDEX] = kept
	var derived := ArrayMesh.new()
	var flags: int = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if stride==8 else 0
	derived.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,baked,[],{},flags)
	if derived.get_surface_count()!=1 or derived.surface_get_array_index_len(0)!=kept.size():
		return _reject("derived_mesh_failed")
	_body = body
	_skeleton = skeleton
	_source = mesh
	_skin = body.skin
	_morphs = morphs
	_binds = binds
	_boxes = boxes
	_mode = mode
	_mesh_node = MeshInstance3D.new()
	_mesh_node.name = "ExperimentalFpvTorsoLegs" if mode==TORSO_LEGS else "ExperimentalFpvLegs"
	_mesh_node.mesh = derived
	_mesh_node.skin = _skin
	_mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_node.hide()
	body.get_parent().add_child(_mesh_node)
	_mesh_node.transform = body.transform
	_mesh_node.skeleton = _mesh_node.get_path_to(skeleton)
	_mesh_node.material_override = body.get_active_material(0)
	_stats = {"retained_triangles":kept.size()/3,"source_triangles":indices.size()/3,
		"retained_vertices":used.size(),"source_vertices":vertices.size(),"joints":boxes.size(),"arms":false,
		"mode":mode,"torso":mode==TORSO_LEGS,"cutoff_m":cutoff}
	reason = "prepared_hidden"
	return true

static func _bake_arrays(mesh: ArrayMesh, source: Array, morphs: PackedFloat32Array) -> Array:
	# Reject custom formats rather than silently dropping vertex attributes.
	for i: int in range(Mesh.ARRAY_CUSTOM0,Mesh.ARRAY_CUSTOM3+1):
		if source[i]!=null:
			return []
	var result: Array = source.duplicate()
	var positions: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	if not source[Mesh.ARRAY_NORMAL] is PackedVector3Array:
		return []
	var normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = source[Mesh.ARRAY_TANGENT] if source[Mesh.ARRAY_TANGENT] is PackedFloat32Array else PackedFloat32Array()
	if normals.size()!=positions.size() or (not tangents.is_empty() and tangents.size()!=positions.size()*4):
		return []
	var p: PackedVector3Array = positions.duplicate()
	var n: PackedVector3Array = normals.duplicate()
	var t: PackedFloat32Array = tangents.duplicate()
	var shapes: Array = mesh.surface_get_blend_shape_arrays(0)
	if shapes.size()!=morphs.size():
		return []
	var normalized: bool = mesh.get_blend_shape_mode()==Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for shape: int in shapes.size():
		var weight: float = morphs[shape]
		if not is_finite(weight) or weight<0.0 or weight>1.0:
			return []
		if weight==0.0:
			continue
		var values: Array = shapes[shape]
		var sp: PackedVector3Array = values[Mesh.ARRAY_VERTEX]
		var sn: PackedVector3Array = values[Mesh.ARRAY_NORMAL]
		var st: PackedFloat32Array = values[Mesh.ARRAY_TANGENT] if values[Mesh.ARRAY_TANGENT] is PackedFloat32Array else PackedFloat32Array()
		if sp.size()!=p.size() or sn.size()!=n.size() or st.size()!=t.size():
			return []
		for i: int in p.size():
			p[i] += (sp[i]-positions[i] if normalized else sp[i])*weight
			n[i] += (sn[i]-normals[i] if normalized else sn[i])*weight
		for i: int in t.size():
			# Tangent handedness is a sign, not an interpolated direction.
			if i%4!=3:
				t[i] += (st[i]-tangents[i] if normalized else st[i])*weight
	for i: int in p.size():
		if not p[i].is_finite() or not n[i].is_finite() or n[i].length_squared()<0.000001:
			return []
		n[i] = n[i].normalized()
	for i: int in range(0,t.size(),4):
		var tangent := Vector3(t[i],t[i+1],t[i+2])
		if not tangent.is_finite() or tangent.length_squared()<0.000001:
			return []
		tangent = tangent.normalized()
		t[i] = tangent.x
		t[i+1] = tangent.y
		t[i+2] = tangent.z
	result[Mesh.ARRAY_VERTEX] = p
	result[Mesh.ARRAY_NORMAL] = n
	if not t.is_empty():
		result[Mesh.ARRAY_TANGENT] = t
	return result

## Conservative guard: skinning is a convex blend of transformed vertices.
## Union each influencing joint's retained bind-space box in world space.
## Reject stale morph/rig or a near-plane-sized sphere touching that union.
## Torso opt-in uses a tighter conservative camera-local near-volume bound.
## Caller must additionally exclude weapon/arm alignment and unsupported poses.
func update(camera: Camera3D, allowed_pose: bool) -> bool:
	if not is_instance_valid(_mesh_node) or not is_instance_valid(_body) or not is_instance_valid(_skeleton):
		return _reject("not_prepared")
	_mesh_node.hide()
	if not allowed_pose:
		return _reject("pose_not_eligible")
	if not is_instance_valid(camera) or not camera.is_inside_tree() or not camera.is_current() or camera.get_world_3d()!=_body.get_world_3d() or _body.mesh!=_source or _body.skin!=_skin or SkinSurface.morph_weights(_body)!=_morphs or not _body.global_transform.is_equal_approx(_skeleton.global_transform):
		return _reject("stale_or_camera")
	_mesh_node.transform = _body.transform
	var camera_transform: Transform3D = camera.get_camera_transform()
	if not camera_transform.is_finite() or not camera_transform.basis.is_equal_approx(camera_transform.basis.orthonormalized()):
		return _reject("camera_invalid")
	var to_camera: Transform3D = camera_transform.affine_inverse()
	var union: AABB
	var camera_union: AABB
	var first: bool = true
	for index: int in _boxes:
		var bind: Dictionary = _binds[index]
		if not _skin.get_bind_pose(index).is_equal_approx(bind.bind) or not _skeleton.get_bone_global_rest(bind.bone).is_equal_approx(bind.rest):
			return _reject("stale_rig")
		var transform: Transform3D = _skeleton.global_transform*_skeleton.get_bone_global_pose(bind.bone)*bind.bind
		if not transform.is_finite() or transform.basis.determinant()<=0.000001:
			return _reject("invalid_pose")
		var bounds: AABB = _boxes[index]
		for corner: int in 8:
			var point: Vector3 = transform*bounds.get_endpoint(corner)
			var camera_point: Vector3 = to_camera*point
			union = AABB(point,Vector3.ZERO) if first else union.expand(point)
			camera_union = AABB(camera_point,Vector3.ZERO) if first else camera_union.expand(camera_point)
			first = false
	if first:
		return _reject("empty_bounds")
	union = union.grow(0.005)
	var origin: Vector3 = camera_transform.origin
	var viewport: Vector2 = camera.get_viewport().get_visible_rect().size
	if not origin.is_finite() or viewport.x<=0.0 or viewport.y<=0.0 or not is_finite(camera.near) or camera.near<=0.0:
		return _reject("camera_invalid")
	var radius: float = 0.0
	# Include the camera itself and the entire near rectangle. Their convex
	# hull (plus margin) is contained in this camera-space AABB.
	var near_volume := AABB(Vector3.ZERO,Vector3.ZERO)
	for corner: Vector2 in [Vector2.ZERO,Vector2(viewport.x,0),Vector2(0,viewport.y),viewport]:
		var point: Vector3 = camera.project_position(corner,camera.near)
		if not point.is_finite():
			return _reject("camera_projection_invalid")
		radius = maxf(radius,origin.distance_to(point))
		near_volume = near_volume.expand(to_camera*point)
	if _mode==TORSO_LEGS:
		if camera_union.grow(0.005).intersects(near_volume.grow(CAMERA_MARGIN_M)):
			return _reject("near_plane_guard")
	else:
		var closest: Vector3 = origin.clamp(union.position,union.end)
		if origin.distance_to(closest)<=radius+0.02:
			return _reject("near_plane_guard")
	_mesh_node.material_override = _body.get_active_material(0)
	_mesh_node.show()
	reason = ""
	return true

func _reject(message: String) -> bool:
	reason = message
	if is_instance_valid(_mesh_node):
		_mesh_node.hide()
	return false

func clear() -> void:
	if is_instance_valid(_mesh_node):
		_mesh_node.free()
	_mesh_node = null
	_body = null
	_skeleton = null
	_source = null
	_skin = null
	_morphs = PackedFloat32Array()
	_binds.clear()
	_boxes.clear()
	_stats.clear()
	_mode = LEGS
	reason = ""
