extends SceneTree
const Guide=preload("res://systems/character/groom/curves/guide_curve.gd")
const Frames=preload("res://systems/character/groom/curves/curve_frames.gd")
var checks: int=0
var failures: int=0
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for normal: Vector3 in [Vector3.UP,Vector3.FORWARD,Vector3.RIGHT,Vector3(0.3,0.8,0.5).normalized(),Vector3.DOWN]:
		for length: float in [0.025,0.12,0.24,0.40]:
			var initial: PackedVector3Array=Guide.natural(Vector3(0,1.6,0.08),normal,length,24)
			var guide:=Guide.new()
			expect(guide.initialize(initial),"Initialize curve")
			expect(absf(guide.arc_length()-length)<0.00001,"Actual physical length")
			for direction: Vector3 in [Vector3.DOWN,Vector3.LEFT,Vector3.UP,Vector3.BACK,Vector3.RIGHT]:
				expect(guide.comb(direction,0.85,0.05),"Comb arbitrary direction")
				expect(guide.points[0]==initial[0] and guide.points[1]==initial[1],"Root and growth direction preserved")
				for index: int in range(1,guide.points.size()):
					var delta: Vector3=guide.points[index]-guide.points[index-1]
					expect(absf(delta.length()-guide.lengths[index-1])<0.000001,"Segment length preserved")
					if index>1:
						expect(rad_to_deg(delta.angle_to(guide.points[index-1]-guide.points[index-2]))<55.01,"No sharp corner")
				var frames: Array[Basis]=Frames.transport(guide.points,normal)
				expect(frames.size()==guide.points.size(),"Stable frame per point")
				for index: int in frames.size():
					expect(absf(frames[index].determinant()-1.0)<0.00001,"Right handed orthonormal frame")
					if index>0:
						expect(frames[index].x.dot(frames[index-1].x)>0.0,"No frame inversion")
			var before: PackedVector3Array=guide.points.duplicate()
			expect(not guide.comb(Vector3.ZERO,0.5),"Reject invalid direction")
			expect(guide.comb(Vector3.LEFT,0.0) and guide.points==before,"Zero-strength exact no-op")
	print("Human groom curves: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
func expect(ok: bool,message: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",message)
