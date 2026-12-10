extends SceneTree

const MENU := preload("res://network/multiplayer_lab.tscn")
const WEST_LANE := Vector3(-6, 0.05, 12.7)
const EAST_LANE := Vector3(6, 0.05, 12.7)

var _session: ArenaNetworkSession
var _fails := 0
var _role := ""
var _port := 17064
var _rtt := 0
var _jitter := 0
var _loss := 0.0
var _sync_file := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--probe="):
			_role = argument.trim_prefix("--probe=")
		if argument.begins_with("--test-port="):
			_port = int(argument.trim_prefix("--test-port="))
		if argument.begins_with("--probe-sync="):
			_sync_file = argument.trim_prefix("--probe-sync=")
		if argument.begins_with("--probe-rtt="):
			_rtt = int(argument.trim_prefix("--probe-rtt="))
		if argument.begins_with("--probe-jitter="):
			_jitter = int(argument.trim_prefix("--probe-jitter="))
		if argument.begins_with("--probe-loss="):
			_loss = float(argument.trim_prefix("--probe-loss="))
	create_timer(23.0).timeout.connect(func():
		push_error("Duel probe timed out: %s (%s)" % [_role, _session.message])
		quit(1))
	var scene := MENU.instantiate()
	root.add_child(scene)
	_session = scene.get_node("Session") as ArenaNetworkSession
	_session.conditions.configure(_rtt, _jitter, _loss)
	if _role == "server":
		_expect(_session.host("Duel", _port, true) == OK, "ENet server listens")
	else:
		_expect(_session.join(_role, "127.0.0.1", _port) == OK, "Client starts ENet")
	await _wait(func(): return _session.players.size() == 2)
	var alpha := _by_name("alpha")
	var bravo := _by_name("bravo")
	match _role:
		"server": await _server(alpha, bravo)
		"alpha": await _alpha(alpha, bravo)
		"bravo": await _bravo(alpha, bravo)
	_session.disconnect_session()
	print("%s duel: %d failure(s)" % [_role, _fails])
	quit(0 if _fails == 0 else 1)


func _server(alpha: ArenaNetworkAvatar, bravo: ArenaNetworkAvatar) -> void:
	var alpha_events: Array[Dictionary] = []
	var bravo_events: Array[Dictionary] = []
	alpha.weapon.fired.connect(func(hit: Dictionary): alpha_events.append(hit))
	bravo.weapon.fired.connect(func(hit: Dictionary): bravo_events.append(hit))
	await _wait(func(): return alpha_events.size() >= 1)
	await create_timer(0.35).timeout
	_expect(alpha_events.size() == 1 and alpha_events[0].get("blocked", false),
		"Spawn cover blocks the shot and duplicate command is ignored")
	_place(alpha, WEST_LANE)
	_place(bravo, EAST_LANE)
	await _wait(func(): return alpha_events.size() >= 2 and bravo_events.size() >= 1)
	_expect(alpha_events[1].get("target") == bravo.duel.peer_id
		and float(alpha_events[1].get("damage", -1.0)) == 0.0,
		"Spawn protection rejects a verified player impact")
	_expect(bravo_events[0].get("target") == alpha.duel.peer_id
		and bravo_events[0].get("zone") == &"torso"
		and is_equal_approx(float(bravo_events[0].get("damage", 0.0)), 25.0),
		"Reverse shot uses server hit zones and existing torso damage")
	_expect(alpha_events[0].has("command") and alpha_events[0].has("tick"),
		"Confirmed shot includes action and server tick")
	await _wait(func(): return bravo.duel.health <= 0.0)
	var down_at := Time.get_ticks_msec()
	_expect(alpha.duel.eliminations == 1 and bravo.duel.deaths == 1,
		"One lethal hit increments each server counter once")
	await _wait(func(): return bravo.duel.life == 2)
	var elapsed := float(Time.get_ticks_msec() - down_at) / 1000.0
	_expect(absf(elapsed - 3.0) < 0.20 and bravo.duel.health == 100.0
		and bravo.weapon.equipped and bravo.weapon.ammo.loaded == bravo.weapon.config.capacity(),
		"Server respawns after %.2f s at full health with a stocked pistol" % elapsed)
	_expect(bravo.body.global_position.distance_to(Vector3(16.8, 0.05, 5.0)) < 0.12,
		"Respawn restores the assigned arena spawn")
	await _wait(func(): return _session.players.size() == 0)
	await process_frame
	_expect(_session.get_node("ArenaLab").get_children().filter(
		func(node: Node): return node is ArenaNetworkAvatar).is_empty(),
		"Both duel characters are removed on exit")


func _alpha(local: ArenaNetworkAvatar, rival: ArenaNetworkAvatar) -> void:
	await _wait(func(): return local.weapon.equipped and rival.weapon.equipped)
	var first := local.weapon.get_node("Visual") as GunplayWeaponVisual
	var third := rival.weapon.get_node("Visual") as GunplayWeaponVisual
	await _wait(func(): return is_instance_valid(first._first) and is_instance_valid(third._third))
	await process_frame
	_expect(first._first.is_visible_in_tree() and third._third.is_visible_in_tree(),
		"Local viewmodel and rival's held pistol are both visible")
	_aim_at(local, rival.body.global_position)
	_click(&"fire")
	await _wait(func(): return local.confirmed_shot == 1)
	_session._receive_weapon_action.rpc_id(1, local.duel.life, _session._send_action,
		GunplayWeaponInput.Action.FIRE, _session._send_sequence)
	await _wait(func(): return local.body.global_position.distance_to(WEST_LANE) < 0.3)
	_expect(local.confirmed_shot == 1 and rival.duel.health == 100.0,
		"Cover and duplicate command replicate no extra hit or shot")
	_aim_at(local, EAST_LANE)
	_click(&"fire")
	await _wait(func(): return local.confirmed_shot == 2 and local.duel.health < 100.0)
	_expect(is_equal_approx(local.duel.health, 75.0) and rival.duel.health == 100.0,
		"Both snapshots agree on protected and unprotected impacts")
	await _check_equipment_and_reload(local, rival)
	await _finish_duel(local, rival)


