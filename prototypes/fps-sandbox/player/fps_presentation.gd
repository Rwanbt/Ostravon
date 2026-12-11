class_name FpsPresentation
extends Node
## Converts local physics observations to visual commands, with no writes to the body.

enum CameraView { FIRST_PERSON, THIRD_PERSON, TRUE_FIRST_PERSON }
## Camera side of the shoulder swap. RIGHT keeps the framing the gunplay was
## calibrated with; the side belongs to the local player only.
enum Shoulder { RIGHT, LEFT }

## Lateral camera offset of each view, in meters. The first-person shoulder
## displacement stays within the standing body capsule on its own; lean is
## checked independently by LeanController's obstacle probe. Third person only
## moves the SpringArm origin: its own sweep owns camera collision, and 0.55 m
## matches the existing shoulder framing used by gunplay.
const FIRST_PERSON_SHOULDER_OFFSET: float = 0.16
const THIRD_PERSON_SHOULDER_OFFSET: float = 0.55
## Lateral travel speed of the swap, in seconds^-1. It matches the gunplay
## camera blend so both views read as one camera move.
const SHOULDER_SWAP_RATE: float = 12.0
const SHOULDER_SETTLED: float = 0.0005

@onready var _body: FpsController = get_parent() as FpsController
@onready var _visual: CharacterVisual = $"../CharacterVisual"
@onready var _pivot: Node3D = $"../ViewPivot"
@onready var _boom: SpringArm3D = $"../ViewPivot/ThirdPersonRig"
@onready var _third_camera: Camera3D = $"../ViewPivot/ThirdPersonRig/Camera"

var _camera_view: CameraView = CameraView.FIRST_PERSON
var _armed_body := false
var _network_local := false
## Set by configure_network. A networked session resolves shots from the
## server's own view pivot, so the first-person eye offset below must not move
## the local aim origin there.
var _networked := false
var _observer := false
var _shoulder: Shoulder = Shoulder.RIGHT
var _shoulder_lateral: float = 0.0
var _previous_body_position := Vector3.ZERO
var _current_body_position := Vector3.ZERO
var _previous_eye_position := Vector3.ZERO
var _current_eye_position := Vector3.ZERO
var _previous_arm_length := 0.0
var _current_arm_length := 0.0
## Reused lateral sweep for the SpringArm origin; reallocating it every frame
## would put garbage on the camera path.
var _shoulder_probe := PhysicsShapeQueryParameters3D.new()

@onready var _weapon := _body.get_node_or_null("GunplayWeapon") as GunplayWeapon


func _ready() -> void:
	# The gunplay arm and the first-person effects both write their camera
	# transform every frame in _process. This node has to run after them to own
	# the lateral framing without a frame of lag or an accumulated offset.
	process_priority = 1
	_boom.add_excluded_object(_body.get_rid())
	_boom.process_mode = Node.PROCESS_MODE_DISABLED
	_visual.set_view(CharacterVisual.View.HIDDEN)
	_shoulder_lateral = _shoulder_target()
	_publish_shoulder_eye_offset()
	_push_aim_shoulder()
	_reset_camera_samples()
	_body.respawned.connect(_reset_camera_samples)


func configure_network(observer: bool, replica: bool) -> void:
	_networked = true
	_observer = observer
	_push_aim_shoulder()
	_network_local = not observer
	_publish_shoulder_eye_offset()
	set_process_unhandled_input(not observer)
	if observer:
		_camera_view = CameraView.THIRD_PERSON
		_shoulder_lateral = _shoulder_target()
		_sync_body_view()
	if replica:
		set_physics_process(false)


func present_replica(state: FpsController.State, observed: Vector3, delta: float,
		pose: Vector3 = Vector3(-1.0, 0.0, 0.0)) -> void:
	# Network replicas do not run this node's local physics callback. Consume the
	# interpolated authoritative lean before presenting their skeleton pose.
	_visual.set_lean_pose(_body.lean.angle(), _body.lean.offset())
	_visual.present(_motion_for(state), _body.global_basis.inverse() * observed,
		state == FpsController.State.SPRINTING, pose.y, delta, pose.x,
		state == FpsController.State.RISING, pose.z, _body.get_roll_direction())



func get_camera_view() -> CameraView:
	return _camera_view


func set_camera_view(view: CameraView) -> void:
	_camera_view = view
	# The two views use very different distances; jump to the new side instead
	# of sliding the first-person eye through a third-person offset.
	_shoulder_lateral = _shoulder_target()
	_publish_shoulder_eye_offset()
	_boom.process_mode = Node.PROCESS_MODE_INHERIT if view == CameraView.THIRD_PERSON else Node.PROCESS_MODE_DISABLED
	_sync_body_view()
	if _weapon != null:
		_weapon.third_person_aim = view == CameraView.THIRD_PERSON
	if view == CameraView.THIRD_PERSON:
		_reset_camera_samples()
		_third_camera.make_current()
	else:
		_body.first_person_camera.make_current()


func set_armed_body(enabled: bool) -> void:
	if enabled != _armed_body:
		_armed_body = enabled
		_sync_body_view()


