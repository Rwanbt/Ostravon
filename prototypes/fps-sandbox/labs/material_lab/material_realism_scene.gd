extends RefCounted
## Local visual reference, not a production master or collision authoring tool.
## 0: flat native PBR; 1: metric relief and construction geometry;
## 2: same geometry + contextual surface shading; 3: aged geometry + mineral microstructure.
const Metric = preload("res://labs/arena_lab/arena_metric_box_visual.gd")
const Masonry = preload("res://systems/materials/architecture/masonry_real_geometry.gd")
const Realism = preload("res://systems/materials/architecture/realism_surface.gd")
const Paving = preload("res://systems/materials/architecture/realism_paving_mesh.gd")
const RgbReview = preload("res://labs/material_lab/realism_rgb_library.gd")
const ROOT := "res://assets/materials/runtime_candidates/"
const MANIFEST := "res://runtime_manifest.json"
const MANIFEST_SHA := "17b9f3a6518a4a67cf63ad53ce2f591cbdc6934c1696c9283360e6a94d7212fc"
const IDS := ["brick_red","cobble_stone","concrete_rough","concrete_smooth","aluminum_painted","steel_plate","asphalt_road"]
const WINDOW := Rect2(-0.8,0.96,1.6,0.96)
const WALL_W := 4.8
const WALL_H := 2.4
const WALL_T := 0.20
const VIEWS := [
	[Vector3(3.65,2.0,6.7),Vector3(0.6,1.1,0.35),49.0],
	[Vector3(-2.2,1.44,1.36),Vector3(-0.95,1.27,0.0),48.0],
	[Vector3(-1.35,0.68,2.65),Vector3(0.0,0.03,1.0),48.0],
	[Vector3(2.6,1.55,2.8),Vector3(1.7,1.0,0.05),48.0],
	[Vector3(-0.95,1.36,0.43),Vector3(-2.2,1.30,0.0),60.0],
]

static func load_library() -> Dictionary:
	if FileAccess.get_sha256(MANIFEST)!=MANIFEST_SHA:
		return {}
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	if not doc is Dictionary or doc.get("materials",[]).size()!=18:
		return {}
	var out := {}
	for e: Dictionary in doc["materials"]:
		var id: String = e["id"]
		if id not in IDS:
			continue
		var folder := ROOT+id+"/"
		if e["material_path"]!=folder+"material.tres":
			return {}
		for key: String in ["albedo.png","normal.png","orm.png","depth.png"]:
			if FileAccess.get_sha256(folder+key)!=e["maps"][key]["sha256"]:
				return {}
		if FileAccess.get_sha256(folder+"material.tres")!=e["material_sha256"]:
			return {}
		var m := load(folder+"material.tres") as ORMMaterial3D
		var depth := load(folder+"depth.png") as Texture2D
		if m==null or depth==null or not m.albedo_texture is CompressedTexture2D or not m.normal_texture is CompressedTexture2D or not m.orm_texture is CompressedTexture2D or depth.get_size()!=m.albedo_texture.get_size():
			return {}
		var metric := m.duplicate(false) as ORMMaterial3D
		metric.uv1_triplanar=false
		metric.uv1_world_triplanar=false
		out[id]={"material":metric,"depth":depth,"entry":e}
	if out.size()!=IDS.size():
		return {}
	out.merge(RgbReview.load_library())
	return out


static func _native(lib: Dictionary,id: String) -> ORMMaterial3D:
	return lib[id]["material"] as ORMMaterial3D


