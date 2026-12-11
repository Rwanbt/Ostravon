extends SceneTree

const ARENA := preload("res://labs/arena_lab/arena_lab.tscn")
const PLAYER := preload("res://player/fps_player.tscn")
const RULES := Vector3(100.0, 1.5, 2.5)

var _failures := 0
var _checks := 0
var _attacks: Array[Dictionary] = []
var _impacts: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var arena := ARENA.instantiate() as ArenaLab
	arena.configure_network_mode()
	root.add_child(arena)
	var shooter := _actor(arena, 1, -2.0, -PI / 2.0)
	var target := _actor(arena, 2, 2.0, PI / 2.0)
	var behind := _actor(arena, 3, 5.0, PI / 2.0)
	shooter.attack_committed.connect(func(event: Dictionary): _attacks.append(event))
	shooter.impact_committed.connect(func(event: Dictionary): _impacts.append(event))
	shooter.enable_protection_visual()
	target.enable_protection_visual()
	await _frames(12)
	await _check_marker_and_friendly_fire(shooter, target, behind)
	await _check_projectiles(shooter, target, behind)
	await _check_stale_lives(shooter, target)
	print("Arena solo projectiles: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _actor(arena: ArenaLab, id: int, x: float, yaw: float) -> ArenaDuelState:
	var body := PLAYER.instantiate() as FpsController
	var weapon := body.get_node("GunplayWeapon") as GunplayWeapon
	weapon.config = weapon.config.duplicate(true) as GunplayConfig
	arena.add_child(body)
	weapon.get_node("Input").set_physics_process(false)
	var spawn := Transform3D(Basis(Vector3.UP, yaw), Vector3(x, 0.05, 12.7))
	body.set_spawn_transform(spawn)
	var state := ArenaDuelState.new()
	body.add_child(state)
	state.peer_id = id
	state.setup(body, weapon, spawn, true, RULES)
	state.configure_solo(func(actor: ArenaDuelState) -> Transform3D: return actor.get_initial_spawn(),
		true, 1.0, false)
	weapon.config.spread_base = 0.0
	weapon.config.spread_per_shot = 0.0
	weapon.config.spread_limit = 0.0
	weapon.config.projectile_profile.initial_speed = 5.0
	weapon.config.projectile_profile.gravity = 0.0
	weapon.config.projectile_profile.damping = 0.0
	return state


func _weapon(state: ArenaDuelState) -> GunplayWeapon:
	return state.get_body().get_node("GunplayWeapon") as GunplayWeapon


func _fire(state: ArenaDuelState) -> void:
	var weapon := _weapon(state)
	weapon.cooldown = 0.0
	weapon.draw_remaining = 0.0
	weapon.aim_recoil = Vector2.ZERO
	weapon.set_trigger(true)
	await _frames(2)
	weapon.set_trigger(false)


func _aim(state: ArenaDuelState) -> void:
	state.get_body().set_spawn_transform(state.get_initial_spawn())
	state.get_body().apply_look(0.0, -0.1)


func _check_marker_and_friendly_fire(shooter: ArenaDuelState, target: ArenaDuelState,
		behind: ArenaDuelState) -> void:
	var marker := shooter.get_body().get_node("SpawnProtectionVisual") as Node3D
	_expect(marker.visible and marker.get_child_count() == 2, "Protection ring and billboard visible on a protected actor")
	shooter.set_solo_team(2)
	target.set_solo_team(2)
	behind.set_solo_team(1)
	target.protection_remaining = 0.0
	behind.protection_remaining = 0.0
	_aim(shooter)
	await _frames(2)
	await _fire(shooter)
	_expect(_attacks.size() == 1 and _attacks[0].get("blocked", false)
		and target.health == 100.0 and behind.health == 100.0,
		"Hitscan stops on a teammate without damage or pass-through")
	_expect(not marker.visible and shooter.protection_remaining == 0.0, "Firing removes protection marker immediately")
	var original := target.get_initial_spawn()
	target.get_body().set_spawn_transform(Transform3D(original.basis, Vector3(-0.7, 0.05, 12.7)))
	await _frames(3)
	_weapon(shooter).request_melee()
	_expect(_attacks.size() == 2 and _attacks[1].get("blocked", false) and target.health == 100.0,
		"Melee stops on a teammate without damage")
	target.get_body().set_spawn_transform(original)
	shooter.protection_remaining = 0.01
	await _frames(3)
	_expect(not marker.visible, "Expired immunity removes marker without an attack")


func _check_projectiles(shooter: ArenaDuelState, target: ArenaDuelState,
		behind: ArenaDuelState) -> void:
	shooter.enable_solo_projectiles(true)
	shooter.enable_solo_projectiles(true)
	var manager := _weapon(shooter).projectile_manager
	_expect(is_instance_valid(manager) and manager.enabled and manager.get_parent() == shooter.get_body(),
		"Opt-in manager is actor-owned and attachment is idempotent")
	_aim(shooter)
	await _frames(3)
	await _fire(shooter)
	_expect(_attacks.size() == 3 and _attacks.back().get("kind") == &"launched"
		and _impacts.is_empty() and manager.active.size() == 1,
		"Real weapon launch is separate from asynchronous impact")
	await _frames(60)
	_expect(_impacts.size() == 1 and _impacts.back().get("blocked", false)
		and target.health == 100.0 and behind.health == 100.0,
		"Projectile stops on a teammate without damage or pass-through")
	target.set_solo_team(1)
	target.health = 1.0
	target.protection_remaining = 0.0
	var previous_score := shooter.eliminations
	await _fire(shooter)
	await _frames(60)
	_expect(_attacks.size() == 4 and _impacts.size() == 2 and _impacts.back().get("killed", false)
		and shooter.eliminations == previous_score + 1 and target.health == 0.0,
		"One projectile kill increments score once at impact, not launch")
	_expect(not (target.get_body().get_node("SpawnProtectionVisual") as Node3D).visible,
		"Dead target has no protection marker")
	target.respawn_now()
	_expect((target.get_body().get_node("SpawnProtectionVisual") as Node3D).visible,
		"Respawn restores visible immunity")


func _check_stale_lives(shooter: ArenaDuelState, target: ArenaDuelState) -> void:
	var manager := _weapon(shooter).projectile_manager
	target.protection_remaining = 0.0
	await _frames(3)
	await _fire(shooter)
	var previous_life := target.life
	target.respawn_now()
	target.protection_remaining = 0.0
	await _frames(60)
	_expect(target.life == previous_life + 1 and target.health == 100.0
		and _impacts.size() == 3 and _impacts.back().get("blocked", false),
		"Projectile from before target respawn cannot damage its new life even after immunity ends")
	await _fire(shooter)
	_expect(manager.active.size() == 1, "Projectile is in flight before source death")
	shooter.protection_remaining = 0.0
	shooter.receive_hit(999.0)
	_expect(manager.active.is_empty(), "Source death immediately clears pending projectiles")
	shooter.respawn_now()
	await _frames(60)
	_expect(_impacts.size() == 3 and target.health == 100.0, "No stale source projectile survives respawn")
	_aim(shooter)
	await _frames(3)
	await _fire(shooter)
	shooter.enable_solo_projectiles(false)
	_expect(manager.active.is_empty() and not manager.enabled, "Disabling projectile mode clears in-flight shots")
	await _frames(60)
	_expect(_impacts.size() == 3, "Disabled projectiles cannot emit late impact")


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
