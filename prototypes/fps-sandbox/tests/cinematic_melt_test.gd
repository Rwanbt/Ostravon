extends SceneTree
const Melt=preload("res://systems/lighting/cinematic_melt.gd")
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
	var c:=Cold.new()
	var m:=Melt.new()
	c.seed(Vector3(1,0,0))
	c.tick(90,-5,-5,0.5,0.0)
	m.advance(90,1.0,c.cover.x,1.0,180.0)
	check(c.cover.x==1.0 and m.water==0.0,"No water while frozen")
	c.tick(90,8,8,0.5,0.0)
	m.advance(90,1.0,c.cover.x,1.0,180.0)
	check(absf(m.water-2.0*(exp(-0.5)-exp(-1.0)))<0.00001,"Analytic thaw and drainage")
	var b:=m.last_balance
	check(absf(b.before+b.captured-b.drained-b.overflow-b.after)<0.00001,"Conserved normalized reservoir balance")
	check(is_equal_approx(m.ground_wetness(0.0),m.water) and m.ground_wetness(0.4)>m.water and m.ground_wetness(1.0)==1.0,"Independent rain composition")
	var fine:=Melt.new()
	var snow:=Cold.new()
	snow.seed(Vector3(1,0,0))
	for i in 900:
		var before:=snow.cover.x
		snow.tick(0.1,8,8,0.5,0.0)
		fine.advance(0.1,before,snow.cover.x,1.0,180.0)
	check(absf(fine.water-m.water)<0.0001,"Time step independence")
	m.seed(0.0)
	m.advance(90,1.0,exp(-1.0),1.0,90.0)
	check(absf(m.water-exp(-1.0))<0.00001,"Equal thaw and drain constants")
	m.seed(0.0)
	m.advance(90,1.0,exp(-1.0),0.0,180.0)
	check(m.water==0.0,"Zero retention")
	m.seed(0.8)
	m.advance(180,0.0,0.0,1.0,180.0)
	check(is_equal_approx(m.water,0.8*exp(-1.0)),"Drain without snow")
	m.seed(0.0)
	m.advance(10,0.1,0.5,1.0,180.0)
	check(m.water==0.0,"Accumulation is not a melt source")
	m.seed(1.0)
	m.advance(90,1.0,exp(-1.0),1.0,600.0)
	b=m.last_balance
	check(m.water==1.0 and b.overflow>0.0 and absf(b.before+b.captured-b.drained-b.overflow-b.after)<0.00001,"Saturation accounts for overflow")
	var old:=Profile.defaults()
	for key in Profile.MELT_FIELDS+Profile.SPLASH_FIELDS+Profile.DAYLIGHT_FIELDS+Profile.SENESCENCE_FIELDS: old.erase(key)
	old.snow_relief=true
	var migrated:=Profile.migrate_v10(old)
	check(not migrated.is_empty() and migrated.snow_relief and not migrated.melt_enabled,"Version 10 migration")
	migrated.melt_water=1.1
	check(Profile.normalized(migrated).is_empty(),"Reservoir bounds")
	print("MELT: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
