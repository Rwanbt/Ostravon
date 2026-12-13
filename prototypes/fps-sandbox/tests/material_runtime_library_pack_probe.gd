extends Node
## Standalone exported resource qualification; no authoring sources or review cache.
const ROOT := "res://assets/materials/runtime_candidates/"
const SELECTION := "02cb89d3c3cae9af9ca73ee4883cc8d090a1456faeab932c6b6cb5a02d5b7e53"
const IDS := ["brick_red","cobble_stone","plaster_aged","concrete_smooth","concrete_rough","asphalt_road","soil_dry","rock_natural","sand_dry","grass_ground","steel_plate","steel_corroded","aluminum_painted","carbon_composite","technical_polymer","wood_oak","leather","fabric_technical"]
var _retained: Array[Resource] = []

func _fail(reason: String) -> void:
	push_error(reason)
	get_tree().quit(1)

func _ready() -> void:
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://runtime_manifest.json"))
	if not manifest is Dictionary or manifest.get("contract")!="runtime-material-library-v1" or manifest.get("selection_sha256")!=SELECTION or manifest.get("materials",[]).size()!=18:
		_fail("Invalid runtime manifest")
		return
	var seen := {}
	var records: Array[Dictionary] = []
	var payload := 0
	for entry: Dictionary in manifest["materials"]:
		var id: String = entry["id"]
		if id not in IDS or seen.has(id):
			_fail("Unknown or duplicate ID")
			return
		seen[id] = true
		var folder := ROOT+id+"/"
		if entry["material_path"]!=folder+"material.tres":
			_fail("Wrong material resource path")
			return
		var material := ResourceLoader.load(folder+"material.tres") as ORMMaterial3D
		if material==null or not material.normal_enabled or not material.ao_enabled or not is_equal_approx(material.normal_scale,1.0) or material.heightmap_enabled or material.texture_filter!=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC:
			_fail("Invalid native ORM resource "+id)
			return
		var tile: Array = entry["tile_meters"]
		var expected_scale := Vector3.ONE/float(tile[0])
		if not material.uv1_scale.is_equal_approx(expected_scale) or material.uv1_triplanar!=(entry["pattern"]=="organic") or material.uv1_world_triplanar!=material.uv1_triplanar:
			_fail("Incorrect metric mapping "+id)
			return
		if id=="steel_plate" and (not material.anisotropy_enabled or not is_equal_approx(material.anisotropy,0.65)):
			_fail("Missing brushed steel anisotropy")
			return
		var maps := {"albedo.png":material.albedo_texture,"normal.png":material.normal_texture,"orm.png":material.orm_texture,"depth.png":ResourceLoader.load(folder+"depth.png","CompressedTexture2D")}
		var dimension := int(entry["runtime_size"][0])
		for key: String in maps:
			var texture := maps[key] as CompressedTexture2D
			if texture==null or texture.resource_path!=folder+key or FileAccess.file_exists(folder+key) or Vector2i(texture.get_size())!=Vector2i(dimension,dimension):
				_fail("Invalid exported texture "+id+"/"+key)
				return
			var img := texture.get_image()
			if img==null or not img.has_mipmaps() or img.get_mipmap_count()!=int(log(float(dimension))/log(2.0)+0.5) or img.is_compressed()!=(key!="depth.png"):
				_fail("Invalid mip payload "+id+"/"+key)
				return
			payload+=img.get_data().size()
			records.append({"id":id,"map":key,"format":img.get_format(),"bytes":img.get_data().size(),"mips":img.get_mipmap_count()+1})
			_retained.append(texture)
		_retained.append(material)
	if records.size()!=72:
		_fail("Incomplete library")
		return
	print("MATERIAL_RUNTIME_LIBRARY_OK ",JSON.stringify({"completed":true,"materials":seen.size(),"textures":records,"payload_bytes":payload,"selection_sha256":SELECTION,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"raw_png_absent":true}))
	get_tree().quit(0)
