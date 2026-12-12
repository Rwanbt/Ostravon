extends RefCounted
## Render-only subset of the final expanded centerlines. IDs, widths, pins and
## parent assignments are preserved. No density compensation or authored edits.
const MAX_STRANDS: int = preload("res://systems/character/groom/data/scalp_preview_limits.gd").MAX_ROOTS
const MAX_PARENTS: int = 768
const REFERENCE: int = 0
const NEAR: int = 1
const MID: int = 2
const CARDS: int = 3
const HYBRID: int = 4
const LAYERED: int = 5
const LAYERED_ADAPTIVE: int = 6
const LAYERED_COVERAGE: int = 7
const LAYERED_UPPER: int = 8
const LAYERED_DRAPE: int = 9
const LAYERED_FRONTAL_LENGTH: int = 10
const GPU_RIBBON: int = 11 # Studio renderer selection; not a thinning LOD.
const GPU_RIBBON_MID: int = 12
const GPU_RIBBON_FAR: int = 13
const GPU_RIBBON_COILS: int = 14
const GPU_RIBBON_COMPACT_COILS: int = 15

static func is_gpu(level: int) -> bool:
	return level>=GPU_RIBBON and level<=GPU_RIBBON_COMPACT_COILS

static func gpu_density_level(level: int) -> int:
	return level-GPU_RIBBON if level in [GPU_RIBBON_MID,GPU_RIBBON_FAR] else 0


static func valid_level(level: int) -> bool:
	return level >= REFERENCE and level <= LAYERED_FRONTAL_LENGTH


static func is_layered(level: int) -> bool:
	return level in [LAYERED,LAYERED_ADAPTIVE,LAYERED_COVERAGE,LAYERED_UPPER,LAYERED_DRAPE,LAYERED_FRONTAL_LENGTH]


static func select(strands: Dictionary, level: int, max_samples: int) -> Dictionary:
	if level < NEAR or level > MID or max_samples < 4 or max_samples > 64:
		return {}
	var curves: Variant = strands.get("curves")
	var parents: Variant = strands.get("parents")
	var pins: Variant = strands.get("pin_fractions")
	var widths: Variant = strands.get("width_scales")
	if not curves is Dictionary or not parents is Dictionary or not pins is Dictionary or not widths is Dictionary:
		return {}
	if curves.is_empty() or curves.size() > MAX_STRANDS or parents.size() != curves.size() or pins.size() > curves.size() or widths.size() > curves.size():
		return {}
	var ids: Array[int] = []
	for id: Variant in curves:
		if not id is int or id < 0 or id >= MAX_STRANDS or not curves[id] is PackedVector3Array:
			return {}
		var parent: Variant = parents.get(id)
		if not parent is int or parent < 0 or parent >= MAX_PARENTS:
			return {}
		ids.append(id)
	ids.sort()
	var mandatory: Dictionary = _mandatory(ids, parents, pins, curves)
	if mandatory.is_empty():
		return {}
	var divisor: int = 2 if level == NEAR else 4
	var budget: int = ceili(float(ids.size()) / divisor)
	if mandatory.size() > budget:
		return {}
	var chosen: Dictionary = mandatory.duplicate()
	for id: int in ids:
		if chosen.size() >= budget:
			break
		chosen[id] = true
	var selected: Dictionary[int, PackedVector3Array] = {}
	var selected_pins: Dictionary = {}
	var selected_widths: Dictionary = {}
	var selected_parents: Dictionary = {}
	for id: int in ids:
		if not chosen.has(id):
			continue
		selected[id] = curves[id]
		selected_parents[id] = parents[id]
		if pins.has(id):
			selected_pins[id] = pins[id]
		if widths.has(id):
			selected_widths[id] = widths[id]
	return {"curves": selected, "pin_fractions": selected_pins, "width_scales": selected_widths,
		"parents": selected_parents, "source_fibers": ids.size(), "budget": budget,
		"mandatory": mandatory.size(), "max_samples": mini(max_samples, 14 if level == NEAR else 10)}


static func _mandatory(ids: Array[int], parents: Dictionary, pins: Dictionary, curves: Dictionary) -> Dictionary:
	var chosen: Dictionary = {}
	var represented: Dictionary = {}
	for id: Variant in pins:
		if not id is int or not curves.has(id) or not pins[id] is Array:
			return {}
		if not pins[id].is_empty():
			chosen[id] = true
			represented[parents[id]] = true
	# Early IDs are the sampler's spatially distributed progressive prefix.
	# Ensure sparse/attached parents remain represented even outside that prefix.
	for id: int in ids:
		var parent: int = parents[id]
		if not represented.has(parent):
			chosen[id] = true
			represented[parent] = true
	return chosen
