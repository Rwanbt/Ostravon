extends SceneTree
const Opt = preload("res://tools/human/groom/scalp_longitudinal_optimizer.gd")
const Metrics = preload("res://tools/human/groom/scalp_longitudinal_metrics.gd")
var checks: int = 0
var failures: int = 0
func _initialize() -> void:
	_run.call_deferred()
func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
func _run() -> void:
	var source := PackedVector3Array([Vector3.ZERO,Vector3(1,1,0),Vector3(2,-1,0),Vector3(3,2,0),Vector3(4,-2,0),Vector3(5,0,0)])
	var arc: PackedFloat64Array = Metrics.arc_fractions(source)
	for protect: bool in [false,true]:
		var best: float = INF
		for i: int in range(1,4):
			if protect and i!=1:
				continue
			for j: int in range(i+1,5):
				var m: Dictionary = Metrics.measure(source,PackedVector3Array([source[0],source[i],source[j],source[5]]),PackedFloat64Array([0.0,arc[i],arc[j],1.0]))
				best = minf(best,m.max_error_m)
		var r: Dictionary = Opt.select(source,4,protect)
		var m: Dictionary = Metrics.measure(source,r.points,r.fractions)
		expect(r.indices.size()==4 and r.indices[0]==0 and r.indices[-1]==5,"Exact budget/endpoints")
		expect(not protect or r.indices[1]==1,"Root tangent retained")
		expect(absf(m.max_error_m-best)<0.000002 and absf(r.max_error_m-best)<0.000002,"Exhaustive minimax optimum")
		expect(Opt.select(source,4,protect)==r,"Deterministic")
	var full: Dictionary = Opt.select(source,64)
	expect(full.points==source and full.max_error_m==0.0,"Full source preserved")
	expect(Opt.select(source,3).is_empty(),"Reject low cap")
	expect(Opt.select(PackedVector3Array([Vector3.ZERO,Vector3.ZERO,Vector3.RIGHT,Vector3.UP]),4).is_empty(),"Reject invalid source")
	print("Human groom longitudinal optimizer: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
