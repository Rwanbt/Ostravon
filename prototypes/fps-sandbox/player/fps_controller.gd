class_name FpsController
extends CharacterBody3D

signal stepped_down(drop: float)
signal respawned

enum State { IDLE, WALKING, SPRINTING, CROUCHED, AIRBORNE, SLIDING, PRONE, LOWERING, RISING, VAULTING, MANTLING, DODGE_ROLL }
enum Posture { UPRIGHT, SLIDING, LOWERING, PRONE, RISING, VAULTING, MANTLING, ROLL }
enum AirSource { FALL, JUMP, PAD, DIVE }
enum MotionField {
	POSITION, VELOCITY, YAW, PITCH, REAL_VELOCITY, GROUNDED, NORMAL, HEIGHT, POSTURE, SPEED,
	DIRECTION, TARGET_SPEED, STEP_GRACE, SLIDE_TIME, SLIDE_VELOCITY, SLIDE_BUFFER, FLAGS,
	PRONE, PARKOUR, JUMP_PAD, ROLL, STAMINA, AIR_SOURCE, LEAN
}

@export_group("Movement")
@export_range(0.0, 20.0) var walk_speed: float = 4.5
@export_range(0.0, 20.0) var sprint_speed: float = 7.5
@export_range(0.0, 20.0) var crouch_speed: float = 2.2
@export_range(0.0, 30.0) var jump_impulse: float = 4.5
@export_range(0.5, 3.0) var jump_ascent_gravity: float = 1.1
@export_range(0.5, 3.0) var jump_descent_gravity: float = 1.8
@export_range(0.5, 3.0) var free_fall_gravity: float = 1.0
@export_range(0.0, 60.0) var acceleration: float = 20.0
@export_range(0.0, 60.0) var deceleration: float = 18.0
@export_range(0.0, 40.0) var ground_active_brake: float = 12.0
## How fast the walk/sprint target speed blends, in m/s per second. Zero snaps.
@export_range(0.0, 60.0) var sprint_transition_rate: float = 30.0
@export_range(0.0, 1.0) var air_control: float = 0.35
@export_range(0.0, 0.5) var max_step_height: float = 0.26

@export_group("Stance")
@export_range(0.7, 3.0) var standing_height: float = 1.8
@export_range(0.7, 3.0) var crouching_height: float = 1.1
@export_range(0.1, 10.0) var stance_speed: float = 3.5

@export_group("Slide")
@export_range(1.0, 15.0) var slide_min_speed: float = 5.5
@export_range(0.1, 3.0) var slide_duration: float = 1.5
@export_range(0.0, 15.0) var slide_friction: float = 4.0
@export_range(0.0, 40.0) var slide_active_brake: float = 15.0
@export_range(0.0, 0.50) var slide_steering: float = 0.20
@export_range(0.0, 2.0) var slide_slope_influence: float = 1.0
## Crouch command memory in seconds. The P0.3.1 variant uses a short window so
## a crouch pressed a few frames before the sprint threshold still slides.
## Zero reproduces the original one-frame trigger of P0.3 and is the default.
@export_range(0.0, 0.4) var slide_input_buffer: float = 0.0
## Slide jumps are a first-class move in the reference movement model: Titanfall
## 2 keeps jumping out of a slide and only caps the horizontal speed on the way
## out (slideMaxJumpSpeed 350 against a 320 max walk speed, so 7.5 m/s here).
@export var slide_jump_enabled: bool = true
@export_range(0.0, 20.0) var slide_jump_speed_cap: float = 7.5

@export_group("Prone")
@export_range(0.30, 0.65) var prone_height: float = 0.45
@export_range(1.0, 2.2) var prone_length: float = 1.65
@export_range(0.2, 4.0) var prone_speed: float = 1.2
@export_range(0.1, 1.5) var prone_lower_time: float = 0.45
@export_range(0.1, 1.5) var prone_rise_time: float = 0.65

@export_group("Vault")
## Lower bound of the vaultable obstacle height band, in meters.
@export_range(0.20, 0.80) var vault_min_height: float = 0.40
## Upper bound of the vaultable obstacle height band, in meters.
@export_range(0.60, 1.50) var vault_max_height: float = 1.10
## Deepest obstacle the vault can cross, in meters.
@export_range(0.30, 2.00) var vault_max_depth: float = 0.80
## How far ahead of the player a vaultable obstacle is detected, in meters.
@export_range(0.40, 3.00) var vault_detect_distance: float = 1.20
## Reference duration before the vault is scaled to the obstacle and approach speed.
@export_range(0.20, 1.00) var vault_duration: float = 0.45
## Fraction of the entry momentum kept while vaulting.
@export_range(0.25, 1.00) var vault_momentum_keep: float = 0.75

@export_group("Mantle")
@export_range(1.0, 2.5) var mantle_max_height: float = 2.0
@export_range(0.85, 2.5) var mantle_min_depth: float = 1.10
@export_range(0.35, 1.20) var mantle_duration: float = 0.62

@export_group("Dodge roll")
## Carried by every body: the roll travels through the replicated motion state,
## so a scene clears it only to keep the move out of its own sandbox.
@export var dodge_roll_enabled: bool = true
## Time to cover the roll, in seconds.
@export_range(0.20, 1.20) var roll_duration: float = 0.55
## Fixed travel speed for the whole roll, in m/s.
@export_range(1.0, 12.0) var roll_speed: float = 6.0
## Delay before another roll may start, measured from the end of the last one.
@export_range(0.0, 2.0) var roll_cooldown: float = 0.60
## Upward impulse of a dive roll, in m/s. A grounded standing or slide entry
## leaps into the roll instead of sliding low along the floor. It stays well
## below jump_impulse: a dive is an escape, not a second jump. Crouched entries
## keep the low roll and airborne entries keep their own vertical momentum.
@export_range(0.0, 10.0) var dive_impulse: float = 2.0

@export_group("Stamina")
## Endurance budget of the sprint, the roll, the slide entry and the jump. Cleared
## only where the movement contract is measured without the endurance policy.
@export var stamina_enabled: bool = true:
	set(value):
		stamina_enabled = value
		stamina.enabled = value

@export_group("Respawn")
@export var fall_limit: float = -12.0

@onready var first_person_camera: Camera3D = $ViewPivot/FirstPersonCamera
@onready var _view_pivot: Node3D = $ViewPivot
@onready var _collision: CollisionShape3D = $Capsule

const EYE_INSET: float = 0.12
const STEP_CLEARANCE: float = 0.002
const STEP_DOWN_GRACE: float = 0.12
const STOP_SPEED: float = 0.05
const FULL_STEERING_RATE: float = PI
const POSTURE_PROBE_LIFT: float = 0.02
const POSTURE_PROBE_SAMPLES: int = 12
const MAX_YAW_PROBE_STEP: float = PI / 36.0

