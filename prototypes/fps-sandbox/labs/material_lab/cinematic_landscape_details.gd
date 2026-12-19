extends RefCounted
## Original deterministic near-field dressing. Static visual only.
const LitterField=preload("res://labs/material_lab/cinematic_litter_field.gd")
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
const ROCK_PATH="res://assets/materials/runtime_candidates/rock_natural/material.tres"

static func _rock_mesh(seed: int,refined:bool=false)->ArrayMesh:
	var sphere:=SphereMesh.new()
	sphere.radius=0.5
	sphere.height=1.0
	sphere.radial_segments=16 if refined else 12
	sphere.rings=8 if refined else 6
	var arrays:=sphere.get_mesh_arrays()
	var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var noise:=FastNoiseLite.new()
	noise.seed=seed
	noise.frequency=3.0
	for i in v.size():
		var p:=v[i]
		var f:=1.0+noise.get_noise_3dv(p)*0.45
		if refined:
			# Asymmetric fracture planes with a broad buried base.
			var q:=p*f
			q.y=minf(q.y,0.24+0.38*q.x+0.12*q.z)
			q.x=clampf(q.x,-0.43+0.12*q.z,0.46-0.18*q.y)
			v[i]=Vector3(q.x,q.y*0.78,q.z)
		else: v[i]=Vector3(p.x*f,p.y*f*0.68,p.z*f)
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

static func _instances(root:Node3D,label:String,mesh:Mesh,mat:Material,transforms:Array[Transform3D],colors:Array[Color],reduced:Mesh=null,grass_shadow_lod:bool=false)->void:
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
	if reduced!=null or grass_shadow_lod:
		# Precompute the conservative union from CPU source transforms, not
		# GPU readback (dummy renderer cannot supply actual instance data).
		var local_bounds:=mesh.get_aabb() if reduced==null else mesh.get_aabb().merge(reduced.get_aabb())
		var bounds:=transforms[0]*local_bounds
		for i in range(1,transforms.size()): bounds=bounds.merge(transforms[i]*local_bounds)
		if reduced!=null:
			mm.custom_aabb=bounds
			node.set_meta("lod_reduced",reduced)
			node.set_meta("lod_bounds",bounds)
		if grass_shadow_lod: node.set_meta("grass_shadow_bounds",bounds)
	root.add_child(node)

static func build_legacy()->Node3D:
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


## Review-only vegetation. Fixed placement bands, optional dynamic mesh detail.
## A shared material retains the weather adapter. No physics objects.
const GRASS_LIMIT:=65000
const ROCK_LIMIT:=1400
const BATCH_LIMIT:=580
const FAR_LIMIT:=12000
const FAR_TRIANGLE_LIMIT:=450000
const GRASS_TRIANGLE_LIMIT:=5000000

static func _noise(seed:int,frequency:float)->FastNoiseLite:
	var n:=FastNoiseLite.new()
	n.seed=seed
	n.frequency=frequency
	n.fractal_octaves=2
	return n

static func _habitat(x:float,z:float,patch:FastNoiseLite,local:FastNoiseLite)->float:
	var outside:=(Vector2(absf(x),absf(z))-Terrain.PAD_HALF).max(Vector2.ZERO).length()
	var slope:=1.0-Terrain.normal_at(x,z).y
	var field:=patch.get_noise_2d(x,z)*0.75+local.get_noise_2d(x,z)*0.25
	return smoothstep(2.0,9.0,outside)*(1.0-smoothstep(0.06,0.22,slope))*lerpf(0.12,1.0,smoothstep(-0.38,0.36,field))

