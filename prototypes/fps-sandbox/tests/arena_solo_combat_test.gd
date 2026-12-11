extends SceneTree

const ARENA := preload("res://labs/arena_lab/arena_lab.tscn")
const PLAYER := preload("res://player/fps_player.tscn")
const RESPAWNS := preload("res://systems/combat/respawn_manager.gd")
const RULES := Vector3(100.0, 1.5, 2.5)

var _manager := RESPAWNS.new()
var _actors: Array[ArenaDuelState] = []
var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var arena := ARENA.instantiate() as ArenaLab
	arena.configure_network_mode()
	root.add_child(arena)
	var first := _add_actor(arena, 1, Vector3(-6, 0.05, 12.7), -PI / 2.0)
	var second := _add_actor(arena, 2, Vector3(6, 0.05, 12.7), PI / 2.0)
	var third := _add_actor(arena, 3, Vector3(6, 0.05, -12.7), PI)
	await _frames(12)
	_expect(get_nodes_in_group(&"arena_spawn").size() == 2, "Network spawn markers preserved")
	_manager.random.seed = 5644
	await _check_spawn(first, second, third)
	await _check_lifecycle(first, second)
	await _check_held_respawn(third)
	await _check_live_elimination(first, second)
	print("Arena solo combat: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _add_actor(arena: ArenaLab, id: int, point: Vector3, yaw: float) -> ArenaDuelState:
	var body := PLAYER.instantiate() as FpsController
	arena.add_child(body)
	var weapon := body.get_node("GunplayWeapon") as GunplayWeapon
	weapon.get_node("Input").set_physics_process(false)
	var spawn := Transform3D(Basis(Vector3.UP, yaw), point)
	body.set_spawn_transform(spawn)
	var state := ArenaDuelState.new()
	body.add_child(state)
	state.peer_id = id
	state.setup(body, weapon, spawn, true, RULES)
	state.configure_solo(func(actor: ArenaDuelState) -> Variant:
		return _manager.choose_spawn(actor, _actors))
	_actors.append(state)
	return state


func _check_spawn(first: ArenaDuelState, second: ArenaDuelState,
		third: ArenaDuelState) -> void:
	var positions: Array[Vector3] = []
	var all_valid := true
	var all_hidden := true
	var roof_count := 0
	var body := first.get_body()
	var space := body.get_world_3d().direct_space_state
	var exclusions: Array[RID] = [body.get_rid(), second.get_body().get_rid(), third.get_body().get_rid()]
	var rivals: Array[ArenaDuelState] = [second, third]
	for index in 12:
		var result: Variant = _manager.choose_spawn(first, _actors)
		if not result is Transform3D:
			all_valid = false
			continue
		var position: Vector3 = result.origin
		positions.append(position)
		roof_count += int(absf(position.y - 3.25) < 0.1)
		var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			position + Vector3.UP * 0.1, position - Vector3.UP * 0.2, 1, exclusions))
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.32
		capsule.height = 1.8
		var shape := PhysicsShapeQueryParameters3D.new()
		shape.shape = capsule
		shape.transform = Transform3D(Basis.IDENTITY, position + Vector3.UP * 0.9)
		shape.collision_mask = 1
		shape.exclude = exclusions
		all_valid = all_valid and not ground.is_empty() and space.intersect_shape(shape).is_empty() \
			and (position.y < 0.2 or absf(position.y - 3.25) < 0.1)
		for pad: ArenaJumpPad in get_nodes_in_group(ArenaJumpPad.GROUP):
			all_valid = all_valid and not pad.can_launch(position)
		for rival in rivals:
			var eye := rival.get_body().first_person_camera
			all_valid = all_valid and position.distance_to(rival.get_body().global_position) >= 2.5
			for height: float in [0.9, 1.65]:
				var target := position + Vector3.UP * height
				var in_view := (-eye.global_basis.z).dot(eye.global_position.direction_to(target)) >= cos(deg_to_rad(55.0))
				var blocked := not space.intersect_ray(PhysicsRayQueryParameters3D.create(
					eye.global_position, target, 1, exclusions)).is_empty()
				all_hidden = all_hidden and (not in_view or blocked)
	_expect(all_valid and positions.size() == 12, "All sampled spawns have grounded capsule clearance and rival separation")
	_expect(all_hidden, "Samples prefer spawns hidden from both living enemies")
	_expect(roof_count > 0, "Accessible warehouse rooftop participates in spawn selection")
	var unique: Array[Vector3] = []
	for position in positions:
		if not unique.has(position):
			unique.append(position)
	_expect(unique.size() >= 5, "Spawn selection varies with bounded history")
	var fixed: Variant = _manager.choose_spawn(first, _actors, false)
	_expect(fixed is Transform3D and fixed.origin.distance_to(first.get_initial_spawn().origin) < 0.1,
		"Fixed spawn option returns the available initial point")
	var original := second.get_body().global_transform
	second.get_body().set_spawn_transform(first.get_initial_spawn())
	await physics_frame
	var no_enemies: Array[ArenaDuelState] = []
	var allies: Array[ArenaDuelState] = [second]
	var alternate: Variant = _manager.choose_spawn(first, no_enemies, false, allies)
	_expect(alternate is Transform3D and alternate.origin.distance_to(second.get_body().global_position) >= 2.5,
		"An ally occupying the fixed spawn prevents overlapping without hostile visibility scoring")
	second.get_body().set_spawn_transform(original)
	await physics_frame


func _check_lifecycle(first: ArenaDuelState, second: ArenaDuelState) -> void:
	var body := first.get_body()
	var weapon := body.get_node("GunplayWeapon") as GunplayWeapon
	_expect(float(first.receive_hit(999.0).damage) == 0.0, "Spawn protection rejects incoming damage")
	weapon.select_weapon(GunplayWeapon.Slot.SMG)
	weapon.cooldown = 0.0
	weapon.draw_remaining = 0.0
	weapon.set_trigger(true)
	await _frames(2)
	weapon.set_trigger(false)
	_expect(weapon.shots == 1 and first.protection_remaining == 0.0, "An actual fired shot ends protection")
	first.protection_remaining = 0.0
	var before := body.global_position
	first.receive_hit(100.0)
	first.receive_hit(100.0)
	_expect(first.health == 0.0 and first.deaths == 1 and not weapon.equipped
		and not body.is_physics_processing() and not weapon.is_physics_processing()
		and not weapon.get_node("Input").is_processing_unhandled_input(),
		"One death disables movement, weapon actions and duplicate damage")
	await _frames(65)
	_expect(first.life == 1 and first.health == 0.0 and body.global_position == before,
		"Respawn remains delayed and dead body stays still")
	await _frames(30)
	_expect(first.life == 2 and first.health == 100.0 and first.protection_remaining > 2.3
		and weapon.equipped and weapon.current_slot == GunplayWeapon.Slot.SMG
		and weapon.ammo.loaded == weapon.config.capacity()
		and body.is_physics_processing() and weapon.is_physics_processing(),
		"Respawn restores health, ammo, selected weapon, movement and immunity")
	_expect(first.receive_hit(-5.0).damage == 0.0 and second.health == 100.0,
		"Invalid damage is ignored and the other actor remains intact")


func _check_held_respawn(state: ArenaDuelState) -> void:
	var weapon := state.get_body().get_node("GunplayWeapon") as GunplayWeapon
	state.configure_solo(func(_actor: ArenaDuelState) -> Variant: return null, false, 0.5, false)
	weapon.ammo.consume()
	var remaining := weapon.ammo.loaded
	state.protection_remaining = 0.0
	state.receive_hit(100.0)
	await _frames(100)
	_expect(state.life == 1 and state.health == 0.0 and not state.respawn_now(),
		"Round holds dead actors and refuses a missing safe spawn")
	state.configure_solo(func(actor: ArenaDuelState) -> Variant:
		return _manager.choose_spawn(actor, _actors), false, 0.5, false)
	_expect(state.respawn_now() and state.life == 2 and state.health == 50.0
		and weapon.ammo.loaded == remaining, "Manual round respawn honors health and ammunition settings")
	var hitboxes := state.get_hitbox_rids()
	state.eliminations = 4
	state.protection_remaining = 0.0
	state.receive_hit(100.0)
	_expect(state.reset_solo(Vector3(120.0, 0.8, 1.8), func(actor: ArenaDuelState) -> Variant:
		return _manager.choose_spawn(actor, _actors), false, 0.5, false)
		and state.life == 3 and state.health == 120.0 and state.maximum_health == 120.0
		and state.deaths == 0 and state.eliminations == 0 and is_equal_approx(state.protection_remaining, 1.8)
		and weapon.ammo.loaded == weapon.config.capacity() and state.get_hitbox_rids() == hitboxes
		and state.snapshot().size() == 7, "Fresh session resets dead actor and counters without rebuilding network hitboxes")


func _check_live_elimination(first: ArenaDuelState, second: ArenaDuelState) -> void:
	var shooter := first.get_body()
	var target := second.get_body()
	var weapon := shooter.get_node("GunplayWeapon") as GunplayWeapon
	shooter.set_spawn_transform(Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(-2, 0.05, 12.7)))
	target.set_spawn_transform(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(2, 0.05, 12.7)))
	weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
	shooter.apply_look(0.0, -0.1)
	await _frames(12)
	weapon.draw_remaining = 0.0
	weapon.cooldown = 0.0
	weapon.spread_random.seed = 13
	second.protection_remaining = 0.0
	second.health = 1.0
	first.protection_remaining = 2.5
	var impacts: Array[Dictionary] = []
	weapon.fired.connect(func(result: Dictionary): impacts.append(result), CONNECT_ONE_SHOT)
	var previous_score := first.eliminations
	weapon.set_trigger(true)
	await _frames(2)
	weapon.set_trigger(false)
	var hit: Dictionary = impacts.front() if not impacts.is_empty() else {}
	_expect(hit.get("target") == second.peer_id and hit.get("killed", false)
		and second.health == 0.0 and first.eliminations == previous_score + 1
		and first.protection_remaining == 0.0,
		"Live solo hit zones register one elimination, death and immediate immunity cancellation")


func _frames(count: int) -> void:
	for index in count:
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
