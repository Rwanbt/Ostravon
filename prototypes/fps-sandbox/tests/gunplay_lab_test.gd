extends SceneTree

const SETTINGS_PATH: String = "user://__gunplay_lab_test.json"
var _player: FpsController
var _weapon: GunplayWeapon
var _lab: Node3D
var _checks: int = 0
var _failed: int = 0


class Target extends Node3D:
	var health := 100.0

	func receive_hit(damage: float) -> Dictionary:
		health -= damage
		return {"damage": damage, "health": health, "killed": health <= 0.0,
			"target": get_instance_id()}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(55.0).timeout.connect(func(): quit(1))
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, SETTINGS_PATH)
	var store := MovementSettingsStore.new()
	store.clear()
	if change_scene_to_file("res://labs/movement_lab/movement_lab.tscn") != OK:
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	_weapon = _player.get_node("GunplayWeapon") as GunplayWeapon
	_weapon.spread_random.seed = 472
	_lab = current_scene.get_node("Zones/GunplayLab") as Node3D
	var firing_line := _lab.get_node("FiringLine") as Marker3D
	_player.set_spawn_transform(firing_line.global_transform)
	await _frames(18)

	_expect(_weapon.infinite_ammo >= 0.5, "The combined lab starts with an endless reserve")
	await _check_lab_default_switch()

	_check_import()
	_check_curve()
	await _check_live_input()
	await _check_ammunition()
	await _check_infinite_ammo_toggle()
	await _check_range_and_cover()
	await _check_shot_obstruction_query()
	await _check_dummies()
	_check_settings(store)
	await _check_immersion(store)
	await _check_sights_and_grips()
	await _check_third_person_aim_alignment()
	await _check_fp_shoulder_presentation()
	await _check_trigger_buffer()
	_check_calibration_panel(store)
	await _check_dynamic_postures()
	await _check_dispersion()
	_check_motion_panel(store)
	await _check_dynamic_reticle()
	await _check_third_person_low_poses()
	store.clear()
	print("Gunplay Lab: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(0 if _failed == 0 else 1)


## The scene arms the endless reserve before the F1 switch is built, so the
## switch has to read the weapon when it opens. The mechanics checks below run
## with a finite reserve, which is the case the tuning was written for.
func _check_lab_default_switch() -> void:
	var panel := current_scene.get_node("FpsSettingsPanel") as FpsSettingsPanel
	panel.toggle()
	await _frames(2)
	var toggle := panel.find_child("InfiniteAmmoToggle", true, false) as CheckButton
	_expect(toggle != null and toggle.button_pressed,
		"F1 shows the lab's endless reserve as enabled")
	panel.toggle()
	_weapon.infinite_ammo = 0.0


func _check_import() -> void:
	for action: StringName in [&"weapon_slot_1", &"holster_weapon", &"fire", &"aim", &"reload"]:
		_expect(InputMap.has_action(action) and not InputMap.action_get_events(action).is_empty(),
			"InputMap includes %s" % action)
	var mount := _player.first_person_camera.get_node("PistolMount") as Node3D
	var model := mount.get_node("pistol")
	var rear := mount.get_node("RearSight") as Marker3D
	var front := mount.get_node("FrontSight") as Marker3D
	_expect(_pistol_barrel(mount).dot(rear.global_position.direction_to(front.global_position)) > 0.999,
		"The imported barrel and the sight markers point along the same forward axis")
	var animation := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_expect(animation.has_animation(&"PistolArmature|Fire")
		and animation.has_animation(&"PistolArmature|Reload")
		and animation.has_animation(&"PistolArmature|Slide"), "All three FBX clips are available")
	var tree := _player.get_node("CharacterVisual/AnimationTree") as AnimationTree
	_expect((tree.tree_root as AnimationNodeBlendTree).has_node(&"PistolUpperBody"),
		"The handgun pose is layered above locomotion")


func _check_live_input() -> void:
	var local := _player.get_node("LocalInput") as LocalFpsInput
	local.set_capture(true)
	_input_key(KEY_1)
	await _frames(3)
	_expect(_weapon.equipped, "The equip binding activates the loaded pistol")
	var aim := InputEventMouseButton.new()
	aim.button_index = MOUSE_BUTTON_RIGHT
	aim.pressed = true
	Input.parse_input_event(aim)
	await _frames(40)
	_expect(_weapon.aim_requested and _player.first_person_camera.fov < 65.0,
		"The aim binding transitions the live camera into ADS")
	aim.pressed = false
	Input.parse_input_event(aim)
	await _frames(20)
	_input_key(KEY_0)
	await _frames(2)
	_expect(not _weapon.equipped and not _weapon.aim_requested, "The holster binding clears aim")
	await _check_sniper_and_hud()


func _check_sniper_and_hud() -> void:
	_input_key(KEY_2)
	await _frames(3)
	_expect(_weapon.equipped and _weapon.current_slot == GunplayWeapon.Slot.SMG,
		"Slot 2 still equips the SMG in the combined lab")
	_input_key(KEY_3)
	await _frames(3)
	_expect(_weapon.equipped and _weapon.current_slot == GunplayWeapon.Slot.SNIPER,
		"Slot 3 equips the sniper at the Gunplay Lab firing line")
	var player_huds: Array[PlayerHud] = []
	for child in current_scene.get_children():
		if child is PlayerHud:
			player_huds.append(child)
	_expect(player_huds.size() == 1 and player_huds[0].weapon == _weapon,
		"The combined lab has one player HUD bound to the equipped weapon")
	if player_huds.size() == 1:
		var hud := player_huds[0]
		_expect(hud._weapon_name.text == _weapon.config.display_name
			and hud._ammo.visible and hud._ammo.text == _weapon.ammo_status(),
			"The player HUD shows the sniper name and current ammunition")
	_input_key(KEY_1)
	await _frames(3)
	_input_key(KEY_0)
	await _frames(3)


func _input_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)


func _pistol_barrel(mount: Node3D) -> Vector3:
	# Measure the imported geometry's front axis, not the independently placed sight markers.
	var model := mount.get_node("pistol")
	var rig := model.find_child("Skeleton3D", true, false) as Skeleton3D
	var slide := rig.to_global(rig.get_bone_global_pose(rig.find_bone(&"Slide")).origin)
	var barrel_end := rig.to_global(rig.get_bone_global_pose(rig.find_bone(&"Slide_end")).origin)
	return slide.direction_to(barrel_end)


func _check_curve() -> void:
	var cfg := _weapon.config
	_expect(is_equal_approx(cfg.damage_at(5.0, &"torso"), 25.0)
		and is_equal_approx(cfg.damage_at(15.0, &"head"), 50.0),
		"Near damage distinguishes torso and head")
	_expect(is_equal_approx(cfg.damage_at(32.5, &"torso"), 18.75)
		and is_equal_approx(cfg.damage_at(50.0, &"torso"), 12.5)
		and is_equal_approx(cfg.damage_at(65.0, &"torso"), 12.5), "Falloff is continuous with a 50 m floor")
	_expect(is_equal_approx(cfg.damage_at(10.0, &"abdomen"), 22.5)
		and is_equal_approx(cfg.damage_at(10.0, &"arm"), 18.75)
		and is_equal_approx(cfg.damage_at(10.0, &"leg"), 18.75), "Abdomen, arms and legs use their own settings")