static func _surface(lib: Dictionary,id: String,mode: int,real_geometry: bool=false,contact: float=0.0) -> Material:
	var source_id:=id
	if mode>=4:
		source_id={"brick_red":"clay_plain","concrete_rough":"concrete_fine","concrete_smooth":"concrete_cast"}.get(id,id)
	var row: Dictionary = lib[source_id]
	var base := _native(lib,source_id)
	if mode<2:
		return base
	var pattern: String = row["entry"]["pattern"]
	var relief := (0.0 if mode>=4 else (0.003 if mode==3 else 0.007)) if id=="concrete_rough" and not real_geometry else 0.0
	var options := {"pattern":pattern,"macro_strength":0.65,"context_strength":0.45,
		"ground_y":0.0,"contact":contact,"contact_height_m":0.45,"real_geometry":real_geometry,
		"relief_m":relief,"stochastic":pattern=="organic" and not real_geometry and relief==0.0,"vertex_color":id=="brick_red" and real_geometry}
	if mode==3 and id in ["concrete_rough","concrete_smooth"]:
		options.merge({"mineral_strength":0.65 if id=="concrete_rough" else 0.4,
			"mineral_grain_m":0.004,"mineral_cluster_m":0.022,
			"base_normal_factor":0.52 if id=="concrete_rough" else 0.75,
			"base_albedo_contrast":0.72 if id=="concrete_rough" else 0.85,
			"base_albedo_mean":0.351499 if id=="concrete_rough" else 0.304248},true)
	if mode>=4:
		# New maps already have conservative metric micro-height; no extra
		# POM, contrast attenuation or synthetic mineral layer.
		options["stochastic"]=id in ["concrete_rough","concrete_smooth","asphalt_road"]
	if mode==5 and id=="brick_red":
		options.merge({"mineral_strength":0.55,"mineral_grain_m":0.003,
			"mineral_cluster_m":0.017,"macro_strength":0.95,"context_strength":0.8,
			"contact_height_m":0.65},true)
	var result:=Realism.create_material(base,row["depth"],options)
	if result!=null and id=="brick_red" and real_geometry:
		result.set_shader_parameter("tint",Color(0.95,0.83,0.92) if mode==5 else Color(Masonry.TINT_GAIN,Masonry.TINT_GAIN,Masonry.TINT_GAIN))
	return result


