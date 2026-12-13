extends "res://tests/cinematic_native_shadow_probe.gd"
## Native raster shadow receiver with constant macro coverage but opposing 3D densities.

func _run() -> void:
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		_fail("Forward+ required")
		return
	output=_output_path()
	if output.is_empty() or DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)!=OK:
		_fail("Fresh output required")
		return
	_build_scene()
	var macro:=Image.create(2,2,false,Image.FORMAT_R8)
	macro.fill(Color(0.55,0,0))
	var macro_texture:=ImageTexture.create_from_image(macro)
	_make_caster("plane_solid")
	var material:=ShaderMaterial.new()
	material.shader=preload("res://systems/lighting/cinematic_cloud_native_shadow.gdshader")
	material.set_shader_parameter("cloud_field",macro_texture)
	material.set_shader_parameter("cloud_coverage",0.48)
	material.set_shader_parameter("cloud_period_m",1600.0)
	material.set_shader_parameter("cloud_altitude_m",86.0)
	material.set_shader_parameter("cloud_base_m",36.0)
	material.set_shader_parameter("cloud_thickness_m",100.0)
	material.set_shader_parameter("cloud_sun_direction",SUN_VECTOR.normalized())
	caster.material_override=material
	var cases:Array[Dictionary]=[]
	for name in ["reference","low","high","restored"]:
		var enabled:bool=name in ["low","high"]
		material.set_shader_parameter("cloud_volume_shape",enabled)
		if enabled:
			var slice:=Image.create(2,2,false,Image.FORMAT_R8)
			slice.fill(Color.WHITE if name=="high" else Color.BLACK)
			var volume:=ImageTexture3D.new()
			if volume.create(Image.FORMAT_R8,2,2,2,false,[slice,slice])!=OK:
				_fail("Volume fixture failed")
				return
			material.set_shader_parameter("cloud_volume",volume)
		sun.shadow_enabled=false
		var off:=await _capture()
		sun.shadow_enabled=true
		var on:=await _capture()
		if off==null or on==null or on.save_png(output.path_join(name+".png"))!=OK:
			_fail("Capture failed")
			return
		var result:=_measure("plane_solid" if name=="high" else "no_caster",off,on)
		result["case"]=name
		cases.append(result)
	var passed:=true
	for result in cases: passed=passed and result.pass
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		_fail("Report failed")
		return
	report.store_string(JSON.stringify({"device":RenderingServer.get_video_adapter_name(),"cases":cases,"passed":passed},"\t"))
	report.close()
	print("VOLUME SHADOW GPU ",passed," ",cases)
	quit(0 if passed else 1)
