extends SceneTree

var _checks := 0
var _failed := 0
var _player: FpsController
var _course: LabWorldPhysics
var _manager: LabProjectileManager


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	_failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL", message])


func _frames(count: int) -> void:
	for index in count:
		await physics_frame


func _run() -> void:
	create_timer(50.0).timeout.connect(func(): quit(1))
	if change_scene_to_file("res://labs/movement_lab/movement_lab.tscn") != OK:
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	(_player.get_node("LocalInput") as LocalFpsInput).set_suspended(true)
	_course = current_scene.get_node("Zones/GunplayLab/WorldPhysics") as LabWorldPhysics
	var weapon := _player.get_node("GunplayWeapon") as GunplayWeapon
	_manager = weapon.projectile_manager
	_manager.enabled = true
	await _frames(8)
	_check_range_and_profiles(weapon)
	await _check_locomotion()
	await _check_surface_transition()
	await _check_environment()
	await _check_pool()
	_check_feedback(weapon)
	_check_recorded_audio()
	await _check_live_hitscan_tracer(weapon)
	await _check_moving_objects()
	await _check_capacity_replay()
	print("World Physics Lab: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(0 if _failed == 0 else 1)


func _check_range_and_profiles(weapon: GunplayWeapon) -> void:
	var line := _course.get_node("LongFiringLine") as Marker3D
	for distance in LabWorldPhysics.LONG_DISTANCES:
		var target := _course.get_node("LongTarget%d" % distance) as Node3D
		_expect(is_equal_approx(line.global_position.x - target.global_position.x, float(distance)), "Extended course marker %d m exists at its authored distance" % distance)
	var deck := _course.get_node("LongDeck") as StaticBody3D
	var deck_shape := deck.get_child(0) as CollisionShape3D
	_expect(deck.global_position.y + (deck_shape.shape as BoxShape3D).size.y * 0.5 > 0.018, "Lab deck is above terrain and the metric grid, not coplanar")
	var tile := _course.get_node("Floor_ice") as StaticBody3D
	var tile_shape := tile.get_child(0) as CollisionShape3D
	_expect(is_equal_approx(tile.global_position.y + (tile_shape.shape as BoxShape3D).size.y * 0.5, LabWorldPhysics.DECK_TOP), "Surface panels share the raised walking height")
	var authored := weapon.defaults_for(GunplayWeapon.Slot.PISTOL).projectile_profile
	var runtime := weapon.config_for(GunplayWeapon.Slot.PISTOL).projectile_profile
	var original := authored.initial_speed
	runtime.initial_speed = 45.0
	_expect(authored != runtime and authored.initial_speed == original, "Runtime tuning cannot mutate the shared authored resource")
	runtime.initial_speed = original


func _place(at: Vector3) -> void:
	_player.set_move_intent(Vector2.ZERO, false, false)
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, at))
	await _frames(12)


func _sample_surface(id: StringName) -> Vector2:
	var tile := _course.get_node("Floor_%s" % id) as StaticBody3D
	await _place(tile.global_position + Vector3(0, 0.2, 2.2))
	_expect(_player.ground_surface == id, "Controller detects floor surface %s" % id)
	_player.set_move_intent(Vector2.UP, false, false)
	await _frames(12)
	var entry := _player.horizontal_speed
	await _frames(30)
	var cruise := _player.horizontal_speed
	_player.set_move_intent(Vector2.ZERO, false, false)
	await _frames(12)
	return Vector2(entry, cruise)


func _check_locomotion() -> void:
	var footsteps := _player.get_node("SurfaceFootsteps") as LabFootsteps
	var surfaces: Array[StringName] = []
	footsteps.stepped.connect(func(surface: StringName, _posture: int): surfaces.append(surface))
	var normal := await _sample_surface(&"concrete")
	var ice := await _sample_surface(&"ice")
	var mud := await _sample_surface(&"mud")
	_expect(ice.x < normal.x * 0.6, "Low traction limits acceleration on ice")
	_expect(mud.y < normal.y * 0.85, "Mud reduces movement speed")
	_expect(surfaces.has(&"concrete") and surfaces.has(&"mud"), "Footsteps follow contact surface and actual travel")
	print("SURFACE_ACCEL concrete=%.3f ice=%.3f mud=%.3f" % [normal.x, ice.x, mud.x])