static func _solid(color: Color,rough: float=0.8,metal: float=0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color=color
	m.roughness=rough
	m.metallic=metal
	return m


static func _face(surface: SurfaceTool,points: Array[Vector3],normal: Vector3) -> void:
	var axis_u := Vector3.RIGHT if absf(normal.x)<0.9 else Vector3.FORWARD
	axis_u=(axis_u-normal*normal.dot(axis_u)).normalized()
	var axis_v := normal.cross(axis_u)
	for i in range(1,points.size()-1):
		var tri: Array[Vector3] = [points[0],points[i],points[i+1]]
		if (tri[1]-tri[0]).cross(tri[2]-tri[0]).dot(normal)>0.0:
			tri.reverse()
		for p in tri:
			surface.set_normal(normal)
			surface.set_uv(Vector2(p.dot(axis_u),-p.dot(axis_v)))
			surface.add_vertex(p)


static func _ordered_face(surface: SurfaceTool,points: Array[Vector3],normal: Vector3) -> void:
	var center := Vector3.ZERO
	for p in points:
		center+=p
	center/=float(points.size())
	var u := normal.cross(Vector3.UP if absf(normal.y)<0.9 else Vector3.RIGHT).normalized()
	var v := normal.cross(u)
	points.sort_custom(func(a: Vector3,b: Vector3) -> bool:
		return atan2((a-center).dot(v),(a-center).dot(u))<atan2((b-center).dot(v),(b-center).dot(u)))
	_face(surface,points,normal)


static func chamfer_box(size: Vector3,radius: float) -> ArrayMesh:
	# 6 planar faces, 12 chamfers, 8 corner triangles; real normals, metric UVs.
	if not size.is_finite() or minf(size.x,minf(size.y,size.z))<=0.0 or not is_finite(radius):
		return null
	var h := size*0.5
	var b := clampf(radius,0.0,minf(h.x,minf(h.y,h.z))*0.45)
	if b<0.00001:
		return Metric.build_mesh(size)
	var axes: Array[Vector3] = [Vector3.RIGHT,Vector3.UP,Vector3.BACK]
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var j := (i+1)%3
		var k := (i+2)%3
		for si in [-1.0,1.0]:
			var face: Array[Vector3]=[]
			for sj in [-1.0,1.0]:
				for sk in [-1.0,1.0]:
					face.append(axes[i]*h[i]*si+axes[j]*(h[j]-b)*sj+axes[k]*(h[k]-b)*sk)
			_ordered_face(s,face,axes[i]*si)
		for si in [-1.0,1.0]:
			for sj in [-1.0,1.0]:
				var edge: Array[Vector3]=[]
				for sk in [-1.0,1.0]:
					edge.append(axes[i]*h[i]*si+axes[j]*(h[j]-b)*sj+axes[k]*(h[k]-b)*sk)
					edge.append(axes[i]*(h[i]-b)*si+axes[j]*h[j]*sj+axes[k]*(h[k]-b)*sk)
				_ordered_face(s,edge,(axes[i]*si+axes[j]*sj).normalized())
	for sx in [-1.0,1.0]:
		for sy in [-1.0,1.0]:
			for sz in [-1.0,1.0]:
				var signv := Vector3(sx,sy,sz)
				var corner: Array[Vector3]=[
					Vector3(h.x,h.y-b,h.z-b)*signv,
					Vector3(h.x-b,h.y,h.z-b)*signv,
					Vector3(h.x-b,h.y-b,h.z)*signv]
				_ordered_face(s,corner,signv.normalized())
	s.generate_tangents()
	return s.commit()


static func _box(parent: Node3D,label: String,size: Vector3,pos: Vector3,material: Material,bevel: float=0.0) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.name=label
	n.mesh=chamfer_box(size,bevel)
	n.position=pos
	n.material_override=material
	parent.add_child(n)
	return n


static func _wall_flat(parent: Node3D,brick: Material,mortar: Material) -> void:
	# Same front wall datum, hole and material scale as geometry version.
	var xs: Array[float]=[-WALL_W/2.0,WINDOW.position.x,WINDOW.end.x,WALL_W/2.0]
	var ys: Array[float]=[0.0,WINDOW.position.y,WINDOW.end.y,WALL_H]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in 3:
		for y in 3:
			if x==1 and y==1:
				continue
			var a:=Vector3(xs[x],ys[y],0)
			var b:=Vector3(xs[x+1],ys[y],0)
			var c:=Vector3(xs[x+1],ys[y+1],0)
			var d:=Vector3(xs[x],ys[y+1],0)
			for p: Vector3 in [a,c,b,a,d,c]:
				surface.set_normal(Vector3.BACK)
				surface.set_uv(Vector2(p.x+WALL_W*0.5,WALL_H-p.y))
				surface.add_vertex(p)
	surface.generate_tangents()
	var n := MeshInstance3D.new()
	n.name="FlatMasonry"
	n.mesh=surface.commit()
	n.material_override=brick
	parent.add_child(n)
	# Reveal backing is behind the front, not a coplanar double layer.
	for x in 3:
		for y in 3:
			if x==1 and y==1:
				continue
			_box(parent,"Backing",Vector3(xs[x+1]-xs[x],ys[y+1]-ys[y],WALL_T-0.002),
				Vector3((xs[x]+xs[x+1])*0.5,(ys[y]+ys[y+1])*0.5,-WALL_T*0.5-0.001),mortar)


static func _paving(parent: Node3D,lib: Dictionary,mode: int) -> bool:
	var material := _surface(lib,"cobble_stone",mode,true,0.0)
	if material==null:
		return false
	var mesh: ArrayMesh
	if mode==0:
		var plane := PlaneMesh.new()
		plane.size=Vector2(1.6,1.6)
		var a:=plane.surface_get_arrays(0)
		var u: PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
		for i in u.size(): u[i]*=1.6
		a[Mesh.ARRAY_TEX_UV]=u
		mesh=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	else:
		var depth: Image=lib["cobble_stone"]["depth"].get_image()
		if depth==null or depth.is_compressed():
			return false
		depth.clear_mipmaps()
		mesh=Paving.build(depth,0.018,64)
		if mesh==null:
			return false
	for x in 4:
		for z in 3:
			var n:=MeshInstance3D.new()
			n.name="Paving_%d_%d"%[x,z]
			n.mesh=mesh
			n.position=Vector3(-2.4+x*1.6,0.0,0.8+z*1.6)
			n.material_override=material
			parent.add_child(n)
	return true


static func build(lib: Dictionary,mode: int) -> Node3D:
	if mode not in [0,1,2,3,4,5] or not lib.has_all(IDS) or (mode>=4 and not lib.has_all(RgbReview.IDS)):
		return null
	var scene := Node3D.new()
	scene.name="RealismMode%d"%mode
	var b:=0.012 if mode>0 else 0.0
	var concrete:=_surface(lib,"concrete_rough",mode,false,1.0)
	var smooth:=_surface(lib,"concrete_smooth",mode,false,0.25)
	var brick: Material=_native(lib,"brick_red")
	var mortar:=_native(lib,"concrete_smooth").duplicate(false) as ORMMaterial3D
	# Fine cement mortar with real material grain, not a featureless dark line.
	mortar.uv1_scale*=4.0
	mortar.albedo_color=Color(0.58,0.56,0.52)
	mortar.normal_scale=0.45
	if mode>=4:
		mortar=_native(lib,"mortar_lime").duplicate(false) as ORMMaterial3D
		mortar.albedo_color=Color(0.82,0.82,0.82)
	if mode>=2:
		brick=_surface(lib,"brick_red",mode,true,1.0)
	elif mode==1:
		var tinted:=brick.duplicate(false) as ORMMaterial3D
		tinted.vertex_color_use_as_albedo=true
		brick=tinted
	if brick==null or concrete==null or smooth==null or not _paving(scene,lib,mode):
		scene.free()
		return null
	if mode==0:
		_wall_flat(scene,brick,mortar)
	else:
		var wall:=Masonry.build(WALL_W,WALL_H,brick,mortar,WINDOW,WALL_T,17322,mode>=3,mode>=4,mode==5)
		if wall==null:
			scene.free()
			return null
		scene.add_child(wall)
	# A facade with depth and a return; not a pasted flat swatch.
	_box(scene,"ConcreteExtension",Vector3(1.6,2.4,0.25),Vector3(3.2,1.2,-0.10),concrete,b)
	_box(scene,"SideReturn",Vector3(0.22,2.4,1.7),Vector3(4.0,1.2,-0.94),concrete,b)
	_box(scene,"Plinth",Vector3(6.4,0.25,0.28),Vector3(0.8,0.125,0.015),concrete,b)
	_box(scene,"Coping",Vector3(6.58,0.16,0.40),Vector3(0.8,2.48,-0.055),smooth,b)
	_box(scene,"Sill",Vector3(1.82,0.105,0.36),Vector3(0.0,0.907,0.02),smooth,b)
	_box(scene,"Lintel",Vector3(1.80,0.15,0.25),Vector3(0.0,1.995,-0.015),smooth,b)
	var frame:=_solid(Color(0.095,0.105,0.11),0.42,0.55)
	var glass:=_solid(Color(0.17,0.25,0.30,0.25),0.09,0.0)
	glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	# Deep reveals and a recessed window, with a second layer and mullion.
	_box(scene,"WindowInterior",Vector3(1.58,0.94,0.06),Vector3(0,1.44,-0.205),_solid(Color(0.052,0.058,0.062),0.85))
	if mode>=3:
		glass.albedo_color=Color(0.13,0.19,0.22,0.42)
		glass.roughness=0.075
		glass.metallic_specular=0.5
		# Glass plane does not cast an opaque shadow over the recessed frame.
		for x: float in [-0.40,0.40]:
			_box(scene,"InteriorBlind",Vector3(0.71,0.80,0.014),Vector3(x,1.44,-0.175),_solid(Color(0.11,0.115,0.11),0.92))
	for x: float in [-0.40,0.40]:
		var pane:=_box(scene,"WindowGlass",Vector3(0.735,0.83,0.025),Vector3(x,1.44,-0.145),glass,0.002 if mode>0 else 0.0)
		if mode>=3: pane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for x: float in [-0.775,0.0,0.775]:
		_box(scene,"WindowFrameV",Vector3(0.05,0.96,0.07),Vector3(x,1.44,-0.11),frame,0.004 if mode>0 else 0.0)
	for y: float in [0.985,1.895]:
		_box(scene,"WindowFrameH",Vector3(1.6,0.05,0.07),Vector3(0,y,-0.11),frame,0.004 if mode>0 else 0.0)
	# Industrial details anchored to the structure, not painted into the maps.
	var panel:=_native(lib,"aluminum_painted").duplicate(false) as ORMMaterial3D
	panel.albedo_color=Color(0.36,0.41,0.43)
	_box(scene,"ServicePanel",Vector3(0.66,0.90,0.13),Vector3(3.18,1.17,0.105),panel,b)
	_box(scene,"PanelDoor",Vector3(0.58,0.80,0.045),Vector3(3.18,1.17,0.185),panel,b*0.5)
	var steel:=_native(lib,"steel_plate")
	_box(scene,"PanelHandle",Vector3(0.025,0.15,0.035),Vector3(3.39,1.12,0.23),steel,0.004 if mode>0 else 0.0)
	if mode>=3:
		var gasket:=_solid(Color(0.045,0.049,0.047),0.88)
		for y: float in [0.79,1.55]:
			_box(scene,"PanelSeal",Vector3(0.56,0.006,0.009),Vector3(3.18,y,0.212),gasket)
		for x: float in [2.91,3.45]:
			for y: float in [0.83,1.51]:
				var bolt:=MeshInstance3D.new()
				var head:=CylinderMesh.new()
				head.top_radius=0.009
				head.bottom_radius=0.0105
				head.height=0.004
				head.radial_segments=6
				bolt.mesh=head
				bolt.rotation.x=PI*0.5
				bolt.position=Vector3(x,y,0.212)
				bolt.material_override=steel
				scene.add_child(bolt)
		for y: float in [0.93,1.41]:
			_box(scene,"PanelHinge",Vector3(0.045,0.055,0.033),Vector3(2.89,y,0.19),steel,0.004)
	var pipe:=MeshInstance3D.new()
	pipe.name="DrainPipe"
	var cylinder:=CylinderMesh.new()
	cylinder.top_radius=0.04
	cylinder.bottom_radius=0.04
	cylinder.height=2.15
	cylinder.radial_segments=24
	pipe.mesh=cylinder
	pipe.position=Vector3(2.54,1.2,0.17)
	pipe.material_override=frame
	scene.add_child(pipe)
	for y: float in [0.4,1.35,2.14]:
		var bracket:=MeshInstance3D.new()
		var ring:=CylinderMesh.new()
		ring.top_radius=0.052
		ring.bottom_radius=0.052
		ring.height=0.035
		ring.radial_segments=24
		bracket.mesh=ring
		bracket.position=Vector3(2.54,y,0.17)
		bracket.material_override=steel
		scene.add_child(bracket)
		_box(scene,"PipeAnchor",Vector3(0.13,0.06,0.12),Vector3(2.54,y,0.065),frame,0.003 if mode>0 else 0.0)
	# Large foreground material and a raised curb with actual edges.
	_box(scene,"Curb",Vector3(6.4,0.14,0.20),Vector3(0,0.02,4.90),smooth,b)
	_box(scene,"Asphalt",Vector3(11.0,0.10,7.0),Vector3(0,-0.075,4.5),_surface(lib,"asphalt_road",mode,false,0.0))
	# The reference occupies a believable courtyard, with background silhouettes
	# and ground contact. These context objects remain identical across modes.
	var ground:=_native(lib,"asphalt_road")
	var background:=_solid(Color(0.44,0.46,0.46),0.86)
	var dark:=_solid(Color(0.25,0.27,0.28),0.8)
	_box(scene,"CourtyardGround",Vector3(46,0.12,42),Vector3(0,-0.19,0),ground)
	_box(scene,"RearBuilding",Vector3(15,4.7,3.8),Vector3(0,2.35,-5.7),background,0.015)
	_box(scene,"RearBuildingCap",Vector3(15.15,0.16,4.0),Vector3(0,4.75,-5.7),dark,0.012)
	for x: float in [-5.0,-2.5,0.0,2.5,5.0]:
		_box(scene,"RearBay",Vector3(1.65,1.4,0.06),Vector3(x,3.3,-3.76),dark,0.01)
	_box(scene,"CourtyardBoundary",Vector3(0.25,1.65,10.5),Vector3(-6.3,0.825,-0.8),background,0.012)
	# A runoff mark is attached to the actual sill: original analytic decal,
	# not baked shadows in the albedo; only the contextual treatment uses it.
	if mode>=2 and ResourceLoader.exists("res://assets/materials/architecture/runoff_albedo.png"):
		var runoff:=Decal.new()
		runoff.texture_albedo=load("res://assets/materials/architecture/runoff_albedo.png") as Texture2D
		runoff.size=Vector3(1.55,0.075,0.56)
		runoff.position=Vector3(0,0.60,0.008)
		runoff.rotation.x=PI*0.5
		runoff.normal_fade=0.85
		runoff.modulate.a=0.5
		scene.add_child(runoff)
	return scene


static func lighting(parent: Node) -> DirectionalLight3D:
	var sky_material:=ProceduralSkyMaterial.new()
	sky_material.sky_top_color=Color(0.24,0.40,0.65)
	sky_material.sky_horizon_color=Color(0.72,0.77,0.81)
	sky_material.ground_bottom_color=Color(0.14,0.13,0.12)
	sky_material.ground_horizon_color=Color(0.45,0.43,0.39)
	var sky:=Sky.new()
	sky.sky_material=sky_material
	var env:=Environment.new()
	env.background_mode=Environment.BG_SKY
	env.sky=sky
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color(0.78,0.85,0.94)
	env.ambient_light_energy=0.65
	env.ambient_light_sky_contribution=0.45
	env.tonemap_mode=Environment.TONE_MAPPER_AGX
	env.ssao_enabled=RenderingServer.get_current_rendering_method()!="mobile"
	env.ssao_radius=0.25
	env.ssao_intensity=0.7
	var world:=WorldEnvironment.new()
	world.environment=env
	parent.add_child(world)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-33,-39,0)
	sun.light_color=Color(1.0,0.95,0.88)
	sun.light_energy=1.75
	sun.light_angular_distance=1.0
	sun.shadow_enabled=true
	sun.shadow_bias=0.025
	sun.shadow_normal_bias=0.08
	sun.directional_shadow_max_distance=16.0
	parent.add_child(sun)
	return sun


static func set_view(camera: Camera3D,index: int) -> void:
	var p: Array=VIEWS[index]
	camera.position=p[0]
	camera.look_at(p[1])
	camera.fov=p[2]
