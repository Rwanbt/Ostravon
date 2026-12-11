extends SceneTree
const Strands = preload("res://systems/character/groom/rendering/scalp_strand_expansion.gd")
const Flow = preload("res://systems/character/groom/rendering/scalp_flow_expansion.gd")
var checks: int = 0
var failures: int = 0
func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
func _line(root: Vector3) -> PackedVector3Array:
	var result := PackedVector3Array()
	for i: int in 13:
		result.append(root+Vector3.UP*0.01*i)
	return result
func _initialize() -> void:
	var p := PackedVector3Array([Vector3.ZERO,Vector3.RIGHT*0.02])
	var n := PackedVector3Array([Vector3.UP,Vector3.UP])
	var curves: Dictionary[int,PackedVector3Array] = {0:_line(p[0]),1:_line(p[1])}
	var samples: Dictionary = {
		"positions":PackedVector3Array([Vector3.RIGHT*0.001,Vector3.RIGHT*0.002,Vector3.RIGHT*0.003,Vector3.RIGHT*0.021,Vector3.RIGHT*0.004]),
		"normals":PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP]),
		"parents":PackedInt32Array([0,0,0,1,0]),
		"margins":PackedFloat32Array([0.0,0.008,0.008,0.008,0.022]),
		"hairline_weights":PackedFloat32Array([1.0,1.0,0.0,1.0,1.0])}
	var pins: Dictionary = {1:[0.5]}
	var saved: Dictionary = curves.duplicate(true)
	var a: Dictionary = Strands.expand(samples,p,n,curves,pins)
	var b: Dictionary = Strands.expand(samples,p,n,curves,pins,{"regional_taper":1.0})
	if a.is_empty() or b.is_empty() or b.curves.size()!=5:
		printerr("Invalid fixture ",b)
		quit(1)
		return
	expect(a.curves[0]==b.curves[0] and a.width_scales[0]==b.width_scales[0],"Boundary fade remains identical")
	expect(b.width_scales[1]==1.0 and b.curves[1][-1].y>a.curves[1][-1].y and absf(b.curves[1][-1].y-0.12)<0.000002,"Narrower anterior taper restores full nominal length and width inside band")
	for id: int in [2,3,4]:
		expect(a.curves[id]==b.curves[id] and a.width_scales[id]==b.width_scales[id],"Uninfluenced or attached strands identical")
	expect(a.pin_fractions==b.pin_fractions and b.max_pin_error_m<=0.000002,"Pins identical")
	expect(curves==saved,"Source immutable")
	var half: Dictionary = Strands.expand(samples,p,n,curves,pins,{"regional_taper":0.5})
	expect(a.width_scales[1]<half.width_scales[1] and half.width_scales[1]<b.width_scales[1],"Intermediate strength")
	var flow: Dictionary = Flow.expand(samples,p,n,curves,pins,{},{"regional_taper":1.0,"strength":1.0})
	expect(flow.curves==b.curves and flow.width_scales==b.width_scales,"Flow forwards taper option")
	expect(Strands.expand(samples,p,n,curves,pins,{"regional_taper":NAN}).is_empty(),"Reject invalid taper")
	var bad: Dictionary = samples.duplicate(true)
	bad.hairline_weights = PackedFloat32Array([1.0])
	expect(Strands.expand(bad,p,n,curves,pins,{"regional_taper":1.0}).is_empty(),"Reject incomplete weights")
	expect(Strands.expand(bad,p,n,curves,pins).curves==a.curves,"Legacy ignores regional weights when disabled")
	print("Human groom regional taper: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
