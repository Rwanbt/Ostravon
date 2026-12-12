class_name ArenaNetworkSession
extends Node

signal status_changed

const DEFAULT_PORT := 7000
const SERVER_ID := 1
const MAX_PLAYERS := 2
## ENet connections kept beyond the player slots so a health probe always gets in.
const PROBE_PEER_SLOTS := 2
const SNAPSHOT_TICKS := 3
# Covers the command delivery gaps observed on local multiclient runs.
const COMMAND_TIMEOUT_MS := 425
const PING_HISTORY := 128
const ACTION_LIMIT := 8
# The server simulates each command once, in order, as the client predicted.
# After a delivery gap it catches up a few commands per tick; a backlog past
# half a second is trimmed (press counters keep their edges).
const COMMANDS_PER_TICK := 3
# Each command packet repeats the latest commands, so the server fills the
# holes left by lost unreliable packets instead of skipping inputs.
const COMMAND_REDUNDANCY := 8
const WIRE_TYPES: Array[int] = [TYPE_INT, TYPE_VECTOR2, TYPE_VECTOR2, TYPE_BOOL, TYPE_BOOL,
	TYPE_VECTOR4I, TYPE_INT, TYPE_BOOL, TYPE_BOOL, TYPE_BOOL, TYPE_BOOL, TYPE_INT, TYPE_INT]
const COMMAND_BACKLOG := 30
# Server ticks of credit a player may bank while waiting, to catch up after a
# delivery gap. Bounds the extra speed a client gains by sending faster.
const CATCH_UP_TICKS := 15

@export_range(1.0, 1000.0) var maximum_health := 100.0
@export_range(0.1, 60.0) var respawn_delay := 3.0
@export_range(0.0, 15.0) var spawn_protection := 2.0
const ARENA := preload("res://labs/arena_lab/arena_lab.tscn")
const WORLD_LAB := "res://labs/world_lab_v02/world_lab_v02.tscn"
const WORLD_LAB_MANIFEST := "res://labs/world_lab_v02/placement_manifest_v02.json"
const WORLD_LAB_PROTOCOL := "world-lab-2"
const WORLD_LAB_RESPAWN_DELAY := 5.0
const WORLD_LAB_SPAWN_PROTECTION := 3.0

var world_lab_enabled := false

class SnapshotClock extends Node:
	var session: ArenaNetworkSession

	func _physics_process(_delta: float) -> void:
		session._send_snapshots()


class Command:
	var sequence: int
	var direction: Vector2
	var yaw: float
	var sprint: bool
	var crouch: bool
	## Cumulative crouch, jump, prone and dodge presses; a rise means a new edge.
	var presses := Vector4i.ZERO
	var last_consumed := Vector4i.ZERO
	var arrival_ms: int
	var pitch: float
	var aiming: bool
	var trigger_held: bool
	var third_person: bool
	var life: int
	var last_action: int
	var action_life: int
	var captured: bool
	var lean_side := 0
	var shoulder_side := 1
	var actions: Array[Array] = []
	var pending: Array[Array] = []
	var received_sequence: int
	var received_presses := Vector4i.ZERO
	## Server ticks this player may still simulate; earned from the server clock.
	var credit := 0.0
	var discard_edges := false
	## Commands simulated so far, for diagnostics and tests.
	var simulated := 0

var players: Dictionary[int, ArenaNetworkAvatar] = {}
var message := "Hors ligne"
var role := ""
var local_id := 0
var latency_ms := -1
var snapshot_interval_ms := 0.0
var simulation_hz := 0.0
var legacy_network := false
## Experimental server-owned mode; clients cannot choose or change it.
var network_projectiles := false
var conditions := ArenaNetworkConditions.new()
var version_gate := ArenaVersionGate.new()
var _clock_start := 0
var _clock_tick := 0
var _received_at := 0
var _send_action := 0
var _required_view_sequence := 0

