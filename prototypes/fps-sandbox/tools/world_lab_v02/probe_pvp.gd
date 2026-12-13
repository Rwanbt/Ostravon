extends "res://tests/arena_duel_probe.gd"

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--probe="):
			_role = argument.trim_prefix("--probe=")
		if argument.begins_with("--test-port="):
			_port = int(argument.trim_prefix("--test-port="))
	create_timer(28.0).timeout.connect(func():
		push_error("World Lab PvP timed out: " + _role)
		quit(1))
	var scene := MENU.instantiate()
	root.add_child(scene)
	_session = scene.get_node("Session") as ArenaNetworkSession
	if _role == "server":
		_session.select_world_lab(true)
		_expect(_session.host("World Lab", _port, true) == OK, "ENet server listens")
	else:
		_expect(_session.join(_role, "127.0.0.1", _port) == OK, "Client starts ENet")
	await _wait(func(): return _session.players.size() == 2)
	_expect(_session.world_lab_enabled, "Server-selected Terrain3D map")
	var alpha := _by_name("alpha")
	var bravo := _by_name("bravo")
	match _role:
		"server": await _server(alpha, bravo)
		"alpha": await _alpha(alpha, bravo)
		"bravo": await _bravo(alpha, bravo)
	_session.disconnect_session()
	print("%s World Lab PvP: %d failure(s)" % [_role, _fails])
	quit(0 if _fails == 0 else 1)

func _server(alpha: ArenaNetworkAvatar, bravo: ArenaNetworkAvatar) -> void:
	var spawn := bravo.duel.get_initial_spawn().origin
	await _wait(func(): return alpha.duel.health < 100.0)
	await _wait(func(): return bravo.duel.health <= 0.0)
	var rounds := bravo.weapon.ammo.loaded
	var reserve := bravo.weapon.ammo.reserve
	var down := Time.get_ticks_msec()
	_expect(alpha.duel.eliminations == 1 and bravo.duel.deaths == 1, "Server records one kill")
	await _wait(func(): return bravo.duel.life == 2)
	var elapsed := float(Time.get_ticks_msec() - down) * 0.001
	print("RESPAWN seconds=", elapsed, " protection=", bravo.duel.protection_remaining,
		" slot=", bravo.weapon.current_slot, " ammo_before=", rounds, " ammo_after=", bravo.weapon.ammo.loaded)
	_expect(absf(elapsed - 5.0) < 0.35 and bravo.duel.protection_remaining > 2.8,
		"Server applies 5 seconds before respawn and 3 seconds of protection")
	_expect(bravo.weapon.current_slot == GunplayWeapon.Slot.SMG
		and bravo.weapon.ammo.loaded == rounds and bravo.weapon.ammo.reserve == reserve,
		"Server preserves selected SMG, magazine and reserve")
	_expect(bravo.duel.health == 100.0 and bravo.body.global_position.distance_to(spawn) < 0.3,
		"Server restores full health at Terrain3D spawn")
	var data: Object = bravo.get_parent().get_node("Terrain3D").get("data")
	var feet := bravo.body.global_position
	_expect(absf(feet.y - float(data.call("get_height", feet))) < 0.30,
		"Respawn remains above terrain")
	var health := alpha.duel.health
	await _wait(func(): return alpha.duel.health < health)
	_expect(bravo.duel.protection_remaining <= 0.0, "Firing after respawn breaks protection")
	await _wait(func(): return _session.players.is_empty())

func _alpha(local: ArenaNetworkAvatar, rival: ArenaNetworkAvatar) -> void:
	await _wait(func(): return local.duel.health < 100.0 and rival.duel.protection_remaining <= 0.0)
	var health := local.duel.health
	for attempt in 8:
		if rival.duel.health <= 0.0:
			break
		await _fire_at(local, rival)
		if attempt == 0:
			_expect(rival.duel.health < 100.0, "Confirmed damage replicated to attacker")
	_expect(rival.duel.health <= 0.0 and rival.duel.deaths == 1 and local.duel.eliminations == 1,
		"Attacker sees victim death and score")
	await process_frame
	_expect(not rival.visual.visible, "Dead avatar hidden to attacker")
	await _wait(func(): return rival.duel.life == 2 and rival.visual.visible)
	_expect(rival.duel.health == 100.0, "Attacker sees rival revived with full health")
	await _fire_at(local, rival)
	_expect(rival.duel.health == 100.0 and rival.duel.protection_remaining > 0.0,
		"Hit during protection leaves rival at full health")
	await _wait(func(): return local.duel.health < health)
	_expect(rival.confirmed_shot > 1, "Attacker receives rival return fire")
	await _wait(func(): return _session.players.size() == 1)

func _bravo(rival: ArenaNetworkAvatar, local: ArenaNetworkAvatar) -> void:
	_click(&"weapon_slot_2")
	await _wait(func(): return local.weapon.current_slot == GunplayWeapon.Slot.SMG and not local.weapon.is_drawing())
	await _wait(func(): return rival.duel.protection_remaining <= 0.0)
	await _fire_at(local, rival)
	_expect(rival.duel.health < 100.0, "Victim's opening shot damages rival")
	var camera := root.get_camera_3d()
	var stored_rounds := local.weapon.ammo.loaded
	await _wait(func(): return local.duel.health <= 0.0)
	await process_frame
	_expect(local.duel.deaths == 1 and rival.duel.eliminations == 1, "Victim sees own death and attacker score")
	_expect(is_instance_valid(camera) and root.get_camera_3d() == camera,
		"Active camera stays valid through death")
	var ordinal := local.confirmed_shot
	_click(&"fire")
	await _wait(func(): return local.duel.life == 2 and local.weapon.equipped and not local.weapon.is_drawing())
	_expect(local.confirmed_shot == ordinal and local.duel.health == 100.0, "Dead input produces no shot after respawn")
	print("CLIENT RESPAWN camera=", root.get_camera_3d(), " slot=", local.weapon.current_slot,
		" ammo_before=", stored_rounds, " ammo_after=", local.weapon.ammo.loaded,
		" protection=", local.duel.protection_remaining)
	_expect(local.weapon.current_slot == GunplayWeapon.Slot.SMG
		and local.weapon.ammo.loaded == stored_rounds,
		"Victim receives original SMG and remaining magazine")
	_expect(root.get_camera_3d() == camera, "Playable camera remains active at respawn")
	await create_timer(0.9).timeout
	await _fire_at(local, rival)
	_expect(local.duel.protection_remaining <= 0.0, "Protection drops on confirmed return fire")

func _fire_at(local: ArenaNetworkAvatar, rival: ArenaNetworkAvatar) -> void:
	local.controls.set_capture(true)
	_aim_at(local, rival.body.global_position)
	await create_timer(0.13).timeout
	var count := local.confirmed_shot
	_click(&"fire")
	await _wait(func(): return local.confirmed_shot > count)
	await create_timer(0.4).timeout
