class_name ReflectionBudget
extends RefCounted
## GDScript port of reflection_budget.py (the reference and its tests live there).
## Unselected sources keep direct propagation; only the reflected field is budgeted.

const IMPORTANCE_RANGE_DB := 12.0
const OCCLUDED_PENALTY_DB := 6.0
const MIN_DISTANCE_M := 1.0
const IDLE := 0
const RISING := 1
const OUTGOING := 2
## Parity vector sizes; why they match the reference: both replay the same stream.
const TICKS := 1000
const MAX_SOURCES := 12
const DRAWS_PER_SOURCE := 4
## WHY one step above the budget: the option is exactly "one extra source while handing
## off", so no selector may be built with headroom for two.
const OVERLAP_HEADROOM := 1
## Budget per parity vector; the port replays each vector at the budget the reference uses.
const VECTOR_BUDGET := {"random": 2, "realistic": 1}
## Shared generator constants (the reference wraps modulo 2^64; see lcg).
const LCG_MULTIPLIER := 6364136223846793005
const LCG_INCREMENT := 1442695040888963407
const LCG_SEED := 0x2545F4914F6CDD1D

var budget: int
var margin_db: float
var hold_s: float
var fade_s: float
## WHY: see settle_s in reflection_budget.py (asynchronous native config refresh).
var settle_s: float
## WHY an integer and not a runtime flag: the peak paying count is all the backend observes,
## so binding the ceiling here makes budget + 1 the entire option and budget + 2 unreachable.
var enabled_ceiling: int
# id -> [weight, target, challenge_s, settle_s, state]
var _slots: Dictionary = {}


func _init(p_budget: int, p_margin_db := 3.0, p_hold_s := 0.5, p_fade_s := 0.25, p_settle_s := 0.0,
		p_enabled_ceiling := -1) -> void:
	enabled_ceiling = p_budget if p_enabled_ceiling < 0 else p_enabled_ceiling
	assert(p_budget >= 0 and p_margin_db >= 0.0 and p_hold_s >= 0.0 and p_fade_s > 0.0 and p_settle_s >= 0.0)
	assert(p_budget <= enabled_ceiling and enabled_ceiling <= p_budget + OVERLAP_HEADROOM)
	settle_s = p_settle_s
	budget = p_budget
	margin_db = p_margin_db
	hold_s = p_hold_s
	fade_s = p_fade_s


static func audibility_db(distance_m: float, level_db: float, importance: float, occluded: bool) -> float:
	var score := level_db - 20.0 * log(maxf(distance_m, MIN_DISTANCE_M)) / log(10.0)
	return score + IMPORTANCE_RANGE_DB * importance - (OCCLUDED_PENALTY_DB if occluded else 0.0)


## scores: id -> audibility dB. Returns id -> reflection weight in [0, 1].
## This method may not diverge from update_scores() in reflection_budget.py; the parity
## check in reflection_budget_test.gd compares both frame by frame.
func update(scores: Dictionary, dt: float) -> Dictionary:
	for gone in _slots.keys().filter(func(id): return not scores.has(id)):
		_slots.erase(gone)
	for id in scores:
		if not _slots.has(id):
			_slots[id] = [0.0, 0.0, 0.0, 0.0, IDLE]
	for slot: Array in _slots.values():
		if slot[1] == 0.0 and slot[4] == RISING:
			slot[4] = IDLE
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
	for slot: Array in _slots.values():
		if slot[1] > 0.0:
			slot[4] = RISING
		elif slot[0] > 0.0:
			slot[0] = maxf(0.0, slot[0] - step)
			slot[4] = OUTGOING
		elif slot[3] > 0.0:
			slot[4] = OUTGOING
		else:
			slot[4] = IDLE
	for id in _slots:
		var slot: Array = _slots[id]
		if slot[4] == OUTGOING:
			# WHY settle only after release: the backend needs those extra frames to drop
			# the released source's own reflection cost.
			slot[3] = maxf(0.0, slot[3] - dt) if slot[0] == 0.0 else settle_s
		elif slot[4] == RISING and _may_start(id):
			slot[0] = minf(1.0, slot[0] + step)


## WHY strict: fading and settling slots already spend the budget, so a zero-cost slot
## waits for one to clear. A raised ceiling lets a newcomer start over one released
## incumbent, but only while the paying count plus itself still fits the ceiling: that is
## what bounds the transient at budget + 1 and makes budget + 2 unreachable.
## WHY this exact shape: the reference keeps the same expressions; see _may_start there.
func _may_start(id) -> bool:
	var others := 0
	for other in _slots:
		if other == id:
			continue
		others += int(paying(_slots[other]))
	if others + 1 > enabled_ceiling:
		return false
	var room := others - (enabled_ceiling - budget) * (others - _selected(id))
	return room < budget


## Slots selected other than `excluded`: with overlap they hold the guaranteed reserve.
func _selected(excluded) -> int:
	var count := 0
	for id in _slots:
		count += int(id != excluded and _slots[id][1] > 0.0)
	return count


static func paying(slot: Array) -> bool:
	return slot[4] == RISING or slot[4] == OUTGOING


## Advances the shared generator; mirrors lcg() in the reference. WHY the mask is
## redundant: GDScript ints are 64-bit two's complement and already wrap like modulo 2^64.
static func lcg(state: int, count: int) -> Array:
	var current := state
	var drawn: Array = []
	for index in count:
		current = current * LCG_MULTIPLIER + LCG_INCREMENT
		drawn.append(current)
	return drawn


## One draw as a unit value; mirrors unit() in the reference.
static func unit(value: int) -> float:
	return float((value & 0x7fffffffffffffff) >> 11) / float(1 << 53)


## One randomised frame from the shared stream; mirrors random_scores() in the reference.
static func random_scores(state: int) -> Dictionary:
	var drawn: Array = lcg(state, MAX_SOURCES * DRAWS_PER_SOURCE + 1)
	var drawn_unit: Array = []
	for value: int in drawn:
		drawn_unit.append(unit(value))
	var scores := {}
	for index in int(drawn_unit[0] * (MAX_SOURCES + 1)):
		var base := 1 + index * DRAWS_PER_SOURCE
		var distance: float = 0.5 + drawn_unit[base] * 79.5
		var level: float = -20.0 + drawn_unit[base + 1] * 30.0
		scores[index] = audibility_db(distance, level, drawn_unit[base + 2], drawn_unit[base + 3] < 0.3)
	return scores


## Advances one tick of the randomised vector; mirrors reference_rows() in the reference.
func random_frame(state: int) -> Dictionary:
	return update(random_scores(state), 1.0 / 60.0)
