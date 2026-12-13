extends RefCounted
## Local material climate state. Analytic first-order wetting/drying, no global
## uniforms or modification of the master resources. Roof mask is lab-specific.
const Receivers=preload("res://systems/lighting/cinematic_cloud_receivers.gd")
var soil:=0.0
var surfaces:=0.0
var _nodes:Dictionary={}
var _materials:Dictionary={}
var _published:Dictionary={}

static func integrate(value:float,target:float,seconds:float,delta:float)->float:
	return clampf(lerpf(value,target,1.0-exp(-maxf(delta,0.0)/maxf(seconds,0.001))),0.0,1.0)

func seed(ground:float,architecture:float)->void:
	soil=clampf(ground,0,1)
	surfaces=clampf(architecture,0,1)

func tick(delta:float,rain:float,wet_time:float,dry_time:float)->void:
	if not is_finite(delta) or delta<0.0: return
	var target:=clampf(rain,0,1)
	soil=integrate(soil,target,wet_time*1.6 if target>soil else dry_time*1.8,delta)
	surfaces=integrate(surfaces,target,wet_time if target>surfaces else dry_time,delta)

func attach(stage:Node3D)->bool:
	if not _nodes.is_empty() or not is_instance_valid(stage): return false
	for node in stage.find_children("*","MeshInstance3D",true,false):
		var base:Material=node.material_override
		if not base is ShaderMaterial or base.shader==null or base.shader.resource_path not in Receivers.SUPPORTED: continue
		if not _materials.has(base): _materials[base]=base.duplicate(false)
		var local:ShaderMaterial=_materials[base]
		_nodes[node]=[base,local]
		node.material_override=local
	return not _nodes.is_empty()

func publish(receivers:RefCounted,shelter:bool)->void:
	var current:Dictionary={}
	for material in _materials.values(): current[material]=true
	# The continuous receiver copies source uniforms. Publish only supported
	# architecture/ORM variants, not grass, simple solids or excluded materials.
	if receivers!=null:
		for base in receivers._variants:
			if base is ORMMaterial3D or (base is ShaderMaterial and base.shader!=null and base.shader.resource_path in Receivers.SUPPORTED):
				current[receivers._variants[base]]=true
	var value:=Vector2(surfaces,1.0 if shelter else 0.0)
	for material in current:
		if _published.get(material,Vector2(-1,-1))==value: continue
		material.set_shader_parameter("climate_wetness",surfaces)
		material.set_shader_parameter("climate_shelter",shelter)
		_published[material]=value
	for material in _published.keys():
		if not current.has(material): _published.erase(material)

func state()->Dictionary:
	return {"soil":soil,"surfaces":surfaces,"architecture_nodes":_nodes.size(),"architecture_materials":_materials.size()}

func restore()->void:
	for node in _nodes:
		if is_instance_valid(node) and node.material_override==_nodes[node][1]: node.material_override=_nodes[node][0]
	_nodes.clear()
	_materials.clear()
	_published.clear()
