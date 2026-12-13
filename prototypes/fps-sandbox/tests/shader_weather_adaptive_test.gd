extends SceneTree
const Adaptive=preload("res://labs/shader_light_weather_lab/adaptive_quality.gd")
const Profile=preload("res://labs/shader_light_weather_lab/lab_profile.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func feed(a:RefCounted,seconds:float,ms:float,valid:bool=true)->void:
	for i in roundi(seconds*60.0): a.observe(1.0/60.0,ms,valid)
func _initialize()->void:
	var a:=Adaptive.new()
	check(not a.start(59) and not a.enabled,"Reject unsupported target")
	check(a.start(60) and a.tier==2,"Manual ceiling on activation")
	feed(a,4.0,24.0)
	check(a.tier==2,"Warmup plus one high window does not reduce")
	feed(a,1.2,24.0)
	check(a.tier==1 and a.transitions==1,"Two high windows reduce one level")
	feed(a,4.0,24.0)
	check(a.tier==1,"Cooldown between changes")
	feed(a,1.2,24.0)
	check(a.tier==0 and a.transitions==2,"Second reduction")
	feed(a,12.0,24.0)
	check(a.tier==0 and a.transitions==2,"Bounded minimum")
	feed(a,20.0,13.0)
	check(a.tier==0,"Hysteresis deadband")
	a.reset_window()
	feed(a,5.0,7.0)
	check(a.tier==0,"Recovery requires six low windows")
	feed(a,1.2,7.0)
	check(a.tier==1 and a.transitions==3,"Gradual recovery")
	feed(a,9.3,7.0)
	check(a.tier==2 and a.transitions==4,"Return to ceiling")
	a.start(60)
	feed(a,4.3,24.0)
	feed(a,2.0,24.0,false)
	feed(a,1.2,24.0)
	check(a.tier==2,"Unfocused data resets high evidence")
	feed(a,1.2,NAN)
	feed(a,1.2,24.0)
	check(a.tier==2,"Invalid timings cannot accumulate evidence")
	feed(a,2.0,0.0)
	check(a.tier==2,"Missing measurements cannot reduce or increase")
	a.start(60)
	feed(a,3.2,5.0)
	a.reset_window()
	for i in 12: a.observe(0.10,30.0,true)
	check(a.tier==2 and a.p90_ms==0.0,"Sparse windows rejected")
	var manual:=Profile.defaults()
	manual.cloud_steps=12
	manual.rain_quality=2048
	manual.snow_quality=16384
	manual.splash_quality=24
	manual.projection_strips=8
	var lower:=Adaptive.effective(manual,0)
	var middle:=Adaptive.effective(manual,1)
	var ceiling:=Adaptive.effective(manual,2)
	check(lower=={"cloud_steps":8,"rain_quality":2048,"snow_quality":2048,"splash_quality":16,"projection_strips":8},"Lower budget respects manual ceiling")
	check(middle.cloud_steps==12 and middle.rain_quality==2048 and middle.snow_quality==8192 and middle.splash_quality==24,"Custom middle budget")
	check(ceiling.cloud_steps==12 and ceiling.snow_quality==16384 and ceiling.projection_strips==8 and ceiling.size()==5,"Exact manual restoration; only budget fields")
	a.stop()
	feed(a,20.0,40.0)
	check(not a.enabled and a.tier==2,"Stop ignores samples")
	print("Adaptive quality: %d passed, %d failed." % [checks - failures, failures])
	quit(0 if failures==0 else 1)
