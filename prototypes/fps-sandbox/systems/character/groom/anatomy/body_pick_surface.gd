extends RefCounted
## CPU BVH for authoring-mode occlusion and experimental local mesh contacts.
## This is NOT a collision solver or global SDF. Fit once per anatomy change.
## Optional CPU pose refit; static callers keep the original fit/query API.
const PoseFrame = preload("res://systems/character/human_pose_frame.gd")
const SkinSurface = preload("res://systems/character/groom/anatomy/body_skin_surface.gd")
const LEAF_SIZE: int = 12
const SIGN_BAND: float = 0.020
const FEATURE_EPSILON: float = 0.00001
const WELD_SCALE: float = 1000000.0
var _vertices: PackedVector3Array
var _triangles: PackedInt32Array
var _centers: PackedVector3Array
var _nodes: Array[Dictionary] = []
var _neutral: PackedVector3Array
var _reference_normals: PackedVector3Array
var _face_normals: PackedVector3Array
var _face_valid: PackedByteArray
var _welded: PackedInt32Array
var _vertex_normals: PackedVector3Array
var _vertex_valid: PackedByteArray
var _edges: Dictionary[Vector2i,Vector3i] = {}
var _contacts_ready: bool = false
var _rest_vertices: PackedVector3Array
var _morph_weights: PackedFloat32Array
var _source_body: WeakRef
var _source_mesh: ArrayMesh
var _skin_surface: SkinSurface
var _posed_normals: PackedVector3Array
var _pose_valid: bool = false
var _seam_valid: PackedByteArray
var _geometry_revision: int = 0
var _face_cached: PackedByteArray
var _vertex_cached: PackedByteArray
var _seam_cached: PackedByteArray
var _rest_face_valid: PackedByteArray
var _incident_corners: Array[PackedInt32Array] = []
var _incident_edges: Array[Array] = []
var _weld_members: Array[PackedInt32Array] = []

func fit(body: MeshInstance3D) -> bool:
	_geometry_revision += 1
	_pose_valid = false
	_skin_surface = null
	_source_body = null
	_source_mesh = null
	_rest_vertices.clear()
	_posed_normals.clear()
	_seam_valid.clear()
	_vertices.clear()
	_triangles.clear()
	_centers.clear()
	_nodes.clear()
	_contacts_ready = false
	_neutral.clear()
	_reference_normals.clear()
	_face_normals.clear()
	_face_valid.clear()
	_welded.clear()
	_vertex_normals.clear()
	_vertex_valid.clear()
	_edges.clear()
	_face_cached.clear()
	_vertex_cached.clear()
	_seam_cached.clear()
	_rest_face_valid.clear()
	_incident_corners.clear()
	_incident_edges.clear()
	_weld_members.clear()
	if not is_instance_valid(body) or not body.mesh is ArrayMesh or body.mesh.get_surface_count()!=1:
		return false
	if body.mesh.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:
		return false
	var arrays: Array = body.mesh.surface_get_arrays(0)
	var neutral: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if neutral.is_empty() or indices.is_empty() or indices.size()%3!=0:
		return false
	for index: int in indices:
		if index<0 or index>=neutral.size():
			return false
	_vertices = neutral.duplicate()
	_neutral = neutral
	if arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
		_reference_normals = arrays[Mesh.ARRAY_NORMAL]
	var blend_shapes: Array = body.mesh.surface_get_blend_shape_arrays(0)
	for shape: int in blend_shapes.size():
		var weight: float = body.get_blend_shape_value(shape)
		if not is_finite(weight):
			return false
		if is_zero_approx(weight):
			continue
		var target: PackedVector3Array = blend_shapes[shape][Mesh.ARRAY_VERTEX]
		if target.size()!=neutral.size():
			return false
		for index: int in neutral.size():
			var delta: Vector3 = target[index]
			if body.mesh.get_blend_shape_mode()==Mesh.BLEND_SHAPE_MODE_NORMALIZED:
				delta -= neutral[index]
			_vertices[index] += delta*weight
	for vertex: Vector3 in _vertices:
		if not vertex.is_finite():
			return false
	var faces: Array[int] = []
	for offset: int in range(0,indices.size(),3):
		var a: int = indices[offset]
		var b: int = indices[offset+1]
		var c: int = indices[offset+2]
		# A free orbit can see the scalp from below; legs and torso must
		# occlude it just like head triangles, even after morphology changes.
		var id: int = _centers.size()
		_triangles.append_array(PackedInt32Array([a,b,c]))
		_centers.append((_vertices[a]+_vertices[b]+_vertices[c])/3.0)
		faces.append(id)
	if faces.is_empty():
		return false
	_build(faces)
	_rest_vertices = _vertices
	_morph_weights = SkinSurface.morph_weights(body)
	_source_body = weakref(body)
	_source_mesh = body.mesh
	_pose_valid = true
	return true