var _authority := false
var _dedicated := false
var _peer: ENetMultiplayerPeer
var _arena: Node3D
var _nickname := ""
var _commands: Dictionary[int, Command] = {}
var _tick := 0
var _last_snapshot := 0
var _send_sequence := 0
var _send_presses := Vector4i.ZERO
var _recent_commands: Array[Array] = []
var _sent_times: Dictionary[int, int] = {}


func _ready() -> void:
	process_physics_priority = -5
	var clock := SnapshotClock.new()
	clock.session = self
	clock.process_physics_priority = 30
	add_child(clock)
	version_gate.name = "VersionGate"
	version_gate.admitted.connect(_register)
	version_gate.map_offered.connect(_accept_map)
	version_gate.refused.connect(disconnect_session)
	version_gate.has_free_slot = func() -> bool: return players.size() < MAX_PLAYERS
	version_gate.player_count = func() -> int: return players.size()
	add_child(version_gate)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): disconnect_session("Serveur inaccessible."))
	multiplayer.server_disconnected.connect(func(): disconnect_session("Connexion au serveur fermée."))
	multiplayer.peer_disconnected.connect(_on_peer_left)


func host(nickname: String, port: int, dedicated: bool = false) -> Error:
	if is_running():
		return ERR_ALREADY_IN_USE
	var peer := ENetMultiplayerPeer.new()
	var result := peer.create_server(port,
		(MAX_PLAYERS if dedicated else MAX_PLAYERS - 1) + PROBE_PEER_SLOTS, 3)
	if result != OK:
		_set_status("Impossible d’ouvrir le port UDP %d (%s)." % [port, error_string(result)])
		return result
	_dedicated = dedicated
	version_gate.is_server = true
	if not _start(peer, nickname, true):
		peer.close()
		version_gate.is_server = false
		return ERR_CANT_CREATE
	role = "Serveur dédié" if dedicated else "Hôte"
	_set_status("Écoute sur le port UDP %d." % port)
	if not dedicated:
		_register(SERVER_ID, _nickname)
	return OK


func join(nickname: String, address: String, port: int) -> Error:
	if is_running():
		return ERR_ALREADY_IN_USE
	var peer := ENetMultiplayerPeer.new()
	var result := peer.create_client(address, port, 3)
	if result != OK:
		_set_status("Connexion impossible (%s)." % error_string(result))
		return result
	if not _start(peer, nickname, false):
		peer.close()
		return ERR_CANT_CREATE
	role = "Client"
	_set_status("Connexion à %s:%d…" % [address, port])
	get_tree().create_timer(8.0).timeout.connect(func():
		if _peer == peer and local_id == 0:
			disconnect_session("Aucune réponse du serveur. Vérifie l’adresse et le port UDP.")
	)
	return OK


func _start(peer: ENetMultiplayerPeer, nickname: String, authority: bool) -> bool:
	if authority and not _load_map():
		return false
	_peer = peer
	_authority = authority
	_nickname = nickname.strip_escapes().strip_edges().left(24)
	if _nickname.is_empty():
		_nickname = "Joueur"
	multiplayer.multiplayer_peer = _peer
	return true


func _load_map() -> bool:
	var map: PackedScene = load(WORLD_LAB) if world_lab_enabled else ARENA
	if map == null:
		_set_status("Impossible de charger la carte.")
		return false
	_arena = map.instantiate() as Node3D
	_arena.call("configure_network_mode")
	add_child(_arena)
	if world_lab_enabled and not _arena.get("network_ready"):
		_arena.free()
		_arena = null
		_set_status("Impossible d’initialiser le World Lab.")
		return false
	return true


func select_world_lab(enabled: bool) -> void:
	world_lab_enabled = enabled
	version_gate.world_lab = enabled
	version_gate.local_version = BuildInfo.version()
	if enabled:
		version_gate.local_version += "/%s/%s" % [
			WORLD_LAB_PROTOCOL, FileAccess.get_sha256(WORLD_LAB_MANIFEST)]


