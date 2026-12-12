extends RefCounted
## Canonical body triangle indices + barycentric weights. This table is not
## interchangeable with the V7 follicle IDs. Sampling is a qualification tool.
const Mask=preload("res://systems/character/groom/anatomy/scalp_mask.gd")
const SEED: int=65521
const VERSION: int=1
const MIN_SPACING: float=0.0035
const CANONICAL_PATH: String="res://assets/characters/human/hair/scalp_roots_v1.json"
const CANONICAL_COUNT: int=768
var _bound_mesh: ArrayMesh
var triangles: PackedInt32Array
var weights: PackedVector3Array

func build(mesh: ArrayMesh,count: int) -> bool:
	if mesh==null or mesh.get_surface_count()!=1 or count<1 or count>4096:
		return false
	var arrays: Array=mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var candidates:=PackedInt32Array()
	var cumulative:=PackedFloat64Array()
	var total: float=0.0
	for offset: int in range(0,indices.size(),3):
		var a: Vector3=vertices[indices[offset]]
		var b: Vector3=vertices[indices[offset+1]]
		var c: Vector3=vertices[indices[offset+2]]
		# Include only fully permitted triangles; no root can lie in a partially
		# excluded triangle along the forehead/ear boundary.
		if minf(Mask.signed_margin(a),minf(Mask.signed_margin(b),Mask.signed_margin(c)))<0.0:
			continue
		var area: float=(b-a).cross(c-a).length()*0.5
		if area<0.000000001:
			continue
		total+=area
		candidates.append(offset)
		cumulative.append(total)
	if candidates.is_empty():
		return false
	var rng:=RandomNumberGenerator.new()
	rng.seed=SEED
	var new_triangles:=PackedInt32Array()
	var new_weights:=PackedVector3Array()
	var accepted:=PackedVector3Array()
	for attempt: int in count*30:
		var offset: int=candidates[mini(cumulative.bsearch(rng.randf()*total),candidates.size()-1)]
		var r: float=sqrt(rng.randf())
		var s: float=rng.randf()
		var weight:=Vector3(1-r,r*(1-s),r*s)
		var point: Vector3=vertices[indices[offset]]*weight.x+vertices[indices[offset+1]]*weight.y+vertices[indices[offset+2]]*weight.z
		if Mask.signed_margin(point)<0.0 or not _spaced(point,accepted):
			continue
		accepted.append(point)
		new_triangles.append_array(PackedInt32Array([indices[offset],indices[offset+1],indices[offset+2]]))
		new_weights.append(weight)
		if new_weights.size()==count:
			break
	if new_weights.size()!=count:
		return false
	triangles=new_triangles
	weights=new_weights
	_bound_mesh=mesh
	return true

func evaluate(body: MeshInstance3D, captured_shapes: Array = []) -> Dictionary:
	var mesh: ArrayMesh=body.mesh as ArrayMesh
	if mesh==null or mesh!=_bound_mesh or weights.is_empty() or triangles.size()!=weights.size()*3:
		return {}
	var vertices: PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var active: Array[int]=[]
	for shape: int in mesh.get_blend_shape_count():
		var value: float=body.get_blend_shape_value(shape)
		if not is_finite(value):
			return {}
		if not is_zero_approx(value):
			active.append(shape)
	var blend_arrays: Array=[]
	if not active.is_empty():
		blend_arrays=captured_shapes if not captured_shapes.is_empty() else mesh.surface_get_blend_shape_arrays(0)
		if blend_arrays.size()!=mesh.get_blend_shape_count():
			return {}
	var points:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var frames: Array[Basis]=[]
	# Only the triangle vertices referenced by roots need morph evaluation.
	var fitted: Dictionary[int,Vector3]={}
	for index: int in triangles:
		if index<0 or index>=vertices.size():
			return {}
		if not fitted.has(index):
			fitted[index]=vertices[index]
	for shape: int in active:
		var value: float=body.get_blend_shape_value(shape)
		var target: PackedVector3Array=blend_arrays[shape][Mesh.ARRAY_VERTEX]
		for index: int in fitted:
			var delta: Vector3=target[index]
			if mesh.get_blend_shape_mode()==Mesh.BLEND_SHAPE_MODE_NORMALIZED:
				delta-=vertices[index]
			fitted[index]+=delta*value
	for i: int in weights.size():
		var a: Vector3=fitted[triangles[i*3]]
		var b: Vector3=fitted[triangles[i*3+1]]
		var c: Vector3=fitted[triangles[i*3+2]]
		var weight: Vector3=weights[i]
		points.append(a*weight.x+b*weight.y+c*weight.z)
		# Godot's imported triangles are clockwise.
		var normal: Vector3=(c-a).cross(b-a).normalized()
		if normal.length_squared()<0.5:
			return {}
		normals.append(normal)
		# Same oriented triangle edge supplies the tangent under morphs.
		var side: Vector3=(b-a).normalized()
		frames.append(Basis(side,normal,side.cross(normal).normalized()))
	return {"positions":points,"normals":normals,"frames":frames}


