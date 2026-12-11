extends SceneTree
## Autonomous CPU-side contract for the shader's spatial morph and culling gate.
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, message: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL",message])

func _run() -> void:
	_expect(HybridReliefPatch.morph_weight(0.0)==1.0 and HybridReliefPatch.morph_weight(1.4)==1.0,"Full near relief")
	_expect(HybridReliefPatch.morph_weight(2.2)==0.0 and HybridReliefPatch.morph_weight(5.0)==0.0,"Flat far endpoint")
	_expect(absf(HybridReliefPatch.morph_weight(1.8)-0.5)<0.000001,"Smooth midpoint")
	var monotonic := true
	var step_max := 0.0
	var old := 1.0
	for i in 1001:
		var w := HybridReliefPatch.morph_weight(1.4+0.8*i/1000.0)
		monotonic = monotonic and w<=old+0.000001
		step_max=maxf(step_max,old-w)
		old=w
	_expect(monotonic and step_max<0.0016,"Bounded continuous spatial fade")
	var patch := HybridReliefPatch.new()
	root.add_child(patch)
	_expect(is_equal_approx(patch.minimum_top_distance(Vector3(0,2.2,0)),2.2),"Exact vertical cutoff")
	_expect(is_equal_approx(patch.minimum_top_distance(Vector3(0.9,0,0)),0.1),"Nearest edge not centre")
	_expect(is_equal_approx(patch.minimum_top_distance(Vector3(0.9,0,0.9)),sqrt(0.02)),"Closest corner")
	patch.rotation_degrees.x=90.0
	patch.position.y=0.8
	_expect(is_equal_approx(patch.minimum_top_distance(Vector3(0,0.8,2.2)),2.2),"Wall rotated cutoff")
	patch.rotation_degrees=Vector3.ZERO
	patch.position=Vector3.ZERO
	patch.scale=Vector3(2,1,1)
	_expect(is_equal_approx(patch.minimum_top_distance(Vector3(1.7,0,0)),0.1),"Scaled tile bound")
	patch.transform=Transform3D(Basis(Vector3(1,0,0),Vector3.UP,Vector3(0.5,0,1)),Vector3.ZERO)
	_expect(patch.minimum_top_distance(Vector3(0,1,0))<=1.0,"Conservative shear fallback")
	patch.free()
	print("Progressive relief: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed==0 else 1)