func _accept_map(server_world_lab: bool) -> void:
	if not is_running() or _authority or _arena != null:
		return
	select_world_lab(server_world_lab)
	if not _load_map():
		disconnect_session(message)
		return
	version_gate.request_slot(_nickname)
	_set_status("Carte chargée. Attribution du spawn…")


func disconnect_session(reason: String = "Déconnecté.") -> void:
	if _peer == null:
		return
	var closing := _peer
	_peer = null
	closing.close()
	multiplayer.multiplayer_peer = null
	if is_instance_valid(_arena):
		_arena.free()
	_arena = null
	players.clear()
	_commands.clear()
	_sent_times.clear()
	_send_action = 0
	_required_view_sequence = 0
	snapshot_interval_ms = 0.0
	_received_at = 0
	_clock_start = 0
	_clock_tick = 0
	simulation_hz = 0.0
	conditions.clear()
	_authority = false
	_dedicated = false
	version_gate.is_server = false
	_tick = 0
	_last_snapshot = 0
	_send_sequence = 0
	_send_presses = Vector4i.ZERO
	_recent_commands.clear()
	local_id = 0
	latency_ms = -1
	role = ""
	_set_status(reason)


func is_running() -> bool:
	return _peer != null


func _on_connected() -> void:
	if not is_running():
		return
	version_gate.request_map()
	_set_status("Connexion établie. Chargement de la carte…")


func _register(id: int, nickname: String) -> void:
	if players.has(id) or players.size() >= MAX_PLAYERS:
		return
	var slot := 0
	for avatar in players.values():
		if avatar.slot == 0:
			slot = 1
			break
	var display := nickname.strip_escapes().strip_edges().left(24)
	if display.is_empty():
		display = "Joueur"
	if id != SERVER_ID:
		for existing in players:
			var avatar := players[existing]
			_spawn_peer.rpc_id(id, existing, avatar.nickname, avatar.slot)
	_spawn_peer(id, display, slot)
	_commands[id] = Command.new()
	for recipient in players:
		if recipient != SERVER_ID:
			_spawn_peer.rpc_id(recipient, id, display, slot)


@rpc("authority", "call_remote", "reliable")
func _spawn_peer(id: int, nickname: String, slot: int) -> void:
	if players.has(id) or _arena == null:
		return
	var spawn: Transform3D
	if world_lab_enabled:
		spawn = _arena.call("network_spawn", slot)
	else:
		var marker_path := "Spawns/West" if slot == 0 else "Spawns/East"
		spawn = (_arena.get_node(marker_path) as Marker3D).global_transform
	var actor := ArenaNetworkAvatar.new()
	actor.name = str(id)
	actor.nickname = nickname
	actor.slot = slot
	_arena.add_child(actor)
	var local := multiplayer.get_unique_id() == id
	var rules := Vector3(maximum_health, respawn_delay, spawn_protection)
	if world_lab_enabled:
		rules.y = WORLD_LAB_RESPAWN_DELAY
		rules.z = WORLD_LAB_SPAWN_PROTECTION
	actor.setup(spawn, _authority, local, not _dedicated, rules, not legacy_network)
	actor.duel.preserve_network_loadout = world_lab_enabled
	players[id] = actor
	if _authority:
		actor.weapon.fired.connect(_on_confirmed_shot.bind(id))
		if network_projectiles:
			var manager := LabProjectileManager.new()
			manager.name = "AuthoritativeProjectiles"
			manager.enabled = true
			manager.debug_trajectories = false
			manager.render_enabled = not _dedicated
			manager.process_physics_priority = 12
			actor.add_child(manager)
			actor.weapon.attach_lab_projectiles(manager)
			actor.weapon.projectile_resolved.connect(_on_confirmed_projectile.bind(id))
	if local:
		local_id = id
		actor.controls.move_sampled.connect(_submit_local)
		actor.weapon_input.action_requested.connect(_submit_weapon_action)
		_set_status("En jeu.")
	else:
		status_changed.emit()


