extends SceneTree
const WALK=preload("res://labs/material_lab/cinematic_landscape_playable.tscn")
var scene:Node3D
var player:FpsController
var out:String
var ticks:=0
var routes:Array[Dictionary]=[]
var captures:Array[Dictionary]=[]

func _initialize()->void:
	_run.call_deferred()

func fail(reason:String)->void:
	push_error(reason)
	quit(1)

func physics(n:int)->void:
	for i in n:
		await physics_frame

func capture(label:String)->bool:
	for i in 60:
		await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	var file:=label+".png"
	if im==null or im.is_empty() or im.save_png(out.path_join(file))!=OK:
		return false
	captures.append({"file":file,"sha256":FileAccess.get_sha256(out.path_join(file)),"position":str(player.position),"resolution":[im.get_width(),im.get_height()]})
	return true

func walk(target:Vector2,limit:int=650)->bool:
	var start:=player.position
	var reached:=false
	for i in limit:
		var delta:=target-Vector2(player.position.x,player.position.z)
		if delta.length()<0.20:
			reached=true
			break
		player.set_network_intent(Vector2.UP,atan2(-delta.x,-delta.y),0.0,false,false,false)
		await physics_frame
		ticks+=1
	player.set_move_intent(Vector2.ZERO,false,false)
	await physics(12)
	routes.append({"target":[target.x,target.y],"start":str(start),"end":str(player.position),"reached":reached,"on_floor":player.is_on_floor()})
	return reached and player.is_on_floor()

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/cinematic-cloud-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
		fail("Expected fresh real-render output")
		return
	out=args[0]
	if DirAccess.dir_exists_absolute(out) or DirAccess.make_dir_absolute(out)!=OK:
		fail("Fresh output required")
		return
	root.size=Vector2i(1280,720)
	Engine.max_fps=60
	scene=WALK.instantiate()
	scene.native_cloud_shadows=false
	root.add_child(scene)
	if not scene.landscape_ready:
		fail("Landscape scene failed")
		return
	player=scene.player
	# Window focus loss must not contaminate an automated render capture.
	# The normal playable scene retains its PauseMenu.
	for child in scene.get_children():
		if child is PauseMenu:
			child.free()
	paused=false
	scene.controls.set_capture(false)
	scene.controls.set_physics_process(false)
	scene.controls.set_process_unhandled_input(false)
	var input:=player.get_node("GunplayWeapon/Input")
	input.set_physics_process(false)
	input.set_process_unhandled_input(false)
	scene.hud.hide()
	scene._notice.hide()
	await physics(45)
	if not player.is_on_floor() or root.get_camera_3d()!=player.first_person_camera:
		fail("Real FPS camera or terrain floor missing")
		return
	player.set_network_intent(Vector2.ZERO,0.12,0.16,false,false,false)
	var clouds=scene.cinematic.clouds
	clouds.animation_enabled=false
	if not scene.set_clouds_enabled(false) or not await capture("reference"):
		fail("Reference capture failed")
		return
	if not scene.set_clouds_enabled(true):
		fail("Clouds unavailable")
		return
	clouds.set_time(0.0)
	var profile_states:Array[Dictionary]=[]
	for profile in range(3):
		if not scene.set_cinematic_state(profile,0.0):
			fail("Profile selection failed")
			return
		await physics(45)
		if not await capture("cloud_profile_%d"%profile):
			fail("Cloud profile capture failed")
			return
		profile_states.append(clouds.state())
	if not scene.set_cinematic_state(0,0.0):
		fail("Clear unavailable")
		return
	# Select a reproducible density maximum at the foreground receiver.
	var receiver:=Vector3(-16.0,0.0,-5.0)
	var best:=0.0
	var best_time:=0.0
	for i in 121:
		clouds.set_time(float(i)*15.0)
		var d:float=clouds.projected_density(receiver)
		if d>best:
			best=d
			best_time=float(i)*15.0
	clouds.set_time(best_time)
	clouds.set_shadows(false)
	player.set_network_intent(Vector2.ZERO,0.12,-0.10,false,false,false)
	await physics(45)
	if not await capture("shadow_off"):
		fail("Shadow off failed")
		return
	clouds.set_shadows(true)
	await physics(45)
	if not await capture("shadow_on"):
		fail("Shadow on failed")
		return
	clouds.set_shadows(false)
	await physics(45)
	if not await capture("shadow_return"):
		fail("Shadow return failed")
		return
	clouds.set_shadows(true)
	clouds.set_time(best_time+40.0)
	await physics(45)
	if not await capture("wind_40s"):
		fail("Wind capture failed")
		return
	var perf:Array[Dictionary]=[]
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	Engine.max_fps=0
	for enabled in [false,true]:
		scene.set_clouds_enabled(enabled)
		if enabled:
			clouds.animation_enabled=true
			clouds.set_time(best_time)
		for frame in 90:
			await RenderingServer.frame_post_draw
		var samples:Array[float]=[]
		for i in 240:
			player.set_network_intent(Vector2.ZERO,0.12+0.22*sin(float(i)*TAU/239.0),0.16,false,false,false)
			await RenderingServer.frame_post_draw
			var value:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			if is_finite(value) and value>0: samples.append(value)
		samples.sort()
		if samples.size()<220:
			fail("GPU timing unavailable")
			return
		perf.append({"clouds":enabled,"count":samples.size(),"p50_ms":samples[ceili(samples.size()*0.5)-1],"p95_ms":samples[ceili(samples.size()*0.95)-1],"p99_ms":samples[ceili(samples.size()*0.99)-1]})
	Engine.max_fps=60
	scene.set_clouds_enabled(true)
	for target:Vector2 in [Vector2(-22,0),Vector2(-25,-20),Vector2(-18,10)]:
		if not await walk(target):
			fail("Terrain route failed: "+str(player.position))
			return
	player.set_network_intent(Vector2.ZERO,-0.75,0.04,false,false,false)
	if not await capture("outpost"):
		fail("Outpost capture failed")
		return
	var terrain_report:Dictionary={"extent_m":scene.terrain.get_meta("extent_m"),"near_collision_extent_m":scene.terrain.get_meta("near_collision_extent_m"),"triangle_count":scene.terrain.get_meta("triangle_count"),"rock_count":scene.details.get_meta("rock_count"),"grass_count":scene.details.get_meta("grass_count")}
	var restored:bool=scene.set_cinematic_state(-1) and not scene.cinematic.active
	if not restored:
		fail("Lighting restoration failed")
		return
	var f:=FileAccess.open(out.path_join("report.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"completed":true,"physics_ticks":ticks,"physics_hz":Engine.physics_ticks_per_second,
		"terrain":terrain_report,"restored":restored,"profile_states":profile_states,"shadow_test":{"receiver":str(receiver),"density":best,"time_seconds":best_time},"routes":routes,"captures":captures,"gpu_rotation_benchmark":perf,
		"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),
		"qualification":"Real FPS outdoor cloud review with shared density, native shadow toggle and wind advection. Rotation benchmark is not whole-game performance."},"\t"))
	f.close()
	print("CINEMATIC CLOUD PASS ",ticks," ticks ",routes.size()," routes")
	scene.set_art_state(false)
	scene.queue_free()
	await process_frame
	quit(0)