var horizontal_speed: float = 0.0
## Endurance budget of the movement abilities. Public because the HUD and the
## tests read it; the controller is the only writer.
var stamina := StaminaMeter.new()
var lean := LeanController.new()
var shoulder_eye_offset := 0.0
var swim_speed := 2.1
var swim_reload_multiplier := 0.6
var swim_acceleration := 6.0
# The sprint the body actually holds this step: false once the budget refuses it,
# so the state, the speed and the spread all agree the player is walking.
var _sprinting := false
# Opt-in local lab until the surface state is part of network replay.
var surface_motion_enabled := false
var armed_sprint_multiplier := 0.75
@onready var _carried_weapon := get_node_or_null("GunplayWeapon") as GunplayWeapon
var ground_surface: StringName = CombatSurface.DEFAULT
var floating_prone := false
var swimming := false
var swim_depth := 0.0
var swim_ascend := false
var swim_pitch := -PI * 0.5
var swim_yaw := 0.0
var swim_center_height := 0.25

var _capsule: CapsuleShape3D
var _headroom_shape := CapsuleShape3D.new()
var _step_hit := KinematicCollision3D.new()
var _input_direction := Vector2.ZERO
var _sprint_requested := false
var _crouch_requested := false
var _crouch_held := false
var _ignore_crouch_until_release := false
var _jump_requested := false
var _air_source := AirSource.FALL
# Local lab measurements, never used to drive simulation or sent on the wire.
var last_jump_airtime := 0.0
var last_jump_height := 0.0
var _jump_measurement_active := false
var _jump_measurement_time := 0.0
var _jump_measurement_origin := 0.0
var _jump_measurement_apex := 0.0
var _jump_pad_contact := -1
var _jump_pad_cooldown := 0.0
# One-tick intents, consumed by the next motion step: a jump, a fresh sprint
# press and a fresh crouch press all leave the prone stance.
var _crouch_press_pending := false
var _sprint_press_pending := false
var _spawn_position := Vector3.ZERO
var _spawn_yaw: float = 0.0
var _smoothed_target_speed: float = 0.0
var _step_down_grace: float = 0.0
var _posture: Posture = Posture.UPRIGHT
var _slide_requested := false
var _slide_cancel_requested := false
var _slide_buffer_remaining: float = 0.0
var _slide_pending: bool = false
var _slide_armed := true
var _slide_remaining: float = 0.0
var _slide_velocity := Vector2.ZERO
var _prone_requested := false
var _prone_progress: float = 0.0
var _prone_yaw: float = 0.0
var _upright_radius: float
var _upright_target_height: float
var _active_prone_height: float
var _active_prone_length: float
var _posture_probe := CapsuleShape3D.new()
const ParkourTrajectory = preload("res://player/fps_parkour_trajectory.gd")
var _parkour: ParkourTrajectory
var _parkour_elapsed: float = 0.0
var _parkour_duration: float = 0.0
var _network_floor_pending := false
var _network_floor := false
var _network_normal := Vector3.ZERO
var _network_real_velocity := Vector3.ZERO
var _replaying_motion := false
var _roll_requested := false
var _roll_remaining: float = 0.0
var _roll_direction := Vector3.ZERO
var _roll_cooldown_remaining: float = 0.0
var _roll_dive := false
var _roll_launch_pending := false


func _ready() -> void:
	_capsule = _collision.shape.duplicate() as CapsuleShape3D
	_collision.shape = _capsule
	_upright_radius = _capsule.radius
	_headroom_shape.radius = _capsule.radius
	_smoothed_target_speed = walk_speed
	stamina.enabled = stamina_enabled
	stamina.set_armed(is_instance_valid(_carried_weapon) and _carried_weapon.equipped)
	if is_instance_valid(_carried_weapon):
		_carried_weapon.equipment_changed.connect(stamina.set_armed)
	set_spawn_transform(global_transform)


func set_spawn_transform(spawn: Transform3D) -> void:
	_spawn_position = spawn.origin
	_spawn_yaw = spawn.basis.get_euler().y
	respawn()


func respawn() -> void:
	global_position = _spawn_position
	global_rotation = Vector3(0.0, _spawn_yaw, 0.0)
	_view_pivot.rotation.x = 0.0
	_view_pivot.position.x = 0.0
	_view_pivot.position.z = 0.0
	_posture = Posture.UPRIGHT
	_prone_progress = 0.0
	_prone_requested = false
	_prone_yaw = 0.0
	_slide_requested = false
	_slide_cancel_requested = false
	_ignore_crouch_until_release = false
	_crouch_press_pending = false
	_sprint_press_pending = false
	_slide_buffer_remaining = 0.0
	_slide_pending = false
	_slide_armed = true
	_slide_remaining = 0.0
	_slide_velocity = Vector2.ZERO
	_roll_requested = false
	_roll_remaining = 0.0
	_roll_direction = Vector3.ZERO
	_roll_cooldown_remaining = 0.0
	_roll_dive = false
	_roll_launch_pending = false
	_parkour = null
	_parkour_elapsed = 0.0
	_parkour_duration = 0.0
	_step_down_grace = 0.0
	_capsule.radius = _upright_radius
	_collision.rotation = Vector3.ZERO
	_set_height(standing_height)
	velocity = Vector3.ZERO
	horizontal_speed = 0.0
	ground_surface = CombatSurface.DEFAULT
	floating_prone = false
	swimming = false
	swim_depth = 0.0
	swim_ascend = false
	_smoothed_target_speed = walk_speed
	_jump_requested = false
	_air_source = AirSource.FALL
	_jump_measurement_active = false
	_jump_pad_contact = -1
	_jump_pad_cooldown = 0.0
	_sprinting = false
	stamina.refill()
	lean.reset()
	reset_physics_interpolation()
	if not _replaying_motion:
		respawned.emit()


func set_move_intent(direction: Vector2, sprint: bool, crouch: bool,
		crouch_pressed: bool = false, crouch_released: bool = false) -> void:
	_input_direction = direction.limit_length()
	# A held sprint is not a new order: only the press edge stands the player up.
	_sprint_press_pending = _sprint_press_pending or (sprint and not _sprint_requested)
	_sprint_requested = sprint
	var pressed := crouch_pressed or (crouch and not _crouch_held)
	_crouch_press_pending = _crouch_press_pending or pressed
	_crouch_held = crouch
	if not crouch or crouch_released:
		_ignore_crouch_until_release = false
	_crouch_requested = crouch and not _ignore_crouch_until_release
	if _posture == Posture.SLIDING and pressed:
		_slide_cancel_requested = true
		return
	var compatible := _posture == Posture.UPRIGHT and _motion_has_floor() and not _is_crouched()
	# A fresh crouch press is independent of holding or releasing sprint.
	if compatible and (not crouch or crouch_released):
		_slide_armed = true
	if not sprint:
		_slide_requested = false
		_slide_buffer_remaining = 0.0
	elif pressed and compatible and _slide_armed:
		_slide_requested = true
		_slide_buffer_remaining = slide_input_buffer


func request_jump() -> void:
	_jump_requested = true


func request_prone_toggle() -> void:
	_prone_requested = true


func request_dodge_roll() -> void:
	_roll_requested = true


