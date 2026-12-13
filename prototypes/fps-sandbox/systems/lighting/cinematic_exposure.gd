extends RefCounted
## Opt-in Forward+ metering; the caller owns the camera and authored exposure.
## Native metering has one adaptation speed and no histogram/deadband controls.
const METER_SCALE := 0.18
# At ISO 100, Godot converts these bounds to 0.09 and 0.36 luminance.
const MIN_SENSITIVITY := 72.0
const MAX_SENSITIVITY := 288.0
const ADAPTATION_SPEED := 0.8
const COMFORT_EV := 0.35
const COMFORT_SPEED := 0.65
enum Mode { FIXED, COMFORT, WIDE }

var _camera: Camera3D
var _original: CameraAttributes
var _owned: CameraAttributesPractical
var mode: int = Mode.FIXED

func apply(camera: Camera3D, desktop: bool, profile: int = Mode.COMFORT) -> bool:
	if not desktop or not is_instance_valid(camera) or _owned != null or profile not in [Mode.COMFORT, Mode.WIDE]:
		return false
	# Do not replace physical camera optics or existing DOF settings.
	if camera.attributes != null and not camera.attributes is CameraAttributesPractical:
		return false
	if camera.attributes == null and camera.get_world_3d() != null and camera.get_world_3d().camera_attributes != null:
		return false
	_camera = camera
	_original = camera.attributes
	_owned = _original.duplicate() as CameraAttributesPractical if _original != null else CameraAttributesPractical.new()
	_owned.auto_exposure_scale = METER_SCALE
	_configure_profile(profile)
	_owned.auto_exposure_enabled = true
	_camera.attributes = _owned
	return true

## Updating the existing attributes preserves the renderer's luminance history.
func select(profile: int) -> bool:
	if not active() or profile not in [Mode.COMFORT, Mode.WIDE]:
		return false
	if mode != profile:
		_configure_profile(profile)
	return true

func _configure_profile(profile: int) -> void:
	var sensitivity_ratio := _owned.exposure_sensitivity / 100.0
	var center := sqrt(MIN_SENSITIVITY * MAX_SENSITIVITY)
	var ratio := pow(2.0, COMFORT_EV if profile == Mode.COMFORT else 1.0)
	_owned.auto_exposure_min_sensitivity = center / ratio * sensitivity_ratio
	_owned.auto_exposure_max_sensitivity = center * ratio * sensitivity_ratio
	_owned.auto_exposure_speed = COMFORT_SPEED if profile == Mode.COMFORT else ADAPTATION_SPEED
	mode = profile

func active() -> bool:
	return is_instance_valid(_camera) and _owned != null and _camera.attributes == _owned

func restore() -> void:
	# Do not overwrite an external camera change made while this profile was active.
	if active():
		_camera.attributes = _original
	_camera = null
	_original = null
	_owned = null
	mode = Mode.FIXED
