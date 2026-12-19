extends "res://tests/cinematic_render_cost_probe.gd"
const Cached=preload("res://systems/lighting/cinematic_cloud_native_shadow_cached.gdshader")
var _candidate_native:RefCounted
var _specialized:ShaderMaterial
const Partition=preload("res://systems/lighting/cinematic_cloud_shadow_overlap.gd")
var _overlap:=false
var _clipped:Array[ArrayMesh]=[]
var _area_ratio:=1.0
var _build_ms:=0.0
func _configure(mode:String)->void:
	for i in _candidate_native._group.get_child_count():
		var node:MeshInstance3D=_candidate_native._group.get_child(i)
		node.material_override=_specialized if mode=="cached" and not _overlap else _candidate_native._material
		if _overlap: node.mesh=_clipped[i] if mode=="cached" else _candidate_native._mesh

func _candidate()->ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=Cached
	for uniform in Cached.get_shader_uniform_list():
		mat.set_shader_parameter(uniform.name,_candidate_native._material.get_shader_parameter(uniform.name))
	return mat

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size() not in [1,2] or (args.size()==2 and args[1]!="overlap") or RegEx.create_from_string("^res://[.]godot/cloud-shadow-specialized-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		quit(1)
		return
	_overlap=args.size()==2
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
	_candidate_native=scene.cinematic.clouds.native_shadow
	_rid=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_rid,true)
	root.scaling_3d_scale=1.5
	var rows:Array[Dictionary]=[]
	for shape in ([2,4] if _overlap else [2,3,4]):
		for coverage in [0.43,0.73]:
			data.cloud_shape=shape
			data.cloud_coverage=coverage
			data.soft_shadows=false
			check(c.apply(data,true),"Apply cloud model")
			for i in 45:
				scene.cinematic.tick(1.0/60.0,camera.global_position)
				await RenderingServer.frame_post_draw
			check(_candidate_native.state().cached_projection and not scene.cinematic.clouds.projection.state().pending,"Published projection available")
			var below:=true
			for node in _candidate_native._group.get_children(): below=below and node.global_position.y<float(_candidate_native._material.get_shader_parameter("cloud_base_m"))
			check(below,"All casters below cloud base")
			_specialized=_candidate()
			if _overlap:
				var solar:Vector3=_candidate_native._material.get_shader_parameter("cloud_projection_sun")
				check(solar.is_equal_approx(_candidate_native._sun_direction),"Published sun matches current shadow rays")
				var positions:Array[Vector3]=[]
				for node in _candidate_native._group.get_children(): positions.append(node.global_position)
				var t0:=Time.get_ticks_usec()
				var partition:=Partition.partition(positions,32.0,solar)
				check(partition.size()==positions.size(),"Valid overlap partition")
				if partition.size()!=positions.size():
					quit(1)
					return
				_clipped.clear()
				var area:=0.0
				for pieces in partition:
					for rect:Rect2 in pieces: area+=rect.get_area()
					_clipped.append(Partition.mesh_for(pieces))
				_area_ratio=area/(positions.size()*1024.0)
				_build_ms=float(Time.get_ticks_usec()-t0)/1000.0
				check(_area_ratio<0.9,"Reduced caster footprint")
			var before:=await _measure("reference")
			var im:=root.get_texture().get_image()
			var off:=await _measure("cached")
			var alt:=root.get_texture().get_image()
			var after:=await _measure("reference")
			var restored:=root.get_texture().get_image()
			var delta:=difference(im,alt)
			var restore:=difference(im,restored)
			check(delta<0.005 and restore<0.005,"Matched cloud mask and restoration")
			var bracket:=Stats.bracket(before.gpu.p50_ms,off.gpu.p50_ms,after.gpu.p50_ms)
			var label:="shape%d_cov%d"%[shape,roundi(coverage*100)]
			im.save_png(output.path_join(label+"_reference.png"))
			alt.save_png(output.path_join(label+"_cached.png"))
			rows.append({"shape":shape,"coverage":coverage,"before":before,"candidate":off,"after":after,"bracket":bracket,"changed_fraction":delta,"restored_fraction":restore,"area_ratio":_area_ratio,"build_ms":_build_ms})
			print("CACHE SPECIALIZATION ",label," ",bracket," changed=",delta)
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"candidate":"overlap" if _overlap else "cached_shader","rows":rows},"\t"))
	report.close()
	print("CLOUD SHADOW SPECIALIZATION: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