func _check_ammunition() -> void:
	var clip := _weapon.ammo.loaded
	await _tap()
	_expect(_weapon.shots == 0, "A holstered weapon cannot fire")
	_weapon.set_equipped(true)
	# The equip is a draw: the trigger stays locked until the weapon is up.
	var drawing := 0
	while _weapon.is_drawing() and drawing < 120:
		await physics_frame
		drawing += 1
	_weapon.set_trigger(true)
	await _frames(35)
	_weapon.set_trigger(true)
	await _frames(16)
	_expect(_weapon.shots == 1 and _weapon.ammo.loaded == clip - 1, "Holding a semi-auto trigger consumes one round")
	_weapon.set_trigger(false)
	await _tap()
	_expect(_weapon.shots == 2, "A fresh press fires again")
	await _tap()
	_expect(_weapon.shots == 2, "The fire-rate cap blocks an immediate second press")
	await _frames(16)
	_weapon.ammo.loaded = 0
	await _tap()
	_expect(_weapon.shots == 2, "An empty magazine cannot fire")
	var old_reserve := _weapon.ammo.reserve
	_weapon.request_reload()
	await _frames(15)
	_expect(_weapon.ammo.loaded == 0 and _weapon.reload_remaining > 0.0, "Reload applies ammunition at completion")
	await _tap()
	_expect(_weapon.shots == 2, "Firing is blocked during reload")
	await _frames(65)
	_expect(_weapon.ammo.loaded == clip and _weapon.ammo.reserve == old_reserve - clip,
		"Reload transfers ammunition from the reserve")
	_weapon.infinite_ammo = 1.0
	var infinite_reserve := _weapon.ammo.reserve
	await _tap()
	_expect(_weapon.shots == 3 and _weapon.ammo.loaded == clip - 1,
		"Infinite ammunition still empties the magazine")
	await _frames(16)
	_weapon.ammo.loaded = 0
	await _tap()
	_expect(_weapon.shots == 3, "Infinite ammunition still refuses an empty magazine")
	_weapon.request_reload()
	await _frames(15)
	_expect(_weapon.ammo.loaded == 0 and _weapon.reload_remaining > 0.0,
		"Infinite ammunition still runs the reload timer")
	await _frames(65)
	_expect(_weapon.ammo.loaded == clip and _weapon.ammo.reserve == infinite_reserve,
		"Infinite ammunition refills the magazine without touching the reserve")
	_expect(_weapon.ammo_status() == "%d / ∞" % clip,
		"Infinite ammunition reports an endless reserve")
	_weapon.infinite_ammo = 0.0
	_weapon.ammo.loaded = 2
	await _frames(14)
	_weapon.request_reload()
	_weapon.set_equipped(false)
	await _frames(80)
	_expect(_weapon.ammo.loaded == 2, "Holstering cancels a pending reload")
	_weapon.set_equipped(true)
	_player.request_prone_toggle()
	await _frames(8)
	var shots := _weapon.shots
	await _tap()
	_expect(_weapon.shots == shots and not _weapon.can_act(), "Lowering to prone still occupies both hands")
	_player.respawn()
	await _frames(16)


func _check_infinite_ammo_toggle() -> void:
	var panel := current_scene.get_node_or_null("FpsSettingsPanel") as FpsSettingsPanel
	var toggle: CheckButton = null
	if panel != null:
		# Opening the panel re-reads the weapon, which the mechanics checks left
		# on a finite reserve.
		panel.toggle()
		await _frames(2)
		toggle = panel.find_child("InfiniteAmmoToggle", true, false) as CheckButton
	_expect(toggle != null, "F1 exposes the infinite ammunition toggle")
	if toggle == null:
		return
	_expect(not toggle.button_pressed, "The switch follows the weapon's current state")
	toggle.button_pressed = true
	_expect(_weapon.infinite_ammo >= 0.5 and _weapon.ammo_status().ends_with("∞"),
		"The toggle arms infinite ammunition and the HUD shows the endless reserve")
	toggle.button_pressed = false
	_expect(_weapon.infinite_ammo < 0.5 and _weapon.ammo_status().contains("/"),
		"The toggle disarms infinite ammunition")
	panel.toggle()


func _check_range_and_cover() -> void:
	_weapon.reset_statistics()
	var plate := _lab.get_node("Targets/Plate5") as Node3D
	await _tap()
	_expect(_weapon.hits == 1 and _weapon.last_impact.get("zone") == &"plate"
		and absf(float(_weapon.last_impact.get("distance", 0.0)) - 4.3) < 0.5,
		"Real player shot hits the near plate once with measured distance")
	_lab.reset_targets()
	await _frames(2)
	var origin := _player.first_person_camera.global_position
	var bearing := origin.direction_to(plate.global_position)
	var blocker := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	# Only the hip muzzle is blocked. The camera's centre ray can still see the plate.
	box.size = Vector3(0.35, 0.35, 0.16)
	shape.shape = box
	blocker.position = origin + bearing * 1.4 + Vector3(0, -0.13, -0.12)
	blocker.add_child(shape)
	current_scene.add_child(blocker)
	await _frames(3)
	var space := _player.get_world_3d().direct_space_state
	var resolver := _weapon.resolver
	var clear := resolver.resolve(space, origin, bearing, origin, _player.get_rid(), _weapon.config)
	var blocked := resolver.resolve(space, origin, bearing, origin + Vector3(-0.45, -0.21, -0.24),
		_player.get_rid(), _weapon.config)
	_expect(clear.has("damage") and blocked.get("blocked", false),
		"Cover blocks the muzzle even when the reticle sees the target")
	blocker.queue_free()
	await _frames(3)
	_weapon.config.weapon_range = 3.0
	var short := resolver.resolve(space, origin, bearing, origin, _player.get_rid(), _weapon.config)
	_expect(not short.has("damage"), "Target beyond configured range is out of reach")
	_weapon.config.weapon_range = 80.0


## The centered reticle's cover indicator asks for the obstruction of the eye ->
## logical-muzzle segment, not for whatever the aim ray ends on. It is the same
## near-cover rule _fire uses, so it must follow the muzzle side and stay quiet
## when nothing crosses that segment.
func _check_shot_obstruction_query() -> void:
	var line := _lab.get_node("FiringLine") as Marker3D
	_player.set_spawn_transform(line.global_transform)
	_weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
	_weapon.aim_requested = false
	await _frames(24)
	_expect(not _weapon.shot_obstructed(), "The open range reports no near cover")
	var camera := _player.first_person_camera
	var forward := -camera.global_basis.z
	var right := _player.global_basis.x * _weapon.aim_shoulder
	var cover := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	# Same framing as the regression probe: 0.40 m ahead and clear of the body
	# capsule, but across the eye -> hip-muzzle line on the weapon's side.
	box.size = Vector3(0.47, 2.4, 0.12)
	shape.shape = box
	cover.add_child(shape)
	current_scene.add_child(cover)
	cover.global_transform = Transform3D(Basis.looking_at(forward),
		camera.global_position + forward * 0.40 + right * 0.315)
	await _frames(4)
	_expect(_weapon.shot_obstructed(), "Near cover across the eye -> muzzle segment is reported")
	cover.queue_free()
	await _frames(4)
	_expect(not _weapon.shot_obstructed(), "Clearing the cover clears the query")


