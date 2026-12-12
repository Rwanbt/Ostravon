extends RefCounted
## Local static architectural review, a small service passage rather than swatches.
const Scene = preload("res://labs/material_lab/material_realism_scene.gd")
const Joints = preload("res://systems/materials/architecture/mineral_joint_details.gd")
const Surface = preload("res://systems/materials/architecture/realism_surface.gd")
const VIEWS := [
	[Vector3(-3.15,1.65,7.2),Vector3(0.35,1.55,-0.65),61.0],
	[Vector3(1.7,1.55,3.8),Vector3(2.4,1.34,-0.4),55.0],
	[Vector3(-1.5,0.65,2.7),Vector3(-0.2,0.10,0.7),55.0],
	[Vector3(-3.15,2.52,0.87),Vector3(-4.63,2.48,0.35),52.0],
]

static func box(p:Node3D,n:String,s:Vector3,v:Vector3,m:Material,b:float=0.005)->MeshInstance3D:
	return Scene._box(p,n,s,v,m,b)

static func solid(c:Color,r:float=0.7,m:float=0.0)->StandardMaterial3D:
	return Scene._solid(c,r,m)

static func material(lib:Dictionary,id:String,options:Dictionary={}) -> Material:
	var row:Dictionary=lib[id]
	var base:ORMMaterial3D=row["material"]
	var cfg:Dictionary={"pattern":row["entry"]["pattern"],"macro_strength":0.75,"context_strength":0.0,"contact":0.0}
	cfg.merge(options,true)
	return Surface.create_material(base,row["depth"],cfg)

static func pipe(p:Node3D,n:String,a:Vector3,b:Vector3,r:float,m:Material)->void:
	var v:=MeshInstance3D.new()
	v.name=n
	var mesh:=CylinderMesh.new()
	mesh.top_radius=r
	mesh.bottom_radius=r
	mesh.height=a.distance_to(b)
	mesh.radial_segments=24
	v.mesh=mesh
	v.material_override=m
	p.add_child(v)
	v.position=(a+b)*0.5
	v.quaternion=Quaternion(Vector3.UP,(b-a).normalized())

