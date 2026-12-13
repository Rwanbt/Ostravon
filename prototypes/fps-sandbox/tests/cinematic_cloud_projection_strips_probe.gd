extends SceneTree
const Bake=preload("res://systems/lighting/cinematic_cloud_projection.gd")
const Field=preload("res://systems/lighting/cinematic_cloud_field.gd")
const Volume=preload("res://systems/lighting/cinematic_cloud_volume.gd")

func _initialize()->void:
	_run.call_deferred()

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/cinematic-projection-strips-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		quit(1)
		return
	var out:String=args[0]
	if DirAccess.dir_exists_absolute(out) or DirAccess.make_dir_absolute(out)!=OK:
		quit(1)
		return
	var field:=ImageTexture.create_from_image(Field.generate(2026))
	var volume:=ImageTexture3D.new()
	if volume.create(Image.FORMAT_R8,Volume.SIZE,Volume.SIZE,Volume.SIZE,false,Volume.generate())!=OK:
		quit(1)
		return
	var bake:=Bake.new()
	if not bake.start(root,field,volume,1600.0,160.0,100.0):
		quit(1)
		return
	var sun:=Vector3(0.7,1.0,0.2).normalized()
	bake.set_strips(1)
	bake.update(sun,0.43)
	await _frames(8)
	bake.update(sun,0.73)
	await _frames(8)
	var reference:=bake.texture().get_image()
	var results:Array[Dictionary]=[]
	for strips in [2,4,8]:
		bake.update(sun,0.43)
		await _frames(12)
		if not bake.set_strips(strips):
			quit(1)
			return
		var previous:=bake.texture()
		bake.update(sun,0.73)
		var stable:=true
		for i in range(strips-1):
			await _frames(1)
			stable=stable and bake.texture()==previous and bake.state().pending and is_equal_approx(bake.state().published_coverage,0.43)
		await _frames(3)
		var image:=bake.texture().get_image()
		var max_error:=0.0
		var errors:=0
		for y in Bake.SIZE:
			for x in Bake.SIZE:
				var d:=absf(reference.get_pixel(x,y).r-image.get_pixel(x,y).r)
				max_error=maxf(max_error,d)
				errors+=int(d>0.001)
		var passed:bool=stable and not bake.state().pending and bake.texture()!=previous and is_equal_approx(bake.state().published_coverage,0.73) and errors==0
		results.append({"strips":strips,"max_error":max_error,"pixels_over_threshold":errors,"front_preserved":stable,"pass":passed})
		image.save_png(out.path_join("strips_%d.png"%strips))
		print(results[-1])
	# A coherent in-flight job must finish even when requests arrive every frame.
	bake.set_strips(4)
	var jobs:int=bake.state().jobs
	bake.update(sun,0.50)
	await _frames(1)
	bake.update(sun,0.55)
	await _frames(1)
	bake.update(sun,0.61)
	await _frames(1)
	bake.update(sun,0.67)
	await _frames(9)
	var final:Dictionary=bake.state()
	var queued:bool=not final.pending and final.jobs-jobs==2 and is_equal_approx(final.published_coverage,0.67)
	# Measure the actual projection subviewports, not the root scene viewport.
	# Consecutive jobs warm both buffers; timing queries refer to the renderer's
	# latest available measurements, not guaranteed single-frame timestamps.
	for viewport in bake._viewports:
		RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(),true)
	var timings:Array[Dictionary]=[]
	for strips in [1,2,4,8,1]:
		if not bake.set_strips(strips):
			quit(1)
			return
		var samples:Array[float]=[]
		for job in 24:
			var rid:RID=bake._viewports[bake._back].get_viewport_rid()
			bake.update(sun,0.73 if job%2==0 else 0.74)
			while bake.state().pending:
				await _frames(1)
				var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
				if job>=8 and is_finite(ms) and ms>0.0: samples.append(ms)
		if samples.size()<16*strips:
			timings.append({"strips":strips,"count":samples.size(),"expected":16*strips,"available":false})
			print("Projection subviewport timestamps unavailable: ",timings[-1])
			break
		samples.sort()
		timings.append({"strips":strips,"count":samples.size(),"available":true,"p50_ms":samples[ceili(samples.size()*0.5)-1],"p95_ms":samples[ceili(samples.size()*0.95)-1],"max_ms":samples[-1]})
		print(timings[-1])
	var report:=FileAccess.open(out.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"device":RenderingServer.get_video_adapter_name(),"cases":results,"queue_coalesced":queued,"final":final,"projection_timings":timings},"\t"))
	report.close()
	bake.stop()
	var passed:=queued
	for result in results: passed=passed and result.pass
	print("PROJECTION STRIPS ",passed," queue=",queued)
	quit(0 if passed else 1)

func _frames(count:int)->void:
	for i in count: await RenderingServer.frame_post_draw
