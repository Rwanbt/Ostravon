extends SceneTree
const Lighting=preload("res://systems/lighting/cinematic_lighting.gd")
var failures:=0
var checks:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func _initialize()->void:
	_run.call_deferred()
func _run()->void:
	var world:=WorldEnvironment.new()
	var original:=Environment.new()
	var sky:=Sky.new()
	sky.sky_material=ProceduralSkyMaterial.new()
	original.sky=sky
	world.environment=original
	root.add_child(world)
	var sun:=DirectionalLight3D.new()
	root.add_child(sun)
	sun.rotation_degrees=Vector3(-42,10,0)
	var transform_before:=sun.transform
	var energy_before:=sun.light_energy
	var d:=Lighting.new()
	d.zones=[{"bounds":AABB(Vector3(-2,0,-2),Vector3(4,4,4)),"margin":1.5,"priority":1,"exposure_ev":0.45,"fog_multiplier":1.0}]
	check(not d.start(world,sun,3,true),"invalid preset")
	check(d.start(world,sun,0,true),"start")
	check(world.environment!=original and world.environment.sky!=sky,"owned sky")
	check(not d.start(world,sun,0,true),"reentry rejected")
	check(d.select(2,2.0),"transition requested")
	check(d.tick(1.0,Vector3(0,1.5,0)),"midpoint")
	check(is_equal_approx(d.state().profile.sun_elevation,24.5),"smooth midpoint")
	check(d.state().zone.exposure_ev>0.0 and d.state().zone.exposure_ev<0.45,"zone adaptation")
	check(d.tick(1.0,Vector3(0,1.5,0)),"end")
	check(is_equal_approx(d.state().profile.sun_elevation,12.0),"target reached")
	check(d.state().exposure>1.10,"exposure adapted")
	check(d.tick(5.0,Vector3(10,1.5,10)) and d.state().zone.exposure_ev<0.01,"outside recovers")
	check(not d.select(1,NAN) and not d.tick(-1,Vector3.ZERO),"invalid delta")
	check(d.select(1,0) and is_equal_approx(d.state().profile.sun_energy,0.65),"immediate preset")
	d.stop()
	check(world.environment==original and original.sky==sky,"environment restored")
	check(sun.transform.is_equal_approx(transform_before) and is_equal_approx(sun.light_energy,energy_before),"sun restored")
	check(d.start(world,sun,1,false) and not world.environment.volumetric_fog_enabled,"mobile fallback")
	d.stop()
	check(world.environment==original,"repeat restore")
	d.landscape_scale=true
	check(d.start(world,sun,1,true),"landscape profile")
	check(is_equal_approx(world.environment.volumetric_fog_length,240.0),"landscape range")
	check(is_equal_approx(world.environment.fog_density,0.00228),"distance-scaled fog")
	check(d.set_key_fill_profile(true) and is_equal_approx(world.environment.ambient_light_energy,0.85*0.96),"Overcast key fill remains soft")
	check(d.select(0,0.0) and is_equal_approx(world.environment.ambient_light_energy,0.65*0.76) and is_equal_approx(sun.light_energy,1.85*1.08),"Clear key fill ratio")
	check(d.select(2,2.0) and d.tick(1.0,Vector3.ZERO) and d.key_fill_profile,"Key fill survives transition")
	check(d.select(1,0.0) and d.set_key_fill_profile(false) and is_equal_approx(world.environment.ambient_light_energy,0.85) and is_equal_approx(sun.light_energy,0.65),"Key fill reference restored")
	var contact_before:=world.environment.ssao_enabled
	var radius_before:=world.environment.ssao_radius
	check(d.set_depth_profile(true) and d.depth_profile and world.environment.ssao_enabled,"Depth/contact profile enabled")
	check(is_equal_approx(world.environment.fog_aerial_perspective,0.62) and is_equal_approx(world.environment.ssao_radius,0.65),"Depth profile properties")
	check(d.select(1,0) and d.depth_profile and world.environment.ssao_enabled,"Depth persists through weather selection")
	check(d.set_depth_profile(false) and world.environment.ssao_enabled==contact_before and is_equal_approx(world.environment.ssao_radius,radius_before),"Contact resource restored")
	check(is_equal_approx(world.environment.fog_aerial_perspective,0.28) and is_equal_approx(world.environment.fog_density,0.00228),"Aerial reference restored")
	var baseline_saturation:=world.environment.adjustment_saturation
	var baseline_adjustments:=world.environment.adjustment_enabled
	check(d.set_soft_grade(true) and d.soft_grade_active(),"grade enable")
	check(is_equal_approx(world.environment.tonemap_agx_contrast,1.10) and is_equal_approx(world.environment.adjustment_saturation,1.06),"grade properties")
	check(d.select(2,0.0) and is_equal_approx(world.environment.tonemap_agx_contrast,1.10),"grade survives preset transition")
	check(d.set_soft_grade(false) and not d.soft_grade_active(),"grade disable")
	check(is_equal_approx(world.environment.tonemap_agx_contrast,1.25) and is_equal_approx(world.environment.adjustment_saturation,baseline_saturation) and world.environment.adjustment_enabled==baseline_adjustments,"grade restore")
	check(d.set_soft_grade(true),"grade reenable")
	d.stop()
	check(world.environment==original and not d.soft_grade_active(),"landscape and grade restore")
	world.free()
	sun.free()
	print("CINEMATIC LIGHTING "," ",checks-failures," passed, ",failures," failed")
	quit(1 if failures>0 else 0)
