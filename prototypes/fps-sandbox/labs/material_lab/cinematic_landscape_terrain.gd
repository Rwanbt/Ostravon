extends RefCounted
## Original procedural landscape for a local cinematic review. One unit = one metre.
## Fixed nested grids; no streaming, no production terrain or global settings.
## Root must remain at identity for the world-space texture projection and height API.

const Scene = preload("res://labs/material_lab/material_realism_scene.gd")
const Layered = preload("res://systems/materials/terrain/material_terrain_reference.gd")
const EXTENT := 800
const NEAR_EXTENT := 50
const PAD_HEIGHT := -0.03
const PAD_HALF := Vector2(10.0,13.0)
const GRADE_WIDTH := 50.0
const NEAR_TRIANGLES := 20000
const LEGACY_MAX_TRIANGLES := 90000
const MAX_TRIANGLES := 180000
const LEGACY_STEPS := [1,2,4,8,16]
const RELIEF_STEPS := [1,2,4,4,8]
const IDS := ["soil_dry","rock_natural","sand_dry","grass_ground"]
const TILES := Vector4(4.0,2.38,1.5,2.51)
static var _layers: Array[FastNoiseLite] = []

static func _ensure_noise() -> void:
	if not _layers.is_empty():
		return
	# Independent seed domains; frequencies are in metres, not normalized UV.
	for spec: Array in [[17317,0.0018,3],[54163,0.0055,3],[81929,0.015,2],
			[41387,0.035,2],[91373,0.0032,2],[61519,0.009,2]]:
		var n := FastNoiseLite.new()
		n.seed=spec[0]
		n.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency=spec[1]
		n.fractal_type=FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves=spec[2]
		n.fractal_gain=0.46
		_layers.append(n)

static func _natural_height(x: float,z: float) -> float:
	var a := _layers[0].get_noise_2d(x,z)
	var b := _layers[1].get_noise_2d(x,z)
	var c := _layers[2].get_noise_2d(x,z)
	var d := _layers[3].get_noise_2d(x,z)
	var warp := _layers[4].get_noise_2d(x,z)
	var ridge_field := _layers[5].get_noise_2d(x+warp*140.0,z-warp*100.0)
	# A broad irregular valley running roughly north/south. The river-like
	# axis bends asymmetrically; no repeated sinusoidal hills or radial cones.
	var axis := 95.0*_layers[4].get_noise_2d(0.0,z)
	var lateral := absf(x-axis)
	var shoulder := smoothstep(55.0,420.0,lateral)
	var distant := smoothstep(110.0,650.0,absf(z))
	var ridge := pow(maxf(0.0,1.0-absf(ridge_field)),2.0)
	var mountain := 48.0+62.0*a+28.0*b+42.0*ridge
	var valley := 2.8+3.0*a+2.2*b+1.1*c+0.30*d
	# Far saddle and distant ridges close the view without making the
	# near valley steep. The smaller-scale relief grows outside the pad.
	# Distinct mid-distance shoulders and rounded moraines, outside the
	# walking pad. Their asymmetric silhouettes break the flat horizon.
	var moraine := 11.0*exp(-pow((x+44.0)/52.0,2.0)-pow((z+125.0)/70.0,2.0))
	var spur := 16.0*exp(-pow((x-86.0)/64.0,2.0)-pow((z+210.0)/90.0,2.0))
	var shelf := smoothstep(25.0,80.0,absf(x))*smoothstep(20.0,75.0,-z)
	return valley+shoulder*maxf(12.0,mountain) \
		+distant*(8.0+18.0*a+16.0*b)+shoulder*(7.0*c+1.2*d)+moraine+spur+shelf*(3.0+5.0*c)