func _check_surface_transition() -> void:
	var tile := _course.get_node("Floor_concrete") as StaticBody3D
	await _place(tile.global_position + Vector3(0, 0.2, 0))
	var footsteps := _player.get_node("SurfaceFootsteps") as LabFootsteps
	var surfaces: Array[StringName] = []
	var listener := func(surface: StringName, _posture: int): surfaces.append(surface)
	footsteps.stepped.connect(listener)
	_player.set_move_intent(Vector2.LEFT, false, false)
	var crossed := false
	var remained_grounded := true
	for index in 100:
		await physics_frame
		remained_grounded = remained_grounded and _player.is_on_floor()
		if _player.global_position.x < tile.global_position.x - 2.6:
			crossed = _player.ground_surface == &"ice"
			break
	await _frames(18)
	_player.set_move_intent(Vector2.ZERO, false, false)
	_expect(crossed and remained_grounded, "Walking over the seam updates the floor material without a jump")
	_expect(surfaces.has(&"concrete") and surfaces.has(&"ice"), "Footsteps emit both surface identities during one continuous walk")
	footsteps.stepped.disconnect(listener)
	var deck := current_scene.get_node("Zones/GunplayLab/RangeDeck") as Node3D
	await _place(deck.to_global(Vector3(0, 0.3, -2)))
	_expect(_player.ground_surface == &"concrete" and RecordedAudio.footstep_bank(_player.ground_surface) == &"concrete", "Main range deck uses the explicit concrete recording bank")


func _check_pool() -> void:
	var pool := _course.get_node("DeepPool") as LabFluidVolume
	await _place(Vector3(pool.global_position.x - 3.0, pool.surface_height() - 2.3, pool.global_position.z))
	await _frames(110)
	_expect(_player.swimming and not _player.is_on_floor(), "Deep pool supports the swimming character without standing on the bottom")
	var before := _player.global_position
	_player.set_move_intent(Vector2.UP, false, false)
	await _frames(50)
	_player.set_move_intent(Vector2.ZERO, false, false)
	_expect(_player.global_position.distance_to(before) > 0.8, "Swimming supports horizontal movement")
	var surface_y := _player.global_position.y
	_player.set_move_intent(Vector2.ZERO, false, true)
	await _frames(50)
	_expect(_player.global_position.y < surface_y - 0.35, "Crouch dives below the surface")
	_player.set_move_intent(Vector2.ZERO, false, false)
	_player.swim_ascend = true
	await _frames(100)
	_player.swim_ascend = false
	_expect(_player.global_position.y > surface_y - 0.2 and _player.swimming, "Ascend returns to the surface")
	_player.request_prone_toggle()
	await _frames(170)
	_expect(_player.floating_prone and _player.global_position.y > pool.surface_height() - 0.55, "Deep pool also supports horizontal flotation")
	_player.request_prone_toggle()
	await _frames(180)
	_expect(_player.swimming and not _player.floating_prone, "Leaving passive float returns to swimming")
	var entry := _course.get_node("PoolEntry") as Node3D
	await _place(entry.global_position + Vector3.UP * 0.25)
	_player.set_move_intent(Vector2.LEFT, false, false)
	await _frames(240)
	_expect(_player.swimming, "Walking down the pool ramp naturally enters swim mode")
	_player.set_move_intent(Vector2.RIGHT, false, false)
	await _frames(330)
	_player.set_move_intent(Vector2.ZERO, false, false)
	_expect(not _player.swimming and _player.is_on_floor(), "Walking up the ramp restores land movement")


