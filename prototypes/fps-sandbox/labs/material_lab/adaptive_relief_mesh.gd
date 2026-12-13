extends RefCounted
## Quadtree simplification on a fixed 256 lattice. Shared edge vertices
## eliminate T-junctions; the full outer border matches uniform 256.
const GRID := 256
const STRIDE := GRID + 1
const TILE_M := 1.6
const MAX_TRIANGLES := GRID * GRID * 2
var _heights := PackedFloat32Array()
var _corners := PackedByteArray()
var _lookup := PackedInt32Array()
var _leaves: Array[Vector3i] = []
var _vertices := PackedVector3Array()
var _uv := PackedVector2Array()
var _indices := PackedInt32Array()
var _tolerance := 0.0012


func build(image: Image, relief_m: float, tolerance_m: float = 0.0012) -> ArrayMesh:
	if image == null or image.is_empty() or image.is_compressed() \
			or image.get_format() != Image.FORMAT_L8 \
			or image.get_width() != image.get_height() or image.get_width() not in [1024,2048] \
			or not is_finite(relief_m) or relief_m <= 0.0 or relief_m > 0.025 \
			or not is_finite(tolerance_m) or tolerance_m < 0.0001 or tolerance_m > 0.003:
		return null
	_tolerance = tolerance_m
	_heights.resize(STRIDE*STRIDE)
	_corners.resize(STRIDE*STRIDE)
	_corners.fill(0)
	_lookup.resize(STRIDE*STRIDE)
	_lookup.fill(-1)
	_leaves.clear()
	_vertices.clear()
	_uv.clear()
	_indices.clear()
	var w := image.get_width()
	# All lattice points land between four texel centres (1K/2K input).
	for y in STRIDE:
		var iy := y*w/GRID
		for x in STRIDE:
			var ix := x*w/GRID
			var d := (image.get_pixel(posmod(ix-1,w),posmod(iy-1,w)).r
				+ image.get_pixel(posmod(ix,w),posmod(iy-1,w)).r
				+ image.get_pixel(posmod(ix-1,w),posmod(iy,w)).r
				+ image.get_pixel(posmod(ix,w),posmod(iy,w)).r)*0.25
			_heights[y*STRIDE+x] = -d*relief_m
	_split(0,0,GRID)
	# Lock the external edge to every fine-grid vertex, regardless of tolerance.
	for i in STRIDE:
		_corners[i] = 1
		_corners[GRID*STRIDE+i] = 1
		_corners[i*STRIDE] = 1
		_corners[i*STRIDE+GRID] = 1
	for leaf in _leaves:
		_emit_leaf(leaf.x,leaf.y,leaf.z)
	if _indices.is_empty() or _indices.size()/3 > MAX_TRIANGLES:
		return null
	var normals := PackedVector3Array()
	normals.resize(_vertices.size())
	normals.fill(Vector3.UP)
	var tangents := PackedFloat32Array()
	tangents.resize(_vertices.size()*4)
	for i in _vertices.size():
		tangents[i*4] = 1.0
		tangents[i*4+3] = 1.0
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh


func _split(x: int,y: int,s: int) -> void:
	if s > 1 and not _fits(x,y,s):
		var h := s/2
		_split(x,y,h)
		_split(x+h,y,h)
		_split(x,y+h,h)
		_split(x+h,y+h,h)
		return
	_leaves.append(Vector3i(x,y,s))
	for p: Vector2i in [Vector2i(x,y),Vector2i(x+s,y),Vector2i(x,y+s),Vector2i(x+s,y+s)]:
		_corners[p.y*STRIDE+p.x] = 1


func _fits(x: int,y: int,s: int) -> bool:
	var a := _heights[y*STRIDE+x]
	var b := _heights[y*STRIDE+x+s]
	var c := _heights[(y+s)*STRIDE+x]
	var d := _heights[(y+s)*STRIDE+x+s]
	for j in s+1:
		var v := float(j)/s
		for i in s+1:
			var u := float(i)/s
			var estimate := a*(1-u-v)+b*u+c*v if u+v<=1.0 else b*(1-v)+c*(1-u)+d*(u+v-1)
			if absf(estimate-_heights[(y+j)*STRIDE+x+i])>_tolerance:
				return false
	return true


func _vertex(x: int,y: int) -> int:
	var key := y*STRIDE+x
	if _lookup[key] < 0:
		_lookup[key] = _vertices.size()
		var uv := Vector2(float(x)/GRID,float(y)/GRID)
		_vertices.append(Vector3((uv.x-0.5)*TILE_M,_heights[key],(uv.y-0.5)*TILE_M))
		_uv.append(uv)
	return _lookup[key]


func _emit_leaf(x: int,y: int,s: int) -> void:
	var ring := PackedInt32Array()
	# Clockwise in Godot viewed from +Y, no duplicated corners.
	for i in s:
		if _corners[y*STRIDE+x+i]:
			ring.append(_vertex(x+i,y))
	for i in s:
		if _corners[(y+i)*STRIDE+x+s]:
			ring.append(_vertex(x+s,y+i))
	for i in s:
		if _corners[(y+s)*STRIDE+x+s-i]:
			ring.append(_vertex(x+s-i,y+s))
	for i in s:
		if _corners[(y+s-i)*STRIDE+x]:
			ring.append(_vertex(x,y+s-i))
	if ring.size() == 4:
		_indices.append_array(PackedInt32Array([ring[0],ring[1],ring[3],ring[1],ring[2],ring[3]]))
		return
	# Split edges use all adjacent leaf corners. A real sampled centre
	# avoids collinear fan triangles and preserves the same planar UV frame.
	var center := _vertex(x+s/2,y+s/2)
	for i in ring.size():
		_indices.append_array(PackedInt32Array([center,ring[i],ring[(i+1)%ring.size()]]))