## Broad asymmetric drainage valleys with coherent ridge spurs. Smooth the
## old absolute-value ridge cusp and keep the high-frequency relief bounded.
static func _refined_height(x:float,z:float)->float:
	var a:=_layers[0].get_noise_2d(x,z)
	var b:=_layers[1].get_noise_2d(x,z)
	var c:=_layers[2].get_noise_2d(x,z)
	var warp:=_layers[4].get_noise_2d(x,z)
	var axis:=95.0*_layers[4].get_noise_2d(0.0,z)
	var lateral:=absf(x-axis)
	var shoulder:=smoothstep(70.0,430.0,lateral)
	var distant:=smoothstep(140.0,670.0,absf(z))
	var r:=_layers[5].get_noise_2d(x+warp*140.0,z-warp*100.0)
	var ridge:=pow(clampf(1.0-sqrt(r*r+0.0225),0.0,1.0),2.0)
	# A warped drainage network carves channels into the shoulder, not the pad.
	var drainage:=_layers[1].get_noise_2d(x+warp*92.0+350.0,z-warp*85.0-190.0)
	var channel:=exp(-pow(drainage/0.115,2.0))
	var spur:=smoothstep(0.05,0.65,absf(drainage))
	var mountain:=62.0+71.0*a+32.0*b+45.0*ridge+18.0*spur-13.0*channel
	var valley:=2.8+3.0*a+2.2*b+1.1*c
	var moraine:=12.0*exp(-pow((x+44.0)/63.0,2.0)-pow((z+125.0)/92.0,2.0))
	var ridge_spur:=22.0*exp(-pow((x-86.0-0.18*(z+210.0))/70.0,2.0)-pow((z+210.0)/110.0,2.0))
	var shelf:=smoothstep(25.0,80.0,absf(x))*smoothstep(20.0,75.0,-z)
	return valley+shoulder*maxf(12.0,mountain)+distant*(10.0+20.0*a+13.0*b) \
		+shoulder*(5.0*c)+moraine+ridge_spur+shelf*(3.0+4.0*c)

static func height_at(x: float,z: float,refined:bool=true) -> float:
	if not is_finite(x) or not is_finite(z):
		return PAD_HEIGHT
	_ensure_noise()
	var outside := (Vector2(absf(x),absf(z))-PAD_HALF).max(Vector2.ZERO)
	var distance := outside.length()
	if distance<=0.0:
		return PAD_HEIGHT
	var old:=_natural_height(x,z)
	# The full physical 100m patch and a 5m normal stencil guard are unchanged.
	var blend:=smoothstep(55.0,135.0,maxf(absf(x),absf(z))) if refined else 0.0
	var natural:=lerpf(old,_refined_height(x,z),blend) if blend>0.0 else old
	return lerpf(PAD_HEIGHT,natural,smoothstep(0.0,GRADE_WIDTH,distance))

static func normal_at(x: float,z: float,refined:bool=true) -> Vector3:
	var delta:=lerpf(0.50,2.0,smoothstep(55.0,180.0,maxf(absf(x),absf(z)))) if refined else 0.50
	var dx := (height_at(x+delta,z,refined)-height_at(x-delta,z,refined))/(2.0*delta)
	var dz := (height_at(x,z+delta,refined)-height_at(x,z-delta,refined))/(2.0*delta)
	return Vector3(-dx,1.0,-dz).normalized()

static func _paint(x: float,z: float,y: float,normal: Vector3) -> Color:
	# Leave most coverage to the slope/height classifier. Explicit low
	# frequency soil/grass patches avoid a uniformly green distant hillside.
	var outside := (Vector2(absf(x),absf(z))-PAD_HALF).max(Vector2.ZERO).length()
	var pad := 1.0-smoothstep(0.0,24.0,outside)
	var patch := _layers[4].get_noise_2d(x+71.0,z-53.0)
	var small := _layers[2].get_noise_2d(x-93.0,z+17.0)
	var gentle := smoothstep(0.72,0.96,normal.y)
	var soil := gentle*0.38*smoothstep(-0.15,0.50,patch+0.20*small)
	var grass := gentle*0.68*smoothstep(-0.45,0.15,-patch+small*0.35)*smoothstep(-0.05,2.0,y)
	return Color(lerpf(soil,0.85,pad),0.0,0.0,grass*(1.0-pad))

