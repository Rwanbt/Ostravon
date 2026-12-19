class_name ConstructionMaterialLibraryB2
extends RefCounted

## Shared runtime PBR material library for the B.2 pilot kit. All B.2 GLBs keep
## their own embedded 512 px maps for portability, while the Godot integration
## overrides surfaces with these five shared StandardMaterial3D resources so
## textures and materials are not duplicated in GPU memory.

const MATERIAL_DIR := "res://assets/environment/construction/b2/materials"
const MATERIAL_NAMES: Array[String] = [
	"b2_pine_smoked", "b2_pine_worn", "b2_end_grain", "b2_bark", "b2_hemp_rope",
]
const NORMAL_STRENGTH := {
	"b2_pine_smoked": 0.95, "b2_pine_worn": 0.88, "b2_end_grain": 0.95,
	"b2_bark": 1.0, "b2_hemp_rope": 0.85,
}

var _materials: Dictionary[String, StandardMaterial3D] = {}
var _texture_paths: Dictionary[String, Array] = {}
var _mesh_surface_names: Dictionary = {}


func _init() -> void:
	for material_name: String in MATERIAL_NAMES:
		_materials[material_name] = _build_material(material_name)


func _build_material(material_name: String) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.resource_name = material_name
	material.albedo_color = Color.WHITE
	material.metallic = 0.0
	material.roughness = 1.0
	material.normal_enabled = true
	material.normal_scale = float(NORMAL_STRENGTH.get(material_name, 0.95))
	material.ao_enabled = true
	material.ao_light_affect = 0.35
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var folder := "%s/%s" % [MATERIAL_DIR, material_name]
	var loaded: Array[String] = []
	var base_path := folder + "/baseColor.jpg"
	if ResourceLoader.exists(base_path):
		material.albedo_texture = load(base_path) as Texture2D
		loaded.append(base_path)
	var normal_path := folder + "/normal.jpg"
	if ResourceLoader.exists(normal_path):
		material.normal_texture = load(normal_path) as Texture2D
		loaded.append(normal_path)
	var roughness_path := folder + "/roughness.jpg"
	if ResourceLoader.exists(roughness_path):
		material.roughness_texture = load(roughness_path) as Texture2D
		loaded.append(roughness_path)
	var ao_path := folder + "/ao.jpg"
	if ResourceLoader.exists(ao_path):
		material.ao_texture = load(ao_path) as Texture2D
		loaded.append(ao_path)
	_texture_paths[material_name] = loaded
	return material


func material(material_name: String) -> StandardMaterial3D:
	return _materials.get(material_name, null)


func material_names() -> Array[String]:
	return MATERIAL_NAMES.duplicate()


func texture_count() -> int:
	var total := 0
	for paths: Array in _texture_paths.values():
		total += paths.size()
	return total


func get_stats() -> Dictionary:
	var loaded_materials := 0
	for candidate: StandardMaterial3D in _materials.values():
		if candidate != null and candidate.albedo_texture != null:
			loaded_materials += 1
	return {
		"materials": _materials.size(),
		"materials_with_textures": loaded_materials,
		"shared_textures": texture_count(),
		"resolution_px": 512,
		"material_names": MATERIAL_NAMES.duplicate(),
	}


func apply_to(root: Node) -> int:
	var applied := 0
	for mesh_instance: MeshInstance3D in _mesh_instances(root):
		if mesh_instance.mesh == null:
			continue
		for surface in range(mesh_instance.mesh.get_surface_count()):
			var resolved := _resolve_name(mesh_instance, surface)
			if resolved.is_empty():
				continue
			var shared: StandardMaterial3D = _materials.get(resolved, null)
			if shared == null:
				continue
			var existing: Material = mesh_instance.get_surface_override_material(surface)
			if existing != shared:
				mesh_instance.set_surface_override_material(surface, shared)
				applied += 1
			# Drop the embedded GLB material/texture reference from the shared
			# ArrayMesh once the runtime override is in place; all visual
			# surfaces now use the shared library, so embedded 512 px maps are
			# not uploaded a second time per GLB.
			var mesh := mesh_instance.mesh
			if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_material(surface) != null:
				(mesh as ArrayMesh).surface_set_material(surface, null)
	return applied


func _resolve_name(mesh_instance: MeshInstance3D, surface: int) -> String:
	var override := mesh_instance.get_surface_override_material(surface)
	var resolved := _material_name(override)
	if not resolved.is_empty():
		return resolved
	var mesh := mesh_instance.mesh
	var mesh_id := mesh.get_instance_id()
	var cached: Variant = _mesh_surface_names.get(mesh_id, null)
	if cached is Array and (cached as Array).size() == mesh.get_surface_count():
		return str((cached as Array)[surface])
	var names: Array[String] = []
	for index in range(mesh.get_surface_count()):
		names.append(_material_name(mesh.surface_get_material(index)))
	_mesh_surface_names[mesh_id] = names
	if surface < names.size():
		return names[surface]
	return ""


func _material_name(candidate: Material) -> String:
	if candidate == null:
		return ""
	var raw := str(candidate.resource_name).strip_edges()
	for material_name: String in MATERIAL_NAMES:
		if raw == material_name or raw.begins_with(material_name):
			return material_name
	return ""


func _mesh_instances(node: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		result.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		result.append_array(_mesh_instances(child))
	return result
