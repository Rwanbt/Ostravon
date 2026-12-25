extends "res://tests/cinematic_cloud_solar_integration_probe.gd"
## Experimental phase-independent solar optical depth atlas. No production wiring.
var page_resolution:=256
var slices:=17
var columns:=5
var atlas_rows:=4
var hybrid:=false
var confidence:=false
const SUN_FUNCTION:="float sunlight_transmission(vec3 position, vec3 sun, float thickness, float local_density) {"
const CACHE_CODE:="""
uniform sampler2D solar_atlas : filter_linear,repeat_disable;
uniform vec2 solar_atlas_size;
uniform float solar_page_resolution=256.0;
uniform float solar_slices=17.0;
uniform float solar_columns=5.0;
vec2 solar_atlas_uv(vec2 uv,float slice) {
	vec2 tile=vec2(mod(slice,solar_columns),floor(slice/solar_columns));
	return (tile*(solar_page_resolution+2.0)+uv*solar_page_resolution+1.0)/solar_atlas_size;
}
float cached_solar_transmission(vec3 position,float thickness) {
	vec2 uv=fract(position.xz/cloud_period_m+cloud_phase);
	float layer=clamp((position.y-cloud_base_m)/thickness,0.0,1.0)*(solar_slices-1.0);
	float low=floor(layer);
	float high=min(low+1.0,solar_slices-1.0);
	float near_depth=textureLod(solar_atlas,solar_atlas_uv(uv,low),0.0).r;
	float far_depth=textureLod(solar_atlas,solar_atlas_uv(uv,high),0.0).r;
	return exp(-mix(near_depth,far_depth,fract(layer)));
}
"""
const BAKE_CODE:="""
uniform float solar_page_resolution=256.0;
uniform float solar_slices=17.0;
uniform float solar_columns=5.0;
void fragment() {
	vec2 pixel=floor(FRAGCOORD.xy);
	float tile_size=solar_page_resolution+2.0;
	vec2 tile=floor(pixel/tile_size);
	float slice=tile.x+tile.y*solar_columns;
	float depth=0.0;
	if (slice<solar_slices) {
		// One texel of wrapped neighbours on every page edge makes
		// linear sampling continuous across the periodic UV seam.
		vec2 uv=(mod(pixel,tile_size)-0.5)/solar_page_resolution;
		float h=slice/(solar_slices-1.0);
		vec3 position=vec3(uv.x*cloud_period_m,cloud_base_m+h*cloud_thickness_m,uv.y*cloud_period_m);
		float light=sunlight_transmission(position,normalize(cloud_sun_direction),cloud_thickness_m,0.0);
		depth=-log(max(light,0.00000001));
	}
	COLOR=vec4(vec3(depth),1.0);
}
"""
const HYBRID_CODE:="""
float solar_atlas_depth(vec2 uv,float slice) {
	return textureLod(solar_atlas,solar_atlas_uv(fract(uv),slice),0.0).r;
}
vec2 solar_atlas_neighbour_range(vec2 uv,float slice,float depth) {
	vec2 offset=vec2(1.0/solar_page_resolution,0.0);
	float a=solar_atlas_depth(uv+offset,slice);
	float b=solar_atlas_depth(uv-offset,slice);
	float c=solar_atlas_depth(uv+offset.yx,slice);
	float d=solar_atlas_depth(uv-offset.yx,slice);
	return vec2(min(depth,min(min(a,b),min(c,d))),max(depth,max(max(a,b),max(c,d))));
}
float sunlight_transmission(vec3 position,vec3 sun,float thickness,float local_density) {
	if (!cloud_atmospheric_volume || !cloud_sculpted_volume || sun.y<=0.0) {
		return sunlight_transmission_exact(position,sun,thickness,local_density);
	}
	vec2 uv=fract(position.xz/cloud_period_m+cloud_phase);
	float layer=clamp((position.y-cloud_base_m)/thickness,0.0,1.0)*(solar_slices-1.0);
	float low=floor(layer);
	float high=min(low+1.0,solar_slices-1.0);
	float near_depth=solar_atlas_depth(uv,low);
	float far_depth=solar_atlas_depth(uv,high);
	float cached=exp(-mix(near_depth,far_depth,fract(layer)));
	vec2 a=solar_atlas_neighbour_range(uv,low,near_depth);
	vec2 b=solar_atlas_neighbour_range(uv,high,far_depth);
	float spread=exp(-0.45*min(a.x,b.x))-exp(-0.45*max(a.y,b.y));
	// This is an empirical local variation estimate, not a rigorous bound.
	// Smooth blending prevents a threshold discontinuity as the wind moves.
	float refine=smoothstep(0.015,0.060,spread);
	if (refine<=0.0) { return cached; }
	float exact=sunlight_transmission_exact(position,sun,thickness,local_density);
	return mix(cached,exact,refine);
}
"""
# The neighbourhood range is baked once (G = min, B = max optical depth over the
# texel and its four periodic neighbours), so the runtime blend reads two texels
# instead of ten. Bilinear filtering of min/max remains an estimate, as before.
const CONFIDENCE_CODE:="""
float sunlight_transmission(vec3 position,vec3 sun,float thickness,float local_density) {
	if (!cloud_atmospheric_volume || !cloud_sculpted_volume || sun.y<=0.0) {
		return sunlight_transmission_exact(position,sun,thickness,local_density);
	}
	vec2 uv=fract(position.xz/cloud_period_m+cloud_phase);
	float layer=clamp((position.y-cloud_base_m)/thickness,0.0,1.0)*(solar_slices-1.0);
	float low=floor(layer);
	float high=min(low+1.0,solar_slices-1.0);
	vec3 a=textureLod(solar_atlas,solar_atlas_uv(uv,low),0.0).rgb;
	vec3 b=textureLod(solar_atlas,solar_atlas_uv(uv,high),0.0).rgb;
	float cached=exp(-mix(a.r,b.r,fract(layer)));
	float spread=exp(-0.45*min(a.g,b.g))-exp(-0.45*max(a.b,b.b));
	float refine=smoothstep(0.015,0.060,spread);
	if (refine<=0.0) { return cached; }
	float exact=sunlight_transmission_exact(position,sun,thickness,local_density);
	return mix(cached,exact,refine);
}
"""
const RANGE_CODE:="""
shader_type canvas_item;
render_mode unshaded,blend_disabled;
uniform sampler2D depth_atlas : filter_nearest,repeat_disable;
uniform float solar_page_resolution=256.0;
uniform float solar_slices=17.0;
uniform float solar_columns=5.0;
float page_depth(vec2 tile,vec2 q) {
	q=mod(q,solar_page_resolution);
	return texelFetch(depth_atlas,ivec2(tile*(solar_page_resolution+2.0)+q+1.0),0).r;
}
void fragment() {
	vec2 pixel=floor(FRAGCOORD.xy);
	float tile_size=solar_page_resolution+2.0;
	vec2 tile=floor(pixel/tile_size);
	vec3 result=vec3(0.0);
	if (tile.x+tile.y*solar_columns<solar_slices) {
		// Border texels map to their wrapped interior twin, like the depth bake.
		vec2 q=mod(mod(pixel,tile_size)-1.0,solar_page_resolution);
		float d=page_depth(tile,q);
		float a=page_depth(tile,q+vec2(1.0,0.0));
		float b=page_depth(tile,q-vec2(1.0,0.0));
		float c=page_depth(tile,q+vec2(0.0,1.0));
		float e=page_depth(tile,q-vec2(0.0,1.0));
		result=vec3(d,min(d,min(min(a,b),min(c,e))),max(d,max(max(a,b),max(c,e))));
	}
	COLOR=vec4(result,1.0);
}
"""

