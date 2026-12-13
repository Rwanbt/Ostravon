extends SceneTree
const Budget=preload("res://labs/shader_light_weather_lab/render_budget.gd")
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
	var p:=Profile.defaults()
	p.cloud_shape=2
	p.receiver=2
	p.indirect=7
	p.depth=true
	p.hdr=true
	p.rain_visible=true
	p.rain_rate=0.73
	p.snow_cover=0.42
	var original:=p.duplicate(true)
	check(Budget.adapt(p,"forward_plus")==Profile.normalized(p),"Desktop identity")
	for renderer in ["mobile","gl_compatibility"]:
		var adjusted:=Budget.adapt(p,renderer)
		check(not adjusted.is_empty() and not adjusted.depth and not adjusted.hdr and adjusted.indirect==0 and adjusted.cloud_shape==0 and adjusted.receiver==0,"Restricted capabilities")
		check(adjusted.rain_visible and adjusted.rain_rate==p.rain_rate and adjusted.snow_cover==p.snow_cover,"Climate preserved")
		check(adjusted.clouds==(renderer=="mobile"),"Sky policy")
		check(Budget.adapt(adjusted,renderer)==adjusted,"Idempotent adaptation")
		check(not Budget.changes(p,adjusted).is_empty(),"Explicit adaptations")
	for tier in 3:
		var budget:=Budget.preset(p,tier,"forward_plus")
		check(not Profile.normalized(budget).is_empty(),"Valid preset")
		check(budget.rain_quality==[2048,8192,16384][tier] and budget.splash_quality==[16,24,32][tier],"Budget limits")
		check(budget.rain_visible and budget.rain_rate==p.rain_rate and budget.snow_cover==p.snow_cover,"Preset preserves climate")
	var high:=Budget.preset(p,2,"forward_plus")
	check(Budget.preset(Budget.preset(p,0,"forward_plus"),2,"forward_plus")==high,"Tiers are reversible and deterministic")
	check(p==original,"Input unchanged")
	check(Budget.adapt(p,"unknown").is_empty() and Budget.preset(p,3,"forward_plus").is_empty(),"Reject unknown")
	print("RENDER BUDGET ",checks-failures," passed, ",failures," failed")
	quit(0 if failures==0 else 1)
