extends RefCounted
## CPU reference for the imported body's linear blend skinning. Vertices
## already include morphs; Skin inverse binds must match the fitted rest rig.
const PoseFrame = preload("res://systems/character/human_pose_frame.gd")
const WEIGHT_TOLERANCE: float = 0.0001

var _body: WeakRef
var _mesh: ArrayMesh
var _skin: Skin
var _morphs: PackedFloat32Array
var _rest_vertices: PackedVector3Array
var _reference_normals: PackedVector3Array
var _bones: PackedInt32Array
var _weights: PackedFloat32Array
var _stride: int
var _names: Array[StringName] = []
var _binds: Array[Transform3D] = []
var _rest: Dictionary[StringName,Transform3D] = {}


static func morph_weights(body: MeshInstance3D) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	result.resize(body.mesh.get_blend_shape_count())
	for i: int in result.size():
		result[i] = body.get_blend_shape_value(i)
	return result


func prepare(body: MeshInstance3D, frame: PoseFrame, vertices: PackedVector3Array, normals: PackedVector3Array, morphs: PackedFloat32Array) -> bool:
	if not is_instance_valid(body) or frame==null or body.skin==null or not body.mesh is ArrayMesh:
		return false
	var skeleton: Skeleton3D = body.get_node_or_null(body.skeleton) as Skeleton3D
	if skeleton==null or morph_weights(body)!=morphs:
		return false
	var arrays: Array = body.mesh.surface_get_arrays(0)
	if not arrays[Mesh.ARRAY_BONES] is PackedInt32Array or not arrays[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array:
		return false
	_bones = arrays[Mesh.ARRAY_BONES]
	_weights = arrays[Mesh.ARRAY_WEIGHTS]
	if vertices.is_empty() or normals.size()!=vertices.size() or _bones.size()!=_weights.size():
		return false
	_stride = _bones.size()/vertices.size()
	if (_stride!=4 and _stride!=8) or _stride*vertices.size()!=_bones.size():
		return false
	_names.clear()
	_binds.clear()
	_rest.clear()
	for i: int in body.skin.get_bind_count():
		var name: StringName = body.skin.get_bind_name(i)
		if name.is_empty():
			var index: int = body.skin.get_bind_bone(i)
			if index<0 or index>=skeleton.get_bone_count():
				return false
			name = skeleton.get_bone_name(index)
		var inverse_bind: Transform3D = body.skin.get_bind_pose(i)
		if not frame.rest.has(name) or not frame.pose.has(name) or not inverse_bind.is_finite():
			return false
		# This canonical rig has the same body and skeleton bind space.
		# Reject a differently transformed rig rather than silently skin it wrong.
		if not (frame.rest[name]*inverse_bind).is_equal_approx(Transform3D.IDENTITY):
			return false
		_names.append(name)
		_binds.append(inverse_bind)
		_rest[name] = frame.rest[name]
	for vertex: int in vertices.size():
		var sum: float = 0.0
		for influence: int in _stride:
			var i: int = vertex*_stride+influence
			var weight: float = _weights[i]
			if not is_finite(weight) or weight<0.0 or (weight>0.0 and (_bones[i]<0 or _bones[i]>=_names.size())):
				return false
			sum += weight
		if absf(sum-1.0)>WEIGHT_TOLERANCE:
			return false
	_body = weakref(body)
	_mesh = body.mesh
	_skin = body.skin
	_morphs = morphs
	_rest_vertices = vertices
	_reference_normals = normals
	return true


## No pose accumulation; each result starts from the same morphed bind vertices.
func evaluate(frame: PoseFrame) -> Dictionary:
	if frame==null or _body==null:
		return {}
	var body: MeshInstance3D = _body.get_ref() as MeshInstance3D
	if body==null or body.mesh!=_mesh or body.skin!=_skin or morph_weights(body)!=_morphs:
		return {}
	var transforms: Array[Transform3D] = []
	for i: int in _names.size():
		var name: StringName = _names[i]
		if not frame.rest.has(name) or not frame.pose.has(name) or not frame.rest[name].is_equal_approx(_rest[name]):
			return {}
		if not body.skin.get_bind_pose(i).is_equal_approx(_binds[i]):
			return {}
		var transform: Transform3D = frame.pose[name]*_binds[i]
		if not transform.is_finite() or transform.basis.determinant()<=0.000001:
			return {}
		transforms.append(transform)
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	positions.resize(_rest_vertices.size())
	normals.resize(_rest_vertices.size())
	for vertex: int in positions.size():
		var position := Vector3.ZERO
		var normal := Vector3.ZERO
		var rest: Vector3 = _rest_vertices[vertex]
		var reference: Vector3 = _reference_normals[vertex]
		for influence: int in _stride:
			var i: int = vertex*_stride+influence
			var weight: float = _weights[i]
			if weight==0.0:
				continue
			var transform: Transform3D = transforms[_bones[i]]
			position += (transform*rest)*weight
			# Orientation reference only; actual contact normals are geometric.
			normal += (transform.basis*reference)*weight
		if not position.is_finite() or not normal.is_finite():
			return {}
		positions[vertex] = position
		normals[vertex] = normal.normalized()
	return {"positions":positions,"normals":normals}


static func evaluate_roots(vertices: PackedVector3Array, triangles: PackedInt32Array, weights: PackedVector3Array) -> Dictionary:
	if vertices.is_empty() or weights.is_empty() or triangles.size()!=weights.size()*3:
		return {}
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var frames: Array[Basis] = []
	for i: int in weights.size():
		var indices := Vector3i(triangles[i*3],triangles[i*3+1],triangles[i*3+2])
		var bary: Vector3 = weights[i]
		if mini(indices.x,mini(indices.y,indices.z))<0 or maxi(indices.x,maxi(indices.y,indices.z))>=vertices.size():
			return {}
		if not bary.is_finite() or minf(bary.x,minf(bary.y,bary.z))<0.0 or absf(bary.x+bary.y+bary.z-1.0)>0.00001:
			return {}
		var a: Vector3 = vertices[indices.x]
		var b: Vector3 = vertices[indices.y]
		var c: Vector3 = vertices[indices.z]
		var normal: Vector3 = (c-a).cross(b-a).normalized()
		var tangent: Vector3 = (b-a).normalized()
		if normal.length_squared()<0.5 or tangent.length_squared()<0.5:
			return {}
		positions.append(a*bary.x+b*bary.y+c*bary.z)
		normals.append(normal)
		frames.append(Basis(tangent,normal,tangent.cross(normal).normalized()))
	return {"positions":positions,"normals":normals,"frames":frames}
