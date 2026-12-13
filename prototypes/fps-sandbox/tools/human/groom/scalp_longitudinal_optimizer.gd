extends RefCounted
## Offline diagnostic only. Exact minimax over subsequences of the source
## knots, measured at equal source arc. Not a runtime/production selector.
const Metrics = preload("res://tools/human/groom/scalp_longitudinal_metrics.gd")
const MAX_POINTS: int = 64

static func select(source: PackedVector3Array, cap: int, protect_first_edge: bool = true) -> Dictionary:
	var n: int = source.size()
	if n<4 or n>MAX_POINTS or cap<4 or cap>MAX_POINTS:
		return {}
	var arc: PackedFloat64Array = Metrics.arc_fractions(source)
	if not Metrics._valid(source,arc):
		return {}
	cap = mini(cap,n)
	# Maximum squared matched-arc error on each possible shortcut.
	var cost := PackedFloat64Array()
	cost.resize(n*n)
	for i: int in n-1:
		for j: int in range(i+2,n):
			var worst: float = 0.0
			for k: int in range(i+1,j):
				var t: float = (arc[k]-arc[i])/(arc[j]-arc[i])
				worst = maxf(worst,source[k].distance_squared_to(source[i].lerp(source[j],t)))
			cost[i*n+j] = worst
	var dp := PackedFloat64Array()
	dp.resize((cap+1)*n)
	dp.fill(INF)
	var parent := PackedInt32Array()
	parent.resize((cap+1)*n)
	parent.fill(-1)
	dp[n] = 0.0
	for count: int in range(2,cap+1):
		for j: int in range(count-1,n):
			# When requested, the first authored edge is never skipped.
			if protect_first_edge and count==2 and j!=1:
				continue
			var best: float = INF
			var prev: int = -1
			for i: int in range(count-2,j):
				var v: float = maxf(dp[(count-1)*n+i],cost[i*n+j])
				if v<best:
					best = v
					prev = i
			dp[count*n+j] = best
			parent[count*n+j] = prev
	var indices := PackedInt32Array()
	indices.resize(cap)
	var at: int = n-1
	for count: int in range(cap,0,-1):
		if at<0:
			return {}
		indices[count-1] = at
		at = parent[count*n+at]
	var points := PackedVector3Array()
	var fractions := PackedFloat64Array()
	for i: int in indices:
		points.append(source[i])
		fractions.append(arc[i])
	return {"points":points,"fractions":fractions,"indices":indices,"max_error_m":sqrt(dp[cap*n+n-1])}
