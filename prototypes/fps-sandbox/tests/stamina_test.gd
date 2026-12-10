extends SceneTree

## Headless contract suite for the endurance budget: what the sprint, the roll,
## the slide entry and the jump cost, how the bar recovers, what an exhausted bar
## refuses, the HUD gauge that reads it, and the replicated state the server and
## the client replay from.

const LAB_SCENE: String = "res://labs/movement_lab/movement_lab.tscn"
const PLAYER_SCENE: String = "res://player/fps_player.tscn"
const SETTINGS_PATH: String = "user://__stamina_test.json"
const FLAT_SPAWN := Vector3(-30.0, 0.05, -25.0)
const INPUT_ACTIONS: Array[StringName] = [&"dodge_roll", &"crouch", &"sprint", &"jump",
	&"move_forward", &"move_backward", &"move_left", &"move_right"]
## One physics tick at the suite's fixed rate.
const TICK: float = 1.0 / 60.0

var _player: FpsController
var _hud: PlayerHud
var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(90.0).timeout.connect(_on_timeout)
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, SETTINGS_PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	InputBindings.restore_defaults()
	if change_scene_to_file(LAB_SCENE) != OK:
		printerr("FAIL: Movement Lab loads")
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	if _player == null:
		printerr("FAIL: Movement Lab instantiates the FPS player")
		quit(1)
		return
	_hud = _find_hud(current_scene)
	await _spawn(FLAT_SPAWN)

	_check_contract()
	_check_equipment_capacity()
	await _check_sprint_drain()
	await _check_jump_cost()
	await _check_slide_cost()
	await _check_roll_cost()
	await _check_exhaustion_refuses()
	await _check_recovery()
	await _check_hud()
	await _check_network_motion()

	print("Stamina: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check_contract() -> void:
	_expect(_player.stamina_enabled, "The Movement Lab body carries the endurance budget")
	_expect(_player.stamina.enabled, "The budget is active on the controller")
	_expect(is_equal_approx(StaminaMeter.MAXIMUM, 100.0),
		"The full bar is 100 points (%.0f)" % StaminaMeter.MAXIMUM)
	_expect(is_equal_approx(_player.stamina.value, _player.stamina.capacity()) and not _player.stamina.is_exhausted(),
		"A fresh body starts with a full bar")
	_expect(is_equal_approx(_player.stamina.ratio(), 1.0), "A full bar reads as a full gauge")
	_expect(StaminaMeter.ROLL_COST > StaminaMeter.SLIDE_COST
		and StaminaMeter.SLIDE_COST > StaminaMeter.JUMP_COST,
		"The roll is the most expensive move, then the slide, then the jump")
	_expect(StaminaMeter.SPRINT_DRAIN * 5.0 < StaminaMeter.MAXIMUM,
		"A full bar sustains more than five seconds of sprint")
	var packed := load(PLAYER_SCENE) as PackedScene
	var standalone := packed.instantiate() as FpsController
	root.add_child(standalone)
	_expect(standalone.stamina.enabled,
		"The player scene carries the budget without a scene-owned opt-in")
	standalone.free()


func _check_equipment_capacity() -> void:
	var weapon := _player.get_node("GunplayWeapon") as GunplayWeapon
	weapon.set_equipped(true)
	_player.stamina.refill()
	_player.stamina.spend(60.0)
	weapon.set_equipped(false)
	_expect(is_equal_approx(_player.stamina.capacity(), 200.0) and is_equal_approx(_player.stamina.value, 80.0),
		"Holster doubles capacity without regenerating the remaining percentage")
	_player.stamina.spend(20.0)
	weapon.set_equipped(true)
	_expect(is_equal_approx(_player.stamina.capacity(), 100.0) and is_equal_approx(_player.stamina.value, 30.0),
		"Drawing restores armed capacity while retaining the spent percentage")
	for iteration in 10:
		weapon.set_equipped(false)
		weapon.set_equipped(true)
	_expect(is_equal_approx(_player.stamina.value, 30.0), "Repeated switching cannot refill stamina")
	_player.stamina.drain(30.0)
	weapon.set_equipped(false)
	_expect(_player.stamina.is_exhausted() and is_zero_approx(_player.stamina.value), "Holster cannot bypass exhaustion")
	var snapshot := _player.stamina.capture()
	weapon.set_equipped(true)
	_player.stamina.restore(snapshot)
	_expect(is_equal_approx(_player.stamina.capacity(), 200.0) and _player.stamina.is_exhausted(), "Snapshot restores equipment capacity and exhaustion")
	_player.stamina.set_armed(true)
	_player.stamina.refill()


## Sprinting is the only continuous spend: the bar drains while the body runs and
## the state reports the sprint the speed actually allows.
func _check_sprint_drain() -> void:
	await _spawn(FLAT_SPAWN)
	var before := _player.stamina.value
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await _frames(60)
	var drained := before - _player.stamina.value
	_expect(_player.get_movement_state() == FpsController.State.SPRINTING,
		"A sprint the budget allows is reported as SPRINTING")
	_expect(absf(drained - StaminaMeter.SPRINT_DRAIN) < 2.5,
		"One second of sprint drains the sprint rate (%.2f points)" % drained)
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await _frames(2)
	var resting := _player.stamina.value
	await _frames(30)
	_expect(_player.stamina.value <= resting + 0.01,
		"The recovery waits for its quiet delay before refilling")
	await _frames(45)
	_expect(_player.stamina.value > resting,
		"The bar recovers once the delay elapsed (%.2f)" % _player.stamina.value)


func _check_jump_cost() -> void:
	await _spawn(FLAT_SPAWN)
	var before := _player.stamina.value
	_player.request_jump()
	await _frames(2)
	_expect(not _player.is_on_floor(), "The paid jump leaves the floor")
	_expect(absf(before - _player.stamina.value - StaminaMeter.JUMP_COST) < 0.6,
		"A jump costs its own price (%.2f points)" % (before - _player.stamina.value))
	await _frames(75)


func _check_slide_cost() -> void:
	await _spawn(FLAT_SPAWN)
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await _frames(30)
	var before := _player.stamina.value
	Input.action_press(&"crouch")
	await _frames(2)
	_expect(_player.get_posture() == FpsController.Posture.SLIDING,
		"The sprint slide starts while the budget allows it")
	var spent := before - _player.stamina.value
	_expect(spent >= StaminaMeter.SLIDE_COST - 0.6,
		"A slide entry costs its own price plus the running drain (%.2f points)" % spent)
	Input.action_release(&"crouch")
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await _frames(90)


func _check_roll_cost() -> void:
	await _spawn(FLAT_SPAWN)
	var before := _player.stamina.value
	_player.request_dodge_roll()
	await _frames(2)
	_expect(_player.is_dodge_rolling(), "The roll starts while the budget allows it")
	_expect(absf(before - _player.stamina.value - StaminaMeter.ROLL_COST) < 0.6,
		"A roll costs its own price (%.2f points)" % (before - _player.stamina.value))
	await _wait_roll_end()


## An empty bar locks the four abilities until enough has recovered, and the
## refusal is the movement's own: no free jump, no free sprint.
func _check_exhaustion_refuses() -> void:
	await _spawn(FLAT_SPAWN)
	_player.stamina.value = 1.0
	_player.stamina.drain(1.0)
	_expect(_player.stamina.is_exhausted() and is_zero_approx(_player.stamina.ratio()),
		"Draining the last point marks the bar exhausted")
	_player.request_jump()
	await _frames(2)
	_expect(_player.is_on_floor() and is_zero_approx(_player.velocity.y),
		"An exhausted body refuses the jump")
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await _frames(30)
	_expect(_player.get_movement_state() != FpsController.State.SPRINTING,
		"An exhausted body walks instead of sprinting")
	_expect(_player.horizontal_speed <= _player.walk_speed + 0.4,
		"The refused sprint keeps the walk speed (%.2f m/s)" % _player.horizontal_speed)
	_expect(not _player.can_dodge_roll(), "An exhausted body cannot roll")
	_player.request_dodge_roll()
	await _frames(2)
	_expect(not _player.is_dodge_rolling(), "The roll request is refused")
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await _frames(2)


func _check_recovery() -> void:
	var waited := 0
	while _player.stamina.is_exhausted() and waited < 240:
		await physics_frame
		waited += 1
	_expect(waited < 240 and not _player.stamina.is_exhausted(),
		"The bar leaves the exhausted state after %.1f s" % (waited * TICK))
	_expect(_player.stamina.value >= StaminaMeter.EXHAUSTED_THRESHOLD - 0.01,
		"The exhausted state clears at the recovery threshold (%.1f points)" % _player.stamina.value)
	_expect(_player.can_dodge_roll(), "The recovered body may roll again")


func _check_hud() -> void:
	_expect(_hud != null, "The Movement Lab hosts a player HUD")
	if _hud == null:
		return
	_expect(_hud.player == _player, "The HUD gauge reads the local movement body")
	await _frames(3)
	# The gauge follows the body on its next idle frame, so it may trail the
	# recovery that continues between two frames by one tick's worth of points.
	_expect(_hud._stamina.visible
		and absf(_hud._stamina.value - _player.stamina.ratio()) < 0.02,
		"The gauge shows the endurance ratio (%.2f)" % _hud._stamina.value)
	_expect(_hud._stamina_label.text == "%d %%" % roundi(_player.stamina.ratio() * 100.0),
		"The gauge is labelled in the player's language")
	_player.stamina.value = 0.0
	_player.stamina.drain(0.5)
	await _frames(3)
	_expect(_hud._stamina_label.text.ends_with(" · ÉPUISÉE"),
		"The gauge names the exhausted state")
	_player.stamina.refill()
	await _frames(3)
	_expect(_hud._stamina_label.text == "100 %" and is_equal_approx(_hud._stamina.value, 1.0),
		"A refilled bar restores the gauge")
	_player.stamina_enabled = false
	await _frames(3)
	_expect(not _hud._stamina.visible and not _hud._stamina_label.visible,
		"A body without a budget hides the gauge")
	_player.stamina_enabled = true
	await _frames(3)
	_expect(_hud._stamina.visible, "Re-enabling the budget shows the gauge again")


## Last: the restored budget hands the body into replay-driven floor detection,
## which no local movement check may run after.
func _check_network_motion() -> void:
	await _spawn(FLAT_SPAWN)
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await _frames(40)
	var snapshot := _player.capture_network_motion()
	var state: Array = snapshot[FpsController.MotionField.STAMINA]
	_expect(state.size() == 4, "The motion snapshot carries the budget state")
	_expect(absf(float(state[0]) - _player.stamina.value) < 0.001,
		"The snapshot carries the endurance value (%.2f)" % float(state[0]))
	_expect(float(state[0]) < _player.stamina.capacity(),
		"The snapshot carries a budget the sprint already spent")
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await _frames(30)
	_player.restore_network_motion(snapshot)
	var restored: Array = _player.capture_network_motion()[FpsController.MotionField.STAMINA]
	_expect(absf(float(restored[0]) - float(state[0])) < 0.001,
		"Restoring the snapshot restores the budget")
	_expect(bool(restored[2]) == bool(state[2]),
		"Restoring the snapshot restores the exhausted flag")


func _find_hud(node: Node) -> PlayerHud:
	var hud := node as PlayerHud
	if hud != null and not hud.preview_mode:
		return hud
	for child in node.get_children():
		var found := _find_hud(child)
		if found != null:
			return found
	return null


func _spawn(position: Vector3) -> void:
	_release_all()
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, position))
	await _frames(10)
	for frame in range(180):
		if _player.is_on_floor() and not _player.stamina.is_exhausted():
			return
		await physics_frame


func _wait_roll_end() -> void:
	var ticks := 0
	while _player.is_dodge_rolling() and ticks < 120:
		await physics_frame
		ticks += 1


func _release_all() -> void:
	for action: StringName in INPUT_ACTIONS:
		if InputMap.has_action(action):
			Input.action_release(action)


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: ", label)
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _on_timeout() -> void:
	printerr("FAIL: Stamina suite exceeded its time limit.")
	quit(1)