func _check_dummies() -> void:
	var dummy := _lab.get_node("Statique") as GunplayDummy
	var head := dummy.find_child("head_Head", true, false) as GunplayHitbox
	var point := head.global_position
	var from := point + Vector3.RIGHT * 3.0
	var hit := _weapon.resolver.resolve(_player.get_world_3d().direct_space_state,
		from, from.direction_to(point), from, _player.get_rid(), _weapon.config)
	_expect(hit.get("zone") == &"head" and is_equal_approx(dummy.health, 50.0),
		"One real ray on an animated head applies exactly 50 PV (zone %s, PV %.0f)" %
		[hit.get("zone", "?"), dummy.health])
	var result := _weapon.resolver.resolve(_player.get_world_3d().direct_space_state,
		from, from.direction_to(point), from, _player.get_rid(), _weapon.config)
	_expect(result.get("killed", false) and is_zero_approx(dummy.health), "A second head hit eliminates the dummy")
	await _frames(5)
	_expect(head.collision_layer == 0, "Eliminated dummy cannot receive hits")
	await _frames(125)
	_expect(is_equal_approx(dummy.health, 100.0) and head.collision_layer == GunplayHitbox.HIT_LAYER,
		"Respawn restores health and hitboxes")
	var moving := _lab.get_node("Marche") as GunplayDummy
	var runner := _lab.get_node("Course") as GunplayDummy
	var start := moving.global_position
	var runner_before := runner.global_position
	var moving_box := moving.find_child("arm_upperarm_l", true, false) as GunplayHitbox
	var attachment := moving_box.get_parent() as BoneAttachment3D
	var skeleton := attachment.get_parent() as Skeleton3D
	var initial := moving.to_local(moving_box.global_position)
	var limb_travel := 0.0
	var walk_distance := 0.0
	var run_distance := 0.0
	var walk_previous := start
	var run_previous := runner_before
	for frame in range(100):
		await physics_frame
		limb_travel = maxf(limb_travel, initial.distance_to(moving.to_local(moving_box.global_position)))
		walk_distance += moving.global_position.distance_to(walk_previous)
		run_distance += runner.global_position.distance_to(run_previous)
		walk_previous = moving.global_position
		run_previous = runner.global_position
	var expected := skeleton.global_transform * skeleton.get_bone_global_pose(attachment.bone_idx) * moving_box.position
	_expect(walk_distance > 0.35 and run_distance > 0.65,
		"Walk and run cover %.2f and %.2f m on their own tracks" % [walk_distance, run_distance])
	_expect(limb_travel > 0.04
		and moving_box.global_position.distance_to(expected) < 0.05, "Hitboxes follow animated bones")
	moving.movement_enabled = false
	start = moving.global_position
	await _frames(16)
	_expect(moving.global_position.is_equal_approx(start), "A mannequin can stop moving without disabling its hitboxes")


func _check_settings(store: MovementSettingsStore) -> void:
	var panel := current_scene.get_node("FpsSettingsPanel") as FpsSettingsPanel
	panel.set_category_filter(&"weapon")
	panel.set_parameter(&"base_damage", 180.0)
	panel.set_parameter(&"dummy_health", 150.0)
	panel.set_parameter(&"aim_fov", 48.0)
	_expect(is_equal_approx(_weapon.config.base_damage, 100.0)
		and is_equal_approx(_weapon.config.dummy_health, 150.0),
		"F1 applies bounded settings to the shared weapon and dummy configuration")
	panel.save_custom_profile()
	var values: Dictionary = store.load_settings().get("values", {})
	_expect(is_equal_approx(values.get(&"aim_fov", 0.0), 48.0)
		and is_equal_approx(values.get(&"dummy_health", 0.0), 150.0), "Gunplay values are saved with the current profile")
	panel.reset_gunplay_defaults()
	_expect(is_equal_approx(_weapon.config.base_damage, 25.0)
		and is_equal_approx(_weapon.config.dummy_health, 100.0), "Gunplay reset restores prototype defaults")


func _check_immersion(store: MovementSettingsStore) -> void:
	var local := _player.get_node("LocalInput") as LocalFpsInput
	local.set_suspended(true)
	_weapon.get_node("Input").set_physics_process(false)
	var firing_line := _lab.get_node("FiringLine") as Marker3D
	_player.set_spawn_transform(firing_line.global_transform)
	var presentation := _player.get_node("Presentation") as FpsPresentation
	var model := _player.get_node("CharacterVisual") as CharacterVisual
	var camera := _player.first_person_camera as FpsCameraEffects
	var first := camera.get_node("PistolMount") as Node3D
	var third := _player.get_node("PistolMount") as Node3D
	var arms := first.find_child("GunArms", true, false) as MeshInstance3D
	var legs := model.find_child("LowerBody", true, false) as MeshInstance3D
	var torso := model.find_child("FpsChest", true, false) as MeshInstance3D
	var full := model.find_child("Mannequin", true, false) as MeshInstance3D
	_weapon.set_equipped(true)
	_weapon.reset_statistics()
	_weapon.ammo.stock(_weapon.config.capacity(), 48)
	presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	await _frames(18)
	_expect(first.visible and arms.is_visible_in_tree() and legs.visible and torso.visible
		and not full.visible and _pistol_barrel(first).dot(-camera.global_basis.z) > 0.97,
		"Armed first person displays arms and body with the real barrel pointing forward")

	var panel := current_scene.get_node("FpsSettingsPanel") as FpsSettingsPanel
	var old_height := first.position.y
	panel.set_parameter(&"weapon_vertical_offset", 0.12)
	panel.set_parameter(&"arms_depth_offset", 0.012)
	await _frames(3)
	_expect(is_equal_approx(_weapon.config.weapon_vertical_offset, 0.04)
		and absf(first.position.y - old_height - 0.04) < 0.007,
		"Bounded hip offset applies to the camera mount in real time")
	panel.save_custom_profile()
	var values: Dictionary = store.load_settings().get("values", {})
	_expect(is_equal_approx(values.get(&"arms_depth_offset", 0.0), 0.012),
		"Immersion offsets share F1 persistence")
	panel.reset_gunplay_defaults()

	await _tap()
	var muzzle := first.get_node("MuzzleFlash") as Node3D
	var feedback := _weapon.get_node("Visual/Feedback") as GunplayFeedback
	var impact := feedback.get_node("ImpactBurst") as Node3D
	_expect(muzzle.visible and impact.visible and _weapon.hits == 1,
		"One confirmed hit emits muzzle and impact feedback")
	await _frames(5)
	_expect(camera.weapon_kick.length() > 0.17, "Camera receives a short recoil pulse")
	await _frames(42)
	_expect(camera.weapon_kick.length() < 0.04 and not muzzle.visible and not impact.visible,
		"The visual recoil settles and both temporary effects expire")

	# Reactive targets now vanish for 1.5 s; reset the fixture before the
	# independent muted-effects assertion, without resetting hit statistics.
	_lab.reset_targets()
	await _frames(2)
	panel.set_parameter(&"effects_intensity", 0.0)
	panel.set_parameter(&"sound_intensity", 0.0)
	await _tap()
	_expect(_weapon.hits == 2 and not muzzle.visible and not impact.visible,
		"Zero effects suppresses the presentation while hit resolution still applies")
	panel.reset_gunplay_defaults()
	await _frames(17)
	_weapon.request_reload()
	await _frames(15)
	var remaining := _weapon.reload_remaining
	presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	await _frames(9)
	_expect(full.visible and not legs.visible and not torso.visible and third.visible and not first.visible
		and _weapon.reload_remaining < remaining and _weapon.reload_remaining > 0.0,
		"Third-person switch preserves the reload and displays one representation")
	await _frames(60)
	_expect(_weapon.ammo.loaded == _weapon.config.capacity(), "The same reload completes after switching views")

	presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	_player.request_prone_toggle()
	await _frames(35)
	_expect(first.visible and arms.is_visible_in_tree() and not legs.visible and _weapon.can_act(),
		"Prone retains FPS weapon and arms with the unsafe body cut hidden")
	_player.respawn()
	await _frames(18)
	_expect(first.visible and legs.visible and _weapon.can_act(),
		"Standing restores the hybrid rig without another equip action")

	_player.set_move_intent(Vector2.ZERO, false, true)
	_weapon.aim_requested = true
	await _frames(42)
	_expect(_player.get_movement_state() == FpsController.State.CROUCHED
		and _sight_error(first, camera) < 0.35,
		"Crouched ADS places the imported sight line at the projected centre")


