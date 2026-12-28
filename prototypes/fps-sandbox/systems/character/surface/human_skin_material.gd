extends RefCounted

const SkinStyle = preload("res://systems/character/surface/human_skin_style.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const SKIN_SHADER = preload("res://systems/character/surface/skin.gdshader")
const REGIONS = preload("res://assets/characters/human/skin/skin_regions.png")
const DETAILS = preload("res://assets/characters/human/skin/skin_details.png")
const PORES = preload("res://assets/characters/human/skin/skin_pore_normal.png")
const WRINKLES = preload("res://assets/characters/human/skin/skin_wrinkle_normal.png")
const FACE_DETAIL = preload("res://assets/characters/human/skin/face_detail.png")

var material: ShaderMaterial


func bind(body: MeshInstance3D, source: StandardMaterial3D) -> bool:
	if source == null or source.albedo_texture == null:
		return false
	material = ShaderMaterial.new()
	material.shader = SKIN_SHADER
	material.set_shader_parameter("skin_texture", source.albedo_texture)
	material.set_shader_parameter("regions", REGIONS)
	material.set_shader_parameter("details", DETAILS)
	material.set_shader_parameter("pore_normal", PORES)
	material.set_shader_parameter("wrinkle_normal", WRINKLES)
	material.set_shader_parameter("face_detail", FACE_DETAIL)
	material.set_shader_parameter("reference_tone", DNA.DEFAULT_SKIN)
	body.set_surface_override_material(0, material)
	return true


func apply(tone: Color, style: RefCounted) -> bool:
	if material == null or style == null:
		return false
	material.set_shader_parameter("skin_tone", tone)
	for key: String in SkinStyle.COLORS:
		material.set_shader_parameter(key, style.colors[key])
	for key: String in SkinStyle.RANGES:
		material.set_shader_parameter(key, style.values[key])
	return true
