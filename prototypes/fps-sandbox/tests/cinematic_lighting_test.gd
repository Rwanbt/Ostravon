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
	d.stop()
	check(world.environment==original,"landscape restore")
	world.free()
	sun.free()
	print("CINEMATIC LIGHTING ",checks," checks, ",failures," failures")
	quit(1 if failures>0 else 0)
