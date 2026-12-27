extends SceneTree
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Gather = preload("res://systems/character/groom/editing/guide_gather.gd")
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

func _test_gather() -> void:
	var strand := PackedVector3Array()
	for i: int in 21:
		strand.append(Vector3(0,0.005*i,0))
	var sources: Dictionary = {0:strand,1:strand}
	var frames: Dictionary = {0:Transform3D(Basis.IDENTITY,Vector3(-0.006,0,0)),1:Transform3D(Basis.IDENTITY,Vector3(0.006,0,0))}
	var center: Vector3 = Gather.centroid(sources,frames,0.7)
	var target: Vector3 = center-Vector3(0,0.003,0)
	var result: Dictionary = Gather.gather(sources,frames,target,0.7)
	expect(result.get("valid",false),"Reachable common attachment")
	if result.get("valid",false):
		_verify_segments(sources,result.changes)
		expect(result.max_error_m<=Gather.TOLERANCE_M,"Attachment residual bounded")
	expect(not Gather.gather(sources,frames,Vector3(1,1,1),0.7).get("valid",false),"Unreachable target rejected")
	expect(Gather.gather(sources,frames,Vector3.INF,0.7).is_empty(),"Reject nonfinite target")
	expect(not Gather.centroid(sources,frames,0.1).is_finite(),"Invalid attachment fraction")

func _verify_segments(sources: Dictionary, changed: Dictionary) -> void:
	for id: int in sources:
		var before: PackedVector3Array = sources[id]
		var after: PackedVector3Array = changed[id]
		expect(before.size()==after.size() and before[0]==after[0] and before[1]==after[1],"Attachment preserves topology and pins")
		for index: int in range(1,before.size()):
			expect(absf(before[index].distance_to(before[index-1])-after[index].distance_to(after[index-1]))<0.000002,"Attachment preserves segment")

func _contact(lab: Control, excluded: Array[int]) -> Vector2:
	for id: int in lab.backend.posed_curves:
		if excluded.has(id):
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

func _group_selection(lab: Control) -> void:
	var original: Dictionary = lab.identity.groom.to_dictionary()
	lab.select_tool(8)
	expect(lab.group_panel.visible,"Selection tool reveals group panel")
	lab.group_panel.clear_selection()
	var contact: Vector2 = _contact(lab,[])
	expect(contact.is_finite(),"Visible selection contact")
	if not contact.is_finite():
		return
	lab._start_stroke(contact)
	lab._finish_stroke(true)
	var first: Array[int] = lab.brush.selected.duplicate()
	expect(not first.is_empty(),"Selection accumulates actual guides")
	var second: Vector2 = _contact(lab,first)
	expect(second.is_finite(),"Second selection contact")
	if second.is_finite():
		lab._start_stroke(second)
		lab._finish_stroke(true)
		expect(lab.brush.selected.size()>first.size(),"Two strokes accumulate")
		for id: int in first:
			expect(lab.brush.selected.has(id),"Previous selection retained")
	expect(lab.identity.groom.to_dictionary()==original,"Selection is transient")
	lab.group_panel.name_field.text = "Frange test"
	expect(lab.group_panel.create_group(),"Create persistent group")
	var grouped: Dictionary = lab.identity.groom.to_dictionary()
	var members: Array[int] = lab.group_panel.active_members()
	expect(members.size()==lab.brush.selected.size(),"Group membership matches selection")
	lab.group_panel.clear_selection()
	lab.group_panel.select_members()
	expect(lab.brush.selected==members,"Select saved group")
	lab.undo()
	expect(lab.identity.groom.to_dictionary()==original,"Undo group creation")
	lab.redo()
	expect(lab.identity.groom.to_dictionary()==grouped,"Redo group creation")
	expect(lab.save_groom(),"Save group")
	lab.undo()
	expect(lab.load_groom() and lab.identity.groom.to_dictionary()==grouped,"Reload group")
	lab.group_panel.group_list.select(0)
	lab.group_panel.group_list.item_selected.emit(0)
	lab.group_panel.name_field.text = "Frange renommée"
	expect(lab.group_panel.rename_group(),"Rename group")
	expect(lab.identity.groom.curves.groups().values()[0].name=="Frange renommée","Actual persisted name")
	lab.group_panel.select_members()
	expect(lab.group_panel.remove_members() and lab.group_panel.active_members().is_empty(),"Remove selection from group")
	expect(lab.group_panel.add_members() and lab.group_panel.active_members()==members,"Re-add selection")
	expect(lab.group_panel.delete_group() and lab.identity.groom.curves.groups().is_empty(),"Delete group, not guides")
	expect(lab.identity.groom.curves.count()==96,"No guide removed")

