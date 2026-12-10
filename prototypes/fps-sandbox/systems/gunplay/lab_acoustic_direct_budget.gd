class_name LabAcousticDirectBudget
extends RefCounted
## Shared by direct voices in one viewport. Reserve a complete sample
## before tracing so a partial character-skip sequence never changes gain.

const META := &"lab_acoustic_direct_budget"
const MAX_RAYS_PER_TICK := 96
var _tick := -1
var _used := 0
var rays_total := 0
var max_rays_per_tick := 0
var deferred_samples := 0


static func existing(viewport: Viewport) -> LabAcousticDirectBudget:
	return viewport.get_meta(META) as LabAcousticDirectBudget if viewport.has_meta(META) else null


static func acquire(viewport: Viewport) -> LabAcousticDirectBudget:
	var budget := existing(viewport)
	if budget == null:
		budget = LabAcousticDirectBudget.new()
		viewport.set_meta(META, budget)
	return budget


func reserve(count: int) -> bool:
	var tick := Engine.get_physics_frames()
	if tick != _tick:
		_tick = tick
		_used = 0
	if _used + count > MAX_RAYS_PER_TICK:
		deferred_samples += 1
		return false
	_used += count
	return true


func finish(reserved: int, actual: int) -> void:
	_used -= reserved - actual
	rays_total += actual
	max_rays_per_tick = maxi(max_rays_per_tick, _used)
