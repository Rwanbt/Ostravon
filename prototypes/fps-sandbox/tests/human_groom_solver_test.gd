extends SceneTree

const Fixture=preload("res://tools/human/groom/solver_fixture.gd")
const Solver=preload("res://systems/character/groom/simulation/xpbd_guide.gd")
var checks: int=0
var failures: int=0
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var rest: PackedVector3Array=Fixture.curves()[0]
	var solver:=Solver.new()
	expect(solver.initialize(rest),"Initialize reference guide")
	var identical:=Solver.new()
	expect(identical.initialize(rest),"Initialize second guide")
	expect(not solver.step(0.0,Transform3D.IDENTITY,Vector3.DOWN),"Reject invalid step")
	var anchor:=Transform3D.IDENTITY
	for frame: int in 240:
		for substep: int in 2:
			solver.step(Fixture.DT*0.5,anchor,Vector3.DOWN*9.81)
			identical.step(Fixture.DT*0.5,anchor,Vector3.DOWN*9.81)
	var original: Array[PackedVector3Array]=[rest]
	var result: Array[PackedVector3Array]=[solver.positions]
	var metrics: Dictionary=Fixture.metrics(original,result)
	expect(metrics.valid and metrics.root_error_mm<0.1,"Pinned roots")
	expect(metrics.rms_segment_error_pct<=1.0 and metrics.max_segment_error_pct<=3.0,"Reference straight guide length")
	expect(metrics.mean_tip_drop_m>0.15 and metrics.max_turn_deg<80.0,"Gravity without sharp kink")
	expect(solver.positions==identical.positions,"Deterministic fixed steps")
	# Move the attachment continuously, then allow settling.
	for frame: int in 180:
		anchor.origin=Vector3(0.07*minf(float(frame)/60.0,1.0),0.0,0.0)
		for substep: int in 2:
			solver.step(Fixture.DT*0.5,anchor,Vector3.DOWN*9.81)
	result=[solver.positions]
	metrics=Fixture.metrics(original,result,anchor.origin)
	expect(metrics.root_error_mm<0.1 and metrics.max_segment_error_pct<=3.0,"Attachment follows movement and settles")
	var obstacle:=Solver.new()
	obstacle.initialize(rest)
	var center: Vector3=rest[2]+Vector3(0.0,-0.085,0.0)
	var radius: float=0.045
	for frame: int in 240:
		for substep: int in 2:
			obstacle.step(Fixture.DT*0.5,Transform3D.IDENTITY,Vector3.DOWN*9.81,Vector4(center.x,center.y,center.z,radius))
	var min_clearance: float=INF
	for i: int in range(2,obstacle.positions.size()):
		min_clearance=minf(min_clearance,obstacle.positions[i].distance_to(center)-radius)
	expect(min_clearance>=-0.00001,"Sphere point collision")
	print("Obstacle point minimum clearance m=",min_clearance," (segment penetration not qualified)")
	print("Human groom solver: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
func expect(ok: bool,message: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",message)
