extends SceneTree
const Cold=preload("res://systems/lighting/cinematic_cold.gd")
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
	check(absf(Cold.dew_point(20.0,0.5)-9.26)<0.1,"Magnus dew point")
	check(is_equal_approx(Cold.dew_point(-10,1.0),-10.0),"Saturated air")
	check(Cold.targets(20,18,0.5,1.0)==Vector3.ZERO,"Warm dry surface")
	var wet:=Cold.targets(20,5,0.8,0.0)
	check(wet.x==0.0 and wet.y==0.0 and wet.z>0.9,"Condensation above freezing")
	var frozen:=Cold.targets(-4,-9,0.95,1.0)
	check(frozen.x==1.0 and frozen.y>0.9 and frozen.z==0.0,"Snow and frost")
	var c:=Cold.new()
	c.tick(40,-5,-5,0.7,1.0)
	check(is_equal_approx(c.cover.x,1.0-exp(-1.0)),"Snow accumulation")
	var preserved:=c.cover.x
	c.tick(120,-5,-5,0.5,0.0)
	check(is_equal_approx(c.cover.x,preserved),"Snow persists after snowfall stops")
	c.tick(90,10,10,0.5,0.0)
	check(is_equal_approx(c.cover.x,preserved*exp(-1.0)),"Thaw")
	c.seed(Vector3.ZERO)
	var d:=Cold.new()
	c.tick(15,-4,-9,0.95,1.0)
	for i in 150: d.tick(0.1,-4,-9,0.95,1.0)
	check(c.cover.distance_to(d.cover)<0.0001,"Time step independence")
	var old:=Profile.defaults()
	for key in Profile.COLD_FIELDS+Profile.SNOW_FIELDS+Profile.RELIEF_FIELDS+Profile.MELT_FIELDS+Profile.SPLASH_FIELDS+Profile.DAYLIGHT_FIELDS+Profile.SENESCENCE_FIELDS: old.erase(key)
	old.vegetation=true
	var migrated:=Profile.migrate_v7(old)
	check(not migrated.is_empty() and migrated.vegetation and not migrated.cold_enabled,"Migrate previous profile")
	migrated.relative_humidity=1.2
	check(Profile.normalized(migrated).is_empty(),"Humidity bounds")
	print("COLD: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
