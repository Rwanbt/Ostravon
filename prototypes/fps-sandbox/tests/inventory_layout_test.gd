extends SceneTree

## Inventory layout at the three supported window sizes. The quick strip is a
## gameplay HUD, so it is measured with the panel closed and visible; the panel
## and its explicit drop zone are measured once open. Headless applies no real
## window scaling, so layout is verified in viewport space while the requested
## resolution is asserted on the window itself.

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1152, 648), Vector2i(1920, 1080), Vector2i(2560, 1440),
]
const EDGE_TOLERANCE: float = 4.0
const CENTRE_TOLERANCE: float = 6.0

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		push_error("Inventory layout test timed out.")
		quit(1))
	change_scene_to_file("res://labs/movement_lab/movement_lab.tscn")
	await scene_changed
	await process_frame
	var overlay := _find(current_scene, "inventory_overlay.gd")
	var player_hud := _find(current_scene, "player_hud.gd")
	_expect(overlay != null and player_hud != null, "Overlay and weapon block are instanced")
	if overlay == null or player_hud == null:
		_finish()
		return
	for size in RESOLUTIONS:
		root.size = size
		await process_frame
		await process_frame
		_expect(Vector2i(root.size) == size, "Window size applied at %dx%d" % [size.x, size.y])
		_check_hud(size, overlay, player_hud)
		overlay.call("_open")
		await process_frame
		await process_frame
		_check_panel(size, overlay)
		overlay.call("_close")
		await process_frame
	_finish()


func _check_hud(size: Vector2i, overlay: Node, player_hud: Node) -> void:
	var canvas := _canvas()
	var strip := _union(overlay.get("_hud").get("_slots"))
	_expect(strip.size.x > 0.0 and strip.size.y > 0.0,
		"Quick strip has a drawable size at %dx%d" % [size.x, size.y])
	var centre_delta := absf(strip.get_center().x - canvas.get_center().x)
	_expect(centre_delta <= CENTRE_TOLERANCE,
		"Quick strip is centred (drift %.1f px)" % centre_delta)
	_expect(strip.end.y <= canvas.size.y - EDGE_TOLERANCE + 1.0,
		"Quick strip stays above the bottom edge (%.0f)" % strip.end.y)
	var weapon_box: Control = player_hud.get("_weapon_panel")
	_expect(not strip.intersects(_screen_rect(weapon_box)),
		"Quick strip clears the weapon block")
	var stamina_box: Control = player_hud.get("_stamina_panel")
	_expect(not stamina_box.is_visible_in_tree() or not strip.intersects(_screen_rect(stamina_box)),
		"Quick strip clears the endurance block")
	# Obsidian Meridian replaced the bottom legend with the F4 diagnostics rail.
	var debug_hud := _find(current_scene, "fps_debug_hud.gd")
	_expect(debug_hud != null, "Debug HUD exists")
	if debug_hud != null:
		var column := debug_hud.call("diagnostics_column") as VBoxContainer
		var stats := column.get_node_or_null("Stats") as Control if column != null else null
		_expect(stats != null and not stats.is_visible_in_tree(),
			"F4 movement diagnostics stay hidden by default")


func _check_panel(size: Vector2i, overlay: Node) -> void:
	var canvas := _canvas()
	var shell := _first_panel(overlay.get("_overlay"))
	_expect(shell != null, "Panel shell exists")
	if shell == null:
		return
	var panel_rect := _screen_rect(shell)
	_expect(canvas.encloses(panel_rect),
		"Panel fits the viewport (%.0fx%.0f at %dx%d)" % [
			panel_rect.size.x, panel_rect.size.y, size.x, size.y])


func _canvas() -> Rect2:
	return Rect2(Vector2.ZERO, root.get_visible_rect().size)


func _screen_rect(control: Control) -> Rect2:
	return control.get_screen_transform() * Rect2(Vector2.ZERO, control.size)


func _union(controls: Array) -> Rect2:
	# Seeded from the first rect: merging into an empty Rect2 would pull in the
	# origin and shift the centre.
	var rect := Rect2()
	var seeded := false
	for index in range(controls.size()):
		var control := controls[index] as Control
		if control == null:
			continue
		var item := _screen_rect(control)
		rect = item if not seeded else rect.merge(item)
		seeded = true
	return rect


func _first_panel(root_node: Node) -> PanelContainer:
	if root_node is PanelContainer:
		return root_node
	for child in root_node.get_children():
		var found := _first_panel(child)
		if found != null:
			return found
	return null


func _find(node: Node, suffix: String) -> Node:
	var script := node.get_script() as Script
	if script != null and script.resource_path.ends_with(suffix):
		return node
	for child in node.get_children():
		var found := _find(child, suffix)
		if found != null:
			return found
	return null


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)


func _finish() -> void:
	print("Inventory layout: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(1 if _failures > 0 else 0)
