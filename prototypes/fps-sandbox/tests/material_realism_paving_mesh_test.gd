extends SceneTree
const Paving := preload("res://systems/materials/architecture/realism_paving_mesh.gd")
const DEPTH := "res://assets/materials/source/candidates/cobble_stone/artisticrgb_07ce29d93189/depth.png"
const DEPTH_SHA := "854a25c34bc9d8f3495a75550e95a5c84bed5d024e9095d8dbc38ff69752ca1e"
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, label: String) -> void:
	checks += 1
	failures += int(not condition)
	print(("PASS " if condition else "FAIL ")+label)


func _inspect(mesh: ArrayMesh, segments: int, depth: Image) -> void:
	_expect(mesh!=null,"mesh built "+str(segments))
	if mesh==null:
		return
	var a := mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
	var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var stride := segments+1
	_expect(positions.size()==stride*stride and indices.size()==segments*segments*6 and indices.size()/3<=12000,"bounded indexed mesh")
	var seamless := true
	for i: int in stride:
		seamless = seamless and positions[i].y==positions[segments*stride+i].y \
			and positions[i*stride].y==positions[i*stride+segments].y
	_expect(seamless,"exact periodic edge heights")
	var valid := true
	var lo := 0.0
	var hi := -0.018
	for z: int in stride:
		for x: int in stride:
			var i := z*stride+x
			var p := positions[i]
			var u := float(x)/segments
			var v := float(z)/segments
			valid = valid and p.y>=-0.018001 and p.y<=0.000001 \
				and absf(p.y+0.018*Paving._sample(depth,u,v))<0.000001 \
				and uv[i].distance_to(Vector2(p.x+0.8,p.z+0.8))<0.00001 \
				and normals[i].distance_to(Vector3.UP)<0.0001 \
				and absf(tangents[4*i]-1.0)<0.0001 and absf(tangents[4*i+1])<0.0001 \
				and absf(tangents[4*i+2])<0.0001 and tangents[4*i+3]>0.0
			lo = minf(lo,p.y)
			hi = maxf(hi,p.y)
	_expect(valid,"sampled relief / metric UV / planar tangent")
	var winding := true
	for i: int in range(0,indices.size(),3):
		var x := positions[indices[i]]
		var y := positions[indices[i+1]]
		var z := positions[indices[i+2]]
		winding = winding and (y-x).cross(z-x).y<0.0
	_expect(winding,"clockwise top-facing triangles")
	print("PAVING GRID ",segments," triangles=",indices.size()/3," min_y=",lo," max_y=",hi," sampled_range_mm=",(hi-lo)*1000.0)


func _run() -> void:
	_expect(FileAccess.get_sha256(DEPTH)==DEPTH_SHA,"pinned actual 2K depth")
	var depth := Image.load_from_file(DEPTH)
	_expect(depth!=null and depth.get_format()==Image.FORMAT_L8 and depth.get_size()==Vector2i(2048,2048),"real depth format")
	if depth==null or depth.is_empty():
		quit(1)
		return
	var original := depth.get_data()
	var mesh := Paving.build(depth)
	_inspect(mesh,64,depth)
	_inspect(Paving.build(depth,0.018,77),77,depth)
	var duplicate := Paving.build(depth)
	_expect(mesh!=null and duplicate!=null and mesh.surface_get_arrays(0)==duplicate.surface_get_arrays(0),"deterministic mesh arrays")
	_expect(depth.get_data()==original,"caller depth immutable")
	_expect(Paving.build(depth,0.018,78)==null and Paving.build(depth,0.018,15)==null and Paving.build(depth,NAN)==null,"invalid controls rejected")
	_expect(Paving.build(null)==null and Paving.build(Image.create_empty(32,32,false,Image.FORMAT_L8))==null,"invalid image rejected")
	var synthetic := Image.create_empty(1024,1024,false,Image.FORMAT_L8)
	synthetic.fill(Color.WHITE)
	var flat := Paving.build(synthetic,0.018,16)
	var bottom_ok := flat!=null
	if flat!=null:
		for p: Vector3 in flat.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			bottom_ok = bottom_ok and absf(p.y+0.018)<0.000001
	_expect(bottom_ok,"white depth = bottom")
	synthetic.fill(Color.BLACK)
	var top := Paving.build(synthetic,0.018,16)
	_expect(top!=null and absf(top.get_aabb().position.y)<0.000001,"black depth = top")
	print("REALISM PAVING ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
