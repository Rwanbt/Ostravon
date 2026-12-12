extends "res://tests/arena_duel_probe.gd"

var _depot: Vector3
var _overlook: Vector3
var _lift: Vector3

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--probe="):
			_role = argument.trim_prefix("--probe=")
		if argument.begins_with("--test-port="):
			_port = int(argument.trim_prefix("--test-port="))
	create_timer(35.0).timeout.connect(func():
		push_error("World Lab sniper timed out: " + _role)
		quit(1))
	var menu := MENU.instantiate()
	root.add_child(menu)
	_session = menu.get_node("Session") as ArenaNetworkSession
	if _role == "server":
		_session.select_world_lab(true)
		_expect(_session.host("World Lab", _port, true) == OK, "ENet server listens")
	else:
		_expect(_session.join(_role, "127.0.0.1", _port) == OK, "Client starts ENet")
	await _wait(func(): return _session.players.size() == 2)
	var map := _session.get_node("WorldLabV02")
	var deck := map.get_node("PvpBlockout/Depot/Deck") as CSGBox3D
	var overlook := map.get_node("PvpBlockout/Overlook") as CSGBox3D
	_depot = deck.global_position + Vector3.UP * (deck.size.y * 0.5 + 0.05)
	_overlook = overlook.global_position + Vector3.UP * (overlook.size.y * 0.5 + 0.05)
	_lift = (map.get_node("PvpBlockout/OverlookLiftWest") as Node3D).global_position
	var alpha := _by_name("alpha")
	var bravo := _by_name("bravo")
	match _role:
		"server": await _server(alpha, bravo)
		"alpha": await _alpha(alpha, bravo)
		"bravo": await _bravo(alpha, bravo)
	_session.disconnect_session()
	print("%s sniper: %d failure(s)" % [_role, _fails])
	quit(0 if _fails == 0 else 1)

func _server(alpha: ArenaNetworkAvatar, bravo: ArenaNetworkAvatar) -> void:
	_place(bravo, _lift + Vector3.UP * 0.18)
	await _wait(func(): return _above_lift(bravo))
	_expect(bravo.body.velocity.y > 0.0, "Terrain3D lift propels authoritative body")
	await create_timer(0.55).timeout
	_place(alpha, _depot)
	_place(bravo, _overlook)
	var shots: Array[Dictionary] = []
	alpha.weapon.fired.connect(func(hit: Dictionary): shots.append(hit))
	await _wait(func(): return alpha.duel.health < 100.0)
	await _wait(func(): return shots.size() >= 1)
	print("SNIPER distance=", shots[0].get("distance"), " damage=", shots[0].get("damage"))
	_expect(shots[0].get("weapon_slot") == GunplayWeapon.Slot.SNIPER
		and float(shots[0].get("distance", 0.0)) > 55.0
		and shots[0].get("zone") == &"torso" and is_equal_approx(bravo.duel.health, 100.0 - alpha.weapon.config.damage_at(float(shots[0]["distance"]), &"torso")), "Server resolves a scoped sniper torso hit beyond 55 m")
	await _wait(func(): return bravo.duel.health <= 0.0)
	var rounds := bravo.weapon.ammo.loaded
	var reserve := bravo.weapon.ammo.reserve
	await _wait(func(): return bravo.duel.life == 2)
	_expect(bravo.weapon.current_slot == GunplayWeapon.Slot.SNIPER
		and bravo.weapon.ammo.loaded == rounds and bravo.weapon.ammo.reserve == reserve,
		"Respawn preserves sniper, magazine and reserve on server")
	await _wait(func(): return _session.players.is_empty())

