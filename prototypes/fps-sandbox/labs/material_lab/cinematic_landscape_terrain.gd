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
const MAX_TRIANGLES := 90000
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

static func height_at(x: float,z: float) -> float:
	if not is_finite(x) or not is_finite(z):
		return PAD_HEIGHT
	_ensure_noise()
	var outside := (Vector2(absf(x),absf(z))-PAD_HALF).max(Vector2.ZERO)
	var distance := outside.length()
	if distance<=0.0:
		return PAD_HEIGHT
	return lerpf(PAD_HEIGHT,_natural_height(x,z),smoothstep(0.0,GRADE_WIDTH,distance))

static func normal_at(x: float,z: float) -> Vector3:
	const DELTA := 0.50
	var dx := (height_at(x+DELTA,z)-height_at(x-DELTA,z))/(2.0*DELTA)
	var dz := (height_at(x,z+DELTA)-height_at(x,z-DELTA))/(2.0*DELTA)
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
		normals: PackedVector3Array,colors: PackedColorArray) -> int:
	if lookup.has(p):
		return lookup[p]
	var y:=height_at(p.x,p.y)
	var n:=normal_at(p.x,p.y)
	var index:=vertices.size()
	lookup[p]=index
	vertices.append(Vector3(p.x,y,p.y))
	normals.append(n)
	colors.append(_paint(p.x,p.y,y,n))
	return index

## Build a watertight (except outer perimeter) indexed heightfield. Every
## coarse cell touching a finer square edge inserts that edge's midpoint.
## The fan centre is sampled from the same function, not a skirt or overlap.
static func build_mesh() -> ArrayMesh:
	_ensure_noise()
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colors:=PackedColorArray()
	var indices:=PackedInt32Array()
	var lookup: Dictionary={}
	for ring: int in 5:
		var outer:=NEAR_EXTENT*(1<<ring)
		var inner:=0 if ring==0 else outer/2
		var step:=1<<ring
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
					if ring>0:
						var along_x:=a.y==b.y and absi(a.y)==inner and mini(a.x,b.x)>=-inner and maxi(a.x,b.x)<=inner
						var along_z:=a.x==b.x and absi(a.x)==inner and mini(a.y,b.y)>=-inner and maxi(a.y,b.y)<=inner
						if along_x or along_z:
							border.append((a+b)/2)
				var ids: Array[int]=[]
				for p: Vector2i in border:
					ids.append(_vertex(p,lookup,vertices,normals,colors))
				if ids.size()==4:
					indices.append_array(PackedInt32Array([ids[0],ids[1],ids[3],ids[1],ids[2],ids[3]]))
				else:
					var centre:=_vertex(Vector2i(x+step/2,z+step/2),lookup,vertices,normals,colors)
					for i: int in ids.size():
						indices.append_array(PackedInt32Array([centre,ids[i],ids[(i+1)%ids.size()]]))
	if indices.size()>MAX_TRIANGLES*3:
		return null
	var arrays: Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

## Explicit material entry point for CPU fixture tests, no implicit fallback.
static func build_with_material(material: Material,with_collision: bool=false) -> Node3D:
	if material==null:
		return null
	var mesh:=build_mesh()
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