## Prepare against the exact mesh/morph snapshot used by fit().
func prepare_skin(body: MeshInstance3D, frame: PoseFrame) -> bool:
	if not _pose_valid or _source_body==null or _source_body.get_ref()!=body or body==null or body.mesh!=_source_mesh:
		return false
	var candidate := SkinSurface.new()
	if not candidate.prepare(body,frame,_rest_vertices,_reference_normals,_morph_weights):
		return false
	_skin_surface = candidate
	return true


## Refit positions and boxes; connectivity and triangle IDs do not change.
## Contacts are refreshed lazily by prepare_contacts() or the first query.
## On failure queries fail closed until a successful refit or reset.
func refit_pose(frame: PoseFrame) -> bool:
	if _skin_surface==null:
		return false
	var result: Dictionary = _skin_surface.evaluate(frame)
	_geometry_revision += 1
	if result.is_empty():
		_pose_valid = false
		return false
	_vertices = result.positions
	_posed_normals = result.normals
	_refit_bounds()
	_contacts_ready = false
	_pose_valid = true
	return true


func reset_pose() -> bool:
	if _nodes.is_empty():
		return false
	var body: MeshInstance3D = _source_body.get_ref() as MeshInstance3D
	if body==null or body.mesh!=_source_mesh or SkinSurface.morph_weights(body)!=_morph_weights:
		_pose_valid = false
		_geometry_revision += 1
		return false
	_geometry_revision += 1
	_vertices = _rest_vertices
	_posed_normals.clear()
	_refit_bounds()
	_contacts_ready = false
	_pose_valid = true
	return true


func _refit_bounds() -> void:
	# Nodes are stored parent-before-child, so reverse order refits leaves
	# before merging their parent boxes without sorting any triangles.
	for index: int in range(_nodes.size()-1,-1,-1):
		var node: Dictionary = _nodes[index]
		if node.left<0:
			node.bounds = _bounds(node.faces)
		else:
			var left: AABB = _nodes[node.left].bounds
			node.bounds = left.merge(_nodes[node.right].bounds)


func surface_vertices() -> PackedVector3Array:
	# Packed arrays can alias mutable storage in GDScript. Never expose the
	# cached bind/pose positions to callers through a mutable reference.
	return _vertices.duplicate() if _pose_valid else PackedVector3Array()


## True only for a valid unskinned fit/reset snapshot. A refit with a rest
## frame is still a skinned query mode; reset_pose() returns to static mode.
func is_rest_pose() -> bool:
	return _pose_valid and _posed_normals.is_empty()


## Exact static contact inputs, including the neutral reference normals
## used to validate signed contacts. Never expose mutable packed arrays.
func rest_contact_fingerprint() -> String:
	if not is_rest_pose():
		return ""
	var ctx := HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256)!=OK:
		return ""
	for bytes: PackedByteArray in [_vertices.to_byte_array(),_neutral.to_byte_array(),_reference_normals.to_byte_array(),_triangles.to_byte_array()]:
		var length := PackedByteArray()
		length.resize(8)
		length.encode_u64(0,bytes.size())
		if ctx.update(length)!=OK or (not bytes.is_empty() and ctx.update(bytes)!=OK):
			return ""
	return ctx.finish().hex_encode()


