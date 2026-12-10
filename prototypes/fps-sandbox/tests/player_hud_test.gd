extends SceneTree

const COMPASS := preload("res://ui/hud/hud_compass.gd")
const MOVEMENT := "res://labs/movement_lab/movement_lab.tscn"
const ARENA := "res://labs/arena_lab/arena_lab.tscn"
const MULTIPLAYER := "res://network/multiplayer_lab.tscn"
const ACOUSTIC := "res://labs/acoustic_lab/acoustic_lab.tscn"
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_headings()
	await _check_solo(MOVEMENT)
	await _check_solo(ARENA)
	await _check_network()
	await _check_observer()
	print("Player HUD: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(int(_failures > 0))


func _check_headings() -> void:
	for sample in [[Vector3.FORWARD, 0.0], [Vector3.RIGHT, 90.0],
			[Vector3.BACK, 180.0], [Vector3.LEFT, 270.0],
			[Vector3(1, 0.5, -1), 45.0], [Vector3(-1, -0.5, -1), 315.0]]:
		_expect(is_equal_approx(COMPASS.heading_from_forward(sample[0]), sample[1]),
			"World direction %s gives heading %s" % sample)
	_expect(is_equal_approx(COMPASS.heading_from_forward(Vector3.UP, 359.0), 359.0),
		"Vertical camera retains the fallback heading")
	_expect(is_equal_approx(COMPASS.heading_from_forward(Vector3.ZERO, -1.0), 359.0),
		"Heading fallback wraps at north")


func _check_solo(path: String) -> void:
	await _load_scene(path)
	var hud := _find_hud()
	if hud == null:
		return
	_expect(hud._minimap._footprints.size() > 0, "Solo minimap contains actual level geometry")
	var body := current_scene.get_node("Player") as FpsController
	_expect(hud.player == body and hud.weapon == body.get_node("GunplayWeapon"),
		"Solo HUD follows the actual player and weapon")
	_expect(hud._health_label.text == "100 PV · LAB" and hud._health.value == 100.0,
		"Solo health is an explicit reference, not a simulated damage system")
	_expect(hud._armor_label.text == "APERÇU" and hud._armor.value == 0.0,
		"Armor track is visible without inventing protection")
	_expect(hud._stamina_label.text == "100 %" and hud._stamina.value == 1.0,
		"Solo endurance reads the real full movement budget")
	body.stamina.spend(body.stamina.capacity() * 0.63)
	hud.set_armor_display(30.0, 60.0)
	await _frames()
	_expect(hud._stamina_label.text == "37 %" and is_equal_approx(hud._stamina.value, 0.37),
		"Endurance reflects the local movement budget, not a second simulation")
	_expect(hud._armor_label.text == "50 %" and hud._armor.value == 30.0,
		"Armor accepts read-only current and maximum values")
	body.stamina.refill()
	hud.set_armor_display(-5.0, 60.0)
	await _frames()
	_expect(hud._stamina.value == 1.0 and hud._armor.value == 0.0,
		"Presentation samples are clamped to valid bounds")
	body.stamina_enabled = false
	hud.set_armor_display(0.0, 0.0)
	await _frames()
	_expect(not hud._stamina_panel.visible and hud._armor_label.text == "APERÇU",
		"Disabled endurance is hidden and unavailable armor remains explicit")
	body.stamina_enabled = true
	await _frames()
	await _check_camera(body, hud)
	await _check_layout(hud)


func _check_camera(body: FpsController, hud: PlayerHud) -> void:
	var presentation := body.get_node("Presentation") as FpsPresentation
	body.global_rotation.y = -PI * 0.5
	for view in [FpsPresentation.CameraView.FIRST_PERSON,
			FpsPresentation.CameraView.THIRD_PERSON, FpsPresentation.CameraView.TRUE_FIRST_PERSON]:
		presentation.set_camera_view(view)
		await _frames()
		var camera := root.get_camera_3d()
		var expected := COMPASS.heading_from_forward(-camera.global_basis.z)
		_expect(hud._compass.available and absf(angle_difference(deg_to_rad(hud._compass.heading),
			deg_to_rad(expected))) < 0.01, "Compass follows active camera view %s" % view)
	_expect(absf(hud._compass.heading - 90.0) < 1.0, "Rotating east changes compass to 90 degrees")


func _check_layout(hud: PlayerHud) -> void:
	for resolution in [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(1152, 648), Vector2i(800, 600)]:
		root.content_scale_size = resolution
		root.size = resolution
		await _frames()
		var bounds := root.get_visible_rect()
		var left := hud._health_panel.get_global_rect()
		var middle := hud._stamina_panel.get_global_rect()
		var right := hud._weapon_panel.get_global_rect()
		var top := hud._compass_panel.get_global_rect()
		var map := hud._map_panel.get_global_rect()
		_expect(bounds.encloses(left) and bounds.encloses(middle)
			and bounds.encloses(right) and bounds.encloses(top) and bounds.encloses(map), "All HUD panels fit %s" % resolution)
		_expect(not left.intersects(middle) and not middle.intersects(right),
			"Bottom panels do not overlap at %s" % resolution)
		_expect(absf(middle.get_center().x - bounds.get_center().x) < 1.0
			and absf(top.get_center().x - bounds.get_center().x) < 1.0,
			"Compass and stamina stay centered at %s" % resolution)
		_expect(hud._armor.get_global_rect().position.y > hud._health.get_global_rect().end.y,
			"Armor is underneath health at %s" % resolution)


func _check_network() -> void:
	await _load_scene(MULTIPLAYER)
	var session := current_scene.get_node("Session") as ArenaNetworkSession
	_expect(session.host("HUD test", 0) == OK, "Listen host starts on an ephemeral port")
	await _frames()
	var hud := _find_hud()
	if hud == null:
		session.disconnect_session()
		return
	_expect(hud._minimap._footprints.size() > 0, "Network minimap uses actual arena geometry")
	var local := session.players.get(session.local_id) as ArenaNetworkAvatar
	_expect(local != null and hud.player == local.body and hud.duel == local.duel,
		"Network HUD uses local authoritative avatar data")
	if local != null:
		local.duel.health = 37.0
		local.duel.protection_remaining = 0.0
		local.duel.eliminations = 2
		await _frames()
		_expect(hud._health.value == 37.0 and hud._health_label.text.begins_with("37 /"),
			"Network health follows live duel health")
		_expect(hud._score.text.begins_with("2 élim."), "Duel score is retained")
		local.duel.health = 0.0
		local.duel.respawn_remaining = 4.0
		await _frames()
		_expect(hud._health.value == 0.0 and hud._notice.text.begins_with("Réapparition"),
			"Death empties health and retains respawn notice")
		current_scene.call("_show_settings")
		await _frames()
		_expect(not hud.visible, "Network settings do not have a HUD drawn over them")
	session.disconnect_session()
	await _frames()
	_expect(not is_instance_valid(hud), "Disconnect releases the local HUD")


func _check_observer() -> void:
	await _load_scene(ACOUSTIC)
	var hud := _find_hud()
	if hud == null:
		return
	_expect(hud.observer_mode and hud._health_label.text == "—"
		and hud._armor_label.text == "—" and hud._stamina_label.text == "—",
		"Observer mode renders all slots without fictional player resources")
	_expect(hud._compass.available and hud._ammo.text == "—",
		"Observer compass is available and ammunition is unavailable")
	(current_scene as AcousticLab).select_scenario(AcousticLabGeometry.Scenario.REFLECTION)
	await _frames()
	_expect(hud._minimap._footprints.size() > 0, "Observer map rebuilds on acoustic scenario changes")


func _find_hud() -> PlayerHud:
	var huds := current_scene.get_children().filter(func(node: Node): return node is PlayerHud)
	_expect(huds.size() == 1, "Exactly one player HUD in " + current_scene.name)
	return huds[0] as PlayerHud if huds.size() == 1 else null


func _load_scene(path: String) -> void:
	_expect(change_scene_to_file(path) == OK, "Loads " + path)
	await scene_changed
	await _frames()


func _frames() -> void:
	for index in range(5):
		await process_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	print(("PASS: " if condition else "FAIL: ") + label)
	if not condition:
		_failures += 1
