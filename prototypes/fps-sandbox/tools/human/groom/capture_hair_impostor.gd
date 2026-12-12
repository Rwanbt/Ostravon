extends SceneTree
## H3 diagnostic: full-source, view-indexed hair-only RGBA atlas. Rest pose,
## fixed illumination, orthographic views; no runtime shader, depth or skin
## occlusion. Preserve the renderer's native radius and alpha readback.
const LAB_PATH: String = "res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn"
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
const TILE_MIN: int = 128
const TILE_MAX: int = 512
const COLS: int = 4
const GUTTER: int = 2
const VIEW_COUNT: int = 13

func _initialize() -> void:
	_run.call_deferred()

## All views share a conservative sphere enclosing the full hair bounds.
## Direction points from the atlas centre toward the camera, in body space.
static func view_plan(bounds: AABB, tile_size: int = 256) -> Dictionary:
	if not bounds.position.is_finite() or not bounds.size.is_finite() or bounds.size.x<0.0 or bounds.size.y<0.0 or bounds.size.z<0.0 or bounds.size.length()<=0.0 or bounds.size.length()>3.0 or tile_size<TILE_MIN or tile_size>TILE_MAX:
		return {}
	var center: Vector3 = bounds.get_center()
	var diameter: float = bounds.size.length()*1.08+0.004
	var directions: Array[Vector3] = []
	for i: int in 8:
		var angle: float = i*TAU/8.0
		directions.append(Vector3(sin(angle),0.0,cos(angle)))
	for i: int in 4:
		var angle: float = i*TAU/4.0
		directions.append(Vector3(sin(angle),1.0,cos(angle)).normalized())
	directions.append(Vector3.UP)
	var stride: int = tile_size+2*GUTTER
	var views: Array[Dictionary] = []
	for i: int in directions.size():
		var direction: Vector3 = directions[i]
		var up: Vector3 = Vector3.BACK if absf(direction.dot(Vector3.UP))>0.99 else Vector3.UP
		var basis: Basis = Basis.looking_at(-direction,up)
		var rect := Rect2i(Vector2i(i%COLS,i/COLS)*stride+Vector2i.ONE*GUTTER,Vector2i.ONE*tile_size)
		views.append({"index":i,"direction":direction,"basis":basis,"rect":rect})
	return {"center":center,"diameter_m":diameter,"camera_distance_m":diameter*2.0,"tile_size":tile_size,
		"atlas_size":Vector2i(COLS,ceili(float(VIEW_COUNT)/COLS))*stride,"views":views}

static func nearest_view(direction: Vector3, plan: Dictionary) -> int:
	if not direction.is_finite() or direction.length_squared()<0.000001 or plan.is_empty():
		return -1
	var best: float = -INF
	var index: int = -1
	for view: Dictionary in plan.views:
		var score: float = direction.normalized().dot(view.direction)
		if score>best:
			best = score
			index = view.index
	return index

## Native RGBA bytes are copied, not alpha-thresholded or made artificially
## opaque. The two-pixel gutter is edge-clamped. Runtime mipmaps need a
## separate alpha-aware filtering and padding policy.
static func compose_atlas(images: Array[Image], plan: Dictionary) -> Dictionary:
	if plan.is_empty() or images.size()!=VIEW_COUNT or plan.views.size()!=VIEW_COUNT:
		return {}
	var tile_size: int = plan.tile_size
	if tile_size<TILE_MIN or tile_size>TILE_MAX:
		return {}
	var stride: int = tile_size+2*GUTTER
	var size := Vector2i(COLS,ceili(float(VIEW_COUNT)/COLS))*stride
	if plan.atlas_size!=size:
		return {}
	var atlas: Image = Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8)
	atlas.fill(Color(0,0,0,0))
	var metrics: Array[Dictionary] = []
	for i: int in images.size():
		var source: Image = images[i]
		var rect: Rect2i = plan.views[i].rect
		var expected := Rect2i(Vector2i(i%COLS,i/COLS)*stride+Vector2i.ONE*GUTTER,Vector2i.ONE*tile_size)
		if source==null or source.is_empty() or source.get_size()!=Vector2i.ONE*tile_size or source.get_format()!=Image.FORMAT_RGBA8 or rect!=expected:
			return {}
		var stats: Dictionary = alpha_stats(source)
		if stats.zero==0 or stats.nonzero==0 or stats.border_nonzero!=0:
			return {}
		metrics.append(stats)
		atlas.blit_rect(source,Rect2i(Vector2i.ZERO,source.get_size()),rect.position)
		_pad_tile(atlas,source,rect)
	return {"image":atlas,"views":metrics,"raw_bytes":size.x*size.y*4}

