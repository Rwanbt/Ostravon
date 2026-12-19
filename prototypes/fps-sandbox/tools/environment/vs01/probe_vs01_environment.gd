extends SceneTree

const MENU_SCENE := "res://ui/menus/main_menu.tscn"
const MENU_LABEL := "First Playable"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file(MENU_SCENE)
	await scene_changed
	await process_frame
	var button := _find_button(current_scene, MENU_LABEL)
	if button == null:
		printerr("PROBE_FAIL button missing")
		quit(1)
		return
	button.pressed.emit()
	await scene_changed
	for frame in range(24):
		await process_frame
	var lab := current_scene
	var forest := lab.get_node_or_null("Vs01Forest")
	var cover := lab.get_node_or_null("Vs01GroundCover")
	var rocks := lab.get_node_or_null("Vs01Rocks")
	var deadwood := lab.get_node_or_null("Vs01Deadwood")
	var industrial := lab.get_node_or_null("Vs01Industrial")
	var colliders := lab.get_node_or_null("Vs01Colliders")
	print("PROBE root=", lab.name)
	print("PROBE forest_children=", forest.get_child_count() if forest != null else -1,
		" records=", (forest.get_meta("decorative_tree_records", []) as Array).size() if forest != null else -1)
	if forest != null:
		for child: Node in forest.get_children():
			if child is MultiMeshInstance3D:
				print("PROBE tree_group ", child.name, " instances=", (child as MultiMeshInstance3D).multimesh.instance_count)
		var records: Array = forest.get_meta("decorative_tree_records", [])
		var firs := 0
		var young := 0
		for record: Dictionary in records:
			if str(record["kind"]) == "fir":
				firs += 1
				var p: Array = record["position"]
				print("PROBE fir ", record["id"], " mesh=", record["mesh"], " rel=", snappedf(float(p[0]), 0.1), ",", snappedf(float(p[2]) - 12.0, 0.1), " scale=", snappedf(float(record["scale"]), 0.01))
			else:
				young += 1
		print("PROBE firs=", firs, " young=", young)
	if cover != null:
		var total := 0
		for child: Node in cover.get_children():
			if child is MultiMeshInstance3D:
				var count := (child as MultiMeshInstance3D).multimesh.instance_count
				total += count
				print("PROBE cover ", child.name, " instances=", count)
		print("PROBE cover_total=", total)
	if rocks != null:
		for child: Node in rocks.get_children():
			if child is MultiMeshInstance3D:
				print("PROBE rock_group ", child.name, " instances=", (child as MultiMeshInstance3D).multimesh.instance_count)
	print("PROBE deadwood_children=", deadwood.get_child_count() if deadwood != null else -1)
	print("PROBE industrial_children=", industrial.get_child_count() if industrial != null else -1)
	print("PROBE colliders=", colliders.get_child_count() if colliders != null else -1)
	var vegetation := lab.get_node_or_null("Vegetation")
	if vegetation != null:
		var card_pines := 0
		var groups := 0
		for child: Node in vegetation.get_children():
			if str(child.name).begins_with("pine_") and (child as MultiMeshInstance3D) != null:
				groups += 1
				card_pines += (child as MultiMeshInstance3D).multimesh.instance_count
		print("PROBE card_pine_groups=", groups, " card_pines=", card_pines, " vegetation_groups=", vegetation.get_child_count())
	quit(0)


func _find_button(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.contains(needle):
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button(child, needle)
		if found != null:
			return found
	return null
