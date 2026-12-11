extends RefCounted
## Opt-in Walk vertical-IK preview calibration for the Animation Lab.
##
## Every table below is the exact four-morphology set measured by the contact
## probe's neutral/short_feminine/tall_muscular/tall_extreme three-tap run.
## Morphology identities are matched exactly, never blended or interpolated.
##
## Calibration limits:
##   - only the four exact probe morphologies listed in IDENTITIES;
##   - Walk clip only, 48-phase probe grid;
##   - vertical ankle correction only, no XZ lock or world-travel correction;
##   - cyclic monotone cubic phase interpolation (linear retained only as the
##     standalone comparator);
##   - measured on the canonical imported human at the probe's exact morphs,
##     not on blended clips or intermediate morphologies.
## Do not publish a pose from here: callers publish one final snapshot after
## apply() returns.

const LimbIK := preload("res://systems/character/animation/human_limb_ik.gd")
const PhaseCurve := preload("res://systems/character/animation/human_walk_phase_curve.gd")

const SAMPLE_COUNT := 48
const NEUTRAL_TOLERANCE := 0.000001
const CALIBRATION_LIMITS := "four exact probe morphologies only (neutral, short_feminine, tall_muscular, tall_extreme); Walk only; 48-phase vertical three-tap calibration; cyclic monotone cubic phase interpolation; no interpolation across identities; no XZ/world correction; not validated on blended clips or intermediate morphologies"

const IDENTITIES := {
	"neutral": {},
	"short_feminine": {"gender": -0.55, "height": -0.65, "weight": 0.45},
	"tall_muscular": {"height": 0.55, "muscle": 0.7, "shoulders": 0.5},
	"tall_extreme": {"height": 1.0},
}
const TABLES := {
	"neutral": {
		"left": [
		0.001274428, 0.001486453, 0.000838111, 0.000212025, 0.000000000, 0.001649586,
		0.003351883, 0.005158587, 0.005419164, 0.005629258, 0.005561819, 0.005065107,
		0.004144739, 0.002923621, 0.001551914, 0.000559892, 0.000041743, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.001110173, 0.003580976, 0.004902322, 0.003792149, 0.001321346,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000648342, 0.001274428,
		],
		"right": [
		0.000000000, 0.000553408, 0.002438897, 0.004325508, 0.003772100, 0.001886611,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000862405,
		0.001060283, 0.001060283, 0.000197877, 0.000000000, 0.000261197, 0.001177525,
		0.001944393, 0.002270571, 0.001736465, 0.001151665, 0.000564290, 0.000182069,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		],
	},
	"short_feminine": {
		"left": [
		0.005342609, 0.007377898, 0.007269654, 0.005880303, 0.004679541, 0.005411103,
		0.006486883, 0.007211886, 0.006358488, 0.005593806, 0.004837608, 0.004026092,
		0.003129259, 0.002119355, 0.001067236, 0.000340948, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000754589, 0.000754589, 0.000754589, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000547519, 0.002641235, 0.005342609,
		],
		"right": [
		0.000000000, 0.000000000, 0.000336599, 0.000350911, 0.000350911, 0.000014312,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.001341105, 0.003948243,
		0.006495483, 0.007083637, 0.005331875, 0.002876236, 0.002977421, 0.004464900,
		0.006298126, 0.005757102, 0.004468625, 0.003198790, 0.002014505, 0.000960127,
		0.000305135, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		],
	},
	"tall_muscular": {
		"left": [
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000994944,
		0.002416430, 0.004321762, 0.005677117, 0.006851006, 0.007479452, 0.007340285,
		0.006486317, 0.005195645, 0.003801244, 0.002483463, 0.001288229, 0.000471499,
		0.000047873, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.001584422, 0.005970271, 0.012371044, 0.016170872, 0.012682980, 0.006282207,
		0.000897956, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		],
		"right": [
		0.000166293, 0.003274541, 0.008717413, 0.014606865, 0.014893957, 0.009451085,
		0.003395341, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000122679, 0.000339115, 0.000598110, 0.000753627, 0.000817970, 0.000779766,
		0.000611988, 0.000331210, 0.000110418, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000166293,
		],
	},
	"tall_extreme": {
		"left": [
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000580329,
		0.001893782, 0.004002329, 0.006255634, 0.008220576, 0.009421368, 0.009578500,
		0.008783327, 0.007441062, 0.006029561, 0.004815891, 0.003858565, 0.003090568,
		0.002513553, 0.002150839, 0.002136896, 0.002378711, 0.002625340, 0.003181275,
		0.006073180, 0.012325713, 0.020667618, 0.025627354, 0.022468654, 0.012773489,
		0.003987496, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		],
		"right": [
		0.001543104, 0.006691073, 0.015170452, 0.023304095, 0.024808489, 0.016605834,
		0.007060960, 0.000276724, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000, 0.000000000,
		0.000000000, 0.000040217, 0.000325114, 0.000808347, 0.001407169, 0.001821163,
		0.002020701, 0.002011606, 0.001901739, 0.001800818, 0.001842696, 0.002045325,
		0.002337654, 0.002532062, 0.002416434, 0.001674127, 0.000807898, 0.001543104,
		],
	},
}


