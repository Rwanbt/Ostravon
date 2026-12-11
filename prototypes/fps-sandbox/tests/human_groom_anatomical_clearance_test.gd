extends SceneTree

const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Anatomical = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
const PickSurface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
var checks: int = 0
var failures: int = 0
var max_length_error: float = 0.0

func _initialize() -> void:
	_run.call_deferred()

func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition

func _measure(fitted: Dictionary, curves: Dictionary, surface: PickSurface) -> Dictionary:
	var counts: Dictionary = {"guides":curves.size(),"samples":0,"sign_reliable":0,"unknown_near":0,"no_nearest":0,"inward_over_2mm":0,"min_signed_m":0.0,"entering_segments":0,"unknown_crossings":0,"exiting_segments":0,"segment_tests":0}
	for id: int in curves:
		var frame := Transform3D(fitted.frames[id],fitted.positions[id])
		var points: PackedVector3Array = frame*curves[id]
		for i: int in range(1,points.size()):
			for position: Vector3 in [points[i],points[i-1].lerp(points[i],0.5)]:
				counts.samples += 1
				var contact: Dictionary = surface.nearest_contact(position,0.020)
				if contact.get("sign_reliable",false):
					counts.sign_reliable += 1
					counts.min_signed_m = minf(counts.min_signed_m,contact.signed_distance)
					if contact.signed_distance< -0.002:
						counts.inward_over_2mm += 1
				elif contact.is_empty():
					counts.no_nearest += 1
				else:
					counts.unknown_near += 1
			if i>1:
				counts.segment_tests += 1
				var hit: Dictionary = surface.segment_contact(points[i-1],points[i])
				if hit.get("entering",false):
					counts.entering_segments += 1
				elif not hit.is_empty():
					if hit.sign_reliable:
						counts.exiting_segments += 1
					else:
						counts.unknown_crossings += 1
	return counts

func _fixture(fitted: Dictionary, ids: Array[int], surface: PickSurface, profile: int) -> Dictionary:
	var label: String = "%d guides profile %d"%[ids.size(),profile]
	var source: Dictionary = Anatomical.generate(fitted,ids,0.12,profile)
	if not expect(source.size()==ids.size(),label+" source generated"):
		return {}
	var saved: Dictionary = source.duplicate(true)
	var before: Dictionary = _measure(fitted,source,surface)
	var started: int = Time.get_ticks_usec()
	var corrected: Dictionary = Clearance.correct(fitted,source,surface)
	print("CLEARANCE ",label," correction_ms=",float(Time.get_ticks_usec()-started)/1000.0," before=",JSON.stringify(before))
	if not expect(corrected.size()==source.size(),label+" atomic success"):
		# Localize failing roots using the same input without changing production code.
		for id: int in ids:
			if Clearance.correct(fitted,{id:source[id]},surface).is_empty():
				print("REFUSED ROOT ",id," position=",fitted.positions[id])
		return {}
	expect(source==saved,label+" input unchanged")
	var max_displacement: float = 0.0
	var sum_displacement: float = 0.0
	var samples: int = 0
	var raw_max_turn: float = 0.0
	var corrected_max_turn: float = 0.0
	var raw_over_90: int = 0
	var corrected_over_90: int = 0
	for id: int in ids:
		var original: PackedVector3Array = source[id]
		var actual: PackedVector3Array = corrected[id]
		if not expect(actual.size()==original.size(),label+" topology preserved"):
			continue
		expect(actual[0]==original[0] and actual[1]==original[1],label+" exact pins")
		for i: int in range(1,original.size()):
			var error: float = absf(actual[i].distance_to(actual[i-1])-original[i].distance_to(original[i-1]))
			max_length_error = maxf(max_length_error,error)
			expect(error<=0.000002,label+" exact edge length within 2um")
			var displacement: float = actual[i].distance_to(original[i])
			max_displacement = maxf(max_displacement,displacement)
			sum_displacement += displacement
			samples += 1
			if i>1:
				var raw_turn: float = rad_to_deg((original[i-1]-original[i-2]).angle_to(original[i]-original[i-1]))
				var corrected_turn: float = rad_to_deg((actual[i-1]-actual[i-2]).angle_to(actual[i]-actual[i-1]))
				raw_max_turn = maxf(raw_max_turn,raw_turn)
				corrected_max_turn = maxf(corrected_max_turn,corrected_turn)
				raw_over_90 += int(raw_turn>90.0)
				corrected_over_90 += int(corrected_turn>90.0)
	var after: Dictionary = _measure(fitted,corrected,surface)
	print("CLEARANCE ",label," after=",JSON.stringify(after)," max_displacement_mm=",max_displacement*1000.0," mean_displacement_mm=",sum_displacement/maxi(1,samples)*1000.0)
	print("TURN ",label," raw_max_deg=",raw_max_turn," corrected_max_deg=",corrected_max_turn," raw_over_90=",raw_over_90," corrected_over_90=",corrected_over_90)
	expect(corrected_max_turn<=maxf(90.0,minf(110.0,raw_max_turn+5.0))+0.001,label+" bounded adjacent turns")
	if profile==0:
		expect(corrected_over_90==0,label+" no straight guide reversals")
	expect(after.inward_over_2mm==0,label+" no reliable inward samples over 2mm")
	expect(after.entering_segments==0 and after.exiting_segments==0 and after.unknown_crossings==0,label+" no observed free segment crossings")
	expect(after.sign_reliable>0,label+" actual reliable signed samples")
	return corrected

