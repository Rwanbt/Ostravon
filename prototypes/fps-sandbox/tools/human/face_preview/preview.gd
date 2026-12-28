extends SceneTree
const Appearance = preload("res://systems/character/human_appearance.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	root.msaa_3d = Viewport.MSAA_4X
	var model: Node3D = load("res://assets/characters/human/human_foundation.glb").instantiate()
	root.add_child(model)
	var appearance = Appearance.new()
	if not appearance.bind_model(model):
		push_error("bind failed")
		quit(1)
		return
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.11, 0.12, 0.14)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.58, 0.65)
	environment.ambient_light_energy = 0.28
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	var world := WorldEnvironment.new()
	world.environment = environment
	root.add_child(world)
	for setup in [[Vector3(-32, 48, 0), 1.35], [Vector3(-8, -62, 0), 0.22], [Vector3(-20, 165, 0), 0.6]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = setup[0]
		light.light_energy = setup[1]
		light.shadow_enabled = true
		light.directional_shadow_max_distance = 3.0
		light.shadow_bias = 0.02
		light.shadow_normal_bias = 0.4
		root.add_child(light)
	var eyes: MeshInstance3D = model.find_child("HumanEyes", true, false)
	var box := eyes.global_transform * eyes.get_aabb()
	var centre := box.get_center() + Vector3(0, -0.167, 0)
	var eye := centre + Vector3(box.size.x * 0.5 - 0.016, 0, box.size.z * 0.5)
	var camera := Camera3D.new()
	camera.near = 0.01
	root.add_child(camera)
	camera.make_current()
	var body: MeshInstance3D = appearance.body_mesh()
	var lash := model.find_child("HumanLashes",true,false) as MeshInstance3D
	lash.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hair := lash.get_surface_override_material(0) as ShaderMaterial
	hair.shader=load("res://tools/human/face_preview/lash.gdshader")
	var skin := body.get_surface_override_material(0) as ShaderMaterial
	var image := Image.load_from_file("res://tools/human/face_preview/fine-lashes.png")
	image.generate_mipmaps()
	var relief=Image.create_from_data(512,256,false,Image.FORMAT_RGBA8,FileAccess.get_file_as_bytes("res://tools/human/face_preview/lip.rgba"))
	relief.generate_mipmaps()
	hair.set_shader_parameter("strand_texture",ImageTexture.create_from_image(image))
	var shader := Shader.new()
	shader.code = FileAccess.get_file_as_string("res://tools/human/face_preview/skin.gdshader")
	skin.shader = shader
	skin.set_shader_parameter("lip_relief",ImageTexture.create_from_image(relief))
	var brows=model.find_child("HumanBrows",true,false)
	var fibers=MeshInstance3D.new()
	body.add_child(fibers)
	var mat=ShaderMaterial.new()
	mat.shader=load("res://tools/human/face_preview/brow.gdshader")
	var dna=preload("res://systems/character/human_dna.gd").new()
	assert(appearance.apply_face_style(dna.face))
	var original_material=brows.get_surface_override_material(0)
	for key in ["strand_color","opacity"]:
		mat.set_shader_parameter(key,original_material.get_shader_parameter(key))
		print(key," ",original_material.get_shader_parameter(key))
	fibers.material_override=mat
	var data=FileAccess.get_file_as_bytes("res://tools/human/face_preview/binds.bin").to_float32_array()
	for row in [["natural",0,0,0],["wide",0,0,0.35],["narrow",0,0,-0.35]]:
		for pair in [["brow_angle",row[1]],["brow_height",row[2]],["eye_opening_middle_l",row[3]],["eye_opening_middle_r",row[3]]]:
			assert(appearance.apply_morph(pair[0],pair[1]))
		mat.set_shader_parameter("opacity",0.0 if row[0]=="clear" else original_material.get_shader_parameter("opacity"))
		var shape=0.55 if row[0]=="wide" else (-0.55 if row[0]=="narrow" else 0.0)
		assert(appearance.apply_morph("head_width",shape))
		assert(appearance.apply_morph("face_fat",shape))
		assert(appearance.apply_morph("brow_height",shape*0.5))
		brows.visible=row[0]=="original"
		fibers.visible=not brows.visible
		await process_frame
		var baked=body.bake_mesh_from_current_blend_shape_mix()
		var pos=baked.surface_get_arrays(0)[0]
		print(row[0]," ",pos.size())
		var pts=PackedVector3Array()
		var col=PackedColorArray()
		var idx=PackedInt32Array()
		var uv=PackedVector2Array()
		for i in range(0,data.size(),9):
			var q=Vector3.ZERO
			for j in 3:q+=pos[int(data[i+j])]*data[i+j+3]
			q.z+=data[i+6]+0.00007
			var k=pts.size()
			pts.append(q)
			col.append(Color(data[i+7],0,0,data[i+8]))
			uv.append(Vector2(k%2,float((k%14)/2)/6.0))
			if k%2==0 and k%14!=0:idx.append_array(PackedInt32Array([k-2,k-1,k,k-1,k+1,k]))
		var arr=[]
		arr.resize(Mesh.ARRAY_MAX)
		var offsets=PackedVector3Array()
		for j in range(0,pts.size(),2):
			var half_width=(pts[j]-pts[j+1])*0.5
			offsets.append(half_width)
			offsets.append(-half_width)
		arr[Mesh.ARRAY_CUSTOM0]=offsets.to_byte_array().to_float32_array()
		arr[0]=pts
		arr[Mesh.ARRAY_COLOR]=col
		arr[Mesh.ARRAY_TEX_UV]=uv
		arr[Mesh.ARRAY_INDEX]=idx
		var mesh=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr,[],{},Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		fibers.mesh=mesh
		var rims=JSON.parse_string(FileAccess.get_file_as_string("res://tools/human/face_preview/rims.json"))
		var samples=Image.create_empty(256,2,false,Image.FORMAT_RGBAF)
		for side in 2:
			var top=rims[2*side]
			var bottom=rims[2*side+1]
			for i in 256:
				var x=(i+0.5)*0.00025
				var t=inverse_lerp(absf(pos[int(top[0])].x),absf(pos[int(top[-1])].x),x)
				samples.set_pixel(i,side,Color(margin(pos,top,x),margin(pos,bottom,x),t,margin(pos,top,x,true)))
		var map=ImageTexture.create_from_image(samples)
		var frames=JSON.parse_string(FileAccess.get_file_as_string("res://tools/human/face_preview/motion.json"))
		var eyes_mesh=eyes.bake_mesh_from_current_blend_shape_mix()
		for mm in [skin,hair]:
			for suffix in ["delta","norm"]:
				var filename=("Body" if mm==skin else "Lashes")+suffix+".bin"
				var tex=Image.create_from_data(256,64,false,Image.FORMAT_RGBAF,FileAccess.get_file_as_bytes("res://tools/human/face_preview/".path_join(filename)))
				mm.set_shader_parameter("displacement" if suffix=="delta" else "normal_shift",ImageTexture.create_from_image(tex))
		for f in [0,136,139,145,159]:
			var amount=0 if f<0 else frames[f].blink
			var width_ratio=(pos[int(rims[0][6])].y-pos[int(rims[1][7])].y)/0.008
			if f==139:print("ratio ",width_ratio)
			for mm in [hair,skin]:
				mm.set_shader_parameter("margins",map)
				mm.set_shader_parameter("blink",amount*clampf(width_ratio,0.82,1.24))
			for side in 2:
				var m=eyes.get_surface_override_material(side)
				if f<0:continue
				var ps=eyes_mesh.surface_get_arrays(side)[0]
				var box_eye=AABB(ps[0],Vector3.ZERO)
				for v in ps:box_eye=box_eye.expand(v)
				if f==0:print("eye bounds ",box_eye)
				m.shader=load("res://tools/human/face_preview/iris.gdshader")
				m.set_shader_parameter("blink",amount)
				m.set_shader_parameter("pivot",box_eye.get_center())
				m.set_shader_parameter("margins",map)
				m.set_shader_parameter("gaze",Vector2(frames[f].x,frames[f].y)*0.63)
				m.set_shader_parameter("pupil_scale",1.0+frames[f].pupil)
			for view in [["face",Vector3(0,0,0.55),24.0],["profile",Vector3(.080,0,.076),20.0],["detail",Vector3(.012,0,.108),20.0]]:
				camera.fov=view[2]
				var point=Vector3(.028,1.553,.134) if view[0]!="face" else centre+Vector3(0,-.025,0)
				camera.global_position=point+view[1]
				camera.look_at(point,Vector3.UP)
				for frame in 4:await process_frame
				await RenderingServer.frame_post_draw
				assert(root.get_texture().get_image().save_png(out.path_join(view[0]+str(f+(1000 if shape>0 else (2000 if shape<0 else 0)))+".png"))==OK)
	quit()
func margin(pos,ids,x,depth=false):
	for j in range(1,ids.size()):
		var a=pos[int(ids[j-1])]
		var b=pos[int(ids[j])]
		if x<=absf(b.x):
			return lerpf(a.z if depth else a.y,b.z if depth else b.y,clampf(inverse_lerp(absf(a.x),absf(b.x),x),0,1))*1000
	return pos[int(ids[-1])][2 if depth else 1]*1000
