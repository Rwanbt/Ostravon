extends RefCounted
## Teaching fixture on anatomical roots; authored source curves are synthetic.
const IDS: Array[int] = [323,95,613,572,62,661,150,385,546]
const LENGTH_M: float = 0.5
const EDGES: int = 63
const DIRECTION: Vector3 = Vector3(0,-0.62,-0.78)
const FRACTION: float = 0.4
const TIE_RADIUS: float = 0.004
const BUN_RADIUS: float = 0.037
const TURNS: float = 1.0


static func install(lab: Control) -> bool:
	var document: RefCounted = lab.identity.groom.curves
	if not document.replace_batch({}, {}, null, {}):
		return false
	for id: int in IDS:
		var frame: Transform3D = lab.backend.follicle_frame(id)
		var axis: Vector3 = frame.basis.inverse()*DIRECTION.normalized()
		var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*(LENGTH_M/EDGES)])
		for edge: int in range(2,EDGES+1):
			points.append(points[-1]+axis*(LENGTH_M/EDGES))
		if not document.replace(id,points):
			return false
	if not document.replace_groups({0:{"name":"Chignon","members":IDS.duplicate()}}):
		return false
	lab.editor.bind(document)
	lab.brush.selected.clear()
	return lab._refresh("Exemple de cheveux longs sur racines anatomiques.")


static func open_panel(lab: Control) -> void:
	lab.select_tool(8)
	lab.group_panel.tied_button.button_pressed = true
	var panel: Control = lab.group_panel.tied_panel
	panel.style_menu.select(2)
	panel.style_menu.item_selected.emit(2)
	for index: int in panel.menus[0].item_count:
		if panel.menus[0].get_item_id(index)==0:
			panel.menus[0].select(index)
			panel.menus[0].item_selected.emit(index)
			break
	panel.fraction.value = FRACTION*100.0
	panel.radius.value = TIE_RADIUS*1000.0
	panel.bun_radius.value = BUN_RADIUS*1000.0
	panel.bun_turns.value = TURNS
	panel.clockwise.button_pressed = true
	panel.direction.select(0)
	panel.direction.item_selected.emit(0)