## Changes on geometry replacement or invalidation, not contact warmup.
func geometry_revision() -> int:
	return _geometry_revision


## Canonical root table indices and barycentrics, evaluated on exactly the
## same posed triangles as contact queries; no rigid head approximation.
func evaluate_roots(triangles: PackedInt32Array, weights: PackedVector3Array) -> Dictionary:
	return SkinSurface.evaluate_roots(_vertices,triangles,weights) if _pose_valid else {}

func _bounds(faces: Array[int]) -> AABB:
	var box := AABB(_vertices[_triangles[faces[0]*3]],Vector3.ZERO)
	for id: int in faces:
		for i: int in 3:
			box = box.expand(_vertices[_triangles[id*3+i]])
	return box.grow(0.000001)

func _build(faces: Array[int]) -> int:
	var bounds: AABB = _bounds(faces)
	var index: int = _nodes.size()
	_nodes.append({"bounds":bounds,"left":-1,"right":-1,"faces":[]})
	if faces.size()<=LEAF_SIZE:
		_nodes[index].faces = faces
		return index
	var axis: int = bounds.get_longest_axis_index()
	faces.sort_custom(func(a: int,b: int) -> bool: return _centers[a][axis]<_centers[b][axis])
	var middle: int = faces.size()/2
	var left: Array[int] = faces.slice(0,middle)
	var right: Array[int] = faces.slice(middle)
	_nodes[index].left = _build(left)
	_nodes[index].right = _build(right)
	return index

## Both endpoints in body space. Only a hit strictly before the guide counts.
func occluded(origin: Vector3, point: Vector3, tolerance: float = 0.0015) -> bool:
	if not _pose_valid or _nodes.is_empty() or not origin.is_finite() or not point.is_finite() or not is_finite(tolerance) or tolerance<0.0:
		return true
	var distance: float = origin.distance_to(point)
	if not is_finite(distance):
		return true
	if distance<=tolerance:
		return false
	var direction: Vector3 = (point-origin)/distance
	var limit: float = distance-tolerance
	return _hit(0,origin,origin+direction*limit,direction,limit)

func _hit(index: int, origin: Vector3, end: Vector3, direction: Vector3, limit: float) -> bool:
	var node: Dictionary = _nodes[index]
	var bounds: AABB = node.bounds
	if bounds.intersects_segment(origin,end)==null:
		return false
	if node.left>=0:
		return _hit(node.left,origin,end,direction,limit) or _hit(node.right,origin,end,direction,limit)
	for id: int in node.faces:
		var a: Vector3 = _vertices[_triangles[id*3]]
		var b: Vector3 = _vertices[_triangles[id*3+1]]
		var c: Vector3 = _vertices[_triangles[id*3+2]]
		if _intersects_triangle(origin,direction,limit,a,b,c):
			return true
	return false


## Use a unit plane normal so the parallel threshold is independent of face
## size. Godot's generic segment/triangle epsilon can miss small skin faces.
## Test oriented edges in that plane; both render windings are accepted.
static func _intersects_triangle(origin: Vector3, direction: Vector3, limit: float, a: Vector3, b: Vector3, c: Vector3) -> bool:
	return _triangle_distance(origin,direction,limit,a,b,c)<INF


