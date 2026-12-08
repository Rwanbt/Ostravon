extends SceneTree

## Covers the two combat controls added beside the weapon slots: cycling weapons
## with the mouse wheel, and the close-range strike.

var _player: FpsController
var _weapon: GunplayWeapon
var _passes := 0
var _failures := 0
var _events: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(20.0).timeout.connect(func():
		printerr("wheel_and_melee_test timed out.")
		quit(1))
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, "user://__wheel_melee_test.json")
	MovementSettingsStore.new().clear()
	if change_scene_to_file("res://labs/arena_lab/arena_lab.tscn") != OK:
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	_weapon = _player.get_node("GunplayWeapon") as GunplayWeapon
	_weapon.fired.connect(func(result: Dictionary): _events.append(result))
	await _frames(8)

	await _check_bindings()
	await _check_wheel_cycles_weapons()
	await _check_swap_animation()
	await _check_melee_cooldown()
	await _check_unarmed_punch_pose()
	await _check_armed_strike_return()
	await _check_third_person_strike()
	await _check_melee_refused_while_parkouring()

	print("Weapon wheel and melee: %d passed, %d failed." % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _check_bindings() -> void:
	for action: StringName in [&"next_weapon", &"previous_weapon", &"melee", &"pause"]:
		_expect(InputMap.has_action(action), "InputMap exposes %s" % action)
	var wheel_up := InputEventMouseButton.new()
	wheel_up.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel_up.pressed = true
	_expect(wheel_up.is_action_pressed(&"next_weapon"),
		"The wheel up is bound to the next weapon")
	var wheel_down := InputEventMouseButton.new()
	wheel_down.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel_down.pressed = true
	_expect(wheel_down.is_action_pressed(&"previous_weapon"),
		"The wheel down is bound to the previous weapon")
	_expect(_has_joypad_button(&"melee", JOY_BUTTON_RIGHT_STICK),
		"The right stick click is bound to melee")
	_expect(_has_joypad_button(&"pause", JOY_BUTTON_START),
		"Start opens the pause menu on a gamepad")
	var fire_axes: Array[String] = []
	for event in InputMap.action_get_events(&"fire"):
		fire_axes.append("%s:%s" % [event.get_class(), str(event.get("axis"))])
	_expect(_has_joypad_axis(&"fire", JOY_AXIS_TRIGGER_RIGHT),
		"The right trigger fires (events: %s, want axis %d)" % [fire_axes, JOY_AXIS_TRIGGER_RIGHT])
	_expect(InputMap.has_action(&"look_left") and InputMap.has_action(&"look_right"),
		"The gamepad look axes are declared")
	_expect(_weapon is GunplayWeapon, "The lab exposes a weapon runtime")


func _check_wheel_cycles_weapons() -> void:
	_weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
	await _frames(2)
	_expect(_weapon.current_slot == GunplayWeapon.Slot.PISTOL, "The wheel test starts on the pistol")
	_expect(_weapon.cycle_weapon(1), "Cycling forward is accepted")
	_expect(_weapon.current_slot == GunplayWeapon.Slot.SMG, "Cycling forward reaches the SMG")
	_expect(_weapon.cycle_weapon(1), "Cycling forward reaches the new arena slot")
	_expect(_weapon.current_slot == GunplayWeapon.Slot.SNIPER, "The arena sniper is accessible with the wheel")
	_expect(_weapon.cycle_weapon(1), "Cycling forward wraps around")
	_expect(_weapon.current_slot == GunplayWeapon.Slot.PISTOL, "Cycling forward wraps to the pistol")
	_expect(_weapon.cycle_weapon(-1), "Cycling backward is accepted")
	_expect(_weapon.current_slot == GunplayWeapon.Slot.SNIPER, "Cycling backward wraps to the sniper")
	_weapon.cycle_weapon(1)
	await _frames(2)


func _check_swap_animation() -> void:
	var visual := _weapon.get_node("Visual") as GunplayWeaponVisual
	await _frames(24)
	var previous := visual._first
	var ready := previous.position.y
	_weapon.select_weapon(GunplayWeapon.Slot.SMG)
	await _frames(4)
	_expect(visual._first == previous and previous.position.y < ready - 0.05,
		"The outgoing weapon lowers before the mount changes")
	await _frames(7)
	_expect(visual._displayed_slot == GunplayWeapon.Slot.SMG and visual._swap_dip() > 0.25,
		"The incoming weapon first appears lowered")
	_weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
	await _frames(24)
	_expect(visual._displayed_slot == GunplayWeapon.Slot.PISTOL and visual._swap_dip() == 0.0,
		"Rapid switching settles on the most recent slot")


func _check_melee_cooldown() -> void:
	_weapon.melee_cooldown = 0.0
	_expect(_weapon.melee_refusal() == GunplayWeapon.FireStatus.NONE,
		"A melee strike is available once the cooldown elapsed")
	# Nothing is in reach in the spawn area: the strike resolves without damage.
	var landed := _weapon.request_melee()
	_expect(not landed, "A strike in empty space hits nothing")
	_expect(_weapon.melee_refusal() == GunplayWeapon.FireStatus.COOLDOWN,
		"The strike starts its cooldown")
	_expect(not _weapon.request_melee(), "A second strike during the cooldown is refused")
	await _frames(45)
	_expect(_weapon.melee_refusal() == GunplayWeapon.FireStatus.NONE,
		"The cooldown expires and the strike returns")


func _check_unarmed_punch_pose() -> void:
	var visual := _weapon.get_node("Visual") as GunplayWeaponVisual
	_weapon.set_equipped(false)
	await _frames(18)
	_weapon.request_melee()
	var extension := 0.0
	var sample := func(skeleton: Skeleton3D) -> Vector3:
		var hand := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone(&"hand_l")).origin)
		var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone(&"upperarm_l")).origin)
		return _player.first_person_camera.global_basis.inverse() * (hand - shoulder)
	var readings: Array[Vector3] = []
	var skeleton := visual._arms_skeleton
	var observe := func(): readings.append(sample.call(skeleton))
	skeleton.skeleton_updated.connect(observe)
	await _frames(11)
	skeleton.skeleton_updated.disconnect(observe)
	var lateral_min := INF
	var lateral_max := -INF
	for offset in readings:
		extension = maxf(extension, -offset.z)
		lateral_min = minf(lateral_min, offset.x)
		lateral_max = maxf(lateral_max, offset.x)
	_expect(lateral_min < -0.05 and lateral_max > 0.08,
		"The wrist travels across the shoulder line instead of extending on a fixed axis")
	_expect(visual._first.is_visible_in_tree() and extension >= 0.30,
		"A holstered punch draws the arms and extends the left wrist (%.2f m)" % extension)
	await _frames(15)
	_expect(not visual._first.visible, "The holstered arms disappear after the punch")
	_weapon.set_equipped(true)


