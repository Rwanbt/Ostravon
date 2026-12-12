extends "res://tests/human_groom_gpu_ribbon_studio_probe.gd"
const Playback = preload("res://tools/human/groom/hair_impostor_playback.gd")

func _compare_cached_lods(before: Dictionary, token: int) -> void:
	var backend = lab.backend
	var source: Dictionary = backend._scalp_preview.source_data(token)
	var full: Node3D = backend._ribbon_node
	var bounds: AABB = backend._ribbon_metrics.bounds
	var directory: String = ProjectSettings.globalize_path("res://../../build/human/groom-backend-audit/hair-impostor-4c")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--atlas="):
			directory = arg.trim_prefix("--atlas=")
	var proxy = Playback.build(directory)
	if not expect(is_instance_valid(proxy),"Actual captured atlas loaded"):
		quit(1)
		return
	var ids: Array = source.curves.keys()
	ids.sort()
	if not expect(PackedInt32Array(ids)==proxy.source_ids and is_equal_approx(source.radius,proxy.source_radius_m) and is_equal_approx(source.visual_scale,proxy.source_visual_scale) and bounds.get_center().distance_to(proxy.hair_center)<0.00001,"Matched fixture IDs, radius and bounds"):
		proxy.free()
		quit(1)
		return
	backend.fiber_node.add_child(proxy)
	proxy.hide()
	var target: Vector3 = lab.preview.target
	var rows: Array[Dictionary] = []
	v.scaling_3d_scale = 1.0
	RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(),true)
	for distance: float in [0.95,2.1]:
		lab.preview.frame(target,distance,true)
		lab.preview.camera.force_update_transform()
		var px: float = Lod.projected_diameter_px(bounds,backend.body.global_transform,lab.preview.camera)
		var timings: Dictionary = {}
		for view_name: String in ["Front","Left","Back","Top"]:
			lab.preview.view(view_name)
			lab.preview.camera.force_update_transform()
			var view: int = proxy.update_view(backend.body.to_local(lab.preview.camera.global_position)-proxy.hair_center)
			expect(view>=0,"View atlas selected")
			var stem: String = "%d-%s-"%[roundi(distance*100),view_name.to_lower()]
			for condition: String in ["bare","reference","flat","proxy"]:
				full.visible = condition=="reference"
				proxy.visible = condition in ["flat","proxy"]
				proxy.set_depth_proxy_enabled(condition=="proxy")
				await _image_for(stem+condition)
		for condition: String in ["reference","proxy"]:
			full.visible = condition=="reference"
			proxy.visible = condition=="proxy"
			proxy.set_depth_proxy_enabled(true)
			lab.preview.view("Front")
			var rid: RID = v.get_viewport_rid()
			for i: int in 16:
				await _frame()
			var gpu: Array[float] = []
			var cpu: Array[float] = []
			var switches: int = 0
			for i: int in 60:
				lab.preview.yaw = deg_to_rad(90.0*sin(TAU*float(i)/60.0))
				lab.preview._update_camera()
				lab.preview.camera.force_update_transform()
				var previous: int = proxy.active_view
				proxy.update_view(backend.body.to_local(lab.preview.camera.global_position)-proxy.hair_center)
				switches += int(previous!=proxy.active_view)
				await _frame()
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
				cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
			timings[condition] = {"gpu_ms":_summary(gpu),"cpu_ms":_summary(cpu),"view_switches":switches,"primitives":v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)}
		rows.append({"distance_m":distance,"projected_bounds_px":px,"timings":timings})
	proxy.free()
	full.show()
	expect(backend._ribbon_source_token==token and backend._ribbon_node==full and lab.identity.groom.to_dictionary()==before,"Source and original renderer unchanged")
	var file := FileAccess.open(output.path_join("impostor-playback-review.json"),FileAccess.WRITE)
	if file==null:
		failures += 1
	else:
		file.store_string(JSON.stringify({"rows":rows,"sources":source.curves.size(),"checks":checks,"failures":failures,"adapter":RenderingServer.get_video_adapter_name(),"size":[SIZE.x,SIZE.y],"scope":"Fixed-light nearest-view quad, estimated ellipsoid depth proxy; no exact depth or view interpolation."},"\t"))
		file.close()
	print("Hair impostor playback GPU: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
