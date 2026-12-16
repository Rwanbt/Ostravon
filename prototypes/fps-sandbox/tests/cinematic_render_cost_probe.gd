extends "res://tests/cinematic_puddle_playable_probe.gd"
## Frozen, matched ablations of one actual laboratory scene. A marginal cost
## is not a GPU pass timestamp; interacting features are not additive.
const Stats=preload("res://tests/shader_weather_benchmark_stats.gd")
const Metrics=preload("res://labs/shader_light_weather_lab/memory_metrics.gd")
const Nvidia=preload("res://tests/shader_weather_nvidia_memory.gd")
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
const SAMPLES:=60
const WARMUP:=36
const MODES:=["sun_shadows","vegetation","rocks","sky_clouds","volumetric_fog","precipitation","terrain_material","ssr"]
var _scene:Node3D
var _terrain:MeshInstance3D
var _original:Material
var _simple:=StandardMaterial3D.new()
var _grass:Array[Node3D]=[]
var _rocks:Array[Node3D]=[]
var _particles:Array[Node3D]=[]
var _visibility:Dictionary={}
var _env:Environment
var _sky:ShaderMaterial
var _cloud_strength:float
var _shadow:bool
var _fog:bool
var _ssr:bool
var _rid:RID
var _shadow_modes:Dictionary={}
var _shadow_distance:float
var _cloud_casters:Node3D
var _cloud_casters_visible:bool
var _cost_native:RefCounted
var _projection:Texture2D
var _baked_sun:Vector3
var _cache_test:=false
var _cache_experiment:ShaderMaterial
const CACHED_VERTEX_EXPERIMENT=preload("res://tests/fixtures/cinematic_cloud_cached_vertex_experiment.gdshader")
const SHADOW_MODES:=["vegetation_shadows","rock_shadows","cloud_proxy_shadows","shadow_range_75","shadow_range_55"]

func _configure(mode:String)->void:
	_scene.sun.shadow_enabled=_shadow and mode!="sun_shadows"
	_env.volumetric_fog_enabled=_fog and mode!="volumetric_fog"
	_env.ssr_enabled=_ssr and mode!="ssr"
	_sky.set_shader_parameter("cloud_strength",0.0 if mode=="sky_clouds" else _cloud_strength)
	for node in _grass: node.visible=_visibility[node] and mode!="vegetation"
	for node in _rocks: node.visible=_visibility[node] and mode!="rocks"
	for node in _particles: node.visible=_visibility[node] and mode!="precipitation"
	_terrain.material_override=_simple if mode=="terrain_material" else _original
	for node in _grass: node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mode=="vegetation_shadows" else _shadow_modes[node]
	for node in _rocks: node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mode=="rock_shadows" else _shadow_modes[node]
	if is_instance_valid(_cloud_casters): _cloud_casters.visible=_cloud_casters_visible and mode!="cloud_proxy_shadows"
	_scene.sun.directional_shadow_max_distance=75.0 if mode=="shadow_range_75" else (55.0 if mode=="shadow_range_55" else _shadow_distance)
	if _cache_test:
		_cache_experiment.set_shader_parameter("cloud_cached_projection",mode!="live_projection")
		_cache_experiment.set_shader_parameter("cloud_projection",_projection)
		_cache_experiment.set_shader_parameter("cloud_projection_sun",_baked_sun)
		_cache_experiment.set_shader_parameter("cloud_cached_vertex_uv",mode=="cached_vertex")

