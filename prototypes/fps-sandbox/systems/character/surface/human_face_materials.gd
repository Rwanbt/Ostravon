extends RefCounted

const IrisShader: Shader = preload("res://systems/character/surface/iris.gdshader")
const CorneaShader: Shader = preload("res://systems/character/surface/cornea.gdshader")
const HairShader: Shader = preload("res://systems/character/surface/face_hair.gdshader")

var _irises: Dictionary[String, ShaderMaterial] = {}
var _hair: Dictionary[String, ShaderMaterial] = {}


func bind(parts: Dictionary) -> bool:
	_irises.clear()
	_hair.clear()
	var eyes: MeshInstance3D = parts.get("HumanEyes")
	if eyes == null or eyes.mesh.get_surface_count() != 2:
		return false
	for index: int in 2:
		var source := eyes.get_active_material(index) as StandardMaterial3D
		if source == null or source.albedo_texture == null:
			return false
		var side: String = ""
		if source.resource_name == "EyeLeft":
			side = "l"
		elif source.resource_name == "EyeRight":
			side = "r"
		if side.is_empty() or _irises.has(side):
			return false
		var material := ShaderMaterial.new()
		material.shader = IrisShader
		material.set_shader_parameter("eye_texture", source.albedo_texture)
		var cornea := ShaderMaterial.new()
		cornea.shader = CorneaShader
		cornea.set_shader_parameter("eye_texture", source.albedo_texture)
		material.next_pass = cornea
		eyes.set_surface_override_material(index, material)
		_irises[side] = material
	for pair: Array in [["brow", "HumanBrows"], ["lash", "HumanLashes"]]:
		var part: MeshInstance3D = parts.get(pair[1])
		if part == null:
			return false
		var source := part.get_active_material(0) as StandardMaterial3D
		if source == null or source.albedo_texture == null:
			return false
		var material := ShaderMaterial.new()
		material.shader = HairShader
		material.set_shader_parameter("strand_texture", source.albedo_texture)
		part.set_surface_override_material(0, material)
		_hair[pair[0]] = material
	return _irises.size() == 2 and _hair.size() == 2


func apply(style: RefCounted) -> bool:
	if _irises.size() != 2 or _hair.size() != 2:
		return false
	for side: String in ["l", "r"]:
		var material: ShaderMaterial = _irises[side]
		material.set_shader_parameter("iris_color", style.colors["iris_" + side])
		material.set_shader_parameter("iris_scale", style.values["iris_scale_" + side])
		material.set_shader_parameter("pupil_scale", style.values["pupil_scale_" + side])
	for key: String in ["brow", "lash"]:
		var material: ShaderMaterial = _hair[key]
		material.set_shader_parameter("strand_color", style.colors[key + "_color"])
		material.set_shader_parameter("opacity", style.values[key + "_opacity"])
	return true
