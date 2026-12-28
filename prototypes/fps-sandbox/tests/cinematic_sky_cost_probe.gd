extends "res://tests/cinematic_projection_playable_probe.gd"
## C8.7: decompose the animated cloud sky cost in the real landscape and
## qualify radiance-side variants (size, process mode). A/B/A per variant.
const THRESHOLD:=2.0/255.0
const FRAMES:=240
var clouds

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/sky-cost-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		fail("Fresh Forward+ output required")
		return
	out=args[0]
	if DirAccess.dir_exists_absolute(out) or DirAccess.make_dir_absolute(out)!=OK:
		fail("Fresh output required")
		return
	root.min_size=Vector2i(1280,720)
	root.size=Vector2i(1280,720)
	root.grab_focus()
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	scene=WALK.instantiate()
	root.add_child(scene)
	if not scene.landscape_ready:
		fail("Landscape unavailable")
		return
	player=scene.player
	for child in scene.get_children():
		if child is PauseMenu: child.free()
	scene.controls.set_capture(false)
	scene.controls.set_physics_process(false)
	scene.controls.set_process_unhandled_input(false)
	var input:=player.get_node("GunplayWeapon/Input")
	input.set_physics_process(false)
	input.set_process_unhandled_input(false)
	scene.hud.hide()
	scene._notice.hide()
	await physics(45)
	clouds=scene.cinematic.clouds
	if not player.is_on_floor() or not scene.set_cinematic_state(0,0.0):
		fail("Landscape state unavailable")
		return
	var report:={"device":RenderingServer.get_video_adapter_name(),"focused":root.has_focus(),"rows":[]}
	for mode in [0,4]:
		if not clouds.set_shape_mode(mode):
			fail("Shape mode unavailable")
			return
		for view in [{"name":"horizon","pitch":0.02},{"name":"sky","pitch":0.35}]:
			player.set_network_intent(Vector2.ZERO,0.12,view.pitch,false,false,false)
			await physics(40)
			var row:={"mode":mode,"view":view.name}
			row.decomposition=await _decomposition("m%d_%s"%[mode,view.name])
			if row.decomposition.is_empty(): return
			row.variants=[]
			for variant in [{"radiance":Sky.RADIANCE_SIZE_64},{"radiance":Sky.RADIANCE_SIZE_32},{"process":Sky.PROCESS_MODE_REALTIME},{"quarter":true}]:
				var v:=await _variant("m%d_%s"%[mode,view.name],variant)
				if v.is_empty(): return
				row.variants.append(v)
			report.rows.append(row)
	report.captures=captures
	var file:=FileAccess.open(out.path_join("report.json"),FileAccess.WRITE)
	if file==null:
		fail("Report failed")
		return
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print("SKY COST PASS ",report.rows.size()," rows")
	scene.queue_free()
	await process_frame
	quit(0)

func _gpu()->Dictionary:
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	for i in 30: await RenderingServer.frame_post_draw
	var samples:Array[float]=[]
	for i in FRAMES:
		await RenderingServer.frame_post_draw
		var ms:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
		if is_finite(ms) and ms>0.0: samples.append(ms)
	samples.sort()
	if samples.size()<FRAMES*0.9: return {}
	return {"count":samples.size(),"p50_ms":samples[ceili(samples.size()*0.5)-1],"p95_ms":samples[ceili(samples.size()*0.95)-1],"p99_ms":samples[ceili(samples.size()*0.99)-1]}

func _shot(label:String)->Image:
	if not await capture(label): return null
	return root.get_texture().get_image()

func difference(a:Image,b:Image)->float:
	if a==null or b==null or a.get_size()!=b.get_size(): return 1.0
	var changed:=0
	var total:=0
	for y in range(0,a.get_height(),4):
		for x in range(0,a.get_width(),4):
			var p:=a.get_pixel(x,y)
			var q:=b.get_pixel(x,y)
			total+=1
			if maxf(absf(p.r-q.r),maxf(absf(p.g-q.g),absf(p.b-q.b)))>THRESHOLD: changed+=1
	return float(changed)/float(total)

# Animated clouds re-render the radiance whenever the phase uniform changes
# (4 Hz). Frozen clouds keep the same half-resolution march but no rebake.
func _decomposition(label:String)->Dictionary:
	var states:={}
	clouds.animation_enabled=true
	states.animated=await _gpu()
	clouds.animation_enabled=false
	states.frozen=await _gpu()
	if not scene.set_clouds_enabled(false):
		fail("Clouds off failed")
		return {}
	await physics(10)
	states.physical=await _gpu()
	if not scene.set_clouds_enabled(true):
		fail("Clouds on failed")
		return {}
	await physics(10)
	clouds.animation_enabled=true
	states.animated_again=await _gpu()
	for k in states:
		if states[k].is_empty():
			fail("Timing failed "+label)
			return {}
	return states

func _variant(label:String,variant:Dictionary)->Dictionary:
	var sky:Sky=clouds._sky
	var material:ShaderMaterial=clouds._material
	var reference:Shader=material.shader
	var quarter:Shader=null
	if variant.get("quarter",false):
		# Visible clouds at quarter instead of half resolution, same march.
		quarter=Shader.new()
		quarter.code=reference.code.replace("use_half_res_pass","use_quarter_res_pass").replace("AT_HALF_RES_PASS","AT_QUARTER_RES_PASS").replace("HALF_RES_COLOR","QUARTER_RES_COLOR")
	var size:=sky.radiance_size
	var process:=sky.process_mode
	clouds.animation_enabled=false
	clouds.set_time(17.0)
	var states:Array[Dictionary]=[]
	var shots:Array[Image]=[]
	for apply in [false,true,false]:
		sky.radiance_size=variant.get("radiance",size) if apply else size
		sky.process_mode=variant.get("process",process) if apply else process
		if quarter!=null: material.shader=quarter if apply else reference
		clouds.animation_enabled=false
		clouds.set_time(17.0)
		var im:=await _shot("%s_%s_%d"%[label,str(variant).md5_text().left(6),states.size()])
		clouds.animation_enabled=true
		var t:=await _gpu()
		if im==null or t.is_empty():
			fail("Variant measurement failed")
			return {}
		shots.append(im)
		states.append(t)
	clouds.animation_enabled=true
	return {"variant":variant,"states":states,"changed":difference(shots[0],shots[1]),"restored":difference(shots[0],shots[2]),
		"gain_p50_ms":(states[0].p50_ms+states[2].p50_ms)*0.5-states[1].p50_ms,"drift_ms":absf(states[0].p50_ms-states[2].p50_ms)}
