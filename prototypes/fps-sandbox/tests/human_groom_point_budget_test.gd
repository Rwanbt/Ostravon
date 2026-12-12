extends SceneTree
const Allocation = preload("res://tools/human/groom/scalp_point_budget.gd")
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
	var straight := PackedVector3Array()
	var bent := PackedVector3Array()
	for i: int in 12:
		straight.append(Vector3(i*0.01,0,0))
		bent.append(Vector3(i*0.01,0.01*sin(i*2.0),0))
	var curves: Dictionary = {0:straight,1:bent}
	var result: Dictionary = Allocation.allocate(curves,16)
	expect(not result.is_empty(),"Valid allocation")
	if not result.is_empty():
		expect(result.points==16 and result.roots[0].fractions.size()+result.roots[1].fractions.size()==16,"Exact budget")
		expect(result.roots[1].fractions.size()>result.roots[0].fractions.size(),"Complex curve gets more points")
		expect(result.roots[0].metrics.max_error_m<0.000002 and result.roots[1].metrics.root_error_m<0.000002 and result.roots[1].metrics.tip_error_m<0.000002,"Straight path and endpoints preserved")
		expect(Allocation.allocate({1:bent,0:straight},16)==result,"Stable insertion order")
		var protected: Dictionary = Allocation.allocate(curves,16,{1:true})
		expect(not protected.is_empty() and protected.roots[1].fractions.size()==12 and protected.roots[1].metrics.max_error_m<0.000002,"Protected full source")
	expect(Allocation.allocate(curves,15,{1:true}).is_empty(),"Reject insufficient protected budget")
	expect(Allocation.allocate(curves,25).is_empty(),"Reject excess capacity")
	expect(Allocation.allocate(curves,16,{2:true}).is_empty(),"Reject unknown protection")
	expect(Allocation.allocate({0:PackedVector3Array([Vector3.ZERO,Vector3.ZERO,Vector3.RIGHT,Vector3.UP])},4).is_empty(),"Reject invalid root")
	var exchanged: Dictionary = Allocation.exchange(curves,8)
	expect(not exchanged.is_empty(),"Valid exchange")
	if not exchanged.is_empty():
		expect(exchanged.points==16 and exchanged.final_cost<=exchanged.initial_cost,"Exchange budget and cost monotonic")
		expect(exchanged.transfers>0 and exchanged.roots[1].fractions.size()>8,"Beneficial transfer to complex path")
		for id: int in exchanged.roots:
			var r: Dictionary = exchanged.roots[id]
			expect(Allocation._admissible(r.metrics,r.uniform),"Per-fibre loss gates")
		expect(Allocation.exchange({1:bent,0:straight},8)==exchanged,"Exchange deterministic")
	expect(Allocation.exchange(curves,8,{1:true}).is_empty(),"Reject protected root above cap")
	print("Human groom point budget: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