func _check_environment() -> void:
	var zone := _course.get_node("LowGravity") as Area3D
	await _place(Vector3(zone.global_position.x, 0.05, zone.global_position.z))
	_expect(is_equal_approx(_player.get_gravity().y, -3.0), "Godot Area3D overrides gravity for the character")
	var low_apex := await _jump_apex()
	var cfg := GunplayConfig.new()
	cfg.projectile_profile.initial_speed = 5.0
	var origin := zone.global_position + Vector3.UP * 0.5
	var ignored: Array[RID] = [_player.get_rid()]
	_manager.launch(origin, origin, Vector3.RIGHT, cfg, ignored)
	_expect(is_equal_approx(_manager.active[0].acceleration.y, -3.0), "Logical lab projectile uses the same authored gravity zone")
	await _frames(55)
	if not _manager.active.is_empty():
		_expect(is_equal_approx(_manager.active[0].acceleration.y, -cfg.projectile_profile.gravity), "Leaving gravity region restores the projectile profile")
	else:
		_expect(false, "Gravity test projectile remains active until leaving the region")
	_manager.clear()
	var tile := _course.get_node("Floor_concrete") as StaticBody3D
	await _place(tile.global_position + Vector3.UP * 0.2)
	_expect(_player.get_gravity().y < -8.0, "Leaving volume restores world gravity")
	var normal_apex := await _jump_apex()
	_expect(low_apex > normal_apex * 2.0, "Reduced gravity noticeably increases actual jump height")
	print("JUMP_APEX normal=%.3f m low_gravity=%.3f m" % [normal_apex, low_apex])
	var floating := _course.get_node("FloatingProp") as RigidBody3D
	await _frames(120)
	_expect(floating.global_position.y > 0.35 and floating.global_position.y < 1.1, "Buoyant test prop floats within shallow water")
	var water := _course.get_node("ShallowWater") as LabFluidVolume
	await _place(Vector3(water.global_position.x, LabWorldPhysics.DECK_TOP + 0.05, water.global_position.z + 2.0))
	_player.request_prone_toggle()
	await _frames(180)
	_expect(_player.get_posture() == FpsController.Posture.PRONE and _player.floating_prone, "Player lying in water enters local flotation mode")
	_expect(_player.global_position.y > LabWorldPhysics.DECK_TOP + 0.15 and not _player.is_on_floor(), "Prone character floats above the bottom rather than crawling on it")
	_player.request_prone_toggle()
	await _frames(120)
	_expect(not _player.floating_prone and _player.get_posture() == FpsController.Posture.UPRIGHT, "Player can stand up and exit flotation mode")
	var crate := _course.get_node("BreakableCrate") as LabBreakableProp
	var config := GunplayConfig.new()
	var hit := {"collider": crate, "position": crate.global_position, "normal": Vector3.UP}
	CombatDamageResolver.resolve(hit, config, 1.0, false)
	_expect(crate.integrity == LabBreakableProp.MAX_INTEGRITY, "Preview cannot change world integrity")
	var result: Dictionary
	for index in 3:
		result = CombatDamageResolver.resolve(hit, config, 1.0)
	_expect(result.get("surface_destroyed", false) and not result.has("damage") and crate.integrity == 0.0, "World destruction stays separate from character damage and kill statistics")
	var repeated := crate.receive_surface_hit(100.0)
	_expect(not repeated["surface_destroyed"], "World integrity crosses zero only once")
	_course.reset_props()
	await _frames(3)
	_expect(crate.integrity == LabBreakableProp.MAX_INTEGRITY and crate.collision_layer == 1, "Lab reset restores the breakable prop")


func _jump_apex() -> float:
	var base := _player.global_position.y
	var apex := base
	_player.request_jump()
	for index in 260:
		await physics_frame
		apex = maxf(apex, _player.global_position.y)
		if index > 5 and _player.is_on_floor():
			break
	return apex - base


