extends SceneTree

var _player: FpsController
var _weapon: GunplayWeapon
var _passes := 0
var _failures := 0
var _times: Array[float] = []
var _events: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(12.0).timeout.connect(func(): quit(1))
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, "user://__arsenal_test.json")
	var settings := MovementSettingsStore.new()
	settings.clear()
	if change_scene_to_file("res://labs/arena_lab/arena_lab.tscn") != OK:
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	_weapon = _player.get_node("GunplayWeapon") as GunplayWeapon
	_weapon.fired.connect(_record_shot)
	await _frames(8)
	await _check_burst_and_recoil()
	await _check_switch_and_reload()
	await _check_settings(settings)
	settings.clear()
	print("Gunplay arsenal: %d passed, %d failed." % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _check_burst_and_recoil() -> void:
	var pistol := _weapon.ammo
	_expect(pistol.loaded == 12 and not _weapon.config.automatic, "Pistol retains its semi-auto and 12 rounds")
	var key := InputEventKey.new()
	key.keycode = KEY_2
	key.physical_keycode = KEY_2
	key.pressed = true
	Input.parse_input_event(key)
	await _frames(8)
	_expect(_weapon.equipped and _weapon.current_slot == GunplayWeapon.Slot.SMG
		and _weapon.ammo.loaded == 30 and _weapon.config.base_damage == 16.0
		and _weapon.config.fire_rate == 12.5 and _weapon.config.reload_time == 2.0,
		"Key 2 selects the configured P90")
	var visual := _weapon.get_node("Visual") as GunplayWeaponVisual
	var animator := visual._first.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_expect(visual._first.is_visible_in_tree() and animator.has_animation(_weapon.config.fire_clip)
		and animator.has_animation(_weapon.config.reload_clip), "P90 viewmodel has its imported fire and reload clips")
	# The switch is a draw: the trigger stays locked until the P90 is up, so the
	# burst window must start once the weapon is ready or it would measure the draw.
	var drawing := 0
	while _weapon.is_drawing() and drawing < 120:
		await physics_frame
		drawing += 1
	_trigger(true)
	await _frames(63)
	_trigger(false)
	var fired := _times.size()
	await _frames(8)
	var cadence := float(fired - 1) / maxf(_times.back() - _times.front(), 0.01)
	_expect(fired >= 12 and absf(cadence - 12.5) < 0.25 and _weapon.ammo.loaded == 30 - fired,
		"Held P90 cadence %.2f rounds/s with exact consumption" % cadence)
	_expect(_times.size() == fired, "Releasing the trigger stops the burst")
	var first: Vector3 = _events.front()["aim_direction"]
	var last: Vector3 = _events.back()["aim_direction"]
	_expect(last.y > first.y + 0.02 and _events.back()["spread_degrees"] > _events.front()["spread_degrees"],
		"Confirmed direction rises and separate dispersion grows across the burst")
	var nominal := _weapon.aim_direction()
	var camera := _player.first_person_camera as FpsCameraEffects
	camera.rotation = Vector3(0.5, 0.4, 0.3)
	_weapon.server_ballistics = true
	_expect(nominal.is_equal_approx(_weapon.aim_direction()),
		"Both ballistics paths ignore cosmetic camera rotation")
	_weapon.server_ballistics = false
	_player.apply_look(-deg_to_rad(_weapon.aim_recoil.y), -deg_to_rad(_weapon.aim_recoil.x))
	_expect(absf(_weapon.aim_direction().y - first.y) < 0.02,
		"Opposing aim input compensates the logical recoil")
	var offset := _weapon.aim_recoil.length()
	await _frames(30)
	_expect(_weapon.aim_recoil.length() < offset * 0.20, "Logical recoil recovers progressively")


func _check_switch_and_reload() -> void:
	var rounds := _weapon.ammo.loaded
	var reserve := _weapon.ammo.reserve
	_weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
	_expect(_weapon.ammo.loaded == 12 and _weapon.ammo.reserve == 48, "P90 firing leaves pistol ammunition untouched")
	_weapon.select_weapon(GunplayWeapon.Slot.SMG)
	_expect(_weapon.ammo.loaded == rounds and _weapon.ammo.reserve == reserve, "Switching back restores the P90 magazine")
	_weapon.request_reload()
	await _frames(62)
	_expect(_weapon.reload_remaining > 0.8 and _weapon.ammo.loaded == rounds,
		"P90 reload keeps its two-second logical delay")
	await _frames(63)
	_expect(_weapon.ammo.loaded == 30 and _weapon.ammo.loaded + _weapon.ammo.reserve == rounds + reserve,
		"P90 reload transfers ammunition once")


func _check_settings(store: MovementSettingsStore) -> void:
	var panel := current_scene.get_node("FpsSettingsPanel") as FpsSettingsPanel
	panel.set_parameter(&"aim_sensitivity", 0.65)
	_weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
	panel.set_parameter(&"aim_sensitivity", 0.90)
	await _frames(35)
	var saved := store.load_settings()
	_expect(is_equal_approx(saved["values"][&"aim_sensitivity"], 0.90)
		and is_equal_approx(saved["smg"][&"aim_sensitivity"], 0.65),
		"F1 persists separate sensitivities in the same profile file")
	_weapon.select_weapon(GunplayWeapon.Slot.SMG)
	panel.reset_gunplay_defaults()
	_weapon.handling.aim_fraction = 1.0
	_expect(is_equal_approx(_weapon.sensitivity_multiplier(), 0.80)
		and is_equal_approx(_weapon.config_for(GunplayWeapon.Slot.PISTOL).aim_sensitivity, 0.90),
		"Resetting the P90 restores its ADS sensitivity without altering the pistol")


func _record_shot(result: Dictionary) -> void:
	_events.append(result)
	_times.append(_weapon.elapsed)


func _trigger(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	Input.parse_input_event(event)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	if condition:
		_passes += 1
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
