extends SceneTree
## Run only in the isolated review project built by stage_compressed_review.py.
## Measures loaded texture payloads, not total VRAM or frame performance.
const MANIFEST := "res://review_manifest.json"
const OUTPUT := "res://runtime_report.json"
var _rows: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func _fail(message: String) -> void:
	push_error(message)
	quit(1)

func _run() -> void:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		_fail("Forward+ graphics context required")
		return
	if not FileAccess.file_exists(MANIFEST) or FileAccess.file_exists(OUTPUT):
		_fail("Expected fresh isolated review project")
		return
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	if not manifest is Dictionary or manifest.get("contract") != "compressed-review-project-v1":
		_fail("Unknown review project")
		return
	for entry: Dictionary in manifest["materials"]:
		var size: Array = entry.get("runtime_size", [1024,1024])
		if size.size() != 2 or float(size[0]) not in [1024.0, 2048.0] or float(size[0]) != float(size[1]):
			_fail("Unsupported review dimensions")
			return
		var dimension := int(size[0])
		var mip_count := int(log(float(dimension)) / log(2.0) + 0.5)
		for key: String in ["albedo.png", "normal.png", "orm.png", "depth.png"]:
			var row: Dictionary = entry["maps"][key]
			var source_path: String = "res://" + row["path"]
			if FileAccess.get_sha256(source_path) != row["sha256"]:
				_fail("Runtime source identity mismatch")
				return
			var texture := ResourceLoader.load(source_path, "CompressedTexture2D", ResourceLoader.CACHE_MODE_IGNORE) as CompressedTexture2D
			if texture == null or texture.get_size() != Vector2(dimension, dimension):
				_fail("Invalid imported texture: " + source_path)
				return
			var img := texture.get_image()
			if img == null or not img.has_mipmaps() or img.get_mipmap_count() != mip_count:
				_fail("Missing full mip chain: " + source_path)
				return
			var compressed := img.is_compressed()
			if compressed != (key != "depth.png"):
				_fail("Unexpected compression state: " + source_path)
				return
			var encoded_size := img.get_data().size()
			var format: int = img.get_format()
			if compressed and img.decompress() != OK:
				_fail("Cannot inspect imported image: " + source_path)
				return
			img.clear_mipmaps()
			var ref := Image.load_from_file(source_path)
			if ref == null or ref.get_size() != img.get_size():
				_fail("Cannot read reference: " + source_path)
				return
			var channels := 2 if key == "normal.png" else (1 if key == "depth.png" else 3)
			img.convert(Image.FORMAT_RGB8)
			ref.convert(Image.FORMAT_RGB8)
			var a := img.get_data()
			var b := ref.get_data()
			var abs_sum := 0.0
			var sq_sum := 0.0
			var max_error := 0
			for i in range(0, a.size(), 3):
				for c in channels:
					var delta := absi(int(a[i+c]) - int(b[i+c]))
					abs_sum += delta
					sq_sum += delta * delta
					max_error = maxi(max_error, delta)
			var samples := dimension * dimension * channels
			_rows.append({"id":entry["id"],"revision":entry["revision"],"map":key,
				"format":format,"mip_levels":mip_count + 1,"payload_bytes":encoded_size,"channels_compared":channels,
				"mean_absolute_error_8bit":abs_sum/samples,"rmse_8bit":sqrt(sq_sum/samples),"max_error_8bit":max_error})
			print("VERIFIED ",entry["id"],"/",key," ",format," ",encoded_size)
	if _rows.size() != manifest["expected_sidecar_count"]:
		_fail("Incomplete runtime review")
		return
	var file := FileAccess.open(OUTPUT,FileAccess.WRITE)
	if file == null:
		_fail("Cannot write report")
		return
	file.store_string(JSON.stringify({"completed":true,"adapter":RenderingServer.get_video_adapter_name(),
		"renderer":RenderingServer.get_current_rendering_method(),"manifest_sha256":FileAccess.get_sha256(MANIFEST),
		"qualification":"Loaded image format and mip payload; base-level decode errors; not actual total VRAM or performance",
		"textures":_rows},"\t")+"\n")
	file.close()
	quit(0)
