extends SceneTree

## Continuous 1920x1080 gameplay take for VS01 "Récolte au sol".
## Starts on the real main menu, clicks First Playable, and never teleports,
## grants resources or mutates scene state: movement uses real InputMap
## movement keys, aiming uses the player's look API, and every click, F2, F, K
## or UI action is sent as a real key or mouse event. The script only reads
## target positions/prompts/bag counts to steer the recorded player.
##
## Run windowed with --fixed-fps 60, isolated APPDATA/LOCALAPPDATA and
## OSTRAVON_RECIPE_DIR pointing to a writable frames folder.

const MENU_SCENE := "res://ui/menus/main_menu.tscn"
const MENU_LABEL := "First Playable"
const GAME_SCENE_NAME := "WorldLabV02FirstPlayable"
const RESOLUTION := Vector2i(1920, 1080)
const STEP := 1.0 / 60.0
const INTERACT_KEY := KEY_F
const GROUND_STAND_RADIUS := 1.35
const BRANCH_STAND_RADIUS := 1.35
const WALK_STOP_DISTANCE := 0.16
const PICKUP_PROMPT_FRAMES := 100
const TOAST_BLIND_FRAMES := 96
const WALK_ACTIONS: Array[StringName] = [&"move_forward", &"move_backward", &"move_left", &"move_right"]
# All five instances were probed reachable in first and third person.
const TARGETS := {
	"nettle_fps": ["Vs01GroundCover", "Nettles_nettle_tall_a", 50, "primitive_fiber", "Ortie", "cueillir"],
	"pebble_fps": ["Vs01Rocks", "Pebbles_rock_09", 21, "lab_stone", "Galet", "ramasser"],
	"nettle_tps": ["Vs01GroundCover", "Nettles_nettle_tall_a", 19, "primitive_fiber", "Ortie", "cueillir"],
	"pebble_tps": ["Vs01Rocks", "Pebbles_rock_07", 8, "lab_stone", "Galet", "ramasser"],
	"nettle_extra": ["Vs01GroundCover", "Nettles_nettle_medium_a", 23, "primitive_fiber", "Ortie", "cueillir"],
}

var _out := ""
var _frame := 0
var _failures := 0
var _logs: Array[String] = []
var _player: FpsController
var _presentation: FpsPresentation
var _local: LocalFpsInput
var _world: WorldItemField
var _overlay: CanvasLayer
var _bag: InventoryContainer
var _equipment: InventoryToolEquipment
var _survival: Node
var _crafting: CraftingPanel
var _lab: Node
var _terrain_data: Object
var _keys_down := {}
var _initial_drop_ids: Array[int] = []
var _last_pickup_frame := -1000


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("VS01 ground recipe recording requires a real renderer")
		quit(1)
		return
	_out = OS.get_environment("OSTRAVON_RECIPE_DIR")
	if _out.is_empty():
		push_error("OSTRAVON_RECIPE_DIR must be set")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(_out) != OK:
		push_error("Cannot create recipe frame directory: " + _out)
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.position = Vector2i.ZERO
	root.size = RESOLUTION
	change_scene_to_file(MENU_SCENE)
	await scene_changed
	var menu := current_scene
	var menu_id := menu.get_instance_id()
	for frame in range(36):
		await _advance()
	var button := _find_button(menu, MENU_LABEL)
	_check(button != null and button.is_visible_in_tree(), "the real main menu exposes the First Playable button")
	if button == null:
		_finish()
		return
	await _click_control(button)
	for frame in range(300):
		if current_scene != null and current_scene.get_instance_id() != menu_id \
				and current_scene.name == GAME_SCENE_NAME:
			break
		await _advance()
	var opened := current_scene != null and current_scene.get_instance_id() != menu_id \
		and current_scene.name == GAME_SCENE_NAME
	_check(opened, "a real mouse click on First Playable opens the game scene")
	if not opened:
		_finish()
		return
	for frame in range(36):
		await _advance()
	_bind_session()
	InputBindings.restore_defaults()
	var default_interact := InputBindings.key_label(&"interact")
	_rebind_interact()
	_presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	if not _local.is_captured():
		_local.set_capture(true)
	await _hold(8)
	_check(_bag.weight_grams() == 0 and _equipment.active_tool().is_empty() and _count("lab_wood") == 0,
		"start: empty hands, empty bag, no injected stock")
	_check(default_interact != "F" and InputBindings.key_label(&"interact") == "F",
		"start: interact remapped from %s to F through InputBindings" % default_interact)
	_initial_drop_ids.clear()
	for raw_id: Variant in _world.drop_ids():
		_initial_drop_ids.append(int(raw_id))
	_log("DROP_SNAPSHOT initial=%s" % str(_initial_drop_ids))
	await _drive_recipe()
	_finish()


func _finish() -> void:
	InputBindings.restore_defaults()
	_release_move_keys()
	if _out.is_empty():
		quit(1)
		return
	var log_text := "\n".join(_logs) + "\n"
	FileAccess.open(_out.path_join("recipe_log.txt"), FileAccess.WRITE).store_string(log_text)
	print("VS01_GROUND_RECIPE frames=", _frame, " seconds=", snappedf(_frame * STEP, 0.1),
		" failures=", _failures)
	quit(1 if _failures > 0 else 0)


func _bind_session() -> void:
	_lab = current_scene
	_player = _lab.get_node("Player") as FpsController
	_local = _player.get_node("LocalInput") as LocalFpsInput
	_world = _lab.get_node("MiningFragments") as WorldItemField
	_overlay = _lab.get_node("MiningInventory") as CanvasLayer
	_bag = _overlay.inventory_bag()
	_equipment = _overlay.tool_equipment()
	_survival = _lab.get_node("PrimitiveSurvival")
	_crafting = _lab.get_node("CraftingPanel") as CraftingPanel
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_terrain_data = _lab.get_node("Terrain3D").get("data")


func _rebind_interact() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = INTERACT_KEY
	InputBindings.rebind(&"interact", event)


func _drive_recipe() -> void:
	var spawn_flat := _flat(_player.global_position)
	var bush := (_survival.call("bushes") as Array)[0] as Node3D
	var bush_flat := _flat(bush.global_position)
	await _intro_look(Vector3(bush_flat.x, _ground(bush_flat.x, bush_flat.y) + 0.8, bush_flat.y), 70)

	# 1. Walk to the historical bush, punch it twice and collect its branches.
	var bush_stand := bush_flat + (spawn_flat - bush_flat).normalized() * 2.05
	await _walk_to(bush_stand, 0.2, 4.5, "approach bush")
	var bush_point := bush.global_position + Vector3.UP * 0.45
	await _aim_at(bush_point)
	var bush_prompt := _deposit_prompt().text
	_check(bush_prompt.contains("Buisson") and bush_prompt.contains("Clic gauche"),
		"bush prompt before punch: '%s'" % bush_prompt)
	await _hold(22)
	await _left_click()
	await _hold(44)
	await _left_click()
	await _hold(36)
	var dropped := await _wait_for_new_branch_ids(85)
	_check(not dropped.is_empty(), "punching the historical bush releases at least one physical branch drop")
	await _hold(40)
	dropped = _fresh_branch_ids()
	dropped.sort_custom(func(left: int, right: int) -> bool:
		return _flat(_drop_position(left)).distance_squared_to(_flat(_player.global_position)) \
			< _flat(_drop_position(right)).distance_squared_to(_flat(_player.global_position)))
	var bush_picked := false
	for drop_id: int in dropped:
		if await _pickup_branch(drop_id, "bush branch %d" % (dropped.find(drop_id) + 1), 1):
			bush_picked = true
			break
	_check(bush_picked, "one branch released by the historical bush is picked up with F")
	if _count("primitive_branch") < 2:
		await _pickup_classic_branch("classic branch")
	_check(_count("primitive_branch") >= 2,
		"two real branches are held for the existing axe recipe (count=%d)" % _count("primitive_branch"))

	# 2. FPS: a VS01 nettle then a VS01 pebble with the remapped F prompt.
	await _collect_ground_target(_target("nettle_fps"), "FPS ortie")
	await _collect_ground_target(_target("pebble_fps"), "FPS galet")
	_check(_count("primitive_fiber") == 1 and _count("lab_stone") == 1,
		"FPS: one fiber and one stone collected from aimed VS01 ground instances")

	# 3. TPS: repeat on a nettle then a pebble, then one more nettle for the rope.
	await _press_key(KEY_F2, 2, 24)
	_check(_presentation.get_camera_view() == FpsPresentation.CameraView.THIRD_PERSON,
		"F2 switches to the third-person presentation")
	await _collect_ground_target(_target("nettle_tps"), "TPS ortie")
	# A pine stands on the straight line; pass north of it through open ground.
	await _walk_to(Vector2(-5.9, 22.8), 0.25, 4.0, "detour north of the pine")
	await _collect_ground_target(_target("pebble_tps"), "TPS galet")
	await _collect_ground_target(_target("nettle_extra"), "TPS ortie 2")
	_check(_count("primitive_fiber") == 3 and _count("lab_stone") == 2,
		"TPS: each F press adds exactly one unit and removes only its aimed instance")

	# 4. Return to FPS and craft rope + primitive axe through the real crafting UI.
	await _press_key(KEY_F2, 2, 26)
	await _press_key(KEY_K, 2, 30)
	_check(_crafting.is_open(), "K opens the existing crafting panel")
	await _hold(30)
	await _craft_via_ui("primitive_rope", "primitive_rope", 130)
	await _craft_via_ui("primitive_axe", "primitive_axe", 190)
	_check(_count("primitive_rope") == 0 and _count("primitive_axe") == 1,
		"existing recipes consumed three ground fibers, one ground stone and two branches into an axe")
	await _hold(28)
	await _press_key(KEY_K, 2, 22)
	# Closing shot: look up from the clearing toward the forest edge.
	var closing := Vector3(1.5, _ground(1.5, 20.0) + 4.2, 20.0)
	await _aim_at(closing, 56)
	await _hold(70)


# --- Ground harvest helpers --------------------------------------------------

func _target(key: String) -> Dictionary:
	var spec: Array = TARGETS[key]
	var layer := _lab.get_node(str(spec[0]))
	var field := layer.get_node_or_null(str(spec[1])) as MultiMeshInstance3D
	_check(field != null and field.has_meta("ground_item"), "target field exists: %s" % str(spec[1]))
	if field == null:
		return {}
	var poses: Array = field.get_meta("cover_local")
	var index := int(spec[2])
	_check(index < poses.size() and not (poses[index] as Transform3D).basis.x.is_zero_approx(),
		"target instance is intact: %s[%d]" % [str(spec[1]), index])
	var box: AABB = (field.global_transform * (poses[index] as Transform3D)) * field.multimesh.mesh.get_aabb()
	return {"field": field, "index": index, "item": str(spec[3]), "label": str(spec[4]), "verb": str(spec[5]),
		"point": box.get_center(), "flat": _flat(box.get_center())}


func _ground_prompt_matches(prompt: Label, target: Dictionary) -> bool:
	if not (prompt.text.begins_with(str(target["label"])) and prompt.text.contains(str(target["verb"]))
			and prompt.text.contains("F")):
		return false
	var current: Variant = _survival.call("_ground_target")
	return current is Dictionary and not (current as Dictionary).is_empty() \
		and (current as Dictionary).get("field") == target["field"] \
		and int((current as Dictionary).get("index", -1)) == int(target["index"])


func _collect_ground_target(target: Dictionary, label: String) -> void:
	if target.is_empty():
		return
	var point: Vector3 = target["point"]
	var prompt := _deposit_prompt()
	var from := _flat(_player.global_position)
	var base_dir := from - (target["flat"] as Vector2)
	if base_dir.length_squared() < 0.01:
		base_dir = Vector2(0, 1)
	base_dir = base_dir.normalized()
	var candidates: Array[Vector2] = []
	for radius: float in [GROUND_STAND_RADIUS, 1.15]:
		for angle: float in [0.0, 0.7, -0.7, 1.3, -1.3]:
			candidates.append((target["flat"] as Vector2) + base_dir.rotated(angle) * radius)
	var shown := false
	var attempts := 0
	for stand: Vector2 in candidates:
		attempts += 1
		await _walk_to(stand, WALK_STOP_DISTANCE, 5.0, "approach " + label)
		await _aim_at(point)
		for frame in range(12):
			if _ground_prompt_matches(prompt, target):
				shown = true
				break
			await _advance()
		if shown or attempts >= 4:
			break
	_check(shown, "%s: the aimed instance shows the remapped prompt: '%s'" % [label, prompt.text])
	if not shown:
		return
	await _hold(26)
	var before := _count(str(target["item"]))
	var zero_before := _zero_scene_count()
	var was_visible := _instance_visible(target)
	var aimed: Variant = _survival.call("_ground_target")
	_check(aimed is Dictionary and (aimed as Dictionary).get("field") == target["field"]
		and int((aimed as Dictionary).get("index", -1)) == int(target["index"]),
		"%s: the harvest target is the aimed instance" % label)
	await _press_key(INTERACT_KEY, 2, 12)
	_check(_count(str(target["item"])) == before + 1 and _zero_scene_count() == zero_before + 1
		and was_visible and not _instance_visible(target),
		"%s: one F press adds one unit and hides only the aimed instance (%s %d to %d)" % [
			label, str(target["item"]), before, _count(str(target["item"]))])
	await _hold(24)


func _deposit_prompt() -> Label:
	return _lab.get_node("Hud/DepositPrompt") as Label


func _instance_visible(target: Dictionary) -> bool:
	var field: MultiMeshInstance3D = target["field"]
	var poses: Array = field.get_meta("cover_local")
	if (poses[int(target["index"])] as Transform3D).basis.x.is_zero_approx():
		return false
	if DisplayServer.get_name() != "headless":
		var pose := field.multimesh.get_instance_transform(int(target["index"]))
		return pose.basis.x.length_squared() + pose.basis.y.length_squared() + pose.basis.z.length_squared() > 0.000001
	return true


func _zero_scene_count() -> int:
	var total := 0
	for layer_name: String in ["Vs01GroundCover", "Vs01Rocks"]:
		for child: Node in _lab.get_node(layer_name).get_children():
			var field := child as MultiMeshInstance3D
			if field == null or not field.has_meta("ground_item"):
				continue
			for pose: Transform3D in (field.get_meta("cover_local") as Array):
				if pose.basis.x.is_zero_approx():
					total += 1
	return total


# --- Branch helpers ----------------------------------------------------------

func _current_branch_ids() -> Array[int]:
	var ids: Array[int] = []
	for raw_id: Variant in _world.drop_ids():
		var drop_id := int(raw_id)
		var snapshot := _world.drop_snapshot(drop_id)
		var stack: Dictionary = snapshot.get("stack", {})
		if str(stack.get("item_id", "")) == "primitive_branch":
			ids.append(drop_id)
	return ids


func _drop_position(drop_id: int) -> Vector3:
	return _world.drop_snapshot(drop_id)["position"]


func _wait_for_new_branch_ids(max_frames: int) -> Array[int]:
	for frame in range(max_frames):
		var fresh: Array[int] = []
		for drop_id in _current_branch_ids():
			if not _initial_drop_ids.has(drop_id):
				fresh.append(drop_id)
		if not fresh.is_empty():
			return fresh
		await _advance()
	return []


func _fresh_branch_ids() -> Array[int]:
	var ids: Array[int] = []
	for drop_id in _current_branch_ids():
		if not _initial_drop_ids.has(drop_id):
			ids.append(drop_id)
	return ids


