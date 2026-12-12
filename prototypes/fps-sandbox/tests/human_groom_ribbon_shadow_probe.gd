extends SceneTree
## Actual Forward+ receiver-only shadow A/B; no density occlusion.
## Run with OSTRAVON_HUMAN_CAPTURE_DIR=/absolute/new_dir godot
## --rendering-method forward_plus --script res://tests/human_groom_ribbon_shadow_probe.gd
const Ribbon = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_preview.gd")
const Appearance = preload("res://systems/character/groom/rendering/hair_fiber_advanced_material.gd")
const Proxy = preload("res://tools/human/groom/scalp_shadow_proxy.gd")
const SIZE: Vector2i = Vector2i(768,768)
const RADIUS: float = 0.000075
var viewport: SubViewport
var camera: Camera3D
var ribbon: Node3D
var proxy: MeshInstance3D
var output: String

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		_fail("Actual Forward+ renderer and absolute output required")
		return
	var curves: Dictionary = _fixture()
	var material: ShaderMaterial = Appearance.create(Color(0.25,0.12,0.05))
	material.set_shader_parameter("density_valid",false)
	material.set_shader_parameter("occlusion_strength",0.0)
	var built: Dictionary = Ribbon.build(curves,{},RADIUS,material,1.0,0.0)
	var shadow: Dictionary = Proxy.build(curves,{},RADIUS,1024,8)
	if built.is_empty() or shadow.is_empty():
		_fail("Cannot build physical-width fixture")
		return
	ribbon = built.node
	proxy = shadow.node
	for candidate: ShaderMaterial in built.materials:
		candidate.set_shader_parameter("density_valid",false)
		candidate.set_shader_parameter("occlusion_strength",0.0)
		candidate.set_shader_parameter("debug_coverage",true)
	_setup_scene()
	var baseline: Image = await _capture("shadow-off",false,false)
	var direct: Image = await _capture("ribbon-shadow-on",true,false)
	var fixed: Image = await _capture("proxy-shadow-on",false,true)
	var repeat: Image = await _capture("shadow-off-repeat",false,false)
	if baseline==null or direct==null or fixed==null or repeat==null:
		_fail("Capture failed")
		return
	# Camera looks straight down. These receiver regions are spatially separate
	# from the visible ribbon patch; one lies under its displaced shadow.
	var target: Rect2i = _receiver_rect(Vector3(0.105,0,-0.06),Vector3(0.15,0,0.06))
	var control: Rect2i = _receiver_rect(Vector3(-0.19,0,-0.06),Vector3(-0.12,0,0.06))
	var report: Dictionary = {"valid":true,"renderer":RenderingServer.get_current_rendering_method(),
		"adapter":RenderingServer.get_video_adapter_name(),"viewport":str(SIZE),
		"source_strands":curves.size(),"physical_radius_m":RADIUS,"proxy":shadow.metrics,
		"density_occlusion":false,"target_roi":str(target),"control_roi":str(control),
		"ribbon_shadow":_compare(baseline,direct,target,control),
		"proxy_shadow":_compare(baseline,fixed,target,control),
		"off_repeat":_compare(baseline,repeat,target,control),
		"limits":"Synthetic rest fixture, one directional light and camera; no character/self-shadow or moving-camera qualification. Reduced proxy density is not opacity-equivalent. Luminance differences are display-space, not physical transmittance."}
	print("HAIR_SHADOW_PROBE ",JSON.stringify(report))
	quit(0)

func _fixture() -> Dictionary:
	var curves: Dictionary = {}
	for row: int in 64:
		for column: int in 32:
			var id: int = row*32+column
			var start := Vector3(-0.07+column*0.004,0.12+float(column%4)*0.0007,-0.08+row*0.0025)
			var points := PackedVector3Array()
			for index: int in 8:
				points.append(start+Vector3.RIGHT*(0.04*float(index)/7.0))
			curves[id] = points
	return curves

func _setup_scene() -> void:
	viewport = SubViewport.new()
	viewport.size = SIZE
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	root.add_child(viewport)
	var stage := Node3D.new()
	viewport.add_child(stage)
	stage.add_child(ribbon)
	stage.add_child(proxy)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.12,0.12,0.12)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = 0.05
	stage.add_child(environment)
	var receiver := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.5,0.5)
	receiver.mesh = plane
	var receiver_material := StandardMaterial3D.new()
	receiver_material.albedo_color = Color(0.75,0.75,0.75)
	receiver_material.roughness = 1.0
	receiver.material_override = receiver_material
	receiver.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(receiver)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.45
	camera.near = 0.01
	camera.far = 2.0
	stage.add_child(camera)
	camera.position = Vector3(0,0.65,0)
	camera.look_at(Vector3.ZERO,Vector3(0,0,-1))
	camera.current = true
	var light := DirectionalLight3D.new()
	stage.add_child(light)
	light.position = Vector3(-0.45,0.7,0)
	light.look_at(Vector3.ZERO)
	light.light_energy = 1.0
	light.shadow_enabled = true
	light.shadow_bias = 0.005
	light.shadow_normal_bias = 0.0
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = 1.0

func _capture(stem: String, direct: bool, fixed: bool) -> Image:
	for child: Node in ribbon.get_children():
		var instance: MultiMeshInstance3D = child
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if direct else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	proxy.visible = fixed
	for frame: int in 12:
		await process_frame
		await RenderingServer.frame_post_draw
	var image: Image = viewport.get_texture().get_image()
	if image==null or image.get_size()!=SIZE or image.save_png(output.path_join(stem+".png"))!=OK:
		return null
	return image

func _receiver_rect(a: Vector3,b: Vector3) -> Rect2i:
	var p: Vector2 = camera.unproject_position(a)
	var q: Vector2 = camera.unproject_position(b)
	var minimum := Vector2i(p.min(q).ceil())
	var maximum := Vector2i(p.max(q).floor())
	return Rect2i(minimum,maximum-minimum)

func _compare(reference: Image,candidate: Image,target: Rect2i,control: Rect2i) -> Dictionary:
	return {"target":_region(reference,candidate,target),"control":_region(reference,candidate,control)}

func _region(reference: Image,candidate: Image,region: Rect2i) -> Dictionary:
	var total: float = 0.0
	var absolute: float = 0.0
	var darker: int = 0
	var count: int = 0
	for y: int in range(region.position.y,region.end.y):
		for x: int in range(region.position.x,region.end.x):
			var a: Color = reference.get_pixel(x,y)
			var b: Color = candidate.get_pixel(x,y)
			# Exclude any visible ribbon pixels in either image, independent of
			# depth or material effects. Receiver is neutral gray.
			if absf(a.g-a.r)>0.03 or absf(b.g-b.r)>0.03:
				continue
			var difference: float = a.get_luminance()-b.get_luminance()
			total += difference
			absolute += absf(difference)
			darker += int(difference>0.02)
			count += 1
	return {"pixels":count,"mean_darkening":total/maxi(count,1),"mean_absolute_delta":absolute/maxi(count,1),"fraction_darkened_gt_0_02":float(darker)/maxi(count,1)}

func _fail(reason: String) -> void:
	printerr("HAIR_SHADOW_PROBE ",JSON.stringify({"valid":false,"error":reason}))
	quit(2)
