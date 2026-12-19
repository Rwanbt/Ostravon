extends "res://tests/cinematic_cloud_density_culling_probe.gd"
## Compare approximate in-cloud solar integration with the unchanged production reference.
const Layer=preload("res://systems/lighting/cinematic_cloud_layer.gd")
const CloudProjection=preload("res://systems/lighting/cinematic_cloud_projection.gd")
const DEPTH_STEP:="depth += volume_density(position+sun*(light_distance*(a+b)*0.5),thickness)*light_distance*(b-a);"
const LOOP_ANCHOR:="int count = cloud_atmospheric_volume ? 6 : 4;"
const PHASE_ANCHOR:="// Henyey-Greenstein phase"
const MODES:=["adaptive","bounded"]
const SAMPLE_HEIGHTS:=[0.25,0.60,0.85]
const ADAPTIVE_BRANCH:="""
		// Adjacent quadratic intervals merge continuously towards their
		// combined midpoint for short paths. At spread=1 use the reference.
		if (cloud_atmospheric_volume) {
			float spread = smoothstep(0.30, 0.55, light_distance/thickness);
			if (spread < 1.0) {
				for (int pair_index=0; pair_index<3; pair_index++) {
					float a = float(pair_index*2)/6.0;
					float m = float(pair_index*2+1)/6.0;
					float b = float(pair_index*2+2)/6.0;
					a*=a; m*=m; b*=b;
					float center = (a+b)*0.5;
					if (spread <= 0.0) {
						depth += volume_density(position+sun*(light_distance*center),thickness)*light_distance*(b-a);
					} else {
						float left = mix(center,(a+m)*0.5,spread);
						float right = mix(center,(m+b)*0.5,spread);
						depth += volume_density(position+sun*(light_distance*left),thickness)*light_distance*(m-a);
						depth += volume_density(position+sun*(light_distance*right),thickness)*light_distance*(b-m);
					}
				}
				return exp(-cloud_extinction(thickness)*cloud_strength*depth);
			}
		}
		"""

func solar_source(reference:Shader,mode:String)->String:
	var source:=reference.code
	if source.count(DEPTH_STEP)!=1 or source.count(LOOP_ANCHOR)!=1: return ""
	if mode=="adaptive":
		return source.replace(LOOP_ANCHOR,ADAPTIVE_BRANCH+LOOP_ANCHOR)
	if mode=="bounded":
		# Nonnegative density means further samples can only reduce transmission.
		# exp(-10) is an absolute upper bound on the omitted direct transmission.
		return source.replace(DEPTH_STEP,DEPTH_STEP+"\n\t\t\tif (cloud_extinction(thickness)*cloud_strength*depth >= 10.0) { break; }")
	return source

func make_shader(source:String)->Shader:
	if source.is_empty(): return null
	var shader:=Shader.new()
	shader.code=source
	return shader

func optical_sampler(source:String)->Shader:
	var end:=source.find(PHASE_ANCHOR)
	if end<0: return null
	var code:=source.left(end).replace("shader_type sky;","shader_type canvas_item;").replace("render_mode use_half_res_pass;","render_mode unshaded,blend_disabled;")
	code+="""
uniform float probe_height=0.5;
void fragment() {
	vec3 position=vec3(UV.x*cloud_period_m,cloud_base_m+probe_height*cloud_thickness_m,UV.y*cloud_period_m);
	float light=sunlight_transmission(position,normalize(cloud_sun_direction),cloud_thickness_m,0.0);
	// A known linear ramp detects an accidental display transfer or LDR readback.
	if (UV.y < 1.0/128.0) { light=floor(UV.x*128.0)/127.0; }
	COLOR=vec4(light,pow(light,0.45),sqrt(light),1.0);
}
"""
	return make_shader(code)

