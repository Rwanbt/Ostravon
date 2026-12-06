class_name ArenaNetworkAvatar
extends Node3D

const PLAYER := preload("res://player/fps_player.tscn")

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

var _presentation: FpsPresentation
var _target_position: Vector3
var _target_yaw: float
var _target_pitch: float
var _target_eye: float
var _velocity: Vector3
var _state: int
var _authoritative: bool
var _snap_position := false


func setup(spawn: Transform3D, simulate: bool, local: bool, render_actor: bool, rules: Vector3) -> void:
	_authoritative = simulate
	global_transform = spawn
	_target_position = spawn.origin
	_target_yaw = spawn.basis.get_euler().y
	_target_eye = 1.68
	_create_body(spawn, simulate, local, render_actor)
	duel = ArenaDuelState.new()
	duel.peer_id = int(str(name))
	body.add_child(duel)
	duel.setup(body, weapon, spawn, simulate, rules)
	if local:
		controls.activate()


func _create_body(spawn: Transform3D, simulate: bool, local: bool, render_actor: bool) -> void:
	body = PLAYER.instantiate() as FpsController
	weapon = body.get_node("GunplayWeapon") as GunplayWeapon
	weapon.config = weapon.config.duplicate() as GunplayConfig
	weapon.server_ballistics = simulate
	body.collision_layer = 0
	if not simulate:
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
	body.set_physics_process(simulate)
	weapon.set_physics_process(simulate)
	if _presentation != null:
		_presentation.configure_network(not local, not simulate)


func _remove_node(node: Node) -> void:
	node.get_parent().remove_child(node)
	node.queue_free()


func look_pitch() -> float:
	return (body.first_person_camera.get_parent() as Node3D).rotation.x


func apply_command(direction: Vector2, yaw: float, pitch: float, sprint: bool, crouch: bool, tapped: bool) -> void:
	body.global_rotation.y = yaw
	var pivot := body.first_person_camera.get_parent() as Node3D
	pivot.rotation.x = pitch
	body.set_move_intent(direction, sprint, crouch, tapped, tapped and not crouch)


func snapshot(peer_id: int) -> Array:
	var pivot := body.first_person_camera.get_parent() as Node3D
	var gun := [weapon.equipped, weapon.ammo.loaded, weapon.ammo.reserve, weapon.reload_remaining,
		weapon.reload_duration, weapon.handling.aim_fraction, weapon.handling.modifiers, weapon.handling.accumulated]
	return [peer_id, body.global_position, body.global_rotation.y, body.get_real_velocity(),
		body.get_movement_state(), pivot.position.y, acknowledged, pivot.rotation.x, duel.snapshot(), gun]


func receive_snapshot(sample: Array) -> void:
	_target_position = sample[1]
	_target_yaw = sample[2]
	_velocity = sample[3]
	_state = sample[4]
	_target_eye = sample[5]
	_target_pitch = sample[7]
	var previous_life := duel.life
	duel.apply_snapshot(sample[8])
	_snap_position = _snap_position or previous_life != duel.life
	_receive_weapon(sample[9])


func _receive_weapon(data: Array) -> void:
	weapon.set_equipped(data[0])
	weapon.ammo.loaded = data[1]
	weapon.ammo.reserve = data[2]
	var starts_reload := weapon.reload_remaining <= 0.0 and float(data[3]) > 0.0
	weapon.reload_remaining = data[3]
	weapon.reload_duration = data[4]
	if starts_reload:
		weapon.reloading.emit(weapon.reload_duration)
	weapon.handling.stance = GunplayHandling.stance_for(_state as FpsController.State)
	weapon.handling.aim_fraction = data[5]
	weapon.handling.modifiers = data[6]
	weapon.handling.accumulated = data[7]


func _process(delta: float) -> void:
	if not _authoritative:
		_interpolate(1.0 - exp(-22.0 * delta))
		weapon.hit_flash = maxf(0.0, weapon.hit_flash - delta)
		if _presentation != null:
			_presentation.present_replica(_state as FpsController.State, _velocity, delta)
	if visual != null:
		visual.visible = duel.health > 0.0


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
	_snap_position = false


func _blend_position(position_now: Vector3, weight: float) -> Vector3:
	if _snap_position or position_now.distance_squared_to(_target_position) > 16.0:
		return _target_position
	return position_now.lerp(_target_position, weight)
