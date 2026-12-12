extends RefCounted
## Experimental selection proxy: maximize sampled centreline occupancy on
## XY/XZ/YZ planes within the existing spatial root quotas. No camera, depth,
## opacity, width compensation or claim of actual rendered coverage.
const Lod = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_lod.gd")
const BIN_M: float = 0.005
const MAX_SAMPLES: int = 32
const MAX_CANDIDATES: int = 4
const BIN_OFFSET: int = 2048
const BIN_STRIDE: int = 4096
const PLANE_STRIDE: int = BIN_STRIDE*BIN_STRIDE

static func select(source: Dictionary, level: int) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	if level==Lod.NEAR:
		return Lod.select(source,level)
	if level not in [Lod.MID,Lod.FAR] or not Lod._valid_source(source):
		return {}
	var ids: Array[int] = []
	ids.assign(source.curves.keys())
	ids.sort()
	var order: Array[int] = Lod._spatial_order(ids,source.curves)
	var mandatory: Dictionary = Lod._mandatory(order,source.parents,source.pin_fractions)
	var chosen: Dictionary = mandatory.duplicate()
	var cells: Dictionary = _root_cells(order,source.curves,mandatory)
	var occupied: Dictionary = {}
	var stats: Dictionary = {"candidate_tests":0}
	for id: int in mandatory:
		_add_bins(occupied,_footprint(source.curves[id]))
	var far_budget: int = maxi(ceili(float(ids.size())/4.0),mandatory.size())
	var budget: int = far_budget if level==Lod.FAR else maxi(ceili(float(ids.size())/2.0),mandatory.size())
	_fill(order,source.curves,cells,mandatory,chosen,occupied,far_budget,stats)
	if level==Lod.MID:
		_fill(order,source.curves,cells,mandatory,chosen,occupied,budget,stats)
	if chosen.size()!=budget:
		return {}
	var result: Dictionary = _result(source,ids,chosen,mandatory.size(),level)
	result.coverage_proxy_bins = occupied.size()
	result.coverage_proxy_bin_m = BIN_M
	result.coverage_proxy_candidate_tests = stats.candidate_tests
	result.coverage_proxy_max_samples = MAX_SAMPLES
	result.select_ms = (Time.get_ticks_usec()-started)/1000.0
	return result

static func _cell(line: PackedVector3Array) -> Vector3i:
	return Vector3i((line[0]/Lod.CELL_M).floor())

static func _root_cells(order: Array[int], curves: Dictionary, mandatory: Dictionary) -> Dictionary:
	var cells: Dictionary = {}
	for id: int in order:
		if mandatory.has(id):
			continue
		var cell: Vector3i = _cell(curves[id])
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(id)
	return cells

## Match the old selector's exact count per 12 mm root cell, then optimize
## which optional roots fill those quotas. Far is always chosen first.
static func _fill(order: Array[int], curves: Dictionary, cells: Dictionary, mandatory: Dictionary, chosen: Dictionary, occupied: Dictionary, budget: int, stats: Dictionary) -> void:
	var quotas: Dictionary = {}
	var remaining: int = budget-mandatory.size()
	for id: int in order:
		if remaining<=0:
			break
		if mandatory.has(id):
			continue
		var cell: Vector3i = _cell(curves[id])
		quotas[cell] = quotas.get(cell,0)+1
		remaining -= 1
	for cell: Vector3i in cells:
		var available: Array[int] = []
		var already: int = 0
		for id: int in cells[cell]:
			if chosen.has(id):
				already += 1
			else:
				available.append(id)
		var quota: int = int(quotas.get(cell,0))-already
		if quota>0:
			_choose_groups(available,quota,curves,chosen,occupied,stats)