func optical_errors(reference:Image,candidate:Image)->Dictionary:
	if reference.get_size()!=candidate.get_size() or reference.get_format()!=candidate.get_format(): return {}
	var maximum:=Vector3.ZERO
	var total:=Vector3.ZERO
	var reference_min:=1.0
	var reference_max:=0.0
	var nonfinite:=0
	var count:=0
	for y in range(1,reference.get_height()):
		for x in reference.get_width():
			var a:=reference.get_pixel(x,y)
			var b:=candidate.get_pixel(x,y)
			if not Vector3(a.r,a.g,a.b).is_finite() or not Vector3(b.r,b.g,b.b).is_finite():
				nonfinite+=1
				continue
			var d:=Vector3(absf(a.r-b.r),absf(a.g-b.g),absf(a.b-b.b))
			reference_min=minf(reference_min,a.r)
			reference_max=maxf(reference_max,a.r)
			maximum=maximum.max(d)
			total+=d
			count+=1
	return {"samples":count,"nonfinite":nonfinite,"reference_range":[reference_min,reference_max],"max":[maximum.x,maximum.y,maximum.z],"mean":[total.x/maxi(count,1),total.y/maxi(count,1),total.z/maxi(count,1)]}

func calibrated_hdr(image:Image)->bool:
	if image.get_size()!=Vector2i(128,128) or image.get_format() not in [Image.FORMAT_RGBH,Image.FORMAT_RGBAH,Image.FORMAT_RGBF,Image.FORMAT_RGBAF]: return false
	for x in 128:
		var t:=float(x)/127.0
		var pixel:=image.get_pixel(x,0)
		if absf(pixel.r-t)>0.001 or absf(pixel.g-pow(t,0.45))>0.001 or absf(pixel.b-sqrt(t))>0.001:
			return false
	return true

