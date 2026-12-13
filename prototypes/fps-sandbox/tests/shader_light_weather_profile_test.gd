extends SceneTree
const Profile=preload("res://labs/shader_light_weather_lab/lab_profile.gd")
const Store=preload("res://labs/shader_light_weather_lab/profile_store.gd")
const Director=preload("res://systems/lighting/cinematic_lighting.gd")
const Clouds=preload("res://systems/lighting/cinematic_cloud_layer.gd")
var checks:=0
var failures:=0
func _initialize()->void:
	_run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func _run()->void:
	for preset in range(3):
		var defaults:=Profile.defaults(preset)
		check(not Profile.normalized(defaults).is_empty(),"Preset normalization")
		check(not Profile.normalized(JSON.parse_string(JSON.stringify(defaults))).is_empty(),"JSON normalization")
	var data:=Profile.defaults()
	var invalid:=data.duplicate(true)
	invalid.sun_energy=NAN
	check(Profile.normalized(invalid).is_empty(),"Reject nonfinite value")
	invalid=data.duplicate(true)
	invalid.receiver=3
	check(Profile.normalized(invalid).is_empty(),"Reject unavailable mode")
	invalid=data.duplicate(true)
	invalid.clouds="true"
	check(Profile.normalized(invalid).is_empty(),"Reject boolean coercion")
	invalid=data.duplicate(true)
	invalid.sun_color=[1.0,2.0,0.0]
	check(Profile.normalized(invalid).is_empty(),"Reject invalid color")
	invalid=data.duplicate(true)
	invalid["unknown"]=5
	check(Profile.normalized(invalid).is_empty(),"Reject unknown key")
	check(not Store.valid_name("../escape") and not Store.valid_name("folder/name") and not Store.valid_name(""),"Reject unsafe name")
	var path:="res://.godot/shader-weather-profile-test-%d"%Time.get_ticks_usec()
	var store:=Store.new(path)
	data.sun_energy=1.42
	data.cloud_shape=2
	data.cloud_time=123.0
	data.vegetation_senescence=0.72
	var v13:=data.duplicate(true)
	v13.erase("vegetation_senescence")
	check(Profile.migrate_v13(v13).vegetation_senescence==0.0,"V13 migration preserves green appearance")
	var age_invalid:=data.duplicate(true)
	age_invalid.vegetation_senescence=1.1
	check(Profile.normalized(age_invalid).is_empty(),"Reject age outside range")
	var sculpted:=data.duplicate(true)
	sculpted.cloud_shape=3
	check(Profile.normalized(sculpted).cloud_shape==3,"Sculpted mode accepted")
	sculpted.cloud_shape=4
	check(Profile.normalized(sculpted).cloud_shape==4,"Atmospheric mode accepted")
	sculpted.cloud_shape=5
	check(Profile.normalized(sculpted).is_empty(),"Unknown density rejected")
	check(store.save("Test A",data),"Save new profile")
	var prior:=FileAccess.open(path.path_join("Previous.json"),FileAccess.WRITE)
	prior.store_string(JSON.stringify({"version":13,"settings":v13}))
	prior.close()
	check(store.load_profile("Previous").vegetation_senescence==0.0 and store.remove("Previous"),"Load v13 file")
	check(store.names()==["Test A"],"List profile")
	var loaded:=store.load_profile("Test A")
	check(not loaded.is_empty() and is_equal_approx(loaded.sun_energy,1.42) and loaded.cloud_shape==2 and loaded.cloud_time==123.0 and is_equal_approx(loaded.vegetation_senescence,0.72),"Read persisted profile")
	data.sun_energy=2.2
	check(not store.save("Test A",data),"No silent overwrite")
	check(is_equal_approx(store.load_profile("Test A").sun_energy,1.42),"Previous data retained")
	check(store.save("Test A",data,true) and is_equal_approx(store.load_profile("Test A").sun_energy,2.2),"Explicit overwrite")
	check(not store.save("Test A",invalid,true) and is_equal_approx(store.load_profile("Test A").sun_energy,2.2),"Invalid overwrite rejected")
	var corrupt:=FileAccess.open(path.path_join("Invalid.json"),FileAccess.WRITE)
	corrupt.store_string('{"version":999,"settings":{}}')
	corrupt.close()
	check(store.load_profile("Invalid").is_empty(),"Reject unsupported schema")
	check(store.remove("Invalid") and store.remove("Test A") and store.names().is_empty(),"Remove profiles")
	check(DirAccess.remove_absolute(path)==OK,"Clean isolated directory")
	var world:=WorldEnvironment.new()
	world.environment=Environment.new()
	root.add_child(world)
	var sun:=DirectionalLight3D.new()
	root.add_child(sun)
	var director:=Director.new()
	director.landscape_scale=true
	check(director.start(world,sun,0,true),"Director start")
	check(director.select(1,3.0) and director.tick(0.5,Vector3.ZERO),"Start transition")
	check(director.set_manual_overrides(0,{"sun_energy":2.1,"cloud_coverage":0.6,"sun_color":Color(0.8,0.7,0.6)}),"Apply manual values")
	check(director.tick(10,Vector3.ZERO) and is_equal_approx(sun.light_energy,2.1) and is_equal_approx(director.state().profile.cloud_coverage,0.6),"Manual values survive former transition")
	check(not director.set_manual_overrides(0,{"sun_energy":99}) and is_equal_approx(sun.light_energy,2.1),"Invalid override atomic")
	check(director.select(0,0) and is_equal_approx(sun.light_energy,1.85),"Preset restoration")
	var clouds:=Clouds.new()
	check(clouds.set_wind(Vector2(4,5)) and clouds.set_time(20.0) and clouds.state().phase!=Vector2.ZERO,"Manual wind")
	check(not clouds.set_wind(Vector2(21,0)) and clouds.wind==Vector2(4,5),"Wind bounds")
	check(clouds.set_render_steps(24) and not clouds.set_render_steps(25) and clouds.render_steps==24,"Ray step bounds")
	director.stop()
	world.free()
	sun.free()
	print("SHADER WEATHER PROFILE "," ",checks-failures," passed, ",failures," failed")
	quit(0 if failures==0 else 1)
