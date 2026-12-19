extends SceneTree

func _initialize() -> void:
	var placements: Array = JSON.parse_string(FileAccess.get_file_as_string(
		"res://labs/world_lab_v02/placement_manifest_v02.json")).placements
	var TimberPlan = load("res://labs/world_lab_v02/first_playable_timber.gd")
	var Edge = load("res://labs/world_lab_v02/forest_edge.gd")
	var rows: Array = TimberPlan.prepare(placements)
	Edge.add_trees(rows, Vector3.ZERO, func(_p: Vector3) -> float: return 0.0)
	var out: Array = []
	var index := 0
	for row: Dictionary in rows:
		if str(row.get("kind", "")) != "timber":
			continue
		out.append({"order": index, "stock_instance_id": 3101 + index,
			"id": str(row["id"]), "tree_contract": str(row.get("tree_contract", ""))})
		index += 1
	print("TIMBER_COUNT=", out.size())
	print(JSON.stringify(out))
	quit(0)
