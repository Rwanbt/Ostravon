extends RefCounted
## Opt-in adapters for the laboratory's known opaque PBR shaders and simple solids.
## The original resources and mesh shadow settings are never modified.
const INCLUDE="res://systems/lighting/cinematic_cloud_direct.gdshaderinc"
const ROCK_SHADER=preload("res://systems/lighting/cinematic_rock_native.gdshader")
const ORM_SHADER=preload("res://systems/lighting/cinematic_cloud_orm.gdshader")
const CLOUD_KEYS=["cloud_field","cloud_period_m","cloud_phase","cloud_altitude_m","cloud_sun_direction","cloud_coverage","cloud_shadow_strength","cloud_cached_projection","cloud_projection","cloud_projection_sun","cloud_base_m"]
const SUPPORTED=["res://systems/materials/architecture/realism_surface.gdshader","res://systems/materials/architecture/painted_metal_wear.gdshader","res://systems/materials/architecture/architectural_trim.gdshader"]
var _nodes:Dictionary={}
var _variants:Dictionary={}
var _shaders:Dictionary={}
var _unsupported:=0
var _grass:=0
var _architecture:=0
var _solids:=0
var _orm_uv:=0
var _orm_tri:=0
var _synced_values:Dictionary={}

func _supported_orm(base:ORMMaterial3D)->bool:
	if base.resource_name not in ["steel_plate","rock_natural"]: return false
	if base.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or base.shading_mode!=BaseMaterial3D.SHADING_MODE_PER_PIXEL or base.cull_mode!=BaseMaterial3D.CULL_BACK or base.emission_enabled or base.heightmap_enabled or base.rim_enabled or base.clearcoat_enabled or base.subsurf_scatter_enabled or base.backlight_enabled or base.refraction_enabled or base.detail_enabled or base.vertex_color_is_srgb: return false
	if base.albedo_texture==null or base.normal_texture==null or base.orm_texture==null or not base.normal_enabled: return false
	return not base.uv1_triplanar or (base.uv1_world_triplanar and not base.anisotropy_enabled)

func _plain_standard(base:StandardMaterial3D,grass:bool)->bool:
	if base.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or base.shading_mode!=BaseMaterial3D.SHADING_MODE_PER_PIXEL or base.emission_enabled or base.normal_enabled or base.ao_enabled or base.heightmap_enabled or base.rim_enabled or base.clearcoat_enabled or base.anisotropy_enabled or base.subsurf_scatter_enabled or base.backlight_enabled or base.refraction_enabled or base.detail_enabled:
		return false
	if base.albedo_texture!=null or base.metallic_texture!=null or base.roughness_texture!=null: return false
	return (base.vertex_color_use_as_albedo and base.cull_mode==BaseMaterial3D.CULL_DISABLED) if grass else (not base.vertex_color_use_as_albedo and base.cull_mode==BaseMaterial3D.CULL_BACK)

static func copy_orm(base:ORMMaterial3D,result:ShaderMaterial)->void:
	for pair in [["orm_albedo",base.albedo_texture],["orm_normal",base.normal_texture],["orm_packed",base.orm_texture],["orm_flow",base.anisotropy_flowmap],["orm_tint",base.albedo_color],["orm_scale",base.uv1_scale],["orm_offset",base.uv1_offset],["orm_triplanar",base.uv1_triplanar],["orm_sharpness",base.uv1_triplanar_sharpness],["orm_vertex_color",base.vertex_color_use_as_albedo],["orm_normal_strength",base.normal_scale],["orm_ao",base.ao_enabled],["orm_ao_light",base.ao_light_affect],["orm_specular",base.metallic_specular],["orm_anisotropy",base.anisotropy if base.anisotropy_enabled else 0.0]]:
		result.set_shader_parameter(pair[0],pair[1])