## A roll may start from a crouch or a slide, and in the air: the lab roll is an
## escape move, so waiting for the floor would eat the input. Prone, parkour and
## water keep their own transitions and stay out of the roll.
## @param replayed true only for the server/prediction replay of a replicated
## request: the roll it started is reproduced, not a second local order.
func can_dodge_roll(replayed := false) -> bool:
	return dodge_roll_enabled \
		and (_posture == Posture.UPRIGHT or _posture == Posture.SLIDING) \
		and not swimming and not floating_prone and not is_parkouring() \
		and (replayed or not _replaying_motion) and _roll_remaining <= 0.0 \
		and _roll_cooldown_remaining <= 0.0 and stamina.allows(stamina.stamina_roll_cost)


func is_dodge_rolling() -> bool:
	return _posture == Posture.ROLL


## True for the whole of a roll that was launched as a dive, i.e. from a
## grounded standing or sliding stance. A crouched roll (the low roll) and an
## airborne roll both keep their old motion and return false.
func is_dive_rolling() -> bool:
	return is_dodge_rolling() and _roll_dive


func get_roll_progress() -> float:
	if not is_dodge_rolling():
		return 0.0
	return clampf(1.0 - _roll_remaining / maxf(roll_duration, 0.01), 0.0, 1.0)


func get_roll_direction() -> Vector3:
	return _roll_direction if is_dodge_rolling() else Vector3.ZERO


func get_posture() -> Posture:
	return _posture


func is_parkouring() -> bool:
	return _parkour != null


func get_parkour_progress() -> float:
	return _parkour_elapsed / _parkour_duration if is_parkouring() else 0.0


func get_parkour_duration() -> float:
	return _parkour_duration


func get_visual_phase() -> float:
	if _posture == Posture.LOWERING or _posture == Posture.RISING:
		return _prone_progress
	if _posture == Posture.ROLL:
		return get_roll_progress()
	if _posture == Posture.MANTLING:
		return _parkour.mantle_clip_phase(get_parkour_progress())
	if _posture == Posture.VAULTING:
		return get_parkour_progress()
	return -1.0


func get_mantle_height() -> float:
	return _parkour.mantle_height if _posture == Posture.MANTLING else 0.0


func get_mantle_contact_weight() -> float:
	return _parkour.mantle_hand_weight(get_parkour_progress()) if _posture == Posture.MANTLING else 0.0


func get_mantle_contact() -> Transform3D:
	return _parkour.mantle_contact if _posture == Posture.MANTLING else Transform3D.IDENTITY


func apply_look(yaw_delta: float, pitch_delta: float) -> void:
	if _posture == Posture.UPRIGHT or _posture == Posture.SLIDING \
			or _posture == Posture.ROLL or is_parkouring():
		rotate_y(yaw_delta)
	else:
		_prone_yaw = clampf(_prone_yaw + yaw_delta, -PI, PI)
	_view_pivot.rotation.x = clampf(_view_pivot.rotation.x + pitch_delta,
		deg_to_rad(-89.0), deg_to_rad(89.0))


## Camera that draws the local reticle: first person or the displaced shoulder
## camera, never an external lab overview. Gameplay rays leave its origin.
func active_aim_camera() -> Camera3D:
	if not is_inside_tree():
		return first_person_camera
	var active := get_viewport().get_camera_3d()
	if active != null and (active == first_person_camera or _owns_camera(active)):
		return active
	return first_person_camera


func _owns_camera(camera: Node) -> bool:
	var node: Node = camera
	while node != null:
		if node == self:
			return true
		node = node.get_parent()
	return false


func get_movement_state() -> State:
	match _posture:
		Posture.SLIDING: return State.SLIDING
		Posture.LOWERING: return State.LOWERING
		Posture.PRONE: return State.PRONE
		Posture.RISING: return State.RISING
		Posture.VAULTING: return State.VAULTING
		Posture.MANTLING: return State.MANTLING
		Posture.ROLL: return State.DODGE_ROLL
	if not is_on_floor():
		return State.AIRBORNE
	if _is_crouched():
		return State.CROUCHED
	if horizontal_speed <= STOP_SPEED:
		return State.IDLE
	return State.SPRINTING if _sprinting else State.WALKING


func _physics_process(delta: float) -> void:
	_advance_motion(delta)


func _advance_motion(delta: float) -> void:
	# The sprint lasts one motion step: a posture that cannot sprint clears it
	# here, and only _move_upright may hold it again.
	_sprinting = false
	# Both intents live for exactly one motion step, whatever the posture that
	# consumes them, so a press made while upright never leaks into a later prone.
	var crouch_pressed := _crouch_press_pending
	var sprint_pressed := _sprint_press_pending
	_crouch_press_pending = false
	_sprint_press_pending = false
	if global_position.y < fall_limit:
		respawn()
		return

	var toggle_prone := _prone_requested
	var trigger_slide := _slide_requested
	var buffered_slide := _slide_buffer_remaining > 0.0
	var trigger_roll := _roll_requested
	_prone_requested = false
	_slide_requested = false
	_roll_requested = false
	_roll_cooldown_remaining = maxf(0.0, _roll_cooldown_remaining - delta)
	if buffered_slide:
		_slide_buffer_remaining = maxf(0.0, _slide_buffer_remaining - delta)
	# While the crouch command is remembered, keep the sprint target alive so
	# the player can reach the slide threshold instead of slowing into a crouch.
	_slide_pending = (trigger_slide or buffered_slide) and _posture == Posture.UPRIGHT \
		and not swimming and _slide_armed and _sprint_requested and _motion_has_floor() \
		and not _is_crouched() and not _input_direction.is_zero_approx()
	if toggle_prone:
		_try_toggle_prone()
	if trigger_roll and can_dodge_roll(_replaying_motion):
		_begin_dodge_roll()
	if (trigger_slide or buffered_slide) and _can_slide():
		_begin_slide()

	if is_parkouring():
		_update_parkour(delta)
		stamina.advance(delta, false)
		_advance_lean(delta)
		return
	match _posture:
		Posture.SLIDING:
			_update_slide(delta)
		Posture.ROLL:
			_update_dodge_roll(delta)
		Posture.UPRIGHT:
			_move_upright(delta)
		_:
			_move_prone(delta, crouch_pressed, sprint_pressed)
	if is_parkouring():
		stamina.advance(delta, false)
		_advance_lean(delta)
		return
	_sample_jump_measurement(delta)
	if is_on_floor():
		_air_source = AirSource.FALL
	_update_jump_pads(delta)
	var actual_velocity := get_real_velocity()
	horizontal_speed = Vector2(actual_velocity.x, actual_velocity.z).length()
	if surface_motion_enabled:
		_update_ground_surface()
	stamina.advance(delta, _sprinting)
	_advance_lean(delta)


func _begin_jump_measurement() -> void:
	if _replaying_motion:
		return
	_jump_measurement_active = true
	_jump_measurement_time = 0.0
	_jump_measurement_origin = global_position.y
	_jump_measurement_apex = global_position.y


func _sample_jump_measurement(delta: float) -> void:
	if not _jump_measurement_active or _replaying_motion:
		return
	if _air_source != AirSource.JUMP or swimming or is_parkouring():
		_jump_measurement_active = false
		return
	_jump_measurement_time += delta
	_jump_measurement_apex = maxf(_jump_measurement_apex, global_position.y)
	if is_on_floor():
		last_jump_airtime = _jump_measurement_time
		last_jump_height = _jump_measurement_apex - _jump_measurement_origin
		_jump_measurement_active = false