## Returns the exact measured identity name, or empty for any in-between morph.
func calibration_key(morphs: Dictionary) -> String:
	for name: String in IDENTITIES:
		if _matches(morphs, IDENTITIES[name]):
			return name
	return ""


func _matches(morphs: Dictionary, expected: Dictionary) -> bool:
	for key: Variant in morphs:
		var value := float(morphs[key])
		if absf(value) <= NEUTRAL_TOLERANCE:
			continue
		if not expected.has(key):
			return false
		if absf(value - float(expected[key])) > NEUTRAL_TOLERANCE:
			return false
	for key: Variant in expected:
		if absf(float(morphs.get(key, 0.0)) - float(expected[key])) > NEUTRAL_TOLERANCE:
			return false
	return true


## Key tables are owned here; interpolation is delegated to the single
## phase-curve source of truth.
var _phase_curve: RefCounted = PhaseCurve.new()
var _key_cache := {}
var _curve_cache := {}


func _key_values(side: String, key: String) -> PackedFloat32Array:
	var cache_key := key + ":" + side
	if not _key_cache.has(cache_key):
		var values := PackedFloat32Array()
		var table: Array = TABLES[key][side]
		for index: int in SAMPLE_COUNT - 1:
			values.append(float(table[index]))
		_key_cache[cache_key] = values
	return _key_cache[cache_key]


## Linear comparator only; the preview path uses correction_at().
func correction_at_linear(phase: float, side: String, key: String) -> float:
	if not TABLES.has(key) or not is_finite(phase):
		return 0.0
	return _phase_curve.linear_at(phase, _key_values(side, key))


## Cyclic monotone cubic preview evaluation.
func correction_at(phase: float, side: String, key: String) -> float:
	if not TABLES.has(key) or not is_finite(phase):
		return 0.0
	var cache_key := key + ":" + side
	if not _curve_cache.has(cache_key):
		_curve_cache[cache_key] = _phase_curve.build(_key_values(side, key))
	return _phase_curve.cubic_at(phase, _curve_cache[cache_key])


## Applies both leg corrections at the current raw skeleton pose for the given
## exact identity. Both chains are validated and snapshotted before any solve;
## a failed solve restores every touched chain bone, so callers never inherit a
## partial pose. The caller owns the single final appearance.publish_pose().
func apply(skeleton: Skeleton3D, phase: float, key: String) -> Dictionary:
	if skeleton == null or not is_instance_valid(skeleton):
		return {"ok": false, "reason": "skeleton missing"}
	if not TABLES.has(key):
		return {"ok": false, "reason": "morphology not calibrated"}
	if not is_finite(phase):
		return {"ok": false, "reason": "phase is not finite"}
	var iks := {}
	var chains := {}
	var snapshots := {}
	for side: String in ["left", "right"]:
		var suffix := "_l" if side == "left" else "_r"
		var root := skeleton.find_bone("thigh" + suffix)
		var middle := skeleton.find_bone("calf" + suffix)
		var end := skeleton.find_bone("foot" + suffix)
		if root < 0 or middle < 0 or end < 0:
			return {"ok": false, "reason": "IK chain missing", "side": side}
		var ik := LimbIK.new()
		if not ik.bind(skeleton, StringName("thigh" + suffix), StringName("calf" + suffix), StringName("foot" + suffix)):
			return {"ok": false, "reason": "IK chain missing", "side": side}
		iks[side] = ik
		chains[side] = [root, middle, end]
		snapshots[side] = [skeleton.get_bone_pose(root), skeleton.get_bone_pose(middle), skeleton.get_bone_pose(end)]
	var clamped_samples := 0
	var failed_samples := 0
	var applied := {"left": 0.0, "right": 0.0}
	for side: String in ["left", "right"]:
		var suffix := "_l" if side == "left" else "_r"
		var shift := correction_at(phase, side, key)
		applied[side] = shift
		if shift <= 0.0:
			continue
		var ik: RefCounted = iks[side]
		var ankle := skeleton.get_bone_global_pose(skeleton.find_bone("foot" + suffix)).origin
		var knee := skeleton.get_bone_global_pose(skeleton.find_bone("calf" + suffix)).origin
		var hip := skeleton.get_bone_global_pose(skeleton.find_bone("thigh" + suffix)).origin
		if not ik.solve(ankle + Vector3.UP * shift, knee - hip):
			_restore(skeleton, chains, snapshots)
			return {"ok": false, "reason": "IK solve failed", "side": side}
		if ik.last_clamped:
			clamped_samples += 1
	return {
		"ok": true,
		"phase": clampf(phase, 0.0, 1.0),
		"calibration_key": key,
		"left_m": applied["left"],
		"right_m": applied["right"],
		"clamped_samples": clamped_samples,
		"failed_samples": failed_samples,
	}


func _restore(skeleton: Skeleton3D, chains: Dictionary, snapshots: Dictionary) -> void:
	for side: String in chains:
		var indices: Array = chains[side]
		var poses: Array = snapshots[side]
		for index: int in indices.size():
			skeleton.set_bone_pose(indices[index], poses[index])
	skeleton.force_update_all_bone_transforms()