func cached_source(reference:Shader)->String:
	var source:=reference.code
	if source.count(SUN_FUNCTION)!=1: return ""
	if hybrid or confidence:
		if source.count(PHASE_ANCHOR)!=1: return ""
		source=source.replace(SUN_FUNCTION,CACHE_CODE+"\n"+SUN_FUNCTION.replace("sunlight_transmission(","sunlight_transmission_exact("))
		return source.replace(PHASE_ANCHOR,(CONFIDENCE_CODE if confidence else HYBRID_CODE)+"\n"+PHASE_ANCHOR)
	return source.replace(SUN_FUNCTION,CACHE_CODE+"\n"+SUN_FUNCTION+"\n\tif (cloud_atmospheric_volume && cloud_sculpted_volume && sun.y>0.0) { return cached_solar_transmission(position,thickness); }")

func bake_shader(reference:Shader)->Shader:
	var source:=reference.code
	var end:=source.find(PHASE_ANCHOR)
	if end<0: return null
	return make_shader(source.left(end).replace("shader_type sky;","shader_type canvas_item;").replace("render_mode use_half_res_pass;","render_mode unshaded,blend_disabled;")+BAKE_CODE)

func atlas_parameters(material:ShaderMaterial,atlas:SubViewport)->void:
	material.set_shader_parameter("solar_atlas",atlas.get_texture())
	material.set_shader_parameter("solar_atlas_size",Vector2(atlas.size))
	material.set_shader_parameter("solar_page_resolution",float(page_resolution))
	material.set_shader_parameter("solar_slices",float(slices))
	material.set_shader_parameter("solar_columns",float(columns))

