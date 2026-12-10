extends "res://tests/arena_duel_probe.gd"

const SHOOTER := Vector3(-12.0, 0.05, 13.35)
const OPPONENT := Vector3(12.0, 0.05, 13.35)
const LIFT := Vector3(-6.9, 0.04, 4.9)


func _server(alpha: ArenaNetworkAvatar, bravo: ArenaNetworkAvatar) -> void:
	_place(alpha, SHOOTER)
	_place(bravo, LIFT)
	var events: Array[Dictionary] = []
	alpha.weapon.fired.connect(func(hit: Dictionary): events.append(hit))
	await _wait(func(): return bravo.body.global_position.y > 4.0)
	_expect(bravo.body.velocity.y > 0.0, "Arena lift launches the server body above the roof")
	await create_timer(0.7).timeout
	_place(bravo, OPPONENT)
	bravo.duel.protection_remaining = 0.0
	await _wait(func(): return events.size() >= 1)
	_expect(events[0].get("weapon_slot") == GunplayWeapon.Slot.SNIPER
		and float(events[0].get("distance", 0.0)) > 20.0
		and is_equal_approx(bravo.duel.health, 18.0), "Server validates the 24 m scoped hit and 82 torso damage")
	await _wait(func(): return bravo.duel.life == 2)
	_expect(events.size() == 2 and alpha.duel.eliminations == 1 and bravo.duel.deaths == 1
		and bravo.weapon.ammo_for(GunplayWeapon.Slot.SNIPER).loaded == 5,
		"Two confirmed shots eliminate once and the respawn fills sniper stock")
	await _wait(func(): return _session.players.is_empty())


func _alpha(local: ArenaNetworkAvatar, rival: ArenaNetworkAvatar) -> void:
	await _wait(func(): return local.body.global_position.distance_to(SHOOTER) < 0.3)
	_click(&"weapon_slot_3")
	await _wait(func(): return local.weapon.current_slot == GunplayWeapon.Slot.SNIPER)
	_expect(local.weapon.ammo.loaded == 5, "Third slot equips authoritative sniper ammunition")
	_action(&"aim", true)
	await _wait(func(): return local.weapon.handling.aim_fraction > 0.95 and rival.body.global_position.distance_to(OPPONENT) < 0.3)
	_aim_at(local, OPPONENT)
	await create_timer(0.25).timeout
	var reticle := _session.get_parent().get("_reticle") as GunplaySpreadReticle
	var camera := local.body.first_person_camera
	_expect(reticle.scope_alpha > 0.95 and camera.fov < 23.0,
		"Firing client sees the x4 scoped HUD and reduced FOV")
	_click(&"fire")
	await _wait(func(): return local.confirmed_shot == 1 and rival.duel.health < 100.0)
	_expect(local.weapon.hits == 1 and rival.duel.health == 18.0, "Scoped hit confirmation and health replicate")
	await create_timer(1.3).timeout
	_aim_at(local, OPPONENT)
	var recoil := local.weapon.aim_recoil
	local.body.apply_look(-deg_to_rad(recoil.y), -deg_to_rad(recoil.x))
	await create_timer(0.08).timeout
	_click(&"fire")
	await _wait(func(): return local.confirmed_shot == 2 and rival.duel.health <= 0.0)
	_action(&"aim", false)
	await _wait(func(): return reticle.scope_alpha < 0.02)
	_expect(camera.fov > 50.0, "Releasing ADS restores view and clears scope")
	await _wait(func(): return _session.players.size() == 1)


func _bravo(rival: ArenaNetworkAvatar, local: ArenaNetworkAvatar) -> void:
	await _wait(func(): return local.body.global_position.y > 3.3)
	_expect(local.body.global_position.y > 3.3, "Second client receives lift motion")
	await _wait(func(): return rival.weapon.current_slot == GunplayWeapon.Slot.SNIPER)
	var visual := rival.weapon.get_node("Visual") as GunplayWeaponVisual
	# WHY: the swap keeps the previous model drawn until the outgoing weapon has
	# finished lowering, which is now the weapon's own holster duration.
	await _wait(func(): return visual._displayed_slot == GunplayWeapon.Slot.SNIPER)
	await create_timer(0.05).timeout
	var reticle := _session.get_parent().get("_reticle") as GunplaySpreadReticle
	_expect(visual._third.name == &"SniperPreviewMount" and visual._third.is_visible_in_tree()
		and reticle.scope_alpha == 0.0, "Remote sniper model appears without a remote scope overlay")
	await _wait(func(): return local.duel.life == 2)
	_expect(local.duel.health == 100.0 and local.duel.deaths == 1 and rival.confirmed_shot == 2,
		"Victim receives sniper effects, death and full-health respawn")