static func _spaced(point: Vector3, accepted: PackedVector3Array) -> bool:
	for previous: Vector3 in accepted:
		if point.distance_squared_to(previous)<MIN_SPACING*MIN_SPACING:
			return false
	return true

static func fingerprint(mesh: ArrayMesh) -> String:
	var arrays: Array=mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var context:=HashingContext.new()
	if context.start(HashingContext.HASH_SHA256)!=OK:
		return ""
	if context.update(vertices.to_byte_array())!=OK or context.update(indices.to_byte_array())!=OK:
		return ""
	return context.finish().hex_encode()

func to_dictionary() -> Dictionary:
	if _bound_mesh==null:
		return {}
	var entries: Array=[]
	for i: int in weights.size():
		var w: Vector3=weights[i]
		entries.append([triangles[i*3],triangles[i*3+1],triangles[i*3+2],w.x,w.y,w.z])
	return {"version":VERSION,"mesh_sha256":fingerprint(_bound_mesh),"mask":"canonical_hairline_v1","roots":entries}

func load_canonical(mesh: ArrayMesh) -> bool:
	return read_dictionary(JSON.parse_string(FileAccess.get_file_as_string(CANONICAL_PATH)),mesh)

func read_dictionary(data: Variant, mesh: ArrayMesh) -> bool:
	if mesh==null or mesh.get_surface_count()!=1 or not data is Dictionary or data.size()!=4:
		return false
	if data.get("version")!=VERSION or data.get("mask")!="canonical_hairline_v1" or data.get("mesh_sha256")!=fingerprint(mesh):
		return false
	var entries: Variant=data.get("roots")
	if not entries is Array or entries.size()!=CANONICAL_COUNT:
		return false
	var arrays: Array=mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var faces: Dictionary[Vector3i,bool]={}
	for offset: int in range(0,indices.size(),3):
		faces[Vector3i(indices[offset],indices[offset+1],indices[offset+2])]=true
	var candidate_triangles:=PackedInt32Array()
	var candidate_weights:=PackedVector3Array()
	var accepted:=PackedVector3Array()
	for entry: Variant in entries:
		if not entry is Array or entry.size()!=6:
			return false
		for value: Variant in entry:
			if not (value is int or value is float) or not is_finite(float(value)):
				return false
		for index: int in 3:
			if entry[index]!=floorf(entry[index]) or entry[index]<0 or entry[index]>=vertices.size():
				return false
		var triangle:=Vector3i(int(entry[0]),int(entry[1]),int(entry[2]))
		var w:=Vector3(entry[3],entry[4],entry[5])
		if not faces.has(triangle) or minf(w.x,minf(w.y,w.z))<0.0 or absf(w.x+w.y+w.z-1.0)>0.00001:
			return false
		var a: Vector3=vertices[triangle.x]
		var b: Vector3=vertices[triangle.y]
		var c: Vector3=vertices[triangle.z]
		var point: Vector3=a*w.x+b*w.y+c*w.z
		if minf(Mask.signed_margin(a),minf(Mask.signed_margin(b),Mask.signed_margin(c)))<0.0 or Mask.signed_margin(point)<0.0 or not _spaced(point,accepted):
			return false
		accepted.append(point)
		candidate_triangles.append_array(PackedInt32Array([triangle.x,triangle.y,triangle.z]))
		candidate_weights.append(w)
	triangles=candidate_triangles
	weights=candidate_weights
	_bound_mesh=mesh
	return true