func _advance_lean(delta: float) -> void:
	lean.advance(self, delta, _input_direction, _sprinting)
	if not swimming and not floating_prone:
		_view_pivot.position.x = lean.offset() + shoulder_eye_offset * (1.0 - absf(lean.amount))


func _vertical_gravity() -> float:
	var gravity := get_gravity().y
	match _air_source:
		AirSource.JUMP:
			return gravity * (jump_ascent_gravity if velocity.y > 0.0 else jump_descent_gravity)
		AirSource.FALL:
			return gravity * free_fall_gravity
	return gravity


func _update_jump_pads(delta: float) -> void:
	_jump_pad_cooldown = maxf(0.0, _jump_pad_cooldown - delta)
	var pads := get_tree().get_nodes_in_group(ArenaJumpPad.GROUP)
	if _jump_pad_contact >= pads.size() or (_jump_pad_contact >= 0
			and not (pads[_jump_pad_contact] as ArenaJumpPad).contains_column(global_position)):
		_jump_pad_contact = -1
	if _jump_pad_contact >= 0 or _jump_pad_cooldown > 0.0 or not is_on_floor() or not _reaches_jump_pad():
		return
	for index in pads.size():
		var pad := pads[index] as ArenaJumpPad
		if pad.get_world_3d() != get_world_3d() or not pad.can_launch(global_position):
			continue
		_jump_pad_contact = index
		_jump_pad_cooldown = pad.cooldown
		_leave_travel_posture()
		velocity = pad.launch(velocity)
		_air_source = AirSource.PAD
		_step_down_grace = 0.0
		if not _replaying_motion:
			pad.present_launch()
		break


## A pad is a floor contact, so every grounded travel posture that crosses its
## column reaches it: upright walking, a slide and a roll. Prone, parkour and
## water keep their own rates and never launch.
func _reaches_jump_pad() -> bool:
	return _posture == Posture.UPRIGHT or _posture == Posture.SLIDING or _posture == Posture.ROLL


## A slide and a roll rewrite the horizontal velocity every tick, which would
## swallow the launch on the next one: the travel posture hands control back
## before the pad sets the ballistic trajectory, keeping the momentum it built.
func _leave_travel_posture() -> void:
	match _posture:
		Posture.SLIDING:
			_slide_remaining = 0.0
			_slide_velocity = Vector2.ZERO
			_posture = Posture.UPRIGHT
		Posture.ROLL:
			_finish_dodge_roll()
		_:
			pass