func _pinned_refusal() -> void:
	# Two opposing surfaces make the first authored edge irreconcilable
	# without moving its fixed endpoint. The lower triangle is the root.
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-0.1,0,-0.1),Vector3(0.1,0,-0.1),Vector3(0,0,0.1),
		Vector3(-0.1,0.01,-0.1),Vector3(0,0.01,0.1),Vector3(0.1,0.01,-0.1)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP,Vector3.DOWN,Vector3.DOWN,Vector3.DOWN])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2,3,4,5])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var body := MeshInstance3D.new()
	body.mesh = mesh
	var surface := PickSurface.new()
	if not expect(surface.fit(body) and surface.prepare_contacts(),"Synthetic opposing planes"):
		body.free()
		return
	var positions := PackedVector3Array()
	positions.resize(768)
	var frames: Array[Basis] = []
	frames.resize(768)
	frames.fill(Basis.IDENTITY)
	var fitted: Dictionary = {"positions":positions,"frames":frames}
	var good := PackedVector3Array([Vector3.ZERO,Vector3(0,0.002,0),Vector3(0.005,0.002,0),Vector3(0.01,0.002,0)])
	var bad := PackedVector3Array([Vector3.ZERO,Vector3(0,0.015,0),Vector3(0.005,0.015,0),Vector3(0.01,0.015,0)])
	var contact: Dictionary = surface.nearest_contact(bad[1],0.020)
	expect(contact.get("sign_reliable",false) and contact.signed_distance< -0.002,"Pinned endpoint has reliable inward sign")
	expect(Clearance.correct(fitted,{0:good},surface).size()==1,"Feasible guide accepted")
	var batch: Dictionary = {0:good,1:bad}
	var snapshot: Dictionary = batch.duplicate(true)
	expect(Clearance.correct(fitted,batch,surface).is_empty(),"Impossible pinned guide refuses entire batch")
	expect(batch==snapshot,"Impossible correction does not mutate input")
	body.free()

func _run() -> void:
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not expect(lab.ready_for_review and lab.pick_surface.prepare_contacts(),"Canonical studio rest mesh available"):
		quit(1)
		return
	var fitted: Dictionary = lab.backend.fitted
	var ids: Array[int] = Distribution.select(lab.backend.canonical_neutral_positions(),192)
	var dense: Array[int] = Distribution.select(lab.backend.canonical_neutral_positions(),768)
	var corrected: Dictionary = _fixture(fitted,ids,lab.pick_surface,0)
	var all: Dictionary = _fixture(fitted,dense,lab.pick_surface,0)
	if not corrected.is_empty() and not all.is_empty():
		for id: int in corrected:
			expect(all[id]==corrected[id],"Density-independent correction")
	_fixture(fitted,ids,lab.pick_surface,4)
	if not corrected.is_empty():
		var id: int = ids[0]
		var source: Dictionary = Anatomical.generate(fitted,[id] as Array[int],0.12,0)
		expect(Clearance.correct(fitted,source,lab.pick_surface)=={id:corrected[id]},"Deterministic subset correction")
		var bad: Dictionary = source.duplicate()
		bad[768] = source[id]
		expect(Clearance.correct(fitted,bad,lab.pick_surface).is_empty(),"Reject invalid root atomically")
		var wrong: Dictionary = fitted.duplicate(true)
		wrong.positions[id] += Vector3.UP*0.1
		expect(Clearance.correct(wrong,source,lab.pick_surface).is_empty(),"Reject mismatched surface snapshot")
		expect(Clearance.correct(fitted,source,PickSurface.new()).is_empty(),"Reject unfitted surface")
	_pinned_refusal()
	print("Max length error um=",max_length_error*1000000.0)
	lab.queue_free()
	await process_frame
	print("Human anatomical groom clearance: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
