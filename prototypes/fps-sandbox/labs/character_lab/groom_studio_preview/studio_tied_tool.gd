extends RefCounted
## Candidate curves and accessory records are committed in one transaction.
const TiedStyle = preload("res://systems/character/groom/editing/guide_tied_style.gd")
const BunStyle = preload("res://systems/character/groom/editing/guide_bun_style.gd")
const Gather = preload("res://systems/character/groom/editing/guide_gather.gd")
const Preview = preload("res://labs/character_lab/groom_studio_preview/studio_bundle_preview.gd")
const Accessory = preload("res://systems/character/groom/rendering/guide_accessory_preview.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const AccessoryPanel = preload("res://labs/character_lab/groom_studio_preview/studio_accessory_panel.gd")
var lab: Control
var panel: Control
var preview: Preview = Preview.new()
var targets: Dictionary = {}
var armed_slot: int = -1
var rings: Array[MeshInstance3D] = []
var draft_records: Dictionary = {}


func bind(owner: Control, controls: Control) -> void:
	lab = owner
	panel = controls
	panel.invalidated.connect(cancel)
	panel.place_requested.connect(arm)
	panel.preview_requested.connect(build_preview)
	panel.apply_requested.connect(apply)


func cancel(reset_targets: bool = false) -> void:
	var had_preview: bool = not preview.nodes.is_empty()
	preview.clear()
	_clear_rings()
	draft_records.clear()
	armed_slot = -1
	if reset_targets:
		targets.clear()
	if had_preview and is_instance_valid(panel):
		panel.reset_preview()


func _clear_rings() -> void:
	for ring: MeshInstance3D in rings:
		if is_instance_valid(ring):
			ring.hide()
			ring.queue_free()
	rings.clear()


func arm(slot: int) -> void:
	if not lab.ready_for_review or slot<0 or slot>=panel.sections().size():
		return
	cancel()
	lab._prepare_group_edit()
	armed_slot = slot
	lab._set_status("Cliquez dans la vue pour placer l’attache %d · Échap pour annuler."%(slot+1))


func place(position: Vector2) -> bool:
	var slot: int = armed_slot
	armed_slot = -1
	var sections: Array = panel.sections()
	if slot<0 or slot>=sections.size():
		return false
	var center: Vector3 = _center(lab._gather_data(sections[slot]))
	if not center.is_finite():
		return false
	var camera: Camera3D = lab.preview.camera
	var depth: float = -camera.to_local(lab.backend.body.to_global(center)).z+panel.depth.value*0.01
	if depth<=camera.near:
		lab._set_status("Point trop proche de la caméra.")
		return false
	var target: Vector3 = lab.backend.body.to_local(camera.project_position(position,depth))
	if not _outside_skin(target):
		lab._set_status("Point d’attache dans la peau : refusé.")
		return false
	targets[slot] = target
	lab._set_status("Attache %d placée. Prévisualisez pour vérifier la portée."%(slot+1))
	return true


func _center(data: Dictionary) -> Vector3:
	var center: Vector3 = Gather.centroid(data.sources,data.frames,panel.fraction.value*0.01)
	if not center.is_finite():
		return Vector3.INF
	var pins := Vector3.ZERO
	for id: int in data.sources:
		pins += data.frames[id]*data.sources[id][1]/float(data.sources.size())
	# A gathered ring needs slack: straight guides at full reach cannot
	# converge laterally. The user can override this conservative proposal.
	return pins.lerp(center,0.945 if panel.is_bun() else 0.9)


func _outside_skin(target: Vector3) -> bool:
	if not target.is_finite():
		return false
	var contact: Dictionary = lab.pick_surface.nearest_contact(target)
	return not (contact.get("sign_reliable",false) and contact.signed_distance<0.0)


func build_preview() -> bool:
	cancel()
	if not lab.ready_for_review:
		return false
	lab._prepare_group_edit()
	lab.braid_view.ids.clear()
	lab.braid_view.clear()
	var sections: Array = panel.sections()
	if sections.is_empty():
		return false
	var available_ids: Array[int] = _available_ids(sections)
	if available_ids.size()!=sections.size():
		panel.show_result("Ces guides ont déjà un accessoire, ou le budget est atteint. Retirez d’abord le lien dans Liens…",false)
		return false
	var result: Dictionary = _solve_sections(sections)
	if result.is_empty():
		panel.show_result("Chignon refusé : réduisez le rayon ou les tours, allongez les cheveux ou ajustez l’attache." if panel.is_bun() else "Attache refusée : point trop éloigné, cheveux trop courts ou courbure incompatible. Ajustez le placement.",false)
		return false
	if not preview.show_candidate(lab.backend,result,sections,lab.editor.document.encode()):
		panel.show_result("Aperçu impossible : géométrie invalide.",false)
		return false
	for slot: int in sections.size():
		var tie: Dictionary = result.ties[slot]
		var id: int = available_ids[slot]
		var record: Dictionary = _record(id,sections[slot],tie)
		var posed: Dictionary = {}
		for member: int in sections[slot]:
			posed[member] = lab.backend.follicle_frame(member)*result.changes[member]
		var head_basis: Basis = lab.appearance.pose_frame().skin_transform(&"head").basis
		var fit: Dictionary = Accessory.fit(record,result.changes,posed,head_basis)
		if not fit.get("valid",false) or not _add_ring(record,fit.transform):
			cancel()
			panel.show_result("L’accessoire ne s’ajuste pas aux guides proposés.",false)
			return false
		draft_records[id] = record
	preview.frame(lab.backend,lab.preview)
	var message: String = "%d attache(s) · %d guides · écart max %.2f mm. Coiffure inchangée."%[sections.size(),result.changes.size(),result.max_attach_error_m*1000.0]
	if panel.is_bun():
		message = "Chignon · %d guides · %.2f à %.2f tours mesurés. Coiffure inchangée."%[result.changes.size(),result.winding_min,result.winding_max]
	panel.show_result(message,true)
	lab._set_status(message)
	return true


func _solve_sections(sections: Array) -> Dictionary:
	var changes: Dictionary = {}
	var ties: Array[Dictionary] = []
	var max_error: float = 0.0
	var winding_min: float = INF
	var winding_max: float = 0.0
	for slot: int in sections.size():
		var data: Dictionary = lab._gather_data(sections[slot])
		var target: Vector3 = targets.get(slot,_center(data))
		if not _outside_skin(target):
			return {}
		for tie: Dictionary in ties:
			if target.distance_to(tie.center)<2.0*panel.radius.value*0.001:
				return {}
		var result: Dictionary
		if panel.is_bun():
			result = BunStyle.style(data,target,panel.tail_axis(),panel.fraction.value*0.01,panel.radius.value*0.001,panel.bun_radius.value*0.001,panel.bun_turns.value,panel.clockwise.button_pressed)
		else:
			result = TiedStyle.style(data,target,panel.tail_axis(),panel.fraction.value*0.01,panel.radius.value*0.001)
		if result.is_empty():
			return {}
		for id: int in result.changes:
			if changes.has(id):
				return {}
			changes[id] = result.changes[id]
		ties.append({"center":result.center,"axis":result.axis,"radius_m":result.radius_m})
		max_error = maxf(max_error,result.max_attach_error_m)
		if panel.is_bun():
			winding_min = minf(winding_min,result.winding_turns_min)
			winding_max = maxf(winding_max,result.winding_turns_max)
	return {"changes":changes,"ties":ties,"max_attach_error_m":max_error,"winding_min":winding_min,"winding_max":winding_max}


func _available_ids(sections: Array) -> Array[int]:
	var records: Dictionary = lab.editor.document.accessories()
	if records.size()+sections.size()>Set.MAX_ACCESSORIES:
		return []
	for record: Dictionary in records.values():
		for section: Array in sections:
			for id: int in section:
				if record.members.has(id):
					return []
	var result: Array[int] = []
	var id: int = 0
	while result.size()<sections.size():
		if not records.has(id):
			result.append(id)
		id += 1
	return result


func _record(id: int, members: Array, tie: Dictionary) -> Dictionary:
	var kind: int = panel.accessory_kind.selected
	return {"name":"%s %d"%[AccessoryPanel.KIND_NAMES[kind],id+1],"kind":kind,
		"members":members.duplicate(),"fraction":panel.fraction.value*0.01,
		"radius_m":tie.radius_m,"axis":lab.backend.accessory_rest_axis(tie.axis),
		"color":panel.accessory_color.color}


func _add_ring(record: Dictionary, transform: Transform3D) -> bool:
	var node: MeshInstance3D = Accessory.make_node(record)
	if node==null:
		return false
	lab.backend.body.add_child(node)
	node.name = "DraftAccessory"
	node.transform = transform
	rings.append(node)
	return true


func apply() -> bool:
	if preview.changes.is_empty() or draft_records.is_empty() or lab.editor.document==null:
		return false
	if lab.editor.document.encode()!=preview.source_snapshot:
		cancel(true)
		lab._set_status("La coiffure a changé. Prévisualisez à nouveau.")
		return false
	var changes: Dictionary = preview.changes.duplicate(true)
	var sections: Array = preview.bundles.duplicate(true)
	var saved: Dictionary = draft_records.duplicate(true)
	var accessories: Dictionary = lab.editor.document.accessories()
	accessories.merge(saved)
	cancel()
	if not lab.editor.begin():
		return false
	if not lab.editor.update(changes,{},null,accessories):
		lab.editor.cancel()
		return false
	if not lab.editor.commit():
		return false
	lab.brush.selected.assign(changes.keys())
	var message: String = ("Chignon appliqué" if panel.is_bun() else "Coiffure attachée")+" · %d guides · Ctrl+Z pour annuler. Accessoire(s) enregistré(s)."%changes.size()
	var ok: bool = lab._refresh(message)
	var inspecting: bool = ok and preview.show_committed(lab.backend,sections)
	if inspecting:
		for id: int in saved:
			var fit: Dictionary = lab.backend.accessory_preview.fit_status.get(id,{})
			if not fit.get("valid",false) or not _add_ring(saved[id],fit.transform):
				# Restore the normal view if the committed geometry cannot be inspected.
				cancel()
				inspecting = false
				break
	panel.show_result(message,false,inspecting)
	return ok
