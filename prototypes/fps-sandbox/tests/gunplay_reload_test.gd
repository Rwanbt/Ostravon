extends SceneTree

var _player: FpsController
var _weapon: GunplayWeapon
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(40.0).timeout.connect(func(): quit(1))
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, "user://__gunplay_reload_test.json")
	if change_scene_to_file("res://labs/movement_lab/movement_lab.tscn") != OK:
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	_weapon = _player.get_node("GunplayWeapon") as GunplayWeapon
	# This suite checks the finite-reserve arithmetic; the lab's endless reserve
	# is covered by gunplay_lab_test.
	_weapon.infinite_ammo = 0.0
	var controls := _player.get_node("LocalInput") as LocalFpsInput
	controls.set_suspended(true)
	await _check_sprint_and_slide()
	await _check_reload_from_sprint()
	await _check_jump_and_landing()
	await _check_prone()
	await _check_roll_reload()
	await _check_swim_reload()
	await _check_trigger_and_mantle()
	print("Gunplay reload: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_roll_reload() -> void:
	await _start_at()
	await _frames(95)
	_weapon.ammo.loaded = 2
	_weapon.ammo.reserve = 20
	_player.request_dodge_roll()
	await _frames(3)
	_weapon.request_reload()
	await _frames(3)
	_expect(_player.is_dodge_rolling() and _weapon.reload_remaining > 0.0, "Reload starts during an active roll")
	await _frames(100)
	_expect(_weapon.reload_remaining == 0.0 and _weapon.ammo.loaded == _weapon.config.capacity() and _weapon.ammo.loaded + _weapon.ammo.reserve == 22, "Roll reload completes exactly once")


func _check_swim_reload() -> void:
	var pool := current_scene.get_node("Zones/GunplayLab/WorldPhysics/DeepPool") as LabFluidVolume
	_player.set_move_intent(Vector2.ZERO, false, false)
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(pool.global_position.x - 3.0, pool.surface_height() - 2.3, pool.global_position.z)))
	_weapon.set_equipped(true)
	await _frames(120)
	_player.set_move_intent(Vector2.UP, false, false)
	await _frames(30)
	var normal := _player.horizontal_speed
	_weapon.ammo.stock(2, 20)
	_weapon.request_reload()
	await _frames(25)
	var slower := _player.horizontal_speed
	_expect(_player.swimming and _weapon.reload_remaining > 0.0 and normal > 1.0 and absf(slower - normal * _player.swim_reload_multiplier) < 0.15,
		"Swim reload starts and reduces speed %.2f -> %.2f m/s" % [normal, slower])
	_player.set_move_intent(Vector2.ZERO, false, false)
	await _frames(85)
	_expect(_weapon.reload_remaining == 0.0 and _weapon.ammo.loaded == _weapon.config.capacity() and _weapon.ammo.loaded + _weapon.ammo.reserve == 22, "Swim reload completes exactly once")


func _start_at(point := Vector3(-45, 0.05, 42)) -> void:
	_player.set_move_intent(Vector2.ZERO, false, false)
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, point))
	_weapon.set_equipped(true)
	_weapon.config.reload_time = 1.4
	_weapon.ammo.stock(2, 20)
	await _frames(12)
	_weapon.request_reload()


func _check_sprint_and_slide() -> void:
	await _start_at()
	_player.set_move_intent(Vector2.UP, false, false)
	await _frames(12)
	_expect(_player.get_movement_state() == FpsController.State.WALKING and _weapon.reload_progress() > 0.1,
		"Reload continues while walking")
	_player.set_move_intent(Vector2.UP, true, false)
	await _frames(28)
	var phase := _weapon.reload_progress()
	var presentation := _player.get_node("Presentation") as FpsPresentation
	presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	await _frames(3)
	_expect(_player.get_movement_state() == FpsController.State.SPRINTING and _weapon.reload_progress() > phase,
		"Reload stays on the same timeline through sprint and F2 view changes")
	_player.set_move_intent(Vector2.UP, true, true, true)
	await _frames(3)
	var before := _weapon.reload_remaining
	_weapon.request_reload()
	_expect(_player.get_movement_state() == FpsController.State.SLIDING and before > 0.0
		and _weapon.reload_remaining == before and _weapon.ammo.loaded == 2,
		"Sliding and another reload request preserve the timer and magazine")
	var capacity := _weapon.config.capacity()
	await _frames(53)
	_expect(_weapon.reload_remaining == 0.0 and _weapon.ammo.loaded == capacity
		and _weapon.ammo.reserve == 22 - capacity, "Sliding reload transfers ammunition exactly once")


func _check_reload_from_sprint() -> void:
	await _start_at()
	await _frames(95)
	_player.set_move_intent(Vector2.ZERO, false, false)
	await _frames(6)
	var capacity := _weapon.config.capacity()
	_weapon.ammo.loaded = capacity - 1
	_weapon.ammo.reserve = 20
	_player.set_move_intent(Vector2.UP, true, false)
	await _frames(16)
	_weapon.request_reload()
	await _frames(3)
	var phase := _weapon.reload_progress()
	_expect(_player.get_movement_state() == FpsController.State.SPRINTING and phase > 0.0,
		"A reload starts while the player is sprinting")
	await _frames(30)
	_expect(_weapon.reload_progress() > phase,
		"The sprint reload keeps its timeline while sprint is held")
	_player.set_move_intent(Vector2.ZERO, false, false)
	await _frames(60)
	_expect(_weapon.reload_remaining == 0.0 and _weapon.ammo.loaded == capacity
		and _weapon.ammo.reserve == 20 - 1,
		"The sprint reload completes and transfers ammunition once")


func _check_jump_and_landing() -> void:
	await _start_at()
	_weapon.aim_requested = true
	await _frames(3)
	_player.request_jump()
	await _frames(12)
	var phase := _weapon.reload_progress()
	_expect(_player.get_movement_state() == FpsController.State.AIRBORNE and phase > 0.0
		and _weapon.aim_requested and _weapon.handling.aim_fraction == 0.0,
		"Jump preserves reload and queues ADS")
	await _frames(48)
	_expect(_player.is_on_floor() and _weapon.reload_progress() > phase,
		"Landing preserves reload progress")
	_player.set_move_intent(Vector2.ZERO, false, true)
	await _frames(17)
	_expect(_player.get_movement_state() == FpsController.State.CROUCHED
		and _weapon.reload_remaining > 0.0, "Crouching preserves reload")
	await _frames(25)
	_expect(_weapon.reload_remaining == 0.0 and _weapon.handling.aim_fraction > 0.65,
		"Held ADS resumes after reload")


func _check_prone() -> void:
	await _start_at()
	_player.request_prone_toggle()
	await _frames(35)
	var phase := _weapon.reload_progress()
	_player.set_move_intent(Vector2.UP, false, false)
	await _frames(16)
	_expect(_player.get_movement_state() == FpsController.State.PRONE and _player.horizontal_speed > 0.7
		and _weapon.reload_progress() > phase and _weapon.ammo.loaded == 2,
		"Lowering and crawling preserve progress without transferring ammunition early")
	await _frames(45)
	var capacity := _weapon.config.capacity()
	_expect(_weapon.ammo.loaded == capacity and _weapon.ammo.reserve + capacity == 22,
		"Prone reload conserves total ammunition")


func _check_trigger_and_mantle() -> void:
	await _start_at()
	var shots := _weapon.shots
	_weapon.set_trigger(true)
	_weapon.set_trigger(false)
	await _frames(5)
	_expect(_weapon.reload_remaining == 0.0 and _weapon.shots == shots + 1
		and _weapon.ammo.loaded == 1 and _weapon.ammo.reserve == 20,
		"A deliberate shot interrupts reload only using already loaded ammunition")
	await _frames(20)
	await _start_at(Vector3(41.5, 0.05, 11.6))
	_player.set_move_intent(Vector2.UP, false, false)
	_player.request_jump()
	await _frames(6)
	_expect(_player.get_movement_state() == FpsController.State.MANTLING and _weapon.reload_remaining == 0.0
		and _weapon.ammo.loaded == 2 and _weapon.ammo.reserve == 20,
		"Mantling explicitly interrupts reload without transferring rounds")


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