func _on_peer_left(id: int) -> void:
	if not _authority or not players.has(id):
		return
	_despawn_peer(id)
	_commands.erase(id)
	# ENet may report several departing peers during the same poll.
	_broadcast_departure.call_deferred(id, _peer)


func _broadcast_departure(id: int, peer: ENetMultiplayerPeer) -> void:
	if _peer != peer:
		return
	for recipient in multiplayer.get_peers():
		# Both clients may leave in the same poll; skip one already closing.
		if players.has(recipient) and _is_connected(recipient):
			_despawn_peer.rpc_id(recipient, id)


@rpc("authority", "call_remote", "reliable")
func _despawn_peer(id: int) -> void:
	var actor := players.get(id) as ArenaNetworkAvatar
	if actor == null:
		return
	players.erase(id)
	actor.get_parent().remove_child(actor)
	actor.queue_free()
	status_changed.emit()


func _submit_local(direction: Vector2, sprint: bool, crouch: bool, presses: int) -> void:
	if not players.has(local_id):
		return
	_send_sequence += 1
	var tapped := bool(presses & LocalFpsInput.Press.CROUCH)
	var jump := bool(presses & LocalFpsInput.Press.JUMP)
	var prone := bool(presses & LocalFpsInput.Press.PRONE)
	var dodge := bool(presses & LocalFpsInput.Press.DODGE)
	_send_presses += Vector4i(int(tapped), int(jump), int(prone), int(dodge))
	var actor := players[local_id]
	var look := Vector2(actor.body.global_rotation.y, actor.look_pitch())
	var captured := actor.controls.is_captured()
	var aiming := actor.weapon_input.aiming and captured
	var trigger_held := actor.weapon_input.trigger_held and captured
	var third_person := actor.weapon.third_person_aim
	var lean_side := actor.controls.lean_side if captured else 0
	var shoulder_side := actor.controls.shoulder_side
	if _authority:
		_accept_command(local_id, _send_sequence, direction, look, sprint, crouch,
			_send_presses, actor.duel.life, aiming, captured, trigger_held, third_person, lean_side, shoulder_side)
	else:
		_sent_times[_send_sequence] = Time.get_ticks_msec()
		_sent_times.erase(_send_sequence - PING_HISTORY)
		if actor.prediction != null and actor.duel.health > 0.0:
			actor.prediction.advance(_send_sequence, [direction, look, sprint, crouch, tapped, jump, prone, dodge, lean_side],
				1.0 / float(Engine.physics_ticks_per_second))
		_recent_commands.append([_send_sequence, direction, look, sprint, crouch,
			_send_presses, actor.duel.life, aiming, captured, trigger_held, third_person, lean_side, shoulder_side])
		while _recent_commands.size() > COMMAND_REDUNDANCY:
			_recent_commands.pop_front()
		var batch := _recent_commands.duplicate(true)
		if conditions.is_active():
			conditions.offer(_send_commands.bind(batch), false)
		else:
			_send_commands(batch)
		if presses != 0 or _required_view_sequence == _send_sequence:
			conditions.offer(_send_command_edge.bind(batch), false, true)


func _send_commands(batch: Array) -> void:
	if _peer != null:
		_receive_commands.rpc_id(SERVER_ID, batch)


func _send_command_edge(batch: Array) -> void:
	if _peer != null:
		_receive_command_edge.rpc_id(SERVER_ID, batch)


@rpc("any_peer", "call_remote", "reliable")
func _receive_command_edge(batch: Array) -> void:
	_receive_commands(batch)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _receive_commands(batch: Array) -> void:
	if not _authority or batch.size() > COMMAND_REDUNDANCY:
		return
	var id := multiplayer.get_remote_sender_id()
	for entry: Variant in batch:
		if _is_wire_command(entry):
			_accept_command(id, entry[0], entry[1], entry[2], entry[3], entry[4], entry[5],
				entry[6], entry[7], entry[8], entry[9], entry[10], entry[11], entry[12])