func _move_upright(delta: float) -> void:
	floating_prone = false
	var fluid := _prone_fluid()
	if fluid != null and fluid.swimming_enabled and (swimming or fluid.surface_height() - global_position.y >= 0.95):
		_move_swim(delta, fluid)
		return
	if swimming:
		_end_swim()
	swim_depth = 0.0
	_update_stance(delta)
	var grounded := _motion_has_floor()
	_step_down_grace = STEP_DOWN_GRACE if grounded else maxf(0.0, _step_down_grace - delta)
	var jumping := _jump_requested and grounded
	_jump_requested = false
	var direction := global_basis * Vector3(_input_direction.x, 0.0, _input_direction.y)
	# A sprint the budget refuses is a walk: the state, the speed and the gunplay
	# spread all follow the same flag instead of diverging for one tick.
	_sprinting = _sprint_requested and stamina.allows()
	var wanted_speed := effective_sprint_speed() if _sprinting else walk_speed
	if _is_crouched() or (_crouch_requested and not _slide_pending):
		wanted_speed = crouch_speed
	# Blend the walk/sprint/stance target so speed changes never snap.
	if sprint_transition_rate > 0.0:
		_smoothed_target_speed = move_toward(_smoothed_target_speed, wanted_speed,
			sprint_transition_rate * delta)
	else:
		_smoothed_target_speed = wanted_speed
	var surface := CombatSurface.locomotion(ground_surface) if surface_motion_enabled and grounded else Vector2.ONE
	var planar_intent := Vector2(direction.x, direction.z)
	var target := planar_intent * _smoothed_target_speed * surface.y
	var horizontal := Vector2(velocity.x, velocity.z)
	var rate := _movement_rate(target, horizontal, grounded)
	if grounded and not jumping and not target.is_zero_approx():
		rate += ground_active_brake * _opposition(horizontal.normalized(), planar_intent)
	horizontal = horizontal.move_toward(target, rate * surface.x * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	if jumping:
		if _try_parkour(direction):
			_update_parkour(delta)
			return
		# An empty bar swallows the order instead of lifting the player for free.
		if stamina.spend(stamina.stamina_jump_cost):
			velocity.y = jump_impulse
			_air_source = AirSource.JUMP
			_begin_jump_measurement()
	elif not grounded:
		velocity.y += _vertical_gravity() * delta
	elif horizontal.length_squared() > 0.0 and max_step_height > 0.0:
		_try_step_up(Vector3(horizontal.x, 0.0, horizontal.y) * delta, target)

	move_and_slide()
	# Walking off a tread leaves the capsule suspended above the next step while
	# its rounded bottom clears the edge, so a fast walker would free-fall over
	# several treads. Snap down to the next floor when the drop is a single step;
	# the visual layer then absorbs the snap like an ascending one. The short
	# grace window covers the frames needed to clear the upper riser.
	if not is_on_floor() and not jumping and velocity.y <= 0.0 and velocity.y > -1.0 \
			and _step_down_grace > 0.0 and max_step_height > 0.0 \
			and Vector2(velocity.x, velocity.z).length() > STOP_SPEED:
		_try_step_down()


func effective_sprint_speed() -> float:
	# Lab-only: network prediction does not yet include equipment mobility.
	if surface_motion_enabled and is_instance_valid(_carried_weapon) and _carried_weapon.equipped:
		return sprint_speed * armed_sprint_multiplier
	return sprint_speed


func _can_slide() -> bool:
	return _posture == Posture.UPRIGHT and not swimming and _slide_armed and _motion_has_floor() \
		and _sprint_requested and not _is_crouched() \
		and not _input_direction.is_zero_approx() and horizontal_speed >= slide_min_speed \
		and stamina.allows(stamina.stamina_slide_cost)


func _begin_slide() -> void:
	var actual := _network_real_velocity if _network_floor_pending else get_real_velocity()
	_slide_velocity = Vector2(actual.x, actual.z)
	_slide_remaining = slide_duration
	_slide_armed = false
	_slide_buffer_remaining = 0.0
	_slide_pending = false
	_step_down_grace = 0.0
	stamina.spend(stamina.stamina_slide_cost)
	_posture = Posture.SLIDING


func _update_slide(delta: float) -> void:
	if _slide_cancel_requested:
		_slide_cancel_requested = false
		_slide_remaining = 0.0
		_posture = Posture.UPRIGHT
		_ignore_crouch_until_release = _crouch_held
		_crouch_requested = false
		_update_stance(delta)
		move_and_slide()
		return
	# A slide is the fastest way to carry momentum into a jump, so the request is
	# kept instead of being swallowed, as the reference jump-grace model does.
	var jumping := _jump_requested and slide_jump_enabled
	_jump_requested = false
	_update_stance(delta)
	var surface := CombatSurface.locomotion(ground_surface) if surface_motion_enabled else Vector2.ONE
	var heading := _slide_velocity.normalized()
	var intent := global_basis * Vector3(_input_direction.x, 0.0, _input_direction.y)
	var steering_axis := Vector2(intent.x, intent.z)
	var opposition := _opposition(heading, steering_axis)
	# Opposing input spends its authority on braking instead of turning the slide.
	if opposition == 0.0 and not steering_axis.is_zero_approx():
		var turn_limit := FULL_STEERING_RATE * slide_steering * delta * _input_direction.length() * surface.x
		heading = heading.rotated(clampf(heading.angle_to(steering_axis), -turn_limit, turn_limit))
	var downhill := get_gravity().slide(_motion_floor_normal())
	var slope_acceleration := Vector2(downhill.x, downhill.z).dot(heading)
	var active_brake := slide_active_brake * opposition * surface.x
	var speed := maxf(0.0, _slide_velocity.length() +
		(slope_acceleration * slide_slope_influence - slide_friction * surface.x - active_brake) * delta)
	if active_brake > 0.0 and speed <= STOP_SPEED:
		speed = 0.0
	# The launch keeps the slide momentum, capped like the reference does, so the
	# jump neither stalls the player nor turns the slide into a free speed boost.
	var launch_speed := minf(speed, slide_jump_speed_cap) if slide_jump_speed_cap > 0.0 else speed
	velocity = Vector3(heading.x * launch_speed, 0.0, heading.y * launch_speed)
	if jumping:
		# Leave the slide upright on the same frame as the jump, so the capsule
		# stands and the airborne path starts from the slide momentum.
		_posture = Posture.UPRIGHT
		_slide_remaining = 0.0
		velocity.y = jump_impulse
		_air_source = AirSource.JUMP
		_begin_jump_measurement()
		move_and_slide()
		return
	move_and_slide()
	_slide_remaining -= delta
	_slide_velocity = Vector2(velocity.x, velocity.z) if is_on_wall() else heading * speed
	if _slide_remaining <= 0.00001 or _slide_velocity.length() <= STOP_SPEED or not is_on_floor():
		_posture = Posture.UPRIGHT


func _begin_dodge_roll() -> void:
	# The travel heading is captured once: look input may still turn the head,
	# but a committed dodge never bends toward the stick mid-roll.
	var planar := global_basis * Vector3(_input_direction.x, 0.0, _input_direction.y)
	if planar.is_zero_approx():
		planar = -global_basis.z
	planar.y = 0.0
	_roll_direction = planar.normalized()
	_roll_remaining = roll_duration
	_step_down_grace = 0.0
	stamina.spend(stamina.stamina_roll_cost)
	# A grounded stance that is not crouched leaps into the roll: standing and
	# sliding entries dive. A crouched stance is the low roll, and an airborne
	# entry keeps the momentum it already has, so neither one gains a dive.
	_roll_dive = _motion_has_floor() and (_posture == Posture.SLIDING or not _is_crouched())
	_roll_launch_pending = _roll_dive
	# A slide is fully replaced by the roll: no slide timer or heading may
	# resume behind the player once the roll hands control back.
	_slide_requested = false
	_slide_buffer_remaining = 0.0
	_slide_pending = false
	_slide_cancel_requested = false
	_slide_remaining = 0.0
	_slide_velocity = Vector2.ZERO
	_jump_requested = false
	_posture = Posture.ROLL
	if _roll_dive:
		velocity.y = dive_impulse
		_air_source = AirSource.DIVE


func _update_dodge_roll(delta: float) -> void:
	# A roll swallows the one-tick intents instead of leaking them into the
	# upright tick that follows: there is no jump- or slide-cancel in a roll.
	_jump_requested = false
	_roll_remaining = maxf(0.0, _roll_remaining - delta)
	# The roll always travels at its fixed planar speed, but it never invents
	# nor cancels vertical motion: a grounded roll rides the floor, an airborne
	# roll keeps the jump momentum it was entered with and keeps falling under
	# the ordinary gravity of the controller.
	# The dive's launch tick must not clamp the impulse back to the floor: it is
	# the same instantaneous launch as a jump, so gravity starts on the next
	# tick. Once airborne, a dive falls like any other roll and the contact
	# clamp below turns the landing into the rest of the low roll.
	if _roll_launch_pending:
		_roll_launch_pending = false
	elif is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y += _vertical_gravity() * delta
	velocity.x = _roll_direction.x * roll_speed
	velocity.z = _roll_direction.z * roll_speed
	move_and_slide()
	horizontal_speed = Vector2(velocity.x, velocity.z).length()
	if _roll_remaining <= 0.00001:
		_finish_dodge_roll()


func _finish_dodge_roll() -> void:
	_roll_remaining = 0.0
	_roll_cooldown_remaining = roll_cooldown
	_roll_dive = false
	_roll_launch_pending = false
	_posture = Posture.UPRIGHT
	# The solved velocity stays as exit momentum: a grounded roll keeps sliding
	# along a wall and an airborne roll keeps its remaining fall speed. The
	# upright tick that follows recovers the stance, staying crouched until
	# there is headroom to stand.


func _try_parkour(direction: Vector3) -> bool:
	if _is_crouched() or _crouch_requested or direction.is_zero_approx():
		return false
	var heading := Vector3(direction.x, 0.0, direction.z).normalized()
	if heading.dot(-global_basis.z) < 0.5:
		return false
	var plan := ParkourTrajectory.new()
	plan.vault_min_height = vault_min_height
	plan.vault_max_height = vault_max_height
	plan.vault_max_depth = vault_max_depth
	plan.detect_distance = vault_detect_distance
	plan.vault_duration = vault_duration
	plan.momentum_keep = vault_momentum_keep
	plan.mantle_max_height = mantle_max_height
	plan.mantle_min_depth = mantle_min_depth
	plan.mantle_duration = mantle_duration
	var entry_speed := maxf(0.0, get_real_velocity().dot(heading))
	if not plan.fit(self, heading, _capsule.radius, entry_speed):
		return false
	_parkour = plan
	_parkour_elapsed = 0.0
	_parkour_duration = plan.duration
	_step_down_grace = 0.0
	_slide_buffer_remaining = 0.0
	_posture = Posture.VAULTING if plan.action == ParkourTrajectory.Action.VAULT else Posture.MANTLING
	return true


func _update_parkour(delta: float) -> void:
	_jump_requested = false
	_parkour_elapsed = minf(_parkour_elapsed + delta, _parkour_duration)
	if is_equal_approx(_parkour_elapsed, _parkour_duration):
		_parkour_elapsed = _parkour_duration
	var before := global_position
	var collision := move_and_collide(_parkour.position_at(get_parkour_progress()) - before)
	var actual := (global_position - before) / delta
	horizontal_speed = Vector2(actual.x, actual.z).length()
	velocity = actual
	if collision != null:
		_finish_parkour(Vector3.ZERO, false)
	elif _parkour_elapsed >= _parkour_duration:
		_finish_parkour(_parkour.exit_velocity, true)


func _finish_parkour(exit_velocity: Vector3, completed: bool) -> void:
	_parkour = null
	_posture = Posture.UPRIGHT
	# Refresh contacts before accepting another grounded action.
	velocity = Vector3.ZERO
	move_and_slide()
	if completed and not is_on_floor():
		apply_floor_snap()
	velocity = exit_velocity


func _try_toggle_prone() -> void:
	var fluid := _prone_fluid()
	if swimming:
		# Both water postures use the same horizontal collision envelope.
		_posture = Posture.PRONE
		_prone_progress = 1.0
		_collision.transform = _pose_capsule(_capsule, 1.0)
		_view_pivot.position = Vector3.UP * (prone_height - EYE_INSET)
		swimming = false
		floating_prone = true
		return
	if floating_prone and _posture == Posture.PRONE and fluid != null and fluid.swimming_enabled:
		_posture = Posture.UPRIGHT
		_prone_progress = 0.0
		floating_prone = false
		_begin_swim()
		swimming = true
		return
	if not is_on_floor() and not floating_prone and not swimming:
		return
	match _posture:
		Posture.UPRIGHT:
			_upright_target_height = _capsule.height
			_active_prone_height = prone_height
			_active_prone_length = prone_length
			if _posture_path_is_clear(0.0, 1.0):
				_posture = Posture.LOWERING
				_step_down_grace = 0.0
		Posture.PRONE:
			_leave_prone()


## Leaves the prone stance at the tallest height the ceiling allows: a held
## crouch keeps the player down, otherwise the player stands.
func _leave_prone() -> void:
	if not _crouch_requested and _try_rise(standing_height):
		return
	_try_rise(minf(crouching_height, standing_height))


func _try_rise(height: float) -> bool:
	_upright_target_height = height
	if not _posture_path_is_clear(1.0, 0.0):
		return false
	_posture = Posture.RISING
	return true


func _move_prone(delta: float, crouch_pressed: bool, sprint_pressed: bool) -> void:
	swimming = false
	var jumping := _jump_requested
	_jump_requested = false
	# Jumping, running and crouching are all natural ways out of the prone
	# stance, so each one starts the rise instead of being swallowed here.
	if _posture != Posture.RISING and (jumping or crouch_pressed or sprint_pressed):
		_leave_prone()
	_apply_prone_yaw()
	var crawling := _posture == Posture.PRONE
	_advance_prone_transition(delta)
	var direction := global_basis * Vector3(_input_direction.x, 0.0, _input_direction.y)
	var surface := CombatSurface.locomotion(ground_surface) if surface_motion_enabled and (is_on_floor() or floating_prone) else Vector2.ONE
	var target := Vector2(direction.x, direction.z) * prone_speed * surface.y if crawling else Vector2.ZERO
	var horizontal := Vector2(velocity.x, velocity.z) if crawling else Vector2.ZERO
	horizontal = horizontal.move_toward(target, _movement_rate(target, horizontal, is_on_floor() or floating_prone) * surface.x * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	var fluid := _prone_fluid() if _posture == Posture.PRONE else null
	floating_prone = fluid != null
	if floating_prone:
		var target_y := fluid.surface_height() - _active_prone_height * 0.62
		velocity.y = move_toward(velocity.y, clampf((target_y - global_position.y) * 5.0, -1.5, 1.5), delta * 12.0)
	elif not is_on_floor():
		velocity.y += _vertical_gravity() * delta
	move_and_slide()


# Lab-only swim control: horizontal movement, surface hold, crouch to dive,
# jump to ascend. It does not enter the network movement snapshot contract.
func _move_swim(delta: float, fluid: LabFluidVolume) -> void:
	if not swimming:
		_begin_swim()
	swimming = true
	_jump_requested = false
	var direction := global_basis * Vector3(_input_direction.x, 0.0, _input_direction.y)
	var reloading := is_instance_valid(_carried_weapon) and _carried_weapon.reload_remaining > 0.0
	var speed := swim_speed * (swim_reload_multiplier if reloading else 1.0)
	var target := direction * speed
	velocity.x = move_toward(velocity.x, target.x, delta * swim_acceleration)
	velocity.z = move_toward(velocity.z, target.z, delta * swim_acceleration)
	var surface_y := fluid.surface_height()
	var rest_y := surface_y - prone_height * 0.72
	var vertical := clampf((rest_y - global_position.y) * 4.0, -1.4, 1.4)
	if _crouch_requested:
		vertical = -1.5
	elif swim_ascend:
		vertical = 1.6 if global_position.y < rest_y else 0.0
	velocity.y = move_toward(velocity.y, vertical, delta * 8.0)
	_update_swim_envelope(delta)
	move_and_slide()
	swim_depth = maxf(0.0, surface_y - global_position.y)
	# Leaving the volume or reaching a shallow ramp restores ordinary motion.
	if not fluid.contains_body_feet(global_position) or (is_on_floor() and swim_depth < 0.55 and not _crouch_requested):
		_end_swim()


func _begin_swim() -> void:
	_air_source = AirSource.FALL
	_upright_target_height = standing_height
	_active_prone_height = prone_height
	_active_prone_length = prone_length
	swim_pitch = -PI * 0.5
	swim_yaw = 0.0
	_capsule.radius = maxf(0.25, prone_height * 0.5)
	_capsule.height = maxf(standing_height, prone_length)
	_apply_swim_envelope(swim_pitch, swim_yaw)
	_step_down_grace = 0.0
	_slide_requested = false
	_slide_buffer_remaining = 0.0


func _update_swim_envelope(delta: float) -> void:
	var observed_vertical := get_real_velocity().y
	var desired_pitch := -PI * 0.5 + clampf(observed_vertical / 2.5, -0.42, 0.42)
	var desired_yaw := swim_yaw
	if _input_direction.length() > 0.15:
		desired_yaw = atan2(-_input_direction.x, -_input_direction.y)
	var pitch := lerpf(swim_pitch, desired_pitch, 1.0 - exp(-10.0 * delta))
	var yaw := lerp_angle(swim_yaw, desired_yaw, 1.0 - exp(-10.0 * delta))
	var height := _capsule.radius + (_capsule.height * 0.5 - _capsule.radius) * absf(cos(pitch))
	var pose := Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), Vector3.UP * height)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _capsule
	query.transform = (global_transform * pose).translated(Vector3.UP * POSTURE_PROBE_LIFT)
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	if get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		_apply_swim_envelope(pitch, yaw)


