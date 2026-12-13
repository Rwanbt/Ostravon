extends SceneTree
const Rain=preload("res://systems/lighting/cinematic_rain.gd")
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
	var rain:=Rain.new()
	var parent:=Node3D.new()
	root.add_child(parent)
	check(rain.start(parent) and not rain.start(parent),"Exclusive attachment")
	check(not rain.state().active and rain.state().count==0,"Disabled by default")
	check(rain.configure(true,0.5,8192,Vector2(3,0),7,0.55,true) and rain.state().count==4096,"Bounded density")
	check(not rain.configure(true,1.1,8192,Vector2.ZERO,7,0.55,true) and rain.state().count==4096,"Reject invalid rate")
	check(not rain.configure(true,1,8193,Vector2.ZERO,7,0.55,true),"Reject invalid quality")
	rain.tick(1.0,Vector3.ZERO)
	check(rain._travel==Vector2(3,0) and rain._fall==7.0,"World travel integration")
	rain.configure(true,0.5,8192,Vector2(-1,0),9,0.55,true)
	check(rain._travel==Vector2(3,0) and rain._fall==7.0,"Wind and speed edits preserve position")
	rain.tick(1.0,Vector3(10,0,0))
	check(rain._travel==Vector2(2,0) and rain._fall==16.0,"Movement does not drag rain")
	check(Rain.roof_blocks(Vector3(0,1,0),Vector3(0,-7,0)),"Vertical shelter")
	check(not Rain.roof_blocks(Vector3(0,5,0),Vector3(0,-7,0)),"Above roof")
	check(not Rain.roof_blocks(Vector3(0,1,5),Vector3(0,-7,0)),"Exterior")
	check(Rain.roof_blocks(Vector3(0,1,3),Vector3(0,-7,7)),"Wind-dependent upstream roof")
	check(not Rain.roof_blocks(Vector3(0,1,0),Vector3(20,-7,0)),"Wind-driven ingress")
	check(rain.configure(false,1,16384,Vector2.ZERO,7,0.55,true) and rain.state().count==0 and not rain.state().active,"Disable draw")
	rain.stop()
	check(parent.get_child_count()==0,"Cleanup")
	var old:=Profile.defaults()
	for key in Profile.RAIN_FIELDS+Profile.PUDDLE_FIELDS+Profile.RIPPLE_FIELDS+Profile.RUNOFF_FIELDS+Profile.VEGETATION_FIELDS+Profile.COLD_FIELDS+Profile.SNOW_FIELDS+Profile.RELIEF_FIELDS+Profile.MELT_FIELDS+Profile.SPLASH_FIELDS+Profile.DAYLIGHT_FIELDS+Profile.SENESCENCE_FIELDS: old.erase(key)
	var migrated:=Profile.migrate_v2(old)
	check(not migrated.is_empty() and not migrated.rain_visible and migrated.rain_quality==8192,"Version 2 defaults")
	old.rain_rate=0.8
	check(is_equal_approx(Profile.migrate_v2(old).rain_rate,0.8),"Preserve previous rain rate")
	parent.free()
	print("RAIN "," ",checks-failures," passed, ",failures," failed")
	quit(0 if failures==0 else 1)
