extends SceneTree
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
	var line := PackedVector3Array([Vector3.ZERO,Vector3.RIGHT,Vector3.RIGHT*2.0])
	var arc := PackedFloat64Array([0.0,0.5,1.0])
	var m: Dictionary = Metrics.measure(line,line,arc)
	expect(m.max_error_m==0.0 and m.rms_error_m==0.0 and m.length_retained==1.0 and m.turn_retained==null,"Identity")
	var elbow := PackedVector3Array([Vector3.ZERO,Vector3.RIGHT,Vector3.RIGHT+Vector3.UP])
	var chord := PackedVector3Array([elbow[0],elbow[-1]])
	m = Metrics.measure(elbow,chord,PackedFloat64Array([0.0,1.0]))
	expect(absf(m.max_error_m-sqrt(0.5))<0.000001,"Elbow max exact")
	expect(absf(m.rms_error_m-sqrt(1.0/6.0))<0.000001,"Elbow RMS integral exact")
	expect(absf(m.length_retained-sqrt(0.5))<0.000001 and m.turn_retained==0.0,"Length and turn lost")
	expect(m.root_error_m==0.0 and m.tip_error_m==0.0 and m.extent_error_m==0.0,"Extents alone do not measure shape")
	m = Metrics.measure(line,PackedVector3Array([Vector3.ZERO,Vector3.RIGHT*0.5,Vector3.RIGHT*2.0]),PackedFloat64Array([0.0,0.25,1.0]))
	expect(m.max_error_m<0.000001 and m.rms_error_m<0.000001,"Different knots, identical path")
	expect(Metrics.measure(line,line,PackedFloat64Array([0.0,0.0,1.0])).is_empty(),"Reject duplicate fractions")
	expect(Metrics.measure(line,line,PackedFloat64Array([0.0,0.5,0.9])).is_empty(),"Reject absent endpoint")
	expect(Metrics.measure(PackedVector3Array([Vector3.ZERO,Vector3.ZERO]),chord,PackedFloat64Array([0.0,1.0])).is_empty(),"Reject degenerate source")
	expect(Metrics.measure(line,PackedVector3Array([Vector3.ZERO,Vector3.INF,Vector3.ONE]),arc).is_empty(),"Reject nonfinite")
	print("Human groom longitudinal metrics: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