func _sight_error(mount: Node3D, camera: Camera3D) -> float:
	var center := camera.get_viewport().get_visible_rect().get_center()
	var rear := mount.get_node("RearSight") as Marker3D
	var front := mount.get_node("FrontSight") as Marker3D
	return maxf(camera.unproject_position(rear.global_position).distance_to(center),
		camera.unproject_position(front.global_position).distance_to(center))


func _check_sights_and_grips() -> void:
	_player.set_move_intent(Vector2.ZERO, false, false)
	var line := _lab.get_node("FiringLine") as Marker3D
	_player.set_spawn_transform(line.global_transform)
	var camera := _player.first_person_camera
	var first := camera.get_node("PistolMount") as Node3D
	await _frames(18)
	_weapon.aim_requested = true
	await _frames(25)
	var error := _sight_error(first, camera)
	_expect(error < 0.35 and _pistol_barrel(first).dot(-camera.global_basis.z) > 0.999,
		"Both sights project to the ADS centre (%.3f px) with the model facing forward" % error)
	var hud := current_scene.get_node("FpsDebugHud")
	var reticle := hud.get_node("SpreadReticle") as GunplaySpreadReticle
	_expect(camera.fov < 65.0 and not reticle.visible,
		"The optical sights take over from the reticle as the FOV settles")
	var skeleton := first.find_child("SupportHandIK", true, false).get_parent() as Skeleton3D
	var primary := first.get_node("PrimaryGrip") as Marker3D
	var support := first.get_node("SupportGrip") as Marker3D
	var least_error: Array[float] = [INF]
	var right_error: Array[float] = [INF]
	var right_alignment: Array[float] = [0.0]
	var on_skin := func() -> void:
		var right := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(&"hand_r"))
		var left := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone(&"hand_l")).origin)
		least_error[0] = minf(least_error[0], left.distance_to(support.global_position))
		right_error[0] = right.origin.distance_to(primary.global_position)
		right_alignment[0] = minf(right.basis.x.normalized().dot(primary.global_basis.x),
			right.basis.y.normalized().dot(primary.global_basis.y))
	skeleton.skeleton_updated.connect(on_skin)
	await _frames(15)
	skeleton.skeleton_updated.disconnect(on_skin)
	_expect(right_error[0] < 0.005 and right_alignment[0] > 0.995,
		"The rendered primary wrist coincides with the marker in position and orientation")
	_expect(least_error[0] < 0.065,
		"The rendered support wrist remains near its marker (%.3f m)" % least_error[0])
	var shot_projection: Array[float] = [INF]
	var shot_zone: Array[StringName] = [&""]
	var on_shot := func(result: Dictionary) -> void:
		var center := camera.get_viewport().get_visible_rect().get_center()
		shot_projection[0] = camera.unproject_position(result["position"]).distance_to(center)
		shot_zone[0] = result.get("zone", &"")
	_weapon.fired.connect(on_shot)
	await _tap()
	_weapon.fired.disconnect(on_shot)
	_expect(shot_zone[0] == &"plate" and shot_projection[0] < 1.5,
		"An actual ADS shot hits the aimed plate at the pre-recoil centre (%.2f px, zone %s)" %
		[shot_projection[0], shot_zone[0]])
	await _frames(44)
	_weapon.request_reload()
	await _frames(16)
	var ik := first.find_child("SupportHandIK", true, false) as GunplaySupportHandPose
	_expect(_weapon.reload_remaining > 0.0 and not ik.active, "Reload releases the support IK")
	await _frames(60)
	_player.apply_look(0.0, 0.23)
	_weapon.aim_requested = true
	await _frames(30)
	_expect(_sight_error(first, camera) < 0.35, "ADS alignment follows an elevated camera")
	var presentation := _player.get_node("Presentation") as FpsPresentation
	var third := _player.get_node("PistolMount") as Node3D
	presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	var boom := _player.get_node("ViewPivot/ThirdPersonRig") as SpringArm3D
	await _frames(24)
	var barrel_direction := _pistol_barrel(third)
	var firing := _weapon.aim_ray_direction()
	_expect(boom.spring_length < 2.15 and barrel_direction.dot(firing) > 0.999,
		"Shoulder ADS closes distance and puts the drawn barrel on the firing axis (%.2f deg)" %
		rad_to_deg(acos(clampf(barrel_direction.dot(firing), -1.0, 1.0))))
	presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)