func _check_equipment_and_reload(local: ArenaNetworkAvatar, rival: ArenaNetworkAvatar) -> void:
	_click(&"holster_weapon")
	await _wait(func(): return not local.weapon.equipped)
	_click(&"fire")
	await create_timer(0.25).timeout
	_expect(local.confirmed_shot == 2, "Server refuses a shot while holstered")
	_click(&"weapon_slot_1")
	await _wait(func(): return local.weapon.equipped)
	var loaded := local.weapon.ammo.loaded
	var reserve := local.weapon.ammo.reserve
	_action(&"aim", true)
	_click(&"reload")
	await _wait(func(): return local.weapon.reload_remaining > 0.0)
	_click(&"reload")
	# Force a movement correction while the server reload is running.
	var previous_corrections := local.prediction.corrections
	var shots_before_reload := local.confirmed_shot
	local.body.global_position += Vector3.UP * 0.25
	_expect(local.weapon.ammo.loaded == loaded, "Reload begins without transferring rounds early")
	await _wait(func(): return local.weapon.reload_remaining <= 0.0 and local.weapon.handling.aim_fraction > 0.8)
	_expect(local.weapon.ammo.loaded == local.weapon.config.capacity()
		and local.weapon.ammo.loaded + local.weapon.ammo.reserve == loaded + reserve,
		"One server reload conserves rounds and resumes held ADS")
	_expect(local.prediction.corrections > previous_corrections and local.confirmed_shot == shots_before_reload,
		"Reconciling during reload does not generate another shot")
	_expect(rival.confirmed_shot == 1, "Reverse shot effect is delivered once")


func _finish_duel(local: ArenaNetworkAvatar, rival: ArenaNetworkAvatar) -> void:
	for shot in range(6):
		if rival.duel.health <= 0.0:
			break
		_aim_at(local, EAST_LANE)
		var count := local.confirmed_shot
		_click(&"fire")
		if shot == 0:
			_click(&"fire")
		await _wait(func(): return local.confirmed_shot > count)
		await create_timer(0.27).timeout
		if shot == 0:
			_expect(local.confirmed_shot == count + 1, "Server rejects a second tap above the pistol fire rate")
	_expect(local.duel.eliminations == 1 and rival.duel.health <= 0.0 and rival.duel.deaths == 1,
		"Health, death and score synchronize on the attacker")
	_action(&"aim", false)
	await _wait(func(): return _session.players.size() == 1)
	_expect(_session.players.has(_session.local_id), "Remote departure leaves the other duelist active")


func _bravo(rival: ArenaNetworkAvatar, local: ArenaNetworkAvatar) -> void:
	await _wait(func(): return rival.confirmed_shot == 2)
	_expect(local.duel.health == 100.0, "Protected duelist keeps full health")
	_aim_at(local, WEST_LANE)
	_click(&"fire")
	await _wait(func(): return local.confirmed_shot == 1 and rival.duel.health < 100.0)
	_expect(is_equal_approx(rival.duel.health, 75.0), "Reverse shot updates the remote health")
	await _wait(func(): return local.duel.health <= 0.0)
	_click(&"fire")
	_expect(local.prediction.pending_commands == 0, "Death clears pending movement predictions")
	_expect(local.duel.deaths == 1 and rival.duel.eliminations == 1,
		"Death and elimination counters also synchronize on the victim")
	await _wait(func(): return local.duel.life == 2 and local.weapon.equipped)
	# The respawn re-selects the pistol, which is a draw: the trigger stays locked
	# until the weapon is up, so the shot below must wait for it.
	await _wait(func(): return not local.weapon.is_drawing())
	_expect(local.confirmed_shot == 1 and local.duel.protection_remaining > 1.0
		and local.weapon.ammo.loaded == local.weapon.config.capacity(),
		"No dead shot fires after respawn; protection and stock are restored")
	_click(&"fire")
	await _wait(func(): return local.confirmed_shot == 2 and local.duel.protection_remaining <= 0.0)
	_expect(local.duel.health == 100.0, "Firing cancels spawn protection without self-damage")


func _place(actor: ArenaNetworkAvatar, at: Vector3) -> void:
	var basis := Basis(Vector3.UP, signf(at.x) * PI * 0.5)
	actor.body.set_spawn_transform(Transform3D(basis, at))
	actor.duel.protection_remaining = 2.0


func _aim_at(actor: ArenaNetworkAvatar, point: Vector3) -> void:
	var pivot := actor.body.first_person_camera.get_parent() as Node3D
	var target := (point + Vector3.UP * 1.24 - pivot.global_position).normalized()
	actor.body.global_rotation.y = atan2(-target.x, -target.z)
	pivot.rotation.x = asin(target.y)


func _click(action: StringName) -> void:
	_action(action, true)
	_action(action, false)


func _action(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)


func _wait(predicate: Callable) -> void:
	while _session.is_running() and not predicate.call():
		await process_frame
	if not _session.is_running():
		push_error("Duel disconnected before the expected state: " + _role)
		quit(1)
		await create_timer(1000).timeout


func _by_name(nickname: String) -> ArenaNetworkAvatar:
	for actor in _session.players.values():
		if actor.nickname == nickname:
			return actor
	return null


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("PASS: ", label)
	else:
		_fails += 1
		push_error("FAIL: " + label)
