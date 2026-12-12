extends RefCounted
## Diagnostic-only exact source interchange for Blender/Cycles. Binary positions
## and radii are float32, body-local meters, original source IDs and pin metadata.
## Body is the CPU-skinned snapshot, not an invented head. Camera/light axes
## are recorded in the same body frame. Look-development shading is independent.
const PickSurface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const MAX_STRANDS: int = 98304
const MAX_POINTS: int = 64

static func _vector(value: Vector3) -> Array[float]:
	return [value.x,value.y,value.z]

static func _transform(value: Transform3D) -> Dictionary:
	return {"origin":_vector(value.origin),"x":_vector(value.basis.x),"y":_vector(value.basis.y),"z":_vector(value.basis.z)}

static func _color(value: Color) -> Array[float]:
	return [value.r,value.g,value.b,value.a]

static func write(lab: Control, output: String, views: Array[String], variation: float) -> Dictionary:
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		return {}
	var backend = lab.backend
	var source: Dictionary = backend._scalp_preview.source_data(backend._ribbon_source_token)
	if source.is_empty() or source.curves.size()>MAX_STRANDS:
		return {}
	var body: MeshInstance3D = backend.body
	var surface := PickSurface.new()
	if not surface.fit(body) or not surface.prepare_skin(body,backend._frame) or not surface.refit_pose(backend._frame):
		return {}
	var vertices: PackedVector3Array = surface.surface_vertices()
	var arrays: Array = body.mesh.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	if vertices.is_empty() or indices.is_empty() or indices.size()%3!=0 or uvs.size()!=vertices.size():
		return {}
	var geometry := FileAccess.open(output.path_join("body.bin"),FileAccess.WRITE)
	if geometry==null:
		return {}
	geometry.store_32(vertices.size())
	geometry.store_32(indices.size())
	geometry.store_buffer(vertices.to_byte_array())
	geometry.store_buffer(indices.to_byte_array())
	geometry.store_buffer(uvs.to_byte_array())
	geometry.close()
	var file := FileAccess.open(output.path_join("curves.bin"),FileAccess.WRITE)
	if file==null:
		return {}
	file.store_buffer("OGR1".to_ascii_buffer())
	file.store_32(source.curves.size())
	var ids: Array = source.curves.keys()
	ids.sort()
	var total: int = 0
	var length_m: float = 0.0
	for id: int in ids:
		var points: PackedVector3Array = source.curves[id]
		if points.size()<2 or points.size()>MAX_POINTS:
			return {}
		var arc := PackedFloat64Array([0.0])
		for i: int in range(1,points.size()):
			arc.append(arc[-1]+points[i].distance_to(points[i-1]))
		if arc[-1]<=0.0 or not is_finite(arc[-1]):
			return {}
		var rng := RandomNumberGenerator.new()
		rng.seed = id+918273
		for i: int in 3:
			rng.randf()
		var width: float = float(source.width_scales.get(id,1.0))*(1.0+rng.randf_range(-0.2,0.2)*variation)
		var tone: float = 1.0-rng.randf()*0.22*variation
		var pin_values: Array = source.pin_fractions.get(id,[])
		file.store_32(id)
		file.store_32(points.size())
		file.store_float(width)
		file.store_float(tone)
		file.store_32(pin_values.size())
		for fraction: float in pin_values:
			file.store_float(fraction)
		file.store_buffer(points.to_byte_array())
		var radii := PackedFloat32Array()
		for d: float in arc:
			var f: float = d/arc[-1]
			var taper: float = lerpf(0.8,1.0,smoothstep(0.0,0.08,f))*lerpf(1.0,0.12,smoothstep(0.7,1.0,f))
			radii.append(source.radius*source.visual_scale*width*taper)
		file.store_buffer(radii.to_byte_array())
		total += points.size()
		length_m += arc[-1]
	var bytes: int = file.get_position()
	file.close()
	var camera: Camera3D = lab.preview.camera
	var camera_views: Dictionary = {}
	var inverse: Transform3D = body.global_transform.affine_inverse()
	for name: String in views:
		lab.preview.view(name)
		camera.force_update_transform()
		camera_views[name] = {"transform":_transform(inverse*camera.global_transform),"projection":camera.projection,"fov_deg":camera.fov,"ortho_size":camera.size,"keep_aspect":camera.keep_aspect,"near":camera.near,"far":camera.far}
	lab.preview.view("Front")
	var lights: Array[Dictionary] = []
	for light: DirectionalLight3D in lab.hair_lighting._lights:
		lights.append({"transform":_transform(inverse*light.global_transform),"color":_color(light.light_color),"energy":light.light_energy})
	var environment: Environment = lab.hair_lighting._environment
	var material: ShaderMaterial = backend.advanced_hair_material
	var skin: ShaderMaterial = backend._skin_surface
	var metadata: Dictionary = {"format":"OGR1","sources":ids.size(),"points":total,"source_length_m":length_m,"bytes":bytes,"body_vertices":vertices.size(),"body_triangles":indices.size()/3,"radius_m":source.radius,"visual_scale":source.visual_scale,"variation":variation,"profile":lab.profile_menu.get_selected_id(),"size":[lab.preview.viewport.size.x,lab.preview.viewport.size.y],"cameras":camera_views,"lights":lights,"ambient_energy":environment.ambient_light_energy,"ambient_color":_color(environment.ambient_light_color),"background_color":_color(environment.background_color),"hair_color":_color(material.get_shader_parameter("color")),"melanin":material.get_shader_parameter("melanin"),"redness":material.get_shader_parameter("redness"),"roughness":material.get_shader_parameter("primary_roughness"),"skin_tone":_color(skin.get_shader_parameter("skin_tone")),"limits":"Exact CPU-skinned body and source centerlines, same camera pose/projection; Blender skin shader, world, sun energy units, color management and multiple scattering differ. No Godot scalp backing or auxiliary eyes/accessory meshes."}
	var texture: Texture2D = skin.get_shader_parameter("skin_texture")
	if texture!=null:
		var image: Image = texture.get_image()
		if image!=null and not image.is_empty():
			if image.is_compressed():
				image.decompress()
			if image.save_png(output.path_join("skin.png"))==OK:
				metadata.skin_texture = "skin.png"
	var manifest := FileAccess.open(output.path_join("oracle.json"),FileAccess.WRITE)
	if manifest==null:
		return {}
	manifest.store_string(JSON.stringify(metadata,"\t"))
	manifest.close()
	return metadata
