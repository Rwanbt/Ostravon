extends SceneTree
const Stats=preload("res://tests/shader_weather_benchmark_stats.gd")
func _initialize()->void:
	var checks:Array[bool]=[]
	var values:Array[float]=[]
	for i in range(1,101): values.append(float(i))
	var s:=Stats.summarize(values,100)
	checks.append(s.p50_ms==50.0 and s.p95_ms==95.0 and s.p99_ms==99.0 and s.max_ms==100.0)
	checks.append(s.over_16_67==84 and s.over_33_33==67 and s.over_50==50)
	var invalid:Array[float]=[NAN,INF,-1.0,0.0,5.0]
	s=Stats.summarize(invalid,5)
	checks.append(s.samples==1 and s.missing==4 and s.p99_ms==5.0)
	var empty:Array[float]=[]
	s=Stats.summarize(empty,12)
	checks.append(s.samples==0 and s.missing==12 and s.p50_ms==null)
	checks.append(Stats.order(0)==[0,1,2] and Stats.order(1)==[1,2,0] and Stats.order(2)==[2,0,1])
	var b:=Stats.bracket(10.0,6.0,12.0)
	checks.append(b.marginal_ms==5.0 and b.marginal_low_ms==4.0 and b.marginal_high_ms==6.0 and b.reference_drift_ms==2.0)
	checks.append(Stats.bracket(12.0,6.0,10.0)==b)
	b=Stats.bracket(10.0,11.0,12.0)
	checks.append(b.marginal_low_ms==-1.0 and b.marginal_high_ms==1.0 and b.marginal_ms==0.0)
	checks.append(Stats.bracket(10.0,14.0,12.0).marginal_high_ms<0.0)
	checks.append(Stats.bracket(0.0,1.0,1.0).is_empty() and Stats.bracket(1.0,NAN,1.0).is_empty() and Stats.bracket(1.0,1.0,INF).is_empty())
	var passed:=checks.count(true)
	print("Benchmark stats: %d passed, %d failed." % [passed, checks.size() - passed])
	quit(0 if passed==checks.size() else 1)
