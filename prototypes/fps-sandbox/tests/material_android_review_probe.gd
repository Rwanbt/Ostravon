extends Node3D
## Local Android review only: actually draw all 18 selected materials.
## No gameplay, network, authoring PNGs or model weights.
var textures: Array[Texture2D] = []
var rows: Array[Dictionary] = []
const SOAK_SECONDS := 60
const TARGET_FPS := 60

func _fail(reason: String) -> void:
	push_error("MATERIAL_ANDROID_FAIL " + reason)
	get_tree().quit(1)

func _ready() -> void:
	if not OS.has_feature("android") or RenderingServer.get_current_rendering_method() != "mobile":
		_fail("Expected physical Android Mobile renderer")
		return
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://runtime_selection.json"))
	if not manifest is Dictionary or manifest.get("contract") != "material-export-pack-review-v1" or manifest.get("materials",[]).size()!=18:
		_fail("Invalid runtime selection")
		return
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.13,0.15,0.17)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35,-25,0)
	light.light_energy = 1.2
	add_child(light)
	var camera := Camera3D.new()
	camera.position = Vector3(0,0,12)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 10.0
	add_child(camera)
	camera.current = true
	var i := 0
	var payload := 0
	for entry: Dictionary in manifest["materials"]:
		var size := int(entry["size"])
		var maps := {}
		for key: String in ["albedo.png","normal.png","orm.png","depth.png"]:
			var path := "res://textures/%s/%s" % [entry["id"],key]
			if FileAccess.file_exists(path):
				_fail("Unexpected raw PNG " + path)
				return
			var tex := ResourceLoader.load(path,"CompressedTexture2D") as CompressedTexture2D
			if tex == null or Vector2i(tex.get_size()) != Vector2i(size,size):
				_fail("Missing texture " + path)
				return
			var img := tex.get_image()
			if img == null or not img.has_mipmaps() or img.get_mipmap_count()!=int(log(float(size))/log(2.0)+0.5) or img.is_compressed() != (key!="depth.png"):
				_fail("Unexpected texture format " + path)
				return
			var bytes := img.get_data().size()
			payload += bytes
			rows.append({"id":entry["id"],"map":key,"format":img.get_format(),"bytes":bytes,"mip_levels":img.get_mipmap_count()+1})
			textures.append(tex)
			maps[key] = tex
		var material := ORMMaterial3D.new()
		material.albedo_texture = maps["albedo.png"]
		material.normal_texture = maps["normal.png"]
		material.orm_texture = maps["orm.png"]
		material.normal_enabled = true
		material.ao_enabled = true
		material.roughness = 1.0
		material.metallic = 1.0
		var mesh := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.67
		sphere.height = 1.34
		sphere.radial_segments = 32
		sphere.rings = 16
		mesh.mesh = sphere
		mesh.material_override = material
		mesh.position = Vector3((i%3-1)*2.1,(2.5-floorf(i/3.0))*1.55,0)
		add_child(mesh)
		i+=1
	for frame in 60:
		await RenderingServer.frame_post_draw
	var frames := Engine.get_frames_drawn()
	var start := Time.get_ticks_usec()
	for frame in 120:
		await RenderingServer.frame_post_draw
	var elapsed := (Time.get_ticks_usec()-start)/1000000.0
	var report := {"completed":true,"textures":rows,"payload_bytes":payload,"selection_sha256":manifest["selection_sha256"],"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"os":OS.get_name(),"model":OS.get_model_name(),"resolution":[get_viewport().size.x,get_viewport().size.y],"frames_drawn":Engine.get_frames_drawn()-frames,"wall_seconds":elapsed,"raw_png_absent":true,"qualification":"18-sphere Mobile renderer texture load and draw smoke test, not a game benchmark"}
	var file := FileAccess.open("user://material_android_report.json",FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report))
		file.close()
	print("MATERIAL_ANDROID_OK ",JSON.stringify(report))
	# A bounded second phase; keep the original smoke report contract intact.
	# Rotate the light and meshes while sampling actual frame intervals.
	Engine.max_fps = TARGET_FPS
	var meshes: Array[MeshInstance3D] = []
	for child in get_children():
		if child is MeshInstance3D:
			meshes.append(child)
	var bins: Array[Dictionary] = []
	var intervals: Array[float] = []
	var soak_start := Time.get_ticks_usec()
	var prev := soak_start
	var last_bin := soak_start
	var total_frames := 0
	var peak_static := 0
	while Time.get_ticks_usec()-soak_start < SOAK_SECONDS*1000000:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var dt := float(now-prev)/1000000.0
		prev = now
		intervals.append(dt*1000.0)
		total_frames += 1
		var t := float(now-soak_start)/1000000.0
		light.rotation_degrees.y = -25.0 + 25.0*sin(t*0.4)
		for mesh in meshes:
			mesh.rotation.y = t*0.25
		peak_static = maxi(peak_static,OS.get_static_memory_usage())
		if now-last_bin >= 10000000 or t >= SOAK_SECONDS:
			intervals.sort()
			var n := intervals.size()
			bins.append({"elapsed_seconds":t,"frames":n,"p50_ms":intervals[ceili(n*0.5)-1],"p95_ms":intervals[ceili(n*0.95)-1],"p99_ms":intervals[ceili(n*0.99)-1],"max_ms":intervals[-1],"engine_static_bytes":OS.get_static_memory_usage(),"engine_video_bytes":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)})
			intervals.clear()
			last_bin = now
	var soak := {"completed":true,"selection_sha256":manifest["selection_sha256"],"model":OS.get_model_name(),"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"resolution":[get_viewport().size.x,get_viewport().size.y],"target_fps":TARGET_FPS,"wall_seconds":float(Time.get_ticks_usec()-soak_start)/1000000.0,"frames":total_frames,"bins":bins,"peak_engine_static_bytes":peak_static,"qualification":"60s animated material gallery at 60 FPS cap; not a mobile game or thermal stress benchmark"}
	var soak_file := FileAccess.open("user://material_android_soak.json",FileAccess.WRITE)
	if soak_file == null:
		_fail("Unable to write soak report")
		return
	soak_file.store_string(JSON.stringify(soak))
	soak_file.close()
	print("MATERIAL_ANDROID_SOAK_OK ",JSON.stringify(soak))
