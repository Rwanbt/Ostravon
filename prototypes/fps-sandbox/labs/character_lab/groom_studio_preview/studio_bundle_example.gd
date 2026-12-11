extends RefCounted
## Reproducible teaching fixture on actual scalp roots; straight source
## curves are synthetic, so this is not an artist-approved hairstyle.
const SECTIONS: Array = [[323,95,613,739],[572,62,661,586],[150,385,546,73]]
const LENGTH_M: float = 0.32
const EDGES: int = 48
const TURNS: int = 3
const SPACING_M: float = 0.006


static func install(lab: Control) -> bool:
	var document: RefCounted = lab.identity.groom.curves
	var direction := Vector3(0,-0.62,-0.78).normalized()
	var groups: Dictionary = {}
	for section: int in 3:
		for id: int in SECTIONS[section]:
			var frame: Transform3D = lab.backend.follicle_frame(id)
			var local_axis: Vector3 = frame.basis.inverse()*direction
			var points := PackedVector3Array([Vector3.ZERO,Vector3.UP*(LENGTH_M/EDGES)])
			for edge: int in range(2,EDGES+1):
				points.append(points[-1]+local_axis*(LENGTH_M/EDGES))
			if not document.replace(id,points):
				return false
		groups[section] = {"name":["Mèche gauche","Mèche centrale","Mèche droite"][section],"members":SECTIONS[section].duplicate()}
	if not document.replace_groups(groups):
		return false
	lab.editor.bind(document)
	lab.brush.selected.clear()
	return lab._refresh("Exemple : trois mèches de cheveux longs, sur des racines anatomiques.")


static func open_panel(lab: Control) -> void:
	lab.select_tool(8)
	lab.group_panel.bundle_button.button_pressed = true
	var panel: Control = lab.group_panel.bundle_panel
	for slot: int in 3:
		for index: int in panel.menus[slot].item_count:
			if panel.menus[slot].get_item_id(index)==slot:
				panel.menus[slot].select(index)
				panel.menus[slot].item_selected.emit(index)
				break
	panel.turns.value = TURNS
	panel.spacing.value = SPACING_M*1000.0
