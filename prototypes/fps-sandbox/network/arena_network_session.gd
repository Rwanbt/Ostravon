class_name ArenaNetworkSession
extends Node

signal status_changed

const DEFAULT_PORT := 7000
const SERVER_ID := 1
const SNAPSHOT_TICKS := 3
# Covers the command delivery gaps observed on local multiclient runs.
const COMMAND_TIMEOUT_MS := 425
const PING_HISTORY := 128
const ACTION_LIMIT := 8

@export_range(1.0, 1000.0) var maximum_health := 100.0
@export_range(0.1, 60.0) var respawn_delay := 3.0
@export_range(0.0, 15.0) var spawn_protection := 2.0
const ARENA := preload("res://labs/arena_lab/arena_lab.tscn")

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
	var press_count: int
	var last_consumed_press: int
	var arrival_ms: int
	var pitch: float
	var aiming: bool
	var trigger_held: bool
	var third_person: bool
	var life: int
	var last_action: int
	var action_life: int
	var captured: bool
	var actions: Array[Array] = []

var players: Dictionary[int, ArenaNetworkAvatar] = {}
var message := "Hors ligne"
var role := ""
var local_id := 0
var latency_ms := -1
var snapshot_interval_ms := 0.0
var simulation_hz := 0.0
var legacy_network := false
var conditions := ArenaNetworkConditions.new()
var _clock_start := 0
var _clock_tick := 0
var _received_at := 0
var _send_action := 0
var _required_view_sequence := 0

var _authority := false
var _dedicated := false
var _peer: ENetMultiplayerPeer
var _arena: ArenaLab
var _nickname := ""
var _commands: Dictionary[int, Command] = {}
var _tick := 0
var _last_snapshot := 0
var _send_sequence := 0
var _send_press_count := 0
var _sent_times: Dictionary[int, int] = {}


func _ready() -> void:
	process_physics_priority = -5
	var clock := SnapshotClock.new()
	clock.session = self
	clock.process_physics_priority = 30
	add_child(clock)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): disconnect_session("Serveur inaccessible."))
	multiplayer.server_disconnected.connect(func(): disconnect_session("Connexion au serveur fermée."))
	multiplayer.peer_disconnected.connect(_on_peer_left)


func host(nickname: String, port: int, dedicated: bool = false) -> Error:
	if is_running():
		return ERR_ALREADY_IN_USE
	var peer := ENetMultiplayerPeer.new()
	var result := peer.create_server(port, 2 if dedicated else 1, 3)
	if result != OK:
		_set_status("Impossible d’ouvrir le port UDP %d (%s)." % [port, error_string(result)])
		return result
	_dedicated = dedicated
	_start(peer, nickname, true)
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
	_start(peer, nickname, false)
	role = "Client"
	_set_status("Connexion à %s:%d…" % [address, port])
	get_tree().create_timer(8.0).timeout.connect(func():
		if _peer == peer and local_id == 0:
			disconnect_session("Aucune réponse du serveur. Vérifie l’adresse et le port UDP.")
	)
	return OK


func _start(peer: ENetMultiplayerPeer, nickname: String, authority: bool) -> void:
	_peer = peer
	_authority = authority
	_nickname = nickname.strip_escapes().strip_edges().left(24)
	if _nickname.is_empty():
		_nickname = "Joueur"
	_arena = ARENA.instantiate() as ArenaLab
	_arena.configure_network_mode()
	add_child(_arena)
	multiplayer.multiplayer_peer = _peer


func disconnect_session(reason: String = "Déconnecté.") -> void:
	if _peer == null:
		return
	var closing := _peer
	_peer = null
	closing.close()
	multiplayer.multiplayer_peer = null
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
	_tick = 0
	_last_snapshot = 0
	_send_sequence = 0
	_send_press_count = 0
	local_id = 0
	latency_ms = -1
	role = ""
	_set_status(reason)


func is_running() -> bool:
	return _peer != null


func _on_connected() -> void:
	_register_peer.rpc_id(SERVER_ID, _nickname)
	_set_status("Connexion établie. Attribution du spawn…")


