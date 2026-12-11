extends RefCounted
## Pure authoring adapters; no scene or UI ownership.
const Braid = preload("res://systems/character/groom/editing/guide_braid.gd")
const BundleBraid = preload("res://systems/character/groom/editing/guide_bundle_braid.gd")
const Gather = preload("res://systems/character/groom/editing/guide_gather.gd")

static func braid(data: Dictionary, ids: Array[int], turns: int, radius: float) -> Dictionary:
	if ids.size()!=3:
		return {}
	var sources: Array = []
	var frames: Array = []
	for id: int in ids:
		sources.append(data.sources[id])
		frames.append(data.frames[id])
	var result: Dictionary = Braid.braid(sources,frames,Vector3.ZERO,turns,radius)
	if result.is_empty():
		return {}
	var changes: Dictionary = {}
	for i: int in ids.size():
		changes[ids[i]] = result.curves[i]
	return {"changes":changes,"crossings":result.crossings.size()}

static func attachment_handles(data: Dictionary, ids: Array[int], fraction: float) -> Dictionary:
	var handles: Dictionary = {}
	for id: int in ids:
		var index: int = Gather.handle_index(data.sources[id],fraction)
		if index<2:
			return {}
		handles[id] = index
	return handles

static func bundle_braid(data: Dictionary, sections: Array, turns: int, radius: float) -> Dictionary:
	return BundleBraid.braid(data,sections,turns,radius)
