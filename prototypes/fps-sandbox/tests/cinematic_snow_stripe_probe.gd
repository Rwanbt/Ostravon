extends "res://tests/cinematic_puddle_playable_probe.gd"
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/snow-stripe-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless":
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
	data.cloud_animation=false
	data.cloud_shadows=false
	data.cold_enabled=true
	data.snow_cover=1.0
	data.snow_relief=false
	data.wetness=0.0
	data.puddles=false
	check(c.apply(data,true),"Snow baseline")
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
	var terrain:MeshInstance3D=scene.terrain.get_node("Landscape")
	var base:ShaderMaterial=terrain.material_override
	var source:=base.shader.code
	var old_shadow:bool=scene.sun.shadow_enabled
	var old_bias:float=0.025 # Historical passage baseline, independent of the current default.
	var old_normal:float=scene.sun.shadow_normal_bias
	var candidates:Dictionary={"bias_05":Vector2(0.05,old_normal),"bias_10":Vector2(0.10,old_normal),"bias_20":Vector2(0.20,old_normal),"normal_16":Vector2(old_bias,0.16),"normal_32":Vector2(old_bias,0.32),"balanced":Vector2(0.10,0.16),"balanced_high":Vector2(0.20,0.24)}
	var modes:=["reference","normals_zero","ao_white","shadow_off","unshaded","geometric_normal","bias_05","bias_10","bias_20","normal_16","normal_32","balanced","balanced_high","reference_restored"]
	for mode in modes:
		terrain.material_override=base
		scene.sun.shadow_enabled=old_shadow
		scene.sun.shadow_bias=old_bias
		scene.sun.shadow_normal_bias=old_normal
		if candidates.has(mode):
			scene.sun.shadow_bias=candidates[mode].x
			scene.sun.shadow_normal_bias=candidates[mode].y
		if mode=="shadow_off": scene.sun.shadow_enabled=false
		elif mode in ["normals_zero","ao_white","unshaded","geometric_normal"]:
			var local:=base.duplicate(false) as ShaderMaterial
			var shader:=Shader.new()
			var code:=source
			if mode=="normals_zero":
				local.set_shader_parameter("normal_strengths",Vector4.ZERO)
			elif mode=="ao_white":
				code=code.replace("AO = occlusion;","AO = 1.0;")
			elif mode=="unshaded":
				code=code.replace("render_mode diffuse_burley, specular_schlick_ggx;","render_mode unshaded;")
			elif mode=="geometric_normal":
				code=code.insert(code.rfind("\n}"),"\n\tNORMAL=normalize((VIEW_MATRIX*vec4(normalize(terrain_world_normal),0.0)).xyz);\n")
			if mode!="normals_zero":
				shader.code=code
				local.shader=shader
				for uniform in base.shader.get_shader_uniform_list():
					local.set_shader_parameter(uniform.name,base.get_shader_parameter(uniform.name))
			terrain.material_override=local
		await frames(18)
		await capture(mode)
	var ref:=Image.load_from_file(output.path_join("reference.png"))
	var restore:=difference(ref,Image.load_from_file(output.path_join("reference_restored.png")))
	check(restore<0.005,"Reference restoration")
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"restore":restore,"original_bias":old_bias,"original_normal_bias":old_normal,"resolution":str(ref.get_size())},"\t"))
		report.close()
	print("SNOW STRIPE ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