static func alpha_stats(source: Image) -> Dictionary:
	var zero: int = 0
	var partial: int = 0
	var opaque: int = 0
	var border: int = 0
	var mass: float = 0.0
	for y: int in source.get_height():
		for x: int in source.get_width():
			var alpha: float = source.get_pixel(x,y).a
			mass += alpha
			zero += int(alpha==0.0)
			partial += int(alpha>0.0 and alpha<1.0)
			opaque += int(alpha==1.0)
			if (x==0 or y==0 or x==source.get_width()-1 or y==source.get_height()-1) and alpha>0.0:
				border += 1
	return {"zero":zero,"partial":partial,"opaque":opaque,"nonzero":partial+opaque,"alpha_mass_px":mass,"border_nonzero":border}

static func _pad_tile(atlas: Image, source: Image, rect: Rect2i) -> void:
	var n: int = rect.size.x
	for y: int in range(-GUTTER,n+GUTTER):
		for x: int in range(-GUTTER,n+GUTTER):
			if x>=0 and x<n and y>=0 and y<n:
				continue
			atlas.set_pixelv(rect.position+Vector2i(x,y),source.get_pixel(clampi(x,0,n-1),clampi(y,0,n-1)))

func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var output: String = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		printerr("Impostor capture requires Forward+ display and absolute OSTRAVON_HUMAN_CAPTURE_DIR")
		quit(1)
		return
	var lab_scene: PackedScene = load(LAB_PATH)
	if lab_scene==null:
		quit(1)
		return
	var lab: Control = lab_scene.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review or not _configure(lab,args):
		printerr("Failed to prepare full-source Studio groom")
		quit(1)
		return
	var backend = lab.backend
	var token: int = backend._ribbon_source_token
	var source: Dictionary = backend._scalp_preview.source_data(token)
	var ribbon: Node3D = backend._ribbon_node
	var expected: int = 98304 if "--master" in args else 18432
	if not is_instance_valid(ribbon) or source.is_empty() or source.curves.size()!=expected or backend.fiber_stats.get("fibers",0)!=expected or backend.fiber_stats.get("surface_omitted",-1)!=0 or source.visual_scale!=1.0:
		printerr("Incomplete source or nonphysical visual scale")
		quit(1)
		return
	var tile: int = 256
	for arg: String in args:
		if arg.begins_with("--tile="):
			tile = int(arg.trim_prefix("--tile="))
	var plan: Dictionary = view_plan(backend._ribbon_metrics.bounds,tile)
	if plan.is_empty():
		quit(1)
		return
	var result: Dictionary = await _capture(lab,ribbon,plan,output,"--occluded" in args)
	if result.is_empty() or backend._ribbon_source_token!=token or backend._scalp_preview.source_data(token).curves!=source.curves:
		quit(1)
		return
	if not _write_manifest(output,plan,result,source,token,backend.fiber_stats,args):
		quit(1)
		return
	print("H3 IMPOSTOR source=",expected," views=",VIEW_COUNT," atlas=",plan.atlas_size," bytes=",result.raw_bytes)
	quit(0)