func _check_recorded_audio() -> void:
	var files := 0
	for clips: Array in RecordedAudio.BANKS.values():
		for clip: AudioStream in clips:
			if clip != null and clip.get_length() > 0.01:
				files += 1
	_expect(files == 125, "All 125 recorded clips import as nonempty playable audio streams")
	var distinct := {}
	for id in LabWorldPhysics.COURSE_SURFACES:
		distinct[RecordedAudio.footstep_bank(id)] = true
	_expect(distinct.size() >= 8, "Course selects distinct banks for almost every surface")
	_expect(RecordedAudio.footstep_gain_db(&"mud") > RecordedAudio.footstep_gain_db(&"boots"), "Quiet mud recording has explicit source-level compensation")
	_expect(RecordedAudio.BANKS[&"pistol_shot"].size() >= 3 and RecordedAudio.BANKS[&"smg_shot"].size() >= 3, "Both weapons use recorded shot variants")


func _check_live_hitscan_tracer(weapon: GunplayWeapon) -> void:
	var line := current_scene.get_node("Zones/GunplayLab/FiringLine") as Marker3D
	await _place(line.global_position)
	_player.global_rotation.y = line.global_rotation.y
	await _frames(12)
	_manager.enabled = false
	weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
	# The slot change is a draw: the trigger stays locked until the pistol is up.
	var drawing := 0
	while weapon.is_drawing() and drawing < 120:
		await physics_frame
		drawing += 1
	weapon.restock()
	var feedback := weapon.get_node("Visual/Feedback") as GunplayFeedback
	var shots: Array[Dictionary] = []
	weapon.fired.connect(func(event: Dictionary): shots.append(event))
	weapon.set_trigger(true)
	weapon.set_trigger(false)
	await _frames(2)
	_expect(shots.size() == 1 and shots[0].has("tracer_origin") and not shots[0].has("projectile_id"), "Actual hitscan shot publishes the verified visual segment")
	var sphere := current_scene.get_node("Zones/GunplayLab/Targets/Plate5") as MeshInstance3D
	var target := sphere.get_child(0) as LabReactiveTarget
	_expect(not sphere.visible and target.collision_layer == 0, "An actual hit hides the sphere and removes its collision")
	_expect(float(target.deliver(10.0)["damage"]) == 0.0, "An inactive target cannot count another hit")
	_expect(GunplayFeedback.impact_audio_kind(shots[0]) == &"plate" and GunplayFeedback.impact_audio_kind({"zone": &"torso", "damage": 10.0}) == &"body", "Character and sphere use distinct physical impact sounds")
	_expect(feedback.active_tracer_count() == 1 and _manager.active.is_empty(), "Hitscan tracer is presentation only, no simulated projectile")
	await _frames(12)
	_expect(feedback.active_tracer_count() == 0, "Short tracer expires within a fraction of a second")
	await _frames(100)
	_expect(sphere.visible and target.collision_layer == GunplayHitbox.HIT_LAYER, "Sphere automatically reappears after the reset delay")
	_manager.enabled = true


func _check_feedback(weapon: GunplayWeapon) -> void:
	var feedback := weapon.get_node("Visual/Feedback") as GunplayFeedback
	feedback.reset()
	for index in 12:
		feedback.impact({"position": Vector3(index, 20, 0), "normal": Vector3.UP, "surface": &"metal", "blocked": true, "static_surface": true}, 1.0, 0.0)
	_expect(feedback.active_impact_count() == GunplayFeedback.IMPACT_SLOTS, "Multiple impacts coexist in a bounded pool")
	_expect(feedback.active_mark_count() == 12, "Static impacts retain distinct bounded marks")
	feedback.advance(0.25, 1.0)
	_expect(feedback.active_impact_count() == 0 and feedback.active_mark_count() == 12, "Marks outlive temporary particles")
	feedback.advance(GunplayFeedback.MARK_DURATION, 1.0)
	_expect(feedback.active_mark_count() == 0, "Persistent marks expire cleanly")