static func _is_wire_command(entry: Variant) -> bool:
	if not entry is Array or entry.size() != WIRE_TYPES.size():
		return false
	for index in WIRE_TYPES.size():
		if typeof(entry[index]) != WIRE_TYPES[index]:
			return false
	return true


static func _minimum_component(value: Vector4i) -> int:
	return mini(value.x, mini(value.y, mini(value.z, value.w)))


static func _maximum_component(value: Vector4i) -> int:
	return maxi(value.x, maxi(value.y, maxi(value.z, value.w)))


func _accept_command(id: int, sequence: int, direction: Vector2, look: Vector2, sprint: bool,
		crouch: bool, presses: Vector4i, life: int, aiming: bool, captured: bool, trigger_held: bool,
		third_person: bool, lean_side: int = 0, shoulder_side: int = 1) -> void:
	var command := _commands.get(id) as Command
	if command == null or sequence <= command.received_sequence or not direction.is_finite() or not look.is_finite():
		return
	if life != players[id].duel.life:
		return
	if absi(lean_side) > 1 or absi(shoulder_side) != 1:
		return
	var lowest := presses - command.received_presses
	if _minimum_component(lowest) < 0 or _maximum_component(presses) > sequence:
		return
	# WHY: after a gap longer than the timeout, the press counter may carry a
	# press of unknown age; consuming it silently avoids replaying a stale jump.
	var stale_gap := command.received_sequence > 0 \
		and sequence - command.received_sequence > _timeout_commands()
	_fill_lost_commands(command, sequence)
	command.received_sequence = sequence
	command.received_presses = presses
	command.arrival_ms = Time.get_ticks_msec()
	command.pending.append([sequence, direction.limit_length(), wrapf(look.x, -PI, PI),
		clampf(look.y, deg_to_rad(-89.0), deg_to_rad(89.0)), sprint, crouch, presses, life,
		aiming, trigger_held, third_person, captured, stale_gap, lean_side, shoulder_side])
	while command.pending.size() > COMMAND_BACKLOG:
		command.pending.pop_front()


## Commands lost beyond the redundancy window still took a tick on the client.
## Repeating the last known input keeps the server on the same timeline; its
## press counters are unchanged, so a repeat never invents a jump or a crouch.
func _fill_lost_commands(command: Command, sequence: int) -> void:
	if command.received_sequence == 0 or sequence <= command.received_sequence + 1:
		return
	var last: Array = command.pending.back() if not command.pending.is_empty() else _last_applied(command)
	var first := maxi(command.received_sequence + 1, sequence - COMMAND_BACKLOG)
	for missing in range(first, sequence):
		var filler := last.duplicate()
		filler[0] = missing
		filler[12] = false
		command.pending.append(filler)


func _last_applied(command: Command) -> Array:
	return [command.sequence, command.direction, command.yaw, command.pitch, command.sprint, command.crouch,
		command.presses, command.life, command.aiming, command.trigger_held, command.third_person, command.captured,
		false, command.lean_side, command.shoulder_side]


func _take_pending(command: Command) -> void:
	var entry: Array = command.pending.pop_front()
	command.sequence = entry[0]
	command.direction = entry[1]
	command.yaw = entry[2]
	command.pitch = entry[3]
	command.sprint = entry[4]
	command.crouch = entry[5]
	command.presses = entry[6]
	command.life = entry[7]
	command.aiming = entry[8]
	command.trigger_held = entry[9]
	command.third_person = entry[10]
	command.captured = entry[11]
	command.discard_edges = entry[12]
	command.lean_side = entry[13]
	command.shoulder_side = entry[14]


func _timeout_commands() -> int:
	return ceili(COMMAND_TIMEOUT_MS * Engine.physics_ticks_per_second / 1000.0)


func _physics_process(delta: float) -> void:
	if _peer == null:
		return
	multiplayer.poll()
	conditions.advance()
	if not _authority:
		return
	var now := Time.get_ticks_msec()
	for id in _commands:
		_simulate_player(players[id], _commands[id], now, delta)


