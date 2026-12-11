extends SceneTree
## Inspect the actual imported base mip without shader filtering or upscaling.
## This is an import diagnostic, not a render/performance/realism qualification.
const OUTPUT := "res://.godot/material-detail-proof/import-readback"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Import readback requires a rendering device.")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT)) != OK:
		quit(1)
		return
	var catalog := MaterialCatalog.new()
	if catalog.load_catalog() != OK:
		quit(1)
		return
	var report := {"adapter": RenderingServer.get_video_adapter_name(),
		"renderer": RenderingServer.get_current_rendering_method(), "maps": {}}
	var failures := 0
	for id: StringName in [&"brick_red", &"cobble_stone", &"plaster_aged"]:
		var master := MaterialVisuals.load_master(catalog, id) as ORMMaterial3D
		if master == null:
			failures += 1
			continue
		var maps := {"albedo": master.albedo_texture, "normal": master.normal_texture,
			"orm": master.orm_texture}
		for name: String in maps:
			var texture: Texture2D = maps[name]
			var key := "%s_%s" % [id, name]
			if texture == null:
				report["maps"][key] = {"status": "missing_texture"}
				failures += 1
				continue
			var image := texture.get_image()
			if image == null or image.is_empty():
				report["maps"][key] = {"status": "readback_unavailable"}
				failures += 1
				continue
			var entry := {"width": image.get_width(), "height": image.get_height(),
				"format_before": image.get_format(), "mipmaps": image.get_mipmap_count(),
				"compressed": image.is_compressed(), "status": "pending"}
			report["maps"][key] = entry
			if image.is_compressed() and image.decompress() != OK:
				entry["status"] = "decompression_unavailable"
				failures += 1
				continue
			image.clear_mipmaps()
			image.convert(Image.FORMAT_RGBA8)
			if image.save_png(OUTPUT.path_join(key + ".png")) != OK:
				entry["status"] = "save_failed"
				failures += 1
				continue
			entry["status"] = "ok"
			print("READBACK ", key, " ", entry)
	var file := FileAccess.open(OUTPUT.path_join("readback.json"), FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.close()
	print("Import readback unavailable maps: ", failures)
	quit(0 if failures == 0 else 2)
