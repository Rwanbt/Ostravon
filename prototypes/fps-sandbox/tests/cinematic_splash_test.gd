extends SceneTree
const Splash=preload("res://systems/lighting/cinematic_splash.gd")
const Terrain=preload("res://labs/material_lab/cinematic_landscape_terrain.gd")
const Profile=preload("res://labs/shader_light_weather_lab/lab_profile.gd")
var checks:=0
var failures:=0
func _initialize()->void: _run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func _run()->void:
	var parent:=Node3D.new()
	root.add_child(parent)
	var s:=Splash.new()
	check(s.start(parent) and not s.start(parent),"Exclusive attachment")
	check(not s.state().active and not s.state().height_ready,"Lazy disabled state")
	check(s.configure(true,1.0,32,1.0,0.7,Vector2.ZERO,7.0,true,0.0,true,31.9,true),"Enable")
	check(s.state().slots==3072 and s.state().height_ready,"Bounded batch and height cache")
	check(not s.configure(true,1.0,33,1.0,0.7,Vector2.ZERO,7.0,true,0.0,true,0.0,true),"Reject invalid grid")
	s.tick(0.2,Vector3(-16,1,15))
	check(is_equal_approx(float(s.state().phase),0.1),"Phase wrap")
	var height_error:=0.0
	var image:=s._height_map.get_image()
	for z in range(-50,51,5):
		for x in range(-50,51,5):
			height_error=maxf(height_error,absf(image.get_pixel(x+50,z+50).r-Terrain.height_at(x,z)))
	check(height_error<0.00001,"Height samples match mesh")
	var p:=Vector2(-16.25,15.75)
	check(is_equal_approx(Splash.ground_height(p),0.50*Terrain.height_at(-16,16)+0.25*Terrain.height_at(-16,15)+0.25*Terrain.height_at(-17,16)),"Second triangle interpolation")
	check(s.configure(true,0.5,16,0.8,0.7,Vector2.ZERO,7.0,true,0.0,false,1.4,true),"Freeze")
	s.tick(1.0,Vector3.ZERO)
	check(s.state().slots==768 and is_equal_approx(float(s.state().phase),1.4),"Frozen low budget")
	check(s.configure(true,0.0,16,1.0,1.0,Vector2.ZERO,7.0,true,0.0,true,0.0,false) and not s.state().active and s.state().slots==0,"No rain no draw")
	s.stop()
	check(parent.get_child_count()==0,"Cleanup")
	var old:=Profile.defaults()
	for key in Profile.SPLASH_FIELDS+Profile.DAYLIGHT_FIELDS+Profile.SENESCENCE_FIELDS: old.erase(key)
	old.melt_enabled=true
	var migrated:=Profile.migrate_v11(old)
	check(not migrated.is_empty() and migrated.melt_enabled and not migrated.splash_visible,"Version 11 migration")
	parent.free()
	print("SPLASH: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
