extends RefCounted
## Nearest-rank percentiles. Missing or invalid measurements are not zeroes.
static func summarize(values:Array[float],expected:int)->Dictionary:
	var valid:Array[float]=[]
	for value in values:
		if is_finite(value) and value>0.0: valid.append(value)
	valid.sort()
	var n:=valid.size()
	var result:Dictionary={"samples":n,"missing":maxi(0,expected-n),"p50_ms":null,"p95_ms":null,"p99_ms":null,"max_ms":null,"over_16_67":0,"over_33_33":0,"over_50":0}
	if n==0: return result
	for q in [50,95,99]: result["p%d_ms"%q]=valid[clampi(ceili(float(q)*n/100.0)-1,0,n-1)]
	result.max_ms=valid[-1]
	for v in valid:
		result.over_16_67+=int(v>1000.0/60.0)
		result.over_33_33+=int(v>1000.0/30.0)
		result.over_50+=int(v>50.0)
	return result

static func order(round_index:int)->Array[int]:
	return [round_index%3,(round_index+1)%3,(round_index+2)%3]

## Bracket an ablation by its neighbouring references. The interval reflects
## observed reference drift, not a statistical confidence interval.
static func bracket(before:float,ablation:float,after:float)->Dictionary:
	if not is_finite(before) or not is_finite(ablation) or not is_finite(after) or minf(before,minf(ablation,after))<=0.0: return {}
	var lo:=minf(before,after)
	var hi:=maxf(before,after)
	return {"marginal_ms":(lo+hi)*0.5-ablation,"reference_drift_ms":hi-lo,"marginal_low_ms":lo-ablation,"marginal_high_ms":hi-ablation}