## Load exactly the four terrain materials from the pinned 18-entry runtime
## manifest. Match source bytes and imported resource identity; no fallback.
static func load_material() -> ShaderMaterial:
	if not FileAccess.file_exists(Scene.MANIFEST) or FileAccess.get_sha256(Scene.MANIFEST)!=Scene.MANIFEST_SHA:
		return null
	var doc: Variant=JSON.parse_string(FileAccess.get_file_as_string(Scene.MANIFEST))
	if not doc is Dictionary or not doc.get("materials") is Array or doc.materials.size()!=18:
		return null
	var layers: Array[ORMMaterial3D] = []
	for i: int in IDS.size():
		var id: String=IDS[i]
		var entry: Dictionary={}
		for row: Dictionary in doc.materials:
			if row.get("id")==id:
				if not entry.is_empty():
					return null
				entry=row
		var folder: String=Scene.ROOT+id+"/"
		if entry.is_empty() or entry.get("material_path")!=folder+"material.tres" \
				or entry.get("tile_meters")!=[float(TILES[i]),float(TILES[i])]:
			# JSON numbers are doubles, whereas Vector4 components are float32.
			if entry.is_empty() or entry.get("material_path")!=folder+"material.tres":
				return null
			var tile: Variant=entry.get("tile_meters")
			if not tile is Array or tile.size()!=2 or not is_equal_approx(float(tile[0]),TILES[i]) \
					or not is_equal_approx(float(tile[1]),TILES[i]):
				return null
		for name: String in ["albedo.png","normal.png","orm.png","depth.png"]:
			var path: String=folder+name
			if not FileAccess.file_exists(path) or FileAccess.get_sha256(path)!=entry["maps"][name]["sha256"]:
				return null
		if FileAccess.get_sha256(folder+"material.tres")!=entry["material_sha256"] \
				or not ResourceLoader.exists(folder+"material.tres","Material"):
			return null
		var m:=load(folder+"material.tres") as ORMMaterial3D
		if m==null:
			return null
		var textures: Array[Texture2D]=[m.albedo_texture,m.normal_texture,m.orm_texture]
		var names := ["albedo.png","normal.png","orm.png"]
		for j: int in textures.size():
			var texture: Texture2D=textures[j]
			if not texture is CompressedTexture2D or texture.resource_path!=folder+names[j] \
					or texture.get_size()!=Vector2(int(entry["runtime_size"][0]),int(entry["runtime_size"][1])):
				return null
		layers.append(m)
	var result:=Layered.create_layered_material(layers,TILES,0.0,0.32,0.65,0.80,48.0)
	if result!=null:
		result.set_shader_parameter("slope_range",Vector2(0.035,0.24))
		result.set_shader_parameter("sand_range",Vector2(-1.0,3.0))
		result.set_shader_parameter("grass_range",Vector2(-0.2,3.8))
		result.set_shader_parameter("sand_range",Vector2(-0.8,0.25))
		result.set_shader_parameter("soil_tint",Color(0.65,0.67,0.54))
		result.set_shader_parameter("sand_tint",Color(0.77,0.77,0.68))
		result.set_shader_parameter("grass_tint",Color(0.63,0.78,0.43))
		result.set_shader_parameter("rock_tint",Color(0.78,0.80,0.76))
	return result

## Shared index for every integer XZ coordinate, including transition cells.
## All rings use the identical height and normal function at their boundaries.
static func _vertex(p: Vector2i,lookup: Dictionary,vertices: PackedVector3Array,
		normals: PackedVector3Array,colors: PackedColorArray,refined:bool) -> int:
	if lookup.has(p):
		return lookup[p]
	var y:=height_at(p.x,p.y,refined)
	var n:=normal_at(p.x,p.y,refined)
	var index:=vertices.size()
	lookup[p]=index
	vertices.append(Vector3(p.x,y,p.y))
	normals.append(n)
	colors.append(_paint(p.x,p.y,y,n))
	return index