func sample_optics(reference:ShaderMaterial,shaders:Dictionary)->Dictionary:
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(128,128)
	viewport.disable_3d=true
	viewport.use_hdr_2d=true
	root.add_child(viewport)
	var rect:=ColorRect.new()
	rect.size=Vector2(viewport.size)
	viewport.add_child(rect)
	var materials:Dictionary={}
	for mode in shaders:
		materials[mode]=material_variant(reference,shaders[mode])
	var results:Dictionary={"adaptive":[],"bounded":[]}
	for height in SAMPLE_HEIGHTS:
		var baseline:Image
		for mode in ["reference","adaptive","bounded"]:
			rect.material=materials[mode]
			(rect.material as ShaderMaterial).set_shader_parameter("probe_height",height)
			viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
			await frames(3)
			var img:=viewport.get_texture().get_image()
			check(calibrated_hdr(img),"Linear HDR sample image (format %d)"%img.get_format())
			if mode=="reference":
				baseline=img
			else:
				var errors:=optical_errors(baseline,img)
				check(not errors.is_empty() and errors.get("nonfinite",1)==0 and errors.get("samples",0)==16256,"Finite optical integration comparison")
				if not errors.is_empty() and mode=="bounded":
					check(errors.max[0]<=exp(-10.0)+0.000001,"Direct transmission bound")
				results[mode].append({"height":height,"errors":errors,"format":img.get_format()})
	viewport.free()
	return results

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/cloud-solar-integration-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		quit(1)
		return
	output=args[0]
	if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_absolute(output)!=OK:
		quit(1)
		return
	root.min_size=Vector2i(1280,720)
	root.size=Vector2i(1280,720)
	root.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
	root.scaling_3d_scale=1.5
	root.grab_focus()
	Engine.max_fps=60
	var world:=Node3D.new()
	root.add_child(world)
	var environment:=Environment.new()
	environment.background_mode=Environment.BG_SKY
	environment.sky=Sky.new()
	environment.sky.sky_material=ProceduralSkyMaterial.new()
	var environment_node:=WorldEnvironment.new()
	environment_node.environment=environment
	world.add_child(environment_node)
	var sun:=DirectionalLight3D.new()
	sun.light_energy=1.0
	world.add_child(sun)
	var camera:=Camera3D.new()
	world.add_child(camera)
	camera.position=Vector3(-20,25,15)
	camera.look_at(camera.position+Vector3(0.45,0.27,-1),Vector3.UP)
	camera.make_current()
	var clouds:=Layer.new()
	clouds.animation_enabled=false
	if not clouds.start(world,environment,sun,true):
		quit(1)
		return
	var reference:ShaderMaterial=clouds._material
	var variants:Dictionary={}
	var samplers:Dictionary={}
	for mode in ["reference","adaptive","bounded"]:
		var source:=solar_source(reference.shader,mode)
		variant_check(mode,source,variants,samplers)
	if variants.size()!=3 or samplers.size()!=3:
		quit(1)
		return
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var rows:Array[Dictionary]=[]
	var fixtures:=[{"coverage":0.43,"elevation":37.0,"shape":4},{"coverage":0.73,"elevation":37.0,"shape":4},{"coverage":0.73,"elevation":12.0,"shape":4},{"coverage":0.43,"elevation":37.0,"shape":3}]
	for fixture in fixtures:
		sun.rotation_degrees=Vector3(-fixture.elevation,35,0)
		check(clouds.set_shape_mode(fixture.shape) and clouds.set_coverage(fixture.coverage) and clouds.set_time(17.0),"Matched volume geometry")
		clouds.reapply({})
		clouds.tick(1.0,camera.position)
		var projection:=CloudProjection.new()
		check(projection.start(world,clouds._active_texture(),clouds._volume_texture,clouds.period_m(),clouds.base_m(),clouds.thickness_m(),true,fixture.shape==4),"Reference optical tile start")
		check(projection.update(sun.global_basis.z.normalized(),fixture.coverage),"Bake requested")
		await frames(24)
		if not projection.state().ready or projection.state().pending:
			quit(1)
			return
		var map_reference:Image=projection.texture().get_image()
		var optics:=await sample_optics(reference,samplers)
		var materials:Dictionary={"reference":reference}
		for mode in MODES: materials[mode]=material_variant(reference,variants[mode])
		# Warm up both pipelines before collecting timing windows.
		if rows.is_empty():
			for mode in ["adaptive","bounded","reference"]:
				clouds._sky.sky_material=materials[mode]
				await frames(100)
		var states:Array[Dictionary]=[]
		var images:Array[Image]=[]
		var order:=["reference","adaptive","reference","bounded","reference"] if rows.size()%2==0 else ["reference","bounded","reference","adaptive","reference"]
		for mode in order:
			clouds._sky.sky_material=materials[mode]
			var result:=await _measure(rid)
			check(result.gpu.samples==SAMPLES,"Complete timing window")
			var img:=root.get_texture().get_image()
			check(img.get_size()==Vector2i(1280,720),"Matched output resolution")
			check(img.save_png(output.path_join("v%d_%d_%s.png"%[rows.size(),states.size(),mode]))==OK,"Capture")
			images.append(img)
			states.append(result)
		var metrics:Dictionary={}
		for index in [1,3]:
			metrics[order[index]]={"bracket":Stats.bracket(states[index-1].gpu.p50_ms,states[index].gpu.p50_ms,states[index+1].gpu.p50_ms),"changed_fraction":difference(images[index-1],images[index]),"restored_fraction":difference(images[index-1],images[index+1])}
			check(metrics[order[index]].restored_fraction<0.0001,"Restored reference image")
		check(clouds._sky.sky_material==reference and projection.texture().get_image().get_data()==map_reference.get_data(),"Reference sky restored and production cache unchanged")
		var row:Dictionary={"fixture":fixture,"optical_errors":optics,"order":order,"states":states,"metrics":metrics}
		rows.append(row)
		print("CLOUD SOLAR ",fixture," ",metrics)
		var partial:=FileAccess.open(output.path_join("partial.json"),FileAccess.WRITE)
		if partial!=null:
			partial.store_string(JSON.stringify(rows,"\t"))
			partial.close()
		projection.stop()
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":RenderingServer.get_video_adapter_name(),"output":[1280,720],"nominal_3d":[1920,1080],"rows":rows},"\t"))
	report.close()
	clouds.stop()
	world.queue_free()
	await process_frame
	print("Cloud solar integration: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func variant_check(mode:String,source:String,variants:Dictionary,samplers:Dictionary)->void:
	var sky:=make_shader(source)
	var sampler:=optical_sampler(source)
	if sky!=null and sampler!=null:
		variants[mode]=sky
		samplers[mode]=sampler