static func _triangle_distance(origin: Vector3, direction: Vector3, limit: float, a: Vector3, b: Vector3, c: Vector3) -> float:
	var ab: Vector3 = b-a
	var ac: Vector3 = c-a
	var normal: Vector3 = ab.cross(ac)
	var area: float = normal.length()
	if area<=0.000000000001:
		return INF
	normal /= area
	var denominator: float = direction.dot(normal)
	if absf(denominator)<0.0000001:
		return INF
	var distance: float = (a-origin).dot(normal)/denominator
	if distance<=0.0 or distance>=limit:
		return INF
	# Work relative to a, avoiding loss of precision from reconstructing a
	# world-space point near the 1.6 m scalp from sub-millimetre triangles.
	var offset: Vector3 = origin-a+direction*distance
	if ab.cross(offset).dot(normal)>=0.0 and (ac-ab).cross(offset-ab).dot(normal)>=0.0 and (-ac).cross(offset-ac).dot(normal)>=0.0:
		return distance
	return INF


## Optional explicit warmup of immutable topology and empty revision caches.
## Exact feature normals are evaluated on demand, not over the entire body.
## Weld by fitted position to include UV seam duplicates. This is diagnostic
## topology, not a repair of a mesh with open or nonmanifold edges.
func prepare_contacts() -> bool:
	if not _pose_valid or _nodes.is_empty():
		return false
	if _contacts_ready:
		return true
	if _welded.is_empty():
		_weld_rest_vertices()
	_face_cached.fill(0)
	_vertex_cached.fill(0)
	_seam_cached.fill(0)
	_contacts_ready = true
	return true


func _weld_rest_vertices() -> void:
	var welded_positions: Dictionary[Vector3i,int] = {}
	_welded.resize(_rest_vertices.size())
	for i: int in _rest_vertices.size():
		var p: Vector3 = _rest_vertices[i]*WELD_SCALE
		var key := Vector3i(roundi(p.x),roundi(p.y),roundi(p.z))
		if not welded_positions.has(key):
			welded_positions[key] = welded_positions.size()
		_welded[i] = welded_positions[key]
	_vertex_normals.resize(welded_positions.size())
	_vertex_valid.resize(welded_positions.size())
	_seam_valid.resize(welded_positions.size())
	_vertex_cached.resize(welded_positions.size())
	_seam_cached.resize(welded_positions.size())
	_incident_corners.resize(welded_positions.size())
	_incident_edges.resize(welded_positions.size())
	_weld_members.resize(welded_positions.size())
	for i: int in _welded.size():
		_weld_members[_welded[i]].append(i)
	_face_normals.resize(_centers.size())
	_face_valid.resize(_centers.size())
	_face_cached.resize(_centers.size())
	_rest_face_valid.resize(_centers.size())
	for face: int in _centers.size():
		var i: int = _triangles[face*3]
		var j: int = _triangles[face*3+1]
		var k: int = _triangles[face*3+2]
		var canonical: Vector3 = (_neutral[k]-_neutral[i]).cross(_neutral[j]-_neutral[i]).normalized()
		var valid: bool = false
		if _reference_normals.size()==_vertices.size():
			var reference: Vector3 = (_reference_normals[i]+_reference_normals[j]+_reference_normals[k]).normalized()
			var rest_normal: Vector3 = (_rest_vertices[k]-_rest_vertices[i]).cross(_rest_vertices[j]-_rest_vertices[i]).normalized()
			valid = canonical.dot(reference)>0.1 and rest_normal.dot(canonical)>0.0
		_rest_face_valid[face] = 1 if valid else 0
		# Preserve original face/corner summation order for vertex pseudonormals.
		for corner: int in 3:
			_incident_corners[_welded[_triangles[face*3+corner]]].append(face*3+corner)
		_register_edge(_welded[i],_welded[j],face)
		_register_edge(_welded[j],_welded[k],face)
		_register_edge(_welded[k],_welded[i],face)
	for key: Vector2i in _edges:
		_incident_edges[key.x].append(key)
		if key.y!=key.x:
			_incident_edges[key.y].append(key)


func _ensure_seam(welded: int) -> void:
	if _seam_cached[welded]!=0:
		return
	_seam_cached[welded] = 1
	_seam_valid[welded] = 1
	if _posed_normals.is_empty():
		return
	var members: PackedInt32Array = _weld_members[welded]
	var representative: Vector3 = _vertices[members[0]]
	for i: int in range(1,members.size()):
		if _vertices[members[i]].distance_to(representative)>0.000002:
			_seam_valid[welded] = 0
			return