func _alpha(local: ArenaNetworkAvatar, rival: ArenaNetworkAvatar) -> void:
	await _wait(func(): return _above_lift(rival))
	_expect(true, "Remote client sees the lift trajectory")
	await _wait(func(): return local.body.global_position.distance_to(_depot) < 0.3)
	await _equip_scope(local)
	await _wait(func(): return local.duel.health < 100.0 and rival.duel.protection_remaining <= 0.0)
	await _scoped_shot(local, _overlook)
	_expect(rival.duel.health > 20.0 and rival.duel.health < 40.0, "Attacker receives authoritative health")
	await create_timer(1.3).timeout
	await _scoped_shot(local, _overlook)
	await _wait(func(): return rival.duel.health <= 0.0)
	_expect(local.duel.eliminations == 1, "Second sniper shot eliminates once")
	_action(&"aim", false)
	await _wait(func(): return _session.players.size() == 1)

func _bravo(rival: ArenaNetworkAvatar, local: ArenaNetworkAvatar) -> void:
	await _wait(func(): return _above_lift(local))
	_expect(true, "Lift trajectory reaches the owning client")
	await _wait(func(): return local.body.global_position.distance_to(_overlook) < 0.3)
	await _equip_scope(local)
	await _wait(func(): return rival.duel.protection_remaining <= 0.0 and rival.weapon.current_slot == GunplayWeapon.Slot.SNIPER)
	var model := rival.weapon.get_node("Visual") as GunplayWeaponVisual
	await _wait(func(): return is_instance_valid(model._third) and model._displayed_slot == GunplayWeapon.Slot.SNIPER)
	_expect(model._third.name == &"SniperPreviewMount" and model._third.is_visible_in_tree(),
		"Sniper model is visible on the other client")
	await _scoped_shot(local, _depot)
	var rounds := local.weapon.ammo.loaded
	await _wait(func(): return local.duel.life == 2 and local.weapon.equipped)
	_expect(local.weapon.current_slot == GunplayWeapon.Slot.SNIPER and local.weapon.ammo.loaded == rounds,
		"Victim receives same sniper and magazine after respawn")
	_action(&"aim", false)
	await _wait(func(): return not local.weapon.is_drawing())
	var reserve := local.weapon.ammo.reserve
	local.controls.set_capture(true)
	_click(&"reload")
	await _wait(func(): return local.weapon.reload_remaining > 0.0)
	await _wait(func(): return local.weapon.reload_remaining <= 0.0)
	_expect(local.weapon.ammo.loaded == local.weapon.config.capacity()
		and local.weapon.ammo.loaded + local.weapon.ammo.reserve == rounds + reserve,
		"Sniper reload transfers rounds without duplicating stock")

func _above_lift(actor: ArenaNetworkAvatar) -> bool:
	var point := actor.body.global_position
	return point.y > _lift.y + 3.0 and absf(point.x - _lift.x) < 9.0


func _equip_scope(local: ArenaNetworkAvatar) -> void:
	local.controls.set_capture(true)
	_click(&"weapon_slot_3")
	await _wait(func(): return local.weapon.current_slot == GunplayWeapon.Slot.SNIPER and not local.weapon.is_drawing())
	_action(&"aim", true)
	await _wait(func(): return local.weapon.handling.aim_fraction > 0.95)
	var reticle := _session.get_parent().get("_reticle") as GunplaySpreadReticle
	var camera := local.body.first_person_camera as FpsCameraEffects
	var expected := rad_to_deg(2.0 * atan(tan(deg_to_rad(camera.base_fov) * 0.5) / 4.0))
	await _wait(func(): return reticle.scope_alpha > 0.95 and absf(camera.fov - expected) < 1.5)
	_expect(local.weapon.config.scope_zoom == 4.0 and absf(camera.fov - expected) < 1.5,
		"Slot 3 equips sniper with x4 scope and circular overlay")

func _scoped_shot(local: ArenaNetworkAvatar, target: Vector3) -> void:
	local.controls.set_capture(true)
	_aim_at(local, target)
	var recoil := local.weapon.aim_recoil
	local.body.apply_look(-deg_to_rad(recoil.y), -deg_to_rad(recoil.x))
	await create_timer(0.13).timeout
	var count := local.confirmed_shot
	_click(&"fire")
	await _wait(func(): return local.confirmed_shot > count)
	await create_timer(0.22).timeout
