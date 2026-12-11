extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const Edit = preload("res://systems/character/groom/editing/guide_edit_session.gd")
const NaturalTexture = preload("res://systems/character/groom/curves/natural_texture.gd")
const Growth = preload("res://systems/character/groom/editing/guide_growth.gd")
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

func _find_contact(lab: Control) -> Vector2:
	for id: int in lab.backend.posed_curves:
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

func _test_growth_curves() -> void:
	for profile: int in NaturalTexture.NAMES.size():
		var initial: PackedVector3Array = NaturalTexture.generate(0.06,profile,Vector3.DOWN,73)
		var grown: PackedVector3Array = Growth.extend(initial,0.08,profile,73)
		var guide := Guide.new()
		expect(guide.initialize(grown) and absf(guide.arc_length()-0.08)<0.000002,"Growth exact length, profile %d"%profile)
		expect(grown.slice(0,initial.size())==initial,"Growth preserves authored prefix, profile %d"%profile)
		expect(grown==Growth.extend(initial,0.08,profile,73),"Growth deterministic")
		if grown.size()>initial.size():
			var previous: Vector3 = (initial[-1]-initial[-2]).normalized()
			var max_turn: float = 0.0
			for i: int in range(initial.size(),grown.size()):
				var tangent: Vector3 = (grown[i]-grown[i-1]).normalized()
				max_turn = maxf(max_turn,previous.angle_to(tangent))
				previous = tangent
			expect(max_turn<deg_to_rad(50.0),"Growth has no abrupt tip turn")
			if profile>0:
				expect(max_turn>deg_to_rad(0.2),"Growth continues wave or curl")
	var tight: PackedVector3Array = NaturalTexture.generate(0.18,9,Vector3.DOWN,73)
	var capped: PackedVector3Array = Growth.extend(tight,0.40,9,73)
	var guide := Guide.new()
	expect(guide.initialize(capped) and capped.size()==Set.MAX_POINTS and guide.arc_length()<0.40,"Tight curl stops at resolution limit")
	expect(Growth.extend(tight,NAN,9,73).is_empty(),"Reject nonfinite growth target")

func _test_growth_hold(lab: Control, original: Dictionary, position: Vector2) -> void:
	lab.select_tool(3)
	expect(lab.growth_controls.visible and lab._tool_buttons[3].text=="Allonger","Dedicated growth controls")
	lab.growth_rate_slider.value = 0.20
	lab._start_stroke(position)
	var immediate: float = lab.brush.growth_max_m
	expect(immediate>0.001 and not lab.growth_timer.is_stopped(),"Immediate first growth tick")
	await create_timer(0.29).timeout
	expect(lab.brush.growth_max_m>immediate+0.015,"Stationary hold continuously grows")
	var changed: Dictionary = lab.identity.groom.to_dictionary()
	var count: int = 0
	for i: int in original.data.guides.size():
		if original.data.guides[i]!=changed.data.guides[i]:
			count += 1
	expect(count>0 and count<original.data.guides.size(),"Growth is local, not global")
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	lab._input(release)
	expect(lab.growth_timer.is_stopped(),"Release outside viewport stops timer")
	await create_timer(0.20).timeout
	expect(lab.identity.groom.to_dictionary()==changed,"No further growth after release")
	lab.undo()
	expect(lab.identity.groom.to_dictionary()==original,"Whole hold is one undo transaction")
	lab.redo()
	expect(lab.identity.groom.to_dictionary()==changed,"Redo full growth")
	lab.undo()
	lab.growth_rate_slider.value = 0.05
	lab._start_stroke(position)
	var slow: float = lab.brush.growth_max_m
	lab._finish_stroke(false)
	lab.growth_rate_slider.value = 0.20
	lab._start_stroke(position)
	expect(lab.brush.growth_max_m>slow*3.5,"Growth rate controls actual amount")
	lab._finish_stroke(false)
	expect(lab.identity.groom.to_dictionary()==original and lab.growth_timer.is_stopped(),"Cancelled growth exact rollback")
	lab.select_tool(0)
	expect(not lab.growth_controls.visible,"Growth settings only visible for growth tool")