func bake_atlas(reference:ShaderMaterial,shader:Shader)->Dictionary:
	var atlas:=SubViewport.new()
	atlas.size=Vector2i(columns*(page_resolution+2),atlas_rows*(page_resolution+2))
	atlas.disable_3d=true
	atlas.use_hdr_2d=true
	root.add_child(atlas)
	var rect:=ColorRect.new()
	rect.size=Vector2(atlas.size)
	var material:=material_variant(reference,shader)
	material.set_shader_parameter("cloud_phase",Vector2.ZERO)
	material.set_shader_parameter("solar_page_resolution",float(page_resolution))
	material.set_shader_parameter("solar_slices",float(slices))
	material.set_shader_parameter("solar_columns",float(columns))
	rect.material=material
	atlas.add_child(rect)
	var rid:=atlas.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	atlas.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	await frames(4)
	var timings:Array[float]=[]
	for i in 4:
		await RenderingServer.frame_post_draw
		timings.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	atlas.render_target_update_mode=SubViewport.UPDATE_DISABLED
	var image:=atlas.get_texture().get_image()
	check(image.get_size()==atlas.size and image.get_format() in [Image.FORMAT_RGBH,Image.FORMAT_RGBAH,Image.FORMAT_RGBF,Image.FORMAT_RGBAF],"Atlas precision and dimensions")
	var range_max:=0.0
	for y in range(0,image.get_height(),8):
		for x in range(0,image.get_width(),8):
			range_max=maxf(range_max,image.get_pixel(x,y).r)
	check(range_max>1.0 and is_finite(range_max),"Atlas optical depth populated")
	var range_gpu:={}
	if confidence:
		var ranged:=await bake_range(atlas)
		range_gpu=Stats.summarize(ranged.timings,4)
		atlas.free()
		atlas=ranged.viewport
		image=atlas.get_texture().get_image()
		var ordered:=true
		for y in range(0,image.get_height(),8):
			for x in range(0,image.get_width(),8):
				var texel:=image.get_pixel(x,y)
				ordered=ordered and texel.g<=texel.r+0.0001 and texel.r<=texel.b+0.0001
		check(ordered,"Baked neighbourhood range brackets the depth")
	return {"viewport":atlas,"gpu":Stats.summarize(timings,4),"range_gpu":range_gpu,"format":image.get_format(),"readback_bytes":image.get_data().size(),"max_depth_sampled":range_max}

