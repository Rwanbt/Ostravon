extends RefCounted

## Shared valley materials. Each call returns a fresh StandardMaterial3D; the
## builders create them once per structure and share the instance among their
## own meshes, so no global cache or mutable module state exists.

const WOOD_TEXTURE := "res://assets/objects/ostravon-workbench-primitive-v01_Wood_Weathered_Color.jpg"


static func wood() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("a07a52")
	material.roughness = 0.84
	if ResourceLoader.exists(WOOD_TEXTURE):
		material.albedo_texture = load(WOOD_TEXTURE) as Texture2D
		material.albedo_color = Color("d8c0a2")
	material.uv1_scale = Vector3(1.6, 1.6, 1.6)
	material.metallic_specular = 0.22
	return material


static func dark_wood() -> StandardMaterial3D:
	var material := wood()
	material.albedo_color = Color("b9a184")
	return material


static func plank() -> StandardMaterial3D:
	var material := wood()
	material.albedo_color = Color("ead4b0")
	material.uv1_scale = Vector3(2.2, 2.2, 2.2)
	return material


static func concrete() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("85837c")
	material.roughness = 0.93
	material.metallic_specular = 0.18
	return material


static func stone() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("6f6c64")
	material.roughness = 0.96
	material.metallic_specular = 0.12
	return material


static func steel() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("3d474b")
	material.roughness = 0.62
	material.metallic = 0.55
	return material


static func rust() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("7d4a2f")
	material.roughness = 0.78
	material.metallic = 0.35
	return material


static func roof() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("4b4f50")
	material.roughness = 0.7
	material.metallic = 0.35
	return material


static func gold() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("d8aa3c")
	material.roughness = 0.28
	material.metallic = 0.85
	return material


static func water() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.075, 0.235, 0.255, 0.86)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.06
	material.metallic = 0.35
	material.metallic_specular = 0.85
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.rim_enabled = true
	material.rim = 0.25
	return material


static func smoke() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.78, 0.8, 0.82, 0.24)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


static func dirt() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("6d5942")
	material.roughness = 0.97
	material.metallic_specular = 0.08
	material.vertex_color_use_as_albedo = true
	return material
