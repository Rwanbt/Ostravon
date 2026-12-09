class_name ReflectionBudget
extends RefCounted
## GDScript port of reflection_budget.py (the reference and its tests live there).
## Unselected sources keep direct propagation; only the reflected field is budgeted.

const IMPORTANCE_RANGE_DB := 12.0
const OCCLUDED_PENALTY_DB := 6.0
const MIN_DISTANCE_M := 1.0

var budget: int
var margin_db: float
var hold_s: float
var fade_s: float
## WHY: see settle_s in reflection_budget.py (asynchronous native config refresh).
var settle_s: float
# id -> [weight, target, challenge_s, settle_s]
var _slots: Dictionary = {}


func _init(p_budget: int, p_margin_db := 3.0, p_hold_s := 0.5, p_fade_s := 0.25, p_settle_s := 0.0) -> void:
	assert(p_budget >= 0 and p_margin_db >= 0.0 and p_hold_s >= 0.0 and p_fade_s > 0.0 and p_settle_s >= 0.0)
	settle_s = p_settle_s
	budget = p_budget
	margin_db = p_margin_db
	hold_s = p_hold_s
	fade_s = p_fade_s


static func audibility_db(distance_m: float, level_db: float, importance: float, occluded: bool) -> float:
	var score := level_db - 20.0 * log(maxf(distance_m, MIN_DISTANCE_M)) / log(10.0)
	return score + IMPORTANCE_RANGE_DB * importance - (OCCLUDED_PENALTY_DB if occluded else 0.0)


## scores: id -> audibility dB. Returns id -> reflection weight in [0, 1].
func update(scores: Dictionary, dt: float) -> Dictionary:
	for gone in _slots.keys().filter(func(id): return not scores.has(id)):
		_slots.erase(gone)
	for id in scores:
		if not _slots.has(id):
			_slots[id] = [0.0, 0.0, 0.0, 0.0]
	_retarget(scores, dt)
	_advance(dt)
	var weights := {}
	for id in scores:
		weights[id] = _slots[id][0]
	return weights


func _rank_less(scores: Dictionary, a, b) -> bool:
	return scores[a] > scores[b] or (scores[a] == scores[b] and a < b)


func _retarget(scores: Dictionary, dt: float) -> void:
	var rank: Array = scores.keys()
	rank.sort_custom(func(a, b): return _rank_less(scores, a, b))
	var incumbents: Array = rank.filter(func(id): return _slots[id][1] > 0.0)
	var challengers: Array = rank.filter(func(id): return _slots[id][1] == 0.0)
	while incumbents.size() > budget:
		_slots[incumbents.pop_back()][1] = 0.0
	for challenger in challengers:
		var slot: Array = _slots[challenger]
		if incumbents.size() < budget:
			slot[1] = 1.0
			slot[2] = 0.0
			incumbents.append(challenger)
			continue
		if incumbents.is_empty():
			continue
		var weakest = incumbents[0]
		for id in incumbents:
			if scores[id] < scores[weakest] or (scores[id] == scores[weakest] and id > weakest):
				weakest = id
		if scores[challenger] < scores[weakest] + margin_db:
			slot[2] = 0.0
			continue
		slot[2] += dt
		if slot[2] >= hold_s:
			_slots[weakest][1] = 0.0
			incumbents.erase(weakest)
			slot[1] = 1.0
			slot[2] = 0.0
			incumbents.append(challenger)


func _advance(dt: float) -> void:
	var step := dt / fade_s
	var fading_out := 0
	var rising := 0
	for slot: Array in _slots.values():
		if slot[1] == 0.0:
			if slot[0] > 0.0:
				slot[0] = maxf(0.0, slot[0] - step)
				slot[3] = settle_s
			else:
				slot[3] = maxf(0.0, slot[3] - dt)
			fading_out += int(slot[0] > 0.0 or slot[3] > 0.0)
		elif slot[0] > 0.0:
			rising += 1
	# WHY strict budget: a fade-in waits for a fully faded-out slot, so at most
	# `budget` sources ever carry a non-zero reflection cost.
	for slot: Array in _slots.values():
		if slot[1] > 0.0:
			if slot[0] == 0.0:
				if fading_out + rising >= budget:
					continue
				rising += 1
			slot[0] = minf(1.0, slot[0] + step)
