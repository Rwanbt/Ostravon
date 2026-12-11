extends RefCounted
## Deterministic Walk correction-window schedules and metrics for the contact
## probe. The probe keeps sampling and IK application; this file owns only
## phase weights and the before/after, seam and correction-velocity metrics.
## No nodes, no scene and no runtime wiring.

const NARROW := {
	"left": {"start": 0.174, "end": 0.304},
	"right": {"start": 0.696, "end": 0.826},
}
const WIDE := {
	"left": {"start": 0.0, "end": 0.65},
	"right": {"start": 0.52, "end": 0.13},
}
const CONTACT_EPSILON_M := 0.005


static func windows(mode: String) -> Dictionary:
	return NARROW if mode == "narrow" else WIDE


static func ramp_samples(count: int) -> int:
	return maxi(1, int(round(float(count) / 24.0)))


static func weights(mode: String, count: int) -> Dictionary:
	var step := 1.0 / float(count - 1)
	var ramp := float(ramp_samples(count)) * step
	var result := {"left": PackedFloat32Array(), "right": PackedFloat32Array()}
	for side: String in ["left", "right"]:
		var window: Dictionary = windows(mode)[side]
		var start := float(window["start"])
		var end := float(window["end"])
		var length := fposmod(end - start, 1.0)
		var values: PackedFloat32Array = result[side]
		for index: int in count:
			var local := fposmod(float(index) * step, 1.0)
			var weight := 0.0
			if mode == "narrow":
				if local >= start and local <= end:
					weight = minf(smoothstep(start, start + ramp, local), 1.0 - smoothstep(end - ramp, end, local))
			else:
				var inside := fposmod(local - start, 1.0)
				if inside <= length:
					weight = minf(smoothstep(0.0, ramp, inside), 1.0 - smoothstep(length - ramp, length, inside))
			values.append(weight)
		result[side] = values
	return result


## Exact task-7 narrow summary: field names and order must stay stable so the
## previous narrow evidence hash is preserved.
static func summarize_narrow(pre: PackedFloat32Array, post: PackedFloat32Array, weight: PackedFloat32Array, clamped: int, failed: int) -> Dictionary:
	var post_min := INF
	var active_pre_min := INF
	var active_post_min := INF
	var follow_sum := 0.0
	var follow_max := 0.0
	var active := 0
	var max_post_step := 0.0
	var max_weight_step := 0.0
	for index: int in pre.size():
		var before := pre[index]
		var after := post[index]
		post_min = minf(post_min, after)
		if weight[index] > 0.0:
			active += 1
			active_pre_min = minf(active_pre_min, before)
			active_post_min = minf(active_post_min, after)
			var follow := (after - before) + before * weight[index]
			follow_sum += follow
			follow_max = maxf(follow_max, absf(follow))
		if index > 0:
			max_post_step = maxf(max_post_step, absf(after - post[index - 1]))
			max_weight_step = maxf(max_weight_step, absf(weight[index] - weight[index - 1]))
	var last := pre.size() - 1
	if active == 0:
		active_pre_min = 0.0
		active_post_min = 0.0
	return {
		"active_samples": active, "post_min_y_m": post_min,
		"active_pre_min_y_m": active_pre_min, "active_post_min_y_m": active_post_min,
		"follow_error_mean_m": follow_sum / maxf(1.0, float(active)), "follow_error_max_abs_m": follow_max,
		"clamped_samples": clamped, "failed_samples": failed,
		"seam": {"pre_delta_m": absf(pre[last] - pre[0]), "post_delta_m": absf(post[last] - post[0]), "weight_delta": absf(weight[last] - weight[0])},
		"max_adjacent_post_step_m": max_post_step, "max_adjacent_weight_step": max_weight_step,
	}


static func summarize_wide(pre: PackedFloat32Array, post: PackedFloat32Array, weight: PackedFloat32Array, clamped: int, failed: int, phase_step: float, duration: float) -> Dictionary:
	var summary := summarize_narrow(pre, post, weight, clamped, failed)
	var count := pre.size()
	var dt := duration / float(maxi(1, count - 1))
	var correction := PackedFloat32Array()
	var velocity := PackedFloat32Array()
	for index: int in count:
		correction.append(-pre[index] * weight[index])
	for index: int in range(1, count):
		velocity.append((correction[index] - correction[index - 1]) / dt)
	var max_velocity := 0.0
	var max_edge_velocity := 0.0
	var max_edge_acceleration := 0.0
	for index: int in velocity.size():
		var speed := absf(velocity[index])
		max_velocity = maxf(max_velocity, speed)
		var current := weight[index + 1]
		var previous := weight[index]
		if (current > 0.0 and current < 1.0) or (previous > 0.0 and previous < 1.0):
			max_edge_velocity = maxf(max_edge_velocity, speed)
			if index > 0:
				max_edge_acceleration = maxf(max_edge_acceleration, absf(velocity[index] - velocity[index - 1]) / dt)
	var seam_velocity := absf(correction[0] - correction[count - 1]) / dt
	var min_uncorrected := INF
	var min_uncorrected_phase := 0.0
	var uncorrected_samples := 0
	for index: int in count:
		if weight[index] > 0.0 or pre[index] > CONTACT_EPSILON_M:
			continue
		uncorrected_samples += 1
		if pre[index] < min_uncorrected:
			min_uncorrected = pre[index]
			min_uncorrected_phase = float(index) * phase_step
	summary["mode"] = "wide"
	summary["max_added_correction_velocity_m_s"] = max_velocity
	summary["max_added_correction_velocity_near_edges_m_s"] = max_edge_velocity
	summary["max_added_correction_velocity_at_seam_m_s"] = seam_velocity
	summary["max_added_correction_acceleration_near_edges_m_s2"] = max_edge_acceleration
	summary["uncorrected_contact_extrema"] = {
		"min_y_m": 0.0 if uncorrected_samples == 0 else min_uncorrected,
		"phase": min_uncorrected_phase,
		"samples": uncorrected_samples,
	}
	return summary


## Three-tap penetration-only envelope. The last probe sample duplicates the
## first pose, so the unique ring has count-1 entries; the duplicate endpoint
## reuses the first correction to keep the loop seam exactly continuous.
static func three_tap_corrections(pre: Dictionary, count: int) -> Dictionary:
	var unique_count := maxi(1, count - 1)
	var result := {"left": PackedFloat32Array(), "right": PackedFloat32Array()}
	for side: String in ["left", "right"]:
		var values: PackedFloat32Array = pre[side]
		var target := PackedFloat32Array()
		for index: int in unique_count:
			target.append(maxf(0.0, -values[index]))
		var corrections := PackedFloat32Array()
		for index: int in unique_count:
			var previous := target[(index - 1 + unique_count) % unique_count]
			var next := target[(index + 1) % unique_count]
			corrections.append((previous + target[index] + next) / 3.0)
		corrections.append(corrections[0])
		result[side] = corrections
	return result


static func summarize_three_tap(pre: PackedFloat32Array, post: PackedFloat32Array, correction: PackedFloat32Array, clamped: int, failed: int, phase_step: float, duration: float) -> Dictionary:
	var count := pre.size()
	var dt := duration / float(maxi(1, count - 1))
	var post_min := INF
	var active_pre_min := INF
	var active_post_min := INF
	var follow_sum := 0.0
	var follow_max := 0.0
	var active := 0
	var max_post_step := 0.0
	var max_correction_velocity := 0.0
	var max_correction_step := 0.0
	var swing_corrected := 0
	var swing_positive_lift := 0
	var swing_lift := 0.0
	var swing_lift_phase := 0.0
	var swing_post_max := -INF
	for index: int in count:
		var before := pre[index]
		var after := post[index]
		var shift := correction[index]
		post_min = minf(post_min, after)
		if shift > 0.0:
			active += 1
			active_pre_min = minf(active_pre_min, before)
			active_post_min = minf(active_post_min, after)
			var follow := (after - before) - shift
			follow_sum += follow
			follow_max = maxf(follow_max, absf(follow))
		if index > 0:
			max_post_step = maxf(max_post_step, absf(after - post[index - 1]))
			var step := absf(shift - correction[index - 1])
			max_correction_step = maxf(max_correction_step, step)
			max_correction_velocity = maxf(max_correction_velocity, step / dt)
		if before > CONTACT_EPSILON_M and shift > 0.0:
			swing_corrected += 1
			swing_post_max = maxf(swing_post_max, after)
			var lift := after - before
			if lift > 0.000001:
				swing_positive_lift += 1
			if lift > swing_lift:
				swing_lift = lift
				swing_lift_phase = float(index) * phase_step
	var last := count - 1
	if active == 0:
		active_pre_min = 0.0
		active_post_min = 0.0
	if swing_post_max == -INF:
		swing_post_max = 0.0
	var uncorrected_min := INF
	var uncorrected_phase := 0.0
	var uncorrected_samples := 0
	for index: int in count:
		if correction[index] > 0.0 or pre[index] > CONTACT_EPSILON_M:
			continue
		uncorrected_samples += 1
		if pre[index] < uncorrected_min:
			uncorrected_min = pre[index]
			uncorrected_phase = float(index) * phase_step
	return {
		"mode": "three_tap",
		"active_samples": active, "post_min_y_m": post_min,
		"active_pre_min_y_m": active_pre_min, "active_post_min_y_m": active_post_min,
		"follow_error_mean_m": follow_sum / maxf(1.0, float(active)), "follow_error_max_abs_m": follow_max,
		"clamped_samples": clamped, "failed_samples": failed,
		"seam": {"pre_delta_m": absf(pre[last] - pre[0]), "post_delta_m": absf(post[last] - post[0]), "correction_delta_m": absf(correction[last] - correction[0])},
		"seam_velocity_m_s": absf(correction[last] - correction[0]) / dt,
		"max_added_correction_velocity_m_s": max_correction_velocity,
		"max_added_correction_step_m": max_correction_step,
		"max_adjacent_post_step_m": max_post_step,
		"swing": {
			"corrected_samples": swing_corrected,
			"positive_lift_samples": swing_positive_lift,
			"max_lift_m": swing_lift,
			"max_lift_phase": swing_lift_phase,
			"max_post_y_m": swing_post_max,
		},
		"uncorrected_contact_extrema": {
			"min_y_m": 0.0 if uncorrected_samples == 0 else uncorrected_min,
			"phase": uncorrected_phase,
			"samples": uncorrected_samples,
		},
	}
