extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		push_error("probe_movie timeout")
		quit(1))
	change_scene_to_file("res://ui/menus/main_menu.tscn")
	await scene_changed
	await process_frame
	var button := _find_button(current_scene, "First Playable")
	button.pressed.emit()
	await scene_changed
	for frame in range(45):
		await physics_frame
	print("MOVIE scene=", current_scene.name, " process_frames=", Engine.get_process_frames())
	quit(0)

func _find_button(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.contains(needle):
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button(child, needle)
		if found != null:
			return found
	return null