## Branch-local cylindrical UVs avoid world-space grain sliding during wind.
static func _wood_branch(st:SurfaceTool,base:Vector3,tip:Vector3,radius:float,sides:int,dry:bool)->void:
	var tangent:=(tip-base).normalized()
	var across:=tangent.cross(Vector3.UP).normalized()
	if across.length_squared()<0.01: across=Vector3.RIGHT
	var around:=tangent.cross(across).normalized()
	var color:=Color(0.23,0.17,0.10) if dry else Color(0.19,0.14,0.073)
	for side in sides:
		var points:Array[Vector3]=[]
		var uv:Array[Vector2]=[]
		for row in 2:
			for corner in 2:
				var u:=float(side+corner)/float(sides)
				var angle:=TAU*u
				var outward:=across*cos(angle)+around*sin(angle)
				points.append(base.lerp(tip,float(row))+outward*radius*(1.0 if row==0 else 0.30))
				uv.append(Vector2(u,float(row)))
		for k in [0,2,1,1,2,3]:
			st.set_color(color)
			st.set_uv(uv[k])
			# x=0: opaque, y=0.5/1: living bark / dry exposed twig.
			st.set_uv2(Vector2(0,1.0 if dry else 0.5))
			st.add_vertex(points[k])
		# Close the tapered tip, avoiding an open tube in close review.
		for k in [3,2,4]:
			st.set_color(color)
			st.set_uv(uv[k] if k<4 else (uv[2]+uv[3])*0.5)
			st.set_uv2(Vector2(0,1.0 if dry else 0.5))
			st.add_vertex(points[k] if k<4 else tip)

## Small low shrub: branched silhouettes with paired, folded elliptical
## leaves; the same rooted wind shader still applies, within its cull margin.
static func _scrub_mesh(near:bool)->ArrayMesh:
	var rng:=RandomNumberGenerator.new()
	rng.seed=77139
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in (7 if near else 4):
		var angle:=TAU*float(i)/7.0+rng.randf_range(-0.22,0.22)
		var axis:=Vector3(cos(angle),0,sin(angle))
		var h:=rng.randf_range(0.18,0.39)
		var base:=axis*0.025
		var reach:=rng.randf_range(0.13,0.25)
		var tip:=base+axis*reach+Vector3.UP*h
		var side:=Vector3(-axis.z,0,axis.x)
		_wood_branch(st,base,tip,0.0045,6 if near else 3,false)
		if i%3==0:
			var fork:=base.lerp(tip,0.42)
			_wood_branch(st,fork,fork+axis*0.075+side*0.045+Vector3.UP*0.065,0.0025,4 if near else 3,true)
		for row in (3 if near else 2):
			var t:=0.30+float(row)*0.27
			var stem:=base.lerp(tip,t)
			for sign_value:float in [-1.0,1.0]:
				var direction:=(axis*0.45+side*sign_value+Vector3.UP*rng.randf_range(0.15,0.65)).normalized()
				var width_axis:=direction.cross(Vector3.UP).normalized()
				var length:=rng.randf_range(0.055,0.105)*(1.0-0.25*t)
				var width:=length*0.31
				var mid:=stem+direction*length*0.48
				var points:=[stem,mid-width_axis*width,mid+Vector3.UP*width*0.28,mid+width_axis*width,stem+direction*length]
				var shade:=Color(0.11,0.19,0.071).lerp(Color(0.23,0.26,0.11),rng.randf()*0.7)
				for j in ([0,1,2,0,2,3,1,4,2,2,4,3] if near else [0,1,4,0,4,3]):
					var c:=shade*(0.78 if j==1 else 1.0)
					c.a=1.0
					st.set_color(c)
					st.set_uv([Vector2(0.5,0),Vector2(0,0.48),Vector2(0.5,0.48),Vector2(1,0.48),Vector2(0.5,1)][j])
					st.set_uv2(Vector2(0.68,1.0))
					st.add_vertex(points[j])
	st.generate_normals()
	return st.commit()