func _test_shape_brushes(lab: Control, original: Dictionary) -> void:
	for kind: int in [4,5,6]:
		var contact: Vector2 = _find_contact(lab)
		expect(contact.is_finite(),"Visible contact for shape brush %d"%kind)
		if not contact.is_finite():
			continue
		lab.select_tool(kind)
		expect(lab.shape_hint.visible and not lab.growth_controls.visible,"Contextual tool help")
		lab.strength_slider.value = 1.0
		lab._start_stroke(contact)
		var changed: Dictionary = lab.identity.groom.to_dictionary()
		expect(changed!=original,"Shape tool %d changes actual guide geometry"%kind)
		var count: int = 0
		for i: int in original.data.guides.size():
			if changed.data.guides[i]!=original.data.guides[i]:
				count += 1
				var before: Array = original.data.guides[i].points
				var after: Array = changed.data.guides[i].points
				expect(before.size()==after.size() and before[0]==after[0] and before[1]==after[1],"Shape brush preserves pinned points and sample count")
				for j: int in range(1,before.size()):
					var a := Vector3(before[j][0],before[j][1],before[j][2])
					var b := Vector3(before[j-1][0],before[j-1][1],before[j-1][2])
					var c := Vector3(after[j][0],after[j][1],after[j][2])
					var d := Vector3(after[j-1][0],after[j-1][1],after[j-1][2])
					expect(absf(a.distance_to(b)-c.distance_to(d))<0.000001,"Shape brush preserves edge")
		expect(count>0 and count<original.data.guides.size(),"Shape brush acts locally")
		# Deforming a foreground guide may reveal other guides. Previously
		# touched guides must remain unchanged, but newly revealed ones may edit.
		lab._update_stroke(contact,Vector2.ZERO)
		var final_shape: Dictionary = lab.identity.groom.to_dictionary()
		for i: int in original.data.guides.size():
			if changed.data.guides[i]!=original.data.guides[i]:
				expect(final_shape.data.guides[i]==changed.data.guides[i],"Shape tool one edit per guide per pass")
		lab._finish_stroke(true)
		lab.undo()
		expect(lab.identity.groom.to_dictionary()==original,"Shape tool %d undo exact"%kind)
		lab.redo()
		expect(lab.identity.groom.to_dictionary()==final_shape,"Shape tool %d redo exact"%kind)
		lab.undo()
	lab.strength_slider.value = 0.75
	lab.select_tool(0)
	expect(not lab.shape_hint.visible,"No irrelevant help in comb mode")

