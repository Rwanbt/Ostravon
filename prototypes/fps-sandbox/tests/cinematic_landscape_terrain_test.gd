extends SceneTree
const Terrain := preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
var checks:=0
var failed:=0
func _initialize() -> void:
	_run.call_deferred()
func _expect(condition: bool,label: String) -> void:
	checks+=1
	failed+=int(not condition)
	print(("PASS " if condition else "FAIL ")+label)

func _run() -> void:
	var pad_ok:=true
	for x: int in range(-10,11):
		for z: int in range(-13,14):
			pad_ok=pad_ok and Terrain.height_at(x,z)==Terrain.PAD_HEIGHT
	_expect(pad_ok,"Central industrial pad exact")
	var slope_max:=0.0
	for x: int in range(-50,51):
		for z: int in range(-50,51):
			var n:=Terrain.normal_at(x,z)
			slope_max=maxf(slope_max,Vector2(n.x,n.z).length()/n.y)
	_expect(slope_max<0.7,"Near terrain grading traversable")
	var terrain:=Terrain.build_with_material(StandardMaterial3D.new(),true)
	_expect(terrain!=null,"Terrain constructed from explicit CPU fixture")
	if terrain==null:
		quit(1)
		return
	var mesh: ArrayMesh=terrain.get_node("Landscape").mesh
	var legacy:=Terrain.build_mesh(false)
	_expect(legacy!=null,"Legacy mesh available for deterministic comparison")
	var old_arrays:=legacy.surface_get_arrays(0)
	var arrays:=mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray=arrays[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var b:=mesh.get_aabb()
	var old_indices:PackedInt32Array=old_arrays[Mesh.ARRAY_INDEX]
	var old_vertices:PackedVector3Array=old_arrays[Mesh.ARRAY_VERTEX]
	var old_normals:PackedVector3Array=old_arrays[Mesh.ARRAY_NORMAL]
	var old_colors:PackedColorArray=old_arrays[Mesh.ARRAY_COLOR]
	var near_exact:=true
	for i in Terrain.NEAR_TRIANGLES*3:
		var old_id:=old_indices[i]
		var new_id:=indices[i]
		near_exact=near_exact and old_vertices[old_id]==vertices[new_id] and old_normals[old_id]==normals[new_id] and old_colors[old_id]==colors[new_id]
	_expect(near_exact,"Physical patch positions, normals, paint and topology identical")
	_expect(indices.size()>old_indices.size()*1.8,"Denser distant silhouette sampling")
	_expect(is_equal_approx(b.size.x,1600) and is_equal_approx(b.size.z,1600),"1600m extent")
	_expect(indices.size()/3<=Terrain.MAX_TRIANGLES and vertices.size()<95000,"Bounded indexed mesh")
	_expect(b.size.y>45.0 and b.size.y<250.0,"Large varied natural relief")
	var points: Dictionary={}
	var valid:=true
	for i: int in vertices.size():
		var v:=vertices[i]
		var key:=Vector2i(roundi(v.x),roundi(v.z))
		valid=valid and not points.has(key) and absf(v.y-Terrain.height_at(v.x,v.z))<.0001
		points[key]=i
		valid=valid and normals[i].is_finite() and absf(normals[i].length()-1.0)<.0001 and normals[i].y>0.0
		valid=valid and colors[i].r+colors[i].g+colors[i].b+colors[i].a<=1.004
	_expect(valid,"Unique shared coordinates, exact height, finite normals and paint")
	var interpolation_error:=0.0
	var sample_count:=0
	for i in range(0,indices.size(),57):
		var a:=vertices[indices[i]]
		var b2:=vertices[indices[i+1]]
		var c:=vertices[indices[i+2]]
		var q:=a*0.23+b2*0.31+c*0.46
		interpolation_error=maxf(interpolation_error,absf(q.y-Terrain.surface_height_at(q.x,q.z)))
		sample_count+=1
	_expect(interpolation_error<0.002,"Rendered surface interpolation matches actual triangles")
	print("Surface samples %d, max interpolation error %.6fm"%[sample_count,interpolation_error])
	var edges: Dictionary={}
	var winding:=true
	var near_ok:=true
	for i: int in range(0,indices.size(),3):
		var a:=indices[i]
		var c:=indices[i+1]
		var d:=indices[i+2]
		var cross: Vector3=(vertices[c]-vertices[a]).cross(vertices[d]-vertices[a])
		winding=winding and cross.y<0.0
		if i<Terrain.NEAR_TRIANGLES*3:
			for j: int in [a,c,d]:
				near_ok=near_ok and absf(vertices[j].x)<=50 and absf(vertices[j].z)<=50
		for pair: Vector2i in [Vector2i(a,c),Vector2i(c,d),Vector2i(d,a)]:
			var key:=Vector2i(mini(pair.x,pair.y),maxi(pair.x,pair.y))
			edges[key]=int(edges.get(key,0))+1
	_expect(winding and near_ok,"Clockwise nondegenerate triangles, near collision subset")
	var boundary:=0
	var sealed:=true
	for key: Vector2i in edges:
		var count: int=edges[key]
		if count==1:
			var a:=vertices[key.x]
			var c:=vertices[key.y]
			sealed=sealed and ((absf(a.x)==800 and a.x==c.x) or (absf(a.z)==800 and a.z==c.z))
			boundary+=1
		else:
			sealed=sealed and count==2
	_expect(sealed and boundary==800,"All LOD transition edges stitched; only outer perimeter open")
	_expect(Terrain.height_at(-350,260)==Terrain.height_at(-350,260)
		and absf(Terrain.height_at(-350,260)-Terrain.height_at(350,260))>1.0,"Deterministic asymmetric landscape")
	var shape: ConcavePolygonShape3D=terrain.get_node("NearCollision/CollisionShape3D").shape
	_expect(shape.get_faces().size()==Terrain.NEAR_TRIANGLES*3,"Only near patch physical faces")
	root.add_child(terrain)
	await physics_frame
	await physics_frame
	var state:=root.world_3d.direct_space_state
	var ray:=PhysicsRayQueryParameters3D.create(Vector3(0,3,0),Vector3(0,-3,0),1)
	var hit:=state.intersect_ray(ray)
	_expect(not hit.is_empty() and absf(hit.position.y-Terrain.PAD_HEIGHT)<.001,"Actual pad collision ray")
	var contact_error:=0.0
	for x in range(-48,49,7):
		for z in range(-48,49,7):
			var px:=float(x)+0.23
			var pz:=float(z)+0.31
			var ground:=state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(px,30,pz),Vector3(px,-10,pz),1))
			if ground.is_empty(): contact_error=INF
			else: contact_error=maxf(contact_error,absf(ground.position.y-Terrain.surface_height_at(px,pz)))
	_expect(contact_error<0.002,"Rendered placement matches physical collision")
	var far_ray:=PhysicsRayQueryParameters3D.create(Vector3(70,300,0),Vector3(70,-100,0),1)
	_expect(state.intersect_ray(far_ray).is_empty(),"No distant collision")
	if FileAccess.file_exists(Terrain.Scene.MANIFEST):
		var real:=Terrain.load_material()
		_expect(real!=null and real.shader==Terrain.Layered.TEXTURED_SHADER,"Exact imported runtime terrain maps")
	else:
		_expect(Terrain.load_material()==null,"Missing review manifest fails closed")
	print("Landscape vertices %d, triangles %d, relief %.2fm, near max grade %.3f" %
		[vertices.size(),indices.size()/3,b.size.y,slope_max])
	terrain.queue_free()
	await process_frame
	print("CINEMATIC LANDSCAPE %d passed, %d failed" % [checks-failed,failed])
	quit(0 if failed==0 else 1)