## Tapered ribbons with a folded midrib at the higher geometry tier.
static func _meadow_mesh(species:int,near:bool)->ArrayMesh:
	if species==3: return _scrub_mesh(near)
	var rng:=RandomNumberGenerator.new()
	rng.seed=19051+species*197
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blades: int=[10,8,11,14][species] if near else [6,5,7,8][species]
	var segments:=3 if near else 2
	var palette:Array[Color]=[Color(0.105,0.155,0.047),Color(0.19,0.205,0.071),Color(0.115,0.18,0.092),Color(0.16,0.20,0.085)]
	for i in blades:
		var angle:=rng.randf_range(0,TAU)
		var axis:=Vector3(cos(angle),0,sin(angle))
		var side:=Vector3(-axis.z,0,axis.x)
		var spread:float=[0.070,0.085,0.055][species]
		var base:=axis*rng.randf_range(0.005,spread)
		var h:=rng.randf_range(0.16,0.35)*float([1.0,1.18,0.75][species])
		var width:=rng.randf_range(0.0065,0.014)*float([1.0,0.78,1.9][species])
		var lean:=rng.randf_range(0.35,0.95)*float([0.9,0.56,1.28][species])
		var color:=palette[species]*rng.randf_range(0.76,1.16)
		color.a=1.0
		for j in segments:
			var rows:Array[Vector3]=[]
			var shades:Array[Color]=[]
			for k in 2:
				var t:=float(j+k)/float(segments)
				var mid:=base+axis*h*lean*t*t+Vector3.UP*h*(t-0.20*t*t*t)
				var w:=width*maxf(0.015,((1.0-t)*lerpf(0.65,1.35,sin(t*PI))) if species!=2 else pow(maxf(0.0,sin(t*PI)),0.7)*0.85+0.12*(1.0-t))
				var fold:=axis*w*0.36 if near else Vector3.ZERO
				var shade:=color.lerp(Color(0.31,0.32,0.12),0.38*t*t)*lerpf(0.64,1.15,t)
				shade.a=1.0
				rows.append_array([mid-side*w,mid+fold,mid+side*w])
				shades.append_array([shade*0.88,shade,shade*1.03])
			for index in ([0,3,1,1,3,4,1,4,2,2,4,5] if near else [0,3,2,2,3,5]):
				# Retain a tapered but non-degenerate tip and per-half normals.
				st.set_color(Color(shades[index].r,shades[index].g,shades[index].b,1.0))
				st.set_uv(Vector2(float(index%3)*0.5,float(j+index/3)/float(segments)))
				# Normalized optical thickness and morphology, not metric measurements.
				st.set_uv2(Vector2([0.38,0.53,0.27][species],float(species)/3.0))
				st.add_vertex(rows[index])
		# Two taller stems with small crossed, tapered seed heads.
		if species==1 and near and i<2:
			var stalk:=base+axis*h*0.22+Vector3.UP*h*1.04
			var top:=stalk+Vector3.UP*0.045
			var seed_color:=Color(0.29,0.26,0.12)
			for p in [base-side*0.0025,stalk,base+side*0.0025]:
				st.set_color(Color(0.17,0.19,0.065))
				st.set_uv(Vector2(-1,-1))
				st.set_uv2(Vector2.ZERO)
				st.add_vertex(p)
			for cross_axis in [side,axis]:
				var mid:=stalk.lerp(top,0.46)
				for p in [stalk,mid-cross_axis*0.008,top,stalk,top,mid+cross_axis*0.008]:
					st.set_color(seed_color)
					st.set_uv(Vector2(-1,-1))
					st.set_uv2(Vector2.ZERO)
					st.add_vertex(p)
	st.generate_normals()
	return st.commit()

