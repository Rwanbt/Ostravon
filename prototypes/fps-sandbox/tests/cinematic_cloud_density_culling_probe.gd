extends "res://tests/cinematic_vegetation_shadow_lod_probe.gd"
## A/B/A candidate: reject analytically empty sculpted density samples
## without changing the common view/light sampling schedule or optical depth.
const DENSITY_PATH:="res://systems/lighting/cinematic_cloud_density.gdshaderinc"
const INCLUDE_LINE:='#include "'+DENSITY_PATH+'"'
const DETAIL_LINE:="float detail = textureLod(cloud_volume, detail_p*17.0+vec3(0.31,0.57,0.13),0.0).r;"
const FRINGE_LINE:="float fringe = textureLod(cloud_volume, detail_p*37.0+vec3(0.71,0.19,0.43),0.0).r;"
const CEILING_LINE:="float ceiling = clamp(mix(0.54,0.98,core)+(billow-0.5)*0.32,0.30,0.995);"
const ENVELOPE_LINE:="float envelope = smoothstep(0.0,0.25,layer)*(1.0-smoothstep(0.57,1.0,layer));"
const FLOOR_PREFIX:="float floor_height = clamp(0.025"
var invariant_candidate:=false
var specialized_shape:=0

func candidate_density()->String:
	var source:=FileAccess.get_file_as_string(DENSITY_PATH)
	if invariant_candidate or specialized_shape>0: return source
	for line in [DETAIL_LINE,FRINGE_LINE,CEILING_LINE,ENVELOPE_LINE,FLOOR_PREFIX]:
		if source.count(line)!=1:
			push_error("Candidate anchor changed: "+line)
			return ""
	source=source.replace(DETAIL_LINE,"").replace(FRINGE_LINE,"").replace(CEILING_LINE,"")
	# R8 billow and core are in [0,1]: ceiling >= 0.38, floor <= 0.25,
	# so the 0.10 minimum envelope thickness cannot invalidate this bound.
	source=source.replace(FLOOR_PREFIX, CEILING_LINE+"\n\t\tif (height_fraction >= ceiling) { return 0.0; }\n\t\t"+DETAIL_LINE+"\n\t\t"+FLOOR_PREFIX)
	source=source.replace(ENVELOPE_LINE,ENVELOPE_LINE+"\n\t\tif (envelope <= 0.0) { return 0.0; }\n\t\t"+FRINGE_LINE)
	return source

func candidate_shader(reference:Shader,density:String)->Shader:
	if reference.code.count(INCLUDE_LINE)!=1 or density.is_empty(): return null
	var source:=reference.code.replace(INCLUDE_LINE,density)
	if invariant_candidate and source.begins_with("shader_type sky;"):
		source=hoist_ray_invariants(source)
	if specialized_shape>0 and source.begins_with("shader_type sky;"):
		for name in ["cloud_refined_shape","cloud_volume_shape","cloud_sculpted_volume","cloud_atmospheric_volume"]:
			var declaration:="uniform bool %s = false;"%name
			if source.count(declaration)!=1: return null
			var value:bool=name!="cloud_atmospheric_volume" or specialized_shape==4
			source=source.replace(declaration,"const bool %s = %s;"%[name,"true" if value else "false"])
	if source.is_empty(): return null
	var shader:=Shader.new()
	shader.code=source
	return shader

func hoist_ray_invariants(source:String)->String:
	const LOOP:="for (int index = 0; index < MAX_VIEW_STEPS; index++) {"
	const PHASE:="float phase=clamp(0.82*relative_phase(cosine,0.55)+0.18*relative_phase(cosine,-0.22),0.25,2.4);"
	const SOLAR:="vec3 solar=sun_color*min(sun_energy,2.0)*sun_visible;"
	const AIR:="vec3 air_light=clear_atmosphere(ray,sun,sun_color,sun_energy);"
	const COSINE:="float cosine=dot(ray,sun);"
	for line in [LOOP,PHASE,SOLAR,AIR,COSINE]:
		if source.count(line)!=1: return ""
	source=source.replace(PHASE,"").replace(SOLAR,"").replace(AIR,"").replace(COSINE,"")
	# All four quantities depend exclusively on the ray, light and uniforms.
	return source.replace(LOOP,COSINE+"\n\t"+PHASE+"\n\t"+SOLAR+"\n\t"+AIR+"\n\t"+LOOP)

func material_variant(reference:ShaderMaterial,shader:Shader)->ShaderMaterial:
	var material:=ShaderMaterial.new()
	material.shader=shader
	for uniform in shader.get_shader_uniform_list():
		var value:Variant=reference.get_shader_parameter(uniform.name)
		if value!=null: material.set_shader_parameter(uniform.name,value)
	return material

