extends SceneTree
const Fixture=preload("res://tools/human/groom/solver_fixture.gd")
const Solver=preload("res://systems/character/groom/simulation/xpbd_guide.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var rest: Array[PackedVector3Array]=Fixture.curves()
	var guides: Array[RefCounted]=[]
	for points: PackedVector3Array in rest:
		var guide: RefCounted=Solver.new()
		if not guide.initialize(points):
			quit(1)
			return
		guides.append(guide)
	var durations:=PackedFloat32Array()
	for frame: int in 240:
		var start: int=Time.get_ticks_usec()
		for guide: RefCounted in guides:
			for substep: int in 2:
				if not guide.step(Fixture.DT*0.5,Transform3D.IDENTITY,Vector3.DOWN*9.81):
					quit(1)
					return
		if frame>=60:
			durations.append((Time.get_ticks_usec()-start)/1000.0)
	var current: Array[PackedVector3Array]=[]
	for guide: RefCounted in guides:
		current.append(guide.positions)
	durations.sort()
	print("CPU ",JSON.stringify(Fixture.metrics(rest,current)))
	print("CPU solve p50_ms=",durations[90]," p95_ms=",durations[171]," frames=",durations.size())
	quit(0)