func _simulate_player(actor: ArenaNetworkAvatar, command: Command, now: int, delta: float) -> void:
	if actor.duel.health <= 0.0 or command.action_life != actor.duel.life:
		command.actions.clear()
	if actor.duel.health <= 0.0:
		command.pending.clear()
		command.last_consumed = command.received_presses
		command.credit = 0.0
		return
	command.credit = minf(command.credit + 1.0, CATCH_UP_TICKS)
	if command.pending.is_empty():
		if command.sequence == 0 or now - command.arrival_ms > COMMAND_TIMEOUT_MS:
			actor.body.set_move_intent(Vector2.ZERO, false, false)
			actor.body.lean.set_intent(0)
			actor.weapon.cancel_input()
			_drop_expired_actions(command)
			actor.body.advance_network_motion(delta, false)
			actor.duel.sync_hitboxes()
		# Otherwise hold the body: the next command continues from this tick.
		return
	for step in mini(command.pending.size(), COMMANDS_PER_TICK):
		if command.credit < 1.0:
			break
		command.credit -= 1.0
		command.simulated += 1
		_take_pending(command)
		if actor.duel.life != command.life or command.discard_edges:
			command.last_consumed = command.presses
		if actor.duel.life != command.life:
			continue
		var pressed := (command.presses - command.last_consumed).clamp(Vector4i.ZERO, Vector4i.ONE)
		command.last_consumed = command.presses
		if command.captured:
			actor.apply_command(command.direction, command.yaw, command.pitch, command.sprint, command.crouch, pressed)
		else:
			# A suspended or unfocused client only keeps its view.
			actor.apply_command(Vector2.ZERO, command.yaw, command.pitch, false, false, Vector4i.ZERO)
		actor.body.lean.set_intent(command.lean_side if command.captured else 0)
		actor.weapon.aim_shoulder = float(command.shoulder_side)
		var presentation := actor.body.get_node_or_null("Presentation") as FpsPresentation
		if presentation != null:
			presentation.set_shoulder(FpsPresentation.Shoulder.RIGHT if command.shoulder_side > 0 else FpsPresentation.Shoulder.LEFT)
		actor.body.advance_network_motion(delta, false)
		actor.duel.sync_hitboxes()
		actor.weapon.aim_requested = command.aiming
		actor.weapon.third_person_aim = command.third_person
		actor.acknowledged = command.sequence
		if command.captured:
			if actor.weapon.config.automatic and not command.trigger_held:
				actor.weapon.set_trigger(false)
			_apply_weapon_action(actor, command)
		else:
			command.actions.clear()
			actor.weapon.cancel_input()


func _process(_delta: float) -> void:
	if _peer != null:
		conditions.advance()


func rtt_ms() -> float:
	if _peer == null or _authority or local_id == 0:
		return -1.0
	var peer := _peer.get_peer(SERVER_ID)
	return peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME) if peer != null else -1.0


func _send_snapshots() -> void:
	if not _authority:
		return
	var tick := Engine.get_physics_frames()
	var now := Time.get_ticks_msec()
	if _clock_start == 0:
		_clock_start = now
		_clock_tick = tick
	elif now - _clock_start >= 500:
		simulation_hz = float(tick - _clock_tick) * 1000.0 / float(now - _clock_start)
		_clock_start = now
		_clock_tick = tick
	if tick - _tick < SNAPSHOT_TICKS:
		return
	_tick = tick
	var samples: Dictionary[int, Array] = {}
	for id in players:
		samples[id] = players[id].snapshot(id)
	for recipient in multiplayer.get_peers():
		if players.has(recipient) and _is_connected(recipient):
			_receive_snapshot.rpc_id(recipient, tick, simulation_hz, _snapshot_for(recipient, samples))


