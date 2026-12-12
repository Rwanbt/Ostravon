extends SceneTree

const Coverage = preload("res://systems/character/groom/rendering/scalp_gpu_coverage_lod.gd")
const Lod = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_lod.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition

func _fixture(kind: int, count: int = 512, reverse: bool = false) -> Dictionary:
	var source: Dictionary = {"curves":{},"width_scales":{},"pin_fractions":{},"parents":{}}
	for index: int in count:
		var id: int = count-1-index if reverse else index
		var cell: int = id%16
		var root_position := Vector3((cell%4)*0.024+0.002,1.6,(cell/4)*0.024+0.002)
		var line := PackedVector3Array()
		var shape: int = (id/16)%8
		for i: int in 32:
			var t: float = float(i)/31.0
			var delta: Vector3
			if kind==0:
				# Most strands overlap, sparse divergent tips fill otherwise
				# missing bins. Root positions alone cannot distinguish them.
				var spread: float = 0.045 if shape>=5 else 0.003
				var angle: float = shape*TAU/8.0
				delta = Vector3(cos(angle)*spread*t*t,0.12*t,sin(angle)*spread*t*t)
			else:
				var angle: float = shape*TAU/8.0
				delta = Vector3(0.018*cos(angle+4.0*t)*t,0.10*t,0.018*sin(angle+4.0*t)*t)
			line.append(root_position+delta)
		source.curves[id] = line
		source.parents[id] = cell
		source.width_scales[id] = 0.5+float(id%3)*0.25
	source.pin_fractions[count-1] = [0.5]
	return source

func _run() -> void:
	_compare(_fixture(0),0)
	_compare(_fixture(1),1)
	var large: Dictionary = _fixture(0,4096)
	var large_result: Dictionary = Coverage.select(large,Lod.MID)
	expect(not large_result.is_empty() and large_result.fibers==2048 and large_result.coverage_proxy_candidate_tests<=2*4096,"Bounded large-fixture candidate count")
	print("COVERAGE large 4096 mid ms=",large_result.get("select_ms",-1)," candidates=",large_result.get("coverage_proxy_candidate_tests",-1))
	_check_protection()
	print("GPU coverage LOD: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _compare(source: Dictionary, kind: int) -> void:
	var before: PackedByteArray = var_to_bytes(source)
	var full: int = Coverage.measure_proxy(source.curves)
	var near: Dictionary = Coverage.select(source,Lod.NEAR)
	var mid: Dictionary = Coverage.select(source,Lod.MID)
	var far: Dictionary = Coverage.select(source,Lod.FAR)
	if not expect(not near.is_empty() and not mid.is_empty() and not far.is_empty(),"All levels valid"):
		return
	expect(near.curves==source.curves and near.width_scales==source.width_scales,"Near preserves full source")
	expect(mid.fibers==256 and far.fibers==128,"Exact budgets")
	var nested: bool = true
	for id: int in far.ids:
		nested = nested and mid.curves.has(id)
	expect(nested,"Nested Far/Mid")
	for result: Dictionary in [mid,far]:
		var baseline: Dictionary = Lod.select(source,result.level)
		expect(_cell_counts(result)==_cell_counts(baseline),"Same spatial root quotas as baseline")
		expect(result.mandatory==baseline.mandatory and result.pin_fractions[511]==[0.5] and result.curves[511]==source.curves[511],"Mandatory and pinned source preserved")
		var valid: bool = true
		for id: int in result.ids:
			valid = valid and result.width_scales[id]==source.width_scales[id] and result.parents[id]==source.parents[id]
			valid = valid and _exact_subsequence(source.curves[id],result.curves[id])
		expect(valid,"Original knots, parent IDs and widths")
		var baseline_bins: int = Coverage.measure_proxy(baseline.curves)
		var optimized_bins: int = Coverage.measure_proxy(result.curves)
		var baseline_original: Dictionary = {}
		var optimized_original: Dictionary = {}
		for id: int in baseline.ids:
			baseline_original[id] = source.curves[id]
		for id: int in result.ids:
			optimized_original[id] = source.curves[id]
		var baseline_original_bins: int = Coverage.measure_proxy(baseline_original)
		var optimized_original_bins: int = Coverage.measure_proxy(optimized_original)
		print("COVERAGE fixture=",kind," level=",result.level," full=",full," baseline_original=",baseline_original_bins," optimized_original=",optimized_original_bins," baseline_reduced=",baseline_bins," optimized_reduced=",optimized_bins," ms=",result.select_ms," baseline_ms=",baseline.select_ms)
		expect(optimized_original_bins==result.coverage_proxy_bins and optimized_original_bins<=full and optimized_original_bins>=baseline_original_bins,"Full source proxy accounting and fixture improvement")
		expect(optimized_bins>=baseline_bins,"Sampled occupancy improves or matches baseline on fixture")
		expect(result.coverage_proxy_candidate_tests<=2*source.curves.size(),"Candidate count bounded")
	expect(far.ids==Coverage.select(_fixture(kind,512,true),Lod.FAR).ids,"Deterministic insertion order")
	expect(var_to_bytes(source)==before,"Source immutable")

func _cell_counts(result: Dictionary) -> Dictionary:
	var counts: Dictionary = {}
	for line: PackedVector3Array in result.curves.values():
		var cell := Vector3i((line[0]/Lod.CELL_M).floor())
		counts[cell] = counts.get(cell,0)+1
	return counts

func _exact_subsequence(original: PackedVector3Array, reduced: PackedVector3Array) -> bool:
	if original[0]!=reduced[0] or original[-1]!=reduced[-1]:
		return false
	var index: int = 0
	for point: Vector3 in reduced:
		while index<original.size() and original[index]!=point:
			index += 1
		if index==original.size():
			return false
		index += 1
	return true

func _check_protection() -> void:
	var source: Dictionary = _fixture(0,64)
	for id: int in 64:
		source.parents[id] = id
	var far: Dictionary = Coverage.select(source,Lod.FAR)
	expect(not far.is_empty() and far.fibers==64 and far.mandatory==64,"Protected floor can exceed budget")
	source.curves[0] = PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
	expect(Coverage.select(source,Lod.FAR).is_empty(),"Reject invalid source")
