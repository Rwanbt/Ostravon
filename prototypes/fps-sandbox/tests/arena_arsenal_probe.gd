extends "res://tests/arena_duel_probe.gd"


func _server(alpha: ArenaNetworkAvatar, bravo: ArenaNetworkAvatar) -> void:
	var events: Array[Dictionary] = []
	var times: Array[float] = []
	alpha.weapon.fired.connect(func(hit: Dictionary):
		events.append(hit)
		times.append(alpha.weapon.elapsed))
	await _wait(func(): return events.size() >= 5 and alpha.weapon.reload_remaining > 0.0)
	var burst := float(events.size() - 1) / maxf(times.back() - times.front(), 0.01)
	_expect(absf(burst - 12.5) < 0.45 and events[0]["weapon_slot"] == GunplayWeapon.Slot.SMG
		and events[0].get("blocked", false), "Server-owned P90 burst delivers %.2f rounds/s and respects cover" % burst)
	_expect(alpha.weapon.ammo.loaded == 30 - events.size()
		and alpha.weapon.ammo_for(GunplayWeapon.Slot.PISTOL).loaded == 12,
		"Server sees exactly one P90 round per confirmed shot and an untouched pistol")
	await _wait(func(): return alpha.weapon.reload_remaining <= 0.0)
	_expect(alpha.weapon.ammo.loaded == 30 and alpha.weapon.ammo.reserve == 90 - events.size(),
		"Authoritative P90 reload transfers rounds once")
	_place(alpha, WEST_LANE)
	_place(bravo, EAST_LANE)
	alpha.duel.protection_remaining = 0.0
	bravo.duel.protection_remaining = 0.0
	await _wait(func(): return bravo.duel.health < 100.0)
	_expect(is_equal_approx(bravo.duel.health, 84.0)
		and is_equal_approx(float(events.back().get("damage", 0.0)), 16.0)
		and events.back().has("tick"), "P90 deals 16 torso damage on the server")
	await _wait(func(): return bravo.duel.life == 2)
	_expect(alpha.duel.eliminations == 1 and bravo.duel.deaths == 1
		and bravo.weapon.current_slot == GunplayWeapon.Slot.PISTOL
		and bravo.weapon.ammo_for(GunplayWeapon.Slot.SMG).loaded == 30,
		"P90 elimination increments once and respawn restocks both weapons")
	await _wait(func(): return _session.players.is_empty())


func _alpha(local: ArenaNetworkAvatar, rival: ArenaNetworkAvatar) -> void:
	await _wait(func(): return local.weapon.equipped)
	_click(&"weapon_slot_2")
	await _wait(func(): return local.weapon.current_slot == GunplayWeapon.Slot.SMG)
	var corrections := local.prediction.corrections
	_action(&"fire", true)
	await _wait(func(): return local.confirmed_shot >= 2)
	local.body.global_position += Vector3.UP * 0.45
	await _wait(func(): return local.confirmed_shot >= 6)
	_action(&"fire", false)
	await create_timer(0.35).timeout
	var count := local.confirmed_shot
	await create_timer(0.20).timeout
	_expect(local.confirmed_shot == count and local.weapon.ammo.loaded == 30 - count,
		"Trigger release stops at %d confirmed shots and %d rounds left" % [count, local.weapon.ammo.loaded])
	_expect(local.prediction.corrections > corrections,
		"Client reconciles the imposed error during firearm use (%d → %d)" % [corrections, local.prediction.corrections])
	var saved := local.weapon.ammo.loaded
	_click(&"weapon_slot_1")
	await _wait(func(): return local.weapon.current_slot == GunplayWeapon.Slot.PISTOL)
	_expect(local.weapon.ammo.loaded == 12, "Key 1 switches to the independent pistol magazine")
	_click(&"weapon_slot_2")
	await _wait(func(): return local.weapon.current_slot == GunplayWeapon.Slot.SMG)
	_expect(local.weapon.ammo.loaded == saved, "Selecting the P90 restores its previous ammunition")
	_click(&"reload")
	await _wait(func(): return local.weapon.reload_remaining > 0.0)
	_expect(local.weapon.reload_duration == 2.0 and local.weapon.ammo.loaded == saved,
		"P90 reload timing and ammunition are replicated")
	await _wait(func(): return local.body.global_position.distance_to(WEST_LANE) < 0.25)
	_action(&"aim", true)
	await _wait(func(): return local.weapon.handling.aim_fraction > 0.90)
	await _single_compensated_shot(local)
	await _wait(func(): return rival.duel.health < 100.0)
	_expect(is_equal_approx(rival.duel.health, 84.0), "P90 torso impact updates the other player's health")
	for shot in range(10):
		if rival.duel.health <= 0.0:
			break
		await _single_compensated_shot(local)
		await create_timer(0.13).timeout
	_expect(rival.duel.health <= 0.0 and local.duel.eliminations == 1,
		"P90 completes the network duel")
	_action(&"aim", false)
	await _wait(func(): return _session.players.size() == 1)


func _bravo(rival: ArenaNetworkAvatar, local: ArenaNetworkAvatar) -> void:
	await _wait(func(): return rival.weapon.current_slot == GunplayWeapon.Slot.SMG and rival.weapon.equipped)
	# WHY: the visual keeps the previous model drawn until the outgoing weapon has
	# finished lowering, which is now the weapon's own holster duration.
	var visual := rival.weapon.get_node("Visual") as GunplayWeaponVisual
	await _wait(func(): return visual._displayed_slot == GunplayWeapon.Slot.SMG)
	await create_timer(0.05).timeout
	_expect(visual._third.name == &"P90Mount" and visual._third.is_visible_in_tree()
		and is_instance_valid(visual._third.find_child("AnimationPlayer", true, false)),
		"Remote peer shows the animated P90 in its hands")
	await _wait(func(): return local.duel.health <= 0.0)
	_expect(local.duel.deaths == 1 and rival.duel.eliminations == 1,
		"Both score counters replicate after a P90 elimination")
	await _wait(func(): return local.duel.life == 2 and local.weapon.equipped)
	_expect(local.duel.health == 100.0 and local.weapon.current_slot == GunplayWeapon.Slot.PISTOL
		and local.weapon.ammo_for(GunplayWeapon.Slot.SMG).loaded == 30,
		"Victim receives full health and the restocked arsenal on respawn")


func _single_compensated_shot(local: ArenaNetworkAvatar) -> void:
	var after := local.confirmed_shot
	_aim_at(local, EAST_LANE)
	var recoil := local.weapon.aim_recoil
	local.body.apply_look(-deg_to_rad(recoil.y), -deg_to_rad(recoil.x))
	_click(&"fire")
	await _wait(func(): return local.confirmed_shot > after)
