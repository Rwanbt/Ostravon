extends "res://tests/human_groom_gpu_ribbon_studio_probe.gd"
## Real groom A/B. Compare actual opaque shadows at two illumination angles,
## keeping the visible source geometry, camera and material fixed per pair.
const ShadowProxy = preload("res://tools/human/groom/scalp_shadow_proxy.gd")

func _compare_cached_lods(before: Dictionary, token: int) -> void:
	var backend = lab.backend
	var source: Dictionary = backend._scalp_preview.source_data(token)
	var ribbon: Node3D = backend._ribbon_node
	backend.set_hair_occlusion(0.0)
	var started: int = Time.get_ticks_usec()
	var built: Dictionary = ShadowProxy.build(source.curves,source.width_scales,source.radius,4096,16,source.pin_fractions)
	if not expect(not built.is_empty(),"Physical shadow proxy generated"):
		quit(1)
		return
	var build_ms: float = (Time.get_ticks_usec()-started)/1000.0
	var proxy: MeshInstance3D = built.node
	proxy.hide()
	backend.fiber_node.add_child(proxy)
	v.scaling_3d_scale = 1.0
	RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(),true)
	var rows: Array[Dictionary] = []
	for lighting: int in [1,3]:
		lab.hair_lighting.apply(lighting,true)
		var conditions: Dictionary = {}
		for condition: String in ["off","direct","proxy","repeat"]:
			expect(backend.set_ribbon_shadows(condition=="direct"),"Opaque ribbon shadow toggle")
			proxy.visible = condition=="proxy"
			for view_name: String in ["Front","Left","Back"]:
				lab.preview.view(view_name)
				lab.preview.camera.force_update_transform()
				await _image_for("light-%d-%s-%s"%[lighting,view_name.to_lower(),condition])
			conditions[condition] = await _time_render(true)
		rows.append({"lighting":lighting,"timings":conditions})
	proxy.free()
	expect(lab.identity.groom.to_dictionary()==before and backend._ribbon_node==ribbon and backend._ribbon_source_token==token,"Original groom and renderer retained")
	var file := FileAccess.open(output.path_join("shadow-studio-review.json"),FileAccess.WRITE)
	if file==null:
		failures += 1
	else:
		file.store_string(JSON.stringify({"proxy":built.metrics,"proxy_build_ms":build_ms,"source_fibers":source.curves.size(),"rows":rows,"size":[SIZE.x,SIZE.y],"adapter":RenderingServer.get_video_adapter_name(),"checks":checks,"failures":failures,"scope":"opaque shadow pass, no density occlusion, static character, two lights and three views"},"\t"))
		file.close()
	print("Human groom ribbon studio shadows: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
