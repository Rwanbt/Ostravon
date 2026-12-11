extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Growth = preload("res://systems/character/groom/editing/guide_growth.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _contact(lab: Control, profile: int = -1) -> Vector2:
	for id: int in lab.backend.posed_curves:
		if profile>=0 and lab.identity.groom.curves.profile_for(id)!=profile:
			continue
		var points: PackedVector3Array = lab.backend.posed_curves[id]
		var world: Vector3 = lab.backend.body.to_global(points[points.size()/2])
		if lab.preview.camera.is_position_behind(world):
			continue
		var point: Vector2 = lab.preview.camera.unproject_position(world)
		if Rect2(Vector2.ZERO,Vector2(lab.preview.viewport.size)).has_point(point):
			var hits: Dictionary = lab._hits(point)
			if hits.has(id) and hits[id].falloff>0.5:
				return point
	return Vector2.INF

func _validate_expansion(lab: Control) -> void:
	var children: Dictionary = lab.backend.expanded_curves
	expect(children.size()==672,"All remaining canonical follicles covered")
	for id: int in children:
		var points: PackedVector3Array = children[id]
		var parent: int = lab.backend._expansion.parent_of(id)
		expect(not lab.backend.posed_curves.has(id) and lab.backend.posed_curves.has(parent),"Distinct authored and generated IDs")
		expect(points[0].distance_to(lab.backend.fitted.positions[id])<0.000001,"Root on fitted anatomical surface")
		var source: PackedVector3Array = lab.backend.posed_curves[parent]
		expect(source.size()==points.size(),"Parent topology")
		for index: int in range(1,points.size()):
			expect(absf(points[index].distance_to(points[index-1])-source[index].distance_to(source[index-1]))<0.000002,"Preserve parent segment length")

func _run() -> void:
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		printerr("Lab not ready")
		quit(1)
		return
	var before: Dictionary = lab.identity.groom.to_dictionary()
	var started: int = Time.get_ticks_usec()
	lab.dense_toggle.button_pressed = true
	print("Density preview build ms=",(Time.get_ticks_usec()-started)/1000.0)
	expect(lab.backend.posed_curves.size()==96,"96 authored guides remain")
	_validate_expansion(lab)
	expect(lab.identity.groom.to_dictionary()==before,"Expansion is not persisted")
	var old_parents: Dictionary = {}
	for id: int in lab.backend.expanded_curves:
		old_parents[id] = lab.backend._expansion.parent_of(id)
	for morph: int in [1,2,3,0]:
		expect(lab.select_morph(morph),"Morph refit")
		_validate_expansion(lab)
		for id: int in old_parents:
			expect(lab.backend._expansion.parent_of(id)==old_parents[id],"Parent assignment invariant across morphs")
	expect(lab.identity.groom.to_dictionary()==before,"Morph and density preserve document")
	lab.select_tool(7)
	expect(lab.texture_controls.visible,"Local curl menu visible")
	lab.texture_menu.select(4)
	lab.strength_slider.value = 1.0
	var contact: Vector2 = _contact(lab)
	expect(contact.is_finite(),"Visible brush contact")
	if contact.is_finite():
		lab._start_stroke(contact)
		lab._finish_stroke(true)
		var changed: Dictionary = lab.identity.groom.to_dictionary()
		var count: int = 0
		for entry: Dictionary in changed.data.guides:
			if entry.profile==4:
				count += 1
		expect(count>0 and count<96,"Only touched guides change local profile")
		expect(changed.data.parameters.profile==0,"Default generation profile unchanged")
		expect(changed!=before,"Texture brush actually edits document")
		_validate_expansion(lab)
		lab.undo()
		expect(lab.identity.groom.to_dictionary()==before,"Texture undo includes local profile")
		lab.redo()
		expect(lab.identity.groom.to_dictionary()==changed,"Texture redo exact")
		expect(lab.save_groom(),"Save mixed texture")
		lab.undo()
		expect(lab.load_groom() and lab.identity.groom.to_dictionary()==changed,"Reload mixed texture exact")
		var growth_contact: Vector2 = _contact(lab,4)
		expect(growth_contact.is_finite(),"Visible textured guide for local growth")
		if growth_contact.is_finite():
			lab.select_tool(3)
			var growth_before: Dictionary = lab.identity.groom.to_dictionary()
			var growth_hits: Dictionary = lab._hits(growth_contact)
			var sources: Dictionary = {}
			for id: int in growth_hits:
				sources[id] = lab.identity.groom.curves.points(id)
			lab._start_stroke(growth_contact)
			lab._finish_stroke(true)
			var growth_after: Dictionary = lab.identity.groom.to_dictionary()
			var curved_growth: int = 0
			for id: int in sources:
				var guide := Guide.new()
				if not guide.initialize(sources[id]):
					continue
				var profile: int = lab.identity.groom.curves.profile_for(id)
				var target: float = minf(1.0,guide.arc_length()+lab.growth_rate_slider.value*lab.GROW_INTERVAL*lab.strength_slider.value*growth_hits[id].falloff)
				var expected: PackedVector3Array = Growth.extend(sources[id],target,profile,id+31891)
				expect(lab.identity.groom.curves.points(id)==expected,"Growth uses each guide profile")
				if profile==4 and expected!=sources[id]:
					curved_growth += 1
			expect(curved_growth>0,"A textured guide actually grows")
			for index: int in growth_before.data.guides.size():
				expect(growth_before.data.guides[index].profile==growth_after.data.guides[index].profile,"Growth preserves local texture metadata")
			expect(growth_before!=growth_after,"Growth still works on mixed document")
	# Expanded preview is never presented as simulated hair.
	lab.sim_count.select(0)
	lab.sim_toggle.button_pressed = true
	expect(lab.backend.simulating() and lab.backend.expanded_curves.is_empty(),"Simulation hides unsimulated children")
	lab.sim_toggle.button_pressed = false
	expect(lab.backend.expanded_curves.size()==672,"Rest preview returns")
	lab.dense_toggle.button_pressed = false
	expect(lab.backend.expanded_curves.is_empty() and lab.backend.posed_curves.size()==96,"Toggle removes children only")
	lab.queue_free()
	await process_frame
	print("Human groom density studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
