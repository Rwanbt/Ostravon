extends SceneTree
## Copy this standalone script to the isolated, pinned TressFX-Godot project.
## Run with --fixed-fps 60 --rendering-method forward_plus and user arguments:
## --tfx=/absolute/input.tfx --frames=120 --gravity=0 --view=front
## Optional --capture-prefix=/absolute/new_prefix saves two PNGs.
## This is an uncollided, stationary groom test; timings are CPU submissions only.
const HEADER_BYTES: int = 160
const MAX_STRANDS: int = 98304
const READBACK_FRAMES: int = 5
var stage: Node3D
var hair: Node3D
var camera: Camera3D
var options: Dictionary

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	options = _options()
	if options.is_empty():
		_fail("Invalid arguments")
		return
	if DisplayServer.get_name()=="headless" or not ClassDB.class_exists("TressFXHair"):
		_fail("Requires native extension in a non-headless isolated project")
		return
	if RenderingServer.get_rendering_device()==null:
		_fail("Requires a RenderingDevice renderer")
		return
	var asset: Dictionary = _read_asset(options.tfx)
	if asset.is_empty():
		_fail("Invalid or unsupported exporter TFX file")
		return
	_build_scene(asset)
	if not _validate_runtime(asset):
		_fail("Runtime strand topology differs from expected loader padding")
		return
	# Allow the port to initialize its render texture and two reset frames.
	await _advance(5)
	var baseline: PackedFloat32Array = await _capture()
	var initial: Dictionary = _measure(asset,baseline)
	if initial.is_empty() or not _save_image("initial"):
		_fail("Initial readback or screenshot failed")
		return
	hair.set("gravity",options.gravity)
	hair.set_process(true)
	var timing: Dictionary = await _sample_motion(options.frames)
	var final_positions: PackedFloat32Array = await _capture()
	var final: Dictionary = _measure(asset,final_positions)
	if final.is_empty() or not _save_image("final"):
		_fail("Final readback or screenshot failed")
		return
	var report: Dictionary = {"valid":true,"file":options.tfx,"source_strands":asset.strands,
		"points_per_strand":asset.points,"runtime_strands":hair.call("get_strand_count"),
		"padding_strands":int(hair.call("get_strand_count"))-asset.strands,
		"initial_geometry":initial,"final_geometry":final,
		"motion":_measure_motion(asset,baseline,final_positions),"timing":timing,
		"gravity":options.gravity,"frames":options.frames,"view":options.view,
		"camera_position":str(camera.global_position),"viewport_size":str(root.get_visible_rect().size),
		"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),
		"limits":"Real source strands only in metrics; padding is rendered. No body, collider, skinning, other grooms or optical parity. CPU submission and frame wall times are not GPU duration. No acceptance threshold applied."}
	print("TFX_GROOM_PROBE ",JSON.stringify(report))
	stage.queue_free()
	await process_frame
	quit(0)

func _options() -> Dictionary:
	var result: Dictionary = {"tfx":"","frames":120,"gravity":0.0,"view":"front","capture-prefix":""}
	for arg: String in OS.get_cmdline_user_args():
		if not arg.begins_with("--") or not "=" in arg:
			return {}
		var split: PackedStringArray = arg.substr(2).split("=",true,1)
		if not result.has(split[0]):
			return {}
		match split[0]:
			"frames":
				if not split[1].is_valid_int():
					return {}
				result.frames = int(split[1])
			"gravity":
				if not split[1].is_valid_float():
					return {}
				result.gravity = float(split[1])
			_:
				result[split[0]] = split[1]
	if result.tfx.is_empty() or not String(result.tfx).is_absolute_path() or result.frames<1 or result.frames>600 or not is_finite(result.gravity) or result.gravity<0.0 or result.gravity>20.0:
		return {}
	if result.view not in ["front","side","back","top","oblique"]:
		return {}
	var prefix: String = result["capture-prefix"]
	if not prefix.is_empty() and (not prefix.is_absolute_path() or FileAccess.file_exists(prefix+"-initial.png") or FileAccess.file_exists(prefix+"-final.png")):
		return {}
	return result

