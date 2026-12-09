class_name FpsPresentation
extends Node
## Converts local physics observations to visual commands, with no writes to the body.

enum CameraView { FIRST_PERSON, THIRD_PERSON, TRUE_FIRST_PERSON }

@onready var _body: FpsController = get_parent() as FpsController
@onready var _visual: CharacterVisual = $"../CharacterVisual"
@onready var _boom: SpringArm3D = $"../ViewPivot/ThirdPersonRig"
@onready var _third_camera: Camera3D = $"../ViewPivot/ThirdPersonRig/Camera"

var _camera_view: CameraView = CameraView.FIRST_PERSON
var _armed_body := false
var _network_local := false

@onready var _weapon := _body.get_node_or_null("GunplayWeapon") as GunplayWeapon


func _ready() -> void:
	_boom.add_excluded_object(_body.get_rid())
	_boom.process_mode = Node.PROCESS_MODE_DISABLED
	_visual.set_view(CharacterVisual.View.HIDDEN)


func configure_network(observer: bool, replica: bool) -> void:
	_network_local = not observer
	set_process_unhandled_input(not observer)
	if observer:
		_camera_view = CameraView.THIRD_PERSON
		_sync_body_view()
	if replica:
		set_physics_process(false)


func present_replica(state: FpsController.State, observed: Vector3, delta: float,
		pose: Vector3 = Vector3(-1.0, 0.0, 0.0)) -> void:
	_visual.present(_motion_for(state), _body.global_basis.inverse() * observed,
		state == FpsController.State.SPRINTING, pose.y, delta, pose.x,
		state == FpsController.State.RISING, pose.z, _body.get_roll_direction())



func get_camera_view() -> CameraView:
	return _camera_view


func set_camera_view(view: CameraView) -> void:
	_camera_view = view
	_boom.process_mode = Node.PROCESS_MODE_INHERIT if view == CameraView.THIRD_PERSON else Node.PROCESS_MODE_DISABLED
	_sync_body_view()
	if _weapon != null:
		_weapon.third_person_aim = view == CameraView.THIRD_PERSON
	if view == CameraView.THIRD_PERSON:
		_third_camera.make_current()
	else:
		_body.first_person_camera.make_current()


func set_armed_body(enabled: bool) -> void:
	if enabled != _armed_body:
		_armed_body = enabled
		_sync_body_view()


func _sync_body_view() -> void:
	if _camera_view == CameraView.THIRD_PERSON:
		_visual.set_view(CharacterVisual.View.FULL)
	elif _armed_body or _camera_view == CameraView.TRUE_FIRST_PERSON:
		_visual.set_view(CharacterVisual.View.LOWER_BODY)
	else:
		_visual.set_view(CharacterVisual.View.HIDDEN)


func _unhandled_input(event: InputEvent) -> void:
	if not _network_local and event.is_action_pressed(&"toggle_jump_style"):
		var ninja := _visual.jump_style == CharacterVisual.JumpStyle.NINJA
		_visual.jump_style = CharacterVisual.JumpStyle.STANDARD if ninja else CharacterVisual.JumpStyle.NINJA
		print("Jump animation: ", "Standard" if ninja else "Ninja")
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.is_action_pressed(&"toggle_character_view"):
		return
	if _network_local:
		var controls := _body.get_node_or_null("LocalInput") as LocalFpsInput
		if event.shift_pressed or controls == null or not controls.is_captured():
			return
	if event.shift_pressed:
		set_camera_view(CameraView.FIRST_PERSON if _camera_view == CameraView.TRUE_FIRST_PERSON
			else CameraView.TRUE_FIRST_PERSON)
	else:
		set_camera_view(CameraView.FIRST_PERSON if _camera_view == CameraView.THIRD_PERSON
			else CameraView.THIRD_PERSON)
		var preferences := get_node_or_null("/root/Preferences") as PlayerPreferences
		if preferences != null:
			preferences.set_value(&"view", &"camera_view",
				&"third_person" if _camera_view == CameraView.THIRD_PERSON else &"first_person")
	get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	var state := _body.get_movement_state()
	var motion := CharacterVisual.Motion.SWIM if _body.swimming else _motion_for(state)
	var observed := _body.velocity if _body.is_parkouring() else _body.get_real_velocity()
	var local_velocity := _body.global_basis.inverse() * observed
	if state == FpsController.State.AIRBORNE or _body.swimming:
		local_velocity.y = _body.velocity.y
	_visual.present(motion, local_velocity, state == FpsController.State.SPRINTING,
		_body.get_parkour_duration(), delta, _visual_phase(state),
		state == FpsController.State.RISING, _body.get_mantle_height(),
		_body.get_roll_direction())
	var hands := _body.get_mantle_contact_weight()
	_visual.place_mantle_hands(_body.get_mantle_contact(), hands)
	_visual.set_swim_pose(_body.swimming, local_velocity, delta, _body.swim_pitch, _body.swim_yaw, _body.swim_center_height, _body.get_posture() != FpsController.Posture.UPRIGHT)


func _visual_phase(state: FpsController.State) -> float:
	return visual_phase_of(_body, state)


## Phase, action duration and mantle height of the body pose. A dedicated
## server has no presentation, so replicas receive these with each snapshot.
static func capture_pose(body: FpsController) -> Vector3:
	return Vector3(visual_phase_of(body, body.get_movement_state()), body.get_parkour_duration(),
		body.get_mantle_height())


static func visual_phase_of(body: FpsController, state: FpsController.State) -> float:
	var phase := body.get_visual_phase()
	return 1.0 - phase if state == FpsController.State.RISING else phase


func _motion_for(state: FpsController.State) -> CharacterVisual.Motion:
	match state:
		FpsController.State.CROUCHED: return CharacterVisual.Motion.CROUCH
		FpsController.State.AIRBORNE: return CharacterVisual.Motion.AIR
		FpsController.State.SLIDING: return CharacterVisual.Motion.SLIDE
		FpsController.State.PRONE: return CharacterVisual.Motion.PRONE
		FpsController.State.LOWERING, FpsController.State.RISING: return CharacterVisual.Motion.PRONE_TRANSITION
		FpsController.State.VAULTING: return CharacterVisual.Motion.VAULT
		FpsController.State.MANTLING: return CharacterVisual.Motion.MANTLE
		FpsController.State.DODGE_ROLL: return CharacterVisual.Motion.ROLL
	return CharacterVisual.Motion.GROUND