func projection_image(projection:RefCounted,shader:Shader)->Image:
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(projection.SIZE,projection.SIZE)
	viewport.disable_3d=true
	viewport.use_hdr_2d=true
	root.add_child(viewport)
	var rect:=ColorRect.new()
	rect.size=Vector2(viewport.size)
	rect.material=material_variant(projection._materials[projection._front],shader)
	(rect.material as ShaderMaterial).set_shader_parameter("cloud_strip",Vector2(0,1))
	viewport.add_child(rect)
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	await frames(4)
	var result:=viewport.get_texture().get_image()
	viewport.free()
	return result

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/cloud-density-culling-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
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
	var density:=candidate_density()
	if density.is_empty():
		quit(1)
		return
	var scene:=LAB.instantiate()
	root.add_child(scene)
	current_scene=scene
	if not scene.landscape_ready or scene.lab_controller.settings.is_empty():
		quit(1)
		return
	var c=scene.lab_controller
	scene.lab_panel.hide()
	scene.lab_panel.process_mode=Node.PROCESS_MODE_DISABLED
	scene.set_process(false)
	scene.player.process_mode=Node.PROCESS_MODE_DISABLED
	var camera:Camera3D=scene.player.first_person_camera
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var clouds=scene.cinematic.clouds
	var rows:Array[Dictionary]=[]
	var sky_variant:Shader
	var projection_variant:Shader
	for fixture in [{"weather":0,"elevation":37.0,"shape":4},{"weather":1,"elevation":37.0,"shape":4},{"weather":2,"elevation":12.0,"shape":4},{"weather":0,"elevation":37.0,"shape":3}]:
		var data:=Profile.defaults(fixture.weather)
		data.cloud_shape=fixture.shape
		data.cloud_steps=16
		data.cloud_animation=false
		data.cloud_time=17.0
		data.cloud_shadows=true
		data.sun_elevation=fixture.elevation
		data.vegetation_animation=false
		data.rain_visible=false
		data.snow_visible=false
		data.rain_simulation=false
		data.cold_simulation=false
		data.receiver=0
		check(c.apply(data,true),"Apply matched profile")
		var p:=Vector3(-20,Terrain.surface_height_at(-20,15)+1.7,15)
		camera.global_position=p
		camera.look_at(p+Vector3(0.45,0.27,-1.0),Vector3.UP)
		camera.make_current()
		scene.cinematic.tick(20.0,p)
		c.vegetation_lod.update(p,10000)
		await frames(60)
		var projection:RefCounted=clouds.projection
		if not projection.state().ready or projection.state().pending or not clouds.native_shadow.state().cached_projection:
			push_error("Optical projection unavailable")
			quit(1)
			return
		var reference:ShaderMaterial=clouds._material
		if sky_variant==null: sky_variant=candidate_shader(reference.shader,density)
		if projection_variant==null: projection_variant=candidate_shader(projection._materials[projection._front].shader,density)
		if sky_variant==null or projection_variant==null:
			quit(1)
			return
		var map_reference:Image=projection.texture().get_image()
		var map_candidate:=await projection_image(projection,projection_variant)
		var map_equal:bool=map_reference.get_format()==map_candidate.get_format() and map_reference.get_data()==map_candidate.get_data()
		check(map_equal,"Byte-identical HDR optical tile")
		var candidate:=material_variant(reference,sky_variant)
		var states:Array[Dictionary]=[]
		var images:Array[Image]=[]
		for material in [reference,candidate,reference]:
			clouds._sky.sky_material=material
			var result:=await _measure(rid)
			check(result.gpu.samples==SAMPLES,"Complete timing window")
			var img:=root.get_texture().get_image()
			check(img.get_size()==Vector2i(1280,720),"Matched output resolution")
			check(img.save_png(output.path_join("v%d_%d.png"%[rows.size(),states.size()]))==OK,"Capture")
			images.append(img)
			states.append(result)
		var change:=difference(images[0],images[1])
		var restore:=difference(images[0],images[2])
		check(change<0.0001 and restore<0.0001,"Sky image parity and restoration")
		check(clouds._sky.sky_material==reference and projection.texture().get_image().get_data()==map_reference.get_data(),"Reference sky restored and production cache unchanged")
		if states.any(func(s:Dictionary)->bool: return s.gpu.samples!=SAMPLES):
			quit(1)
			return
		var row:Dictionary={"fixture":fixture,"map_exact":map_equal,"changed_fraction":change,"restored_fraction":restore,"states":states,"bracket":Stats.bracket(states[0].gpu.p50_ms,states[1].gpu.p50_ms,states[2].gpu.p50_ms)}
		rows.append(row)
		print("CLOUD DENSITY CULLING ",fixture," ",row.bracket," tile exact=",map_equal," image delta=",change)
		var partial:=FileAccess.open(output.path_join("partial.json"),FileAccess.WRITE)
		if partial!=null:
			partial.store_string(JSON.stringify(rows,"\t"))
			partial.close()
	var device:=RenderingServer.get_video_adapter_name()
	current_scene=null
	scene.queue_free()
	await process_frame
	await process_frame
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"device":device,"output":[1280,720],"nominal_3d":[1920,1080],"rows":rows},"\t"))
	report.close()
	print("Cloud density culling: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
