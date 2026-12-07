class_name ServerProbe
extends Node

## Headless health check: connects, compares versions, never takes a player
## slot. Exit code 0 only when the server answers with a compatible version.

const TIMEOUT_SECONDS := 8.0
const RESULT_PREFIX := "PROBE"

var _answered := false
var _healthy := false


func run(gate: ArenaVersionGate, address: String, port: int) -> bool:
	if gate.probe(address, port) != OK:
		print("%s FAIL cannot open a connection to %s:%d" % [RESULT_PREFIX, address, port])
		return false
	gate.probe_answered.connect(_on_answer.bind(gate.local_version, "%s:%d" % [address, port]))
	var deadline := Time.get_ticks_msec() + int(TIMEOUT_SECONDS * 1000.0)
	while not _answered and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if not _answered:
		print("%s FAIL no answer from %s:%d within %.0f s" % [RESULT_PREFIX, address, port, TIMEOUT_SECONDS])
	gate.probe_answered.disconnect(_on_answer)
	return _healthy


func _on_answer(server_version: String, channel: String, compatible: bool, players: int,
		client_version: String, target: String) -> void:
	print("%s %s server=%s channel=%s players=%d client=%s target=%s" % [RESULT_PREFIX,
		"OK" if compatible else "FAIL incompatible", server_version, channel, players,
		client_version, target])
	_answered = true
	_healthy = compatible
