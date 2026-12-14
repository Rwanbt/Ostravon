extends RefCounted
## Laboratory-local material substitution; preserve original instance buffers.
const BOTANICAL_PATH="res://assets/materials/vegetation/botanical_data.png"
const SHADER=preload("res://systems/lighting/cinematic_vegetation.gdshader")
var _nodes:Dictionary={}
var _materials:Dictionary={}
var _published:Array[ShaderMaterial]=[]
var _values:Dictionary={}
var phase:=0.0
var _animated:=true
var _wind:=Vector2.ZERO
var _wet_response:=0.0
var _enabled:=false
var _senescence:=0.0
var _botanical_texture:Texture2D
var _instances:=0

func attach(details:Node3D)->bool:
	if not _nodes.is_empty() or not is_instance_valid(details): return false
	for node in details.find_children("*","MultiMeshInstance3D",true,false):
		if not String(node.name).begins_with("Grass_") or node.multimesh==null or node.multimesh.mesh==null: continue
		var base:Material=node.material_override
		if not base is StandardMaterial3D or not base.vertex_color_use_as_albedo or base.cull_mode!=BaseMaterial3D.CULL_DISABLED: continue
		if not _materials.has(base):
			var local:=ShaderMaterial.new()
			local.shader=SHADER
			if base.get_meta("botanical_detail",false):
				if _botanical_texture==null: _botanical_texture=load(BOTANICAL_PATH) as Texture2D
				if _botanical_texture!=null: local.set_shader_parameter("botanical_data",_botanical_texture)
			for pair in [["tint",base.albedo_color],["roughness",base.roughness],["metallic",base.metallic],["specular",base.metallic_specular]]: local.set_shader_parameter(pair[0],pair[1])
			_materials[base]=local
		_nodes[node]=[base,_materials[base],node.extra_cull_margin]
		node.material_override=_materials[base]
		# The shader bend uses local height squared but a world-space
		# direction. Bound the maximum wet gust, including taller seed heads.
		var h:=maxf(0.0,node.multimesh.mesh.get_aabb().end.y)
		if node.has_meta("lod_reduced"):
			var reduced:Mesh=node.get_meta("lod_reduced")
			h=maxf(h,reduced.get_aabb().end.y)
		var bend_margin:=1.7*1.16*h*h
		node.extra_cull_margin=maxf(node.extra_cull_margin,maxf(0.35,bend_margin))
		_instances+=node.multimesh.instance_count
	return not _nodes.is_empty()

func configure(enabled:bool,animated:bool,wet_response:float,wind:Vector2,wind_response:float,value:float,restore_phase:bool,senescence:float=0.0)->void:
	_enabled=enabled
	_senescence=clampf(senescence,0.0,1.0) if enabled and is_finite(senescence) else 0.0
	_animated=animated
	_wet_response=clampf(wet_response,0.0,1.0) if enabled else 0.0
	_wind=wind*clampf(wind_response,0.0,1.0) if enabled else Vector2.ZERO
	if restore_phase: phase=fposmod(value,TAU)

func publish(receivers:RefCounted,moisture:float)->void:
	var current:Array[ShaderMaterial]=[]
	for local in _materials.values():
		current.append(local)
		if receivers!=null and receivers._variants.has(local): current.append(receivers._variants[local])
	var values:Dictionary={"vegetation_moisture":clampf(moisture,0.0,1.0)*_wet_response,"vegetation_wind":_wind,"vegetation_phase":phase}
	# Materials without authored leaf coordinates retain the exact old response.
	for base in _materials:
		var local:ShaderMaterial=_materials[base]
		var detail:=1.0 if _enabled and base.get_meta("leaf_detail",false) else 0.0
		for key in ["vegetation_leaf_detail","vegetation_leaf_optics"]:
			if local.get_shader_parameter(key)!=detail: local.set_shader_parameter(key,detail)
		var botanical:=detail if base.get_meta("botanical_detail",false) and _botanical_texture!=null else 0.0
		if local.get_shader_parameter("vegetation_botanical")!=botanical: local.set_shader_parameter("vegetation_botanical",botanical)
		var wood:=detail if base.get_meta("botanical_detail",false) else 0.0
		if local.get_shader_parameter("bio_colonization")!=wood: local.set_shader_parameter("bio_colonization",wood)
		if local.get_shader_parameter("vegetation_wood")!=wood: local.set_shader_parameter("vegetation_wood",wood)
		var age:=_senescence*detail
		if local.get_shader_parameter("vegetation_senescence")!=age: local.set_shader_parameter("vegetation_senescence",age)
		if receivers!=null and receivers._variants.has(local):
			var variant:ShaderMaterial=receivers._variants[local]
			if variant.get_shader_parameter("bio_colonization")!=wood: variant.set_shader_parameter("bio_colonization",wood)
			if variant.get_shader_parameter("vegetation_wood")!=wood: variant.set_shader_parameter("vegetation_wood",wood)
			if variant.get_shader_parameter("vegetation_botanical")!=botanical: variant.set_shader_parameter("vegetation_botanical",botanical)
			if variant.get_shader_parameter("vegetation_senescence")!=age: variant.set_shader_parameter("vegetation_senescence",age)
			for key in ["vegetation_leaf_detail","vegetation_leaf_optics"]:
				if variant.get_shader_parameter(key)!=detail: variant.set_shader_parameter(key,detail)
	for mat in current:
		for key in values:
			if not _published.has(mat) or _values.get(key)!=values[key]: mat.set_shader_parameter(key,values[key])
	_published=current
	_values=values

func tick(delta:float)->bool:
	if not _enabled or not _animated or _wind.length_squared()<0.0001 or not is_finite(delta) or delta<=0.0: return false
	phase=fposmod(phase+delta*(0.6+minf(_wind.length(),20.0)*0.20),TAU)
	for material in _published: material.set_shader_parameter("vegetation_phase",phase)
	_values["vegetation_phase"]=phase
	return true

func state()->Dictionary:
	return {"chunks":_nodes.size(),"instances":_instances,"materials":_published.size(),"phase":phase,"moisture":_values.get("vegetation_moisture",0.0),"wind":_wind,"senescence":_senescence}

func restore()->void:
	for node in _nodes:
		if is_instance_valid(node) and node.material_override==_nodes[node][1]:
			node.material_override=_nodes[node][0]
			node.extra_cull_margin=_nodes[node][2]
	_nodes.clear()
	_materials.clear()
	_published.clear()
	_values.clear()
	_instances=0
	_botanical_texture=null
