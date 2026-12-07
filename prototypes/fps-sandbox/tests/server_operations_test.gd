extends SceneTree

## Operations contract of the dedicated server: launch configuration, version
## handshake (incompatible clients are refused cleanly), a health probe that never
## needs a player slot, and the tick-time percentiles. Server and clients run in
## one process, each under its own SceneMultiplayer branch.

const PORT := 17695
const LOOPBACK := "127.0.0.1"
const WAIT_FRAMES := 600

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(60.0).timeout.connect(func():
		push_error("Server operations test timed out.")
		quit(1))
	_check_launch_config()
	_check_version_rule()
	_check_tick_statistics()
	var server := _mount("Server")
	_expect(server.host("", PORT, true) == OK, "Dedicated server listens")
	await _check_incompatible_client_is_refused()
	await _check_compatible_client_is_admitted(server)
	await _check_probe_ignores_player_slots(server)
	print("Server operations: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_launch_config() -> void:
	var defaults := ServerLaunchConfig.parse(PackedStringArray(), {})
	_expect(defaults.port == ArenaNetworkSession.DEFAULT_PORT and defaults.channel == "local"
		and not defaults.is_probe() and defaults.error.is_empty(), "Launch config defaults")
	var from_environment := ServerLaunchConfig.parse(PackedStringArray(),
		{"OSTRAVON_PORT": "7001", "OSTRAVON_CHANNEL": "stable", "OSTRAVON_RELEASE": "v1-abc"})
	_expect(from_environment.port == 7001 and from_environment.channel == "stable"
		and from_environment.release == "v1-abc", "Launch config reads the environment")
	var overridden := ServerLaunchConfig.parse(PackedStringArray(["--port=7000", "--channel=dev"]),
		{"OSTRAVON_PORT": "7001", "OSTRAVON_CHANNEL": "stable"})
	_expect(overridden.port == 7000 and overridden.channel == "dev", "Arguments override the environment")
	_expect(not ServerLaunchConfig.parse(PackedStringArray(["--port=70000"]), {}).error.is_empty(),
		"Out-of-range port is an error")
	_expect(not ServerLaunchConfig.parse(PackedStringArray(), {"OSTRAVON_PORT": "abc"}).error.is_empty(),
		"Malformed environment port is an error")
	var spaced := ServerLaunchConfig.parse(PackedStringArray(["--probe", "server.example:7001"]), {})
	_expect(spaced.probe_address == "server.example" and spaced.probe_port == 7001, "--probe host:port")
	var joined := ServerLaunchConfig.parse(PackedStringArray(["--probe=127.0.0.1:7000"]), {})
	_expect(joined.probe_address == LOOPBACK and joined.probe_port == 7000, "--probe=host:port")
	_expect(not ServerLaunchConfig.parse(PackedStringArray(["--probe", "nohost"]), {}).error.is_empty(),
		"Probe target without port is an error")
	_expect(not ServerLaunchConfig.parse(PackedStringArray(["--probe=alpha"]), {}).is_probe(),
		"Network test roles are not health probes")


func _check_version_rule() -> void:
	_expect(ArenaVersionGate.is_compatible("0.6.4.2", "0.6.4.2"), "Same version is compatible")
	_expect(not ArenaVersionGate.is_compatible("0.6.4.1", "0.6.4.2"), "Other version is incompatible")
	_expect(not ArenaVersionGate.is_compatible("", ""), "Empty version is incompatible")
	_expect(BuildInfo.version() == ProjectSettings.get_setting("application/config/version"),
		"Build version comes from project.godot")


func _check_tick_statistics() -> void:
	var monitor := ServerTickMonitor.new()
	for value in range(1, 101):
		monitor.record(float(value))
	var stats := monitor.summary()
	_expect(stats["p50"] == 50.0 and stats["p95"] == 95.0 and stats["p99"] == 99.0
		and stats["max"] == 100.0 and stats["samples"] == 100, "Nearest-rank percentiles")
	_expect(not ServerTickMonitor.within_budget(stats), "Slow ticks exceed the budget")
	_expect(ServerTickMonitor.within_budget({"p95": 12.0, "p99": 16.6}), "Budget limits are inclusive")
	_expect(ServerTickMonitor.format_report(stats).begins_with("TICK_STATS p50_ms=50.000"),
		"Report line is machine-readable")
	for value in ServerTickMonitor.WINDOW_TICKS:
		monitor.record(1.0)
	_expect(monitor.summary()["max"] == 1.0, "Window forgets old samples")
	monitor.free()


func _check_incompatible_client_is_refused() -> void:
	var client := _mount("OldClient")
	client.version_gate.local_version = "0.0.0-incompatible"
	var reasons: Array[String] = []
	client.version_gate.refused.connect(func(reason: String): reasons.append(reason))
	_expect(client.join("old", LOOPBACK, PORT) == OK, "Incompatible client connects to ENet")
	await _wait_until(func() -> bool: return not client.is_running())
	_expect(reasons.size() == 1 and reasons[0].begins_with("Version incompatible"),
		"Incompatible client receives a version refusal: %s" % [reasons])
	_expect(client.message.begins_with("Version incompatible"), "Refusal is shown to the player")
	_expect(_server().players.is_empty(), "Refused client never gets a player slot")


func _check_compatible_client_is_admitted(server: ArenaNetworkSession) -> void:
	var client := _mount("Client")
	_expect(client.join("current", LOOPBACK, PORT) == OK, "Compatible client connects")
	await _wait_until(func() -> bool: return client.local_id != 0)
	_expect(server.players.size() == 1 and client.local_id != 0, "Compatible client is admitted")


func _check_probe_ignores_player_slots(server: ArenaNetworkSession) -> void:
	server.version_gate.has_free_slot = func() -> bool: return false
	var full := _mount("LateClient")
	var reasons: Array[String] = []
	full.version_gate.refused.connect(func(reason: String): reasons.append(reason))
	full.join("late", LOOPBACK, PORT)
	await _wait_until(func() -> bool: return not full.is_running())
	_expect(reasons == ["Serveur complet."], "Full server refuses a player cleanly")
	var probe_host := _mount("Probe")
	var answers: Array = []
	probe_host.version_gate.probe_answered.connect(
		func(version: String, channel: String, ok: bool, players: int):
			answers.append([version, channel, ok, players]))
	_expect(probe_host.version_gate.probe(LOOPBACK, PORT) == OK, "Probe opens a connection")
	await _wait_until(func() -> bool: return not answers.is_empty())
	_expect(answers.size() == 1 and answers[0][2] == true and answers[0][0] == BuildInfo.version()
		and answers[0][3] == 1,
		"Probe gets a compatible answer while every slot is taken: %s" % [answers])
	_expect(server.players.size() == 1, "Probe never takes a player slot")
	probe_host.version_gate.close_probe()


func _mount(branch_name: String) -> ArenaNetworkSession:
	var branch := Node.new()
	branch.name = branch_name
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var session := ArenaNetworkSession.new()
	session.name = "Session"
	branch.add_child(session)
	return session


func _server() -> ArenaNetworkSession:
	return root.get_node("Server/Session") as ArenaNetworkSession


func _wait_until(condition: Callable) -> void:
	for frame in WAIT_FRAMES:
		if condition.call():
			return
		await process_frame


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + label)
	else:
		print("PASS: " + label)
	return condition