func _configure(lab: Control, args: PackedStringArray) -> bool:
	var straight: bool = "--straight" in args
	lab.workspace_panel.show_page(Workspace.Page.START)
	lab.groom_start_menu.select(1)
	lab.groom_start_menu.item_selected.emit(1)
	lab.groom_guide_density.select(1)
	lab.groom_hairline_flow.value = 50
	lab.profile_menu.select(0 if straight else 9)
	lab.length_slider.value = 0.12
	if not lab.generate_groom():
		return false
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.flow_toggle.button_pressed = true
	lab.hairline_density_menu.select(2)
	lab.hairline_taper_menu.select(2)
	lab.micro_strength.value = 50
	lab.micro_flyaway.value = 35
	lab.fiber_count_menu.select(6 if "--master" in args else 3)
	lab.fiber_width_menu.select(0)
	lab.fiber_filter_menu.select(2)
	lab.fiber_lod_menu.select(11 if straight else 14)
	lab.fiber_toggle.button_pressed = true
	lab.backend.set_hair_settings({"color":Color("#654321"),"melanin":0.45,"redness":0.2})
	lab.hair_lighting.apply(1,false)
	lab.backend.set_hair_occlusion(0.5)
	return true

## Resolve straight-alpha from two black-matte captures with identical
## depth testing: shaded hair and a white coverage mask. Approximate
## display-linear reconstruction (8-bit quantization), not physical opacity.
static func resolve_occluded_matte(shaded: Image, mask: Image) -> Image:
	if shaded==null or mask==null or shaded.is_empty() or shaded.get_size()!=mask.get_size():
		return null
	var result := Image.create_empty(shaded.get_width(),shaded.get_height(),false,Image.FORMAT_RGBA8)
	for y: int in shaded.get_height():
		for x: int in shaded.get_width():
			var m: Color = mask.get_pixel(x,y).srgb_to_linear()
			var alpha: float = clampf((m.r+m.g+m.b)/3.0,0.0,1.0)
			if alpha<0.5/255.0:
				continue
			var c: Color = shaded.get_pixel(x,y).srgb_to_linear()
			var straight := Color(clampf(c.r/alpha,0.0,1.0),clampf(c.g/alpha,0.0,1.0),clampf(c.b/alpha,0.0,1.0),alpha)
			result.set_pixel(x,y,straight.linear_to_srgb())
	return result

