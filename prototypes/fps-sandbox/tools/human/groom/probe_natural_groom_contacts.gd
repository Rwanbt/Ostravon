extends SceneTree
## Static sample diagnostic, not collision qualification. Same guide IDs in
## both geometries; nearest signed distance only where feature sign is reliable.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const NaturalTexture = preload("res://systems/character/groom/curves/natural_texture.gd")
const Anatomical = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review or not lab.pick_surface.prepare_contacts():
		quit(1)
		return
	var ids: Array[int] = Distribution.select(lab.backend.canonical_neutral_positions(),192)
	var fitted: Dictionary = lab.backend.fitted
	var reference: Dictionary = {}
	for id: int in ids:
		reference[id] = NaturalTexture.generate(0.12,0,fitted.frames[id].inverse()*Vector3.DOWN,id+31891)
	for name: String in ["gravity","natural-lift0","natural-lift10","natural-lift20","corrected-lift0","corrected-lift10","corrected-lift20"]:
		var lift: float = float(name.get_slice("lift",1))/1000.0 if name!="gravity" else 0.0
		var candidate: Dictionary = reference if name=="gravity" else Anatomical.generate(fitted,ids,0.12,0,{"front_lift_m":lift})
		var corrected_count: int = 0
		if name.begins_with("corrected"):
			var corrected: Dictionary = Clearance.correct(fitted,candidate,lab.pick_surface)
			if corrected.size()!=ids.size():
				printerr("Clearance refused ",name)
				quit(1)
				return
			for id: int in ids:
				for i: int in candidate[id].size():
					if corrected[id][i].distance_to(candidate[id][i])>0.000002:
						corrected_count += 1
						break
			candidate = corrected
		if candidate.size()!=ids.size():
			quit(1)
			return
		var counts: Dictionary = {"guides":ids.size(),"corrected":corrected_count,"samples":0,"sign_reliable":0,"inward_over_2mm":0,"min_signed_m":0.0,"entering_segments":0,"segment_tests":0}
		for id: int in ids:
			var frame: Transform3D = lab.backend.follicle_frame(id)
			var points: PackedVector3Array = frame*candidate[id]
			for i: int in range(1,points.size()):
				for position: Vector3 in [points[i],points[i-1].lerp(points[i],0.5)]:
					counts.samples += 1
					var contact: Dictionary = lab.pick_surface.nearest_contact(position,0.020)
					if contact.get("sign_reliable",false):
						counts.sign_reliable += 1
						counts.min_signed_m = minf(counts.min_signed_m,contact.signed_distance)
						if contact.signed_distance< -0.002:
							counts.inward_over_2mm += 1
				# Skip the intentionally anchored first edge.
				if i>1:
					counts.segment_tests += 1
					var hit: Dictionary = lab.pick_surface.segment_contact(points[i-1],points[i])
					if hit.get("entering",false):
						counts.entering_segments += 1
		print("CONTACT ",name," ",JSON.stringify(counts))
	lab.queue_free()
	await process_frame
	quit(0)
