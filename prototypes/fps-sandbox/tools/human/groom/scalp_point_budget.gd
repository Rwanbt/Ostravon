extends RefCounted
## H3 offline allocation comparator, never used by the production renderer.
## Redistribute an exact point budget over <=512 three-sided independent tubes.
## Preserve endpoints, first source edge and all explicitly protected roots.
const Volume = preload("res://systems/character/groom/rendering/volumetric_fiber_mesh.gd")
const Metrics = preload("res://tools/human/groom/scalp_longitudinal_metrics.gd")
const MAX_ROOTS: int = 512
const MAX_SAMPLES: int = 64

static func _add(state: Dictionary) -> bool:
	var split: Vector2i = Volume._best_split(state.full,state.points,state.chosen,state.length)
	if split.x<0 or split.y<0 or state.chosen.has(split.y):
		return false
	state.chosen.insert(split.x+1,split.y)
	return true

static func _evaluate(state: Dictionary) -> Dictionary:
	var path := PackedVector3Array()
	var fractions := PackedFloat64Array()
	for i: int in state.chosen:
		path.append(state.points[i])
		fractions.append(state.full[i])
	return Metrics.measure(state.source,path,fractions)

static func _priority(m: Dictionary) -> float:
	# Both terms are in metres. Not a calibrated perceptual error.
	return maxf(m.max_error_m, m.source_length_m*maxf(0.0,1.0-m.length_retained)*0.25)

static func allocate(curves: Dictionary, budget: int, protected: Dictionary = {}) -> Dictionary:
	if curves.is_empty() or curves.size()>MAX_ROOTS or budget<4*curves.size() or budget>MAX_SAMPLES*curves.size():
		return {}
	for id: Variant in protected:
		if not curves.has(id) or protected[id]!=true:
			return {}
	var prepared: Dictionary = Volume._prepare(curves,{},Volume.MAX_INDEPENDENT_ROOTS)
	if prepared.is_empty() or prepared.roots.size()!=curves.size():
		return {}
	var ids: Array[int] = []
	ids.assign(prepared.roots.keys())
	ids.sort()
	var states: Dictionary = {}
	var used: int = 0
	var capacity: int = 0
	for id: int in ids:
		var e: Dictionary = prepared.roots[id]
		var full: Array[float] = e.all_fractions
		var points: PackedVector3Array = Volume._interpolate(e,full)
		var chosen: Array[int] = [0,1,full.size()-1]
		var state: Dictionary = {"source":e.points,"full":full,"points":points,"chosen":chosen,"length":e.length}
		if protected.has(id):
			chosen.clear()
			for i: int in full.size():
				chosen.append(i)
		else:
			if not _add(state):
				return {}
		state.metric = _evaluate(state)
		if state.metric.is_empty():
			return {}
		state.priority = _priority(state.metric)
		states[id] = state
		used += chosen.size()
		capacity += full.size()
	if used>budget or budget>capacity:
		return {}
	# Bounded offline scan. Stable ascending IDs break equal-priority ties.
	# Worst-case <= 512*64 increments, <=512 comparisons per increment.
	while used<budget:
		var best: int = -1
		var priority: float = -INF
		for id: int in ids:
			var s: Dictionary = states[id]
			if s.chosen.size()<s.full.size() and s.priority>priority:
				best = id
				priority = s.priority
		if best<0:
			return {}
		var s: Dictionary = states[best]
		if not _add(s):
			return {}
		s.metric = _evaluate(s)
		if s.metric.is_empty():
			return {}
		s.priority = _priority(s.metric)
		used += 1
	var results: Dictionary = {}
	for id: int in ids:
		var s: Dictionary = states[id]
		var fractions: Array[float] = []
		for i: int in s.chosen:
			fractions.append(s.full[i])
		results[id] = {"fractions":fractions,"metrics":s.metric}
	return {"roots":results,"points":used,"capacity":capacity}

## Local, bounded exchanges from a protected uniform-cap reference.
## A donor may not exceed its initial max error by >0.2 mm or lose >1
## percentage point of length retention; recipient is subject to same gates.
## These are exploratory geometric tolerances, not perceptual acceptance.
const EXCHANGE_RADIUS: int = 4
const MAX_ERROR_INCREASE_M: float = 0.0002
const MAX_LENGTH_LOSS: float = 0.01

