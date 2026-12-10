class_name ArenaNetworkAvatar
extends Node3D

const PLAYER := preload("res://player/fps_player.tscn")
## Index of the owner-only prediction state in a snapshot sample.
const SAMPLE_MOTION := 10

var body: FpsController
var controls: LocalFpsInput
var visual: CharacterVisual
var weapon: GunplayWeapon
var weapon_input: GunplayWeaponInput
var duel: ArenaDuelState
var nickname: String
var slot: int
var acknowledged: int = 0
var confirmed_shot: int = 0
var projectile_ghosts: ArenaProjectileGhosts
var prediction: ArenaMovementPrediction

var _presentation: FpsPresentation
var _target_position: Vector3
var _target_yaw: float
var _target_pitch: float
var _target_eye: float
var _velocity: Vector3
var _state: int
var _pose := Vector3(-1.0, 0.0, 0.0)
var _target_lean := 0.0
var _target_shoulder := 1
var _authoritative: bool
var _snap_position := false
var _pose_buffer: ArenaSnapshotBuffer


func setup(spawn: Transform3D, simulate: bool, local: bool, render_actor: bool, rules: Vector3,
		network_feel: bool) -> void:
	_authoritative = simulate
	global_transform = spawn
	_target_position = spawn.origin
	_target_yaw = spawn.basis.get_euler().y
	_target_eye = 1.68
	if not simulate and network_feel:
		if local:
			prediction = ArenaMovementPrediction.new()
		else:
			_pose_buffer = ArenaSnapshotBuffer.new()
	_create_body(spawn, simulate, local, render_actor)
	if not simulate and prediction == null:
		# Replicas are placed from snapshots in _process, not by physics ticks.
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if prediction != null:
		prediction.setup(body)
	duel = ArenaDuelState.new()
	duel.peer_id = int(str(name))
	body.add_child(duel)
	duel.setup(body, weapon, spawn, simulate, rules)
	if not simulate:
		projectile_ghosts = ArenaProjectileGhosts.new()
		projectile_ghosts.name = "ProjectileGhosts"
		add_child(projectile_ghosts)
	if local:
		controls.activate()


func _create_body(spawn: Transform3D, simulate: bool, local: bool, render_actor: bool) -> void:
	body = PLAYER.instantiate() as FpsController
	weapon = body.get_node("GunplayWeapon") as GunplayWeapon
	weapon.config = weapon.config.duplicate() as GunplayConfig
	weapon.server_ballistics = simulate
	weapon.arena_sniper = true
	body.collision_layer = 0
	if not simulate and prediction == null:
		body.collision_mask = 0
	if local:
		controls = LocalFpsInput.new()
		controls.name = "LocalInput"
		controls.network_input = true
		controls.process_physics_priority = -10
		body.add_child(controls)
		weapon_input = weapon.get_node("Input") as GunplayWeaponInput
		weapon_input.network_controlled = true
	else:
		_remove_node(weapon.get_node("Input"))
	if render_actor:
		visual = body.get_node("CharacterVisual") as CharacterVisual
		_presentation = body.get_node("Presentation") as FpsPresentation
		var gun_visual := weapon.get_node("Visual") as GunplayWeaponVisual
		gun_visual.observer = not local
	else:
		for path in ["Presentation", "CharacterVisual", "ViewPivot/ThirdPersonRig", "GunplayWeapon/Visual"]:
			_remove_node(body.get_node(path))
	add_child(body)
	body.set_spawn_transform(spawn)
	# Network bodies never tick on their own: the server session simulates one
	# command at a time, the client prediction replays them, replicas interpolate.
	body.set_physics_process(false)
	weapon.set_physics_process(simulate)
	if _presentation != null:
		_presentation.configure_network(not local, not simulate and prediction == null)


func _remove_node(node: Node) -> void:
	node.get_parent().remove_child(node)
	node.queue_free()


func look_pitch() -> float:
	return (body.first_person_camera.get_parent() as Node3D).rotation.x


func apply_command(direction: Vector2, yaw: float, pitch: float, sprint: bool, crouch: bool,
		pressed: Vector4i) -> void:
	body.set_network_intent(direction, yaw, pitch, sprint, crouch,
		pressed.x > 0, pressed.y > 0, pressed.z > 0, pressed.w > 0)


func snapshot(peer_id: int) -> Array:
	var pivot := body.first_person_camera.get_parent() as Node3D
	var gun := [weapon.equipped, weapon.ammo.loaded, weapon.ammo.reserve, weapon.reload_remaining,
		weapon.reload_duration, weapon.handling.aim_fraction, weapon.handling.modifiers, weapon.handling.accumulated,
		weapon.current_slot, weapon.weapon_revision, weapon.aim_recoil, weapon.shots,
		weapon.ammo_for(GunplayWeapon.Slot.PISTOL).loaded, weapon.ammo_for(GunplayWeapon.Slot.PISTOL).reserve,
		weapon.ammo_for(GunplayWeapon.Slot.SMG).loaded, weapon.ammo_for(GunplayWeapon.Slot.SMG).reserve,
		weapon.ammo_for(GunplayWeapon.Slot.SNIPER).loaded, weapon.ammo_for(GunplayWeapon.Slot.SNIPER).reserve,
		weapon.draw_remaining]
	var pose := FpsPresentation.capture_pose(body)
	return [peer_id, body.global_position, body.global_rotation.y, body.get_real_velocity(),
		body.get_movement_state(), pivot.position.y, acknowledged, pivot.rotation.x, duel.snapshot(), gun,
		body.capture_network_motion(), pose, body.lean.amount, int(weapon.aim_shoulder)]


