class_name ArenaNetworkAvatar
extends Node3D

const PLAYER := preload("res://player/fps_player.tscn")
const CHARACTER := preload("res://player/character_visual.tscn")

var body: FpsController
var controls: LocalFpsInput
var visual: CharacterVisual
var nickname: String
var slot: int
var acknowledged: int = 0

var _target_position: Vector3
var _target_yaw: float
var _target_eye: float
var _velocity: Vector3
var _state: int
var _authoritative: bool


func setup(spawn: Transform3D, simulate: bool, local: bool, show_remote: bool) -> void:
	_authoritative = simulate
	global_transform = spawn
	_target_position = spawn.origin
	_target_yaw = spawn.basis.get_euler().y
	_target_eye = 1.68
	if simulate or local:
		_create_body(spawn, simulate, local)
	if show_remote:
		visual = CHARACTER.instantiate() as CharacterVisual
		add_child(visual)
		visual.set_view(CharacterVisual.View.FULL)


func _create_body(spawn: Transform3D, simulate: bool, local: bool) -> void:
	body = PLAYER.instantiate() as FpsController
	for path in ["GunplayWeapon", "Presentation", "CharacterVisual", "ViewPivot/ThirdPersonRig"]:
		var unused := body.get_node(path)
		unused.get_parent().remove_child(unused)
		unused.queue_free()
	body.collision_layer = 0
	if not simulate:
		body.collision_mask = 0
	if local:
		controls = LocalFpsInput.new()
		controls.name = "LocalInput"
		controls.network_input = true
		controls.process_physics_priority = -10
		body.add_child(controls)
	add_child(body)
	body.set_spawn_transform(spawn)
	body.set_physics_process(simulate)
	if local:
		controls.activate()


func apply_command(direction: Vector2, yaw: float, sprint: bool, crouch: bool, tapped: bool) -> void:
	body.global_rotation.y = yaw
	body.set_move_intent(direction, sprint, crouch, tapped, tapped and not crouch)


func snapshot(peer_id: int) -> Array:
	var pivot := body.first_person_camera.get_parent() as Node3D
	return [peer_id, body.global_position, body.global_rotation.y, body.get_real_velocity(),
		body.get_movement_state(), pivot.position.y, acknowledged]


func receive_snapshot(position_sample: Vector3, yaw: float, observed: Vector3, state: int, eye: float) -> void:
	_target_position = position_sample
	_target_yaw = yaw
	_velocity = observed
	_state = state
	_target_eye = eye


func _process(delta: float) -> void:
	var weight := 1.0 - exp(-22.0 * delta)
	if _authoritative and visual != null:
		visual.global_position = body.global_position
		visual.global_rotation.y = body.global_rotation.y
		_velocity = body.get_real_velocity()
		_state = body.get_movement_state()
	elif not _authoritative:
		_interpolate(weight)
	if visual != null:
		visual.present(_motion(), visual.global_basis.inverse() * _velocity,
			_state == FpsController.State.SPRINTING, 0.0, delta)


func _interpolate(weight: float) -> void:
	if body != null:
		body.global_position = _blend_position(body.global_position, weight)
		var pivot := body.first_person_camera.get_parent() as Node3D
		pivot.position.y = lerpf(pivot.position.y, _target_eye, weight)
	else:
		global_position = _blend_position(global_position, weight)
		rotation.y = lerp_angle(rotation.y, _target_yaw, weight)


func _blend_position(position_now: Vector3, weight: float) -> Vector3:
	if position_now.distance_squared_to(_target_position) > 16.0:
		return _target_position
	return position_now.lerp(_target_position, weight)


func _motion() -> CharacterVisual.Motion:
	match _state:
		FpsController.State.CROUCHED: return CharacterVisual.Motion.CROUCH
		FpsController.State.SLIDING: return CharacterVisual.Motion.SLIDE
		FpsController.State.AIRBORNE: return CharacterVisual.Motion.AIR
	return CharacterVisual.Motion.GROUND
