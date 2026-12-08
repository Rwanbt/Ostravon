extends SceneTree

## Action authorisation matrix: every weapon action in every play state, sent
## through the bindings, with the ammunition balance checked after each one.

const STATES: Array[StringName] = [&"idle", &"sprint", &"slide", &"air", &"prone", &"vault", &"holstered", &"paused"]
const ACTIONS: Array[StringName] = [&"fire", &"reload", &"melee", &"switch"]
## Expected permission per action, in STATES order.
const MATRIX := {
	&"fire": [true, true, true, true, true, false, false, false],
	&"reload": [true, true, false, false, false, false, false, false],
	&"melee": [true, true, true, true, true, false, true, false],
	&"switch": [true, true, true, true, true, false, true, false],
}
const OPEN_GROUND := Vector3(-46.0, 0.05, 41.0)
const VAULT_APPROACH := Vector3(-6.0, 0.05, -40.90)
const RESERVE := 48

var _failures: int = 0
var _checks: int = 0
var _player: FpsController
var _weapon: GunplayWeapon
var _input: LocalFpsInput


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(150.0).timeout.connect(func():
		push_error("Gunplay rules test timed out.")
		quit(1))
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, "user://__gunplay_rules.json")
	change_scene_to_file("res://labs/movement_lab/movement_lab.tscn")
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	_weapon = _player.get_node("GunplayWeapon") as GunplayWeapon
	# The permission matrix and the ammunition balance describe the finite
	# reserve; the lab's endless reserve is covered by gunplay_lab_test.
	_weapon.infinite_ammo = 0.0
	_input = _player.get_node("LocalInput") as LocalFpsInput
	await _frames(10)
	for action in ACTIONS:
		for index in STATES.size():
			await _check_cell(action, STATES[index], MATRIX[action][index])
	await _check_interrupted_reload()
	_check_capacity_change()
	print("Gunplay rules: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_cell(action: StringName, state: StringName, allowed: bool) -> void:
	await _enter(state)
	var reached := _state_reached(state)
	var total := _ammo_total()
	var shots := _weapon.shots
	var slot := _weapon.current_slot
	var strikes := _weapon.melee_cooldown
	match action:
		&"fire":
			_press(&"fire", true)
			_press(&"fire", false)
		&"reload":
			_press(&"reload", true)
			_press(&"reload", false)
		&"melee":
			_press(&"melee", true)
			_press(&"melee", false)
		&"switch":
			_press(&"weapon_slot_2", true)
			_press(&"weapon_slot_2", false)
	await _frames(2)
	var happened: bool
	match action:
		&"fire": happened = _weapon.shots > shots
		&"reload": happened = _weapon.reload_remaining > 0.0
		&"melee": happened = _weapon.melee_cooldown > strikes
		&"switch": happened = _weapon.current_slot != slot
	_expect(reached and happened == allowed, "%s while %s is %s%s" % [action, state,
		"allowed" if allowed else "refused", "" if reached else " (state not reached)"])
	var spent := (_weapon.shots - shots) if action == &"fire" else 0
	var balance := _ammo_total() + spent == total if action != &"switch" else _ammo_total_all() == _all_before
	_expect(balance, "%s while %s neither invents nor loses ammunition" % [action, state])
	_input.set_suspended(false)


var _all_before := 0


func _enter(state: StringName) -> void:
	_input.set_suspended(false)
	_input.set_capture(true)
	_input.set_suspended(true)
	_player.set_move_intent(Vector2.ZERO, false, false)
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, VAULT_APPROACH if state == &"vault" else OPEN_GROUND))
	_weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
	for slot in [GunplayWeapon.Slot.PISTOL, GunplayWeapon.Slot.SMG]:
		var config := _weapon.config_for(slot)
		_weapon.ammo_for(slot).stock(config.capacity() - 3, RESERVE)
	_weapon.melee_cooldown = 0.0
	await _frames(24)
	_all_before = _ammo_total_all()
	match state:
		&"sprint":
			_player.set_move_intent(Vector2.RIGHT, true, false)
			await _frames(35)
		&"slide":
			_player.set_move_intent(Vector2.RIGHT, true, false)
			await _frames(36)
			_player.set_move_intent(Vector2.RIGHT, true, true)
			await _frames(7)
			_player.set_move_intent(Vector2.RIGHT, true, false)
		&"air":
			_player.request_jump()
			await _frames(8)
		&"prone":
			_player.request_prone_toggle()
			await _frames(40)
		&"vault":
			_player.set_move_intent(Vector2.UP, false, false)
			_player.request_jump()
			await _frames(7)
		&"holstered":
			_weapon.set_equipped(false)
			await _frames(2)
		&"paused":
			_input.set_suspended(false)
			_input.set_capture(false)
			_input.set_suspended(true)
			await _frames(2)


func _check_interrupted_reload() -> void:
	await _enter(&"idle")
	var loaded := _weapon.ammo.loaded
	_weapon.request_reload()
	await _frames(10)
	_weapon.request_weapon(GunplayWeapon.Slot.SMG)
	await _frames(roundi(_weapon.config_for(GunplayWeapon.Slot.PISTOL).reload_time * 60.0) + 10)
	var pistol := _weapon.ammo_for(GunplayWeapon.Slot.PISTOL)
	_expect(pistol.loaded == loaded and pistol.reserve == RESERVE and _ammo_total_all() == _all_before,
		"A reload interrupted by a switch transfers nothing and loses nothing")
	_weapon.request_weapon(GunplayWeapon.Slot.PISTOL)
	await _frames(20)
	_weapon.request_reload()
	await _frames(roundi(_weapon.config.reload_time * 60.0) + 10)
	_expect(pistol.loaded == _weapon.config.capacity() and pistol.reserve == RESERVE - 3,
		"A completed reload moves exactly the missing rounds from the reserve")


func _check_capacity_change() -> void:
	var magazine := GunplayAmmunition.new()
	magazine.stock(30, 60)
	magazine.reconcile_capacity(20)
	_expect(magazine.loaded == 20 and magazine.reserve == 70, "Shrinking a magazine returns rounds to the reserve")
	magazine.reserve = 2
	magazine.loaded = 5
	magazine.refill(20)
	_expect(magazine.loaded == 7 and magazine.reserve == 0, "A refill never takes more than the reserve holds")


func _state_reached(state: StringName) -> bool:
	var current := _player.get_movement_state()
	match state:
		&"sprint": return current == FpsController.State.SPRINTING
		&"slide": return current == FpsController.State.SLIDING
		&"air": return current == FpsController.State.AIRBORNE
		&"prone": return current == FpsController.State.PRONE
		&"vault": return current == FpsController.State.VAULTING
		&"holstered": return not _weapon.equipped
		&"paused": return not _input.is_captured()
	return current == FpsController.State.IDLE


func _ammo_total() -> int:
	return _weapon.ammo.loaded + _weapon.ammo.reserve


func _ammo_total_all() -> int:
	var total := 0
	for slot in [GunplayWeapon.Slot.PISTOL, GunplayWeapon.Slot.SMG]:
		total += _weapon.ammo_for(slot).loaded + _weapon.ammo_for(slot).reserve
	return total


func _press(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + label)
	else:
		print("PASS: ", label)
	return condition
