extends RefCounted
## Bounded visual relief for a periodic 1.6 m paving tile. Depth 0 = top.
## Planar normal/tangent frame deliberately retained for the existing normal map.
## No collision, physical displacement calibration, or loader dependency.
const TILE_M := 1.6
const MIN_SEGMENTS := 16
const MAX_SEGMENTS := 77 # 2 * 77 * 77 = 11858 triangles


static func _sample(depth: Image, u: float, v: float) -> float:
	var w := depth.get_width()
	# Match texture sampling: texel centres at (i+0.5)/width.
	var px := fposmod(u,1.0)*w-0.5
	var py := fposmod(v,1.0)*w-0.5
	var x := floori(px)
	var y := floori(py)
	var a := lerpf(depth.get_pixel(posmod(x,w),posmod(y,w)).r,
		depth.get_pixel(posmod(x+1,w),posmod(y,w)).r,px-x)
	var b := lerpf(depth.get_pixel(posmod(x,w),posmod(y+1,w)).r,
		depth.get_pixel(posmod(x+1,w),posmod(y+1,w)).r,px-x)
	return lerpf(a,b,py-y)


static func build(depth: Image, relief_m: float = 0.018, segments: int = 64) -> ArrayMesh:
	if depth==null or depth.is_empty() or depth.is_compressed() or depth.get_format()!=Image.FORMAT_L8 \
			or depth.get_width()!=depth.get_height() or depth.get_width() not in [1024,2048] \
			or not is_finite(relief_m) or relief_m<0.0 or relief_m>0.025 \
			or segments<MIN_SEGMENTS or segments>MAX_SEGMENTS:
		return null
	var stride := segments+1
	var count := stride*stride
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var indices := PackedInt32Array()
	vertices.resize(count)
	uv.resize(count)
	normals.resize(count)
	normals.fill(Vector3.UP)
	tangents.resize(count*4)
	indices.resize(segments*segments*6)
	for z: int in stride:
		var v := float(z)/segments
		for x: int in stride:
			var u := float(x)/segments
			var i := z*stride+x
			vertices[i] = Vector3((u-0.5)*TILE_M,-relief_m*_sample(depth,u,v),(v-0.5)*TILE_M)
			uv[i] = Vector2(u,v)*TILE_M
			# Godot's planar frame: +X tangent, +Y normal, +Z binormal.
			tangents[i*4] = 1.0
			tangents[i*4+3] = 1.0
	var k := 0
	for z: int in segments:
		for x: int in segments:
			var a := z*stride+x
			var b := a+1
			var c := a+stride
			var d := c+1
			# Same clockwise top-facing winding as the adaptive reference.
			indices[k] = a
			indices[k+1] = b
			indices[k+2] = c
			indices[k+3] = b
			indices[k+4] = d
			indices[k+5] = c
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh
