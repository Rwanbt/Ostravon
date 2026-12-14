extends SceneTree

## Crafting panel ergonomics, driven through its real controls:
##   catalogue states, ingredient counts, details, quantity, batch craft and the
##   close/restore contract. The transaction stays the authority; the panel only
##   presents it.

const PLAYABLE_SCENE := "res://labs/world_lab_v02/world_lab_v02_first_playable.tscn"
const Bag = preload("res://systems/inventory/inventory_container.gd")

var _panel: CraftingPanel
var _bag: InventoryContainer
var _controls: LocalFpsInput
var _checks := 0
var _failures := 0
var _captures := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(90.0).timeout.connect(func() -> void:
		push_error("Crafting panel test timed out.")
		quit(1))
	var args := OS.get_cmdline_user_args()
	if args.has("--captures"):
		_captures = args[args.find("--captures") + 1]
	change_scene_to_file(PLAYABLE_SCENE)
	await scene_changed
	if not _captures.is_empty():
		root.size = Vector2i(1280, 720)
	await physics_frame
	await physics_frame
	var lab := current_scene
	_panel = lab.get_node("CraftingPanel") as CraftingPanel
	_bag = lab.get_node("MiningInventory").inventory_bag()
	_controls = lab.get_node("Player/LocalInput") as LocalFpsInput
	_check(_panel != null and not _panel.is_open(), "The panel starts closed")
	_check(InputMap.has_action(&"toggle_crafting"), "The crafting action exists in the InputMap")
	_check(_action_has_key(&"toggle_crafting", KEY_K), "K is the default crafting binding")
	_check(_remappable_probe(), "The crafting action is remappable")
	await _press(KEY_F8)
	_check(not _panel.is_open(), "F8 no longer opens the crafting panel")
	_check(_cards().size() == 9, "The catalogue shows every recipe")
	_check(_icon_for("primitive_axe") != null, "The primitive axe has an icon")
	_check(_icon_for("primitive_fiber") != null, "Harvested fibers have an icon")

	await _press(KEY_K)
	_check(_panel.is_open(), "K opens the crafting panel")
	_check(not _controls.is_captured(), "The world controls are released while crafting")
	await _capture("10-crafting-open")

	_check(_select("primitive_rope"), "The rope recipe is selectable")
	_check(_craft_button().disabled, "An empty bag cannot start the rope")
	_check(_panel.get("_status").text.contains("manquants") or _panel.get("_status").text.contains("manquant"),
		"Missing ingredients are stated")
	_check(_states()["primitive_rope"] == "Ingrédients manquants",
		"The catalogue marks the recipe as missing")

	_grant("primitive_fiber", 6, 8001)
	_panel.call("_refresh")
	_check(not _craft_button().disabled, "Owned fibers open the rope recipe")
	_check(_states()["primitive_rope"] == "Disponible", "The catalogue marks it available")
	var counts := _ingredient_counts()
	_check(counts.has("6 / 3"), "The ingredient row counts what the bag owns")

	_panel.get("_quantity").value = 3
	_panel.call("_refresh_details")
	_check(_ingredient_counts().has("6 / 9"),
		"The needed count follows the requested quantity")
	_check(_craft_button().disabled, "Three ropes need more fibers than the bag owns")
	_panel.get("_quantity").value = 2
	_panel.call("_refresh_details")
	_check(_ingredient_counts().has("6 / 6"), "Two ropes need six fibers")
	await _capture("11-crafting-details")
	_panel.call("_on_craft_pressed")
	await _wait(2.6)
	_check(_count("primitive_rope") == 2, "Two ropes are crafted in one batch")
	_check(_count("primitive_fiber") == 0, "The batch consumes exactly six fibers")

	_check(_select("primitive_bow"), "A bench recipe stays selectable")
	_check(_craft_button().disabled, "The bow cannot be crafted without its ingredients")
	_check(_panel.get("_detail_station").text.contains("établi"),
		"The required station is stated: %s" % _panel.get("_detail_station").text)
	_check(_states()["primitive_bow"] == "Établi requis", "Bench recipes name their station")
	_check(_select("primitive_bench"), "The bench item is crafted by hand")
	_check(_panel.get("_detail_station").text.contains("mains nues"),
		"The hand-crafted bench states its station")

	# The guaranteed resource set must reach the workbench without debug input.
	_grant("lab_wood", 6, 9101)
	_grant("lab_stone", 4, 9201)
	_panel.get("_quantity").value = 1
	_panel.call("_refresh_details")
	_check(not _craft_button().disabled, "The guaranteed resources open the bench")
	_panel.call("_on_craft_pressed")
	await _wait(4.3)
	_check(_count("primitive_bench") == 1, "The bench is crafted by hand")

	# A batch stops on the first refused unit instead of overdrawing the bag.
	_grant("primitive_fiber", 4, 9301)
	_select("primitive_rope")
	_panel.get("_quantity").value = 2
	_panel.call("_refresh_details")
	_panel.call("_on_craft_pressed")
	await _wait(2.2)
	_check(_count("primitive_rope") == 1, "One extra rope is crafted, the second is refused")
	_check(_panel.get("_status").text.contains("1 objet"), "The partial batch is reported")

	# The pause menu must not leave the controls suspended underneath the panel.
	var pause := _panel.get("_pause") as PauseMenu
	if pause != null:
		pause.call("open")
		await process_frame
		_check(not _panel.is_open(), "Opening the pause closes the crafting panel")
		_check(not _controls.is_captured(), "The pause owns the controls")
		pause.call("close")
		await process_frame
		_check(_controls.is_captured(), "Closing the pause restores the controls")
		await _press(KEY_K)
	_check(_panel.is_open(), "The panel reopens after the pause")

	await _press(KEY_ESCAPE)
	_check(not _panel.is_open(), "Escape closes the crafting panel")
	_check(_controls.is_captured(), "Closing restores the world controls")
	await _press(KEY_K)
	_check(_panel.is_open(), "The panel reopens after a clean close")
	await _press(KEY_K)
	_check(not _panel.is_open() and _controls.is_captured(),
		"K closes and restores the controls")
	_finish()