func _read_asset(path: String) -> Dictionary:
	var file := FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()<HEADER_BYTES or file.get_float()!=4.0:
		return {}
	var strands: int = file.get_32()
	var points: int = file.get_32()
	if strands<1 or strands>MAX_STRANDS or points not in [4,8,16,32,64]:
		return {}
	var position_offset: int = file.get_32()
	var uv_offset: int = file.get_32()
	var bytes: int = strands*points*16
	if position_offset!=HEADER_BYTES or uv_offset!=HEADER_BYTES+bytes or file.get_length()!=uv_offset+strands*8:
		return {}
	for index: int in 35:
		if file.get_32()!=0:
			return {}
	var values: PackedFloat32Array = file.get_buffer(bytes).to_float32_array()
	if values.size()!=strands*points*4:
		return {}
	var minimum := Vector3(INF,INF,INF)
	var maximum := Vector3(-INF,-INF,-INF)
	var previous := Vector3.ZERO
	for index: int in strands*points:
		var point: Vector3 = _point(values,index)
		if not point.is_finite() or point.length()>100.0 or values[index*4+3]!=(0.0 if index%points<2 else 1.0):
			return {}
		if index%points!=0 and point.distance_to(previous)<0.0000001:
			return {}
		minimum = minimum.min(point)
		maximum = maximum.max(point)
		previous = point
	return {"strands":strands,"points":points,"values":values,"minimum":minimum,"maximum":maximum}

func _build_scene(asset: Dictionary) -> void:
	stage = Node3D.new()
	root.add_child(stage)
	var center: Vector3 = (asset.minimum+asset.maximum)*0.5
	var extent: float = maxf((asset.maximum-asset.minimum).length(),0.05)
	var direction: Vector3 = {"front":Vector3(0,0,1),"side":Vector3.RIGHT,"back":Vector3(0,0,-1),
		"top":Vector3(0,1,0.001).normalized(),"oblique":Vector3(0.7,0.3,1).normalized()}[options.view]
	camera = Camera3D.new()
	stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = extent*1.15
	camera.near = 0.001
	camera.far = maxf(10.0,extent*4.0)
	camera.position = center+direction*extent*2.0
	camera.look_at(center)
	camera.current = true
	var light := DirectionalLight3D.new()
	stage.add_child(light)
	light.rotation_degrees = Vector3(-35,-30,0)
	light.light_energy = 1.6
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.18,0.18,0.18)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = 0.5
	stage.add_child(environment)
	hair = ClassDB.instantiate("TressFXHair")
	hair.set("tfx_path",options.tfx)
	hair.set("num_follow_hairs",0)
	hair.set("import_scale",1.0)
	hair.set("gravity",0.0)
	hair.set("wind_magnitude",0.0)
	hair.set("local_stiffness",0.7)
	hair.set("local_iterations",8)
	hair.set("length_iterations",32)
	hair.set("global_stiffness",0.0)
	hair.set("vsp_coeff",0.0)
	hair.set("damping",1.0-exp(-8.0/60.0))
	hair.set("lod_enabled",false)
	hair.set("simulate_offscreen",true)
	stage.add_child(hair)

func _validate_runtime(asset: Dictionary) -> bool:
	var padded: int = asset.strands-asset.strands%64+64
	return hair.call("get_guide_strand_count")==padded and hair.call("get_strand_count")==padded and hair.call("get_vertices_per_strand")==asset.points and hair.call("get_vertex_count")==padded*asset.points

func _advance(frames: int) -> void:
	for frame: int in frames:
		await process_frame
		await RenderingServer.frame_post_draw

func _capture() -> PackedFloat32Array:
	hair.set_process(false)
	hair.call("capture_positions")
	await _advance(READBACK_FRAMES)
	return hair.call("get_captured_positions")

