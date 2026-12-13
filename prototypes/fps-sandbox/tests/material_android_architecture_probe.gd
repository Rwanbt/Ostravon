extends Node3D
## Standalone local Android review. Replace the isolated project's pack_probe.gd
## before export. No project classes, authoring PNGs, gameplay or network.
const SELECTION := "02cb89d3c3cae9af9ca73ee4883cc8d090a1456faeab932c6b6cb5a02d5b7e53"
const MAPS := ["albedo.png", "normal.png", "orm.png", "depth.png"]
const TARGET_FPS := 60
const DURATION_US := 30000000
const BIN_US := 5000000
const WARMUP_US := 2000000
const MAX_SAMPLES := 10000
# Exact metric scale, pattern and dimension of the pinned final18 selection.
const PROFILES := {
	"brick_red":[1.6,"structured",2048], "cobble_stone":[1.6,"structured",2048],
	"plaster_aged":[2.0,"organic",1024], "concrete_smooth":[2.08,"organic",1024],
	"concrete_rough":[1.23,"organic",1024], "asphalt_road":[3.0,"organic",1024],
	"soil_dry":[4.0,"organic",1024], "rock_natural":[2.38,"organic",1024],
	"sand_dry":[1.5,"organic",1024], "grass_ground":[2.51,"organic",1024],
	"steel_plate":[0.5,"directional",1024], "steel_corroded":[2.0,"organic",1024],
	"aluminum_painted":[0.5,"organic",1024], "carbon_composite":[0.2,"directional",1024],
	"technical_polymer":[1.0,"organic",1024], "wood_oak":[1.2,"directional",1024],
	"leather":[0.35,"organic",1024], "fabric_technical":[0.1,"directional",1024]}
var _materials: Dictionary = {}
var _textures: Array[Texture2D] = []
var _rows: Array[Dictionary] = []
var _geometry_counts: Dictionary = {}
var _camera: Camera3D
var _out := ""
var _error := ""
var _capture_size := Vector2i.ZERO


func _fail(reason: String) -> void:
	push_error("MATERIAL_ANDROID_ARCHITECTURE_FAIL " + reason)
	get_tree().quit(1)


func _load_material(entry: Dictionary) -> bool:
	var id: String = entry.get("id","")
	if not PROFILES.has(id) or _materials.has(id) or entry.get("size") != PROFILES[id][2]:
		_error = "Unexpected selection identity: " + id
		return false
	var size := int(entry["size"])
	var maps := {}
	for key: String in MAPS:
		var path := "res://textures/%s/%s" % [id,key]
		if FileAccess.file_exists(path):
			_error = "Unexpected raw PNG " + path
			return false
		var tex := ResourceLoader.load(path, "CompressedTexture2D") as CompressedTexture2D
		if tex == null or Vector2i(tex.get_size()) != Vector2i(size,size):
			_error = "Missing texture " + path
			return false
		var img := tex.get_image()
		if img == null or img.is_empty() or not img.has_mipmaps() \
				or img.get_mipmap_count() != (11 if size == 2048 else 10):
			_error = "Invalid mip chain " + path
			return false
		var format := img.get_format()
		var valid_format := not img.is_compressed() if key == "depth.png" else \
			(format in [Image.FORMAT_ETC2_RG11, Image.FORMAT_ETC2_RG11S] if key == "normal.png" else format == Image.FORMAT_ASTC_4x4)
		if not valid_format:
			_error = "Unexpected Android format %s: %d" % [path,format]
			return false
		var format_name := "lossless" if key == "depth.png" else ("ETC2_RG11S" if format == Image.FORMAT_ETC2_RG11S else ("ETC2_RG11" if key == "normal.png" else "ASTC_4x4"))
		_rows.append({"id":id,"map":key,"format":format,"format_name":format_name,
			"payload_bytes":img.get_data().size(),"mip_levels":img.get_mipmap_count()+1,
			"sampled":key != "depth.png"})
		_textures.append(tex)
		maps[key] = tex
	var material := ORMMaterial3D.new()
	material.albedo_texture = maps["albedo.png"]
	material.normal_texture = maps["normal.png"]
	material.orm_texture = maps["orm.png"]
	material.ao_enabled = true
	material.normal_enabled = true
	material.roughness = 1.0
	material.metallic = 1.0
	material.uv1_scale = Vector3.ONE / float(PROFILES[id][0])
	material.uv1_triplanar = PROFILES[id][1] == "organic"
	material.uv1_world_triplanar = material.uv1_triplanar
	if id == "steel_plate":
		material.anisotropy_enabled = true
		material.anisotropy = 0.65
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_materials[id] = material
	return true


