extends SceneTree

## Leaves a fresh Jalon A valley session open at the Vallon spawn: loads the
## real main menu, activates its real First Playable button, waits for the
## valley scene and then lets the normal SceneTree keep running. It never
## touches the bag, tools, input bindings or world state. The script basename
## starts with "expedition_" so the menu routing selects the valley for this
## capture run, exactly like a valley suite; a normal game launch (no --script)
## opens the same valley by default.

const MENU_SCENE := "res://ui/menus/main_menu.tscn"
const MENU_LABEL := "First Playable"
const WINDOW_SIZE := Vector2i(1600, 900)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = WINDOW_SIZE
	change_scene_to_file(MENU_SCENE)
	await scene_changed
	for frame in range(20):
		await process_frame
	var button := _find_button(current_scene, MENU_LABEL)
	if button == null:
		push_error("First Playable button missing")
		quit(1)
		return
	button.pressed.emit()
	for frame in range(360):
		if current_scene != null and current_scene.name == "ValleyExpedition":
			break
		await process_frame
	if current_scene == null or current_scene.name != "ValleyExpedition":
		push_error("Valley expedition did not open")
		quit(1)
		return
	for frame in range(40):
		await physics_frame
	# If the console stole focus during launch, the background focus-loss pause
	# opened; resume it once so the human finds the live Vallon start.
	var pause := current_scene.get_node_or_null("PauseMenu")
	if pause != null and bool(pause.call("is_open")):
		pause.call("resume")
	var local := current_scene.get_node_or_null("Player/LocalInput")
	if local != null and not bool(local.call("is_captured")):
		local.call("set_capture", true)
	print("VALLEY_OPEN_READY scene=", current_scene.name,
		" player=", (current_scene.get_node("Player") as Node3D).global_position)
	# Intentionally no quit(): the fresh session stays open at Vallon.


func _find_button(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.contains(needle):
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button(child, needle)
		if found != null:
			return found
	return null
