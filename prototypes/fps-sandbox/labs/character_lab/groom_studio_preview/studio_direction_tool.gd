extends VBoxContainer
## Non-destructive, follicle-local authoring. Preview uses the exact candidate
## guides, not generated fibers. Only Apply writes to the document.
const Field = preload("res://systems/character/groom/editing/guide_direction_field.gd")
const Orient = preload("res://systems/character/groom/editing/guide_direction_tools.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
var lab: Control
var mode: OptionButton
var radius: SpinBox
var angle: SpinBox
var width: SpinBox
var strength: SpinBox
var clockwise: CheckBox
var place_button: Button
var preview_button: Button
var apply_button: Button
var close_button: Button
var info: Label
var width_row: HBoxContainer
var armed: bool = false
var center_id: int = -1
var changes: Dictionary = {}
var protected_count: int = 0
var unchanged_count: int = 0
var outside_count: int = 0
var source_snapshot: Dictionary = {}
var source_document: RefCounted
var source_frames: Dictionary = {}
var preview_node: MeshInstance3D
var _hidden: Array[MeshInstance3D] = []

func build(owner: Control) -> void:
	lab = owner
	lab._section(self,"DIRECTION CAPILLAIRE")
	mode = OptionButton.new()
	for label: String in ["Direction locale","Raie","Épi / tourbillon"]:
		mode.add_item(label)
	add_child(mode)
	place_button = lab._button(self,"Placer le centre dans la vue",arm)
	angle = _spin("Orientation",0.0,359.0,1.0,0.0,"°")
	radius = _spin("Rayon",10.0,100.0,1.0,45.0," mm")
	width = _spin("Transition de raie",1.0,20.0,0.5,5.0," mm")
	width_row = width.get_parent()
	strength = _spin("Intensité",0.0,100.0,5.0,100.0," %")
	clockwise = CheckBox.new()
	clockwise.text = "Sens horaire"
	clockwise.button_pressed = true
	add_child(clockwise)
	var actions := HBoxContainer.new()
	add_child(actions)
	preview_button = lab._button(actions,"Aperçu",build_preview)
	apply_button = lab._button(actions,"Appliquer",apply)
	close_button = lab._button(self,"Retour aux pinceaux",close)
	info = lab._note(self,"Placez le centre sur le cuir chevelu. Les groupes et liens sont protégés.")
	mode.item_selected.connect(func(_index: int) -> void: _settings_changed())
	for control: SpinBox in [angle,radius,width,strength]:
		control.value_changed.connect(func(_value: float) -> void: _settings_changed())
	clockwise.toggled.connect(func(_value: bool) -> void: _settings_changed())
	_settings_changed()
	hide()

func _spin(label: String, low: float, high: float, step: float, value: float, suffix: String) -> SpinBox:
	var row := HBoxContainer.new()
	add_child(row)
	var title := Label.new()
	title.text = label
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var spin := SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	spin.step = step
	spin.value = value
	spin.suffix = suffix
	row.add_child(spin)
	return spin

func open() -> void:
	if not lab.ready_for_review:
		return
	lab._prepare_group_edit()
	lab.braid_view.clear()
	lab.overlay.hide()
	show()
	lab.sculpt_controls.hide()
	lab.workspace_panel.brush_controls.hide()
	_update_controls()

func close() -> void:
	cancel(true)
	hide()
	lab.sculpt_controls.show()
	lab.workspace_panel.brush_controls.visible = lab.workspace_panel.active in [0,1]

func cancel(reset_center: bool = false) -> void:
	armed = false
	_clear_candidate()
	if reset_center:
		center_id = -1
	if info != null:
		info.text = "Placez le centre sur le cuir chevelu." if center_id<0 else "Centre #%d · aperçu non appliqué."%center_id
		_update_controls()

func _clear_candidate() -> void:
	if is_instance_valid(preview_node):
		preview_node.hide()
		preview_node.queue_free()
	preview_node = null
	for node: MeshInstance3D in _hidden:
		if is_instance_valid(node):
			node.show()
	_hidden.clear()
	changes.clear()
	source_snapshot.clear()
	source_frames.clear()
	source_document = null

func _settings_changed() -> void:
	_clear_candidate()
	width_row.visible = mode.selected==1
	clockwise.visible = mode.selected==2
	if mode.selected==2:
		angle.editable = false
		angle.tooltip_text = "Sans effet pour un épi à symétrie radiale"
	else:
		angle.editable = true
		angle.tooltip_text = "Angle dans le repère tangent du follicule central"
	if center_id>=0:
		info.text = "Réglages modifiés · recalculer l'aperçu."
	_update_controls()

func _update_controls() -> void:
	preview_button.disabled = center_id<0 or armed
	apply_button.disabled = changes.is_empty() or armed
	place_button.text = "Cliquer sur le cuir chevelu…" if armed else ("Déplacer le centre #%d"%center_id if center_id>=0 else "Placer le centre dans la vue")

func arm() -> void:
	_clear_candidate()
	lab._stop_physics()
	armed = true
	info.text = "Cliquez sur le cuir chevelu visible. Échap : annuler."
	_update_controls()

func place(position: Vector2) -> bool:
	if not armed:
		return false
	var camera: Camera3D = lab.preview.camera
	var body: MeshInstance3D = lab.backend.body
	var origin: Vector3 = camera.project_ray_origin(position)
	var direction: Vector3 = camera.project_ray_normal(position)
	var hit: Dictionary = lab.pick_surface.segment_contact(body.to_local(origin),body.to_local(origin+direction*3.0))
	if hit.is_empty():
		info.text = "Aucun point de peau sous le clic."
		return false
	var closest: int = -1
	var distance: float = 0.012
	for id: int in lab.backend.fitted.positions.size():
		var frame: Transform3D = lab.backend.follicle_frame(id)
		var d: float = frame.origin.distance_to(hit.point)
		if d<distance and frame.basis.y.dot(hit.normal)>0.5:
			closest = id
			distance = d
	if closest<0:
		info.text = "Hors implantation : cliquez sur le cuir chevelu."
		return false
	center_id = closest
	armed = false
	info.text = "Centre #%d · ancré au follicule anatomique le plus proche."%center_id
	_update_controls()
	return true

func build_preview() -> bool:
	_clear_candidate()
	_update_controls()
	if center_id<0 or armed or not lab.ready_for_review or lab.backend.simulating():
		return false
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	for id: int in lab.backend.fitted.positions.size():
		var frame: Transform3D = lab.backend.follicle_frame(id)
		positions.append(frame.origin)
		normals.append(frame.basis.y)
	var center: Transform3D = lab.backend.follicle_frame(center_id)
	var radians: float = deg_to_rad(angle.value)
	var axis: Vector3 = center.basis.x*cos(radians)+center.basis.z*sin(radians)
	var field: Dictionary = Field.directions(positions,normals,center.origin,axis,radius.value/1000.0,mode.selected,strength.value/100.0,clockwise.button_pressed,width.value/1000.0)
	var document: Set = lab.editor.document
	var protected: Dictionary = {}
	for record: Dictionary in document.accessories().values():
		for id: int in record.members:
			protected[id] = true
	protected_count = 0
	unchanged_count = 0
	outside_count = 0
	var candidate: Dictionary = {}
	for id: int in document.ids():
		if not field.has(id):
			outside_count += 1
			continue
		if protected.has(id) or document.group_of(id)>=0:
			protected_count += 1
			continue
		var frame: Transform3D = lab.backend.follicle_frame(id)
		var local: Vector3 = frame.basis.inverse()*field[id].direction
		var original: PackedVector3Array = document.points(id)
		var oriented: PackedVector3Array = Orient.orient(original,local,field[id].weight)
		if not Set.valid_curve(id,oriented):
			info.text = "Candidat refusé : guide #%d invalide. Rien n'est modifié."%id
			return false
		if oriented==original:
			unchanged_count += 1
		else:
			candidate[id] = oriented
	if candidate.is_empty():
		info.text = "Aucun changement · %d protégés, %d hors zone, %d inchangés."%[protected_count,outside_count,unchanged_count]
		return false
	changes = candidate
	source_document = document
	source_snapshot = lab.identity.groom.to_dictionary().duplicate(true)
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for id: int in document.ids():
		var frame: Transform3D = lab.backend.follicle_frame(id)
		source_frames[id] = frame
		var points: PackedVector3Array = frame*changes.get(id,document.points(id))
		var color: Color = Color("#65d9ee") if changes.has(id) else (Color("#b7a0e8") if protected.has(id) or document.group_of(id)>=0 else Color("#8e7762"))
		for i: int in range(1,points.size()):
			mesh.surface_set_color(color)
			mesh.surface_add_vertex(points[i-1])
			mesh.surface_set_color(color)
			mesh.surface_add_vertex(points[i])
	# Show the requested axis as a diagnostic on the scalp.
	if mode.selected!=2:
		var marker: Vector3 = center.origin+center.basis.y*0.002
		mesh.surface_set_color(Color.WHITE)
		mesh.surface_add_vertex(marker-axis*0.018 if mode.selected==1 else marker)
		mesh.surface_set_color(Color.WHITE)
		mesh.surface_add_vertex(marker+axis*0.018)
	# Center marker is diagnostic only; not saved in the groom.
	for direction: Vector3 in [center.basis.x,center.basis.y,center.basis.z]:
		mesh.surface_set_color(Color.WHITE)
		mesh.surface_add_vertex(center.origin-direction*0.004)
		mesh.surface_set_color(Color.WHITE)
		mesh.surface_add_vertex(center.origin+direction*0.004)
	mesh.surface_end()
	preview_node = MeshInstance3D.new()
	preview_node.name = "DirectionCandidate"
	preview_node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	preview_node.material_override = material
	lab.backend.body.add_child(preview_node)
	for node: MeshInstance3D in [lab.backend.node,lab.backend.fiber_node]:
		if is_instance_valid(node) and node.visible:
			_hidden.append(node)
			node.hide()
	info.text = "%d guides modifiés (cyan) · %d protégés · %d hors zone · %d inchangés."%[changes.size(),protected_count,outside_count,unchanged_count]
	_update_controls()
	return true

func apply() -> bool:
	if changes.is_empty() or armed:
		return false
	if lab.editor.document!=source_document or lab.identity.groom.to_dictionary()!=source_snapshot or lab.backend.simulating():
		cancel()
		info.text = "Aperçu périmé : recalcul nécessaire."
		return false
	for id: int in source_frames:
		if lab.backend.follicle_frame(id)!=source_frames[id]:
			cancel()
			info.text = "Pose modifiée : recalcul nécessaire."
			return false
	var candidate: Dictionary = changes.duplicate(true)
	if not lab.editor.begin():
		return false
	if not lab.editor.update(candidate):
		lab.editor.cancel()
		cancel()
		info.text = "Transaction refusée."
		return false
	if not lab.editor.commit():
		lab.editor.cancel()
		return false
	_clear_candidate()
	_update_controls()
	var result: bool = lab._refresh("Direction appliquée · %d guides · annulable."%candidate.size())
	info.text = "%d guides sculptés et enregistrables."%candidate.size()
	return result
