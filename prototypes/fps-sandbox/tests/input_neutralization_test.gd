extends SceneTree

## Held inputs never survive a focus loss (Alt+Tab), a pause or a scene change.

const MOVEMENT_LAB: String = "res://labs/movement_lab/movement_lab.tscn"

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(40.0).timeout.connect(func():
		push_error("Input neutralisation test timed out.")
		quit(1))
	await _check_focus_loss()
	await _check_scene_change()
	print("Input neutralisation: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _load_lab() -> FpsController:
	change_scene_to_file(MOVEMENT_LAB)
	await scene_changed
	for frame in 10:
		await physics_frame
	return current_scene.get_node("Player") as FpsController


func _press(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)


func _check_focus_loss() -> void:
	var player := await _load_lab()
	var input := player.get_node("LocalInput") as LocalFpsInput
	var weapon := player.get_node("GunplayWeapon") as GunplayWeapon
	# Compare real magazine counts: the lab's endless reserve would mask a shot.
	weapon.infinite_ammo = 0.0
	weapon.set_equipped(true)
	input.set_capture(true)
	_press(&"aim", true)
	_press(&"fire", true)
	_press(&"move_forward", true)
	for frame in 20:
		await physics_frame
	_expect(weapon.aim_requested and player.velocity.length() > 1.0, "Control: aim and movement are held")
	input.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var shots := weapon.ammo.loaded
	for frame in 20:
		await physics_frame
	_expect(not input.is_captured() and not weapon.aim_requested and not weapon._trigger_down,
		"Alt+Tab releases capture, aim and trigger")
	_expect(Vector2(player.velocity.x, player.velocity.z).length() < 0.5,
		"Alt+Tab stops the movement although the key was still down")
	_expect(weapon.ammo.loaded == shots, "No shot is fired after the focus loss")
	_press(&"aim", false)
	_press(&"fire", false)
	_press(&"move_forward", false)


func _check_scene_change() -> void:
	_press(&"sprint", true)
	_press(&"jump", true)
	var player := await _load_lab()
	var start := player.global_position
	for frame in 10:
		await physics_frame
	_expect(player.is_on_floor() and player.global_position.distance_to(start) < 0.05,
		"A jump pressed before a scene change is not replayed by the new avatar")
	_press(&"sprint", false)
	_press(&"jump", false)


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + label)
	else:
		print("PASS: ", label)
	return condition