## Deterministic plan separated from material loading for CPU qualification.
static func populate(root:Node3D,rock:ORMMaterial3D,inspect_batch:Callable=Callable(),far_cover:bool=true)->bool:
	if not is_instance_valid(root) or rock==null or root.get_child_count()!=0: return false
	var grass:=StandardMaterial3D.new()
	grass.vertex_color_use_as_albedo=true
	grass.cull_mode=BaseMaterial3D.CULL_DISABLED
	grass.roughness=0.92
	grass.set_meta("leaf_detail",true)
	grass.set_meta("botanical_detail",true)
	var habitat:=_noise(13781,0.045)
	var local:=_noise(71837,0.19)
	var species_field:=_noise(53119,0.024)
	var litter:=LitterField.new()
	var meshes:Array[ArrayMesh]=[]
	for lod in 2:
		for species in 4: meshes.append(_meadow_mesh(species,lod==0))
	var counts:=[0,0,0,0]
	var grass_count:=0
	var grass_triangles:=0
	# Dense playable valley, lower density beyond it; one material, at most
	# two batches per 16m square. Jittered cells avoid visible random clumps
	# within a patch without losing the large scale ecological variation.
	for cz in range(-7,5):
		for cx in range(-6,7):
			var centre:=Vector2(cx*16.0,cz*16.0)
			var distance:=maxf(absf(centre.x),absf(centre.y))
			var near:=distance<=64.0
			var divisions:=28 if near else 15
			var rng:=RandomNumberGenerator.new()
			rng.seed=129761+(cx+100)*7919+(cz+100)*104729
			var kind:=clampi(floori((species_field.get_noise_2dv(centre)*2.1+1.0)*1.5),0,2)
			var main:Array[Transform3D]=[]
			var main_colors:Array[Color]=[]
			var scrub:Array[Transform3D]=[]
			var scrub_colors:Array[Color]=[]
			var cell:=16.0/float(divisions)
			for iz in divisions:
				for ix in divisions:
					var x:=centre.x-8.0+(float(ix)+rng.randf_range(0.08,0.92))*cell
					var z:=centre.y-8.0+(float(iz)+rng.randf_range(0.08,0.92))*cell
					var suitability:=_habitat(x,z,habitat,local)
					if rng.randf()>suitability: continue
					var is_scrub:=rng.randf()<0.048* suitability
					var scale:=rng.randf_range(0.65,1.30)*(1.1 if is_scrub else 1.0)
					var basis:=Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3(scale,scale*rng.randf_range(0.85,1.12),scale))
					var ground:=Terrain.surface_height_at(x,z)
					var transform:=Transform3D(basis,Vector3(x,ground-0.025,z))
					var v:=rng.randf_range(0.74,1.10)
					var tint:=Color(v,minf(1.0,v*rng.randf_range(0.88,1.08)),v*rng.randf_range(0.78,1.05))
					if is_scrub:
						scrub.append(transform)
						scrub_colors.append(tint)
					else:
						main.append(transform)
						main_colors.append(tint)
			var lod:=0 if near else 1
			for variant in 2:
				var transforms:=main if variant==0 else scrub
				if transforms.is_empty(): continue
				var species:=kind if variant==0 else 3
				# Avoid tiny independent scrub draws in distant patches.
				if variant==1 and transforms.size()<6:
					continue
				var mesh:=meshes[lod*4+species]
				var label:="Grass_%d_%d_%d"%[cx,cz,species]
				var colors:=main_colors if variant==0 else scrub_colors
				if inspect_batch.is_valid(): inspect_batch.call(label,transforms,colors,mesh)
				_instances(root,label,mesh,grass,transforms,colors,meshes[4+species] if near else null,species!=3)
				litter.add_batch(transforms,1 if species==3 else 0)
				counts[species]+=transforms.size()
				grass_count+=transforms.size()
				grass_triangles+=transforms.size()*mesh.surface_get_array_len(0)/3
	var rng:=RandomNumberGenerator.new()
	rng.seed=91651
	var rock_count:=0
	for variant in 4:
		var transforms:Array[Transform3D]=[]
		var colors:Array[Color]=[]
		for i in 470:
			var x:=rng.randf_range(-145,145)
			var z:=rng.randf_range(-185,95)
			if absf(x)<13 and absf(z)<16: continue
			var n:=Terrain.normal_at(x,z)
			var field:=habitat.get_noise_2d(x+21.0,z-53.0)
			if rng.randf()>clampf(0.25+0.65*(1.0-n.y)+0.65*maxf(field,0.0),0.0,0.85): continue
			var scale:=rng.randf_range(0.18,0.85)
			if rng.randf()<0.12: scale*=rng.randf_range(2.0,4.0)
			var basis:=Basis.from_euler(Vector3(rng.randf_range(-0.22,0.22),rng.randf_range(0,TAU),rng.randf_range(-0.22,0.22))).scaled(Vector3(scale,scale*rng.randf_range(0.5,0.95),scale*rng.randf_range(0.7,1.45)))
			transforms.append(Transform3D(basis,Vector3(x,Terrain.surface_height_at(x,z)+scale*0.03,z)))
			var v:=rng.randf_range(0.55,0.94)
			colors.append(Color(v,v*rng.randf_range(0.94,1.04),v*rng.randf_range(0.88,1.02)))
		var label:="RockCluster"+str(variant)
		var mesh:=_rock_mesh(621+variant,true)
		if inspect_batch.is_valid(): inspect_batch.call(label,transforms,colors,mesh)
		_instances(root,label,mesh,rock,transforms,colors)
		litter.add_batch(transforms,2)
		rock_count+=transforms.size()
	var far:=_populate_far(root,grass,_distant_scrub_mesh(),inspect_batch,litter) if far_cover else Vector2i.ZERO
	root.set_meta("litter_field",litter.image())
	root.set_meta("litter_sources",Vector2i(litter.plant_sources,litter.rock_sources))
	root.set_meta("far_count",far.x)
	root.set_meta("far_triangles",far.y)
	root.set_meta("near_grass_count",grass_count)
	grass_count+=far.x
	grass_triangles+=far.y
	root.set_meta("grass_count",grass_count)
	root.set_meta("species_counts",counts)
	root.set_meta("grass_triangles",grass_triangles)
	root.set_meta("rock_count",rock_count)
	return grass_count>0 and grass_count<=GRASS_LIMIT and grass_triangles<=GRASS_TRIANGLE_LIMIT and rock_count<=ROCK_LIMIT and root.get_child_count()<=BATCH_LIMIT and far.x<=FAR_LIMIT and far.y<=FAR_TRIANGLE_LIMIT