func _pickup_classic_branch(label: String) -> bool:
	# Loose classic branches are registered when the scene loads and keep the
	# lowest drop ids; branches knocked off a bush get fresh, higher ids.
	var sorted := _current_branch_ids()
	sorted.sort()
	for drop_id: int in sorted:
		var center := _drop_position(drop_id)
		var ground := _ground(center.x, center.z)
		_log("CLASSIC_TRY id=%d pos=%s ground=%.2f remaining=%s" % [drop_id, str(center), ground, str(sorted)])
		if center.y < ground - 3.0:
			_log("CLASSIC_SKIP id=%d fell below the terrain" % drop_id)
			continue
		if await _pickup_branch(drop_id, label, 2):
			return true
	return false


func _pickup_branch(drop_id: int, label: String, max_walk_candidates := 3) -> bool:
	if not _world.drop_ids().has(drop_id):
		return false
	var from := _flat(_player.global_position)
	var center := _drop_position(drop_id)
	var center_flat := _flat(center)
	_log("BRANCH_TRY %s id=%d pos=%s from=%s" % [label, drop_id, str(center), str(from)])
	var base_dir := from - center_flat
	if base_dir.length_squared() < 0.01:
		base_dir = Vector2(0, 1)
	base_dir = base_dir.normalized()
	var candidates: Array[Vector2] = []
	if center_flat.distance_to(from) <= 1.75 and _frame - _last_pickup_frame >= TOAST_BLIND_FRAMES:
		candidates.append(from)
	for angle: float in [0.0, 0.6, -0.6, 1.2, -1.2]:
		candidates.append(center_flat + base_dir.rotated(angle) * BRANCH_STAND_RADIUS)
	var prompt := _world.get("_prompt") as Label
	var walked := 0
	for candidate: Vector2 in candidates:
		if candidate != from:
			if walked >= max_walk_candidates:
				break
			walked += 1
			await _walk_to(candidate, WALK_STOP_DISTANCE, 4.5, "approach " + label)
		if not _world.drop_ids().has(drop_id):
			return false
		var shown := false
		for frame in range(PICKUP_PROMPT_FRAMES):
			if frame % 8 == 0:
				center = _drop_position(drop_id)
				await _aim_at(center + Vector3.UP * 0.05, 20)
			prompt = _world.get("_prompt") as Label
			if prompt != null and prompt.visible and prompt.text.contains("Branche") \
					and prompt.text.contains("F") and _world.aimed_drop_id() == drop_id:
				shown = true
				break
			await _advance()
		if not shown:
			continue
		_check(true, "%s shows the classic branch prompt with F: '%s'" % [label, prompt.text])
		await _hold(22)
		var before := _count("primitive_branch")
		await _press_key(INTERACT_KEY, 2, 12)
		var picked := _count("primitive_branch") == before + 1 and not _world.drop_ids().has(drop_id)
		_check(picked, "%s picked up with one F press" % label)
		_last_pickup_frame = _frame
		await _hold(12)
		return picked
	_log("NO_PROMPT %s player=%s drops=%s prompt='%s' visible=%s aimed=%d" % [label,
		str(_flat(_player.global_position)), str(_current_branch_ids()), prompt.text if prompt != null else "",
		str(prompt.visible) if prompt != null else "null", _world.aimed_drop_id()])
	_check(false, "%s shows the classic branch prompt with F" % label)
	return false


# --- Crafting UI helpers -----------------------------------------------------