## The fixed crosshair marks the centre of the active shoulder camera, so the
## local shot must converge on the point that camera sees at screen centre: the
## parallel shoulder ray is not the camera ray (the camera rides behind and aside
## from the eye). The barrel and the trigger hand are drawn from the actual
## muzzle onto that point, on both shoulders, at hip and at ADS. The deterministic
## shoulder model stays the server/headless path and is covered by its own suites.
func _check_third_person_aim_alignment() -> void:
	_player.set_move_intent(Vector2.ZERO, false, false)
	var line := _lab.get_node("FiringLine") as Marker3D
	_player.set_spawn_transform(line.global_transform)
	var presentation := _player.get_node("Presentation") as FpsPresentation
	presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	var mounted := _player.get_node("PistolMount") as Node3D
	var visual := _player.get_node("CharacterVisual") as CharacterVisual
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var wrist := skeleton.find_bone(&"hand_r")
	var primary := mounted.get_node("PrimaryGrip") as Marker3D
	var muzzle := mounted.get_node("Muzzle") as Marker3D
	_weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
	_weapon.restock()
	# Deterministic impact: the shot must be measurable against the reticle, so
	# the spread cone, the aim kick and the camera recoil are removed for this
	# function only and restored afterwards.
	var cfg := _weapon.config_for(GunplayWeapon.Slot.PISTOL)
	var base := cfg.spread_base
	var per_shot := cfg.spread_per_shot
	var recoil_scale := cfg.aim_recoil_scale
	var camera_recoil := cfg.recoil_camera
	var recoil_vertical := cfg.recoil_vertical
	var recoil_horizontal := cfg.recoil_horizontal
	cfg.spread_base = 0.0
	cfg.spread_per_shot = 0.0
	cfg.aim_recoil_scale = 0.0
	cfg.recoil_camera = 0.0
	cfg.recoil_vertical = 0.0
	cfg.recoil_horizontal = 0.0
	for side: FpsPresentation.Shoulder in [FpsPresentation.Shoulder.RIGHT,
			FpsPresentation.Shoulder.LEFT]:
		presentation.set_shoulder(side)
		await _frames(30)
		for aiming: bool in [false, true]:
			_weapon.aim_requested = aiming
			_weapon.handling.accumulated = 0.0
			_weapon.cooldown = 0.0
			await _frames(30)
			var camera := root.get_camera_3d()
			var centre := _player.get_viewport().get_visible_rect().get_center()
			var forward := -camera.global_basis.z
			# Put a target whose front face is on the camera centre ray and just in
			# front of whatever the ray already met, so the centred point is its face.
			var placed := _weapon.aim_point() - forward * 0.05 + forward * 0.30
			var target := _target(placed, Vector3(1.2, 1.2, 0.6), forward)
			await _frames(6)
			var point := _weapon.aim_point()
			var preview := _weapon.preview_impact()
			var preview_px := camera.unproject_position(preview).distance_to(centre)
			var barrel := _pistol_barrel(mounted)
			var muzzle_point := muzzle.global_position
			var barrel_error := rad_to_deg(acos(clampf(
				barrel.dot(muzzle_point.direction_to(point)), -1.0, 1.0)))
			var eye_parallax := rad_to_deg(acos(clampf(
				barrel.dot(_weapon.aim_ray_direction()), -1.0, 1.0)))
			var label := "%s %s" % [
				"R" if side == FpsPresentation.Shoulder.RIGHT else "L",
				"ADS" if aiming else "Hip"]
			_expect(camera.unproject_position(preview).distance_to(centre) < 1.0,
				"%s preview converges on the active camera centre (%.2f px)" % [label, preview_px])
			_expect(barrel_error < 1.0,
				"%s barrel is drawn from the muzzle to the aim point (%.2f deg, eye parallax %.2f deg)"
				% [label, barrel_error, eye_parallax])
			# The rendered pose only exists inside the skeleton update: Godot restores
			# the unmodified bone poses once the skin has been built, so the wrist is
			# sampled from skeleton_updated, after the grip modifier has run.
			var alignment: Array[float] = [0.0]
			var on_skin := func() -> void:
				var wrist_basis := (skeleton.global_transform
					* skeleton.get_bone_global_pose(wrist)).basis
				var grip := primary.global_basis
				alignment[0] = minf(absf(wrist_basis.x.dot(grip.x)),
					minf(absf(wrist_basis.y.dot(grip.y)), absf(wrist_basis.z.dot(grip.z))))
			skeleton.skeleton_updated.connect(on_skin)
			await _frames(4)
			skeleton.skeleton_updated.disconnect(on_skin)
			_expect(alignment[0] > 0.999,
				"%s trigger wrist shares the drawn grip yaw/pitch (min axis %.4f)" %
				[label, alignment[0]])
			var impact_px: Array[float] = [INF]
			var on_shot := func(result: Dictionary) -> void:
				impact_px[0] = camera.unproject_position(result["position"]).distance_to(centre)
			_weapon.fired.connect(on_shot)
			await _tap()
			_weapon.fired.disconnect(on_shot)
			_expect(impact_px[0] < 1.0 and target.health < 100.0,
				"%s fired impact lands on the crosshair target (%.2f px, %.0f damage)" %
				[label, impact_px[0], 100.0 - target.health])
			target.queue_free()
			await _frames(4)
	# Server / replica parity: the convergence belongs to the body that actually
	# resolves its own shot. The authoritative model keeps the deterministic
	# shoulder ray, so the wire never depends on a client camera.
	var local_point := _weapon.aim_point()
	_weapon.server_ballistics = true
	await _frames(3)
	var server_point := _weapon.aim_point()
	_weapon.server_ballistics = false
	_weapon.set_physics_process(false)
	await _frames(3)
	var replica_point := _weapon.aim_point()
	_weapon.set_physics_process(true)
	_expect(server_point.distance_to(local_point) > 0.05
		and replica_point.distance_to(local_point) > 0.05,
		"Only the local resolving body converges on the camera (server offset %.2f m, replica offset %.2f m)"
		% [server_point.distance_to(local_point), replica_point.distance_to(local_point)])
	cfg.spread_base = base
	cfg.spread_per_shot = per_shot
	cfg.aim_recoil_scale = recoil_scale
	cfg.recoil_camera = camera_recoil
	cfg.recoil_vertical = recoil_vertical
	cfg.recoil_horizontal = recoil_horizontal
	# First person keeps the eye on the shot origin: the same crosshair check.
	_weapon.aim_requested = true
	presentation.set_shoulder(FpsPresentation.Shoulder.RIGHT)
	presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	await _frames(30)
	var fp_camera := root.get_camera_3d()
	var fp_centre := _player.get_viewport().get_visible_rect().get_center()
	_expect(fp_camera.unproject_position(_weapon.preview_impact()).distance_to(fp_centre) < 1.0,
		"First-person preview still projects on the crosshair")
	_weapon.aim_requested = false
	await _frames(6)


## A hitbox target whose front face lies on the camera centre ray.
func _target(at: Vector3, size: Vector3, forward: Vector3) -> Target:
	var actor := Target.new()
	var area := GunplayHitbox.new()
	area.zone = &"torso"
	area.receiver = actor
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	area.add_child(collision)
	actor.add_child(area)
	current_scene.add_child(actor)
	actor.global_transform = Transform3D(Basis.looking_at(forward), at)
	return actor


## The shoulder eye offset is useless if the first-person presentation ignores
## it: the weapon and both hands must cross the screen, while ADS keeps the
## sight line and the shot on the centre.
func _check_fp_shoulder_presentation() -> void:
	_player.set_move_intent(Vector2.ZERO, false, false)
	var line := _lab.get_node("FiringLine") as Marker3D
	_player.set_spawn_transform(line.global_transform)
	_weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
	_weapon.aim_requested = false
	var presentation := _player.get_node("Presentation") as FpsPresentation
	presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	presentation.set_shoulder(FpsPresentation.Shoulder.RIGHT)
	await _frames(35)
	var camera := _player.first_person_camera
	var pivot := _player.get_node("ViewPivot") as Node3D
	var mount := camera.get_node("PistolMount") as Node3D
	var hands := _hand_screen_offsets(mount, camera)
	_expect(presentation.get_shoulder() == FpsPresentation.Shoulder.RIGHT
		and camera.to_local(mount.global_position).x > 0.10
		and _screen_offset_x(camera, mount.global_position) > 100.0,
		"The right shoulder presents the first-person weapon on screen right")
	_expect(hands.x > 0.0 and hands.y > 0.0,
		"Both first-person hands sit on the weapon's right side")
	presentation.swap_shoulder()
	await _frames(35)
	hands = _hand_screen_offsets(mount, camera)
	_expect(presentation.get_shoulder() == FpsPresentation.Shoulder.LEFT
		and pivot.position.x < -0.10, "The left shoulder moves the first-person eye")
	_expect(camera.to_local(mount.global_position).x < -0.10
		and _screen_offset_x(camera, mount.global_position) < -100.0,
		"The left shoulder crosses the first-person weapon to screen left")
	_expect(hands.x < 0.0 and hands.y < 0.0,
		"Both first-person hands cross to screen left with the weapon")
	_weapon.aim_requested = true
	await _frames(45)
	_expect(_sight_error(mount, camera) < 0.35
		and absf(_screen_offset_x(camera, _weapon.preview_impact())) < 1.0,
		"Left-shoulder ADS keeps the sight line and shot preview centred")
	# Sample the impact in the fired callback: the shot is resolved before the
	# recoil moves the camera, so a later projection would measure the kick.
	var shot_offset: Array[float] = [INF]
	var shot_zone: Array[StringName] = [&""]
	var on_shot := func(result: Dictionary) -> void:
		shot_zone[0] = result.get("zone", &"")
		shot_offset[0] = absf(_screen_offset_x(camera, result["position"]))
	_weapon.fired.connect(on_shot)
	await _tap()
	_weapon.fired.disconnect(on_shot)
	_expect(shot_zone[0] == &"plate" and shot_offset[0] < 1.5,
		"A left-shoulder ADS shot still hits the aimed plate at the centre (%.2f px)" % shot_offset[0])
	presentation.set_shoulder(FpsPresentation.Shoulder.RIGHT)
	await _frames(45)
	_expect(_sight_error(mount, camera) < 0.35,
		"Right-shoulder ADS restores the same centred sight line")
	_weapon.aim_requested = false
	await _frames(20)


