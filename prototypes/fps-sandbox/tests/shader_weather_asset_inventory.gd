extends RefCounted
## Read-only inventory of materials used by MeshInstance3D and MultiMeshInstance3D.
## Counts resource identities and dimensions, not GPU allocation sizes.
static func inspect(root:Node)->Dictionary:
	var meshes:Dictionary={}
	var materials:Dictionary={}
	var textures:Dictionary={}
	var instances:=0
	var multimesh_capacity:=0
	var array_vertices:=0
	var array_indices:=0
	for type in ["MeshInstance3D","MultiMeshInstance3D"]:
		for node in root.find_children("*",type,true,false):
			var mesh:Mesh
			if node is MultiMeshInstance3D:
				if node.multimesh==null: continue
				mesh=node.multimesh.mesh
				multimesh_capacity+=node.multimesh.instance_count
			else: mesh=node.mesh
			if mesh==null: continue
			instances+=1
			if not meshes.has(mesh.get_rid()):
				meshes[mesh.get_rid()]=true
				if mesh is ArrayMesh:
					for i in mesh.get_surface_count():
						array_vertices+=mesh.surface_get_array_len(i)
						array_indices+=mesh.surface_get_array_index_len(i)
			for i in mesh.get_surface_count():
				var material:Material=node.get_active_material(i) if node is MeshInstance3D else (node.material_override if node.material_override!=null else mesh.surface_get_material(i))
				_add_material(material,materials,textures)
			_add_material(node.material_overlay,materials,textures)
	var entries:Array[Dictionary]=[]
	for tex in textures.values():
		var entry:Dictionary={"path":tex.resource_path,"class":tex.get_class(),"width":tex.get_width(),"height":tex.get_height(),"depth":tex.get_depth() if tex is Texture3D else 1}
		entry.texels=entry.width*entry.height*entry.depth
		entries.append(entry)
	entries.sort_custom(func(a:Dictionary,b:Dictionary)->bool: return a.texels>b.texels if a.texels!=b.texels else a.path<b.path)
	var texels:=0
	for row in entries: texels+=int(row.texels)
	return {"mesh_nodes":instances,"unique_meshes":meshes.size(),"unique_materials":materials.size(),"unique_textures":textures.size(),"unique_array_mesh_vertices":array_vertices,"unique_array_mesh_indices":array_indices,"multimesh_capacity":multimesh_capacity,"base_level_texels":texels,"textures":entries}

static func _add_material(material:Material,materials:Dictionary,textures:Dictionary)->void:
	if material==null or materials.has(material.get_rid()): return
	materials[material.get_rid()]=true
	if material is ShaderMaterial and material.shader!=null:
		for uniform in material.shader.get_shader_uniform_list():
			_add_texture(material.get_shader_parameter(uniform.name),textures)
	elif material is BaseMaterial3D:
		for prop in material.get_property_list():
			if prop.type==TYPE_OBJECT and int(prop.usage)&PROPERTY_USAGE_STORAGE:
				_add_texture(material.get(prop.name),textures)
	_add_material(material.next_pass,materials,textures)

static func _add_texture(value:Variant,textures:Dictionary)->void:
	if value is Texture2D or value is Texture3D:
		textures[value.get_rid()]=value