func _capture(lab: Control, ribbon: Node3D, plan: Dictionary, output: String, occluded: bool = false) -> Dictionary:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = not occluded
	viewport.size = Vector2i.ONE*plan.tile_size
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = 2.0
	viewport.use_taa = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var scene := Node3D.new()
	viewport.add_child(scene)
	var hair: Node = ribbon.duplicate(0)
	scene.add_child(hair)
	var hair_materials: Array[ShaderMaterial] = []
	if occluded:
		var baked: ArrayMesh = lab.backend.body.bake_mesh_from_current_skeleton_pose()
		if baked==null or baked.get_surface_count()==0 or not baked.get_aabb().size.is_finite() or baked.get_aabb().size.length()<0.1:
			viewport.free()
			return {}
		var occluder := MeshInstance3D.new()
		occluder.mesh = baked
		var matte := StandardMaterial3D.new()
		matte.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		matte.albedo_color = Color.BLACK
		occluder.material_override = matte
		occluder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene.add_child(occluder)
		for child: Node in hair.get_children():
			if child is MultiMeshInstance3D:
				var material: ShaderMaterial = child.material_override.duplicate()
				child.material_override = material
				hair_materials.append(material)
		if hair_materials.is_empty():
			viewport.free()
			return {}
	var env := WorldEnvironment.new()
	env.environment = lab.hair_lighting._environment.duplicate()
	if occluded:
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color.BLACK
		env.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		env.environment.tonemap_exposure = 1.0
		env.environment.glow_enabled = false
	scene.add_child(env)
	for original: DirectionalLight3D in lab.hair_lighting._lights:
		var light: DirectionalLight3D = original.duplicate(0)
		scene.add_child(light)
		light.global_transform = lab.backend.body.global_transform.affine_inverse()*original.global_transform
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = plan.diameter_m
	camera.near = 0.001
	camera.far = plan.camera_distance_m*3.0
	scene.add_child(camera)
	camera.make_current()
	var images: Array[Image] = []
	for view: Dictionary in plan.views:
		camera.transform = Transform3D(view.basis,plan.center+view.direction*plan.camera_distance_m)
		camera.force_update_transform()
		for material: ShaderMaterial in hair_materials:
			material.set_shader_parameter("impostor_bake_mask",false)
		for frame: int in 8:
			await process_frame
			await RenderingServer.frame_post_draw
		var img: Image = viewport.get_texture().get_image()
		if img==null or img.is_empty():
			viewport.free()
			return {}
		img.convert(Image.FORMAT_RGBA8)
		if occluded:
			for material: ShaderMaterial in hair_materials:
				material.set_shader_parameter("impostor_bake_mask",true)
			for frame: int in 4:
				await process_frame
				await RenderingServer.frame_post_draw
			var mask: Image = viewport.get_texture().get_image()
			if mask==null or mask.is_empty():
				viewport.free()
				return {}
			mask.convert(Image.FORMAT_RGBA8)
			if mask.save_png(output.path_join("hair-mask-%02d.png"%view.index))!=OK:
				viewport.free()
				return {}
			img = resolve_occluded_matte(img,mask)
			if img==null:
				viewport.free()
				return {}
		if img.save_png(output.path_join("hair-view-%02d.png"%view.index))!=OK:
			viewport.free()
			return {}
		images.append(img)
	viewport.free()
	var result: Dictionary = compose_atlas(images,plan)
	if result.is_empty() or result.image.save_png(output.path_join("hair-impostor-atlas.png"))!=OK:
		printerr("Invalid transparent alpha or cropped/empty capture")
		return {}
	return result

static func _vector(value: Vector3) -> Array:
	return [value.x,value.y,value.z]

func _write_manifest(output: String, plan: Dictionary, result: Dictionary, source: Dictionary, token: int, stats: Dictionary, args: PackedStringArray) -> bool:
	var ids: Array = source.curves.keys()
	ids.sort()
	var rows: Array[Dictionary] = []
	for view: Dictionary in plan.views:
		var basis: Basis = view.basis
		var rect: Rect2i = view.rect
		rows.append({"index":view.index,"direction":_vector(view.direction),"right":_vector(basis.x),"up":_vector(basis.y),
			"rect":[rect.position.x,rect.position.y,rect.size.x,rect.size.y],"alpha":result.views[view.index]})
	var report: Dictionary = {"source_token":token,"source_ids":ids,"source_count":ids.size(),
		"radius_m":source.radius,"visual_scale":source.visual_scale,"source_points":stats.get("ribbon_source_points",0),
		"center":_vector(plan.center),"diameter_m":plan.diameter_m,"camera_distance_m":plan.camera_distance_m,
		"tile_size":plan.tile_size,"atlas_size":[plan.atlas_size.x,plan.atlas_size.y],"raw_bytes":result.raw_bytes,
		"views":rows,"args":Array(args),"renderer":RenderingServer.get_current_rendering_method(),
		"adapter":RenderingServer.get_video_adapter_name(),"body_occlusion":"--occluded" in args,
		"alpha_contract":"black matte plus white coverage mask; display-linear straight alpha (approximate)" if "--occluded" in args else "native transparent SubViewport RGBA8 readback; edge RGB association not yet calibrated",
		"scope":"fixed-light orthographic rest impostor with baked body occlusion; no exact depth, relighting, animation or runtime blending" if "--occluded" in args else "fixed-light hair-only orthographic rest impostor; no body occlusion, depth, relighting, animation or runtime blending"}
	var file := FileAccess.open(output.path_join("hair-impostor-manifest.json"),FileAccess.WRITE)
	if file==null:
		return false
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	return true