func _ensure_face(face: int) -> void:
	if _face_cached[face]!=0:
		return
	_face_cached[face] = 1
	var i: int = _triangles[face*3]
	var j: int = _triangles[face*3+1]
	var k: int = _triangles[face*3+2]
	var a: Vector3 = _vertices[i]
	var b: Vector3 = _vertices[j]
	var c: Vector3 = _vertices[k]
	var raw: Vector3 = (c-a).cross(b-a)
	var normal: Vector3 = raw.normalized() if raw.length()>0.000000000001 else Vector3.ZERO
	_face_normals[face] = normal
	var valid: bool = normal.length_squared()>0.5 and _rest_face_valid[face]!=0
	if valid and not _posed_normals.is_empty():
		var posed_reference: Vector3 = (_posed_normals[i]+_posed_normals[j]+_posed_normals[k]).normalized()
		valid = normal.dot(posed_reference)>0.1
	_face_valid[face] = 1 if valid else 0


func _ensure_vertex(welded: int) -> void:
	if _vertex_cached[welded]!=0:
		return
	_vertex_cached[welded] = 1
	_ensure_seam(welded)
	var valid: bool = _seam_valid[welded]!=0
	var normal := Vector3.ZERO
	for offset: int in _incident_corners[welded]:
		var face: int = offset/3
		var corner: int = offset%3
		_ensure_face(face)
		valid = valid and _face_valid[face]!=0
		var a: Vector3 = _vertices[_triangles[offset]]
		# Match the eager formula's argument order for all three corners.
		var b: Vector3 = _vertices[_triangles[face*3+(1 if corner==0 else 0)]]
		var c: Vector3 = _vertices[_triangles[face*3+(2 if corner!=2 else 1)]]
		normal += _face_normals[face]*(b-a).angle_to(c-a)
	for key: Vector2i in _incident_edges[welded]:
		valid = valid and _edge_valid(_edges[key])
	_vertex_valid[welded] = 1 if valid else 0
	_vertex_normals[welded] = normal.normalized()


func _register_edge(a: int, b: int, face: int) -> void:
	var key := Vector2i(mini(a,b),maxi(a,b))
	var direction: int = 1 if a<b else -1
	if not _edges.has(key):
		_edges[key] = Vector3i(face,-1,direction)
		return
	var record: Vector3i = _edges[key]
	if record.y != -1 or record.z==direction or a==b:
		record.y = -2
	else:
		record.y = face
	_edges[key] = record


func _edge_valid(record: Vector3i) -> bool:
	if record.y<0:
		return false
	_ensure_face(record.x)
	_ensure_face(record.y)
	return _face_valid[record.x]!=0 and _face_valid[record.y]!=0 and _face_normals[record.x].dot(_face_normals[record.y])>-0.5


## Counts are deliberately descriptive; a valid local sign is not proof of
## a globally closed mesh. Available after explicit or lazy preparation.
func contact_topology() -> Dictionary:
	if not prepare_contacts():
		return {}
	var open: int = 0
	var nonmanifold: int = 0
	var uncertain_faces: int = 0
	var split_welded_vertices: int = 0
	for record: Vector3i in _edges.values():
		if record.y==-1:
			open += 1
		elif record.y==-2:
			nonmanifold += 1
	for face: int in _face_valid.size():
		_ensure_face(face)
		if _face_valid[face]==0:
			uncertain_faces += 1
	for welded: int in _seam_valid.size():
		_ensure_seam(welded)
		if _seam_valid[welded]==0:
			split_welded_vertices += 1
	return {"faces":_face_valid.size(),"welded_vertices":_vertex_valid.size(),"open_edges":open,"nonmanifold_edges":nonmanifold,"uncertain_faces":uncertain_faces,"split_welded_vertices":split_welded_vertices}