func _nearest_pair(lab: Control) -> Array[int]:
	var ids: Array[int] = lab.identity.groom.curves.ids()
	var best: float = INF
	var result: Array[int] = []
	for a: int in ids:
		for b: int in ids:
			if a>=b:
				continue
			var pa: PackedVector3Array = lab.backend.posed_curves[a]
			var pb: PackedVector3Array = lab.backend.posed_curves[b]
			var ha: int = Gather.handle_index(pa,0.7)
			var hb: int = Gather.handle_index(pb,0.7)
			var center: Vector3 = (pa[ha]+pb[hb])*0.5
			var screen: Vector2 = lab.preview.camera.unproject_position(lab.backend.body.to_global(center))
			if not Rect2(Vector2.ZERO,Vector2(lab.preview.viewport.size)).has_point(screen):
				continue
			var distance: float = pa[ha].distance_to(pb[hb])
			if distance<best:
				best = distance
				result.assign([a,b])
	return result

func _test_actual_attachment(lab: Control) -> void:
	var pair: Array[int] = _nearest_pair(lab)
	expect(pair.size()==2,"Nearest real pair fixture")
	if pair.size()!=2:
		return
	lab.brush.selected = pair
	lab.group_panel.name_field.text = "Attache test"
	expect(lab.group_panel.create_group(),"Create pair group")
	var original: Dictionary = lab.identity.groom.to_dictionary()
	lab._arm_gather(0.7)
	expect(lab._gather_ids==pair,"Arm actual attachment")
	await process_frame
	await process_frame
	var data: Dictionary = lab._gather_data(pair)
	var center: Vector3 = Gather.centroid(data.sources,data.frames,0.7)
	var point: Vector2 = lab.preview.camera.unproject_position(lab.backend.body.to_global(center))
	var depth: float = -lab.preview.camera.to_local(lab.backend.body.to_global(center)).z
	var target: Vector3 = lab.backend.body.to_local(lab.preview.camera.project_position(point,depth))
	expect(target.distance_to(center)<0.00001,"Click projection roundtrip after layout")
	lab._start_stroke(point)
	var changed: Dictionary = lab.identity.groom.to_dictionary()
	expect(changed!=original,"Actual screen attachment edits curves")
	if changed!=original:
		var after: Dictionary = lab._gather_data(pair)
		_verify_segments(data.sources,after.sources)
		for id: int in pair:
			var index: int = Gather.handle_index(after.sources[id],0.7)
			var residual: float = (after.frames[id]*after.sources[id][index]).distance_to(target)
			print("Real attachment residual mm=",residual*1000.0," id=",id)
			expect(residual<0.00501,"Real handle reaches common point")
		lab.undo()
		expect(lab.identity.groom.to_dictionary()==original,"Attachment undo exact")
		lab.redo()
		expect(lab.identity.groom.to_dictionary()==changed,"Attachment redo exact")
	var before_fail: Dictionary = lab.identity.groom.to_dictionary()
	lab._arm_gather(0.7)
	lab._start_stroke(Vector2(-10000,-10000))
	expect(lab.identity.groom.to_dictionary()==before_fail,"Out of reach attachment atomic refusal")