@rpc("any_peer", "call_remote", "reliable")
func _register_peer(nickname: String) -> void:
	if _authority:
		_register(multiplayer.get_remote_sender_id(), nickname)


func _register(id: int, nickname: String) -> void:
	if players.has(id) or players.size() >= 2:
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
	var marker_path := "Spawns/West" if slot == 0 else "Spawns/East"
	var marker := _arena.get_node(marker_path) as Marker3D
	var actor := ArenaNetworkAvatar.new()
	actor.name = str(id)
	actor.nickname = nickname
	actor.slot = slot
	_arena.add_child(actor)
	var local := multiplayer.get_unique_id() == id
	actor.setup(marker.global_transform, _authority, local, not _dedicated,
		Vector3(maximum_health, respawn_delay, spawn_protection), not legacy_network)
	players[id] = actor
	if _authority:
		actor.weapon.fired.connect(_on_confirmed_shot.bind(id))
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
		if players.has(recipient):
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


func _submit_local(direction: Vector2, sprint: bool, crouch: bool, tapped: bool) -> void:
	if not players.has(local_id):
		return
	_send_sequence += 1
	_send_press_count += int(tapped)
	var actor := players[local_id]
	var look := Vector2(actor.body.global_rotation.y, actor.look_pitch())
	var captured := actor.controls.is_captured()
	var aiming := actor.weapon_input.aiming and captured
	var trigger_held := actor.weapon_input.trigger_held and captured
	var third_person := actor.weapon.third_person_aim
	if _authority:
		_accept_command(local_id, _send_sequence, direction, look, sprint, crouch,
			_send_press_count, actor.duel.life, aiming, captured, trigger_held, third_person)
	else:
		_sent_times[_send_sequence] = Time.get_ticks_msec()
		_sent_times.erase(_send_sequence - PING_HISTORY)
		if actor.prediction != null and actor.duel.health > 0.0:
			actor.prediction.advance(_send_sequence, [direction, look, sprint, crouch, tapped],
				1.0 / float(Engine.physics_ticks_per_second))
		if conditions.is_active():
			conditions.offer(_send_movement.bind(_send_sequence, direction, look, sprint, crouch,
				_send_press_count, actor.duel.life, aiming, captured, trigger_held, third_person), false)
		else:
			_send_movement(_send_sequence, direction, look, sprint, crouch,
				_send_press_count, actor.duel.life, aiming, captured, trigger_held, third_person)
		if tapped or _required_view_sequence == _send_sequence:
			conditions.offer(_send_movement_edge.bind(_send_sequence, direction, look, sprint, crouch,
				_send_press_count, actor.duel.life, aiming, captured, trigger_held, third_person), false, true)


func _send_movement(sequence: int, direction: Vector2, look: Vector2, sprint: bool,
		crouch: bool, press_count: int, life: int, aiming: bool, captured: bool, trigger_held: bool, third_person: bool) -> void:
	if _peer != null:
		_receive_command.rpc_id(SERVER_ID, sequence, direction, look, sprint, crouch,
			press_count, life, aiming, captured, trigger_held, third_person)


func _send_movement_edge(sequence: int, direction: Vector2, look: Vector2, sprint: bool,
		crouch: bool, press_count: int, life: int, aiming: bool, captured: bool, trigger_held: bool, third_person: bool) -> void:
	if _peer != null:
		_receive_movement_edge.rpc_id(SERVER_ID, sequence, direction, look, sprint, crouch,
			press_count, life, aiming, captured, trigger_held, third_person)


@rpc("any_peer", "call_remote", "reliable")
func _receive_movement_edge(sequence: int, direction: Vector2, look: Vector2, sprint: bool,
		crouch: bool, press_count: int, life: int, aiming: bool, captured: bool, trigger_held: bool, third_person: bool) -> void:
	_receive_command(sequence, direction, look, sprint, crouch, press_count, life, aiming, captured, trigger_held, third_person)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _receive_command(sequence: int, direction: Vector2, look: Vector2, sprint: bool,
		crouch: bool, press_count: int, life: int, aiming: bool, captured: bool, trigger_held: bool, third_person: bool) -> void:
	if _authority:
		var id := multiplayer.get_remote_sender_id()
		_accept_command(id, sequence, direction, look, sprint, crouch, press_count, life, aiming, captured, trigger_held, third_person)


