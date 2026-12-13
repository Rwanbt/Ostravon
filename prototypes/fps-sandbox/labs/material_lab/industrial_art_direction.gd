extends RefCounted
## Local art revision: existing surfaces + removable, shallow construction details.
## No collision or catalogue mutations. The baseline resources are never modified.
const Passage=preload("res://labs/material_lab/realism_industrial_passage.gd")
const Paint=preload("res://systems/materials/architecture/painted_metal_wear.gd")
const ART_NAME:="ArtDetailLayer"

static func prepare(stage:Node3D,lib:Dictionary,meshes:Array[MeshInstance3D])->Dictionary:
	if stage==null or stage.has_node(ART_NAME) or not lib.has_all(["aluminum_painted","concrete_fine","concrete_cast","steel_plate"]):
		return {}
	var materials:Array[Material]=[]
	var finish_count:=0
	var mineral_count:=0
	var cached:Dictionary={}
	for node in meshes:
		var old:=node.material_override
		var m:=old
		if old is ShaderMaterial and old.shader==Paint.SHADER:
			var master:ORMMaterial3D=lib["aluminum_painted"]["material"].duplicate(false)
			var p:=String(node.name)
			var half:=node.mesh.get_aabb().size*0.5
			var palette:=Color(0.52,0.54,0.51)
			if p.begins_with("DoorLeaf"):
				palette=Color(0.43,0.48,0.47) if node.position.x<0 else Color(0.47,0.49,0.46)
			elif p.begins_with("CabinetPanel"):
				palette=Color(0.43,0.40,0.34)
			var zones:Array=[]
			if p.begins_with("DoorLeaf"):
				zones.append({"position":Vector3(half.x*0.75,-0.75,half.z),"normal":Vector3.BACK,"radius":0.24,"strength":0.95})
				zones.append({"position":Vector3(-half.x*0.5,-half.y+0.12,half.z),"normal":Vector3.BACK,"radius":0.20,"strength":0.9})
			elif p.begins_with("CabinetPanel"):
				zones.append({"position":Vector3(0.48,-0.30,half.z),"normal":Vector3.BACK,"radius":0.18,"strength":0.95})
			m=Paint.create_material(master,half,{"strength":0.95,"edge_width_m":0.022,
				"scratch_zones":zones,"finish_strength":0.95,"finish_palette":palette,
				"finish_macro_m":0.48,"finish_grain_m":0.008,"finish_scuff":0.0 if p.begins_with("SidePanel") else 0.85,"finish_scuff_height":0.32})
			if m==null:
				return {}
			finish_count+=1
		elif old is ShaderMaterial and old.shader==preload("res://systems/materials/architecture/realism_surface.gdshader"):
			var base:Texture2D=old.get_shader_parameter("base_color_map")
			var cast:bool=base==lib["concrete_cast"]["material"].albedo_texture
			var fine:bool=base==lib["concrete_fine"]["material"].albedo_texture
			if cast or fine:
				if not cached.has(old):
					var mineral:=old.duplicate(false) as ShaderMaterial
					mineral.set_shader_parameter("tint",Color(0.81,0.79,0.74) if cast else Color(0.88,0.85,0.80))
					mineral.set_shader_parameter("realism_macro_strength",1.0)
					mineral.set_shader_parameter("mineral_strength",0.75 if cast else 0.6)
					mineral.set_shader_parameter("mineral_grain_m",0.005)
					mineral.set_shader_parameter("mineral_cluster_m",0.028)
					mineral.set_shader_parameter("context_strength",0.88)
					mineral.set_shader_parameter("contact",0.85)
					mineral.set_shader_parameter("contact_height_m",0.58)
					cached[old]=mineral
				m=cached[old]
				mineral_count+=1
		materials.append(m)
	if finish_count!=10 or mineral_count<3:
		return {}
	var layer:=Node3D.new()
	layer.name=ART_NAME
	_build_details(layer,lib)
	stage.add_child(layer)
	layer.hide()
	return {"materials":materials,"layer":layer,"finish_count":finish_count,"mineral_count":mineral_count,"details":layer.get_child_count()}

static func _text(parent:Node3D,words:String,pos:Vector3,pixel:float,color:Color)->void:
	var label:=Label3D.new()
	label.text=words
	label.position=pos
	label.pixel_size=pixel
	label.font_size=64
	label.outline_size=0
	label.modulate=color
	label.shaded=true
	label.double_sided=false
	parent.add_child(label)

static func _build_details(parent:Node3D,lib:Dictionary)->void:
	var frame:=Passage.solid(Color(0.105,0.12,0.12),0.64,0.25)
	var warm:=Passage.solid(Color(0.56,0.43,0.24),0.68)
	var ivory:=Passage.solid(Color(0.68,0.66,0.57),0.85)
	var dark:=Passage.solid(Color(0.055,0.065,0.067),0.85)
	var steel:Material=lib["steel_plate"]["material"]
	# Subdivided maintenance panels and reinforcement ribs on the existing doors.
	for x:float in [-1.21,1.21]:
		for dx:float in [-0.86,0.86]:
			Passage.box(parent,"DoorStiffener",Vector3(0.055,1.91,0.022),Vector3(x+dx,1.26,-1.117),frame,0.006)
		Passage.box(parent,"ServiceSeam",Vector3(1.66,0.025,0.018),Vector3(x,1.88,-1.116),frame,0.003)
		Passage.box(parent,"InspectionPlate",Vector3(0.37,0.25,0.022),Vector3(x,2.00,-1.106),steel,0.005)
		for y:float in [1.91,2.09]:
			for dx:float in [-0.145,0.145]:
				Passage.pipe(parent,"PlateFixing",Vector3(x+dx,y,-1.091),Vector3(x+dx,y,-1.085),0.008,frame)
		_text(parent,"L-01" if x<0 else "R-01",Vector3(x,2.0,-1.089),0.00155,Color(0.12,0.15,0.15))
	# Functional identifying plate over the entrance, recessed into its frame.
	Passage.box(parent,"HeaderPlate",Vector3(2.2,0.27,0.035),Vector3(0,3.43,-1.49),frame,0.007)
	_text(parent,"OSTRAVON   /   S-07",Vector3(0,3.445,-1.466),0.0025,Color(0.79,0.78,0.69))
	# Maintenance labels and small contrasting safety tabs.
	for x:float in [-3.53,3.53]:
		Passage.box(parent,"CabinetLabel",Vector3(0.40,0.16,0.012),Vector3(x-0.31,1.17,-0.989),ivory,0.002)
		_text(parent,"PWR / 07" if x<0 else "CTRL / 08",Vector3(x-0.31,1.17,-0.98),0.00105,Color(0.10,0.12,0.12))
		Passage.box(parent,"SafetyTab",Vector3(0.055,0.52,0.012),Vector3(x+0.57,0.77,-0.989),warm,0.002)
	# Thin, physical floor marking geometry, not an emissive overlay.
	# Avoid grate and walking collision surfaces; paint thickness < 1mm.
	for x:float in [-2.4,2.4]:
		for i in 5:
			Passage.box(parent,"WalkwayMark",Vector3(0.075,0.0007,0.21),Vector3(x,0.1456,-0.22+float(i)*0.32),warm,0.0)
	# Distinct dark bumper rail on each painted door, within existing door envelope.
	for x:float in [-1.21,1.21]:
		Passage.box(parent,"WearStrip",Vector3(1.72,0.105,0.018),Vector3(x,0.57,-1.116),dark,0.004)