## Only the owner replays its movement, so the prediction state of the other
## players is left out: it kept two-player snapshots under the MTU.
func _snapshot_for(recipient: int, samples: Dictionary[int, Array]) -> Array:
	var view: Array = []
	for id in samples:
		var sample := samples[id]
		if id != recipient:
			sample = sample.duplicate()
			sample[ArenaNetworkAvatar.SAMPLE_MOTION] = []
		view.append(sample)
	return view


func _is_connected(id: int) -> bool:
	var link := _peer.get_peer(id) if _peer != null else null
	return link != null and link.get_state() == ENetPacketPeer.STATE_CONNECTED


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _receive_snapshot(tick: int, hz: float, samples: Array) -> void:
	if _authority:
		return
	if conditions.is_active():
		conditions.offer(_apply_snapshot.bind(tick, hz, samples), true)
	else:
		_apply_snapshot(tick, hz, samples)


func _apply_snapshot(tick: int, hz: float, samples: Array) -> void:
	if _peer == null or tick <= _last_snapshot:
		return
	_last_snapshot = tick
	simulation_hz = hz
	var now := Time.get_ticks_msec()
	if _received_at > 0:
		var interval := float(now - _received_at)
		snapshot_interval_ms = interval if snapshot_interval_ms <= 0.0 else lerpf(snapshot_interval_ms, interval, 0.2)
	_received_at = now
	for sample: Array in samples:
		var id: int = sample[0]
		var avatar := players.get(id) as ArenaNetworkAvatar
		if avatar == null:
			continue
		avatar.receive_snapshot(tick, sample)
		var ack: int = sample[6]
		if id == local_id and ack > avatar.acknowledged:
			avatar.acknowledged = ack
			if _sent_times.has(ack):
				latency_ms = Time.get_ticks_msec() - int(_sent_times[ack])
				_sent_times.erase(ack)


func _set_status(value: String) -> void:
	message = value
	status_changed.emit()

func _submit_weapon_action(action: GunplayWeaponInput.Action) -> void:
	var actor := players.get(local_id) as ArenaNetworkAvatar
	if actor == null or actor.duel.health <= 0.0:
		return
	_send_action += 1
	# The next fixed input samples the look; replay never sends weapon actions.
	var view_sequence := _send_sequence + 1
	_required_view_sequence = view_sequence
	if _authority:
		_queue_weapon_action(local_id, actor.duel.life, _send_action, action, view_sequence)
	else:
		conditions.offer(_send_weapon_edge.bind(actor.duel.life, _send_action, action, view_sequence), false, true)


func _send_weapon_edge(life: int, sequence: int, action: int, view_sequence: int) -> void:
	if _peer != null:
		_receive_weapon_action.rpc_id(SERVER_ID, life, sequence, action, view_sequence)


@rpc("any_peer", "call_remote", "reliable")
func _receive_weapon_action(life: int, sequence: int, action: int, view_sequence: int) -> void:
	if _authority:
		_queue_weapon_action(multiplayer.get_remote_sender_id(), life, sequence, action, view_sequence)


func _queue_weapon_action(id: int, life: int, sequence: int, action: int, view_sequence: int) -> void:
	var command := _commands.get(id) as Command
	if command == null or sequence <= command.last_action or action not in GunplayWeaponInput.Action.values():
		return
	var actor := players[id]
	if actor.duel.health <= 0.0 or actor.duel.life != life:
		return
	if command.action_life != life:
		command.actions.clear()
		command.action_life = life
	if command.actions.size() >= ACTION_LIMIT or view_sequence <= 0:
		return
	command.last_action = sequence
	command.actions.append([sequence, action, view_sequence, Time.get_ticks_msec() + COMMAND_TIMEOUT_MS])


func _drop_expired_actions(command: Command) -> void:
	var now := Time.get_ticks_msec()
	while not command.actions.is_empty() and int(command.actions.front()[3]) < now:
		command.actions.pop_front()


