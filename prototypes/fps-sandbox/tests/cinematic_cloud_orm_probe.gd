extends "res://tests/cinematic_native_shadow_probe.gd"
const Receivers=preload("res://systems/lighting/cinematic_cloud_receivers.gd")

## Close-up comparison of actual ORM textures under two camera/light angles.
## Full image metrics include background; report the central patch separately.
func _run()->void:
	output=_output_path()
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or output.is_empty() or DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)!=OK:
		_fail("Fresh GPU output required")
		return
	_build_scene()
	for child in viewport.get_children():
		if child is MeshInstance3D: child.free()
	sun.shadow_enabled=false
	camera.size=3.0
	var sphere:=SphereMesh.new()
	sphere.radius=1.0
	sphere.height=2.0
	sphere.radial_segments=96
	sphere.rings=48
	var mesh:=MeshInstance3D.new()
	mesh.mesh=sphere
	viewport.add_child(mesh)
	var adapter:=Receivers.new()
	var opacity:=Image.create(2,2,false,Image.FORMAT_R8)
	opacity.fill(Color(0.65,0,0))
	var map:=ImageTexture.create_from_image(opacity)
	var results:Array[Dictionary]=[]
	for kind in ["rock_natural","steel_plate"]:
		var base:=load("res://assets/materials/runtime_candidates/%s/material.tres"%kind) as ORMMaterial3D
		if base==null:
			_fail("Actual ORM asset unavailable")
			return
		base=base.duplicate(false) as ORMMaterial3D
		if kind=="rock_natural": base.uv1_scale=Vector3.ONE
		var local:=ShaderMaterial.new()
		local.shader=Receivers.ROCK_SHADER
		Receivers.copy_orm(base,local)
		var variant:=adapter._variant(base,false)
		if variant==null or variant.get_shader_parameter("orm_albedo")!=base.albedo_texture or variant.get_shader_parameter("orm_normal")!=base.normal_texture or variant.get_shader_parameter("orm_packed")!=base.orm_texture:
			_fail("Original PBR map identity not preserved")
			return
		variant.set_shader_parameter("cloud_projection",map)
		variant.set_shader_parameter("cloud_cached_projection",true)
		for angle in range(2):
			camera.look_at_from_position(Vector3(3,2,4) if angle==0 else Vector3(-3,1,4),Vector3.ZERO)
			var solar:=Vector3(0.7,1.0,0.8).normalized() if angle==0 else Vector3(-0.2,0.65,1.0).normalized()
			sun.look_at_from_position(solar*10,Vector3.ZERO)
			variant.set_shader_parameter("cloud_sun_direction",solar)
			variant.set_shader_parameter("cloud_projection_sun",solar)
			mesh.material_override=base
			var native:=await _capture()
			mesh.material_override=local
			var shared_native:=await _capture()
			mesh.material_override=variant
			variant.set_shader_parameter("cloud_shadow_strength",0.0)
			var adapted:=await _capture()
			variant.set_shader_parameter("cloud_shadow_strength",0.85)
			var cloudy:=await _capture()
			if native==null or adapted==null or cloudy==null:
				_fail("Close-up capture failed")
				return
			var absolute_error:=0.0
			var shared_error:=0.0
			var drop:=0.0
			var n:=0
			for y in range(136,376):
				for x in range(136,376):
					var a:=_luma(native.get_pixel(x,y))
					var b:=_luma(adapted.get_pixel(x,y))
					absolute_error+=absf(a-b)
					shared_error+=absf(a-_luma(shared_native.get_pixel(x,y)))
					drop+=b-_luma(cloudy.get_pixel(x,y))
					n+=1
			var mean_error:=absolute_error/n
			var mean_drop:=drop/n
			for pair in [["native",native],["shared_native",shared_native],["adapted",adapted],["cloudy",cloudy]]:
				if pair[1].save_png(output.path_join("%s_%d_%s.png"%[kind,angle,pair[0]]))!=OK:
					_fail("Capture write failed")
					return
			results.append({"material":kind,"angle":angle,"mean_abs_luma_error":mean_error,"mean_shared_native_error":shared_error/n,"mean_cloud_drop":mean_drop,"pass":mean_error<0.08 and shared_error/n<0.08 and mean_drop>0.015})
			print(results[-1])
	var report:=FileAccess.open(output.path_join("report.json"),FileAccess.WRITE)
	if report==null:
		_fail("Report failed")
		return
	report.store_string(JSON.stringify({"device":RenderingServer.get_video_adapter_name(),"cases":results},"\t"))
	report.close()
	var passed:=true
	for result in results: passed=passed and result.pass
	quit(0 if passed else 1)
