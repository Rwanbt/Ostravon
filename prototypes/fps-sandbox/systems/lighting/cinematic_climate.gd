extends RefCounted
## Local material climate state. Analytic first-order wetting/drying, no global
## uniforms or modification of the master resources. Roof mask is lab-specific.
const Receivers=preload("res://systems/lighting/cinematic_cloud_receivers.gd")
var soil:=0.0
var surfaces:=0.0
var _nodes:Dictionary={}
var _materials:Dictionary={}
var _published:Dictionary={}
var runoff_phase:=0.0
var _runoff_enabled:=false
var _runoff_strength:=0.65
var _runoff_speed:=0.25
var _runoff_animated:=true
var _rock_materials:Dictionary={}
var _rock_nodes:Dictionary={}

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

## Only laboratory rock batches, never production resource mutation.
func attach_rocks(details:Node3D)->bool:
	if not is_instance_valid(details) or not _rock_nodes.is_empty(): return false
	var validator:=Receivers.new()
	for node in details.find_children("RockCluster*","MultiMeshInstance3D",true,false):
		var base:Material=node.material_override
		if not base is ORMMaterial3D or base.resource_name!="rock_natural" or not validator._supported_orm(base): continue
		if not _rock_materials.has(base):
			var local:=ShaderMaterial.new()
			local.shader=Receivers.ROCK_SHADER
			Receivers.copy_orm(base,local)
			_rock_materials[base]=local
		_rock_nodes[node]=[base,_rock_materials[base]]
		node.material_override=_rock_materials[base]
	return not _rock_nodes.is_empty()

func publish_rocks(receivers:RefCounted,enabled:bool)->void:
	var value:=1.0 if enabled else 0.0
	for material in _rock_materials.values():
		if material.get_shader_parameter("bio_colonization")!=value: material.set_shader_parameter("bio_colonization",value)
		if receivers!=null and receivers._variants.has(material):
			var variant:ShaderMaterial=receivers._variants[material]
			if variant.get_shader_parameter("bio_colonization")!=value: variant.set_shader_parameter("bio_colonization",value)

func configure_runoff(enabled:bool,animated:bool,strength:float,speed:float,phase:float,restore_phase:bool)->void:
	_runoff_enabled=enabled
	_runoff_animated=animated
	_runoff_strength=clampf(strength,0.0,1.0)
	_runoff_speed=clampf(speed,0.05,0.8)
	if restore_phase: runoff_phase=fposmod(phase,8.0)

func tick_runoff(delta:float)->bool:
	if not _runoff_enabled or not _runoff_animated or _runoff_strength<=0.0 or surfaces<=0.06 or not is_finite(delta) or delta<=0.0: return false
	runoff_phase=fposmod(runoff_phase+delta*_runoff_speed,8.0)
	for material in _published:
		var cached:Array=_published[material]
		material.set_shader_parameter("climate_runoff_phase",runoff_phase)
		cached[4]=runoff_phase
	return true

func publish(receivers:RefCounted,shelter:bool)->void:
	var current:Dictionary={}
	for material in _materials.values(): current[material]=true
	for material in _rock_materials.values(): current[material]=true
	# The continuous receiver copies source uniforms. Publish only supported
	# architecture/ORM variants, not grass, simple solids or excluded materials.
	if receivers!=null:
		for base in receivers._variants:
			if base is ORMMaterial3D or (base is ShaderMaterial and base.shader!=null and (base.shader.resource_path in Receivers.SUPPORTED or base.shader==Receivers.ROCK_SHADER)):
				current[receivers._variants[base]]=true
	var value:=[surfaces,shelter,_runoff_enabled,_runoff_strength,runoff_phase]
	for material in current:
		var prior:Array=_published.get(material,[])
		if prior==value: continue
		if prior.is_empty() or prior[0]!=value[0]: material.set_shader_parameter("climate_wetness",surfaces)
		if prior.is_empty() or prior[1]!=value[1]: material.set_shader_parameter("climate_shelter",shelter)
		if prior.is_empty() or prior[2]!=value[2]: material.set_shader_parameter("climate_runoff_enabled",_runoff_enabled)
		if prior.is_empty() or prior[3]!=value[3]: material.set_shader_parameter("climate_runoff_strength",_runoff_strength)
		if prior.is_empty() or prior[4]!=value[4]: material.set_shader_parameter("climate_runoff_phase",runoff_phase)
		_published[material]=value.duplicate()
	for material in _published.keys():
		if not current.has(material): _published.erase(material)

func state()->Dictionary:
	return {"soil":soil,"surfaces":surfaces,"architecture_nodes":_nodes.size(),"architecture_materials":_materials.size(),"rock_nodes":_rock_nodes.size()}

func restore()->void:
	for node in _rock_nodes:
		if is_instance_valid(node) and node.material_override==_rock_nodes[node][1]: node.material_override=_rock_nodes[node][0]
	_rock_nodes.clear()
	_rock_materials.clear()
	for node in _nodes:
		if is_instance_valid(node) and node.material_override==_nodes[node][1]: node.material_override=_nodes[node][0]
	_nodes.clear()
	_materials.clear()
	_published.clear()