func _test_blend(lab: Control) -> void:
	var original: Dictionary = lab.identity.groom.to_dictionary()
	lab.dense_toggle.button_pressed = true
	var started: int = Time.get_ticks_usec()
	lab.blend_toggle.button_pressed = true
	print("Blended preview including configuration ms=",(Time.get_ticks_usec()-started)/1000.0)
	expect(lab.backend.expanded_curves.size()==672,"Blend retains all child roots")
	var count: int = 0
	for id: int in lab.backend.expanded_curves:
		var sources: Dictionary = lab.backend._expansion.blend_sources(id)
		expect(not sources.is_empty(),"Each child has source weights")
		if sources.size()>1:
			count += 1
		var parent: int = lab.backend._expansion.parent_of(id)
		for source: int in sources:
			expect(lab.identity.groom.curves.group_of(source)==lab.identity.groom.curves.group_of(parent),"Group boundary preserved")
			expect(lab.identity.groom.curves.profile_for(source)==lab.identity.groom.curves.profile_for(parent),"Texture boundary preserved")
	print("Blended child count=",count)
	expect(count>0,"Actual multi-guide blend")
	expect(lab.identity.groom.to_dictionary()==original,"Blend preview not persisted")
	var contact: Vector2 = _contact(lab,[])
	if contact.is_finite():
		lab.select_tool(0)
		lab._start_stroke(contact)
		expect(lab.backend.expanded_curves.is_empty(),"Expensive expansion suspended during sculpture")
		lab._update_stroke(contact+Vector2(12,0),Vector2(20,0))
		expect(lab.backend.expanded_curves.is_empty(),"No rebuild during drag")
		lab._finish_stroke(false)
		expect(lab.backend.expanded_curves.size()==672 and lab.identity.groom.to_dictionary()==original,"Cancel restores document and expanded preview")
		lab._start_stroke(contact)
		lab._update_stroke(contact+Vector2(12,0),Vector2(20,0))
		lab._finish_stroke(true)
		expect(lab.backend.expanded_curves.size()==672,"Commit restores expanded preview")
		lab.undo()
		expect(lab.identity.groom.to_dictionary()==original,"Undo with blended preview")
	lab.blend_toggle.button_pressed = false
	lab.dense_toggle.button_pressed = false

func _test_masked_cut(lab: Control) -> void:
	lab.select_tool(lab.Tool.CUT)
	lab.workspace_panel.selection_only.button_pressed = true
	lab.brush.selected.clear()
	lab._start_stroke(Vector2.ZERO)
	expect(not lab.brush.active,"Empty mask cannot start a global cut")
	var contact := _contact(lab,[])
	if not contact.is_finite():
		expect(false,"Visible guides for masked cut")
		return
	var hits: Dictionary = lab._hits(contact)
	var target: int = -1
	for id: int in hits:
		if hits[id].falloff>0.5 and hits[id].t<1.0:
			target = id
			break
	expect(target>=0 and hits.size()>1,"Brush covers multiple guides")
	if target>=0:
		var document = lab.editor.document
		var before: Dictionary = lab.identity.groom.to_dictionary()
		var sources := {}
		for id: int in hits:
			sources[id] = document.points(id)
		lab.brush.selected.append(target)
		lab._start_stroke(contact)
		lab._finish_stroke(true)
		expect(lab.brush.selected==[target],"Mask survives cut")
		for id: int in hits:
			expect((document.points(id)!=sources[id])==(id==target),"Cut only the selected guide")
		lab.undo()
		expect(lab.identity.groom.to_dictionary()==before,"Undo restores the masked cut")
	lab.workspace_panel.selection_only.button_pressed = false
	lab.brush.selected.clear()

func _run() -> void:
	_test_gather()
	root.size = Vector2i(1280,720)
	var lab: Control = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review:
		quit(1)
		return
	_test_masked_cut(lab)
	_group_selection(lab)
	await _test_actual_attachment(lab)
	_test_blend(lab)
	lab.queue_free()
	await process_frame
	print("Human groom group studio: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
