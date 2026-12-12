extends "res://tests/human_groom_gpu_ribbon_studio_probe.gd"
## Matched A/B of deterministic LOD selections. Same shader, retained radii,
## source and camera. Candidate stays outside production/cache publication.
const Candidate = preload("res://systems/character/groom/rendering/scalp_gpu_coverage_lod.gd")
const Ribbon = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_preview.gd")

func _compare_cached_lods(before: Dictionary, token: int) -> void:
	var backend = lab.backend
	var source: Dictionary = backend._scalp_preview.source_data(token)
	var full: Node3D = backend._ribbon_node
	var bounds: AABB = backend._ribbon_metrics.bounds
	var target: Vector3 = lab.preview.target
	var rows: Array[Dictionary] = []
	v.scaling_3d_scale = 1.0
	RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(),true)
	for level: int in [1,2]:
		var old: Dictionary = Lod.select(source,level)
		var selected: Dictionary = Candidate.select(source,level)
		if not expect(not old.is_empty() and not selected.is_empty() and old.fibers==selected.fibers,"Exact matched density budget"):
			quit(1)
			return
		var valid: bool = true
		for id: int in selected.curves:
			valid = valid and source.curves.has(id) and source.width_scales.get(id,1.0)==selected.width_scales.get(id,1.0) and source.curves[id][0]==selected.curves[id][0] and source.curves[id][-1]==selected.curves[id][-1]
		expect(valid,"Candidate identities, width, root and tip retained")
		var old_render: Dictionary = Ribbon.build(old.curves,old.width_scales,source.radius,backend.advanced_hair_material,source.visual_scale,float(backend._volume_options.get("variation",0.5)),old.pin_fractions)
		var new_render: Dictionary = Ribbon.build(selected.curves,selected.width_scales,source.radius,backend.advanced_hair_material,source.visual_scale,float(backend._volume_options.get("variation",0.5)),selected.pin_fractions)
		if not expect(not old_render.is_empty() and not new_render.is_empty(),"Both candidates renderable"):
			quit(1)
			return
		var old_node: Node3D = old_render.node
		var new_node: Node3D = new_render.node
		old_node.hide()
		new_node.hide()
		backend.fiber_node.add_child(old_node)
		backend.fiber_node.add_child(new_node)
		var distance: float = 0.95 if level==1 else 2.1
		lab.preview.frame(target,distance,true)
		lab.preview.camera.force_update_transform()
		var px: float = Lod.projected_diameter_px(bounds,backend.body.global_transform,lab.preview.camera)
		for view_name: String in ["Front","Left","Back","Top"]:
			lab.preview.view(view_name)
			lab.preview.camera.force_update_transform()
			var stem: String = "%d-%s-"%[roundi(distance*100),view_name.to_lower()]
			for condition: String in ["bare","reference","reduced","candidate"]:
				full.visible = condition=="reference"
				old_node.visible = condition=="reduced"
				new_node.visible = condition=="candidate"
				await _image_for(stem+condition)
		var timings: Dictionary = {}
		for condition: String in ["reference","reduced","candidate"]:
			full.visible = condition=="reference"
			old_node.visible = condition=="reduced"
			new_node.visible = condition=="candidate"
			timings[condition] = await _time_render(true)
		var summary: Dictionary = {"distance_m":distance,"projected_bounds_px":px,"level":level,"timings":timings,"old_triangles":old_render.triangles,"candidate_triangles":new_render.triangles}
		for key: String in ["curves","parents","width_scales","pin_fractions","ids"]:
			old.erase(key)
			selected.erase(key)
		summary.old = old
		summary.candidate = selected
		rows.append(summary)
		print("COVERAGE LOD ",JSON.stringify(summary))
		old_node.free()
		new_node.free()
		full.show()
		expect(backend._ribbon_node==full and backend._ribbon_source_token==token and lab.identity.groom.to_dictionary()==before,"Reference and author unchanged")
	var file := FileAccess.open(output.path_join("coverage-lod-review.json"),FileAccess.WRITE)
	if file==null:
		failures += 1
	else:
		file.store_string(JSON.stringify({"rows":rows,"size":[SIZE.x,SIZE.y],"adapter":RenderingServer.get_video_adapter_name(),"checks":checks,"failures":failures},"\t"))
		file.close()
	print("Human groom coverage LOD: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
