extends RefCounted
## Static, opt-in Idle grounding for the lab only.
##
## This module owns no geometry: it consumes per-phase, per-morphology
## measurements of the actual skinned sole (metres, world Y) and turns them
## into a model-space vertical offset. The lab applies that offset to the
## preview model; bones and animation data are never modified. Applying is
## explicit (one static pose at a time): there is no per-frame correction and
## no moving-clip path here.
##
## The measurement table is injected data produced by the verified contact
## probe / check tooling. Keeping vertex and skin code out of this file avoids
## a second runtime copy of the sole sampler. Re-run
## tools/human/animation/check_idle_grounding.gd -- --emit after changing the
## canonical human asset or a calibrated morphology.

const PHASE_COUNT := 24
const CALIBRATION_KEYS: Array[String] = ["neutral", "height_min", "height_max"]
const MATCH_EPSILON := 0.0001
const DEFAULT_CALIBRATION := {
	"neutral": {"morphs": {}, "sole_min_y_m": [-0.0108345, -0.0114093, -0.0115323, -0.0106658, -0.0101227, -0.0095822, -0.0094916, -0.0093486, -0.0095210, -0.0098944, -0.0102854, -0.0106629, -0.0114222, -0.0112535, -0.0109270, -0.0104541, -0.0099281, -0.0094323, -0.0093807, -0.0094024, -0.0096054, -0.0099997, -0.0104528, -0.0108345]},
	"height_min": {"morphs": {"height": -1.0}, "sole_min_y_m": [-0.0160450, -0.0166457, -0.0170068, -0.0165559, -0.0164660, -0.0163203, -0.0164639, -0.0155892, -0.0158875, -0.0158028, -0.0157642, -0.0158048, -0.0160869, -0.0164074, -0.0164644, -0.0164251, -0.0163621, -0.0161884, -0.0160905, -0.0157083, -0.0159312, -0.0159188, -0.0159569, -0.0160450]},
	"height_max": {"morphs": {"height": 1.0}, "sole_min_y_m": [-0.0183176, -0.0187376, -0.0186133, -0.0184070, -0.0177649, -0.0170905, -0.0170159, -0.0167694, -0.0169942, -0.0174320, -0.0178729, -0.0183117, -0.0193995, -0.0192246, -0.0188665, -0.0182972, -0.0176198, -0.0169254, -0.0168274, -0.0167341, -0.0169242, -0.0173507, -0.0178693, -0.0183176]},
}

var _calibration: Dictionary = {}
var _applied := false
var _applied_model: Node3D
var _base_position := Vector3.ZERO
var _applied_offset := 0.0
var _applied_key := ""


func _init() -> void:
	_calibration = DEFAULT_CALIBRATION.duplicate(true)


## Installs a calibration dictionary with the same shape as
## DEFAULT_CALIBRATION. Returns false for malformed or non-finite data; a
## failed injection leaves the previous table untouched.
func set_calibration(calibration: Dictionary) -> bool:
	if calibration.is_empty():
		return false
	for key: String in CALIBRATION_KEYS:
		if not calibration.has(key):
			return false
		var entry: Variant = calibration[key]
		if not entry is Dictionary:
			return false
		var values: Variant = entry.get("sole_min_y_m")
		if not values is Array or values.size() < 2:
			return false
		for value: Variant in values:
			if not (value is float or value is int) or not is_finite(float(value)):
				return false
		if not entry.get("morphs") is Dictionary:
			return false
	_calibration = calibration.duplicate(true)
	return true


func calibration() -> Dictionary:
	return _calibration.duplicate(true)


func default_calibration() -> Dictionary:
	return DEFAULT_CALIBRATION.duplicate(true)


func has_calibration(key: String) -> bool:
	if not _calibration.has(key):
		return false
	var values: Variant = _calibration[key].get("sole_min_y_m")
	return values is Array and values.size() >= 2


## Exact morphology match only. The prototype never guesses a correction for
## a morphology that was not measured.
func calibration_key(morphs: Dictionary) -> String:
	for key: String in CALIBRATION_KEYS:
		if has_calibration(key) and _morphs_match(morphs, _calibration[key]["morphs"]):
			return key
	return ""


func sole_min_y(key: String, phase: float) -> float:
	if not has_calibration(key):
		return 0.0
	var values: Array = _calibration[key]["sole_min_y_m"]
	var scaled := clampf(phase, 0.0, 1.0) * float(values.size() - 1)
	var low := int(floor(scaled))
	var high := mini(low + 1, values.size() - 1)
	return lerpf(float(values[low]), float(values[high]), scaled - float(low))


## Vertical correction that puts the lowest measured sole vertex on Y=0.
func grounding_offset(key: String, phase: float) -> float:
	if not has_calibration(key):
		return 0.0
	return -sole_min_y(key, phase)


## Applies the offset to a model node relative to its ungrounded base position.
## Returns the offset in metres. The caller must pass the base position captured
## before this call; repeated applications restore that base first.
func apply(model: Node3D, base_position: Vector3, key: String, phase: float) -> float:
	if not is_instance_valid(model) or not has_calibration(key):
		return 0.0
	if _applied:
		_restore_applied_model()
	_base_position = base_position
	_applied_model = model
	_applied_offset = grounding_offset(key, phase)
	_applied_key = key
	_applied = true
	model.position = base_position + Vector3.UP * _applied_offset
	return _applied_offset


func restore(model: Node3D) -> void:
	if is_instance_valid(_applied_model):
		_applied_model.position = _base_position
	elif is_instance_valid(model):
		model.position = _base_position
	_applied_model = null
	_applied = false
	_applied_offset = 0.0
	_applied_key = ""


func _restore_applied_model() -> void:
	if is_instance_valid(_applied_model):
		_applied_model.position = _base_position
	_applied_model = null


func applied() -> bool:
	return _applied


func applied_offset() -> float:
	return _applied_offset


func applied_key() -> String:
	return _applied_key


func _morphs_match(morphs: Dictionary, expected: Dictionary) -> bool:
	for parameter: Variant in morphs:
		var wanted := float(expected.get(parameter, 0.0))
		if absf(float(morphs[parameter]) - wanted) > MATCH_EPSILON:
			return false
	for parameter: Variant in expected:
		if not morphs.has(parameter):
			return false
	return true