func _run() -> void:
	_test_growth_curves()
	# Sculpt primitives tested separately from interaction.
	var curly: PackedVector3Array = NaturalTexture.generate(0.12,8,Vector3.DOWN,73)
	var swept: PackedVector3Array = Edit.sweep(curly,Vector3.LEFT,0.9)
	var grabbed: PackedVector3Array = Edit.grab(curly,curly.size()/2,curly[curly.size()/2]+Vector3(0.025,0,0),0.8)
	for result: PackedVector3Array in [swept,grabbed]:
		expect(result!=curly and result.size()==curly.size(),"Sculpt changes curve")
		expect(result[0]==curly[0] and result[1]==curly[1],"Pinned sculpt root")
		for i: int in range(1,curly.size()):
			expect(absf(result[i].distance_to(result[i-1])-curly[i].distance_to(curly[i-1]))<0.000001,"Curly sculpt preserves edge")
	var straight: PackedVector3Array = NaturalTexture.generate(0.12,0,Vector3.DOWN,73)
	var handle: int = straight.size()-1
	var target: Vector3 = straight[handle]+Vector3(0.025,0.015,0)
	var moved: PackedVector3Array = Edit.grab(straight,handle,target,1.0)
	expect(moved[handle].distance_to(target)<straight[handle].distance_to(target),"Grab approaches target")
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		printerr("Studio not ready: ",lab.status.text)
		quit(1)
		return
	expect(lab.identity.groom.curves.count()==96 and lab.backend.posed_curves.size()==96,"Actual model and 96 persisted guides")
	var original: Dictionary = lab.identity.groom.to_dictionary()
	var front: Vector2 = _find_contact(lab)
	expect(front.is_finite(),"Visible brush contact on actual head")
	if front.is_finite():
		lab.select_tool(0)
		lab._start_stroke(front)
		lab._update_stroke(front+Vector2(6,0),Vector2(18,6))
		lab._finish_stroke(true)
		var edited: Dictionary = lab.identity.groom.to_dictionary()
		expect(edited!=original,"Screen-space brush changes document")
		lab.undo()
		expect(lab.identity.groom.to_dictionary()==original,"Stroke undo exact")
		lab.redo()
		expect(lab.identity.groom.to_dictionary()==edited,"Stroke redo exact")
		lab.undo()
		for kind: int in [1,2,3]:
			var contact: Vector2 = _find_contact(lab)
			expect(contact.is_finite(),"Visible contact for tool %d"%kind)
			if not contact.is_finite():
				continue
			lab.select_tool(kind)
			lab._start_stroke(contact)
			if kind==1:
				lab._update_stroke(contact+Vector2(18,-12),Vector2(18,-12))
			lab._finish_stroke(true)
			expect(lab.identity.groom.to_dictionary()!=original,"Tool %d changes guide geometry"%kind)
			lab.undo()
			expect(lab.identity.groom.to_dictionary()==original,"Tool %d undo exact"%kind)
		lab.select_tool(0)
		lab._start_stroke(front)
		lab._update_stroke(front+Vector2(8,3),Vector2(20,0))
		lab._finish_stroke(false)
		expect(lab.identity.groom.to_dictionary()==original,"Cancelled brush leaves no edit")
		await _test_growth_hold(lab,original,front)
		_test_shape_brushes(lab,original)
	var before_root: Vector3 = lab.backend.posed_curves[0][0]
	expect(lab.select_morph(1),"Morph fixture refit")
	expect(lab.identity.groom.to_dictionary()==original and lab.backend.posed_curves[0][0]!=before_root,"Morph preserves guide document while moving roots")
	lab.select_morph(0)
	lab.preview.view("Top")
	expect(lab.preview.pitch>1.5 and _find_contact(lab).is_finite(),"Top view and brush picking")
	lab.preview.view("Back")
	expect(_find_contact(lab).is_finite(),"Back view and brush picking")
	lab.preview.view("Front")
	expect(lab.save_groom(),"Atomic save")
	lab.profile_menu.select(6)
	lab.length_slider.value = 0.12
	expect(lab.generate_groom() and lab.identity.groom.to_dictionary()!=original,"New texture generation")
	expect(lab.load_groom() and lab.identity.groom.to_dictionary()==original,"Exact persisted load")
	expect(lab.sim_count.get_selected_id()==4,"Default CPU sample is bounded to four guides")
	lab.sim_count.select(3)
	lab.sim_toggle.button_pressed = true
	expect(lab.backend.simulating() and lab.backend.posed_curves.size()==12,"Maximum CPU subset starts")
	expect(lab.metrics_label.visible,"Physics metrics visible above viewport")
	lab.appearance.publish_pose(1.0/60.0)
	expect(lab.backend.simulating() and lab.backend.dynamics.last_steps==2,"Fixed step consumed")
	expect(lab.identity.groom.to_dictionary()==original,"Simulation does not mutate document")
	lab._process(1.0/60.0)
	expect(lab.metrics_label.text.contains("Pénétration capsules") and lab.metrics_label.text.contains("plafonds"),"Metrics label distinguishes actual capsule measurements and bounded solves")
	lab.sim_toggle.button_pressed = false
	expect(not lab.backend.simulating() and lab.backend.posed_curves.size()==96,"Return to authored curves")
	expect(not lab.metrics_label.visible,"Hide diagnostics when simulation stops")
	lab.surface_toggle.button_pressed = true
	expect(lab.sim_count.get_selected_id()==1 and lab.sim_count.disabled and lab.surface_step_button.visible,"Surface mode clearly limited to one guide")
	lab.sim_toggle.button_pressed = true
	expect(lab.backend.simulating() and lab.backend.dynamics.static_surface_enabled(),"Real mesh surface diagnostic starts")
	expect(lab.motion_toggle.disabled and not lab.is_processing() and not lab.surface_step_button.disabled,"Surface diagnostic is manual and forbids animated skin")
	if lab.backend.simulating():
		expect(lab.backend.dynamics.metrics(lab.backend.colliders).is_empty(),"No capsule metrics masquerading as mesh metrics")
		lab._step_surface()
		expect(lab.backend.simulating() and lab.backend.dynamics.last_steps==2,"Manual surface step advances two fixed substeps")
		expect(lab.metrics_label.text.contains("Pénétration locale") and lab.metrics_label.text.contains("Hors bande/rayon"),"Surface metrics expose unknown distances")
		expect(lab.identity.groom.to_dictionary()==original,"Surface stepping preserves authored document")
		root.size = Vector2i(1152,648)
		lab.size = Vector2(1152,648)
		await process_frame
		await process_frame
		expect(lab.preview.container.size.y>=400,"Surface metrics preserve usable viewport at 1152x648")
		expect(lab.metrics_label.text.contains("Ancrages exempts"),"Surface metrics report pinned exceptions separately")
	lab.sim_toggle.button_pressed = false
	expect(not lab.backend.dynamics.static_surface_enabled() and lab.surface_step_button.disabled,"Surface step stopped and state released")
	lab.surface_toggle.button_pressed = false
	expect(not lab.sim_count.disabled and not lab.surface_step_button.visible,"Return to normal capsule mode")
	lab.surface_toggle.button_pressed = true
	expect(lab.surface_pose_toggle.visible,"Pose option only in manual mesh mode")
	lab.surface_pose_toggle.button_pressed = true
	var rest_revision: int = lab.pick_surface.geometry_revision()
	lab.sim_toggle.button_pressed = true
	expect(lab.backend.simulating() and lab.backend.dynamics.posed_surface_enabled() and not lab.backend.dynamics.static_surface_enabled(),"Independent animated surface mode starts")
	expect(not lab.motion_toggle.disabled and not lab.is_processing(),"Animated diagnostic is manual and allows yaw")
	if lab.backend.simulating() and lab.backend.dynamics.posed_surface_enabled():
		var ids: Array[int] = lab.backend.dynamics.ids()
		var root_before: Vector3 = lab.backend.posed_curves[ids[0]][0]
		lab.motion_toggle.button_pressed = true
		lab._step_surface()
		expect(lab.backend.simulating() and lab.backend.dynamics.last_steps==2,"Animated manual step")
		if lab.backend.simulating():
			expect(root_before.distance_to(lab.backend.posed_curves[ids[0]][0])>0.00001,"Animated follicle follows skin")
			expect(lab.metrics_label.text.contains("Peau animée") and lab.metrics_label.text.contains("Contacts") and lab.metrics_label.text.contains("Total"),"Separate posed refit timings")
			expect(lab.backend.dynamics.static_surface_metrics().is_empty(),"No static metrics in posed mode")
		expect(lab.pick_surface.is_rest_pose() and lab.pick_surface.geometry_revision()==rest_revision,"Authoring surface remains static and unchanged")
		expect(lab.identity.groom.to_dictionary()==original,"Animated stepping leaves document unchanged")
	lab.sim_toggle.button_pressed = false
	expect(not lab.backend.dynamics.posed_surface_enabled() and not lab.backend.simulating(),"Stop releases posed surface")
	lab.surface_pose_toggle.button_pressed = false
	lab.surface_toggle.button_pressed = false
	expect(not lab.surface_pose_toggle.visible and not lab.sim_count.disabled,"Restore normal controls")
	# Verify layout contracts at the three target resolutions without rendering.
	for resolution: Vector2i in [Vector2i(1152,648),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size = resolution
		lab.size = Vector2(resolution)
		await process_frame
		await process_frame
		var viewport_size: Vector2 = lab.preview.container.size
		expect(viewport_size.x>=600 and viewport_size.y>=400,"Usable viewport at %s (actual %s)"%[resolution,viewport_size])
		print("GROOM layout ",resolution," viewport=",viewport_size)
	lab.queue_free()
	await process_frame
	print("Human groom studio preview: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
