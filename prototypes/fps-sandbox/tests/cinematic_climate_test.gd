extends SceneTree
const Climate=preload("res://systems/lighting/cinematic_climate.gd")
const Profile=preload("res://labs/shader_light_weather_lab/lab_profile.gd")
const Ripples=preload("res://systems/lighting/cinematic_ripples.gd")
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
	for key in Profile.CLIMATE_FIELDS+Profile.RAIN_FIELDS+Profile.PUDDLE_FIELDS+Profile.RIPPLE_FIELDS+Profile.RUNOFF_FIELDS+Profile.VEGETATION_FIELDS+Profile.COLD_FIELDS+Profile.SNOW_FIELDS+Profile.RELIEF_FIELDS+Profile.MELT_FIELDS+Profile.SPLASH_FIELDS+Profile.DAYLIGHT_FIELDS+Profile.SENESCENCE_FIELDS: data.erase(key)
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
	for key in Profile.PUDDLE_FIELDS+Profile.RIPPLE_FIELDS+Profile.RUNOFF_FIELDS+Profile.VEGETATION_FIELDS+Profile.COLD_FIELDS+Profile.SNOW_FIELDS+Profile.RELIEF_FIELDS+Profile.MELT_FIELDS+Profile.SPLASH_FIELDS+Profile.DAYLIGHT_FIELDS+Profile.SENESCENCE_FIELDS: version3.erase(key)
	version3.wetness=0.8
	var migrated3:=Profile.migrate_v3(version3)
	check(not migrated3.is_empty() and not migrated3.puddles and is_equal_approx(migrated3.wetness,0.8),"Version 3 migration retains moisture")
	version3["unknown"]=1
	check(Profile.migrate_v3(version3).is_empty(),"Reject malformed previous profile")
	var version4:=Profile.defaults()
	for key in Profile.RIPPLE_FIELDS+Profile.RUNOFF_FIELDS+Profile.VEGETATION_FIELDS+Profile.COLD_FIELDS+Profile.SNOW_FIELDS+Profile.RELIEF_FIELDS+Profile.MELT_FIELDS+Profile.SPLASH_FIELDS+Profile.DAYLIGHT_FIELDS+Profile.SENESCENCE_FIELDS: version4.erase(key)
	version4.puddles=true
	var migrated4:=Profile.migrate_v4(version4)
	check(not migrated4.is_empty() and migrated4.puddles and not migrated4.ripples,"Version 4 migration preserves puddles")
	var ripple:=Ripples.new()
	ripple.configure(true,true,1.0,63.9,true)
	check(ripple.tick(0.2) and is_equal_approx(ripple.phase,0.1) and ripple.rate==1.0,"Periodic phase wraps")
	ripple.configure(true,true,0.0,0.0,false)
	check(ripple.tick(0.24) and is_equal_approx(ripple.rate,exp(-1.0)),"Rain cessation decays smoothly")
	ripple.tick(2.0)
	check(ripple.rate==0.0 and not ripple.tick(0.1),"Calm water stops updating")
	ripple.configure(true,false,0.7,12.5,true)
	check(not ripple.tick(1.0) and ripple.phase==12.5 and ripple.rate==0.7,"Frozen phase")
	ripple.configure(false,true,1.0,0.0,false)
	check(ripple.rate==0.0 and not ripple.tick(1.0),"Disabled ripple is inert")
	var version5:=Profile.defaults()
	for key in Profile.RUNOFF_FIELDS+Profile.VEGETATION_FIELDS+Profile.COLD_FIELDS+Profile.SNOW_FIELDS+Profile.RELIEF_FIELDS+Profile.MELT_FIELDS+Profile.SPLASH_FIELDS+Profile.DAYLIGHT_FIELDS+Profile.SENESCENCE_FIELDS: version5.erase(key)
	version5.ripples=true
	var migrated5:=Profile.migrate_v5(version5)
	check(not migrated5.is_empty() and migrated5.ripples and not migrated5.runoff,"Version 5 preserves ripples")
	c.seed(1.0,1.0)
	c.configure_runoff(true,true,0.8,0.5,7.9,true)
	check(c.tick_runoff(0.4) and is_equal_approx(c.runoff_phase,0.1),"Runoff phase wraps")
	c.configure_runoff(true,false,0.8,0.5,1.5,true)
	check(not c.tick_runoff(1.0) and c.runoff_phase==1.5,"Runoff freeze")
	c.configure_runoff(true,true,0.8,0.5,0.0,true)
	c.seed(0.0,0.0)
	check(not c.tick_runoff(1.0),"Dry runoff is inert")
	c.seed(1.0,1.0)
	c.configure_runoff(false,true,1.0,0.5,0.0,true)
	check(not c.tick_runoff(1.0),"Disabled runoff is inert")
	var stage:=Node3D.new()
	var details:=Node3D.new()
	var rock:=ORMMaterial3D.new()
	rock.resource_name="rock_natural"
	var img:=Image.create(4,4,false,Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	var tex:=ImageTexture.create_from_image(img)
	rock.albedo_texture=tex
	rock.normal_texture=tex
	rock.orm_texture=tex
	rock.normal_enabled=true
	var node:=MultiMeshInstance3D.new()
	node.name="RockCluster0"
	node.material_override=rock
	details.add_child(node)
	var excluded:=MultiMeshInstance3D.new()
	excluded.name="RockClusterSteel"
	var steel:=rock.duplicate() as ORMMaterial3D
	steel.resource_name="steel_plate"
	excluded.material_override=steel
	details.add_child(excluded)
	check(c.attach_rocks(details) and c.state().rock_nodes==1 and excluded.material_override==steel,"Only named rock batches substituted")
	var local:=node.material_override as ShaderMaterial
	check(local.get_shader_parameter("organic_detail_lod") in [null,false],"Rock shader LOD opt-in only")
	local.set_shader_parameter("organic_detail_lod",true)
	var receivers:=Climate.Receivers.new()
	check(receivers.attach(stage,details),"Native rock has continuous receiver")
	var variant:=node.material_override as ShaderMaterial
	check(variant.get_shader_parameter("organic_detail_lod")==true and receivers._variants[steel].get_shader_parameter("organic_detail_lod") in [null,false],"Rock shader LOD copied, steel excluded")
	c.publish_rocks(receivers,true)
	c.seed(0.7,0.8)
	c.publish(receivers,false)
	check(local.get_shader_parameter("bio_colonization")==1.0 and variant.get_shader_parameter("bio_colonization")==1.0 and is_equal_approx(float(variant.get_shader_parameter("climate_wetness")),0.8),"Shared rock cover and climate")
	check(receivers._variants[steel].get_shader_parameter("bio_colonization")==null or receivers._variants[steel].get_shader_parameter("bio_colonization")==0.0,"Steel excluded from colonization")
	c.publish_rocks(receivers,false)
	check(local.get_shader_parameter("bio_colonization")==0.0 and variant.get_shader_parameter("bio_colonization")==0.0,"Colonization reversible")
	receivers.restore()
	c.restore()
	check(node.material_override==rock and excluded.material_override==steel,"Original resources restored")
	stage.free()
	details.free()
	print("CLIMATE "," ",checks-failures," passed, ",failures," failed")
	quit(0 if failures==0 else 1)