# Second pass of the confidence bake: same atlas layout, timed separately so the
# complete cache build is depth bake + range pass.
func bake_range(depth:SubViewport)->Dictionary:
	var atlas:=SubViewport.new()
	atlas.size=depth.size
	atlas.disable_3d=true
	atlas.use_hdr_2d=true
	root.add_child(atlas)
	var rect:=ColorRect.new()
	rect.size=Vector2(atlas.size)
	var material:=ShaderMaterial.new()
	material.shader=make_shader(RANGE_CODE)
	material.set_shader_parameter("depth_atlas",depth.get_texture())
	material.set_shader_parameter("solar_page_resolution",float(page_resolution))
	material.set_shader_parameter("solar_slices",float(slices))
	material.set_shader_parameter("solar_columns",float(columns))
	rect.material=material
	atlas.add_child(rect)
	var rid:=atlas.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	atlas.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	await frames(4)
	var timings:Array[float]=[]
	for i in 4:
		await RenderingServer.frame_post_draw
		timings.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	atlas.render_target_update_mode=SubViewport.UPDATE_DISABLED
	await frames(1)
	return {"viewport":atlas,"timings":timings}

func node_sampler(source:String)->Shader:
	var sampler:=optical_sampler(source)
	if sampler==null: return null
	const POSITION:="vec3 position=vec3(UV.x*cloud_period_m,cloud_base_m+probe_height*cloud_thickness_m,UV.y*cloud_period_m);"
	if sampler.code.count(POSITION)!=1: return null
	var grid:="vec2 probe_uv=(floor(UV*%d.0)+0.5)/%d.0-cloud_phase;"%[page_resolution,page_resolution]
	return make_shader(sampler.code.replace(POSITION,grid+"\n\tvec3 position=vec3(probe_uv.x*cloud_period_m,cloud_base_m+probe_height*cloud_thickness_m,probe_uv.y*cloud_period_m);"))