func _apply_weapon_action(actor: ArenaNetworkAvatar, command: Command) -> void:
	_drop_expired_actions(command)
	if command.actions.is_empty():
		return
	var queued: Array = command.actions.front()
	if int(queued[2]) > command.sequence:
		return
	command.actions.pop_front()
	match int(queued[1]):
		GunplayWeaponInput.Action.EQUIP: actor.weapon.request_weapon(GunplayWeapon.Slot.PISTOL)
		GunplayWeaponInput.Action.EQUIP_SMG: actor.weapon.request_weapon(GunplayWeapon.Slot.SMG)
		GunplayWeaponInput.Action.EQUIP_SNIPER: actor.weapon.request_weapon(GunplayWeapon.Slot.SNIPER)
		GunplayWeaponInput.Action.NEXT_WEAPON: actor.weapon.cycle_weapon(1)
		GunplayWeaponInput.Action.PREVIOUS_WEAPON: actor.weapon.cycle_weapon(-1)
		GunplayWeaponInput.Action.MELEE: actor.weapon.request_melee()
		GunplayWeaponInput.Action.HOLSTER: actor.weapon.set_equipped(false)
		GunplayWeaponInput.Action.FIRE: actor.weapon.request_network_shot(queued[0])
		GunplayWeaponInput.Action.RELEASE_FIRE: actor.weapon.set_trigger(false)
		GunplayWeaponInput.Action.RELOAD: actor.weapon.request_reload()


func _on_confirmed_shot(result: Dictionary, id: int) -> void:
	var actor := players[id]
	actor.duel.protection_remaining = 0.0
	if result.get("killed", false):
		actor.duel.eliminations += 1
	if result.get("melee", false):
		for recipient in multiplayer.get_peers():
			if players.has(recipient):
				_confirm_melee.rpc_id(recipient, id, actor.duel.life, result)
		return
	var ordinal := actor.weapon.shots
	actor.confirmed_shot = ordinal
	for recipient in multiplayer.get_peers():
		if players.has(recipient):
			_confirm_shot.rpc_id(recipient, id, actor.duel.life, ordinal, result)


@rpc("authority", "call_remote", "reliable")
func _confirm_melee(id: int, life: int, result: Dictionary) -> void:
	conditions.offer(_present_melee.bind(id, life, result), true, true)


func _present_melee(id: int, life: int, result: Dictionary) -> void:
	var actor := players.get(id) as ArenaNetworkAvatar
	if actor != null and actor.duel.life == life:
		actor.weapon.present_confirmed_melee(result, id == local_id)


@rpc("authority", "call_remote", "reliable")
func _confirm_shot(id: int, life: int, ordinal: int, result: Dictionary) -> void:
	conditions.offer(_present_shot.bind(id, life, ordinal, result), true, true)


func _present_shot(id: int, life: int, ordinal: int, result: Dictionary) -> void:
	var actor := players.get(id) as ArenaNetworkAvatar
	if actor == null or life < actor.duel.life or ordinal <= actor.confirmed_shot:
		return
	actor.confirmed_shot = ordinal
	if result.get("kind") == &"launched" and actor.projectile_ghosts != null:
		actor.projectile_ghosts.begin(life, result)
	actor.weapon.present_confirmed_shot(result, ordinal, id == local_id)


func _on_confirmed_projectile(result: Dictionary, id: int) -> void:
	var actor := players.get(id) as ArenaNetworkAvatar
	if actor == null:
		return
	if result.get("killed", false):
		actor.duel.eliminations += 1
	for recipient in multiplayer.get_peers():
		if players.has(recipient):
			_confirm_projectile.rpc_id(recipient, id, actor.duel.life, result)


@rpc("authority", "call_remote", "reliable")
func _confirm_projectile(id: int, life: int, result: Dictionary) -> void:
	conditions.offer(_present_projectile.bind(id, life, result), true, true)


func _present_projectile(id: int, life: int, result: Dictionary) -> void:
	var actor := players.get(id) as ArenaNetworkAvatar
	if actor == null or life < actor.duel.life or actor.projectile_ghosts == null:
		return
	if actor.projectile_ghosts.finish(life, result):
		actor.weapon.present_confirmed_projectile(result, id == local_id)