func get_shoulder() -> Shoulder:
	return _shoulder


## @return -1 (left) to 1 (right) lateral mirror for the first-person viewmodel.
## It follows the same blended travel as the eye, so the weapon and the arms
## cross the screen with the camera instead of popping to the other side.
func get_shoulder_blend() -> float:
	return clampf(_shoulder_lateral / FIRST_PERSON_SHOULDER_OFFSET, -1.0, 1.0)


## The selected side is also sent to the server for authoritative gunplay.
func get_aim_shoulder() -> float:
	return 1.0 if _shoulder == Shoulder.RIGHT else -1.0


## Selects the camera side without moving it; the visual follows in _process.
func set_shoulder(shoulder: Shoulder) -> void:
	_shoulder = shoulder
	_push_aim_shoulder()


## Moves the camera to the other shoulder. Input gating belongs to the caller.
func swap_shoulder() -> void:
	_shoulder = Shoulder.LEFT if _shoulder == Shoulder.RIGHT else Shoulder.RIGHT
	_push_aim_shoulder()


func _push_aim_shoulder() -> void:
	if _weapon != null:
		_weapon.aim_shoulder = get_aim_shoulder()


func _publish_shoulder_eye_offset() -> void:
	# Physics owns the final pivot for local shots and rollback. Presentation
	# publishes only its independently blended shoulder contribution.
	_body.shoulder_eye_offset = 0.0 if _networked \
		or _camera_view == CameraView.THIRD_PERSON else _shoulder_lateral


func _shoulder_target() -> float:
	var distance := THIRD_PERSON_SHOULDER_OFFSET if _camera_view == CameraView.THIRD_PERSON \
		else FIRST_PERSON_SHOULDER_OFFSET
	return -distance if _shoulder == Shoulder.LEFT else distance


func _process(delta: float) -> void:
	_push_aim_shoulder()
	var target := _shoulder_target()
	_shoulder_lateral = lerpf(_shoulder_lateral, target, 1.0 - exp(-SHOULDER_SWAP_RATE * delta))
	if absf(_shoulder_lateral - target) < SHOULDER_SETTLED:
		_shoulder_lateral = target
	_publish_shoulder_eye_offset()
	if _observer:
		# A replica needs the full body pose, not an unused shoulder camera.
		return
	var lean_amount := clampf(_body.lean.amount, -1.0, 1.0)
	var lean_offset := _body.lean.offset()
	var shoulder_amount := _shoulder_lateral * (1.0 - absf(lean_amount))
	if _camera_view == CameraView.THIRD_PERSON:
		if not _body.swimming and is_zero_approx(lean_amount):
			# The swim envelope owns the pivot when the eye follows the head end
			# of the floating capsule; only the standing eye is re-centred.
			_pivot.position.x = 0.0
		# WeaponVisual writes the whole arm position every frame. The lateral
		# term is the presentation's; height, depth and aim recoil stay gunplay's.
		_boom.position.x = _clamp_shoulder_lateral(shoulder_amount)
		_update_third_camera_translation()
	elif not _body.swimming and not _body.floating_prone:
		# The weapon derives its shot geometry from the pivot, so the first-person
		# eye offset belongs to the pivot: the camera and the shot line move
		# together and the crosshair stays on the shot. A networked session is
		# resolved from the server's own pivot, so network shoulder framing is
		# centred locally. The server still receives the chosen shoulder side.
		_pivot.position.x = lean_offset + (0.0 if _networked else shoulder_amount)


## Like the first-person camera, the shoulder camera is a render-driven leaf:
## mouse look, shoulder swaps and recoil remain immediate. Interpolate only
## physics-driven translation here, not the live look basis. The character and
## the rest of the world retain Godot's native physics interpolation.
func _reset_camera_samples() -> void:
	_current_body_position = _body.global_position
	_previous_body_position = _current_body_position
	_current_eye_position = _pivot.position
	_previous_eye_position = _current_eye_position
	_current_arm_length = _boom.get_hit_length()
	_previous_arm_length = _current_arm_length


func _record_camera_samples() -> void:
	_previous_body_position = _current_body_position
	_current_body_position = _body.global_position
	_previous_eye_position = _current_eye_position
	_current_eye_position = _pivot.position
	_previous_arm_length = _current_arm_length
	_current_arm_length = _boom.get_hit_length()


