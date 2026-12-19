extends SceneTree
const Snow=preload("res://systems/lighting/cinematic_snow.gd")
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
	var parent:=Node3D.new()
	root.add_child(parent)
	var snow:=Snow.new()
	var rain:=Rain.new()
	check(snow.start(parent) and rain.start(parent),"Separate batches")
	check(not snow.state().active and snow.state().count==0,"Disabled default")
	check(snow.configure(true,0.5,8192,Vector2(1,0),1.2,0.8,true),"Snow settings")
	check(snow.state().count==4096,"Density")
	check(not snow.configure(true,1.0,8192,Vector2.ZERO,7.0,0.8,true),"Reject rain speed for snow")
	check(rain.configure(true,0.25,8192,Vector2.ZERO,7.0,0.55,true) and rain.state().count==2048,"Rain unchanged")
	snow.tick(1.0,Vector3.ZERO)
	check(is_equal_approx(snow._fall,1.2) and snow._travel==Vector2(1,0),"Integrated travel")
	snow.configure(true,0.5,8192,Vector2(-1,0),2.0,0.8,true)
	check(is_equal_approx(snow._fall,1.2) and snow._travel==Vector2(1,0),"No jump on edits")
	snow.tick(32.0,Vector3(10,0,0))
	check(is_equal_approx(snow._fall,1.2),"Bounded seamless fall clock")
	check(snow.configure(false,1.0,8192,Vector2.ZERO,1.2,0.8,true) and not snow.state().active and rain.state().active,"Independent disable")
	snow.stop()
	rain.stop()
	check(parent.get_child_count()==0,"Cleanup")
	var old:=Profile.defaults()
	for key in Profile.SNOW_FIELDS+Profile.RELIEF_FIELDS+Profile.MELT_FIELDS+Profile.SPLASH_FIELDS+Profile.DAYLIGHT_FIELDS+Profile.SENESCENCE_FIELDS: old.erase(key)
	old.snowfall=0.8
	var migrated:=Profile.migrate_v8(old)
	check(not migrated.is_empty() and not migrated.snow_visible and is_equal_approx(migrated.snowfall,0.8),"Preserve v8 snowfall")
	var version9:=Profile.defaults()
	for key in Profile.RELIEF_FIELDS+Profile.MELT_FIELDS+Profile.SPLASH_FIELDS+Profile.DAYLIGHT_FIELDS+Profile.SENESCENCE_FIELDS: version9.erase(key)
	version9.snow_visible=true
	var migrated9:=Profile.migrate_v9(version9)
	check(not migrated9.is_empty() and migrated9.snow_visible and not migrated9.snow_relief,"Previous profile remains opt-in")
	migrated9.snow_relief_depth=0.13
	check(Profile.normalized(migrated9).is_empty(),"Visual thickness bounded")
	parent.free()
	print("SNOW: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