static func build(lib:Dictionary,weathered:bool,worn:bool=false)->Node3D:
	if not lib.has_all(["concrete_fine","concrete_cast","asphalt_road","aluminum_painted","steel_plate"]):
		return null
	var root:=Node3D.new()
	root.name="IndustrialPassage"
	var anchors: Array = []
	for x:float in [-4.25,-2.62,2.62,4.25]:
		anchors.append({"position":Vector3(x,3.55,-1.525),"normal":Vector3.BACK,
			"width":0.26,"length":1.5,"strength":0.9})
	for x:float in [-4.63,4.63]:
		for z:float in [0.35,2.7]:
			anchors.append({"position":Vector3(x,3.2,z),"normal":Vector3.RIGHT if x<0 else Vector3.LEFT,
				"width":0.22,"length":2.5,"strength":0.85})
	var concrete:=material(lib,"concrete_cast",{"stochastic":true,"weathering_anchors":anchors,
		"weathering_strength":1.0 if weathered else 0.0,"weathering_splash":0.8,
		"weathering_splash_height":0.42,"ground_y":0.145,"dust_strength":0.65 if worn else 0.0,"dust_upward":0.65,"dust_splash":0.8,"dust_splash_height":0.35})
	if concrete==null:
		root.free()
		return null
	var fine:=material(lib,"concrete_fine",{"stochastic":true,"dust_strength":0.65 if worn else 0.0,"dust_upward":0.85,"dust_splash":0.0,"dust_traffic":Vector4(0,0.65,2.4,1.3)})
	var asphalt:=material(lib,"asphalt_road",{"stochastic":true,"dust_strength":0.55 if worn else 0.0,"dust_upward":0.85,"dust_splash":0.0,"dust_traffic":Vector4(0,3.8,2.5,4.0)})
	if fine==null or asphalt==null:
		root.free()
		return null
	var painted:= (lib["aluminum_painted"]["material"] as ORMMaterial3D).duplicate(false) as ORMMaterial3D
	painted.albedo_color=Color(0.31,0.40,0.43)
	var steel:Material=lib["steel_plate"]["material"]
	var rubber:=solid(Color(0.035,0.042,0.045),0.91)
	var graphite:=solid(Color(0.13,0.15,0.16),0.58,0.25)
	var trim:=solid(Color(0.34,0.31,0.26),0.55,0.50)
	var luminous:=solid(Color(0.73,0.89,0.85),0.40)
	luminous.emission_enabled=true
	luminous.emission=Color(0.62,0.85,0.80)
	luminous.emission_energy_multiplier=1.5
	# Real service passage: 9.6 m wide, 8 m long, 4.2 m high.
	box(root,"Ground",Vector3(15,0.22,18),Vector3(0,-0.12,2.0),asphalt,0)
	# Split the actual walkway around its drain: no buried/overlapping slab.
	box(root,"WalkwayRear",Vector3(9.6,0.16,1.91),Vector3(0,0.065,0.505),fine,0.008)
	box(root,"WalkwayFront",Vector3(9.6,0.16,0.15),Vector3(0,0.065,1.775),fine,0.006)
	for x:float in [-4.575,4.575]:
		box(root,"WalkwayEnd",Vector3(0.45,0.16,0.24),Vector3(x,0.065,1.58),fine,0.006)
	var wall:=Joints.build(9.6,4.2,concrete,{"thickness":0.35,"panel_width":2.4,"panel_height":2.1})
	if wall==null:
		root.free()
		return null
	wall.name="BackWall"
	wall.position=Vector3(0,0,-1.525)
	root.add_child(wall)
	var panels:=int(wall.get_meta("panel_count"))
	var ties:=int(wall.get_meta("tie_count"))
	for x:float in [-4.63,4.63]:
		var side:=Joints.build(7.7,4.2,concrete,{"thickness":0.30,"panel_width":1.95,"panel_height":2.1})
		if side==null:
			root.free()
			return null
		side.name="SideWall"
		side.position=Vector3(x,0,2.0)
		side.rotation.y=PI*0.5 if x<0 else -PI*0.5
		root.add_child(side)
		panels+=int(side.get_meta("panel_count"))
		ties+=int(side.get_meta("tie_count"))
	root.set_meta("panels",panels)
	root.set_meta("ties",ties)
	root.set_meta("anchors",anchors.size())
	# Roof canopy and its load-bearing members. Open forecourt admits daylight.
	box(root,"Canopy",Vector3(10,0.24,4.4),Vector3(0,4.18,-0.3),fine,0.02)
	for x:float in [-4.45,-2.75,2.75,4.45]:
		box(root,"StructuralPier",Vector3(0.30,4.1,0.33),Vector3(x,2.05,1.8),concrete,0.015)
		box(root,"PierBase",Vector3(0.46,0.22,0.50),Vector3(x,0.11,1.8),fine,0.018)
	for x:float in [-3.15,3.15]:
		box(root,"RoofBeam",Vector3(0.23,0.28,4.35),Vector3(x,3.93,-0.30),graphite,0.008)
	# Airlock assembly on the back wall. Recess created by protruding surround;
	# wall stays behind the opaque door, no collision implied.
	for x:float in [-2.5,2.5]:
		box(root,"DoorJamb",Vector3(0.16,3.12,0.23),Vector3(x,1.56,-1.41),graphite,0.016)
	box(root,"DoorLintel",Vector3(5.15,0.20,0.23),Vector3(0,3.15,-1.41),graphite,0.014)
	box(root,"DoorBack",Vector3(4.83,2.98,0.15),Vector3(0,1.50,-1.36),rubber,0.005)
	for x:float in [-1.21,1.21]:
		box(root,"DoorLeaf"+str(x),Vector3(2.39,2.87,0.14),Vector3(x,1.51,-1.20),painted,0.025)
		box(root,"KickPlate",Vector3(2.30,0.33,0.045),Vector3(x,0.27,-1.10),steel,0.006)
		box(root,"DoorBrace",Vector3(2.28,0.09,0.06),Vector3(x,2.30,-1.10),graphite,0.005)
		for y:float in [0.60,2.64]:
			box(root,"DoorTrack",Vector3(0.15,0.13,0.06),Vector3(x*1.78,y,-1.09),trim)
	box(root,"DoorSplitSeal",Vector3(0.027,2.82,0.035),Vector3(0,1.51,-1.09),rubber,0.002)
	box(root,"Threshold",Vector3(4.85,0.045,0.42),Vector3(0,0.165,-1.0),steel,0.005)
	# Service modules with physical ventilation, seals and fasteners.
	for x:float in [-3.53,3.53]:
		box(root,"ServiceCabinet",Vector3(1.42,2.25,0.36),Vector3(x,1.30,-1.27),graphite,0.018)
		box(root,"CabinetPanel"+str(x),Vector3(1.31,2.12,0.085),Vector3(x,1.30,-1.04),painted,0.01)
		box(root,"VentRecess",Vector3(1.06,0.61,0.055),Vector3(x,1.82,-0.98),rubber,0.004)
		for i in 10:
			box(root,"VentLouver",Vector3(1.03,0.026,0.075),Vector3(x,1.55+0.057*i,-0.94),graphite,0.003)
		box(root,"Handle",Vector3(0.07,0.24,0.07),Vector3(x+0.48,1.0,-0.93),steel,0.005)
		for y:float in [0.35,2.25]:
			for dx:float in [-0.57,0.57]:
				pipe(root,"Fastener",Vector3(x+dx,y,-0.99),Vector3(x+dx,y,-0.97),0.012,steel)
	# Ceiling services, cable trays, brackets and strip luminaires.
	for x:float in [-3.7,3.7]:
		pipe(root,"UtilityPipe",Vector3(x,3.65,-1.4),Vector3(x,3.65,1.8),0.055,graphite)
		pipe(root,"Riser",Vector3(x,0.24,-1.15),Vector3(x,3.65,-1.15),0.055,graphite)
		pipe(root,"PipeElbow",Vector3(x,3.65,-1.15),Vector3(x,3.65,-1.4),0.055,graphite)
		for y:float in [0.55,1.4,2.8,3.5]:
			box(root,"PipeMount",Vector3(0.19,0.075,0.16),Vector3(x,y,-1.31),steel,0.005)
		box(root,"CableTray",Vector3(0.31,0.10,3.9),Vector3(x*0.55,3.72,0.0),graphite,0.008)
		box(root,"LuminaireHousing",Vector3(0.16,0.10,2.8),Vector3(x*0.55,3.65,0.0),graphite,0.006)
		box(root,"LuminaireDiffuser",Vector3(0.10,0.025,2.65),Vector3(x*0.55,3.585,0.0),luminous,0.003)
		var fill:=OmniLight3D.new()
		fill.position=Vector3(x*0.55,3.45,0.0)
		fill.light_color=Color(0.82,0.94,1)
		fill.light_energy=0.40
		fill.omni_range=5.0
		root.add_child(fill)
	# Functional grated drain, grate sits in a dark recessed channel.
	box(root,"DrainChannel",Vector3(8.7,0.035,0.24),Vector3(0,0.025,1.58),rubber,0.0)
	for i in 72:
		box(root,"DrainGrate",Vector3(0.035,0.025,0.22),Vector3(-4.25+i*0.12,0.1325,1.58),steel,0.002)
	for x:float in [-4.1,4.1]:
		box(root,"BollardBase",Vector3(0.23,0.10,0.23),Vector3(x,0.05,3.1),graphite,0.008)
		pipe(root,"Bollard",Vector3(x,0.10,3.1),Vector3(x,0.98,3.1),0.077,graphite)
		pipe(root,"Reflector",Vector3(x,0.78,3.1),Vector3(x,0.86,3.1),0.080,trim)
	# Canopy runoff outlets and bracket drip sources, aligned with the authored anchors.
	for x:float in [-4.25,-2.62,2.62,4.25]:
		box(root,"RunoffLip",Vector3(0.32,0.07,0.18),Vector3(x,3.60,-1.46),graphite,0.008)
	for x:float in [-4.63,4.63]:
		for z:float in [0.35,2.7]:
			box(root,"ServiceDripLip",Vector3(0.20,0.065,0.27),Vector3(x-signf(x)*0.07,3.24,z),graphite,0.006)
	# Side service walkway and small recessed equipment bays.
	for x:float in [-4.60,4.60]:
		for z:float in [-0.2,1.3,2.8]:
			box(root,"SidePanel"+str(x)+"_"+str(z),Vector3(0.09,1.28,1.1),Vector3(x,1.55,z),painted,0.015)
		box(root,"SideRail",Vector3(0.10,0.10,5.4),Vector3(x*0.97,0.65,1.2),graphite,0.008)
	if worn:
		if not _apply_metal_wear(root,painted):
			root.free()
			return null
	root.set_meta("worn",worn)
	root.set_meta("weathered",weathered)
	return root