func _craft_via_ui(recipe_id: String, expected_item: String, max_wait_frames: int) -> void:
	var cards: Dictionary = _crafting.get("_cards")
	var card := cards.get(recipe_id) as Button
	_check(card != null and card.is_visible_in_tree(), "crafting card is visible: %s" % recipe_id)
	if card == null:
		return
	await _click_control(card)
	await _hold(8)
	var selected := str(_crafting.get("_selected"))
	_check(selected == recipe_id, "real mouse click selects the %s card (selected=%s)" % [recipe_id, selected])
	if selected != recipe_id:
		return
	var craft_button := _crafting.get("_craft") as Button
	_check(craft_button != null and not craft_button.disabled, "craft button is enabled for %s" % recipe_id)
	if craft_button == null or craft_button.disabled:
		return
	var before := _count(expected_item)
	await _click_control(craft_button)
	await _hold(8)
	var progressed := false
	for frame in range(max_wait_frames):
		if (_crafting.get("_pending") as Dictionary).is_empty() and _count(expected_item) > before:
			progressed = true
			break
		await _advance()
	_check(progressed and _count(expected_item) == before + 1,
		"real craft click completes %s via the existing panel" % recipe_id)


func _click_control(control: Control) -> void:
	if control == null or not control.is_visible_in_tree():
		return
	# get_global_transform_with_canvas() is in logical canvas units; push_input
	# with in_local_coords=true takes those units regardless of window scale.
	var center: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	var motion := InputEventMouseMotion.new()
	motion.position = center
	motion.global_position = center
	root.push_input(motion, true)
	await _hold(2)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = center
		event.global_position = center
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		root.push_input(event, true)
		await _hold(2)


# --- Recording, input, look and movement ------------------------------------

func _advance() -> void:
	await physics_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if _frame == 0 and image != null:
		print("VS01_RECIPE_FRAME size=", image.get_size(), " window=", root.size,
			" renderer=", RenderingServer.get_current_rendering_method(), " adapter=", RenderingServer.get_video_adapter_name())
	if image == null or image.is_empty() or image.save_jpg(_out.path_join("frame_%05d.jpg" % _frame), 0.95) != OK:
		_failures += 1
		push_error("Recipe frame capture failed at %d" % _frame)
	else:
		_frame += 1


func _hold(frames: int) -> void:
	for frame in range(frames):
		await _advance()


func _log(message: String) -> void:
	_logs.append("%6.2fs frame=%05d %s" % [_frame * STEP, _frame, message])


func _check(condition: bool, message: String) -> void:
	if condition:
		_log("PASS " + message)
		print("VS01_RECIPE_PASS ", message)
	else:
		_failures += 1
		_log("FAIL " + message)
		push_error("VS01_RECIPE_FAIL " + message)


func _press_key(code: Key, hold_frames := 2, settle_frames := 2) -> void:
	var press := InputEventKey.new()
	press.keycode = code
	press.physical_keycode = code
	press.pressed = true
	root.push_input(press)
	await _hold(hold_frames)
	var release := InputEventKey.new()
	release.keycode = code
	release.physical_keycode = code
	release.pressed = false
	root.push_input(release)
	await _hold(settle_frames)


func _left_click() -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.position = Vector2(RESOLUTION) * 0.5
		event.global_position = Vector2(RESOLUTION) * 0.5
		root.push_input(event)
		await _hold(2)


func _flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)


func _ground(x: float, z: float) -> float:
	return float(_terrain_data.call("get_height", Vector3(x, 0.0, z)))


func _intro_look(target: Vector3, frames: int) -> void:
	var start := _player.global_position + Vector3(0, 1.6, -4.0)
	for frame in range(frames):
		var k := smoothstep(0.0, 1.0, float(frame) / float(frames - 1))
		await _steer_look_once(start.lerp(target, k), 0.24, 0.075)
	await _aim_at(target, 18)


func _look_errors(target: Vector3) -> Vector2:
	var camera := _player.active_aim_camera()
	if camera == null:
		return Vector2(INF, INF)
	var forward := -camera.global_basis.z
	var desired := target - camera.global_position
	if desired.length_squared() < 0.000001:
		return Vector2.ZERO
	desired = desired.normalized()
	var yaw_error := wrapf(atan2(-desired.x, -desired.z) - atan2(-forward.x, -forward.z), -PI, PI)
	var pitch_error := atan2(desired.y, Vector2(desired.x, desired.z).length()) \
		- atan2(forward.y, Vector2(forward.x, forward.z).length())
	return Vector2(yaw_error, pitch_error)


