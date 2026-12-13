extends SceneTree
const Climate=preload("res://systems/lighting/cinematic_climate.gd")
const Profile=preload("res://labs/shader_light_weather_lab/lab_profile.gd")
const Store=preload("res://labs/shader_light_weather_lab/profile_store.gd")
var checks:=0
var failures:=0
func _initialize()->void: _run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func _run()->void:
	var c:=Climate.new()
	c.tick(15,1,15,90)
	check(is_equal_approx(c.surfaces,1.0-exp(-1.0)),"Surface wetting time constant")
	check(c.soil<c.surfaces and c.soil>0.0,"Soil wets more slowly")
	var d:=Climate.new()
	for i in 150: d.tick(0.1,1,15,90)
	check(is_equal_approx(c.soil,d.soil) and is_equal_approx(c.surfaces,d.surfaces),"Independent of time step")
	var previous:=c.surfaces
	c.tick(90,0,15,90)
	check(is_equal_approx(c.surfaces,previous*exp(-1.0)),"Drying exponential")
	c.seed(1,1)
	c.tick(90,0,15,90)
	check(c.soil>c.surfaces,"Soil retains moisture longer")
	c.tick(99999,0,15,90)
	check(c.soil==0.0 and c.surfaces==0.0,"Dry convergence")
	c.tick(99999,1,15,90)
	check(c.soil==1.0 and c.surfaces==1.0,"Saturation bounded")
	c.tick(-1,0,15,90)
	check(c.soil==1.0 and c.surfaces==1.0,"Negative delta rejected")
	var data:=Profile.defaults()
	for key in Profile.CLIMATE_FIELDS+Profile.RAIN_FIELDS+Profile.PUDDLE_FIELDS: data.erase(key)
	var migrated:=Profile.migrate_v1(data)
	check(not migrated.is_empty() and not migrated.rain_simulation and migrated.surface_wetness==0.0,"Old profile dry defaults")
	var path:="res://.godot/climate-profile-test-%d"%Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(path)
	var file:=FileAccess.open(path.path_join("Old.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"version":1,"settings":data}))
	file.close()
	var store:=Store.new(path)
	check(not store.load_profile("Old").is_empty(),"Read existing version 1 profile")
	migrated.rain_rate=0.8
	migrated.rain_simulation=true
	migrated.surface_wetness=0.4
	check(store.save("Old",migrated,true) and is_equal_approx(store.load_profile("Old").surface_wetness,0.4),"Current version write/read")
	store.remove("Old")
	DirAccess.remove_absolute(path)
	var version3:=Profile.defaults()
	for key in Profile.PUDDLE_FIELDS: version3.erase(key)
	version3.wetness=0.8
	var migrated3:=Profile.migrate_v3(version3)
	check(not migrated3.is_empty() and not migrated3.puddles and is_equal_approx(migrated3.wetness,0.8),"Version 3 migration retains moisture")
	version3["unknown"]=1
	check(Profile.migrate_v3(version3).is_empty(),"Reject malformed previous profile")
	print("CLIMATE "," ",checks-failures," passed, ",failures," failed")
	quit(0 if failures==0 else 1)