func _screen_offset_x(camera: Camera3D, point: Vector3) -> float:
	var center := camera.get_viewport().get_visible_rect().get_center()
	return camera.unproject_position(point).x - center.x


## Screen-space X offsets of the rendered trigger and support wrists, in pixels.
func _hand_screen_offsets(mount: Node3D, camera: Camera3D) -> Vector2:
	var ik := mount.find_child("SupportHandIK", true, false)
	if ik == null:
		return Vector2.ZERO
	var skeleton := ik.get_parent() as Skeleton3D
	var right := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(&"hand_r"))
	var left := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(&"hand_l"))
	return Vector2(_screen_offset_x(camera, right.origin), _screen_offset_x(camera, left.origin))


func _check_trigger_buffer() -> void:
	var local := _player.get_node("LocalInput") as LocalFpsInput
	local.set_suspended(false)
	local.set_capture(true)
	_weapon.get_node("Input").set_physics_process(true)
	var panel := current_scene.get_node("FpsSettingsPanel") as FpsSettingsPanel
	var line := _lab.get_node("FiringLine") as Marker3D
	_player.set_spawn_transform(line.global_transform)
	await _frames(23)
	_weapon.ammo.stock(_weapon.config.capacity(), 48)
	await _tap()
	await _frames(6)
	var initial := _weapon.shots
	_weapon.set_trigger(true)
	_expect(_weapon.fire_status == GunplayWeapon.FireStatus.BUFFERED, "A deliberate press near the end of cooldown is buffered")
	await _frames(24)
	_expect(_weapon.shots == initial + 1 and _weapon.fire_status == GunplayWeapon.FireStatus.FIRED,
		"The buffer fires once at eligibility even while the trigger remains held")
	_weapon.set_trigger(false)

	await _queue_near_cooldown()
	initial = _weapon.shots
	panel.toggle()
	panel.toggle()
	await _frames(18)
	_expect(_weapon.shots == initial and _weapon.fire_status == GunplayWeapon.FireStatus.CAPTURE_LOST,
		"Opening and closing F1 in the same frame cancels a queued shot")

	await _queue_near_cooldown()
	initial = _weapon.shots
	local.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(17)
	local.set_capture(true)
	_expect(_weapon.shots == initial, "Focus loss discards a pending shot")

	await _queue_near_cooldown()
	initial = _weapon.shots
	_weapon.set_equipped(false)
	_weapon.set_equipped(true)
	await _frames(18)
	_expect(_weapon.shots == initial, "Holster and re-equip do not replay a pending shot")

	await _queue_near_cooldown()
	initial = _weapon.shots
	_player.request_prone_toggle()
	await _frames(12)
	_player.respawn()
	await _frames(16)
	_expect(_weapon.shots == initial, "An incompatible posture discards the queued shot")

	Input.action_press(&"move_right")
	Input.action_press(&"sprint")
	await _frames(36)
	_mouse_trigger_tap()
	await _frames(2)
	_expect(_weapon.fire_status == GunplayWeapon.FireStatus.FIRED and _weapon.shots == initial + 1,
		"Sprint-held trigger now fires without leaving sprint")
	await _frames(14)
	Input.action_release(&"sprint")
	_mouse_trigger_tap()
	await _frames(3)
	_expect(_weapon.shots == initial + 2, "A fresh press on sprint release still fires promptly")
	Input.action_release(&"move_right")
	local.set_suspended(true)


func _queue_near_cooldown() -> void:
	await _frames(16)
	await _tap()
	await _frames(6)
	_weapon.set_trigger(true)
	_weapon.set_trigger(false)


func _mouse_trigger_tap() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	Input.parse_input_event(event)
	var release := event.duplicate() as InputEventMouseButton
	release.pressed = false
	Input.parse_input_event(release)


func _check_calibration_panel(store: MovementSettingsStore) -> void:
	var panel := current_scene.get_node("FpsSettingsPanel") as FpsSettingsPanel
	panel.set_category_filter(&"aim")
	var rows := panel.get_node("Panel/Margin/Layout/Parameters/Rows")
	var index := panel.parameter_keys().find(&"ads_eye_distance")
	var advanced := rows.get_child(index) as Control
	_expect(not advanced.visible, "The default aim panel keeps advanced calibration collapsed")
	panel.set_aim_advanced(true)
	panel.set_parameter(&"ads_eye_distance", 0.305)
	panel.set_parameter(&"weapon_yaw_offset", 3.0)
	panel.set_parameter(&"walk_speed", 5.3)
	panel.save_custom_profile()
	var values: Dictionary = store.load_settings().get("values", {})
	_expect(advanced.visible and is_equal_approx(values.get(&"ads_eye_distance", 0.0), 0.305)
		and is_equal_approx(values.get(&"weapon_yaw_offset", 0.0), 3.0),
		"Advanced ADS and orientation settings remain persistent")
	panel.reset_gunplay_defaults()
	_expect(is_equal_approx(_weapon.config.ads_eye_distance, 0.265)
		and is_equal_approx(_player.walk_speed, 5.3), "Gunplay reset preserves personalised movement values")

