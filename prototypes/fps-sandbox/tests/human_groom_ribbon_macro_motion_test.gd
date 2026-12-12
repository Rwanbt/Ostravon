extends SceneTree

const Motion = preload("res://systems/character/groom/rendering/scalp_ribbon_macro_motion.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var a = Motion.new()
	var b = Motion.new()
	var rest := Transform3D(Basis(Vector3.RIGHT,0.2),Vector3(0.1,1.6,-0.05))
	expect(not a.update(rest,1.0/60.0),"Reject unconfigured update")
	expect(a.configure(rest) and b.configure(rest),"Configure valid rigid head")
	expect(a.rigid_transform().is_equal_approx(Transform3D.IDENTITY),"Identity baseline")
	var peak: float = 0.0
	for frame: int in range(1,121):
		var t: float = frame/60.0
		var head: Transform3D = _pose(rest,t)
		var good: bool = a.update(head,1.0/60.0) and b.update(head,1.0/60.0)
		expect(good and a.angle()==b.angle(),"Deterministic pose sequence")
		expect(absf(a.angle())<=Motion.MAX_ANGLE_RAD and is_finite(a.angle()),"Bounded finite angle")
		peak = maxf(peak,absf(a.angle()))
	expect(peak>0.005,"Head acceleration produces visible candidate angle")
	_verify_isometry(peak)
	var last: Transform3D = _pose(rest,2.0)
	expect(a.rigid_transform().is_equal_approx(last*rest.inverse()),"Rigid head transform independent")
	for frame: int in 180:
		a.update(last,1.0/60.0)
	expect(absf(a.angle())<0.00001,"Stationary settling")
	_verify_fixed_steps(rest)
	_verify_resets(a,rest,last)
	print("RIBBON_MACRO_MOTION_CPU checks=",checks," failures=",failures," peak_angle_rad=",peak)
	print("%d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _pose(rest: Transform3D,t: float) -> Transform3D:
	return rest*Transform3D(Basis(Vector3.UP,0.35*sin(5.0*t)),Vector3.ZERO)

func _verify_isometry(angle: float) -> void:
	var curves: Array[PackedVector3Array] = [
		PackedVector3Array([Vector3(0.1,1.6,0),Vector3(0.1,1.62,0),Vector3(0.14,1.65,0.02),Vector3(0.16,1.61,0.05)]),
		PackedVector3Array([Vector3.ZERO,Vector3(0.02,0.01,0.03),Vector3(0.05,0.04,0.02),Vector3(0.02,-0.02,0.01)])]
	for curve: PackedVector3Array in curves:
		var axis: Vector3 = (curve[1]-curve[0]).normalized()
		var moved := PackedVector3Array()
		for point: Vector3 in curve:
			var offset: Vector3 = point-curve[0]
			# CPU reference for the shader's Rodrigues rotation.
			moved.append(curve[0]+offset*cos(angle)+axis.cross(offset)*sin(angle)+axis*axis.dot(offset)*(1.0-cos(angle)))
		expect(moved[0].distance_to(curve[0])<0.000001 and moved[1].distance_to(curve[1])<0.000001,"Root and first edge pinned")
		expect(moved[-1].distance_to(curve[-1])>0.0001,"Curved tip actually moves")
		for index: int in range(1,curve.size()):
			expect(absf(moved[index].distance_to(moved[index-1])-curve[index].distance_to(curve[index-1]))<0.000001,"Every edge length preserved")
		for i: int in curve.size():
			for j: int in range(i+1,curve.size()):
				expect(absf(moved[i].distance_to(moved[j])-curve[i].distance_to(curve[j]))<0.000001,"All pairwise distances preserved")

func _verify_fixed_steps(rest: Transform3D) -> void:
	var coarse = Motion.new()
	var fine = Motion.new()
	coarse.configure(rest)
	fine.configure(rest)
	for frame: int in range(1,61):
		var previous: Transform3D = _pose(rest,(frame-1)/60.0)
		var head: Transform3D = _pose(rest,frame/60.0)
		var middle: Transform3D = previous.interpolate_with(head,0.5)
		coarse.update(head,1.0/60.0)
		fine.update(middle,1.0/120.0)
		fine.update(head,1.0/120.0)
		expect(absf(coarse.angle()-fine.angle())<0.00001,"Fixed cadence agrees for equivalent sampled pose path")
		expect(coarse.metrics().last_steps==2 and fine.metrics().last_steps==1,"Bounded fixed step count")

func _verify_resets(motion,rest: Transform3D,last: Transform3D) -> void:
	var teleported: Transform3D = last
	teleported.origin += Vector3.RIGHT
	expect(motion.update(teleported,1.0/60.0) and motion.angle()==0.0 and motion.metrics().last_reset=="teleport","Translation teleport resets")
	expect(motion.rigid_transform().is_equal_approx(teleported*rest.inverse()),"Teleport retains initial baseline")
	var turned: Transform3D = teleported*Transform3D(Basis(Vector3.UP,1.0),Vector3.ZERO)
	expect(motion.update(turned,1.0/60.0) and motion.angle()==0.0 and motion.metrics().reset_count==2,"Angular teleport resets")
	expect(motion.update(last,0.2) and motion.metrics().last_reset=="long_frame" and motion.angle()==0.0,"Long frame resets")
	var prior: Transform3D = motion.rigid_transform()
	var count: int = motion.metrics().update_count
	expect(not motion.update(last,NAN) and not motion.update(last,-0.01),"Reject invalid delta time")
	expect(not motion.update(Transform3D(Basis.from_scale(Vector3(2,1,1)),Vector3.ZERO),0.01),"Reject nonrigid pose")
	expect(motion.rigid_transform()==prior and motion.metrics().update_count==count,"Invalid inputs preserve state")
	expect(motion.update(turned,0.0) and motion.angle()==0.0 and motion.metrics().last_reset=="explicit_pose" and motion.rigid_transform().is_equal_approx(turned*rest.inverse()),"Explicit pose reset preserves original baseline")
	expect(motion.configure(last) and motion.angle()==0.0 and motion.metrics().reset_count==0 and motion.rigid_transform().is_equal_approx(Transform3D.IDENTITY),"Reconfigure resets baseline")

func expect(condition: bool,message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition
