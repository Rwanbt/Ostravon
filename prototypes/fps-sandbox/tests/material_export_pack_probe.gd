extends Node
## Isolated exported resource verification. Never requires raw authoring PNG bytes.
## The staging helper provides a manifest containing only runtime texture identities.
func _ready() -> void:
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://runtime_selection.json"))
	if not manifest is Dictionary or manifest.get("contract") != "material-export-pack-review-v1" or manifest.get("materials",[]).size()!=18:
		push_error("Missing runtime selection")
		get_tree().quit(1)
		return
	var count := 0
	var payload := 0
	var loaded: Array[Texture2D] = []
	for row: Dictionary in manifest["materials"]:
		var size := int(row["size"])
		for map: String in ["albedo.png","normal.png","orm.png","depth.png"]:
			var path := "res://textures/%s/%s" % [row["id"],map]
			# Imported resource resolution works even when the PNG is not in the pack.
			if FileAccess.file_exists(path):
				push_error("Raw authoring file unexpectedly exported: " + path)
				get_tree().quit(1)
				return
			var tex := ResourceLoader.load(path,"CompressedTexture2D") as CompressedTexture2D
			if tex == null or Vector2i(tex.get_size()) != Vector2i(size,size):
				push_error("Missing imported resource: " + path)
				get_tree().quit(1)
				return
			var im := tex.get_image()
			if im == null or not im.has_mipmaps() or im.get_mipmap_count()!=int(log(float(size))/log(2.0)+0.5) or im.is_compressed() != (map!="depth.png"):
				push_error("Invalid imported payload: " + path)
				get_tree().quit(1)
				return
			payload += im.get_data().size()
			loaded.append(tex)
			count += 1
	print("MATERIAL_EXPORT_PACK_OK ",JSON.stringify({"textures":count,"payload_bytes":payload,"selection_sha256":manifest["selection_sha256"],"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"raw_png_absent":true}))
	get_tree().quit(0)