func _check_dynamic_postures() -> void:
	var local := _player.get_node("LocalInput") as LocalFpsInput
	local.set_suspended(true)
	_weapon.get_node("Input").set_physics_process(false)
	var start := Vector3(-46.0, 0.05, 41.0)
	await _dynamic_spawn(start)
	await _shot_in_state(FpsController.State.IDLE, "Idle")
	await _dynamic_spawn(start)
	_player.set_move_intent(Vector2.RIGHT, false, false)
	await _frames(28)
	await _shot_in_state(FpsController.State.WALKING, "Walk")
	await _dynamic_spawn(start)
	_player.set_move_intent(Vector2.RIGHT, true, false)
	await _frames(35)
	await _shot_in_state(FpsController.State.SPRINTING, "Sprint")
	await _dynamic_spawn(start)
	_player.set_move_intent(Vector2.ZERO, false, true)
	await _frames(30)
	await _shot_in_state(FpsController.State.CROUCHED, "Crouch")
	await _dynamic_spawn(start)
	_player.set_move_intent(Vector2.RIGHT, true, false)
	await _frames(36)
	_player.set_move_intent(Vector2.RIGHT, true, true)
	await _frames(7)
	_player.set_move_intent(Vector2.RIGHT, true, false)
	await _shot_in_state(FpsController.State.SLIDING, "Slide")
	await _dynamic_spawn(start)
	_player.request_prone_toggle()
	await _frames(34)
	_player.set_move_intent(Vector2.RIGHT, false, false)
	await _frames(12)
	await _shot_in_state(FpsController.State.PRONE, "Crawl")
	var crawling := _player.horizontal_speed > 0.5
	var presentation := _player.get_node("Presentation") as FpsPresentation
	var third := _player.get_node("PistolMount") as Node3D
	var boom := _player.get_node("ViewPivot/ThirdPersonRig") as SpringArm3D
	presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	await _frames(18)
	_expect(crawling and third.visible and boom.position.y > 0.7,
		"The prone shot was taken while crawling and shoulder view retains the weapon")
	presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	await _dynamic_spawn(start)
	_player.request_jump()
	await _frames(8)
	await _shot_in_state(FpsController.State.AIRBORNE, "Jump")
	await _check_busy_actions()


func _dynamic_spawn(point: Vector3, basis := Basis.IDENTITY) -> void:
	_player.set_move_intent(Vector2.ZERO, false, false)
	_player.set_spawn_transform(Transform3D(basis, point))
	_weapon.ammo.stock(_weapon.config.capacity(), 48)
	await _frames(21)


func _shot_in_state(expected: FpsController.State, label: String) -> void:
	_weapon.aim_requested = true
	await _frames(9)
	var initial := _weapon.shots
	var aimed := _weapon.handling.aim_fraction > 0.12
	var before := _player.get_movement_state()
	await _tap()
	_expect(before == expected and _player.get_movement_state() == expected
		and aimed and _weapon.shots == initial + 1 and _weapon.ammo.loaded == _weapon.config.capacity() - 1,
		"%s permits ADS and fires exactly once while remaining in that state" % label)


func _check_busy_actions() -> void:
	await _dynamic_spawn(Vector3(-6.0, 0.05, -40.90))
	_player.set_move_intent(Vector2.UP, false, false)
	_player.request_jump()
	await _frames(7)
	await _refuse_while_busy(FpsController.State.VAULTING, "Vault")
	var center: float = 10.0
	await _dynamic_spawn(Vector3(41.5, 0.05, center + 4.0))
	_player.set_move_intent(Vector2.UP, false, false)
	for frame in range(90):
		if _player.global_position.z < center + 1.65:
			break
		await physics_frame
	_player.request_jump()
	await _frames(6)
	await _refuse_while_busy(FpsController.State.MANTLING, "Mantle")


func _refuse_while_busy(expected: FpsController.State, label: String) -> void:
	_weapon.aim_requested = true
	var initial := _weapon.shots
	await _tap()
	_expect(_player.get_movement_state() == expected and not _weapon.can_act()
		and _weapon.handling.aim_fraction <= 0.001 and _weapon.shots == initial
		and _weapon.fire_status == GunplayWeapon.FireStatus.INCOMPATIBLE,
		"%s denies both aim and fire while both hands are occupied" % label)


func _check_dispersion() -> void:
	var cfg := _weapon.config
	var handling := GunplayHandling.new()
	var frame := 1.0 / 60.0
	var idle := handling.spread(cfg)
	handling.advance(frame, GunplayHandling.Stance.SPRINT, 1.0, false, cfg)
	var first := handling.spread(cfg)
	for index in range(40):
		handling.advance(frame, GunplayHandling.Stance.SPRINT, 1.0, false, cfg)
	var settled := handling.spread(cfg)
	_expect(idle < first and first < settled, "Dispersion blends continuously on a posture transition")
	var running := handling.modifiers
	for index in range(40):
		handling.advance(frame, GunplayHandling.Stance.SPRINT, 0.0, false, cfg)
	_expect(handling.modifiers.x < running.x and handling.modifiers.y < running.y
		and handling.modifiers.z < running.z and handling.modifiers.w > running.w,
		"Each handling coefficient responds to observed speed independently of the stance")
	var hip := handling.spread(cfg)
	for index in range(45):
		handling.advance(frame, GunplayHandling.Stance.SPRINT, 0.0, true, cfg)
	_expect(handling.spread(cfg) < hip and handling.aim_fraction > 0.99,
		"ADS reduces the cone without cancelling movement")
	for index in range(40):
		handling.record_shot(cfg)
	_expect(is_equal_approx(handling.accumulated, cfg.spread_limit), "Repeated fire respects the bloom cap")
	var filled := handling.accumulated
	handling.advance(0.35, GunplayHandling.Stance.IDLE, 0.0, false, cfg)
	_expect(handling.accumulated < filled and handling.accumulated > 0.0, "Cumulative dispersion recovers progressively")

	var line := _lab.get_node("FiringLine") as Marker3D
	await _dynamic_spawn(line.global_position, line.global_basis)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.22, 6.0, 6.0)
	shape.shape = box
	wall.position = line.global_position + Vector3(-3.0, 1.1, 0.0)
	wall.add_child(shape)
	current_scene.add_child(wall)
	await _frames(6)
	cfg.spread_base = 0.0
	var center := await _observe_shot()
	await _frames(15)
	_weapon.handling.reset()
	cfg.spread_base = 3.0
	_weapon.spread_random.seed = 472
	var camera := _player.first_person_camera
	var heading := camera.project_ray_normal(camera.get_viewport().get_visible_rect().get_center())
	var spread := await _observe_shot()
	var sampled: Vector3 = spread.get("shot_direction", Vector3.ZERO)
	var angle := rad_to_deg(heading.angle_to(sampled))
	var midpoint: Vector3 = center.get("position", Vector3.ZERO)
	var hit: Vector3 = spread.get("position", Vector3.ZERO)
	# Compare the two real collision points under identical geometry.
	_expect(center.get("blocked", false) and spread.get("blocked", false)
		and midpoint.distance_to(hit) > 0.015 and angle <= 4.0,
		"Real ray spread displaces the impact by %.3f m on the same wall" % midpoint.distance_to(hit))
	await _frames(15)
	var second := await _observe_shot()
	_expect(float(second.get("spread_degrees", 0.0)) > float(spread.get("spread_degrees", 0.0)),
		"Two successive physical shots increase the effective cone")
	wall.queue_free()
	cfg.spread_base = GunplayConfig.new().spread_base
	await _frames(3)


func _observe_shot() -> Dictionary:
	var results: Array[Dictionary] = []
	var observe := func(result: Dictionary) -> void: results.append(result)
	_weapon.fired.connect(observe, CONNECT_ONE_SHOT)
	await _tap()
	if _weapon.fired.is_connected(observe):
		_weapon.fired.disconnect(observe)
	return results[0] if not results.is_empty() else {}


