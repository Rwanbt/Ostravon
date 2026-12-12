extends "res://tests/human_groom_gpu_ribbon_studio_probe.gd"
## Run with --lod-cache-comparison; reuse the direct GPU fixture and exact
## source publication. No dynamics, no source changes, no gameplay settings.
func _hold(frames: int) -> void:
	for i: int in frames:
		await _frame()

func _compare_cached_lods(before: Dictionary, token: int) -> void:
	var backend = lab.backend
	var camera: Camera3D = lab.preview.camera
	var target: Vector3 = lab.preview.target
	var source_node: Node3D = backend._ribbon_node
	var stats: Dictionary = backend.fiber_stats.duplicate(true)
	var cases: Array[Dictionary] = []
	for filter: int in [0,2,3]:
		lab.fiber_filter_menu.select(filter)
		lab.fiber_filter_menu.item_selected.emit(filter)
		lab.preview.frame(target,0.43,false)
		lab.preview.view("Front")
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 0.34
		camera.keep_aspect = Camera3D.KEEP_HEIGHT
		camera.h_offset = 0.0
		camera.force_update_transform()
		var p0: Vector2 = camera.unproject_position(target)
		camera.h_offset = 0.25*camera.size/float(SIZE.y)
		camera.force_update_transform()
		var shift: float = camera.unproject_position(target).x-p0.x
		expect(absf(absf(shift)-0.25)<0.002,"Calibrated quarter-pixel shift")
		camera.h_offset = 0.0
		await _hold(32)
		var stem: String = "filter-%d"%filter
		var files: Array[String] = []
		for i: int in 16:
			camera.h_offset = float(i)*0.25*camera.size/float(SIZE.y)
			await _frame()
			var file: String = "%s-pan-%02d.png"%[stem,i]
			var img: Image = v.get_texture().get_image()
			expect(img.get_size()==SIZE and img.save_png(output.path_join(file))==OK,"Pan capture "+file)
			files.append(file)
		var holds: Array[Dictionary] = []
		for n: int in [1,3,8,12]:
			await _hold(n)
			var total: int = n if holds.is_empty() else holds[-1].frames+n
			var file: String = "%s-hold-%02d.png"%[stem,total]
			expect(v.get_texture().get_image().save_png(output.path_join(file))==OK,"Hold capture "+file)
			holds.append({"frames":total,"file":file})
		camera.h_offset = 0.0
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		lab.preview.view("Front")
		RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(),true)
		var timing: Dictionary = await _time_render(true)
		expect(timing.gpu_ms.p50>0.0 and backend._ribbon_node==source_node and backend._ribbon_source_token==token and backend.fiber_stats==stats and lab.identity.groom.to_dictionary()==before,"Unchanged source and valid GPU timing")
		cases.append({"id":stem,"filter":filter,"scale":v.scaling_3d_scale,"taa":v.use_taa,"msaa_enum":v.msaa_3d,"roi":[326,105,146,52],"shift_px":shift,"pan_files":files,"holds":holds,"timing":timing})
		print("RIBBON TEMPORAL ",JSON.stringify(cases[-1]))
	var file := FileAccess.open(output.path_join("temporal-review.json"),FileAccess.WRITE)
	if file==null:
		failures += 1
	else:
		file.store_string(JSON.stringify({"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"output":[SIZE.x,SIZE.y],"stats":stats,"cases":cases,"checks":checks,"failures":failures},"\t"))
		file.close()
	print("Human groom ribbon temporal: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