func receive_snapshot(tick: int, sample: Array) -> void:
	_target_position = sample[1]
	_target_yaw = sample[2]
	_velocity = sample[3]
	_state = sample[4]
	_target_eye = sample[5]
	_target_pitch = sample[7]
	_pose = sample[11]
	_target_lean = float(sample[12])
	_target_shoulder = int(sample[13])
	var previous_life := duel.life
	var was_alive := duel.health > 0.0
	duel.apply_snapshot(sample[8])
	if projectile_ghosts != null and previous_life != duel.life:
		projectile_ghosts.discard_before(duel.life)
	var reset := previous_life != duel.life or was_alive != (duel.health > 0.0)
	_snap_position = _snap_position or reset
	if prediction != null:
		if duel.health > 0.0:
			prediction.receive(sample[6], sample[SAMPLE_MOTION], reset)
		elif was_alive:
			prediction.clear()
	if _pose_buffer != null:
		var discontinuity := global_position.distance_squared_to(_target_position) > 16.0
		_pose_buffer.add(tick, sample, reset or discontinuity)
	_receive_weapon(sample[9])


func _receive_weapon(data: Array) -> void:
	if not weapon.replicate_weapon(data[8], data[9]):
		return
	weapon.set_equipped(data[0])
	var pistol := weapon.ammo_for(GunplayWeapon.Slot.PISTOL)
	var smg := weapon.ammo_for(GunplayWeapon.Slot.SMG)
	pistol.loaded = data[12]
	pistol.reserve = data[13]
	smg.loaded = data[14]
	smg.reserve = data[15]
	var sniper := weapon.ammo_for(GunplayWeapon.Slot.SNIPER)
	sniper.loaded = data[16]
	sniper.reserve = data[17]
	if int(data[11]) >= confirmed_shot:
		weapon.aim_recoil = data[10]
	var starts_reload := weapon.reload_remaining <= 0.0 and float(data[3]) > 0.0
	weapon.reload_remaining = data[3]
	weapon.reload_duration = data[4]
	# The authority owns the draw: a client never shortens it locally, so it cannot
	# fire before the server's body is up.
	weapon.draw_remaining = data[18]
	if starts_reload:
		weapon.reloading.emit(weapon.reload_duration)
	weapon.handling.stance = GunplayHandling.stance_for(_state as FpsController.State)
	weapon.handling.aim_fraction = data[5]
	weapon.handling.modifiers = data[6]
	weapon.handling.accumulated = data[7]


func _process(delta: float) -> void:
	if not _authoritative:
		weapon.hit_flash = maxf(0.0, weapon.hit_flash - delta)
		weapon.aim_recoil *= exp(-weapon.config.aim_recoil_return * delta)
		if _pose_buffer != null:
			_present_buffered(delta)
		elif prediction == null or duel.health <= 0.0:
			_interpolate(1.0 - exp(-22.0 * delta))
			if _presentation != null:
				_presentation.present_replica(_state as FpsController.State, _velocity, delta, _pose)
	if not _authoritative:
		duel.set_preview_height((body.first_person_camera.get_parent() as Node3D).position.y)
	if visual != null:
		visual.visible = duel.health > 0.0


func _present_buffered(delta: float) -> void:
	if not _pose_buffer.advance(delta):
		return
	var before := _pose_buffer.before
	var after := _pose_buffer.after
	var weight := _pose_buffer.weight
	var pivot := body.first_person_camera.get_parent() as Node3D
	var origin: Vector3 = before[1]
	var velocity: Vector3 = before[3]
	global_position = origin.lerp(after[1], weight)
	rotation.y = lerp_angle(before[2], after[2], weight)
	pivot.position.y = lerpf(before[5], after[5], weight)
	pivot.rotation.x = lerpf(before[7], after[7], weight)
	_apply_replica_lean(lerpf(float(before[12]), float(after[12]), weight),
		int(after[13]) if weight >= 1.0 else int(before[13]))
	velocity = velocity.lerp(after[3], weight)
	body.horizontal_speed = Vector2(velocity.x, velocity.z).length()
	var state: int = after[4] if weight >= 1.0 else before[4]
	var pose: Vector3 = after[11] if weight >= 1.0 else before[11]
	if before[4] == after[4] and pose.x >= 0.0:
		pose.x = lerpf(float(before[11].x), float(after[11].x), weight)
	weapon.handling.stance = GunplayHandling.stance_for(state as FpsController.State)
	if _presentation != null:
		_presentation.present_replica(state as FpsController.State, velocity, delta, pose)


func _interpolate(weight: float) -> void:
	var pivot := body.first_person_camera.get_parent() as Node3D
	if controls != null:
		body.global_position = _blend_position(body.global_position, weight)
		if _snap_position:
			body.global_rotation.y = _target_yaw
			pivot.rotation.x = _target_pitch
	else:
		global_position = _blend_position(global_position, weight)
		rotation.y = lerp_angle(rotation.y, _target_yaw, weight)
		pivot.rotation.x = lerpf(pivot.rotation.x, _target_pitch, weight)
	pivot.position.y = lerpf(pivot.position.y, _target_eye, weight)
	_apply_replica_lean(lerpf(body.lean.amount, _target_lean, weight), _target_shoulder)
	_snap_position = false


func _apply_replica_lean(amount: float, shoulder: int) -> void:
	body.lean.amount = clampf(amount, -1.0, 1.0)
	var pivot := body.first_person_camera.get_parent() as Node3D
	pivot.position.x = body.lean.offset()
	if _presentation != null and controls == null:
		_presentation.set_shoulder(FpsPresentation.Shoulder.RIGHT if shoulder > 0 else FpsPresentation.Shoulder.LEFT)


func _blend_position(position_now: Vector3, weight: float) -> Vector3:
	if _snap_position or position_now.distance_squared_to(_target_position) > 16.0:
		return _target_position
	return position_now.lerp(_target_position, weight)
