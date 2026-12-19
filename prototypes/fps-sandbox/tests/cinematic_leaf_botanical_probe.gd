extends "res://tests/cinematic_puddle_playable_probe.gd"
const Vegetation=preload("res://systems/lighting/cinematic_vegetation.gd")
const Receivers=preload("res://systems/lighting/cinematic_cloud_receivers.gd")

func leaf_mesh(thickness:float,family:float)->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points:=[Vector3(-0.25,-0.5,0),Vector3(-0.25,0.5,0),Vector3(0.25,0.5,0),Vector3(0.25,-0.5,0)]
	var uv:=[Vector2(0,0),Vector2(0,1),Vector2(1,1),Vector2(1,0)]
	for i in [0,1,2,0,2,3]:
		st.set_normal(Vector3.BACK)
		st.set_color(Color(0.23,0.40,0.12))
		st.set_uv(uv[i] if thickness>0.0 else Vector2(-1,-1))
		st.set_uv2(Vector2(thickness,family) if thickness>0.0 else Vector2.ZERO)
		st.add_vertex(points[i])
	return st.commit()

func sample_patch(img:Image,index:int)->Vector3:
	var p:=Vector2i(img.get_width()/2+roundi(float(index-2)*img.get_height()/2.4*0.66),img.get_height()/2)
	var sum:=Vector3.ZERO
	var n:=0
	for y in range(p.y-30,p.y+31,3):
		for x in range(p.x-30,p.x+31,3):
			var c:=img.get_pixel(x,y)
			sum+=Vector3(c.r,c.g,c.b)
			n+=1
	return sum/float(n)

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/leaf-botanical-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		quit(1)
		return
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		quit(1)
		return
	root.min_size=Vector2i(1280,720)
	root.size=Vector2i(1280,720)
	Engine.max_fps=60
	var stage:=Node3D.new()
	root.add_child(stage)
	current_scene=stage
	var details:=Node3D.new()
	stage.add_child(details)
	var empty:=Node3D.new()
	stage.add_child(empty)
	var environment:=WorldEnvironment.new()
	environment.environment=Environment.new()
	environment.environment.background_mode=Environment.BG_COLOR
	environment.environment.background_color=Color.BLACK
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color.BLACK
	environment.environment.ambient_light_energy=0.0
	stage.add_child(environment)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=2.4
	camera.far=12.0
	camera.position=Vector3(0,0,3)
	stage.add_child(camera)
	camera.make_current()
	var sun:=DirectionalLight3D.new()
	sun.light_energy=1.0
	sun.shadow_enabled=true
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance=12.0
	sun.shadow_bias=0.005
	sun.shadow_normal_bias=0.0
	stage.add_child(sun)
	var blocker:=MeshInstance3D.new()
	var box:=BoxMesh.new()
	box.size=Vector3(0.7,1.15,0.15)
	blocker.mesh=box
	var opaque:=StandardMaterial3D.new()
	opaque.cull_mode=BaseMaterial3D.CULL_DISABLED
	blocker.material_override=opaque
	blocker.position=Vector3(-0.8,0,-0.5)
	blocker.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	stage.add_child(blocker)
	blocker.hide()
	var base:=StandardMaterial3D.new()
	base.vertex_color_use_as_albedo=true
	base.cull_mode=BaseMaterial3D.CULL_DISABLED
	base.roughness=0.92
	base.set_meta("leaf_detail",true)
	base.set_meta("botanical_detail",true)
	for i in 5:
		var node:=MultiMeshInstance3D.new()
		node.name="Grass_fixture_%d"%i
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=leaf_mesh(0.38 if i<4 else 0.0,float(i)/3.0 if i<4 else 0.0)
		mm.instance_count=1
		mm.set_instance_transform(0,Transform3D(Basis.IDENTITY,Vector3(float(i-2)*0.66,0,0)))
		node.multimesh=mm
		node.material_override=base
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		details.add_child(node)
	var adapter:=Vegetation.new()
	check(adapter.attach(details),"Authored optics fixture attached")
	var receivers:=Receivers.new()
	adapter.configure(true,false,1.0,Vector2.ZERO,0.0,0.0,true)
	adapter.publish(null,0.0)
	var white:=Image.create(4,4,false,Image.FORMAT_R8)
	white.fill(Color.WHITE)
	var cloud:=ImageTexture.create_from_image(white)
	var results:Array[Dictionary]=[]
	for receiver in [0,2]:
		if receiver==2: check(receivers.attach(empty,details),"Cloud receiver attached")
		adapter.publish(receivers if receiver==2 else null,0.0)
		var mat:ShaderMaterial=details.get_child(0).material_override
		check(mat.get_shader_parameter("vegetation_leaf_optics")==1.0,"Optics published")
		mat.set_shader_parameter("vegetation_leaf_detail",0.0)
		if receiver==2:
			mat.set_shader_parameter("cloud_field",cloud)
			mat.set_shader_parameter("cloud_sun_direction",Vector3(0,1,0))
			mat.set_shader_parameter("cloud_coverage",0.85)
			mat.set_shader_parameter("cloud_shadow_strength",0.0)
		check(mat.get_shader_parameter("vegetation_botanical")==1.0 and mat.get_shader_parameter("botanical_data")!=null,"Atlas published to active receiver")
		var measurements:Dictionary={}
		for state in ["dry_old","dry_new","wet_old","wet_new","back_old","back_new","aged_wet","spec_old","spec_new","dry_restore"]:
			var back:bool=state.begins_with("back")
			sun.look_at_from_position(Vector3(0,0,-3 if back else 3),Vector3.ZERO,Vector3.UP)
			mat.set_shader_parameter("vegetation_botanical",0.0 if state.ends_with("old") or state=="dry_restore" else 1.0)
			mat.set_shader_parameter("vegetation_moisture",1.0 if state.begins_with("wet") or state.begins_with("spec") or state=="aged_wet" else 0.0)
			mat.set_shader_parameter("tint",Color.BLACK if state.begins_with("spec") else Color.WHITE)
			mat.set_shader_parameter("vegetation_senescence",1.0 if state=="aged_wet" else 0.0)
			await frames(12)
			await capture("r%d_%s"%[receiver,state])
			var img:=Image.load_from_file(output.path_join("r%d_%s.png"%[receiver,state]))
			var values:Array[Vector3]=[]
			for i in 5: values.append(sample_patch(img,i))
			measurements[state]=values
		var altered:=true
		var reduced:=0
		var restored:=true
		var backlight:=true
		var spec_reduced:=true
		for i in 4:
			var old:Vector3=measurements.dry_old[i]
			var modern:Vector3=measurements.dry_new[i]
			altered=altered and old.distance_to(modern)>0.008
			if measurements.wet_new[i].length()<measurements.wet_old[i].length()-0.015: reduced+=1
			restored=restored and old.distance_to(measurements.dry_restore[i])<0.005
			backlight=backlight and measurements.back_new[i].y>0.08
			spec_reduced=spec_reduced and measurements.spec_new[i].length()<=measurements.spec_old[i].length()+0.005
		check(altered,"Four distinct botanical responses")
		check(reduced==4,"Frontal wet luminance reduced for all families")
		check(spec_reduced and measurements.spec_new[2].length()<measurements.spec_old[2].length()*0.8,"Black-albedo specular response bounded, glossy leaf highlight reduced")
		check(restored,"Original material restored")
		check(backlight,"All families retain light transmission")
		check(measurements.dry_old[4].distance_to(measurements.dry_new[4])<0.005 and measurements.wet_old[4].distance_to(measurements.wet_new[4])<0.005,"Opaque stem unchanged")
		var row:Dictionary={"receiver":receiver,"reduced_wet_families":reduced}
		for k in measurements:
			var values:Array=[]
			for v:Vector3 in measurements[k]: values.append([v.x,v.y,v.z])
			row[k]=values
		results.append(row)
		print("BOTANICAL ",row)
	receivers.restore()
	adapter.restore()
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"results":results},"\t"))
	report.close()
	print("BOTANICAL: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