## Build a watertight (except outer perimeter) indexed heightfield. Every
## coarse cell touching a finer square edge inserts that edge's midpoint.
## The fan centre is sampled from the same function, not a skirt or overlap.
static func build_mesh(refined:bool=true) -> ArrayMesh:
	_ensure_noise()
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colors:=PackedColorArray()
	var indices:=PackedInt32Array()
	var lookup: Dictionary={}
	var steps:=RELIEF_STEPS if refined else LEGACY_STEPS
	for ring: int in 5:
		var outer:=NEAR_EXTENT*(1<<ring)
		var inner:=0 if ring==0 else outer/2
		var step:int=steps[ring]
		for z: int in range(-outer,outer,step):
			for x: int in range(-outer,outer,step):
				if ring>0 and x>=-inner and x+step<=inner and z>=-inner and z+step<=inner:
					continue
				var corners: Array[Vector2i]=[Vector2i(x,z),Vector2i(x+step,z),
					Vector2i(x+step,z+step),Vector2i(x,z+step)]
				var border: Array[Vector2i]=[]
				for i: int in 4:
					var a:=corners[i]
					var b:=corners[(i+1)%4]
					border.append(a)
					if ring>0 and step>steps[ring-1]:
						var along_x:=a.y==b.y and absi(a.y)==inner and mini(a.x,b.x)>=-inner and maxi(a.x,b.x)<=inner
						var along_z:=a.x==b.x and absi(a.x)==inner and mini(a.y,b.y)>=-inner and maxi(a.y,b.y)<=inner
						if along_x or along_z:
							border.append((a+b)/2)
				var ids: Array[int]=[]
				for p: Vector2i in border:
					ids.append(_vertex(p,lookup,vertices,normals,colors,refined))
				if ids.size()==4:
					indices.append_array(PackedInt32Array([ids[0],ids[1],ids[3],ids[1],ids[2],ids[3]]))
				else:
					var centre:=_vertex(Vector2i(x+step/2,z+step/2),lookup,vertices,normals,colors,refined)
					for i: int in ids.size():
						indices.append_array(PackedInt32Array([centre,ids[i],ids[(i+1)%ids.size()]]))
	if indices.size()>(MAX_TRIANGLES if refined else LEGACY_MAX_TRIANGLES)*3:
		return null
	if refined:
		# Area-weighted geometric normals reduce mismatch between analytic
		# slopes and actual distant triangles. Preserve the near shading.
		var accumulated:=PackedVector3Array()
		accumulated.resize(vertices.size())
		for i in range(0,indices.size(),3):
			var a:=indices[i]
			var b:=indices[i+1]
			var c:=indices[i+2]
			var n:Vector3=(vertices[c]-vertices[a]).cross(vertices[b]-vertices[a])
			accumulated[a]+=n
			accumulated[b]+=n
			accumulated[c]+=n
		for i in vertices.size():
			var v:=vertices[i]
			var blend:=0.75*smoothstep(55.0,170.0,maxf(absf(v.x),absf(v.z)))
			if blend>0.0:
				normals[i]=normals[i].lerp(accumulated[i].normalized(),blend).normalized()
				colors[i]=_paint(v.x,v.z,v.y,normals[i])
	var arrays: Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

