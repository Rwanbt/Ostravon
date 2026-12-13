extends "res://tests/cinematic_puddle_playable_probe.gd"
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/landscape-shadow-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
		quit(1)
		return
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		quit(1)
		return
	root.min_size=Vector2i(1280,720)
	root.size=Vector2i(1280,720)
	root.grab_focus()
	Engine.max_fps=60
	var scene:=LAB.instantiate()
	root.add_child(scene)
	current_scene=scene
	if not scene.landscape_ready or scene.lab_controller.settings.is_empty():
		quit(1)
		return
	var c=scene.lab_controller
	var data:Dictionary=c.settings.duplicate(true)
	var qualified:float=scene.sun.shadow_bias
	check(is_equal_approx(qualified,0.10) and scene.sun.shadow_enabled,"Qualified local solar bias")
	data.cloud_animation=false
	data.cloud_shadows=false
	data.cold_enabled=true
	data.snow_cover=1.0
	data.snow_relief=false
	data.wetness=0.0
	data.puddles=false
	check(c.apply(data,true),"Frozen weather")
	scene.lab_panel.hide()
	var camera:=Camera3D.new()
	scene.add_child(camera)
	var p:=Vector3(-16.0,Terrain.height_at(-16,15)+0.62,15.0)
	camera.global_position=p
	camera.look_at(p+Vector3(0,-0.45,-1),Vector3.UP)
	camera.fov=65.0
	camera.make_current()
	scene.cinematic.tick(20.0,p)
	await frames(12)
	scene.set_process(false)
	var cases:=[{"name":"snow_low","angle":12.0,"snow":true,"relief":false},{"name":"snow_mid","angle":37.0,"snow":true,"relief":false},{"name":"snow_high","angle":65.0,"snow":true,"relief":false},{"name":"dry_mid","angle":37.0,"snow":false,"relief":false},{"name":"relief_mid","angle":37.0,"snow":true,"relief":true},{"name":"entry_mid","angle":37.0,"snow":true,"relief":false}]
	var results:Array[Dictionary]=[]
	for item in cases:
		if item.name=="entry_mid":
			scene.jump_to_view(1)
			for i in 45: await physics_frame
			camera.global_transform=scene.player.first_person_camera.global_transform
			camera.make_current()
		data.sun_elevation=item.angle
		data.cold_enabled=item.snow
		data.snow_relief=item.relief
		scene.sun.shadow_bias=qualified
		scene.sun.shadow_enabled=true
		check(c.apply(data,true),"Apply "+item.name)
		check(is_equal_approx(scene.sun.shadow_bias,qualified),"Manual weather preserves bias")
		scene.cinematic.tick(20.0,camera.global_position)
		await frames(12)
		for mode in ["old","corrected","off","restored"]:
			scene.sun.shadow_bias=0.025 if mode=="old" else qualified
			scene.sun.shadow_enabled=mode!="off"
			await frames(15)
			await capture(item.name+"_"+mode)
		var baseline:=Image.load_from_file(output.path_join(item.name+"_corrected.png"))
		var restored:=difference(baseline,Image.load_from_file(output.path_join(item.name+"_restored.png")))
		var shadow_delta:=difference(baseline,Image.load_from_file(output.path_join(item.name+"_off.png")))
		check(restored<0.005,"Restored solar shadow state")
		check(shadow_delta>0.001,"Visible shadows preserved")
		var result:Dictionary={"case":item.name,"resolution":str(baseline.get_size()),"restored_fraction":restored,"shadow_fraction":shadow_delta}
		if item.name in ["snow_mid","dry_mid","relief_mid"]:
			var unshadowed:=Image.load_from_file(output.path_join(item.name+"_off.png"))
			var old:=Image.load_from_file(output.path_join(item.name+"_old.png"))
			var old_error:=_ground_error(old,unshadowed)
			var corrected_error:=_ground_error(baseline,unshadowed)
			check(old_error>1.0 and corrected_error<0.1 and corrected_error<old_error*0.1,"Ground self-shadowing regression")
			result["old_roi_mae"]=old_error
			result["corrected_roi_mae"]=corrected_error
		results.append(result)
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"bias":qualified,"results":results},"\t"))
		report.close()
	print("LANDSCAPE SHADOW ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)

# Fixed clear-ground region in the near-camera fixture, expressed relative to
# the original 1280x720 capture. Error is in 8-bit luminance levels.
func _ground_error(a:Image,b:Image)->float:
	var size:=a.get_size()
	var sum:=0.0
	var count:=0
	for y in range(int(size.y*480.0/720.0),int(size.y*700.0/720.0),2):
		for x in range(int(size.x*35.0/1280.0),int(size.x*375.0/1280.0),2):
			var d:=a.get_pixel(x,y)-b.get_pixel(x,y)
			sum+=absf(d.r*0.299+d.g*0.587+d.b*0.114)*255.0
			count+=1
	return sum/maxi(count,1)
