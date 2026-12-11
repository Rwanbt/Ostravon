extends RefCounted
## Teaching fixture on canonical follicles, with synthetic straight guides.
const SECTIONS: Array = [[323,95,613,572,62,661,150,385,546],[323,95,613],[150,385,546]]
const LENGTH_M: float = 0.32
const EDGES: int = 48
const DIRECTION: Vector3 = Vector3(0,-0.62,-0.78)


static func install(lab: Control, double: bool = false) -> bool:
	var document: RefCounted = lab.identity.groom.curves
	if not document.replace_batch({}, {}, null, {}):
		return false
	var groups: Dictionary = {}
	var selected: Array = SECTIONS.slice(1,3) if double else [SECTIONS[0]]
	for slot: int in selected.size():
		for id: int in selected[slot]:
			var frame: Transform3D = lab.backend.follicle_frame(id)
			var axis: Vector3 = frame.basis.inverse()*DIRECTION.normalized()
			var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*(LENGTH_M/EDGES)])
			for edge: int in range(2,EDGES+1):
				points.append(points[-1]+axis*(LENGTH_M/EDGES))
			if not document.replace(id,points):
				return false
		groups[slot] = {"name":"Mèche %d"%(slot+1) if double else "Queue-de-cheval","members":selected[slot].duplicate()}
	if not document.replace_groups(groups):
		return false
	lab.editor.bind(document)
	lab.brush.selected.clear()
	return lab._refresh("Exemple sur racines anatomiques.")


static func open_panel(lab: Control, double: bool = false) -> void:
	lab.select_tool(8)
	lab.group_panel.tied_button.button_pressed = true
	var panel: Control = lab.group_panel.tied_panel
	panel.style_menu.select(int(double))
	panel.style_menu.item_selected.emit(int(double))
	for slot: int in panel.style_menu.selected+1:
		for index: int in panel.menus[slot].item_count:
			if panel.menus[slot].get_item_id(index)==slot:
				panel.menus[slot].select(index)
				panel.menus[slot].item_selected.emit(index)
				break
	panel.fraction.value = 45
	panel.radius.value = 4