static func _cost(m: Dictionary) -> float:
	var loss: float = m.source_length_m*maxf(0.0,1.0-m.length_retained)*0.25
	return m.rms_error_m*m.rms_error_m+loss*loss

static func _admissible(m: Dictionary, base: Dictionary) -> bool:
	return m.max_error_m<=base.max_error_m+MAX_ERROR_INCREASE_M and m.length_retained>=base.length_retained-MAX_LENGTH_LOSS

static func exchange(curves: Dictionary, cap: int, protected: Dictionary = {}) -> Dictionary:
	if curves.is_empty() or curves.size()>MAX_ROOTS or cap<4 or cap>MAX_SAMPLES:
		return {}
	for id: Variant in protected:
		if not curves.has(id) or protected[id]!=true:
			return {}
	var prepared: Dictionary = Volume._prepare(curves,{},Volume.MAX_INDEPENDENT_ROOTS)
	if prepared.is_empty() or prepared.roots.size()!=curves.size():
		return {}
	var ids: Array[int] = []
	ids.assign(prepared.roots.keys())
	ids.sort()
	var states: Dictionary = {}
	var budget: int = 0
	var initial_cost: float = 0.0
	for id: int in ids:
		var e: Dictionary = prepared.roots[id]
		var full: Array[float] = e.all_fractions
		var base: int = mini(cap,full.size())
		# Refuse rather than silently simplify a protected source.
		if protected.has(id) and base!=full.size():
			return {}
		var lo: int = base if protected.has(id) else maxi(4,base-EXCHANGE_RADIUS)
		var hi: int = base if protected.has(id) else mini(full.size(),base+EXCHANGE_RADIUS)
		var chosen: Array[int] = [0,1,full.size()-1]
		var state: Dictionary = {"source":e.points,"full":full,"points":Volume._interpolate(e,full),"chosen":chosen,"length":e.length}
		var options: Dictionary = {}
		# _best_split adds a single original knot, so all candidates are nested.
		while state.chosen.size()<hi:
			if not _add(state):
				return {}
			var n: int = state.chosen.size()
			if n>=lo:
				var metric: Dictionary = _evaluate(state)
				if metric.is_empty():
					return {}
				var fractions: Array[float] = []
				for index: int in state.chosen:
					fractions.append(full[index])
				options[n] = {"fractions":fractions,"metrics":metric,"cost":_cost(metric)}
		if not options.has(base):
			return {}
		states[id] = {"options":options,"base":base,"count":base}
		initial_cost += options[base].cost
		budget += base
	var transfers: int = 0
	for iteration: int in curves.size()*2:
		var donors: Array[Dictionary] = []
		var recipients: Array[Dictionary] = []
		for id: int in ids:
			var s: Dictionary = states[id]
			var current: Dictionary = s.options[s.count]
			var base_metric: Dictionary = s.options[s.base].metrics
			if s.options.has(s.count-1):
				var candidate: Dictionary = s.options[s.count-1]
				if _admissible(candidate.metrics,base_metric):
					donors.append({"id":id,"loss":candidate.cost-current.cost})
			if s.options.has(s.count+1):
				var candidate: Dictionary = s.options[s.count+1]
				if _admissible(candidate.metrics,base_metric):
					recipients.append({"id":id,"gain":current.cost-candidate.cost})
		var best_gain: float = 1e-14
		var donor: int = -1
		var receiver: int = -1
		for d: Dictionary in donors:
			for r: Dictionary in recipients:
				if d.id!=r.id and r.gain-d.loss>best_gain:
					best_gain = r.gain-d.loss
					donor = d.id
					receiver = r.id
		if donor<0:
			break
		states[donor].count -= 1
		states[receiver].count += 1
		transfers += 1
	var results: Dictionary = {}
	var total: int = 0
	var final_cost: float = 0.0
	for id: int in ids:
		var s: Dictionary = states[id]
		var chosen: Dictionary = s.options[s.count]
		var base: Dictionary = s.options[s.base]
		results[id] = {"fractions":chosen.fractions,"metrics":chosen.metrics,"uniform":base.metrics}
		total += s.count
		final_cost += chosen.cost
	if total!=budget or final_cost>initial_cost+1e-12:
		return {}
	return {"roots":results,"points":total,"transfers":transfers,"initial_cost":initial_cost,"final_cost":final_cost}
