extends SceneTree
const Shape = preload("res://systems/character/groom/editing/guide_shape_tools.gd")
const NaturalTexture = preload("res://systems/character/groom/curves/natural_texture.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _bending_energy(points: PackedVector3Array) -> float:
	var energy: float = 0.0
	for index: int in range(2,points.size()):
		var first: Vector3 = (points[index-1]-points[index-2]).normalized()
		var second: Vector3 = (points[index]-points[index-1]).normalized()
		energy += pow(first.angle_to(second),2.0)
	return energy

func _verify_lengths(source: PackedVector3Array, result: PackedVector3Array, label: String) -> void:
	expect(Set.valid_curve(0,result) and result.size()==source.size(),label+" valid geometry")
	if result.size()!=source.size():
		return
	expect(result[0]==source[0] and result[1]==source[1],label+" pins exact")
	for index: int in range(1,source.size()):
		expect(absf(result[index].distance_to(result[index-1])-source[index].distance_to(source[index-1]))<0.000001,label+" length")
	var original := Guide.new()
	var actual := Guide.new()
	expect(original.initialize(source) and actual.initialize(result) and absf(actual.arc_length()-original.arc_length())<0.000002,label+" total length")

func _run() -> void:
	for profile: int in NaturalTexture.NAMES.size():
		var initial: PackedVector3Array = NaturalTexture.generate(0.12,profile,Vector3(1,0,0),73)
		var smoothed: PackedVector3Array = Shape.smooth(initial,0.8,0.5)
		var raised: PackedVector3Array = Shape.volume(initial,0.8,true)
		var lowered: PackedVector3Array = Shape.volume(raised,0.8,false)
		_verify_lengths(initial,smoothed,"Smooth "+str(profile))
		_verify_lengths(initial,raised,"Lift "+str(profile))
		_verify_lengths(raised,lowered,"Flatten "+str(profile))
		expect(Shape.smooth(initial,0.0,0.5)==initial and Shape.volume(initial,0.0)==initial,"Zero influence identity")
		expect(smoothed==Shape.smooth(initial,0.8,0.5) and raised==Shape.volume(initial,0.8,true),"Deterministic")
		expect(_bending_energy(smoothed)<=_bending_energy(initial)+0.000001,"Smoothing reduces angular energy "+str(profile))
		# After the lift ramp, the tail is a rigid rotation of the authored
		# geometry: every relative angle (including a tight coil) is retained.
		for index: int in range(ceili(float(initial.size())*0.65),initial.size()):
			var original: Vector3 = (initial[index]-initial[index-1]).normalized()
			var previous: Vector3 = (initial[index-1]-initial[index-2]).normalized()
			var edited: Vector3 = (raised[index]-raised[index-1]).normalized()
			var edited_previous: Vector3 = (raised[index-1]-raised[index-2]).normalized()
			expect(absf(original.dot(previous)-edited.dot(edited_previous))<0.00003,"Lift preserves distal curl angle")
	# Horizontal shaft: lift must increase actual outward height; flatten
	# must reduce it, without ever directing the shaft into the skin.
	var flat := PackedVector3Array([Vector3.ZERO,Vector3(0,0.005,0)])
	for index: int in 15:
		flat.append(flat[-1]+Vector3(0.005,0,0))
	var lifted: PackedVector3Array = Shape.volume(flat,1.0,true)
	var flattened: PackedVector3Array = Shape.volume(lifted,1.0,false)
	expect(lifted[-1].y>flat[-1].y+0.03,"Lift has visible height effect")
	expect(flattened[-1].y<lifted[-1].y-0.02 and flattened[-1].y>=0.0,"Flatten moves toward tangent not inward")
	# Only directions in the local window change; prefix exactly unchanged,
	# distal segment vectors unchanged outside the window (translation allowed).
	var curly: PackedVector3Array = NaturalTexture.generate(0.12,6,Vector3.RIGHT,73)
	var local: PackedVector3Array = Shape.smooth(curly,1.0,0.5,0.15)
	for index: int in 5:
		expect(local[index].distance_to(curly[index])<0.000001,"Outside window prefix unchanged")
	expect((local[-1]-local[-2]).is_equal_approx(curly[-1]-curly[-2]),"Outside window terminal tangent unchanged")
	expect(Shape.smooth(curly,NAN,0.5).is_empty() and Shape.smooth(curly,0.5,-1.0).is_empty() and Shape.volume(curly,1.1).is_empty(),"Reject invalid parameters")
	print("Human groom shape tools: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