func _measure(mode:String)->Dictionary:
	_configure(mode)
	await frames(WARMUP)
	var gpu:Array[float]=[]
	var cpu:Array[float]=[]
	var wall:Array[float]=[]
	var visible:Array[float]=[]
	var shadow:Array[float]=[]
	var draws:Array[float]=[]
	var unfocused:=0
	var last:=Time.get_ticks_usec()
	for i in SAMPLES:
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(_rid))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(_rid))
		wall.append(float(now-last)/1000.0)
		last=now
		visible.append(float(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)))
		shadow.append(float(root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)))
		draws.append(float(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)))
		unfocused+=int(not root.has_focus())
	visible.sort()
	shadow.sort()
	draws.sort()
	var g:=Stats.summarize(gpu,SAMPLES)
	var c:=Stats.summarize(cpu,SAMPLES)
	check(g.samples==SAMPLES and c.samples==SAMPLES,"Complete GPU/viewport CPU samples")
	return {"mode":mode,"gpu":g,"viewport_cpu":c,"wall":Stats.summarize(wall,SAMPLES),"visible_primitives_p50":visible[29],"shadow_primitives_p50":shadow[29],"draw_calls_p50":draws[29],"unfocused_frames":unfocused,"raw_gpu_ms":gpu,"engine_memory":Metrics.engine()}

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size() not in [1,2] or (args.size()==2 and args[1] not in ["shadows","cache"]) or RegEx.create_from_string("^res://[.]godot/render-cost-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		quit(1)
		return
	var shadow_only:=args.size()==2 and args[1]=="shadows"
	_cache_test=args.size()==2 and args[1]=="cache"
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		quit(1)
		return
	root.min_size=Vector2i(1280,720)
	root.size=Vector2i(1280,720)
	root.grab_focus()
	Engine.max_fps=60
	root.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
	root.scaling_3d_scale=1.0
	await frames(12)
	var empty:=Metrics.engine()
	var scene:=LAB.instantiate()
	root.add_child(scene)
	current_scene=scene
	_scene=scene
	if not scene.landscape_ready or scene.lab_controller.settings.is_empty():
		quit(1)
		return
	var c=scene.lab_controller
	var data:=Profile.defaults(1)
	data.cloud_shape=4
	data.cloud_steps=16
	data.cloud_animation=false
	data.cloud_time=17.0
	data.receiver=0
	data.local_fog=true
	data.indirect=1
	data.depth=true
	data.vegetation=true
	data.vegetation_animation=false
	data.vegetation_wind_response=0.0
	data.vegetation_senescence=0.35
	data.rain_visible=true
	data.rain_rate=0.8
	data.snow_visible=true
	data.snowfall=0.5
	data.splash_visible=true
	data.splash_animation=false
	data.rain_simulation=false
	data.weather_wetness=false
	data.wetness=0.8
	data.surface_wetness=0.8
	data.puddles=true
	data.ripples=true
	data.ripple_animation=false
	data.runoff=true
	data.runoff_animation=false
	data.cold_enabled=true
	data.cold_simulation=false
	data.snow_cover=0.25
	data.frost_cover=0.15
	# Keep actual terrain geometry identical in the material ablation.
	data.snow_relief=false
	check(c.apply(data,true),"Stress reference profile")
	c.set_organic_detail_lod(false)
	c.set_terrain_sparse_layers(false)
	scene.lab_panel.hide()
	scene.lab_panel.process_mode=Node.PROCESS_MODE_DISABLED
	scene.set_process(false)
	scene.player.process_mode=Node.PROCESS_MODE_DISABLED
	var camera:Camera3D=scene.player.first_person_camera
	var p:=Vector2(-20,15)
	camera.global_position=Vector3(p.x,Terrain.surface_height_at(p.x,p.y)+1.7,p.y)
	camera.look_at(camera.global_position+Vector3(0.45,-0.09,-1.0),Vector3.UP)
	camera.make_current()
	scene.cinematic.tick(20.0,camera.global_position)
	c.tick(0.0)
	c.vegetation_lod.update(camera.global_position,10000)
	# The optical bake completes asynchronously. Do not time a direct
	# fallback while claiming to measure the cached path.
	var clouds=scene.cinematic.clouds
	_cost_native=clouds.native_shadow
	for i in 120:
		if clouds.projection.state().ready and not clouds.projection.state().pending and _cost_native.state().cached_projection: break
		await RenderingServer.frame_post_draw
	check(clouds.projection.state().ready and not clouds.projection.state().pending and _cost_native.state().cached_projection,"Completed bake automatically published while director frozen")
	_projection=clouds.projection.texture()
	_baked_sun=clouds.projection.published_sun()
	if _projection==null or not _cost_native.state().cached_projection:
		quit(1)
		return
	check(_cost_native._material.get_shader_parameter("cloud_projection")==_projection and _cost_native._material.get_shader_parameter("cloud_projection_sun")==_baked_sun,"Native uses coherent published texture and sun")
	if _cache_test:
		# Retain the rejected vertex variant only in the comparison fixture.
		_cache_experiment=ShaderMaterial.new()
		_cache_experiment.shader=CACHED_VERTEX_EXPERIMENT
		for uniform in _cost_native._material.shader.get_shader_uniform_list():
			var value:Variant=_cost_native._material.get_shader_parameter(uniform.name)
			if value!=null: _cache_experiment.set_shader_parameter(uniform.name,value)
		for tile in _cost_native._group.get_children(): tile.material_override=_cache_experiment
	_terrain=c._terrain
	_original=_terrain.material_override
	_simple.albedo_color=Color(0.32,0.28,0.20)
	_simple.roughness=0.9
	_env=scene.cinematic._env
	_sky=scene.cinematic.clouds._material
	_cloud_strength=float(_sky.get_shader_parameter("cloud_strength"))
	_shadow=scene.sun.shadow_enabled
	_shadow_distance=scene.sun.directional_shadow_max_distance
	_cloud_casters=scene.cinematic.clouds.native_shadow._group
	_cloud_casters_visible=is_instance_valid(_cloud_casters) and _cloud_casters.visible
	_fog=_env.volumetric_fog_enabled
	_ssr=_env.ssr_enabled
	for node in scene.details.get_children():
		if node is MultiMeshInstance3D:
			if String(node.name).begins_with("Grass_"): _grass.append(node)
			elif String(node.name).begins_with("RockCluster"): _rocks.append(node)
	for batch in [c.rain,c.snow,c.splash]: _particles.append(batch._node)
	for node in _grass+_rocks+_particles: _visibility[node]=node.visible
	for node in _grass+_rocks: _shadow_modes[node]=node.cast_shadow
	if shadow_only: check(_cloud_casters_visible and _shadow_distance>=110.0,"Native cloud shadow proxies and reference range present")
	check(_shadow and _fog and _ssr and _cloud_strength>0.0 and not _grass.is_empty() and not _rocks.is_empty(),"All selected rendering features present")
	check(_particles.all(func(n:Node3D)->bool: return n.visible),"All three precipitation batches visible")
	_rid=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_rid,true)
	var rows:Array[Dictionary]=[]
	for scale in ([1.5] if shadow_only else [1.0,1.5,2.0]):
		root.scaling_3d_scale=scale
		_configure("reference")
		await frames(90)
		var size:=root.get_texture().get_image().get_size()
		check(size==Vector2i(1280,720) and is_equal_approx(root.scaling_3d_scale,scale),"Stable output size and 3D scale")
		var nominal:=Vector2i(Vector2(size)*scale)
		var ref:=await _measure("reference")
		var ref_image:=root.get_texture().get_image()
		check(ref_image.save_png(output.path_join("reference_%d.png"%nominal.y))==OK,"Reference capture")
		var comparisons:Array[Dictionary]=[]
		var order: Array = ["live_projection","cached_vertex","cloud_proxy_shadows"] if _cache_test else (SHADOW_MODES.duplicate() if shadow_only else MODES.duplicate())
		if scale==1.5 and not shadow_only: order.reverse()
		for mode in order:
			var off:=await _measure(mode)
			var visual:Dictionary={}
			if shadow_only or _cache_test:
				var ablated_image:=root.get_texture().get_image()
				check(ablated_image.save_png(output.path_join("%d_%s.png"%[nominal.y,mode]))==OK,"Shadow ablation capture")
				visual={"changed_fraction":difference(ref_image,ablated_image)}
				if mode=="cached_vertex": check(visual.changed_fraction<0.005,"Cached vertex UV preserves shadow image")
			var after:=await _measure("reference")
			var bracket:=Stats.bracket(ref.gpu.p50_ms,off.gpu.p50_ms,after.gpu.p50_ms)
			check(not bracket.is_empty(),"Valid paired measurement")
			if bracket.is_empty():
				quit(1)
				return
			var comparison:Dictionary={"mode":mode,"before":ref,"ablation":off,"after":after,"visual":visual}
			comparison.merge(bracket)
			comparisons.append(comparison)
			print("COST ",nominal," ",mode," GPU ",ref.gpu.p50_ms," / ",off.gpu.p50_ms," / ",after.gpu.p50_ms," marginal=",bracket.marginal_ms)
			ref=after
		var restored:=root.get_texture().get_image()
		var diff:=difference(ref_image,restored)
		check(diff<0.03,"Reference visually restored after ablations")
		check(_terrain.material_override==_original and scene.sun.shadow_enabled==_shadow and _env.volumetric_fog_enabled==_fog and _env.ssr_enabled==_ssr and _scene.sun.directional_shadow_max_distance==_shadow_distance and (_grass+_rocks).all(func(n:Node3D)->bool: return n.cast_shadow==_shadow_modes[n]),"Reference state restored")
		rows.append({"output_resolution":[size.x,size.y],"nominal_3d_resolution":[nominal.x,nominal.y],"scale":scale,"comparisons":comparisons,"restored_fraction":diff,"engine_memory":Metrics.engine(),"rss":Metrics.linux_rss(),"driver":Nvidia.sample()})
		var partial:=FileAccess.open(output.path_join("partial.json"),FileAccess.WRITE)
		if partial!=null:
			partial.store_string(JSON.stringify(rows,"\t"))
			partial.close()
	if _cache_test:
		for tile in _cost_native._group.get_children(): tile.material_override=_cost_native._material
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"samples_per_case":SAMPLES,"warmup_frames":WARMUP,"fps_cap":60,"reference_profile":data,"shadow_only":shadow_only,"cache_test":_cache_test,"projection_state":clouds.projection.state(),"native_cached":_cost_native.state().cached_projection,"reference_shadow_distance":_shadow_distance,"empty_memory":empty,"rows":rows},"\t"))
	report.close()
	print("RENDER COST: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
