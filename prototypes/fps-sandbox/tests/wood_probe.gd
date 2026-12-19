extends SceneTree
const Forest = preload("res://labs/world_lab_v02/first_playable_timber.gd")
func _initialize() -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://labs/world_lab_v02/placement_manifest_v02.json"))
	var rows: Array = doc.placements
	var old := rows.filter(func(p): return p.kind == "timber")
	var solo := Forest.prepare(rows)
	var new_trees := solo.filter(func(p): return p.kind == "timber")
	var ids := {}
	var ok := old.size() == 6 and new_trees.size() == 48 and new_trees.slice(0,6) == old
	for row in solo:
		ids[row.id] = true
		if row.kind == "timber":
			ok = ok and row.tree_contract in Forest.CONTRACTS
	ok = ok and ids.size() == rows.size() and solo.size() == rows.size() and Forest.prepare(solo) == solo
	ok = ok and rows.filter(func(p): return p.kind == "pine").size() == 380
	print("trees original=",old.size()," solo=",new_trees.size()," unique=",ids.size()," ok=",ok)
	quit(0 if ok else 1)
