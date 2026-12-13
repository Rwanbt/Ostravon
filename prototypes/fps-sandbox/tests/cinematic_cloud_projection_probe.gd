extends "res://tests/cinematic_native_shadow_probe.gd"
const CloudProjection=preload("res://systems/lighting/cinematic_cloud_projection.gd")
const Volume=preload("res://systems/lighting/cinematic_cloud_volume.gd")

func _run()->void:
	output=_output_path()
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or output.is_empty() or DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)!=OK:
		_fail("Fresh GPU output required")
		return
	_build_scene()
	var macro:=Image.create(2,2,false,Image.FORMAT_R8)
	macro.fill(Color(0.55,0,0))
	var field_texture:=ImageTexture.create_from_image(macro)
	_make_caster("plane_solid")
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://systems/lighting/cinematic_cloud_native_shadow.gdshader")
	for pair in [["cloud_field",field_texture],["cloud_coverage",0.48],["cloud_period_m",1600.0],["cloud_altitude_m",86.0],["cloud_base_m",36.0],["cloud_thickness_m",100.0],["cloud_sun_direction",SUN_VECTOR.normalized()],["cloud_volume_shape",true]]:
		mat.set_shader_parameter(pair[0],pair[1])
	caster.material_override=mat
	var cases:Array[Dictionary]=[]
	for fixture in [{"name":"low","sculpted":false,"atmospheric":false},{"name":"high","sculpted":false,"atmospheric":false},{"name":"low","sculpted":true,"atmospheric":false},{"name":"high","sculpted":true,"atmospheric":false},{"name":"low","sculpted":true,"atmospheric":true},{"name":"high","sculpted":true,"atmospheric":true}]:
		var name:String=fixture.name
		var sculpted:bool=fixture.sculpted
		var atmospheric:bool=fixture.atmospheric
		var period:=9600.0 if atmospheric else 1600.0
		var base:=720.0 if atmospheric else 36.0
		var thickness:=360.0 if atmospheric else 100.0
		mat.set_shader_parameter("cloud_period_m",period)
		mat.set_shader_parameter("cloud_base_m",base)
		mat.set_shader_parameter("cloud_thickness_m",thickness)
		mat.set_shader_parameter("cloud_altitude_m",base+thickness*0.5)
		mat.set_shader_parameter("cloud_atmospheric_volume",atmospheric)
		mat.set_shader_parameter("cloud_sculpted_volume",sculpted)
		var slice:=Image.create(2,2,false,Image.FORMAT_R8)
		slice.fill(Color.WHITE if name=="high" else Color.BLACK)
		var volume:=ImageTexture3D.new()
		if volume.create(Image.FORMAT_R8,2,2,2,false,[slice,slice])!=OK:
			_fail("Volume fixture failed")
			return
		mat.set_shader_parameter("cloud_volume",volume)
		var projection:=CloudProjection.new()
		if not projection.start(root,field_texture,volume,period,base,thickness,sculpted,atmospheric) or not projection.update(SUN_VECTOR,0.48):
			_fail("Projection init failed")
			return
		for i in 12: await RenderingServer.frame_post_draw
		var map:=projection.texture()
		if map==null:
			_fail("Projection not ready")
			return
		var opacity:=map.get_image().get_pixel(128,128).r
		projection.update(SUN_VECTOR,0.48)
		mat.set_shader_parameter("cloud_cached_projection",false)
		var direct:=await _capture()
		mat.set_shader_parameter("cloud_projection",map)
		mat.set_shader_parameter("cloud_cached_projection",true)
		var cached:=await _capture()
		if direct==null or cached==null:
			_fail("Capture failed")
			return
		var changed:=0
		for y in SIZE.y:
			for x in SIZE.x:
				changed+=int(absf(_luma(direct.get_pixel(x,y))-_luma(cached.get_pixel(x,y)))>0.02)
		var fraction:=float(changed)/(SIZE.x*SIZE.y)
		var passed:bool=fraction<0.01 and (opacity>0.5 if name=="high" else opacity<0.5) and projection.state().updates==1 and projection.state().sculpted==sculpted and projection.state().atmospheric==atmospheric
		var previous_sun:=projection.published_sun()
		var new_sun:=Vector3(0.3,1.0,0.2).normalized()
		projection.update(new_sun,0.52)
		var preserved:bool=projection.texture()==map and projection.state().ready and projection.state().pending and projection.published_sun()==previous_sun
		for i in 12: await RenderingServer.frame_post_draw
		var swapped:bool=projection.texture()!=map and projection.state().ready and not projection.state().pending and projection.published_sun().is_equal_approx(new_sun)
		passed=passed and preserved and swapped
		cases.append({"case":name,"sculpted":sculpted,"atmospheric":atmospheric,"opacity":opacity,"changed_fraction":fraction,"updates":projection.state().updates,"preserved":preserved,"swapped":swapped,"pass":passed})
		direct.save_png(output.path_join(("atmospheric_" if atmospheric else ("sculpted_" if sculpted else ""))+name+"_direct.png"))
		cached.save_png(output.path_join(("atmospheric_" if atmospheric else ("sculpted_" if sculpted else ""))+name+"_cached.png"))
		mat.set_shader_parameter("cloud_cached_projection",false)
		mat.set_shader_parameter("cloud_projection",null)
		projection.stop()
	var passed:=true
	for c in cases: passed=passed and c.pass
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		_fail("Report failed")
		return
	report.store_string(JSON.stringify({"device":RenderingServer.get_video_adapter_name(),"cases":cases,"passed":passed},"\t"))
	report.close()
	print("CLOUD PROJECTION GPU ",passed," ",cases)
	quit(0 if passed else 1)
