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
	for i in 32:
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
	if scene.art_report.is_empty() or scene.art_report["finish_count"]!=10:
		fail("Art preflight missing")
		return
	var position_before:=player.position
	var collider:Node=scene.stage.get_node("PlayableCollision")
	var node_count:int=scene.stage.get_child_count()
	scene.hud.hide()
	scene._notice.hide()
	if not await capture("previous") or not scene.set_art_state(true) or not await capture("art_v2") or not scene.set_art_state(false) or not await capture("previous_return"):
		fail("Art toggle capture failed")
		return
	var stable:bool=captures[0]["sha256"]==captures[2]["sha256"]
	var different:bool=captures[0]["sha256"]!=captures[1]["sha256"]
	if not stable or not different or not position_before.is_equal_approx(player.position) or collider!=scene.stage.get_node("PlayableCollision") or node_count!=scene.stage.get_child_count():
		fail("Art toggle changed geometry/position or did not restore pixels")
		return
	if not scene.set_art_state(true):
		fail("Art enable failed")
		return
	# Walk from open forecourt across the drainage grate into the airlock.
	for target:Vector2 in [Vector2(0,2.4),Vector2(0,0.65),Vector2(1.7,0.4)]:
		if not await walk(target):
			fail("Route failed: "+str(player.position))
			return
	player.set_network_intent(Vector2.ZERO,0.0,0.0,false,false,false)
	if not await capture("airlock_art") or not scene.set_art_state(false) or not await capture("airlock_previous") or not scene.set_art_state(true):
		fail("Capture airlock failed")
		return
	# Real wall collision: walk into closed door. It must not be penetrated.
	var stop_z:=player.position.z
	for i in 100:
		player.set_network_intent(Vector2.UP,0.0,0.0,false,false,false)
		await physics_frame
		ticks+=1
	player.set_move_intent(Vector2.ZERO,false,false)
	await physics(12)
	var blocked:=player.position.z>-0.92 and player.position.z<stop_z-0.4 and player.is_on_floor()
	if not blocked:
		fail("Closed door collision missing "+str(player.position))
		return
	if not await capture("door_contact_art") or not scene.set_art_state(false) or not await capture("door_contact_previous") or not scene.set_art_state(true):
		fail("Capture contact failed")
		return
	if not await walk(Vector2(1.7,0.7)) or not await walk(Vector2(0,0.7)) or not await walk(Vector2(0,4.0)):
		fail("Return route failed")
		return
	var f:=FileAccess.open(out.path_join("report.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"completed":true,"physics_ticks":ticks,"physics_hz":Engine.physics_ticks_per_second,"collision":scene.collision_report,"closed_door_blocked":blocked,"art_toggle":{"return_identical":stable,"different":different,"mesh_count":scene._review_meshes.size(),"collision_preserved":true,"finish_count":scene.art_report["finish_count"],"mineral_count":scene.art_report["mineral_count"],"details":scene.art_report["details"]},"routes":routes,"captures":captures,"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"qualification":"Actual FPS controller and physics in local industrial review, scripted walk, no live combat or production release."},"\t"))
	f.close()
	print("INDUSTRIAL PLAYABLE PASS ",ticks," ticks ",routes.size()," routes")
	scene.set_art_state(false)
	scene.queue_free()
	await process_frame
	quit(0)
