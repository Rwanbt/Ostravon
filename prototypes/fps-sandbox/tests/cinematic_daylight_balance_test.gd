extends SceneTree
const Daylight=preload("res://systems/lighting/cinematic_daylight_balance.gd")
const Profile=preload("res://labs/shader_light_weather_lab/lab_profile.gd")
const Lighting=preload("res://systems/lighting/cinematic_lighting.gd")
const Presets=preload("res://systems/lighting/cinematic_presets.gd")
var checks:=0
var failures:=0
func _initialize()->void: _run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func _run()->void:
	var p:=Presets.profile(0)
	var reference:=p.duplicate(true)
	var clear:=Daylight.evaluate(p)
	p.cloud_coverage=1.0
	var overcast:=Daylight.evaluate(p)
	check(clear.sun_energy>overcast.sun_energy and clear.ambient_energy<overcast.ambient_energy and clear.sky_contribution>overcast.sky_contribution,"Weather-dependent balance")
	check(overcast.sun_energy==p.sun_energy and overcast.ambient_energy==p.ambient_energy,"No artificial contrast at full cover")
	p.sun_energy=0.0
	p.ambient_energy=0.0
	var zero:=Daylight.evaluate(p)
	check(zero.sun_energy==0.0 and zero.ambient_energy==0.0,"No light manufactured from zero input")
	p.sun_energy=3.0
	p.cloud_coverage=0.0
	check(Daylight.evaluate(p).sun_energy==3.0,"Bounded direct energy")
	var old:=Profile.defaults()
	for key in Profile.DAYLIGHT_FIELDS+Profile.SENESCENCE_FIELDS: old.erase(key)
	check(not Profile.migrate_v12(old).is_empty() and not Profile.migrate_v12(old).daylight_balance,"v12 migrates without changing look")
	var w:=WorldEnvironment.new()
	var original:=Environment.new()
	w.environment=original
	root.add_child(w)
	var sun:=DirectionalLight3D.new()
	root.add_child(sun)
	var d:=Lighting.new()
	d.landscape_scale=true
	check(d.start(w,sun,0,true),"Director attached")
	var env:Environment=w.environment
	var before:=[sun.light_energy,env.ambient_light_energy,env.ambient_light_sky_contribution,env.tonemap_exposure,env.fog_density,env.adjustment_enabled]
	check(d.set_daylight_profile(true),"Enable")
	check(is_equal_approx(sun.light_energy,clear.sun_energy) and is_equal_approx(env.ambient_light_sky_contribution,clear.sky_contribution),"Apply native light properties")
	check(env.tonemap_exposure==before[3] and env.fog_density==before[4] and env.adjustment_enabled==before[5],"No grade, fog or exposure changes")
	check(d.set_key_fill_profile(true) and is_equal_approx(sun.light_energy,clear.sun_energy),"No stacking with old key fill")
	check(d.set_key_fill_profile(false) and d.select(1,0) and d.daylight_profile,"Retains mode across weather")
	check(d.select(0,0) and d.set_daylight_profile(false),"Disable")
	check([sun.light_energy,env.ambient_light_energy,env.ambient_light_sky_contribution,env.tonemap_exposure,env.fog_density,env.adjustment_enabled]==before,"Exact reference restored")
	check(d.state().profile==reference,"Authored preset unchanged")
	d.stop()
	check(w.environment==original,"Original environment restored")
	w.free()
	sun.free()
	print("Daylight balance: %d passed, %d failed." % [checks - failures, failures])
	quit(0 if failures==0 else 1)