## Compact canopy masses for the far band. Four irregular overlapping lobes
## approximate foliage at sub-leaf screen sizes, rather than vanishing cards.
## Each lobe has 20 triangles; no transparent overdraw or extra materials.
static func _distant_scrub_mesh()->ArrayMesh:
	var rng:=RandomNumberGenerator.new()
	rng.seed=820311
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for lobe in 4:
		var angle:=float(lobe)*TAU/4.0+rng.randf_range(-0.2,0.2)
		var axis:=Vector3(cos(angle),0,sin(angle))
		var centre:=axis*rng.randf_range(0.13,0.23)+Vector3.UP*rng.randf_range(0.18,0.24)
		var radius:=rng.randf_range(0.23,0.34)
		var height:=centre.y
		var rings:Array[Vector3]=[]
		for row in 2:
			for j in 5:
				var a:=TAU*float(j)/5.0+float(row)*0.28+angle
				var radial:=radius*rng.randf_range(0.83,1.12)*(1.0 if row==0 else 0.79)
				rings.append(centre+Vector3(cos(a)*radial,height*(-0.40 if row==0 else 0.43),sin(a)*radial))
		var vertices:Array[Vector3]=[centre-Vector3.UP*height,centre+Vector3.UP*height*1.35]
		vertices.append_array(rings)
		var shade:=Color(0.085,0.145,0.049).lerp(Color(0.18,0.22,0.083),rng.randf()*0.72)
		for j in 5:
			var a:=2+j
			var b:=2+(j+1)%5
			var c:=7+j
			var d:=7+(j+1)%5
			for index in [0,b,a,a,b,c,b,d,c,c,d,1]:
				var v:=vertices[index]
				var tone:=shade*lerpf(0.66,1.18,clampf(v.y/0.55,0.0,1.0))
				st.set_color(Color(tone.r,tone.g,tone.b,1.0))
				st.set_uv(Vector2(-1,-1))
				st.set_uv2(Vector2.ZERO)
				st.add_vertex(v)
	st.generate_normals()
	return st.commit()