## Closest nondegenerate face within radius, in body space. The returned sign
## is local (clockwise mesh normal), limited to SIGN_BAND; unknown = NAN.
## No global inside/outside claim, even when sign_reliable is true.
func nearest_contact(point: Vector3, max_distance: float = 0.03) -> Dictionary:
	if not point.is_finite() or not is_finite(max_distance) or max_distance<=0.0 or not prepare_contacts():
		return {}
	var best: Dictionary = {"squared":max_distance*max_distance,"triangle":-1,"point":Vector3.ZERO,"bary":Vector3.ZERO}
	_nearest(0,point,best)
	if best.triangle<0:
		return {}
	var feature: Dictionary = _feature_normal(best.triangle,best.bary)
	var distance: float = sqrt(best.squared)
	var delta: Vector3 = point-best.point
	var side: float = delta.dot(feature.normal)
	var reliable: bool = feature.reliable and distance<=SIGN_BAND and (distance<=0.0000001 or absf(side)>=distance*0.25)
	var signed_distance: float = NAN
	if reliable:
		signed_distance = -distance if side<0.0 else distance
	return {"point":best.point,"normal":feature.normal,"distance":distance,"signed_distance":signed_distance,"triangle":best.triangle,"sign_reliable":reliable}


func _nearest(index: int, point: Vector3, best: Dictionary) -> void:
	var node: Dictionary = _nodes[index]
	if _bounds_distance_squared(node.bounds,point)>best.squared:
		return
	if node.left>=0:
		var left_distance: float = _bounds_distance_squared(_nodes[node.left].bounds,point)
		var right_distance: float = _bounds_distance_squared(_nodes[node.right].bounds,point)
		if left_distance<=right_distance:
			_nearest(node.left,point,best)
			_nearest(node.right,point,best)
		else:
			_nearest(node.right,point,best)
			_nearest(node.left,point,best)
		return
	for face: int in node.faces:
		_ensure_face(face)
		if _face_normals[face].length_squared()<0.5:
			continue
		var a: Vector3 = _vertices[_triangles[face*3]]
		var b: Vector3 = _vertices[_triangles[face*3+1]]
		var c: Vector3 = _vertices[_triangles[face*3+2]]
		var bary: Vector3 = _closest_barycentric(point,a,b,c)
		var closest: Vector3 = a+(b-a)*bary.y+(c-a)*bary.z
		var squared: float = closest.distance_squared_to(point)
		if squared<best.squared or (squared==best.squared and (best.triangle<0 or face<best.triangle)):
			best.squared = squared
			best.triangle = face
			best.point = closest
			best.bary = bary


static func _bounds_distance_squared(bounds: AABB, point: Vector3) -> float:
	var delta: Vector3 = (bounds.position-point).max(point-bounds.end).max(Vector3.ZERO)
	return delta.length_squared()


