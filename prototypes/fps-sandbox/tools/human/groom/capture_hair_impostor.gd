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
const MANIFEST_VERSION: int = 1
const Lod = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_lod.gd")
static var _baking: bool = false

## Stable for identical published sources regardless of dictionary insertion
## order. Binary Variant serialization preserves exact coordinate precision.
## Caller appearance key must cover lighting, colour, variation, body pose/
## morph and any other settings affecting the baked image.
static func source_signature(source: Dictionary, appearance_signature: String) -> String:
	if appearance_signature.is_empty() or appearance_signature.length()>65536 or not Lod._valid_source(source) or not Lod._range(source.get("radius"),0.00001,0.00015) or not Lod._range(source.get("visual_scale"),1.0,4.0):
		return ""
	var hash := HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256)!=OK:
		return ""
	var ids: Array = source.curves.keys()
	ids.sort()
	hash.update(var_to_bytes(["ostr-hair-source-v1",appearance_signature,float(source.radius),float(source.visual_scale),ids.size()]))
	for id: int in ids:
		var pins := PackedFloat64Array()
		for pin: Variant in source.pin_fractions.get(id,[]):
			pins.append(float(pin))
		hash.update(var_to_bytes([id,source.curves[id],float(source.width_scales.get(id,1.0)),pins,source.parents[id]]))
	return hash.finish().hex_encode()

## Use the existing Studio's current full source and render resources. No
## authoring mutations, mode changes, or extra Studio instance.
static func bake_studio(lab: Control, directory: String, appearance_signature: String, tile_size: int = 256, occluded: bool = true) -> Dictionary:
	if _baking or not is_instance_valid(lab) or not lab.is_inside_tree() or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		return {}
	var output: String = _output_path(directory)
	if output.is_empty() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		return {}
	_baking = true
	var result: Dictionary = await _bake_existing(lab,output,appearance_signature,tile_size,occluded,false,PackedStringArray())
	_baking = false
	return result

static func _output_path(directory: String) -> String:
	if directory.begins_with("user://"):
		return ProjectSettings.globalize_path(directory).simplify_path()
	return directory.simplify_path() if directory.is_absolute_path() and not directory.begins_with("res://") else ""

static func _bake_existing(lab: Control, output: String, appearance_signature: String, tile: int, occluded: bool, diagnostics: bool, args: PackedStringArray) -> Dictionary:
	var backend = lab.backend
	var token: int = backend._ribbon_source_token
	var source: Dictionary = backend._scalp_preview.source_data(token)
	var ribbon: Node3D = backend._ribbon_node
	if not is_instance_valid(ribbon) or source.is_empty() or backend.fiber_stats.get("fibers",0)!=source.curves.size() or backend.fiber_stats.get("surface_omitted",-1)!=0 or source.visual_scale!=1.0:
		return {}
	var signature: String = source_signature(source,appearance_signature)
	var plan: Dictionary = view_plan(backend._ribbon_metrics.bounds,tile)
	if signature.is_empty() or plan.is_empty():
		return {}
	var stats: Dictionary = backend.fiber_stats.duplicate()
	var result: Dictionary = await _capture(lab,ribbon,plan,output,occluded,diagnostics)
	if result.is_empty() or not is_instance_valid(lab) or backend._ribbon_source_token!=token or backend._scalp_preview.source_data(token).is_empty():
		return {}
	var report: Dictionary = _manifest(plan,result,source,token,stats,args,occluded,signature)
	return report if publish_atlas(output,result.image,report,diagnostics) else {}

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
	var result: Dictionary = await _bake_existing(lab,output,"cli-fixed-studio-v1:"+JSON.stringify(Array(args)),tile,"--occluded" in args,true,args)
	if result.is_empty():
		quit(1)
		return
	print("H3 IMPOSTOR source=",expected," views=",VIEW_COUNT," atlas=",result.atlas_size," bytes=",result.raw_bytes)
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

static func _capture(lab: Control, ribbon: Node3D, plan: Dictionary, output: String, occluded: bool = false, diagnostics: bool = true) -> Dictionary:
	var tree: SceneTree = lab.get_tree()
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = not occluded
	viewport.size = Vector2i.ONE*plan.tile_size
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = 2.0
	viewport.use_taa = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(viewport)
	var scene := Node3D.new()
	viewport.add_child(scene)
	var hair: Node = ribbon.duplicate(0)
	scene.add_child(hair)
	hair.show()
	var hair_materials: Array[ShaderMaterial] = []
	# Snapshot material parameters so changes in the original Studio cannot
	# alter later views of this bake.
	for child: Node in hair.get_children():
		if child is MultiMeshInstance3D and child.material_override is ShaderMaterial:
			var material: ShaderMaterial = child.material_override.duplicate()
			child.material_override = material
			hair_materials.append(material)
	if hair_materials.is_empty():
		viewport.free()
		return {}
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
			await tree.process_frame
			await RenderingServer.frame_post_draw
		if not is_instance_valid(lab):
			viewport.free()
			return {}
		var img: Image = viewport.get_texture().get_image()
		if img==null or img.is_empty():
			viewport.free()
			return {}
		img.convert(Image.FORMAT_RGBA8)
		if occluded:
			for material: ShaderMaterial in hair_materials:
				material.set_shader_parameter("impostor_bake_mask",true)
			for frame: int in 4:
				await tree.process_frame
				await RenderingServer.frame_post_draw
			if not is_instance_valid(lab):
				viewport.free()
				return {}
			var mask: Image = viewport.get_texture().get_image()
			if mask==null or mask.is_empty():
				viewport.free()
				return {}
			mask.convert(Image.FORMAT_RGBA8)
			if diagnostics and mask.save_png(output.path_join("hair-mask-%02d.png"%view.index))!=OK:
				viewport.free()
				return {}
			img = resolve_occluded_matte(img,mask)
			if img==null:
				viewport.free()
				return {}
		if diagnostics and img.save_png(output.path_join("hair-view-%02d.png"%view.index))!=OK:
			viewport.free()
			return {}
		images.append(img)
	viewport.free()
	var result: Dictionary = compose_atlas(images,plan)
	if result.is_empty():
		printerr("Invalid transparent alpha or cropped/empty capture")
		return {}
	return result

