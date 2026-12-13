extends RefCounted
## Original deterministic near-field dressing. Static visual only.
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
const ROCK_PATH="res://assets/materials/runtime_candidates/rock_natural/material.tres"

static func _rock_mesh(seed: int)->ArrayMesh:
	var sphere:=SphereMesh.new()
	sphere.radius=0.5
	sphere.height=1.0
	sphere.radial_segments=12
	sphere.rings=6
	var arrays:=sphere.get_mesh_arrays()
	var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var noise:=FastNoiseLite.new()
	noise.seed=seed
	noise.frequency=3.0
	for i in v.size():
		var p:=v[i]
		var f:=1.0+noise.get_noise_3dv(p)*0.45
		v[i]=Vector3(p.x*f,p.y*f*0.68,p.z*f)
	arrays[Mesh.ARRAY_VERTEX]=v
	# Regenerate normals from deformed indexed geometry, retaining UVs.
	arrays[Mesh.ARRAY_NORMAL]=null
	arrays[Mesh.ARRAY_TANGENT]=null
	var temp:=ArrayMesh.new()
	temp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var st:=SurfaceTool.new()
	st.create_from(temp,0)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()

static func _tuft_mesh()->ArrayMesh:
	var rng:=RandomNumberGenerator.new()
	rng.seed=19051
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 9:
		var theta:=rng.randf_range(0,TAU)
		var axis:=Vector3(cos(theta),0,sin(theta))
		var side:=Vector3(-axis.z,0,axis.x)
		var base:=axis*rng.randf_range(0.005,0.065)
		var h:=rng.randf_range(0.14,0.34)
		var w:=rng.randf_range(0.008,0.018)
		var middle:=base+axis*h*0.25+Vector3.UP*h*0.52
		var tip:=base+axis*h*0.65+Vector3.UP*h
		var points:=[base-side*w,base+side*w,middle-side*w*0.55,middle+side*w*0.55,tip]
		for index in [0,2,1,1,2,3,2,4,3]:
			st.set_color(Color(0.075,0.105,0.035) if index<2 else (Color(0.14,0.19,0.065) if index<4 else Color(0.25,0.29,0.095)))
			st.add_vertex(points[index])
	st.generate_normals()
	return st.commit()

static func _instances(root:Node3D,label:String,mesh:Mesh,mat:Material,transforms:Array[Transform3D],colors:Array[Color])->void:
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=mesh
	mm.instance_count=transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i,transforms[i])
		mm.set_instance_color(i,colors[i])
	var node:=MultiMeshInstance3D.new()
	node.name=label
	node.multimesh=mm
	node.material_override=mat
	root.add_child(node)

static func build()->Node3D:
	var root:=Node3D.new()
	root.name="LandscapeDetails"
	var rng:=RandomNumberGenerator.new()
	rng.seed=129761
	var rock:=load(ROCK_PATH) as ORMMaterial3D
	if rock==null:
		root.free()
		return null
	rock=rock.duplicate(false) as ORMMaterial3D
	rock.uv1_scale=Vector3(1.0,1.0,1.0)
	rock.vertex_color_use_as_albedo=true
	var rock_count:=0
	for variant in 3:
		var transforms:Array[Transform3D]=[]
		var colors:Array[Color]=[]
		for i in 145:
			var x:=rng.randf_range(-100,100)
			var z:=rng.randf_range(-145,50)
			if absf(x)<12 and absf(z)<15: continue
			var y:=Terrain.surface_height_at(x,z)
			var scale:=rng.randf_range(0.23,1.35)
			if rng.randf()<0.08: scale*=2.0
			var basis:=Basis.from_euler(Vector3(rng.randf_range(-0.15,0.15),rng.randf_range(0,TAU),rng.randf_range(-0.15,0.15))).scaled(Vector3(scale,scale*rng.randf_range(0.60,1.0),scale*rng.randf_range(0.7,1.2)))
			transforms.append(Transform3D(basis,Vector3(x,y+scale*0.12,z)))
			var v:=rng.randf_range(0.72,1.0)
			colors.append(Color(v,v,v))
		_instances(root,"RockCluster"+str(variant),_rock_mesh(315+variant),rock,transforms,colors)
		rock_count+=transforms.size()
	var grass:=StandardMaterial3D.new()
	grass.vertex_color_use_as_albedo=true
	grass.cull_mode=BaseMaterial3D.CULL_DISABLED
	grass.roughness=0.92
	var grass_count:=0
	var patch_noise:=FastNoiseLite.new()
	patch_noise.seed=13781
	patch_noise.frequency=0.16
	var tufts:=_tuft_mesh()
	# Chunk batches keep off-screen dressing out of the visible draw set.
	for cx in range(-3,4):
		for cz in range(-4,2):
			var transforms:Array[Transform3D]=[]
			var colors:Array[Color]=[]
			for i in 360:
				var x:=cx*20.0+rng.randf_range(-10,10)
				var z:=cz*20.0+rng.randf_range(-10,10)
				if absf(x)<11 and absf(z)<14: continue
				var y:=Terrain.surface_height_at(x,z)
				var slope:=Vector2(Terrain.surface_height_at(x+0.5,z)-y,Terrain.surface_height_at(x,z+0.5)-y).length()*2.0
				if slope>0.65 or patch_noise.get_noise_2d(x,z)<-0.18: continue
				var s:=rng.randf_range(0.55,1.35)
				transforms.append(Transform3D(Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3(s,s,s)),Vector3(x,y-0.01,z)))
				var v:=rng.randf_range(0.72,1.0)
				colors.append(Color(v,v,v))
			if not transforms.is_empty():
				_instances(root,"Grass_%d_%d"%[cx,cz],tufts,grass,transforms,colors)
				grass_count+=transforms.size()
	root.set_meta("rock_count",rock_count)
	root.set_meta("grass_count",grass_count)
	return root