## Partition each spatial stratum into disjoint groups. At most four evenly
## spaced candidates per group; one winner contributes to the shared union.
## This bounds evaluations to <= 2*N over both passes, rather than global
## greedy rescoring of the entire population after each selected strand.
static func _choose_groups(available: Array[int], quota: int, curves: Dictionary, chosen: Dictionary, occupied: Dictionary, stats: Dictionary) -> void:
	for group: int in quota:
		var first: int = group*available.size()/quota
		var end: int = (group+1)*available.size()/quota
		var count: int = mini(MAX_CANDIDATES,end-first)
		var best: int = -1
		var best_gain: int = -1
		var best_bins := PackedInt32Array()
		for index: int in count:
			var id: int = available[first+index*(end-first)/count]
			var bins: PackedInt32Array = _footprint(curves[id])
			var gain: int = 0
			for key: int in bins:
				gain += int(not occupied.has(key))
			stats.candidate_tests += 1
			if gain>best_gain:
				best = id
				best_gain = gain
				best_bins = bins
		if best>=0:
			chosen[best] = true
			_add_bins(occupied,best_bins)

## Uniform arc-length samples along original segments, at most 32 per line.
## Long curves can be undersampled; this is a bounded occupancy estimator,
## not an exhaustive segment rasterization.
static func _footprint(line: PackedVector3Array) -> PackedInt32Array:
	var length: float = Lod._length(line)
	var count: int = clampi(ceili(length/BIN_M)+1,2,MAX_SAMPLES)
	var unique: Dictionary = {}
	var segment: int = 1
	var traversed: float = 0.0
	var edge: float = line[0].distance_to(line[1])
	for i: int in count:
		var target: float = length*float(i)/(count-1)
		while segment<line.size()-1 and target>traversed+edge:
			traversed += edge
			segment += 1
			edge = line[segment-1].distance_to(line[segment])
		var point: Vector3 = line[segment-1].lerp(line[segment],clampf((target-traversed)/edge,0.0,1.0))
		var cell := Vector3i((point/BIN_M).floor())+Vector3i.ONE*BIN_OFFSET
		unique[cell.x*BIN_STRIDE+cell.y] = true
		unique[PLANE_STRIDE+cell.x*BIN_STRIDE+cell.z] = true
		unique[2*PLANE_STRIDE+cell.y*BIN_STRIDE+cell.z] = true
	return PackedInt32Array(unique.keys())

static func _add_bins(occupied: Dictionary, bins: PackedInt32Array) -> void:
	for key: int in bins:
		occupied[key] = true

## Diagnostic for A/B tests; same sampled proxy, applied to arbitrary retained
## geometry. The selection objective above uses full, pre-coarsening curves.
static func measure_proxy(curves: Dictionary) -> int:
	if curves.size()>Lod.Limits.MAX_ROOTS:
		return -1
	var occupied: Dictionary = {}
	for line: Variant in curves.values():
		if not line is PackedVector3Array or not Lod._valid_line(line):
			return -1
		_add_bins(occupied,_footprint(line))
	return occupied.size()

static func _result(source: Dictionary, ids: Array[int], chosen: Dictionary, mandatory: int, level: int) -> Dictionary:
	var divisor: int = 2 if level==Lod.MID else 4
	var result: Dictionary = {"curves":{},"width_scales":{},"pin_fractions":{},"parents":{},
		"ids":PackedInt32Array(),"level":level,"source_fibers":ids.size(),"fibers":chosen.size(),
		"budget":ceili(float(ids.size())/divisor),"mandatory":mandatory,"source_points":0,
		"selected_source_points":0,"points":0,"max_error_m":0.0,"max_relative_length_error":0.0,
		"coarsened_fibers":0,"unsafe_fibers":0,"pinned_fibers":0}
	for id: int in ids:
		var line: PackedVector3Array = source.curves[id]
		result.source_points += line.size()
		if chosen.has(id):
			var pinned: bool = not source.pin_fractions.get(id,[]).is_empty()
			Lod._store(result,id,Lod._reduce(line,level,pinned),line.size(),source.parents[id],source.width_scales,source.pin_fractions,pinned)
	result.density = float(result.fibers)/result.source_fibers
	return result