func _box(id: String, position: Vector3, dimensions: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = dimensions
	var instance := MeshInstance3D.new()
	if PROFILES[id][1] != "organic":
		# Metric face UVs and regenerated tangent basis; same layout as desktop review.
		var arrays := box.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs := PackedVector2Array()
		for i: int in vertices.size():
			var n := normals[i]
			var v := vertices[i]
			var axis_u := Vector3.RIGHT if absf(n.x) < 0.5 else Vector3.FORWARD
			var axis_v := n.cross(axis_u)
			uvs.append(Vector2(v.dot(axis_u),-v.dot(axis_v)))
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TANGENT] = null
		var metric := ArrayMesh.new()
		metric.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var tool := SurfaceTool.new()
		tool.create_from(metric,0)
		tool.generate_tangents()
		instance.mesh = tool.commit()
	else:
		instance.mesh = box
	instance.material_override = _materials[id]
	instance.position = position
	add_child(instance)
	_geometry_counts[id] = int(_geometry_counts.get(id,0))+1


func _build() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.35,0.42,0.49)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8,0.86,0.94)
	env.environment.ambient_light_energy = 0.55
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-35,0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 55.0
	add_child(sun)
	_box("asphalt_road",Vector3(0,-0.15,0),Vector3(6,0.3,40))
	for row: int in 2:
		var z := -10.0+20.0*row
		_box("soil_dry" if row==0 else "grass_ground",Vector3(-6.5,-0.15,z),Vector3(7,0.3,20))
		_box("sand_dry" if row==0 else "rock_natural",Vector3(6.5,-0.15,z),Vector3(7,0.3,20))
	_box("concrete_rough",Vector3(-10.2,1.7,0),Vector3(0.4,3.4,40))
	_box("concrete_smooth",Vector3(10.2,1.7,0),Vector3(0.4,3.4,40))
	_box("concrete_smooth",Vector3(0,1.7,-20.2),Vector3(20.8,3.4,0.4))
	_box("concrete_rough",Vector3(0,1.7,20.2),Vector3(20.8,3.4,0.4))
	for row: int in 4:
		var z := -15.0+row*10.0
		_box("steel_plate",Vector3(-5,0.8,z),Vector3(2,1.6,2.4))
		_box("steel_corroded",Vector3(-7.8,0.65,z+2.5),Vector3(1.6,1.3,1.8))
		_box("aluminum_painted",Vector3(5,0.9,z),Vector3(1.8,1.8,2))
		_box("carbon_composite",Vector3(5,1.85,z),Vector3(1.9,0.1,2.1))
		_box("technical_polymer",Vector3(-5,1.75,z),Vector3(1.8,0.3,2))
		_box("wood_oak",Vector3(7.5,0.45,z+3),Vector3(1.8,0.9,1))
		_box("leather",Vector3(7.5,0.98,z+3),Vector3(1.8,0.16,1))
		_box("fabric_technical",Vector3(7.5,1.35,z+3.42),Vector3(1.8,0.7,0.16))
	for z: float in [-10.0,10.0]:
		_box("brick_red",Vector3(-8.8,1.5,z),Vector3(0.35,3,6))
		_box("plaster_aged",Vector3(-6,1.5,z+3),Vector3(5.6,3,0.35))
		_box("cobble_stone",Vector3(3.55,0.02,z),Vector3(1,0.08,18))
	_camera = Camera3D.new()
	_camera.fov = 75.0
	_camera.far = 85.0
	add_child(_camera)
	_camera.make_current()


func _pose(phase: float) -> void:
	var t := TAU*phase
	var p := Vector3(1.9*sin(t),2.5+0.6*cos(2*t),15.0*cos(t))
	_camera.position = p
	_camera.look_at(p+Vector3(3.4*sin(t+0.4),-0.65,-5.0*sin(t+0.15)))


func _memory() -> Dictionary:
	return {"engine_static_bytes":OS.get_static_memory_usage(),
		"engine_texture_bytes":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),
		"engine_video_bytes":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)}


func _stats(intervals: Array[float]) -> Dictionary:
	var sorted := intervals.duplicate()
	sorted.sort()
	if sorted.is_empty():
		return {"frames":0}
	var result := {"frames":sorted.size(),"max_ms":sorted[-1]}
	for q: float in [0.5,0.95,0.99]:
		result["p%d_ms" % roundi(q*100.0)] = sorted[ceili(q*sorted.size())-1]
	return result


func _capture(name: String, phase: float) -> Dictionary:
	_pose(phase)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return {"file":name,"saved":false,"error":"Viewport readback unavailable"}
	var path := _out.path_join(name)
	if img.save_png(path) != OK:
		return {"file":name,"saved":false,"error":"PNG write failed"}
	return {"file":name,"saved":true,"resolution":[img.get_width(),img.get_height()],
		"sha256":FileAccess.get_sha256(path),"path_phase":phase}


