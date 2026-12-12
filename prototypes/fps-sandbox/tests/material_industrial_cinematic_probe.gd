extends SceneTree
const WALK=preload("res://labs/material_lab/industrial_playable.tscn")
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

func walk(target:Vector2,limit:int=260)->bool:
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
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/industrial-playable-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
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
	if not scene.ready_ok:
		fail("Local playable scene failed")
		return
	player=scene.player
	if scene.art_enabled: scene.set_art_state(false)
	scene.controls.set_capture(false)
	scene.controls.set_physics_process(false)
	scene.controls.set_process_unhandled_input(false)
	var input:=player.get_node("GunplayWeapon/Input")
	input.set_physics_process(false)
	input.set_process_unhandled_input(false)
	await physics(45)
	if not player.is_on_floor() or root.get_camera_3d()!=player.first_person_camera:
		fail("Real FPS camera or floor missing")
		return
	if not scene.set_art_state(true):
		fail("Art baseline unavailable")
		return
	scene.hud.hide()
	scene._notice.hide()
	var collider:Node=scene.stage.get_node("PlayableCollision")
	var exposure_rows:Array[Dictionary]=[]
	var before:=player.position
	if not await capture("reference"):
		fail("Reference capture failed")
		return
	for profile in range(3):
		if not scene.set_cinematic_state(profile,0.0):
			fail("Profile selection failed")
			return
		await physics(90)
		if not await capture("outside_%d"%profile):
			fail("Exterior capture failed")
			return
		exposure_rows.append({"label":"outside_%d"%profile,"state":scene.cinematic.state()})
	if not before.is_equal_approx(player.position):
		fail("Stationary camera moved")
		return
	if not scene.set_cinematic_state(1,2.5):
		fail("Transition rejected")
		return
	for i in 5:
		await physics(30)
		exposure_rows.append({"label":"transition_%d"%i,"state":scene.cinematic.state()})
	if absf(float(scene.cinematic.state().profile.sun_energy)-0.65)>0.015:
		await physics(60)
	if absf(float(scene.cinematic.state().profile.sun_energy)-0.65)>0.015:
		fail("Transition did not finish")
		return
	for target:Vector2 in [Vector2(0,2.4),Vector2(0,0.65),Vector2(1.7,0.4)]:
		if not await walk(target):
			fail("Route failed")
			return
	player.set_network_intent(Vector2.ZERO,0.0,0.0,false,false,false)
	await physics(120)
	exposure_rows.append({"label":"inside","state":scene.cinematic.state()})
	if float(scene.cinematic.state().zone.exposure_ev)<0.40:
		fail("Interior exposure not reached")
		return
	if not await capture("inside_overcast") or not scene.set_cinematic_state(-1) or not await capture("inside_reference"):
		fail("Interior capture failed")
		return
	if not scene.set_cinematic_state(2,0.0):
		fail("Dusk profile failed")
		return
	await physics(90)
	if not await capture("inside_dusk"):
		fail("Dusk capture failed")
		return
	if not await walk(Vector2(1.7,0.7)) or not await walk(Vector2(0,0.7)) or not await walk(Vector2(0,4.0)):
		fail("Return route failed")
		return
	await physics(240)
	exposure_rows.append({"label":"returned_outside","state":scene.cinematic.state()})
	var restored:bool=scene.set_cinematic_state(-1) and not scene.cinematic.active
	if not restored or collider!=scene.stage.get_node("PlayableCollision") or float(exposure_rows[-1]["state"]["zone"]["exposure_ev"])>0.02:
		fail("Restore/zone exit failed")
		return
	var f:=FileAccess.open(out.path_join("report.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"completed":true,"physics_ticks":ticks,"physics_hz":Engine.physics_ticks_per_second,
		"collision":scene.collision_report,"restored":restored,"routes":routes,"captures":captures,"exposure_samples":exposure_rows,
		"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),
		"qualification":"Real FPS scene, three original cinematic presets with spatial exposure transition; not physical photometry or final art."},"\t"))
	f.close()
	print("INDUSTRIAL PLAYABLE PASS ",ticks," ticks ",routes.size()," routes")
	scene.set_art_state(false)
	scene.queue_free()
	await process_frame
	quit(0)