func _apply_swim_envelope(pitch: float, yaw: float) -> void:
	swim_pitch = pitch
	swim_yaw = yaw
	swim_center_height = _capsule.radius + (_capsule.height * 0.5 - _capsule.radius) * absf(cos(pitch))
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	_collision.transform = Transform3D(basis, Vector3.UP * swim_center_height)
	# Eyes follow the head end of the horizontal capsule, not a standing pivot.
	_view_pivot.position = _collision.position + basis * Vector3.UP * 0.65 + Vector3.UP * 0.08


func _end_swim() -> void:
	swimming = false
	swim_depth = 0.0
	_capsule.radius = _upright_radius
	_collision.rotation = Vector3.ZERO
	_view_pivot.position.x = 0.0
	_view_pivot.position.z = 0.0
	_set_height(standing_height)


func _prone_fluid() -> LabFluidVolume:
	if not surface_motion_enabled:
		return null
	for zone: LabFluidVolume in get_tree().get_nodes_in_group(LabFluidVolume.GROUP):
		if zone.contains_body_feet(global_position):
			return zone
	return null


func _advance_prone_transition(delta: float) -> void:
	if _posture == Posture.PRONE:
		return
	var lowering := _posture == Posture.LOWERING
	var target := 1.0 if lowering else 0.0
	var duration := prone_lower_time if lowering else prone_rise_time
	var progress := move_toward(_prone_progress, target, delta / duration)
	if not _posture_path_is_clear(_prone_progress, progress, 2):
		return
	_prone_progress = progress
	_collision.transform = _pose_capsule(_capsule, progress)
	var eye_height := lerpf(_upright_target_height, _active_prone_height, progress)
	_view_pivot.position.y = eye_height - EYE_INSET
	if is_equal_approx(progress, target):
		_posture = Posture.PRONE if lowering else Posture.UPRIGHT