func _ready() -> void:
	if not OS.has_feature("android") or RenderingServer.get_current_rendering_method() != "mobile" \
			or RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU or DisplayServer.get_name() == "headless":
		_fail("Expected real Android Mobile renderer")
		return
	for arg: String in OS.get_cmdline_args():
		if arg.begins_with("--fixed-fps") or arg == "--disable-render-loop":
			_fail("Real frame clock required")
			return
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://runtime_selection.json"))
	if not manifest is Dictionary or manifest.get("contract") != "material-export-pack-review-v1" \
			or manifest.get("selection_sha256") != SELECTION or manifest.get("materials",[]).size() != 18:
		_fail("Expected exact final18 runtime selection")
		return
	for entry: Dictionary in manifest["materials"]:
		if not _load_material(entry):
			_fail(_error)
			return
	if _materials.size() != 18 or _rows.size() != 72:
		_fail("Incomplete runtime textures")
		return
	_out = "user://material_android_architecture_%d_%d" % [int(Time.get_unix_time_from_system()),Time.get_ticks_usec()]
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(_out)) or DirAccess.make_dir_absolute(ProjectSettings.globalize_path(_out)) != OK:
		_fail("Fresh private output directory unavailable")
		return
	Engine.max_fps = TARGET_FPS
	_build()
	if _geometry_counts.size() != 18:
		_fail("Not all materials represented")
		return
	_pose(0.0)
	var warmup_start := Time.get_ticks_usec()
	while Time.get_ticks_usec()-warmup_start < WARMUP_US:
		await RenderingServer.frame_post_draw
	_capture_size = Vector2i(get_viewport().size)
	var captures: Array[Dictionary] = []
	captures.append(await _capture("start.png",0.0))
	var intervals: Array[float] = []
	var bins: Array[Dictionary] = []
	var all_intervals: Array[float] = []
	var start := Time.get_ticks_usec()
	var previous := start
	var drawn_before := Engine.get_frames_drawn()
	var bin_index := 0
	var valid := true
	var peak_memory := _memory()
	while Time.get_ticks_usec()-start < DURATION_US:
		_pose(clampf(float(Time.get_ticks_usec()-start)/DURATION_US,0,1))
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var elapsed := now-start
		var dt := float(now-previous)/1000.0
		previous = now
		intervals.append(dt)
		all_intervals.append(dt)
		var memory := _memory()
		for key: String in memory:
			peak_memory[key] = maxi(peak_memory[key],memory[key])
		if elapsed >= (bin_index+1)*BIN_US:
			var row := _stats(intervals)
			row["nominal_start_seconds"] = bin_index*5
			row["end_seconds"] = float(elapsed)/1000000.0
			row["memory"] = memory
			bins.append(row)
			intervals.clear()
			bin_index += 1
		if all_intervals.size() >= MAX_SAMPLES or Vector2i(get_viewport().size) != _capture_size:
			valid = false
			break
	var wall := float(previous-start)/1000000.0
	var drawn := Engine.get_frames_drawn()-drawn_before
	valid = valid and bins.size() == 6 and drawn > 0 and wall >= 30.0 and wall < 31.0
	captures.append(await _capture("end.png",0.5))
	var payload := 0
	var sampled := 0
	for row: Dictionary in _rows:
		payload += int(row["payload_bytes"])
		if row["sampled"]:
			sampled += int(row["payload_bytes"])
	var report := {"completed":valid,"selection_sha256":SELECTION,"renderer":RenderingServer.get_current_rendering_method(),
		"adapter":RenderingServer.get_video_adapter_name(),"driver":RenderingServer.get_current_rendering_driver_name(),
		"model":OS.get_model_name(),"os":OS.get_name(),"os_version":OS.get_version(),
		"resolution":[_capture_size.x,_capture_size.y],"fps_cap":TARGET_FPS,"wall_seconds":wall,
		"drawn_frames":drawn,"frame_statistics":_stats(all_intervals),"bins":bins,"peak_memory":peak_memory,
		"texture_count":_rows.size(),"textures":_rows,"payload_bytes":payload,"sampled_payload_bytes":sampled,
		"geometry_counts":_geometry_counts,"metric_profiles":PROFILES,"captures":captures,
		"qualification":"Static architectural Mobile scene, moving camera only; frame-post-draw intervals are not GPU execution time. All 72 textures resident; depth not sampled. Engine memory counters are not total device memory. No game, thermal soak or multiplayer qualification."}
	var file := FileAccess.open(_out.path_join("report.json"),FileAccess.WRITE)
	if file == null:
		_fail("Report write failed")
		return
	file.store_string(JSON.stringify(report))
	file.close()
	print("MATERIAL_ANDROID_ARCHITECTURE_%s %s" % ["OK" if valid else "FAIL",JSON.stringify({
		"directory":_out,"wall_seconds":wall,"frames":drawn,"bins":bins,"selection_sha256":SELECTION,
		"captures":captures})])
	get_tree().quit(0 if valid else 1)