func _update_third_camera_translation() -> void:
	# SpringArm owns the collision-limited local distance. Reconstruct the
	# uncorrected position rather than accumulating a render offset each frame.
	var base := Vector3(0.0, 0.0, _boom.get_hit_length())
	var offset := Vector3.ZERO
	if get_tree().physics_interpolation and _body.global_position.is_equal_approx(_current_body_position):
		var fraction := Engine.get_physics_interpolation_fraction()
		offset = _previous_body_position.lerp(_current_body_position, fraction) - _current_body_position
		if _pivot.position.is_equal_approx(_current_eye_position):
			var eye_offset := _previous_eye_position.lerp(_current_eye_position, fraction) - _current_eye_position
			offset += _body.global_basis * eye_offset
		if is_equal_approx(base.z, _current_arm_length):
			var arm_offset := lerpf(_previous_arm_length, _current_arm_length, fraction) - base.z
			# Pull in immediately on an obstruction; ordinary ADS travel and
			# extension still interpolate between the physics samples.
			if base.z < _boom.spring_length - 0.02:
				arm_offset = minf(0.0, arm_offset)
			offset += _boom.global_basis.z * arm_offset
	# A teleport/reconciliation outside the tick invalidates the translation
	# sample. A short swept correction also keeps interpolation out of cover.
	if not offset.is_zero_approx() and _boom.shape != null:
		_shoulder_probe.shape = _boom.shape
		_shoulder_probe.transform = Transform3D(Basis.IDENTITY, _boom.to_global(base))
		_shoulder_probe.motion = offset
		_shoulder_probe.collision_mask = _boom.collision_mask
		_shoulder_probe.exclude = [_body.get_rid()]
		var result := _body.get_world_3d().direct_space_state.cast_motion(_shoulder_probe)
		if result.size() == 2:
			offset *= result[0]
	_third_camera.position = base + _boom.global_basis.inverse() * offset


## Keeps the SpringArm origin out of the wall beside the body: the arm's sweep
## only covers the travel from that origin to the camera, not the reach from the
## eye line to the origin.
func _clamp_shoulder_lateral(lateral: float) -> float:
	if is_zero_approx(lateral) or _boom.shape == null:
		return lateral
	var pivot := _boom.get_parent() as Node3D
	if pivot == null:
		return lateral
	var arm := _boom.position
	var center := pivot.global_transform * Vector3(0.0, arm.y, arm.z)
	_shoulder_probe.shape = _boom.shape
	_shoulder_probe.transform = Transform3D(Basis.IDENTITY, center)
	_shoulder_probe.motion = pivot.global_basis * Vector3(lateral, 0.0, 0.0)
	_shoulder_probe.collision_mask = _boom.collision_mask
	_shoulder_probe.exclude = [_body.get_rid()]
	var result := _body.get_world_3d().direct_space_state.cast_motion(_shoulder_probe)
	if result.size() == 2:
		return lateral * result[0]
	return lateral


func _sync_body_view() -> void:
	if _camera_view == CameraView.THIRD_PERSON:
		_visual.set_view(CharacterVisual.View.FULL)
	elif _armed_body or _camera_view == CameraView.TRUE_FIRST_PERSON:
		_visual.set_view(CharacterVisual.View.LOWER_BODY)
	else:
		_visual.set_view(CharacterVisual.View.HIDDEN)


func _unhandled_input(event: InputEvent) -> void:
	if InputMap.has_action(&"swap_shoulder") and event.is_action_pressed(&"swap_shoulder"):
		# LocalInput owns tap/hold gestures. Keep the legacy fallback for standalone
		# presentation tests that instantiate the visual without local controls.
		if _body.get_node_or_null("LocalInput") == null and _local_input_ready():
			swap_shoulder()
			get_viewport().set_input_as_handled()
		return
	if not _network_local and event.is_action_pressed(&"toggle_jump_style"):
		var ninja := _visual.jump_style == CharacterVisual.JumpStyle.NINJA
		_visual.jump_style = CharacterVisual.JumpStyle.STANDARD if ninja else CharacterVisual.JumpStyle.NINJA
		print("Jump animation: ", "Standard" if ninja else "Ninja")
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey or event is InputEventJoypadButton) \
			or not event.is_action_pressed(&"toggle_character_view") or not _local_input_ready():
		return
	var alternate: bool = event is InputEventKey and (event as InputEventKey).shift_pressed
	if _network_local and (alternate or _body.get_node_or_null("LocalInput") == null):
		return
	if alternate:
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


## @return true when a local player may move their own camera: input captured
## and not suspended. Observers have no LocalInput and keep their own camera.
func _local_input_ready() -> bool:
	var controls := _body.get_node_or_null("LocalInput") as LocalFpsInput
	if controls == null:
		return true
	# LocalFpsInput exposes no suspended query yet; the flag is read without
	# writing it, so a menu that suspends input without releasing the capture
	# still freezes the camera.
	return controls.is_captured() and controls.get(&"_suspended") != true


func _physics_process(delta: float) -> void:
	if not _observer:
		_record_camera_samples()
	var state := _body.get_movement_state()
	_visual.set_lean_pose(_body.lean.angle(), _body.lean.offset())
	var motion := CharacterVisual.Motion.SWIM if _body.swimming else _motion_for(state)
	var observed := _body.velocity if _body.is_parkouring() else _body.get_real_velocity()
	var local_velocity := _body.global_basis.inverse() * observed
	if state == FpsController.State.AIRBORNE or _body.swimming:
		local_velocity.y = _body.velocity.y
	_visual.present(motion, local_velocity, state == FpsController.State.SPRINTING,
		_body.get_parkour_duration(), delta, _visual_phase(state),
		state == FpsController.State.RISING, _body.get_mantle_height(),
		_body.get_roll_direction(), _body.is_dive_rolling())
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
