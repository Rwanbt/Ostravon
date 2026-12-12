extends RefCounted
## Experimental secondary motion: one signed twist about each source fiber's
## first edge, then the separate rigid head transform. The shader must apply
## the same angle to every knot of that fiber. This is an isometry, not a
## contact solver; straight fibers along their first edge do not visibly move.
const FIXED_DT: float = 1.0/120.0
const MAX_STEPS: int = 12
const MAX_ANGLE_RAD: float = 0.12
const MAX_SPEED_RAD_S: float = 2.0
const MAX_ACCEL_RAD_S2: float = 120.0
const SPRING_RATE: float = 12.0
const INERTIAL_GAIN: float = 0.8
const TELEPORT_M: float = 0.35
const TELEPORT_RAD: float = 0.75
# Fixed signed head-local projection, primarily yaw; pitch and roll also drive it.
const DRIVE_AXIS: Vector3 = Vector3(0.35,1.0,0.2)

var _configured: bool = false
var _initial_head: Transform3D = Transform3D.IDENTITY
var _current_head: Transform3D = Transform3D.IDENTITY
var _sample_basis: Basis = Basis.IDENTITY
var _accumulator: float = 0.0
var _angle: float = 0.0
var _speed: float = 0.0
var _previous_drive_speed: float = 0.0
var _last_accel: float = 0.0
var _last_steps: int = 0
var _updates: int = 0
var _resets: int = 0
var _last_reset: String = ""

func configure(head: Transform3D) -> bool:
	if not _valid_head(head):
		return false
	_configured = true
	_initial_head = head
	_updates = 0
	_resets = 0
	_reset(head,"configure")
	return true

## Invalid inputs preserve state. Discontinuous valid poses reset the spring
## without changing the initial body-local coordinate frame.
func update(head: Transform3D, dt: float) -> bool:
	if not _configured or not _valid_head(head) or not is_finite(dt) or dt<0.0:
		return false
	_updates += 1
	_last_steps = 0
	if dt==0.0:
		_reset(head,"explicit_pose")
		_resets += 1
		return true
	if dt>FIXED_DT*MAX_STEPS+0.000000001:
		_reset(head,"long_frame")
		_resets += 1
		return true
	var previous: Transform3D = _current_head
	if previous.origin.distance_to(head.origin)>TELEPORT_M or _rotation_vector(previous.basis,head.basis).length()>TELEPORT_RAD:
		_reset(head,"teleport")
		_resets += 1
		return true
	# Sample the pose at fixed tick times within this frame. This prevents
	# sub-frame updates from being discarded or applied repeatedly.
	var tick: float = FIXED_DT-_accumulator
	while tick<=dt+0.000000001 and _last_steps<MAX_STEPS:
		var sampled: Basis = previous.basis.slerp(head.basis,clampf(tick/dt,0.0,1.0))
		_step(sampled)
		_last_steps += 1
		tick += FIXED_DT
	_accumulator = clampf(_accumulator+dt-_last_steps*FIXED_DT,0.0,FIXED_DT)
	_current_head = head
	return true

func angle() -> float:
	return _angle

func rigid_transform() -> Transform3D:
	return _current_head*_initial_head.inverse()

func metrics() -> Dictionary:
	return {"configured":_configured,"angle_rad":_angle,"angular_speed_rad_s":_speed,
		"drive_accel_rad_s2":_last_accel,"last_steps":_last_steps,"update_count":_updates,
		"reset_count":_resets,"last_reset":_last_reset,"max_angle_rad":MAX_ANGLE_RAD,
		"fixed_dt_s":FIXED_DT,"max_steps":MAX_STEPS,"spring_rate":SPRING_RATE,
		"inertial_gain":INERTIAL_GAIN,"drive_axis_head_local":DRIVE_AXIS.normalized()}

func _step(sampled: Basis) -> void:
	var local_rotation: Vector3 = _rotation_vector(_sample_basis,sampled)
	var drive_speed: float = local_rotation.dot(DRIVE_AXIS.normalized())/FIXED_DT
	_last_accel = clampf((drive_speed-_previous_drive_speed)/FIXED_DT,-MAX_ACCEL_RAD_S2,MAX_ACCEL_RAD_S2)
	_previous_drive_speed = drive_speed
	_sample_basis = sampled
	# Exact critically damped solution for a constant forcing over this tick.
	# Clamp state rather than widening the input geometry or adding offsets.
	var target: float = -INERTIAL_GAIN*_last_accel/(SPRING_RATE*SPRING_RATE)
	var displacement: float = _angle-target
	var transient: float = _speed+SPRING_RATE*displacement
	var decay: float = exp(-SPRING_RATE*FIXED_DT)
	var next_angle: float = target+(displacement+transient*FIXED_DT)*decay
	var next_speed: float = (_speed-SPRING_RATE*transient*FIXED_DT)*decay
	_angle = clampf(next_angle,-MAX_ANGLE_RAD,MAX_ANGLE_RAD)
	_speed = clampf(next_speed,-MAX_SPEED_RAD_S,MAX_SPEED_RAD_S)
	if absf(_angle)>=MAX_ANGLE_RAD and _angle*_speed>0.0:
		_speed = 0.0
	if absf(_angle)<0.000001 and absf(_speed)<0.00001 and absf(_last_accel)<0.00001:
		_angle = 0.0
		_speed = 0.0

func _reset(head: Transform3D, reason: String) -> void:
	_current_head = head
	_sample_basis = head.basis
	_accumulator = 0.0
	_angle = 0.0
	_speed = 0.0
	_previous_drive_speed = 0.0
	_last_accel = 0.0
	_last_steps = 0
	_last_reset = reason

static func _valid_head(head: Transform3D) -> bool:
	if not head.is_finite() or head.origin.abs()[head.origin.abs().max_axis_index()]>10.0:
		return false
	return absf(head.basis.determinant()-1.0)<0.0001 and head.basis.is_equal_approx(head.basis.orthonormalized())

static func _rotation_vector(from: Basis,to: Basis) -> Vector3:
	var rotation: Quaternion = (from.transposed()*to).get_rotation_quaternion().normalized()
	if rotation.w<0.0:
		rotation = -rotation
	var axis := Vector3(rotation.x,rotation.y,rotation.z)
	var magnitude: float = axis.length()
	if magnitude<0.0000001:
		return Vector3.ZERO
	return axis*(2.0*atan2(magnitude,rotation.w)/magnitude)