func _sample_motion(frames: int) -> Dictionary:
	var submission := PackedFloat64Array()
	var wall := PackedFloat64Array()
	var delta := PackedFloat64Array()
	var last: int = Time.get_ticks_usec()
	for frame: int in frames:
		await process_frame
		await RenderingServer.frame_post_draw
		var now: int = Time.get_ticks_usec()
		submission.append(float(hair.call("get_cpu_time_usec"))/1000.0)
		wall.append(float(now-last)/1000.0)
		delta.append(hair.get_process_delta_time()*1000.0)
		last = now
	return {"cpu_submission_ms":_percentiles(submission),"frame_wall_ms":_percentiles(wall),"engine_delta_ms":_percentiles(delta)}

func _percentiles(values: PackedFloat64Array) -> Dictionary:
	values.sort()
	return {"p50":values[ceili(values.size()*0.5)-1],"p95":values[ceili(values.size()*0.95)-1],"max":values[-1]}

func _point(values: PackedFloat32Array, index: int) -> Vector3:
	var offset: int = index*4
	return Vector3(values[offset],values[offset+1],values[offset+2])

func _measure(asset: Dictionary, values: PackedFloat32Array) -> Dictionary:
	var rest: PackedFloat32Array = asset.values
	var count: int = asset.strands*asset.points
	if values.size()!=int(hair.call("get_vertex_count"))*4:
		return {}
	var max_drift: float = 0.0
	var max_anchor: float = 0.0
	var max_segment: float = 0.0
	var squared: float = 0.0
	var segment_squared: float = 0.0
	var previous_rest := Vector3.ZERO
	var previous_current := Vector3.ZERO
	for index: int in count:
		var a: Vector3 = _point(rest,index)
		var b: Vector3 = _point(values,index)
		if not b.is_finite():
			return {}
		var drift: float = a.distance_to(b)
		max_drift = maxf(max_drift,drift)
		squared += drift*drift
		var local_index: int = index%int(asset.points)
		if local_index<2:
			max_anchor = maxf(max_anchor,drift)
		if local_index>0:
			var segment_error: float = absf(b.distance_to(previous_current)/a.distance_to(previous_rest)-1.0)
			max_segment = maxf(max_segment,segment_error)
			segment_squared += segment_error*segment_error
		previous_rest = a
		previous_current = b
	return {"max_displacement_m":max_drift,"rms_displacement_m":sqrt(squared/count),
		"max_anchor_error_m":max_anchor,"max_relative_segment_error":max_segment,
		"rms_relative_segment_error":sqrt(segment_squared/(count-asset.strands))}

func _measure_motion(asset: Dictionary, baseline: PackedFloat32Array, final: PackedFloat32Array) -> Dictionary:
	var maximum: float = 0.0
	var squared: float = 0.0
	var tip_squared: float = 0.0
	var count: int = asset.strands*asset.points
	for index: int in count:
		var distance: float = _point(baseline,index).distance_to(_point(final,index))
		maximum = maxf(maximum,distance)
		squared += distance*distance
		if index%int(asset.points)==int(asset.points)-1:
			tip_squared += distance*distance
	return {"max_m":maximum,"rms_m":sqrt(squared/count),"tip_rms_m":sqrt(tip_squared/asset.strands)}

func _save_image(suffix: String) -> bool:
	var prefix: String = options["capture-prefix"]
	if prefix.is_empty():
		return true
	var image: Image = root.get_texture().get_image()
	var destination: String = prefix+"-"+suffix+".png"
	return not image.is_empty() and not FileAccess.file_exists(destination) and image.save_png(destination)==OK

func _fail(reason: String) -> void:
	printerr("TFX_GROOM_PROBE ",JSON.stringify({"valid":false,"error":reason}))
	if is_instance_valid(stage):
		stage.queue_free()
	quit(2)