## Sparse scrub colonies extend the grassland into the valley shoulders.
## Independent seed domain, rectangular exclusion matches the near grid.
## Fixed 64m batches and simple geometry; no camera-dependent switching.
static func _populate_far(root:Node3D,material:StandardMaterial3D,mesh:ArrayMesh,inspect_batch:Callable,litter:RefCounted)->Vector2i:
	var habitat:=_noise(87131,0.012)
	var patch:=_noise(91521,0.055)
	var total:=0
	var triangles:=0
	for cz in range(-8,8):
		for cx in range(-8,8):
			var rng:=RandomNumberGenerator.new()
			rng.seed=341171+(cx+100)*7919+(cz+100)*104729
			var transforms:Array[Transform3D]=[]
			var colors:Array[Color]=[]
			for iz in 11:
				for ix in 11:
					var x:=cx*64.0+(float(ix)+rng.randf_range(0.08,0.92))*64.0/11.0
					var z:=cz*64.0+(float(iz)+rng.randf_range(0.08,0.92))*64.0/11.0
					var edge:=Vector2(maxf(maxf(-104.0-x,x-104.0),0.0),maxf(maxf(-120.0-z,z-72.0),0.0)).length()
					if edge<=0.0: continue
					var h:=Terrain.surface_height_at(x,z)
					var n:=Terrain.normal_at(x,z)
					var climate:=habitat.get_noise_2d(x,z)*0.74+patch.get_noise_2d(x,z)*0.26
					var probability:=smoothstep(0.0,22.0,edge)*smoothstep(0.80,0.96,n.y)*(1.0-smoothstep(85.0,145.0,h))*smoothstep(-0.33,0.36,climate)*0.82
					if rng.randf()>probability: continue
					var scale:=rng.randf_range(1.6,3.8)
					var basis:=Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3(scale,scale*rng.randf_range(0.65,0.95),scale))
					transforms.append(Transform3D(basis,Vector3(x,h-0.025,z)))
					var shade:=rng.randf_range(0.72,1.02)
					colors.append(Color(shade,shade*rng.randf_range(0.93,1.03),shade*rng.randf_range(0.76,0.99)))
			if transforms.is_empty(): continue
			var label:="Grass_Far_%d_%d"%[cx,cz]
			if inspect_batch.is_valid(): inspect_batch.call(label,transforms,colors,mesh)
			_instances(root,label,mesh,material,transforms,colors)
			litter.add_batch(transforms,1)
			total+=transforms.size()
			triangles+=transforms.size()*mesh.surface_get_array_len(0)/3
	return Vector2i(total,triangles)

static func uses_refined_dressing(renderer:String)->bool:
	return renderer=="forward_plus"

static func build()->Node3D:
	# Avoid imposing the unqualified heavier geometry on reduced backends.
	if not uses_refined_dressing(RenderingServer.get_current_rendering_method()): return build_legacy()
	var rock:=load(ROCK_PATH) as ORMMaterial3D
	if rock==null: return null
	rock=rock.duplicate(false) as ORMMaterial3D
	rock.uv1_scale=Vector3.ONE
	rock.vertex_color_use_as_albedo=true
	var root:=Node3D.new()
	root.name="LandscapeDetails"
	if not populate(root,rock):
		root.free()
		return null
	return root
