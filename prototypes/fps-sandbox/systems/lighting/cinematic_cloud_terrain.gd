extends RefCounted
## Opt-in review adapter. Never edits the base material or shader.
const BASE_SHADER=preload("res://systems/materials/terrain/terrain_textured.gdshader")
const INCLUDE="res://systems/lighting/cinematic_cloud_direct.gdshaderinc"
static var _variant:Shader

static func create(base:ShaderMaterial,field:Texture2D)->ShaderMaterial:
	if base==null or base.shader!=BASE_SHADER or field==null:
		return null
	if _variant==null:
		_variant=Shader.new()
		_variant.code=BASE_SHADER.code+"\n#include \""+INCLUDE+"\"\n"
	var m:=ShaderMaterial.new()
	m.shader=_variant
	for uniform in BASE_SHADER.get_shader_uniform_list():
		var key:String=uniform.name
		m.set_shader_parameter(key,base.get_shader_parameter(key))
	m.set_shader_parameter("cloud_field",field)
	return m