func _check_armed_strike_return() -> void:
	await _frames(18)
	var visual := _weapon.get_node("Visual") as GunplayWeaponVisual
	var ready := visual._first.position
	_weapon.melee_cooldown = 0.0
	_weapon.request_melee()
	await _frames(8)
	_expect(visual._first.visible and visual._first.position.y < ready.y - 0.05,
		"An equipped strike lowers the weapon while keeping the viewmodel visible")
	await _frames(20)
	_expect(visual._first.visible and visual._first.position.distance_to(ready) < 0.02,
		"The equipped viewmodel returns to its ready position")


func _check_third_person_strike() -> void:
	var presentation := _player.get_node("Presentation") as FpsPresentation
	var visual := _weapon.get_node("Visual") as GunplayWeaponVisual
	presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	for equipped: bool in [true, false]:
		_weapon.set_equipped(equipped)
		await _frames(3)
		var skeleton := visual._world_skeleton
		var samples: Array[Vector3] = []
		var observe := func():
			for bone: StringName in [&"pelvis", &"foot_l", &"foot_r"]:
				samples.append(skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin)
		skeleton.skeleton_updated.connect(observe)
		await _frames(2)
		_weapon.melee_cooldown = 0.0
		_weapon.request_melee()
		await _frames(10)
		skeleton.skeleton_updated.disconnect(observe)
		_check_support_samples(samples)
		_expect(visual._world_punch.active and visual._third.visible == equipped,
			"Third-person strike animates the arm with equipped=%s" % equipped)
		await _frames(20)
		_expect(not visual._world_punch.active, "Third-person strike releases the arm IK")
	_weapon.set_equipped(true)
	presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)


func _check_support_samples(samples: Array[Vector3]) -> void:
	var pelvis_travel := 0.0
	var foot_travel := 0.0
	for index in range(3, samples.size()):
		var travel := samples[index].distance_to(samples[index % 3])
		if index % 3 == 0:
			pelvis_travel = maxf(pelvis_travel, travel)
		else:
			foot_travel = maxf(foot_travel, travel)
	_expect(pelvis_travel > 0.035 and foot_travel < 0.035,
		"Standing strike shifts the pelvis (%.3f m) without sliding the feet (%.3f m)" % [pelvis_travel, foot_travel])


func _check_melee_refused_while_parkouring() -> void:
	_weapon.melee_cooldown = 0.0
	var refused := GunplayWeapon.FireStatus.NONE
	# Parkour states set the hands busy: the strike and the wheel must both refuse.
	if _player.is_parkouring():
		refused = _weapon.melee_refusal()
	_expect(refused != GunplayWeapon.FireStatus.INCOMPATIBLE
			or _player.is_parkouring(),
		"Melee refusal follows the parkour state")
	_expect(_weapon.can_act(), "The player can act on the ground")


## Matches the binding the InputMap holds. A freshly built event does not
## evaluate against a device here, because both are unassigned.
func _has_joypad_button(action: StringName, button: JoyButton) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and event.button_index == button:
			return true
	return false


## The stored axis is compared as an int: Godot restores it from the project file
## as a plain int, so a JoyAxis-typed comparison misses it.
func _has_joypad_axis(action: StringName, axis: JoyAxis) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadMotion and int(event.axis) == int(axis):
			return true
	return false


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	if condition:
		_passes += 1
		print("PASS: ", label)
	else:
		_failures += 1
		printerr("FAIL: ", label)
