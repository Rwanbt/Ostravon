class_name ArenaVersionGate
extends Node

## Version handshake every peer passes before it may take a player slot, and the
## health probe answered without one. The RPC signatures below are the only wire
## contract shared across versions: keep them frozen so an old or new client
## always receives a clean refusal instead of a desynchronised session.

signal admitted(id: int, nickname: String)
signal map_offered(world_lab: bool)
signal refused(reason: String)
signal probe_answered(server_version: String, channel: String, compatible: bool, players: int)

const PURPOSE_PLAY := "play"
const PURPOSE_MAP := "map"
const PURPOSE_PROBE := "probe"
const DISCONNECT_GRACE_SECONDS := 1.0

var local_version := BuildInfo.version()
var channel := ServerLaunchConfig.DEFAULT_CHANNEL
var is_server := false
var world_lab := false
## Server side: whether a player slot is still free.
var has_free_slot: Callable = func() -> bool: return true
## Server side: connected players, reported to probes so a deploy can defer.
var player_count: Callable = func() -> int: return 0
var _probe_peer: ENetMultiplayerPeer


## Compatible means the same release version; the commit may differ.
static func is_compatible(client_version: String, server_version: String) -> bool:
	return not client_version.is_empty() and client_version == server_version


func request_map() -> void:
	_hello.rpc_id(ArenaNetworkSession.SERVER_ID, local_version.get_slice("/", 0), "", PURPOSE_MAP)


func request_slot(nickname: String) -> void:
	_hello.rpc_id(ArenaNetworkSession.SERVER_ID, local_version, nickname, PURPOSE_PLAY)


## Connects without joining the match and reports through probe_answered.
func probe(address: String, port: int) -> Error:
	_probe_peer = ENetMultiplayerPeer.new()
	var result := _probe_peer.create_client(address, port, 3)
	if result != OK:
		return result
	if not multiplayer.connected_to_server.is_connected(_send_probe_hello):
		multiplayer.connected_to_server.connect(_send_probe_hello)
	multiplayer.multiplayer_peer = _probe_peer
	return OK


func close_probe() -> void:
	if multiplayer.connected_to_server.is_connected(_send_probe_hello):
		multiplayer.connected_to_server.disconnect(_send_probe_hello)
	if _probe_peer != null:
		_probe_peer.close()
		_probe_peer = null
		multiplayer.multiplayer_peer = null


func _send_probe_hello() -> void:
	_hello.rpc_id(ArenaNetworkSession.SERVER_ID, local_version, "", PURPOSE_PROBE)


@rpc("any_peer", "call_remote", "reliable")
func _hello(version: String, nickname: String, purpose: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	var release := local_version.get_slice("/", 0)
	if purpose == PURPOSE_PROBE:
		var compatible := is_compatible(version.get_slice("/", 0), release)
		_answer_probe.rpc_id(id, release, channel, compatible, player_count.call())
		_disconnect_later(id)
	elif purpose == PURPOSE_MAP and is_compatible(version, release):
		_offer_map.rpc_id(id, world_lab)
	elif purpose != PURPOSE_PLAY or not is_compatible(version, local_version):
		print("Peer %d refused: client version '%s', server version '%s'." % [id, version, local_version])
		_refuse.rpc_id(id, "Version incompatible : client %s, serveur %s." % [version, local_version])
		_disconnect_later(id)
	elif not has_free_slot.call():
		_refuse.rpc_id(id, "Serveur complet.")
		_disconnect_later(id)
	else:
		admitted.emit(id, nickname)


@rpc("authority", "call_remote", "reliable")
func _offer_map(server_world_lab: bool) -> void:
	map_offered.emit(server_world_lab)


@rpc("authority", "call_remote", "reliable")
func _refuse(reason: String) -> void:
	refused.emit(reason)


@rpc("authority", "call_remote", "reliable")
func _answer_probe(server_version: String, server_channel: String, compatible: bool,
		players: int) -> void:
	probe_answered.emit(server_version, server_channel, compatible, players)


# The refused peer usually leaves on its own; the grace delay lets the reliable
# refusal reach it before the server forces the disconnection.
func _disconnect_later(id: int) -> void:
	get_tree().create_timer(DISCONNECT_GRACE_SECONDS).timeout.connect(func():
		var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		if peer != null and multiplayer.get_peers().has(id):
			peer.disconnect_peer(id))
