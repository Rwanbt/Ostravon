extends "res://tests/arena_duel_probe.gd"


func _server(alpha: ArenaNetworkAvatar, bravo: ArenaNetworkAvatar) -> void:
	alpha.body.set_spawn_transform(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-6, 0.05, 12.7)))
	bravo.body.set_spawn_transform(Transform3D(Basis.IDENTITY, Vector3(-2, 0.05, 13.41)))
	alpha.duel.protection_remaining = 0.0
	bravo.duel.protection_remaining = 0.0
	var events: Array[Dictionary] = []
	alpha.weapon.fired.connect(func(result: Dictionary): events.append(result))
	await _wait(func(): return events.size() == 1)
	_expect(alpha.weapon.third_person_aim and float(events[0].get("damage", 0.0)) > 0.0
		and events[0]["weapon_slot"] == GunplayWeapon.Slot.PISTOL,
		"Server resolves the shoulder pistol through the normal damage path")
	await _wait(func(): return events.size() == 2)
	_expect(alpha.weapon.third_person_aim and float(events[1].get("damage", 0.0)) > 0.0
		and events[1]["weapon_slot"] == GunplayWeapon.Slot.SMG,
		"Server resolves shoulder P90 damage from its own geometry")
	_wall()
	var health := bravo.duel.health
	await _wait(func(): return events.size() == 3)
	_expect(events[2].get("blocked", false) and bravo.duel.health == health,
		"Shoulder view cannot bypass server-side near cover")
	await _wait(func(): return _session.players.is_empty())


func _alpha(local: ArenaNetworkAvatar, rival: ArenaNetworkAvatar) -> void:
	if _sync_file.is_empty():
		_expect(false, "Aim probe requires the launcher's synchronization path")
		return
	await _wait(func(): return absf(local.body.global_position.x + 6.0) < 0.1 and local.acknowledged > 0)
	var magazine := local.weapon.ammo_for(GunplayWeapon.Slot.SMG)
	_expect(magazine.loaded == 30 and magazine.reserve == 90, "Client starts with the authoritative P90 stock")
	var f2 := InputEventKey.new()
	f2.keycode = KEY_F2
	f2.physical_keycode = KEY_F2
	f2.pressed = true
	Input.parse_input_event(f2)
	await _wait(func(): return local.weapon.third_person_aim)
	local.body.apply_look(0.0, deg_to_rad(3.0))
	await create_timer(0.42).timeout
	var reticle := _session.get_parent().get("_reticle") as GunplaySpreadReticle
	_expect(reticle.visibility_alpha > 0.7, "F2 keeps the crosshair visible in a network duel")
	_click(&"fire")
	await _wait(func(): return local.confirmed_shot == 1)
	await process_frame
	_expect(reticle.hit_alpha > 0.0 and local.weapon.hits == 1, "Network pistol confirms a visible shoulder hitmarker")
	_click(&"weapon_slot_2")
	await _wait(func(): return local.weapon.current_slot == GunplayWeapon.Slot.SMG)
	# The switch is a draw: the trigger stays locked until the P90 is up, so the
	# shot waits for the replicated draw instead of a guessed delay.
	await _wait(func(): return not local.weapon.is_drawing())
	await create_timer(0.02).timeout
	_click(&"fire")
	await _wait(func(): return local.confirmed_shot == 2)
	await process_frame
	_expect(reticle.hit_alpha > 0.0 and local.weapon.hits == 2, "Network P90 confirms a visible shoulder hitmarker")
	_wall()
	await create_timer(0.43).timeout
	if not is_instance_valid(rival):
		_expect(false, "Victim stays connected until the cover check")
		return
	var health := rival.duel.health
	_click(&"fire")
	await _wait(func(): return local.confirmed_shot == 3)
	await process_frame
	_expect(is_instance_valid(rival) and reticle.hit_alpha == 0.0
		and local.weapon.hits == 2 and rival.duel.health == health,
		"Network HUD suppresses hitmarkers on intervening cover")
	# The victim must remain alive in the scene until the shooter finishes
	# inspecting the replica. Both launchers provide a unique shared path.
	var marker := FileAccess.open(_sync_file + "-aim-alpha-checked", FileAccess.WRITE)
	_expect(marker != null, "Shooter publishes completion of the cover check")
	if marker == null:
		return
	marker.store_line("checked")
	marker.close()
	await _wait(func(): return _session.players.size() == 1)


func _bravo(rival: ArenaNetworkAvatar, local: ArenaNetworkAvatar) -> void:
	if _sync_file.is_empty():
		_expect(false, "Aim probe requires the launcher's synchronization path")
		return
	await _wait(func(): return rival.confirmed_shot >= 3)
	_expect(local.duel.health < 100.0 and local.duel.health > 0.0,
		"Victim receives health updates from both shoulder weapons")
	# Shot confirmation alone does not mean alpha has rendered and checked
	# the hitmarker. Wait for its explicit completion, not a guessed delay.
	await _wait(func(): return FileAccess.file_exists(_sync_file + "-aim-alpha-checked") or not is_instance_valid(rival))
	_expect(FileAccess.file_exists(_sync_file + "-aim-alpha-checked") and is_instance_valid(rival),
		"Victim waits for the shooter cover check before disconnecting")


func _wall() -> void:
	var wall := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.13, 2.4, 0.65)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	wall.add_child(collision)
	_session.get_node("ArenaLab").add_child(wall)
	wall.position = Vector3(-5.65, 1.35, 12.7)
