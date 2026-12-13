extends SceneTree
const Joints := preload("res://systems/materials/architecture/mineral_joint_details.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool,label: String) -> void:
	checks += 1
	failures += int(not condition)
	print(("PASS " if condition else "FAIL ")+label)

func _height_at(arrays: Array,p: Vector2) -> float:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var result := -INF
	for i: int in range(0,vertices.size(),3):
		var a := Vector2(vertices[i].x,vertices[i].y)
		var b := Vector2(vertices[i+1].x,vertices[i+1].y)
		var c := Vector2(vertices[i+2].x,vertices[i+2].y)
		var det := (b-a).cross(c-a)
		if absf(det)<0.000000001:
			continue
		var u := (p-a).cross(c-a)/det
		var v := (b-a).cross(p-a)/det
		if u>=-0.00001 and v>=-0.00001 and u+v<=1.00001:
			result = maxf(result,vertices[i].z*(1-u-v)+vertices[i+1].z*u+vertices[i+2].z*v)
	return result

func _run() -> void:
	var material := ORMMaterial3D.new()
	var wall := Joints.build(1.6,2.4,material)
	var repeat := Joints.build(1.6,2.4,material)
	_expect(wall!=null and repeat!=null,"Facade built")
	if wall==null or repeat==null:
		quit(1)
		return
	var instance := wall.get_child(0) as MeshInstance3D
	var arrays := instance.mesh.surface_get_arrays(0)
	_expect(wall.get_child_count()==1 and instance.material_override==material and instance.mesh.get_surface_count()==1,"Single combined mesh, original material")
	_expect(wall.get_meta("panel_count")==4 and wall.get_meta("tie_count")==8,"Four cast panels, eight tie recesses")
	_expect(wall.get_meta("triangle_count")<=Joints.MAX_TRIANGLES,"Bounded topology")
	_expect(arrays==repeat.get_child(0).mesh.surface_get_arrays(0),"Deterministic mesh")
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var valid := tangents.size()==vertices.size()*4
	for i: int in range(0,vertices.size(),3):
		var cross := (vertices[i+1]-vertices[i]).cross(vertices[i+2]-vertices[i])
		valid = valid and cross.dot(normals[i])<0.0
		for j: int in 3:
			var k := i+(j+1)%3
			valid = valid and absf(vertices[i+j].distance_to(vertices[k])-uv[i+j].distance_to(uv[k]))<0.0001
	for t: float in tangents:
		valid = valid and is_finite(t)
	_expect(valid,"Nondegenerate clockwise faces, metric UVs, finite tangents")
	_expect(absf(_height_at(arrays,Vector2(0,0.2))+0.008)<0.00001,"Vertical joint actual recessed floor")
	_expect(absf(_height_at(arrays,Vector2(-0.2,1.2))+0.008)<0.00001,"Horizontal joint actual recessed floor")
	_expect(absf(_height_at(arrays,Vector2(-0.4,0.3))+0.014)<0.00001,"Tie actual recessed bottom, no overlapping front")
	_expect(absf(_height_at(arrays,Vector2(-0.2,0.2)))<0.00001,"Panel face at nominal wall plane")
	var bevel_z := _height_at(arrays,Vector2(-0.0105,0.2))
	_expect(bevel_z<0.0 and bevel_z> -0.008,"Real chamfer slope")
	var bounds := instance.mesh.get_aabb()
	_expect(bounds.position.distance_to(Vector3(-0.8,0,-0.22))<0.0001 and bounds.size.distance_to(Vector3(1.6,2.4,0.22))<0.0001,"Exact wall bounds")
	var no_ties := Joints.build(1.6,2.4,material,{"ties":false})
	_expect(no_ties!=null and no_ties.get_meta("tie_count")==0 and absf(_height_at(no_ties.get_child(0).mesh.surface_get_arrays(0),Vector2(-0.4,0.3)))<0.00001,"Tie opt-out")
	for options: Dictionary in [{"joint_width":0.001},{"joint_depth":NAN},{"chamfer":0.006},{"ties":1},{"typo":1}]:
		_expect(Joints.build(1.6,2.4,material,options)==null,"Invalid options rejected "+str(options))
	_expect(Joints.build(24,12,material,{"panel_width":0.3,"panel_height":0.3})==null and Joints.build(1,1,null)==null,"Invalid material / excessive panel count")
	print("MINERAL JOINTS panels=",wall.get_meta("panel_count")," ties=",wall.get_meta("tie_count")," triangles=",wall.get_meta("triangle_count"))
	wall.free()
	repeat.free()
	if no_ties!=null:
		no_ties.free()
	print("MINERAL JOINTS "," ",checks-failures," passed, ",failures," failed")
	quit(0 if failures==0 else 1)