func _check_moving_objects() -> void:
	var cfg := GunplayConfig.new()
	cfg.projectile_profile.initial_speed = 20.0
	cfg.projectile_profile.gravity = 0.0
	cfg.projectile_profile.damping = 0.0
	cfg.projectile_profile.maximum_distance = 15.0
	var origin := Vector3(0, 30, 0)
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.set_meta(CombatSurface.META, &"metal")
	current_scene.add_child(body)
	body.global_position = origin + Vector3(4, 0, -5)
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 1, 0.1)
	collision.shape = box
	body.add_child(collision)
	await _frames(3)
	var ignored: Array[RID] = []
	_manager.launch(origin, origin, Vector3.FORWARD, cfg, ignored)
	await _frames(4)
	body.global_position = origin + Vector3(0, 0, -5)
	await _frames(35)
	_expect(_manager.last_event.get("surface") == &"metal" and _manager.last_event.get("kind") == &"impact", "An obstacle entering the path after departure is detected by Godot")
	body.queue_free()
	await _frames(2)
	var plate := GunplayHitbox.new()
	current_scene.add_child(plate)
	plate.global_position = origin + Vector3(4, 0, -5)
	var area_collision := CollisionShape3D.new()
	area_collision.shape = box.duplicate() as BoxShape3D
	plate.add_child(area_collision)
	await _frames(3)
	_manager.launch(origin, origin, Vector3.FORWARD, cfg, ignored)
	await _frames(4)
	plate.global_position = origin + Vector3(0, 0, -5)
	await _frames(35)
	_expect(_manager.last_event.get("zone") == &"plate" and float(_manager.last_event.get("damage", 0.0)) > 0.0, "Moving target entered after launch is resolved once")
	plate.queue_free()


func _check_capacity_replay() -> void:
	_manager.clear()
	var cfg := GunplayConfig.new()
	cfg.projectile_profile.initial_speed = 20.0
	cfg.projectile_profile.gravity = 0.0
	cfg.projectile_profile.damping = 0.0
	cfg.projectile_profile.maximum_age = 0.5
	var origin := Vector3(0, 40, 0)
	var ignored: Array[RID] = []
	for index in LabProjectileManager.MAX_ACTIVE:
		_manager.launch(origin, origin, Vector3.FORWARD, cfg, ignored)
	_expect(not _manager.has_capacity() and _manager.active.size() == LabProjectileManager.MAX_ACTIVE, "Active state cap is enforced")
	var refused := _manager.launch(origin, origin, Vector3.FORWARD, cfg, ignored)
	_expect(refused.get("kind") == &"capacity" and _manager.active.size() == LabProjectileManager.MAX_ACTIVE, "Overflow is refused without allocating state")
	await _frames(40)
	_expect(_manager.active.is_empty() and _manager.terminal_count == LabProjectileManager.MAX_ACTIVE, "Every stress-test projectile retires exactly once")
	_expect(_manager.total_queries >= LabProjectileManager.MAX_ACTIVE and _manager.peak_active == LabProjectileManager.MAX_ACTIVE, "Diagnostics report measured collision workload")
	print("PROJECTILE_BENCH active=%d queries=%d simulation_p95_usec=%d simulation_p99_usec=%d render_usec=%d" % [_manager.peak_active, _manager.total_queries, _manager.simulation_p95_usec, _manager.simulation_p99_usec, _manager.render_usec])
	var terminal := _manager.terminal_count
	var queries := _manager.total_queries
	_expect(_manager.replay_last() and _manager.is_replaying(), "Last recorded flight can be replayed independently")
	await _frames(190)
	_expect(not _manager.is_replaying() and _manager.terminal_count == terminal and _manager.total_queries == queries, "Replay creates no collision or damage events")
