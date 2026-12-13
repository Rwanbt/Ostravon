extends "res://tests/cinematic_native_shadow_probe.gd"
const Receivers=preload("res://systems/lighting/cinematic_cloud_receivers.gd")

func _run()->void:
	output=_output_path()
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or output.is_empty() or DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)!=OK:
		_fail("Fresh GPU output required")
		return
	_build_scene()
	var ground:MeshInstance3D
	for child in viewport.get_children():
		if child is MeshInstance3D: ground=child
	if ground==null:
		_fail("Ground unavailable")
		return
	var material:=solid.duplicate() as StandardMaterial3D
	material.cull_mode=BaseMaterial3D.CULL_BACK
	var adapter:=Receivers.new()
	var variant:=adapter._variant(material,false)
	if variant==null:
		_fail("Receiver adapter rejected")
		return
	var opacity:=Image.create(2,2,false,Image.FORMAT_R8)
	opacity.fill(Color(0.5,0,0))
	variant.set_shader_parameter("cloud_projection",ImageTexture.create_from_image(opacity))
	variant.set_shader_parameter("cloud_cached_projection",true)
	variant.set_shader_parameter("cloud_sun_direction",SUN_VECTOR.normalized())
	variant.set_shader_parameter("cloud_projection_sun",SUN_VECTOR.normalized())
	ground.material_override=variant
	_make_caster("cube_shadow_only")
	sun.shadow_enabled=false
	variant.set_shader_parameter("cloud_shadow_strength",0.0)
	var clear:=await _capture()
	variant.set_shader_parameter("cloud_shadow_strength",0.85)
	var cloudy:=await _capture()
	sun.shadow_enabled=true
	var shaded:=await _capture()
	if clear==null or cloudy==null or shaded==null:
		_fail("Solar captures failed")
		return
	var solar_drop:=_luma(clear.get_pixel(256,256))-_luma(cloudy.get_pixel(256,256))
	var geometric:=_measure("cube_shadow_only",cloudy,shaded)
	sun.hide()
	var lamp:=OmniLight3D.new()
	lamp.position=Vector3(0,4,0)
	lamp.omni_range=22.0
	lamp.light_energy=3.0
	viewport.add_child(lamp)
	variant.set_shader_parameter("cloud_shadow_strength",0.0)
	var lamp_clear:=await _capture()
	variant.set_shader_parameter("cloud_shadow_strength",0.85)
	var lamp_cloud:=await _capture()
	if lamp_clear==null or lamp_cloud==null:
		_fail("Local light captures failed")
		return
	var lamp_delta:=0.0
	for y in range(220,292):
		for x in range(220,292):
			lamp_delta=maxf(lamp_delta,absf(_luma(lamp_clear.get_pixel(x,y))-_luma(lamp_cloud.get_pixel(x,y))))
	var lamp_visible:=_luma(lamp_clear.get_pixel(256,256))>0.15
	var checks:Dictionary={"solar_attenuation":solar_drop>0.04,"geometry_shadow":geometric.pass,"local_light_unchanged":lamp_delta<=1.0/255.0 and lamp_visible}
	for pair in [["clear",clear],["cloudy",cloudy],["geometry",shaded],["lamp_clear",lamp_clear],["lamp_cloud",lamp_cloud]]:
		if pair[1].save_png(output.path_join(pair[0]+".png"))!=OK:
			_fail("Image write failed")
			return
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		_fail("Report failed")
		return
	report.store_string(JSON.stringify({"device":RenderingServer.get_video_adapter_name(),"checks":checks,"solar_drop":solar_drop,"geometry":geometric,"lamp_max_delta":lamp_delta},"\t"))
	report.close()
	print("CLOUD RECEIVER LIGHT ",checks," solar_drop=",solar_drop," lamp_delta=",lamp_delta)
	quit(0 if not checks.values().has(false) else 1)