## Height of the rendered triangles, including the stitched transition fans.
## Dressing uses this rather than the continuous field between grid points.
static func surface_height_at(x:float,z:float,refined:bool=true)->float:
	if not is_finite(x) or not is_finite(z) or maxf(absf(x),absf(z))>EXTENT: return height_at(x,z,refined)
	var steps:=RELIEF_STEPS if refined else LEGACY_STEPS
	var ring:=0
	while ring<4 and maxf(absf(x),absf(z))>float(NEAR_EXTENT*(1<<ring)):
		ring+=1
	var step:int=steps[ring]
	var outer:=NEAR_EXTENT*(1<<ring)
	var cell:=Vector2i(mini(floori(x/step)*step,outer-step),mini(floori(z/step)*step,outer-step))
	# At the positive/negative ring edge choose the cell containing the point;
	# equality is shared, so the adjacent fine cell is also valid.
	var inner:=0 if ring==0 else NEAR_EXTENT*(1<<(ring-1))
	var corners:Array[Vector2i]=[cell,cell+Vector2i(step,0),cell+Vector2i(step,step),cell+Vector2i(0,step)]
	var border:Array[Vector2i]=[]
	for i in 4:
		var a:=corners[i]
		var b:=corners[(i+1)%4]
		border.append(a)
		if ring>0 and step>steps[ring-1]:
			var along_x:=a.y==b.y and absi(a.y)==inner and mini(a.x,b.x)>=-inner and maxi(a.x,b.x)<=inner
			var along_z:=a.x==b.x and absi(a.x)==inner and mini(a.y,b.y)>=-inner and maxi(a.y,b.y)<=inner
			if along_x or along_z: border.append((a+b)/2)
	var q:=Vector2(x,z)
	if border.size()==4:
		var f:=(q-Vector2(cell))/float(step)
		if f.x+f.y<=1.0: return _triangle_height(q,corners[0],corners[1],corners[3],refined)
		return _triangle_height(q,corners[1],corners[2],corners[3],refined)
	var centre:=cell+Vector2i(step/2,step/2)
	for i in border.size():
		var a:=border[i]
		var b:=border[(i+1)%border.size()]
		var ab:=Vector2(a-centre)
		var ac:=Vector2(b-centre)
		var delta:=q-Vector2(centre)
		var det:=ab.cross(ac)
		var u:=delta.cross(ac)/det
		var v:=ab.cross(delta)/det
		if u>=-0.00001 and v>=-0.00001 and u+v<=1.00001:
			return _triangle_height(q,centre,a,b,refined)
	return height_at(x,z,refined)

static func _triangle_height(q:Vector2,a:Vector2i,b:Vector2i,c:Vector2i,refined:bool)->float:
	var ab:=Vector2(b-a)
	var ac:=Vector2(c-a)
	var delta:=q-Vector2(a)
	var det:=ab.cross(ac)
	var u:=delta.cross(ac)/det
	var v:=ab.cross(delta)/det
	return (1.0-u-v)*height_at(a.x,a.y,refined)+u*height_at(b.x,b.y,refined)+v*height_at(c.x,c.y,refined)

## Explicit material entry point for CPU fixture tests, no implicit fallback.
static func build_with_material(material: Material,with_collision: bool=false,refined:bool=true) -> Node3D:
	if material==null:
		return null
	var mesh:=build_mesh(refined)
	if mesh==null:
		return null
	var root:=Node3D.new()
	root.name="CinematicLandscapeTerrain"
	var instance:=MeshInstance3D.new()
	instance.name="Landscape"
	instance.mesh=mesh
	instance.material_override=material
	root.add_child(instance)
	if with_collision:
		var arrays:=mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		var faces:=PackedVector3Array()
		faces.resize(NEAR_TRIANGLES*3)
		for i: int in faces.size():
			faces[i]=vertices[indices[i]]
		var shape:=ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		var collider:=CollisionShape3D.new()
		collider.name="CollisionShape3D"
		collider.shape=shape
		var body:=StaticBody3D.new()
		body.name="NearCollision"
		body.collision_layer=1
		body.collision_mask=0
		body.add_child(collider)
		root.add_child(body)
	root.set_meta("extent_m",EXTENT*2)
	root.set_meta("near_collision_extent_m",NEAR_EXTENT*2 if with_collision else 0)
	root.set_meta("triangle_count",mesh.surface_get_array_index_len(0)/3)
	return root

static func build(with_collision: bool=false) -> Node3D:
	return build_with_material(load_material(),with_collision)