func _posture_path_is_clear(
		from: float, to: float, samples: int = POSTURE_PROBE_SAMPLES) -> bool:
	for sample in range(1, samples + 1):
		var progress := lerpf(from, to, float(sample) / samples)
		if not _pose_is_clear(global_transform, progress):
			return false
	return true


func _pose_capsule(shape: CapsuleShape3D, progress: float) -> Transform3D:
	shape.radius = lerpf(_upright_radius, _active_prone_height * 0.5, progress)
	shape.height = lerpf(_upright_target_height, _active_prone_length, progress)
	var tilt := progress * PI * 0.5
	var diameter := shape.radius * 2.0
	var vertical_extent := diameter + (shape.height - diameter) * cos(tilt)
	return Transform3D(Basis(Vector3.RIGHT, tilt), Vector3.UP * vertical_extent * 0.5)


func _pose_is_clear(body: Transform3D, progress: float) -> bool:
	var pose := _pose_capsule(_posture_probe, progress)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _posture_probe
	# Allow the touching floor while leaving clearance checks on sides and above.
	query.transform = (body * pose).translated(Vector3.UP * POSTURE_PROBE_LIFT)
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _apply_prone_yaw() -> void:
	if is_zero_approx(_prone_yaw):
		return
	var steps := ceili(absf(_prone_yaw) / MAX_YAW_PROBE_STEP)
	var increment := _prone_yaw / steps
	_prone_yaw = 0.0
	for step in range(steps):
		var candidate := global_transform
		candidate.basis = candidate.basis.rotated(Vector3.UP, increment)
		if not _pose_is_clear(candidate, _prone_progress):
			return
		global_transform = candidate


func _opposition(heading: Vector2, intent: Vector2) -> float:
	return maxf(0.0, -heading.dot(intent))