func _check_motion_panel(store: MovementSettingsStore) -> void:
	var panel := current_scene.get_node("FpsSettingsPanel") as FpsSettingsPanel
	panel.set_category_filter(&"combat_motion")
	panel.set_parameter(&"sprint_spread", 3.05)
	panel.set_parameter(&"prone_stability", 1.40)
	panel.set_parameter(&"motion_gunplay_debug", 1.0)
	panel.save_custom_profile()
	var values: Dictionary = store.load_settings().get("values", {})
	_expect(is_equal_approx(values.get(&"sprint_spread", 0.0), 3.05)
		and is_equal_approx(values.get(&"prone_stability", 0.0), 1.40)
		and not values.has(&"dynamic_reticle"),
		"F1 persists posture multipliers without owning reticle preferences")
	panel.reset_gunplay_defaults()
	_expect(is_equal_approx(_weapon.config.sprint_spread, 2.7), "Gunplay reset restores movement-combat defaults")

func _check_dynamic_reticle() -> void:
	var start := Vector3(-46.0, 0.05, 41.0)
	var hud := current_scene.get_node("FpsDebugHud")
	var reticle := hud.get_node("SpreadReticle") as GunplaySpreadReticle
	var presentation := _player.get_node("Presentation") as FpsPresentation
	var camera := _player.first_person_camera
	await _dynamic_spawn(start)
	await _frames(18)
	var idle := reticle.pixel_radius
	var expected := GunplaySpreadReticle.project_radius(camera, _weapon.handling.spread(_weapon.config),
		camera.get_viewport().get_visible_rect().get_center())
	_expect(reticle.visible and absf(expected - idle) < 0.01,
		"The resting reticle uses the projected ballistic cone")
	_player.set_move_intent(Vector2.RIGHT, true, false)
	await _frames(39)
	_expect(reticle.visible and reticle.pixel_radius > idle * 2.0,
		"The hip reticle widens as sprint penalties increase")
	_player.set_move_intent(Vector2.ZERO, false, false)
	await _frames(33)
	var initial_angle := reticle.rendered_angle
	await _tap()
	await _frames(13)
	await _tap()
	await _frames(8)
	var bloom := reticle.rendered_angle
	await _frames(70)
	_expect(bloom > initial_angle + 0.12 and reticle.rendered_angle < bloom - 0.10,
		"The reticle opens with consecutive shots and closes on recovery")

	_weapon.aim_requested = true
	await _frames(28)
	_expect(not reticle.visible and reticle.visibility_alpha < 0.01, "FPS ADS leaves the calibrated sights clear")
	presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	await _frames(14)
	_expect(reticle.visible and reticle.visibility_alpha > 0.70, "The dynamic reticle remains visible in third-person ADS")
	presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	await _check_reticle_projection()


func _check_reticle_projection() -> void:
	var port := SubViewport.new()
	port.size = Vector2i(640, 360)
	var camera := Camera3D.new()
	root.add_child(port)
	port.add_child(camera)
	camera.make_current()
	await process_frame
	var center := port.get_visible_rect().get_center()
	var normal := GunplaySpreadReticle.project_radius(camera, 1.0, center)
	camera.fov = 45.0
	var zoomed := GunplaySpreadReticle.project_radius(camera, 1.0, center)
	_expect(zoomed > normal * 1.5, "The same angle occupies more pixels at a narrower FOV")
	port.size = Vector2i(1280, 720)
	await process_frame
	var doubled := GunplaySpreadReticle.project_radius(camera, 1.0, port.get_visible_rect().get_center())
	_expect(absf(doubled - zoomed * 2.0) < 0.05, "Projection scales with the actual viewport resolution")
	port.queue_free()


func _check_third_person_low_poses() -> void:
	var presentation := _player.get_node("Presentation") as FpsPresentation
	var mounted := _player.get_node("PistolMount") as Node3D
	var visual := _player.get_node("CharacterVisual") as CharacterVisual
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var graph := (visual.get_node("AnimationTree") as AnimationTree).tree_root as AnimationNodeBlendTree
	var layer := graph.get_node(&"PistolUpperBody") as AnimationNodeBlend2
	var player := visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var clip := player.get_animation(&"Pistol_Aim_Neutral")
	var spine_path: NodePath
	for track in clip.get_track_count():
		var path := clip.track_get_path(track)
		if str(path).ends_with(":spine_03"):
			spine_path = path
			break
	var start := Vector3(-46.0, 0.05, 41.0)
	presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	await _dynamic_spawn(start)
	_expect(not spine_path.is_empty() and layer.is_path_filtered(spine_path), "Upright combat can use the authored torso pose")
	_player.set_move_intent(Vector2.RIGHT, true, false)
	await _frames(36)
	_player.set_move_intent(Vector2.RIGHT, true, true)
	await _frames(5)
	_player.set_move_intent(Vector2.RIGHT, true, false)
	_weapon.aim_requested = true
	await _frames(18)
	await _tap()
	await _check_low_grips("Slide", FpsController.State.SLIDING, mounted, skeleton, layer, spine_path)
	await _dynamic_spawn(start)
	_player.request_prone_toggle()
	await _frames(35)
	_weapon.aim_requested = true
	await _frames(18)
	await _check_low_grips("Prone", FpsController.State.PRONE, mounted, skeleton, layer, spine_path)
	_player.set_move_intent(Vector2.RIGHT, false, false)
	await _frames(28)
	await _tap()
	await _check_low_grips("Crawl", FpsController.State.PRONE, mounted, skeleton, layer, spine_path)
	await _dynamic_spawn(start)
	await _frames(18)
	_expect(layer.is_path_filtered(spine_path), "The torso mask is restored after leaving a low pose")
	presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)


func _check_low_grips(label: String, state: FpsController.State, mounted: Node3D, skeleton: Skeleton3D,
		layer: AnimationNodeBlend2, spine: NodePath) -> void:
	var primary := mounted.get_node("PrimaryGrip") as Marker3D
	var support := mounted.get_node("SupportGrip") as Marker3D
	var muzzle := mounted.get_node("Muzzle") as Marker3D
	var first := _player.first_person_camera.get_node("PistolMount") as Node3D
	var metrics: Array[float] = [INF, INF, -INF]
	var after_skin := func() -> void:
		var right := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone(&"hand_r")).origin)
		var left := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone(&"hand_l")).origin)
		metrics[0] = right.distance_to(primary.global_position)
		metrics[1] = left.distance_to(support.global_position)
		metrics[2] = muzzle.global_position.y - _player.global_position.y
	skeleton.skeleton_updated.connect(after_skin)
	await _frames(5)
	skeleton.skeleton_updated.disconnect(after_skin)
	_expect(_player.get_movement_state() == state and mounted.visible and not first.visible
		and not layer.is_path_filtered(spine), "%s keeps its locomotion spine while the world weapon is visible" % label)
	_expect(metrics[0] < 0.018 and metrics[1] < 0.09 and metrics[2] > 0.08,
		"%s grips hold the gun above the floor (wrists %.3f / %.3f m, muzzle %.3f m)" %
		[label, metrics[0], metrics[1], metrics[2]])


func _tap() -> void:
	_weapon.set_trigger(true)
	_weapon.set_trigger(false)
	await _frames(2)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failed += 1
		printerr("FAIL: ", label)

