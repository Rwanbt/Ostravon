extends SceneTree

const MENU := preload("res://network/multiplayer_lab.tscn")
const WEST := Vector3(-6, 0.05, 12.7)
const EAST := Vector3(6, 0.05, 12.7)
var _session: ArenaNetworkSession
var _role := ""
var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var port := 17064
	var rtt := 0
	var jitter := 0
	var loss := 0.0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--probe="): _role = argument.trim_prefix("--probe=")
		elif argument.begins_with("--test-port="): port = int(argument.trim_prefix("--test-port="))
		elif argument.begins_with("--probe-rtt="): rtt = int(argument.trim_prefix("--probe-rtt="))
		elif argument.begins_with("--probe-jitter="): jitter = int(argument.trim_prefix("--probe-jitter="))
		elif argument.begins_with("--probe-loss="): loss = float(argument.trim_prefix("--probe-loss="))
	create_timer(23.0).timeout.connect(func():
		push_error("Projectile network probe timed out: " + _role)
		quit(1))
	var scene := MENU.instantiate()
	root.add_child(scene)
	_session = scene.get_node("Session") as ArenaNetworkSession
	_session.conditions.configure(rtt, jitter, loss)
	if _role == "server":
		_session.network_projectiles = true
		_session.spawn_protection = 0.0
		_expect(_session.host("Projectiles", port, true) == OK, "ENet server listens")
	else:
		_expect(_session.join(_role, "127.0.0.1", port) == OK, "Client starts ENet")
	await _wait(func(): return _session.players.size() == 2)
	var alpha := _by_name("alpha")
	var bravo := _by_name("bravo")
	match _role:
		"server": await _server(alpha, bravo)
		"alpha": await _alpha(alpha, bravo)
		"bravo": await _bravo(alpha, bravo)
	_session.disconnect_session()
	print("%s projectile network: %d failure(s)" % [_role, _fails])
	quit(0 if _fails == 0 else 1)


func _server(alpha: ArenaNetworkAvatar, bravo: ArenaNetworkAvatar) -> void:
	var departures: Array[Dictionary] = []
	var terminals: Array[Dictionary] = []
	alpha.weapon.fired.connect(func(event: Dictionary): departures.append(event))
	alpha.weapon.projectile_resolved.connect(func(event: Dictionary): terminals.append(event))
	alpha.body.set_spawn_transform(Transform3D(Basis(Vector3.UP, -PI * 0.5), WEST))
	bravo.body.set_spawn_transform(Transform3D(Basis(Vector3.UP, PI * 0.5), EAST))
	alpha.duel.protection_remaining = 0.0
	bravo.duel.protection_remaining = 0.0
	# Synthetic slow test profile: enough time to observe the two phases.
	var profile := alpha.weapon.config.projectile_profile
	profile.initial_speed = 20.0
	profile.gravity = 0.0
	profile.damping = 0.0
	profile.maximum_distance = 25.0
	alpha.weapon.config.spread_base = 0.0
	var initial := alpha.weapon.ammo.loaded
	await _wait(func(): return departures.size() == 1)
	_expect(departures[0].get("kind") == &"launched" and not departures[0].has("damage") and terminals.is_empty() and bravo.duel.health == 100.0, "Server departure consumes no target health")
	_expect(alpha.weapon.ammo.loaded == initial - 1, "Server spends ammunition once")
	await _wait(func(): return terminals.size() == 1)
	_expect(terminals[0].get("target") == bravo.duel.peer_id and float(terminals[0].get("damage", 0.0)) > 0.0, "Server alone resolves the delayed hit")
	_expect(alpha.weapon.hits == 1 and alpha.weapon.shots == 1, "Server accounts for one shot and one hit")
	await _wait(func(): return _session.players.is_empty())


func _alpha(local: ArenaNetworkAvatar, rival: ArenaNetworkAvatar) -> void:
	await _wait(func(): return local.body.global_position.distance_to(WEST) < 0.3 and rival.global_position.distance_to(EAST) < 0.3 and local.weapon.equipped)
	var terminals: Array[Dictionary] = []
	local.weapon.projectile_resolved.connect(func(event: Dictionary): terminals.append(event))
	var pivot := local.body.first_person_camera.get_parent() as Node3D
	var direction := (EAST + Vector3.UP * 1.24 - pivot.global_position).normalized()
	local.body.global_rotation.y = atan2(-direction.x, -direction.z)
	pivot.rotation.x = asin(direction.y)
	var event := InputEventAction.new()
	event.action = &"fire"
	event.pressed = true
	Input.parse_input_event(event)
	var released := InputEventAction.new()
	released.action = &"fire"
	Input.parse_input_event(released)
	await _wait(func(): return local.confirmed_shot == 1)
	_expect(local.projectile_ghosts.pending.size() == 1 and local.weapon.hits == 0, "Shooter predicts visual flight without claiming damage")
	await _wait(func(): return terminals.size() == 1 and rival.duel.health < 100.0)
	_expect(local.projectile_ghosts.pending.is_empty() and local.weapon.hits == 1, "Authoritative impact reconciles the visual projectile")
	_session._present_projectile(local.duel.peer_id, local.duel.life, terminals[0])
	_expect(local.weapon.hits == 1 and terminals.size() == 1, "Duplicate terminal cannot count another hit")
	await create_timer(0.35).timeout


func _bravo(rival: ArenaNetworkAvatar, local: ArenaNetworkAvatar) -> void:
	await _wait(func(): return local.duel.health < 100.0 and rival.projectile_ghosts.confirmed_terminals == 1)
	_expect(rival.confirmed_shot == 1 and rival.projectile_ghosts.pending.is_empty(), "Observer receives one departure and terminal")
	_expect(rival.weapon.hits == 0 and local.duel.health < 100.0, "Observer never applies damage locally")
	await create_timer(0.6).timeout


func _wait(predicate: Callable) -> void:
	while _session.is_running() and not predicate.call():
		await process_frame
	if not _session.is_running():
		push_error("Unexpected disconnection: " + _role)
		quit(1)
		await create_timer(1000).timeout


func _by_name(nickname: String) -> ArenaNetworkAvatar:
	for actor in _session.players.values():
		if actor.nickname == nickname:
			return actor
	return null


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		_fails += 1
		push_error("FAIL: " + message)