func _update_ground_surface() -> void:
	if floating_prone or swimming:
		ground_surface = &"water"
		return
	if not is_on_floor():
		ground_surface = CombatSurface.DEFAULT
		return
	# Slide contacts are not guaranteed to contain the floor every tick, and
	# can contain the previous tile at a seam. Probe beneath the current feet.
	var query := PhysicsRayQueryParameters3D.create(global_position + up_direction * 0.30,
		global_position - up_direction * 0.35, collision_mask, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and (hit["normal"] as Vector3).dot(up_direction) >= cos(floor_max_angle):
		ground_surface = CombatSurface.identify(hit["collider"])
		return
	var best := cos(floor_max_angle)
	ground_surface = CombatSurface.DEFAULT
	for index in get_slide_collision_count():
		var contact := get_slide_collision(index)
		var alignment := contact.get_normal().dot(up_direction)
		if alignment >= best:
			best = alignment
			ground_surface = CombatSurface.identify(contact.get_collider())


func _movement_rate(target: Vector2, horizontal: Vector2, grounded: bool) -> float:
	var target_length := target.length()
	var rate := deceleration if target_length <= 0.0001 else acceleration
	if target_length > 0.0001:
		var direction := target / target_length
		# Turning and accelerating use acceleration; moving against the intent
		# or above the target speed uses deceleration.
		if horizontal.dot(direction) < 0.0 or horizontal.length() > target_length:
			rate = deceleration
	if not grounded:
		rate *= air_control
	return rate


func _update_stance(delta: float) -> void:
	var target := standing_height
	if _posture == Posture.SLIDING or (_crouch_requested and not _slide_pending) \
			or (_is_crouched() and not _has_standing_clearance()):
		target = minf(crouching_height, standing_height)
	if not is_equal_approx(_capsule.height, target):
		_set_height(move_toward(_capsule.height, target, stance_speed * delta))


func _set_height(height: float) -> void:
	_capsule.height = height
	_collision.position.y = height * 0.5
	_view_pivot.position.y = height - EYE_INSET


func _is_crouched() -> bool:
	return _capsule.height < standing_height - STEP_CLEARANCE


func _has_standing_clearance() -> bool:
	var rise := standing_height - _capsule.height
	# Test the volume swept by the upper cap without testing the occupied floor.
	_headroom_shape.height = _capsule.radius * 2.0 + rise
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _headroom_shape
	query.transform = Transform3D(Basis.IDENTITY,
		global_position + Vector3.UP * (_capsule.height - _capsule.radius + rise * 0.5))
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _try_step_up(motion: Vector3, target_velocity: Vector2) -> void:
	if not test_move(global_transform, motion, _step_hit):
		return
	var minimum_floor_normal := cos(floor_max_angle)
	if _step_hit.get_normal().dot(up_direction) >= minimum_floor_normal:
		return

	# Look past the capsule rim to find the tread instead of the riser.
	var rim := global_position + motion + motion.normalized() * (_capsule.radius + safe_margin)
	var probe := PhysicsRayQueryParameters3D.create(
		rim + Vector3.UP * (max_step_height + STEP_CLEARANCE),
		rim + Vector3.UP * STEP_CLEARANCE, collision_mask, [get_rid()])
	var tread := get_world_3d().direct_space_state.intersect_ray(probe)
	if tread.is_empty():
		return
	var tread_normal: Vector3 = tread.normal
	if tread_normal.dot(up_direction) < minimum_floor_normal:
		return
	var tread_position: Vector3 = tread.position
	var lift := Vector3.UP * (tread_position.y - global_position.y + STEP_CLEARANCE)
	var raised := global_transform.translated(lift)
	if test_move(global_transform, lift) or test_move(raised, motion):
		return
	global_position += lift
	# A body that was already blocked has lost its horizontal velocity. Restore
	# the intended speed so it carries onto the tread instead of slipping back;
	# without this, low acceleration and air control loop forever at the riser.
	velocity.x = target_velocity.x
	velocity.z = target_velocity.y
	velocity.y = 0.0


func _try_step_down() -> void:
	# Probe below the capsule footprint for a tread no deeper than one step.
	# The probe sits slightly behind the axis: when the rounded bottom clears an
	# edge, the supporting tread is under the trailing half of the capsule.
	var horizontal := Vector2(velocity.x, velocity.z).normalized()
	var back := Vector3(-horizontal.x, 0.0, -horizontal.y) * _capsule.radius * 0.75
	var from := global_position + back + up_direction * STEP_CLEARANCE
	var to := from - up_direction * max_step_height
	var probe := PhysicsRayQueryParameters3D.create(from, to, collision_mask, [get_rid()])
	var tread := get_world_3d().direct_space_state.intersect_ray(probe)
	if tread.is_empty() or tread.normal.dot(up_direction) < cos(floor_max_angle):
		return
	var drop := global_position.y - float(tread.position.y)
	if drop <= STEP_CLEARANCE:
		return
	var before := global_position
	var collision := move_and_collide(-up_direction * drop)
	if collision != null and collision.get_normal().dot(up_direction) < cos(floor_max_angle):
		# A wall crossed the path on the way down: cancel the snap.
		global_position = before
		return
	velocity.y = 0.0
	if not _replaying_motion:
		stepped_down.emit(before.y - global_position.y)

func set_network_intent(direction: Vector2, yaw: float, pitch: float, sprint: bool, crouch: bool,
		tapped: bool, jump: bool = false, prone: bool = false, dodge: bool = false) -> void:
	global_rotation.y = yaw
	_view_pivot.rotation.x = pitch
	set_move_intent(direction, sprint, crouch, tapped, tapped and not crouch)
	if jump:
		request_jump()
	if prone:
		request_prone_toggle()
	if dodge:
		request_dodge_roll()


func _motion_has_floor() -> bool:
	return _network_floor if _network_floor_pending else is_on_floor()


func _motion_floor_normal() -> Vector3:
	return _network_normal if _network_floor_pending else get_floor_normal()


func advance_network_motion(delta: float, replayed: bool) -> void:
	_replaying_motion = replayed
	_advance_motion(delta)
	_network_floor_pending = false
	_replaying_motion = false


func capture_network_motion() -> Array:
	var flags := int(_sprint_requested) | (int(_crouch_requested) << 1) | (int(_crouch_held) << 2) \
		| (int(_ignore_crouch_until_release) << 3) | (int(_slide_requested) << 4) \
		| (int(_slide_pending) << 5) | (int(_slide_armed) << 6) | (int(_slide_cancel_requested) << 7) \
		| (int(_jump_requested) << 8) | (int(_prone_requested) << 9)
	var prone := [_prone_progress, _prone_yaw, _upright_target_height, _active_prone_height,
		_active_prone_length, _capsule.radius]
	var parkour := [_parkour_elapsed, _parkour.to_state()] if is_parkouring() else []
	# The roll travels as its own state: the frozen heading, the remaining time,
	# the dive flags and the cooldown all decide the trajectory the next tick
	# resolves, so a replay cannot re-derive them from the posture alone.
	var roll := [_roll_remaining, Vector2(_roll_direction.x, _roll_direction.z),
		_roll_dive, _roll_launch_pending, _roll_cooldown_remaining]
	return [global_position, velocity, global_rotation.y, _view_pivot.rotation.x, get_real_velocity(),
		is_on_floor(), get_floor_normal(), _capsule.height, _posture, horizontal_speed, _input_direction,
		_smoothed_target_speed, _step_down_grace, _slide_remaining, _slide_velocity, _slide_buffer_remaining, flags,
		prone, parkour, Vector2(_jump_pad_contact, _jump_pad_cooldown), roll, stamina.capture(), _air_source, lean.capture()]


func restore_network_motion(state: Array) -> void:
	global_position = state[MotionField.POSITION]
	global_rotation.y = state[MotionField.YAW]
	_view_pivot.rotation.x = state[MotionField.PITCH]
	velocity = state[MotionField.VELOCITY]
	_network_real_velocity = state[MotionField.REAL_VELOCITY]
	_network_floor = state[MotionField.GROUNDED]
	_network_normal = state[MotionField.NORMAL]
	_network_floor_pending = true
	_posture = state[MotionField.POSTURE] as Posture
	_restore_network_posture(state[MotionField.HEIGHT], state[MotionField.PRONE])
	_restore_network_parkour(state[MotionField.PARKOUR])
	horizontal_speed = state[MotionField.SPEED]
	_input_direction = state[MotionField.DIRECTION]
	_smoothed_target_speed = state[MotionField.TARGET_SPEED]
	_step_down_grace = state[MotionField.STEP_GRACE]
	_slide_remaining = state[MotionField.SLIDE_TIME]
	_slide_velocity = state[MotionField.SLIDE_VELOCITY]
	_slide_buffer_remaining = state[MotionField.SLIDE_BUFFER]
	var flags: int = state[MotionField.FLAGS]
	_sprint_requested = bool(flags & 1)
	_crouch_requested = bool(flags & 2)
	_crouch_held = bool(flags & 4)
	_ignore_crouch_until_release = bool(flags & 8)
	_slide_requested = bool(flags & 16)
	_slide_pending = bool(flags & 32)
	_slide_armed = bool(flags & 64)
	_slide_cancel_requested = bool(flags & 128)
	_jump_requested = bool(flags & 256)
	_prone_requested = bool(flags & 512)
	var jump_pad: Vector2 = state[MotionField.JUMP_PAD]
	_jump_pad_contact = int(jump_pad.x)
	_jump_pad_cooldown = jump_pad.y
	_restore_network_roll(state[MotionField.ROLL])
	stamina.restore(state[MotionField.STAMINA])
	_air_source = state[MotionField.AIR_SOURCE] as AirSource
	lean.restore(state[MotionField.LEAN])
	if not swimming and not floating_prone:
		_view_pivot.position.x = lean.offset() + shoulder_eye_offset * (1.0 - absf(lean.amount))


func _restore_network_roll(roll: Array) -> void:
	_roll_remaining = roll[0]
	var heading: Vector2 = roll[1]
	_roll_direction = Vector3(heading.x, 0.0, heading.y)
	_roll_dive = roll[2]
	_roll_launch_pending = roll[3]
	_roll_cooldown_remaining = roll[4]


func _restore_network_posture(height: float, prone: Array) -> void:
	_prone_progress = prone[0]
	_prone_yaw = prone[1]
	_upright_target_height = prone[2]
	_active_prone_height = prone[3]
	_active_prone_length = prone[4]
	if _posture in [Posture.LOWERING, Posture.PRONE, Posture.RISING]:
		_collision.transform = _pose_capsule(_capsule, _prone_progress)
		_view_pivot.position.y = lerpf(_upright_target_height, _active_prone_height, _prone_progress) - EYE_INSET
	else:
		_capsule.radius = prone[5]
		_collision.rotation = Vector3.ZERO
		_set_height(height)


func _restore_network_parkour(parkour: Array) -> void:
	if parkour.is_empty():
		_parkour = null
		_parkour_elapsed = 0.0
		_parkour_duration = 0.0
		return
	_parkour = ParkourTrajectory.new()
	_parkour.restore_state(parkour[1])
	_parkour_elapsed = parkour[0]
	_parkour_duration = _parkour.duration