static func _vector(value: Vector3) -> Array:
	return [value.x,value.y,value.z]

static func _manifest(plan: Dictionary, result: Dictionary, source: Dictionary, token: int, stats: Dictionary, args: PackedStringArray, occluded: bool, signature: String) -> Dictionary:
	var ids: Array = source.curves.keys()
	ids.sort()
	var rows: Array[Dictionary] = []
	for view: Dictionary in plan.views:
		var basis: Basis = view.basis
		var rect: Rect2i = view.rect
		rows.append({"index":view.index,"direction":_vector(view.direction),"right":_vector(basis.x),"up":_vector(basis.y),
			"rect":[rect.position.x,rect.position.y,rect.size.x,rect.size.y],"alpha":result.views[view.index]})
	var report: Dictionary = {"manifest_version":MANIFEST_VERSION,"source_signature":signature,"source_token":token,"source_ids":ids,"source_count":ids.size(),
		"radius_m":source.radius,"visual_scale":source.visual_scale,"source_points":stats.get("ribbon_source_points",0),
		"center":_vector(plan.center),"diameter_m":plan.diameter_m,"camera_distance_m":plan.camera_distance_m,
		"tile_size":plan.tile_size,"atlas_size":[plan.atlas_size.x,plan.atlas_size.y],"raw_bytes":result.raw_bytes,
		"views":rows,"args":Array(args),"renderer":RenderingServer.get_current_rendering_method(),
		"adapter":RenderingServer.get_video_adapter_name(),"body_occlusion":occluded,
		"alpha_contract":"black matte plus white coverage mask; display-linear straight alpha (approximate)" if occluded else "native transparent SubViewport RGBA8 readback; edge RGB association not yet calibrated",
		"scope":"fixed-light orthographic rest impostor with baked body occlusion; no exact depth, relighting, animation or runtime blending" if occluded else "fixed-light hair-only orthographic rest impostor; no body occlusion, depth, relighting, animation or runtime blending"}
	return report

## Commit the manifest last. It points at a content-addressed PNG, so a
## failed/interrupted publication cannot pair an old manifest with new pixels.
## Single writer per directory; an old content-addressed image can remain if
## interrupted. CLI keeps its historical fixed PNG as a diagnostic alias.
static func publish_atlas(directory: String, atlas: Image, report: Dictionary, legacy_alias: bool = false) -> bool:
	var output: String = _output_path(directory)
	if output.is_empty() or atlas==null or atlas.is_empty() or atlas.get_format()!=Image.FORMAT_RGBA8 or atlas.get_width()>2064 or atlas.get_height()>2064 or report.get("manifest_version")!=MANIFEST_VERSION or not _is_sha256(report.get("source_signature")) or DirAccess.make_dir_recursive_absolute(output)!=OK:
		return false
	var png: PackedByteArray = atlas.save_png_to_buffer()
	if png.is_empty():
		return false
	var hash: String = _sha256(png)
	var name: String = "hair-impostor-"+hash+".png"
	var target: String = output.path_join(name)
	var manifest_path: String = output.path_join("hair-impostor-manifest.json")
	var old_name: String = ""
	if FileAccess.file_exists(manifest_path):
		var old: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
		if old is Dictionary:
			old_name = str(old.get("atlas_file",""))
	var staged: Dictionary = report.duplicate()
	staged.atlas_file = name
	staged.atlas_sha256 = hash
	if not _atomic_bytes(target,png):
		return false
	if legacy_alias and not _atomic_bytes(output.path_join("hair-impostor-atlas.png"),png):
		return false
	if not _atomic_bytes(manifest_path,JSON.stringify(staged,"\t").to_utf8_buffer()):
		return false
	report.merge(staged,true)
	# Only clean up a previous image with our exact managed filename.
	if old_name!=name and old_name.begins_with("hair-impostor-") and old_name.ends_with(".png") and _is_sha256(old_name.trim_prefix("hair-impostor-").trim_suffix(".png")):
		DirAccess.remove_absolute(output.path_join(old_name))
	return true

static func _atomic_bytes(path: String, bytes: PackedByteArray) -> bool:
	var temporary: String = path+".tmp-"+str(Time.get_ticks_usec())
	var file := FileAccess.open(temporary,FileAccess.WRITE)
	if file==null:
		return false
	file.store_buffer(bytes)
	file.flush()
	var ok: bool = file.get_error()==OK
	file.close()
	if ok:
		ok = DirAccess.rename_absolute(temporary,path)==OK
	if not ok:
		DirAccess.remove_absolute(temporary)
	return ok

static func _sha256(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish().hex_encode()

static func _is_sha256(value: Variant) -> bool:
	if not value is String or value.length()!=64:
		return false
	for c: String in value:
		if not c in "0123456789abcdef":
			return false
	return true