func _select(recipe_id: String) -> bool:
	_panel.call("_on_card_pressed", recipe_id)
	return str(_panel.get("_selected")) == recipe_id


func _cards() -> Dictionary:
	var found: Dictionary = {}
	var list: Node = _panel.get("_list")
	for child: Node in list.get_children():
		if child is Button:
			found[child.name] = child
	return found


func _icon_for(item_id: String) -> Texture2D:
	var icons: Variant = _panel.get("_icons")
	return icons.call("texture", item_id) as Texture2D


func _states() -> Dictionary:
	var out: Dictionary = {}
	for entry: Dictionary in (_panel.get("_recipes") as RecipeCatalog).all():
		out[str(entry["id"])] = _panel.call("_state_text", entry)
	return out


func _ingredient_counts() -> Dictionary:
	var out: Dictionary = {}
	for row: Node in (_panel.get("_ingredients") as Node).get_children():
		var labels := row.find_children("*", "Label", true, false)
		if labels.size() < 2:
			continue
		out[str(labels[1].text).split("  · ")[0]] = true
	return out


func _craft_button() -> Button:
	return _panel.get("_craft") as Button


func _grant(item_id: String, quantity: int, first_instance: int) -> void:
	for unit in range(quantity):
		_bag.grant_resource_unit(item_id, first_instance + unit)


func _count(item_id: String) -> int:
	var total := 0
	for index in _bag.capacity():
		var stack := _bag.slot(index)
		if stack.get("item_id") == item_id:
			total += int(stack["quantity"])
	return total


func _press(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)
		await process_frame


func _action_has_key(action: StringName, code: Key) -> bool:
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key := event as InputEventKey
			if key.physical_keycode == code or key.keycode == code:
				return true
	return false


# Exercises the real remappable layer: bind L, read it back, restore K. L is not
# claimed by any other project action.
func _remappable_probe() -> bool:
	var remap := InputEventKey.new()
	remap.physical_keycode = KEY_L
	InputBindings.rebind(&"toggle_crafting", remap)
	var remapped := _action_has_key(&"toggle_crafting", KEY_L)
	var restore := InputEventKey.new()
	restore.physical_keycode = KEY_K
	InputBindings.rebind(&"toggle_crafting", restore)
	return remapped and _action_has_key(&"toggle_crafting", KEY_K)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)


func _capture(filename: String) -> void:
	if _captures.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null:
		_check(false, "Capture %s failed" % filename)
		return
	_check(image.save_png(_captures.path_join(filename + ".png")) == OK,
		"Saved " + filename)


func _finish() -> void:
	if current_scene != null:
		current_scene.free()
		await process_frame
	print("Crafting panel: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