func _steer_look_once(target: Vector3, gain := 0.25, max_step := 0.075) -> Vector2:
	var errors := _look_errors(target)
	if is_nan(errors.x) or is_inf(errors.x):
		return errors
	_player.apply_look(clampf(errors.x * gain, -max_step, max_step),
		clampf(errors.y * gain, -max_step, max_step))
	await _advance()
	return errors


func _aim_at(target: Vector3, max_frames := 46) -> void:
	var settled := 0
	for frame in range(max_frames):
		var errors := await _steer_look_once(target, 0.26, 0.07)
		if absf(errors.x) < 0.007 and absf(errors.y) < 0.007:
			settled += 1
			if settled >= 3:
				break
		else:
			settled = 0
	for frame in range(7):
		await _steer_look_once(target, 0.42, 0.035)


func _walk_to(target: Vector2, stop_distance: float, max_seconds: float, label: String) -> bool:
	var look_target := Vector3(target.x, _ground(target.x, target.y) + 1.45, target.y)
	for frame in range(26):
		var errors := _look_errors(look_target)
		await _steer_look_once(look_target, 0.25, 0.08)
		if frame >= 4 and absf(errors.x) < 0.12 and absf(errors.y) < 0.14:
			break
	var max_frames := int(max_seconds * 60.0)
	var check_position := _flat(_player.global_position)
	var check_frame := 0
	var reached := false
	for frame in range(max_frames):
		var position := _flat(_player.global_position)
		var delta := target - position
		if delta.length() <= stop_distance:
			reached = true
			break
		_drive_world(Vector3(delta.x, 0.0, delta.y).normalized(), true)
		await _steer_look_once(look_target, 0.22, 0.07)
		if frame - check_frame >= 28:
			if position.distance_to(check_position) < 0.14:
				_log("WALK_STUCK %s at %s" % [label, str(position)])
				await _press_key(KEY_SPACE, 2, 5)
				check_position = _flat(_player.global_position)
			else:
				check_position = position
			check_frame = frame
	_release_move_keys()
	await _hold(9)
	_log("WALK %s reached=%s pos=%s target=%s" % [label, str(reached), str(_flat(_player.global_position)), str(target)])
	_check(reached, "real-key walk reaches %s without teleport" % label)
	return reached


func _drive_world(world_direction: Vector3, active: bool) -> void:
	if not active or world_direction.length_squared() < 0.0001:
		_release_move_keys()
		return
	var local := _player.global_basis.inverse() * world_direction.normalized()
	_set_action_key(&"move_forward", local.z < -0.38)
	_set_action_key(&"move_backward", local.z > 0.38)
	_set_action_key(&"move_right", local.x > 0.38)
	_set_action_key(&"move_left", local.x < -0.38)


func _set_action_key(action: StringName, down: bool) -> void:
	if bool(_keys_down.get(action, false)) == down:
		return
	_keys_down[action] = down
	var code := KEY_NONE
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey:
			code = (event as InputEventKey).physical_keycode
			break
	if code == KEY_NONE:
		return
	var key_event := InputEventKey.new()
	key_event.keycode = code
	key_event.physical_keycode = code
	key_event.pressed = down
	Input.parse_input_event(key_event)


func _release_move_keys() -> void:
	for action: StringName in WALK_ACTIONS:
		_set_action_key(action, false)


func _count(item_id: String) -> int:
	var total := 0
	for index in range(_bag.capacity()):
		var stack := _bag.slot(index)
		if not stack.is_empty() and str(stack["item_id"]) == item_id:
			total += int(stack["quantity"])
	return total


func _find_button(root_node: Node, needle: String) -> Button:
	if root_node is Button and (root_node as Button).text.contains(needle):
		return root_node as Button
	for child: Node in root_node.get_children():
		var found := _find_button(child, needle)
		if found != null:
			return found
	return null