static func lighting(parent:Node)->DirectionalLight3D:
	var sun:=Scene.lighting(parent)
	sun.rotation_degrees=Vector3(-39,-28,0)
	sun.light_energy=1.6
	sun.light_angular_distance=2.0
	sun.directional_shadow_max_distance=24.0
	for child in parent.get_children():
		if child is WorldEnvironment:
			var env:Environment=child.environment
			env.ambient_light_energy=0.8
			env.ssao_intensity=0.7
			env.ssao_radius=0.3
	return sun

static func set_view(camera:Camera3D,index:int)->void:
	var p:Array=VIEWS[index]
	camera.position=p[0]
	camera.look_at(p[1])
	camera.fov=p[2]

static func _apply_metal_wear(root:Node3D,painted:ORMMaterial3D)->bool:
	var helper:Script=load("res://systems/materials/architecture/painted_metal_wear.gd")
	if helper==null:
		return false
	var count:=0
	for node in root.find_children("*","MeshInstance3D",true,false):
		var mesh_node:=node as MeshInstance3D
		if mesh_node.material_override!=painted:
			continue
		var half:=mesh_node.mesh.get_aabb().size*0.5
		var zones:Array=[]
		if String(node.name).begins_with("DoorLeaf"):
			zones.append({"position":Vector3(half.x*0.82,-0.75,half.z),"normal":Vector3.BACK,"radius":0.18,"strength":0.85})
			zones.append({"position":Vector3(-half.x*0.5,-half.y+0.12,half.z),"normal":Vector3.BACK,"radius":0.15,"strength":0.8})
		elif String(node.name).begins_with("CabinetPanel"):
			zones.append({"position":Vector3(0.48,-0.30,half.z),"normal":Vector3.BACK,"radius":0.15,"strength":0.95})
		var mat:ShaderMaterial=helper.create_material(painted,half,{"strength":0.85,"edge_width_m":0.016,"scratch_zones":zones})
		if mat==null:
			return false
		mesh_node.material_override=mat
		count+=1
	root.set_meta("worn_panels",count)
	return count==10