func _variant(base:Material,grass:bool)->ShaderMaterial:
	if _variants.has(base): return _variants[base]
	var result:=ShaderMaterial.new()
	if grass and base is ShaderMaterial and base.shader!=null and base.shader.resource_path=="res://systems/lighting/cinematic_vegetation.gdshader":
		var source:Shader=base.shader
		if not _shaders.has(source):
			var shader:=Shader.new()
			shader.code=source.code+"\n#define CLOUD_LEAF_BRDF\n#include \""+INCLUDE+"\"\n"
			_shaders[source]=shader
		result.shader=_shaders[source]
		for uniform in source.get_shader_uniform_list():
			result.set_shader_parameter(uniform.name,base.get_shader_parameter(uniform.name))
	elif base is ShaderMaterial and base.shader!=null and base.shader.resource_path in SUPPORTED:
		var source:Shader=base.shader
		if not _shaders.has(source):
			var code:=source.code
			if code.contains("void light("): return null
			if code.contains("void vertex() {"):
				code=code.replace("void vertex() {","varying vec3 terrain_world_position;\nvoid vertex() {\n terrain_world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;")
			else:
				code+="\nvarying vec3 terrain_world_position;\nvoid vertex(){terrain_world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}\n"
			var shader:=Shader.new()
			shader.code=code+"\n#include \""+INCLUDE+"\"\n"
			_shaders[source]=shader
		result.shader=_shaders[source]
		for uniform in source.get_shader_uniform_list():
			var key:String=uniform.name
			result.set_shader_parameter(key,base.get_shader_parameter(key))
	elif base is ShaderMaterial and base.shader==ROCK_SHADER:
		result.shader=ORM_SHADER
		for uniform in base.shader.get_shader_uniform_list():
			result.set_shader_parameter(uniform.name,base.get_shader_parameter(uniform.name))
	elif base is ORMMaterial3D and _supported_orm(base):
		result.shader=ORM_SHADER
		copy_orm(base,result)
	elif base is StandardMaterial3D and _plain_standard(base,grass):
		var kind:="grass" if grass else "solid"
		if not _shaders.has(kind):
			var shader:=Shader.new()
			shader.code="shader_type spatial; render_mode "+("cull_disabled" if grass else "cull_back")+", diffuse_burley, specular_schlick_ggx; varying vec3 terrain_world_position; uniform vec4 tint:source_color=vec4(1.0); uniform float roughness=0.92; uniform float metallic=0.0; uniform float specular=0.5; void vertex(){terrain_world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;} void fragment(){ALBEDO="+("COLOR.rgb*" if grass else "")+"tint.rgb; ROUGHNESS=roughness; METALLIC=metallic; SPECULAR=specular;}\n#include \""+INCLUDE+"\"\n"
			_shaders[kind]=shader
		result.shader=_shaders[kind]
		result.set_shader_parameter("tint",base.albedo_color)
		result.set_shader_parameter("roughness",base.roughness)
		result.set_shader_parameter("metallic",base.metallic)
		result.set_shader_parameter("specular",base.metallic_specular)
	else: return null
	_variants[base]=result
	return result

func attach(stage:Node3D,details:Node3D)->bool:
	if not _nodes.is_empty() or not is_instance_valid(stage) or not is_instance_valid(details): return false
	for root in [stage,details]:
		for node in root.find_children("*","GeometryInstance3D",true,false):
			if not (node is MeshInstance3D or node is MultiMeshInstance3D): continue
			var base:Material=node.material_override
			var grass:bool=root==details and node is MultiMeshInstance3D and String(node.name).begins_with("Grass_")
			var variant:=_variant(base,grass) if base!=null else null
			if variant==null:
				_unsupported+=1
				continue
			_nodes[node]=[base,variant]
			node.material_override=variant
			if grass: _grass+=1
			elif base is ShaderMaterial and base.shader==ROCK_SHADER:
				if base.get_shader_parameter("orm_triplanar"): _orm_tri+=1
				else: _orm_uv+=1
			elif base is ORMMaterial3D:
				if base.uv1_triplanar: _orm_tri+=1
				else: _orm_uv+=1
			elif base is StandardMaterial3D: _solids+=1
			else: _architecture+=1
	return not _nodes.is_empty()

func update(clouds:RefCounted)->void:
	if _nodes.is_empty() or not clouds.active: return
	var source:ShaderMaterial=clouds._terrain_material
	if source==null: return
	# All variants are privately owned, attached together and use the same
	# source. Read each shared parameter once, and fan out only changes.
	for key in CLOUD_KEYS:
		var value:Variant=source.get_shader_parameter(key)
		if _synced_values.has(key) and _synced_values[key]==value: continue
		_synced_values[key]=value
		for variant in _variants.values():
			variant.set_shader_parameter(key,value)

func state()->Dictionary:
	return {"architecture":_architecture,"grass":_grass,"solids":_solids,"orm_uv":_orm_uv,"orm_tri":_orm_tri,"unsupported":_unsupported,"variants":_variants.size()}

func restore()->void:
	for node in _nodes:
		if is_instance_valid(node) and node.material_override==_nodes[node][1]: node.material_override=_nodes[node][0]
	_nodes.clear()
	_variants.clear()
	_shaders.clear()
	_synced_values.clear()
	_unsupported=0
	_grass=0
	_architecture=0
	_solids=0
	_orm_uv=0
	_orm_tri=0