func compare_atlas_optics(reference:ShaderMaterial,reference_sampler:Shader,cached_sampler:Shader,atlas:SubViewport,heights:Array=SAMPLE_HEIGHTS)->Array[Dictionary]:
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(128,128)
	viewport.disable_3d=true
	viewport.use_hdr_2d=true
	root.add_child(viewport)
	var rect:=ColorRect.new()
	rect.size=Vector2(viewport.size)
	viewport.add_child(rect)
	var baseline:=material_variant(reference,reference_sampler)
	var candidate:=material_variant(reference,cached_sampler)
	atlas_parameters(candidate,atlas)
	var rows:Array[Dictionary]=[]
	for height in heights:
		var images:Array[Image]=[]
		for material in [baseline,candidate]:
			rect.material=material
			material.set_shader_parameter("probe_height",height)
			viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
			await frames(3)
			var image:=viewport.get_texture().get_image()
			check(calibrated_hdr(image),"Calibrated linear HDR sample")
			images.append(image)
		var errors:=optical_errors(images[0],images[1])
		check(not errors.is_empty() and errors.nonfinite==0 and errors.samples==16256,"Finite cache error")
		rows.append({"height":height,"errors":errors})
	viewport.free()
	return rows

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size() not in [1,2] or (args.size()==2 and args[1] not in ["high","hybrid","confidence"]) or RegEx.create_from_string("^res://[.]godot/cloud-solar-atlas-[a-zA-Z0-9_-]+$").search(args[0])==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		quit(1)
		return
	hybrid=args.size()==2 and args[1]=="hybrid"
	confidence=args.size()==2 and args[1]=="confidence"
	if args.size()==2 and args[1]=="high":
		page_resolution=512
		slices=33
		columns=6
		atlas_rows=6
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
	# C8.6 moved the cache into the production sky; this C8.5i/j bench keeps
	# injecting its variants into the pre-C8.6 sky, preserved as a fixture.
	var legacy:=Shader.new()
	legacy.code=FileAccess.get_file_as_string("res://tests/fixtures/cinematic_cloud_sky_c85j.gdshader")
	reference.shader=legacy
	var source:=cached_source(reference.shader)
	var variant:=make_shader(source)
	var bake:=bake_shader(reference.shader)
	var reference_sampler:=optical_sampler(reference.shader.code)
	var cached_sampler:=optical_sampler(source)
	var reference_node_sampler:=node_sampler(reference.shader.code)
	var cached_node_sampler:=node_sampler(source)
	if variant==null or bake==null or reference_sampler==null or cached_sampler==null or reference_node_sampler==null or cached_node_sampler==null:
		quit(1)
		return
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var rows:Array[Dictionary]=[]
	for fixture in [{"coverage":0.43,"elevation":37.0},{"coverage":0.73,"elevation":37.0},{"coverage":0.73,"elevation":12.0}]:
		sun.rotation_degrees=Vector3(-fixture.elevation,35,0)
		check(clouds.set_shape_mode(4) and clouds.set_coverage(fixture.coverage) and clouds.set_time(17.0),"Matched volume geometry")
		clouds.reapply({})
		clouds.tick(1.0,camera.position)
		var projection:=CloudProjection.new()
		check(projection.start(world,clouds._active_texture(),clouds._volume_texture,clouds.period_m(),clouds.base_m(),clouds.thickness_m(),true,true),"Reference optical tile start")
		check(projection.update(sun.global_basis.z.normalized(),fixture.coverage),"Bake requested")
		await frames(24)
		if not projection.state().ready or projection.state().pending:
			quit(1)
			return
		var ground_map:Image=projection.texture().get_image()
		var result:=await bake_atlas(reference,bake)
		var atlas:SubViewport=result.viewport
		result.erase("viewport")
		var phases:Array[Dictionary]=[]
		for clock in [17.0,900.0]:
			check(clouds.set_time(clock),"Wind phase change without cache bake")
			var optics:=await compare_atlas_optics(reference,reference_sampler,cached_sampler,atlas)
			var nodes:=await compare_atlas_optics(reference,reference_node_sampler,cached_node_sampler,atlas,[0.25,0.625,0.875])
			for row in nodes:
				check(row.errors.max[0]<0.003,"Atlas node coordinate and phase parity")
			var candidate:=material_variant(reference,variant)
			atlas_parameters(candidate,atlas)
			if rows.is_empty() and phases.is_empty():
				for material in [candidate,reference]:
					clouds._sky.sky_material=material
					await frames(100)
			var states:Array[Dictionary]=[]
			var images:Array[Image]=[]
			for material in [reference,candidate,reference]:
				clouds._sky.sky_material=material
				var timing:=await _measure(rid)
				check(timing.gpu.samples==SAMPLES,"Complete timing window")
				var img:=root.get_texture().get_image()
				check(img.get_size()==Vector2i(1280,720),"Matched output resolution")
				check(img.save_png(output.path_join("v%d_p%d_%d.png"%[rows.size(),phases.size(),states.size()]))==OK,"Capture")
				images.append(img)
				states.append(timing)
			check(difference(images[0],images[2])<0.0001,"Restored reference image")
			check(clouds._sky.sky_material==reference and projection.texture().get_image().get_data()==ground_map.get_data(),"Reference sky restored and ground cache unchanged")
			phases.append({"clock":clock,"optical_errors":optics,"node_errors":nodes,"states":states,"bracket":Stats.bracket(states[0].gpu.p50_ms,states[1].gpu.p50_ms,states[2].gpu.p50_ms),"changed_fraction":difference(images[0],images[1]),"restored_fraction":difference(images[0],images[2])})
			print("SOLAR ATLAS ",fixture," clock=",clock," ",phases[-1].bracket," image=",phases[-1].changed_fraction)
		atlas.free()
		projection.stop()
		rows.append({"fixture":fixture,"bake":result,"phases":phases})
		var partial:=FileAccess.open(output.path_join("partial.json"),FileAccess.WRITE)
		if partial!=null:
			partial.store_string(JSON.stringify(rows,"\t"))
			partial.close()
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"checks":checks,"failures":failures,"hybrid":hybrid,"confidence":confidence,"device":RenderingServer.get_video_adapter_name(),"output":[1280,720],"nominal_3d":[1920,1080],"page_resolution":page_resolution,"slices":slices,"atlas_size":[columns*(page_resolution+2),atlas_rows*(page_resolution+2)],"rows":rows},"\t"))
	report.close()
	clouds.stop()
	world.queue_free()
	await process_frame
	print("Cloud solar atlas: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
