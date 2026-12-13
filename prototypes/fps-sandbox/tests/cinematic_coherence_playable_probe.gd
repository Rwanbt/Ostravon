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
	for i in 32:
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
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/cinematic-coherence-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
		fail("Expected fresh real-render output")
		return
	out=args[0]
	if DirAccess.dir_exists_absolute(out) or DirAccess.make_dir_absolute(out)!=OK:
		fail("Fresh output required")
		return
	root.size=Vector2i(1280,720)
	Engine.max_fps=60
	scene=WALK.instantiate()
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
	if not scene.set_cinematic_state(0,0.0):
		fail("Cinematic profile unavailable")
		return
	var clouds=scene.cinematic.clouds
	clouds.animation_enabled=false
	clouds.set_time(0.0)
	var camera:=player.first_person_camera
	var reference_env:Environment=scene.cinematic._env
	var reference_sky:Sky=reference_env.sky
	var terrain_mesh:MeshInstance3D=scene.terrain.get_node("Landscape")
	var native_material:=terrain_mesh.material_override
	if not clouds.native_shadow.state().active or native_material.shader!=preload("res://systems/materials/terrain/terrain_textured.gdshader"):
		fail("Native terrain shader missing")
		return
	var perf:Array[Dictionary]=[]
	var shadow_rows:Array[Dictionary]=[]
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	# Compare the same native receivers in exterior and under the outpost.
	for view in range(2):
		if view==1:
			for target:Vector2 in [Vector2(-13,10),Vector2(0,5.5),Vector2(0,2.4),Vector2(0,0.65)]:
				if not await walk(target):
					fail("Outpost route failed")
					return
			player.set_network_intent(Vector2.ZERO,-0.75,0.02,false,false,false)
		else:
			player.set_network_intent(Vector2.ZERO,0.12,-0.10,false,false,false)
		await physics(90)
		var receiver:=Vector3(-16,0,-8) if view==0 else Vector3(3,1,-1)
		var best:float=-1.0
		var best_time:=0.0
		for i in 121:
			clouds.set_time(float(i)*15.0)
			var value:float=clouds.projected_density(receiver)
			if value>best:
				best=value
				best_time=float(i)*15.0
		clouds.set_time(best_time)
		for state in [0,1,2]:
			clouds.set_shadows(state==1)
			await physics(30)
			if not await capture("shadow_%d_%d"%[view,state]):
				fail("Shadow capture failed")
				return
		shadow_rows.append({"view":view,"density":best,"time":best_time,"native":clouds.native_shadow.state()})
		clouds.set_shadows(true)
		# SSIL and SSR in isolation, unchanged sky and material.
		for mode in [0,4,5,0]:
			if not scene.set_indirect_mode(mode):
				fail("Indirect mode failed")
				return
			Engine.max_fps=0
			for i in 60:
				await RenderingServer.frame_post_draw
			var samples:Array[float]=[]
			for i in 120:
				await RenderingServer.frame_post_draw
				var v:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
				if is_finite(v) and v>0: samples.append(v)
			samples.sort()
			if samples.size()<110 or scene.cinematic._env!=reference_env or reference_env.sky!=reference_sky or terrain_mesh.material_override!=native_material:
				fail("Timing or material identity failed")
				return
			var suffix:="return" if mode==0 and perf.size()%4==3 else str(mode)
			perf.append({"view":view,"mode":mode,"count":samples.size(),"p50_ms":samples[ceili(samples.size()*0.5)-1],"p95_ms":samples[ceili(samples.size()*0.95)-1],"p99_ms":samples[ceili(samples.size()*0.99)-1],"exposure":reference_env.tonemap_exposure,"ssr":reference_env.ssr_enabled,"ssil":reference_env.ssil_enabled})
			if not await capture("bounce_%d_%s"%[view,suffix]):
				fail("Indirect capture failed")
				return
			Engine.max_fps=60
	if not scene.set_indirect_mode(0):
		fail("Indirect restore failed")
		return
	var terrain_report:Dictionary={"extent_m":scene.terrain.get_meta("extent_m"),"near_collision_extent_m":scene.terrain.get_meta("near_collision_extent_m"),"triangle_count":scene.terrain.get_meta("triangle_count"),"rock_count":scene.details.get_meta("rock_count"),"grass_count":scene.details.get_meta("grass_count")}
	var restored:bool=scene.set_cinematic_state(-1) and not scene.cinematic.active
	if not restored:
		fail("Lighting restoration failed")
		return
	var f:=FileAccess.open(out.path_join("report.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"completed":true,"physics_ticks":ticks,"physics_hz":Engine.physics_ticks_per_second,
		"terrain":terrain_report,"restored":restored,"routes":routes,"captures":captures,"gpu_static_benchmark":perf,"shadow_cases":shadow_rows,
		"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),
		"qualification":"Actual FPS landscape and outpost, isolated SSR/SDFGI toggles, static GPU timing, not whole-game performance."},"\t"))
	f.close()
	print("CINEMATIC COHERENCE PASS ",ticks," ticks ",routes.size()," routes")
	scene.set_art_state(false)
	scene.queue_free()
	await process_frame
	quit(0)