## Voronoi regions of a triangle: vertices, edges, then interior. The caller
## excludes degenerate faces. Barycentrics preserve the contact feature.
static func _closest_barycentric(point: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab: Vector3 = b-a
	var ac: Vector3 = c-a
	var ap: Vector3 = point-a
	var d1: float = ab.dot(ap)
	var d2: float = ac.dot(ap)
	if d1<=0.0 and d2<=0.0:
		return Vector3(1,0,0)
	var bp: Vector3 = point-b
	var d3: float = ab.dot(bp)
	var d4: float = ac.dot(bp)
	if d3>=0.0 and d4<=d3:
		return Vector3(0,1,0)
	var vc: float = d1*d4-d3*d2
	if vc<=0.0 and d1>=0.0 and d3<=0.0:
		var v: float = d1/(d1-d3)
		return Vector3(1.0-v,v,0)
	var cp: Vector3 = point-c
	var d5: float = ab.dot(cp)
	var d6: float = ac.dot(cp)
	if d6>=0.0 and d5<=d6:
		return Vector3(0,0,1)
	var vb: float = d5*d2-d1*d6
	if vb<=0.0 and d2>=0.0 and d6<=0.0:
		var w: float = d2/(d2-d6)
		return Vector3(1.0-w,0,w)
	var va: float = d3*d6-d5*d4
	if va<=0.0 and d4-d3>=0.0 and d5-d6>=0.0:
		var w: float = (d4-d3)/(d4-d3+d5-d6)
		return Vector3(0,1.0-w,w)
	var denominator: float = 1.0/(va+vb+vc)
	var v: float = vb*denominator
	var w: float = vc*denominator
	return Vector3(1.0-v-w,v,w)


func _feature_normal(face: int, bary: Vector3) -> Dictionary:
	_ensure_face(face)
	var normal: Vector3 = _face_normals[face]
	var reliable: bool = _face_valid[face]!=0
	var present: Array[int] = []
	for corner: int in 3:
		if bary[corner]>FEATURE_EPSILON:
			present.append(_welded[_triangles[face*3+corner]])
	if present.size()==2:
		var key := Vector2i(mini(present[0],present[1]),maxi(present[0],present[1]))
		var record: Vector3i = _edges.get(key,Vector3i(-1,-1,0))
		_ensure_seam(key.x)
		_ensure_seam(key.y)
		reliable = reliable and _seam_valid[key.x]!=0 and _seam_valid[key.y]!=0 and _edge_valid(record)
		if reliable:
			normal = (_face_normals[record.x]+_face_normals[record.y]).normalized()
	elif present.size()==1:
		_ensure_vertex(present[0])
		reliable = reliable and _vertex_valid[present[0]]!=0
		if reliable:
			normal = _vertex_normals[present[0]]
	return {"normal":normal,"reliable":reliable and normal.length_squared()>0.5}


## Earliest strict interior crossing; fraction relative to full segment.
## Both directions count. Contact at an endpoint is a nearest query, not a
## crossing. No swept radius, coplanar overlap or animation interpolation.
func segment_contact(start: Vector3, end: Vector3, tolerance: float = 0.0) -> Dictionary:
	if not start.is_finite() or not end.is_finite() or not is_finite(tolerance) or tolerance<0.0 or not prepare_contacts():
		return {}
	var length: float = start.distance_to(end)
	if not is_finite(length) or length<=tolerance:
		return {}
	var direction: Vector3 = (end-start)/length
	var best: Dictionary = {"distance":length-tolerance,"triangle":-1}
	_first_crossing(0,start,direction,best)
	if best.triangle<0:
		return {}
	var point: Vector3 = start+direction*best.distance
	var face: int = best.triangle
	var a: Vector3 = _vertices[_triangles[face*3]]
	var b: Vector3 = _vertices[_triangles[face*3+1]]
	var c: Vector3 = _vertices[_triangles[face*3+2]]
	var feature: Dictionary = _feature_normal(face,_closest_barycentric(point,a,b,c))
	var dot: float = direction.dot(feature.normal)
	var reliable: bool = feature.reliable and absf(dot)>0.0001
	return {"point":point,"normal":feature.normal,"fraction":best.distance/length,"triangle":face,"sign_reliable":reliable,"entering":reliable and dot<0.0}


func _first_crossing(index: int, origin: Vector3, direction: Vector3, best: Dictionary) -> void:
	var node: Dictionary = _nodes[index]
	var bounds: AABB = node.bounds
	if bounds.intersects_segment(origin,origin+direction*best.distance)==null:
		return
	if node.left>=0:
		_first_crossing(node.left,origin,direction,best)
		_first_crossing(node.right,origin,direction,best)
		return
	for face: int in node.faces:
		var a: Vector3 = _vertices[_triangles[face*3]]
		var b: Vector3 = _vertices[_triangles[face*3+1]]
		var c: Vector3 = _vertices[_triangles[face*3+2]]
		var hit: float = _triangle_distance(origin,direction,best.distance,a,b,c)
		if hit<best.distance:
			best.distance = hit
			best.triangle = face