func _accept_command(id: int, sequence: int, direction: Vector2, look: Vector2, sprint: bool,
		crouch: bool, press_count: int, life: int, aiming: bool, captured: bool, trigger_held: bool, third_person: bool) -> void:
	var command := _commands.get(id) as Command
	if command == null or sequence <= command.sequence or not direction.is_finite() or not look.is_finite():
		return
	if life != players[id].duel.life:
		return
	if press_count < command.press_count or press_count > sequence:
		return
	command.sequence = sequence
	command.direction = direction.limit_length()
	command.yaw = wrapf(look.x, -PI, PI)
	command.pitch = clampf(look.y, deg_to_rad(-89.0), deg_to_rad(89.0))
	command.life = life
	command.aiming = aiming
	command.trigger_held = trigger_held
	command.third_person = third_person
	command.captured = captured
	command.sprint = sprint
	command.crouch = crouch
	command.press_count = press_count
	command.arrival_ms = Time.get_ticks_msec()


func _physics_process(_delta: float) -> void:
	if _peer == null:
		return
	multiplayer.poll()
	conditions.advance()
	if not _authority:
		return
	var now := Time.get_ticks_msec()
	for id in _commands:
		var command := _commands[id]
		var actor := players[id]
		if actor.duel.health <= 0.0 or command.action_life != actor.duel.life:
			command.actions.clear()
		if actor.duel.health <= 0.0 or actor.duel.life != command.life:
			command.last_consumed_press = command.press_count
			continue
		if command.sequence == 0 or now - command.arrival_ms > COMMAND_TIMEOUT_MS:
			actor.body.set_move_intent(Vector2.ZERO, false, false)
			actor.weapon.cancel_input()
			_drop_expired_actions(command)
			continue
		var tapped := command.press_count > command.last_consumed_press
		actor.apply_command(command.direction, command.yaw, command.pitch, command.sprint, command.crouch, tapped)
		actor.weapon.aim_requested = command.aiming
		actor.weapon.third_person_aim = command.third_person
		command.last_consumed_press = command.press_count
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
	var samples: Array = []
	for id in players:
		samples.append(players[id].snapshot(id))
	for recipient in multiplayer.get_peers():
		if players.has(recipient):
			_receive_snapshot.rpc_id(recipient, tick, simulation_hz, samples)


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
		GunplayWeaponInput.Action.EQUIP: actor.weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
		GunplayWeaponInput.Action.EQUIP_SMG: actor.weapon.select_weapon(GunplayWeapon.Slot.SMG)
		GunplayWeaponInput.Action.HOLSTER: actor.weapon.set_equipped(false)
		GunplayWeaponInput.Action.FIRE: actor.weapon.request_network_shot(queued[0])
		GunplayWeaponInput.Action.RELEASE_FIRE: actor.weapon.set_trigger(false)
		GunplayWeaponInput.Action.RELOAD: actor.weapon.request_reload()


func _on_confirmed_shot(result: Dictionary, id: int) -> void:
	var actor := players[id]
	actor.duel.protection_remaining = 0.0
	if result.get("killed", false):
		actor.duel.eliminations += 1
	var ordinal := actor.weapon.shots
	actor.confirmed_shot = ordinal
	for recipient in multiplayer.get_peers():
		if players.has(recipient):
			_confirm_shot.rpc_id(recipient, id, actor.duel.life, ordinal, result)


@rpc("authority", "call_remote", "reliable")
func _confirm_shot(id: int, life: int, ordinal: int, result: Dictionary) -> void:
	conditions.offer(_present_shot.bind(id, life, ordinal, result), true, true)


func _present_shot(id: int, life: int, ordinal: int, result: Dictionary) -> void:
	var actor := players.get(id) as ArenaNetworkAvatar
	if actor == null or life < actor.duel.life or ordinal <= actor.confirmed_shot:
		return
	actor.confirmed_shot = ordinal
	actor.weapon.present_confirmed_shot(result, ordinal, id == local_id)
