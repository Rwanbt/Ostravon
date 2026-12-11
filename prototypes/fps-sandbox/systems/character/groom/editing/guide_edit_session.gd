extends RefCounted
## A stroke owns its before/after deltas, not full document snapshots.
## Preview updates are transactional, and undo does not regenerate the style.
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Guide = preload("res://systems/character/groom/curves/guide_curve.gd")
const MAX_HISTORY: int = 16
var document: Set
var _before: Dictionary = {}
var _before_profiles: Dictionary = {}
var _before_groups: Variant = null
var _before_accessories: Variant = null
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _active: bool = false

func bind(source: Set) -> void:
	document = source
	_before.clear()
	_before_profiles.clear()
	_before_groups = null
	_before_accessories = null
	_undo.clear()
	_redo.clear()
	_active = false

func begin() -> bool:
	if document == null or _active:
		return false
	_before = {}
	_before_profiles = {}
	_before_groups = null
	_before_accessories = null
	_active = true
	return true

func update_groups(groups: Dictionary) -> bool:
	return update({}, {}, groups)

func update_accessories(accessories: Dictionary) -> bool:
	return update({}, {}, null, accessories)

func update(changes: Dictionary, profiles: Dictionary = {}, groups: Variant = null, accessories: Variant = null) -> bool:
	if not _active:
		return false
	var touched: Dictionary = {}
	for id: Variant in changes:
		if not id is int or document.points(id).is_empty():
			return false
		if not changes[id] is PackedVector3Array or not Set.valid_curve(id, changes[id]):
			return false
		touched[id] = true
	for id: Variant in profiles:
		if not id is int or document.points(id).is_empty() or not Set.valid_profile(profiles[id]):
			return false
		touched[id] = true
	var before: Dictionary = {}
	var before_profiles: Dictionary = {}
	for id: int in touched:
		if not _before.has(id):
			before[id] = document.points(id)
			before_profiles[id] = document.profile_for(id)
	var previous_groups: Variant = document.groups() if groups!=null and _before_groups==null else null
	var previous_accessories: Variant = document.accessories() if accessories!=null and _before_accessories==null else null
	if not document.replace_batch(changes, profiles, groups, accessories):
		return false
	if previous_groups!=null:
		_before_groups = previous_groups
	if previous_accessories!=null:
		_before_accessories = previous_accessories
	_before.merge(before)
	_before_profiles.merge(before_profiles)
	return true

func commit() -> bool:
	if not _active:
		return false
	var before: Dictionary = {}
	var after: Dictionary = {}
	var before_profiles: Dictionary = {}
	var after_profiles: Dictionary = {}
	var before_groups: Variant = _before_groups
	var after_groups: Variant = document.groups() if before_groups!=null else null
	if before_groups==after_groups:
		before_groups = null
		after_groups = null
	var before_accessories: Variant = _before_accessories
	var after_accessories: Variant = document.accessories() if before_accessories!=null else null
	if before_accessories==after_accessories:
		before_accessories = null
		after_accessories = null
	for id: int in _before:
		var current: PackedVector3Array = document.points(id)
		var profile: int = document.profile_for(id)
		if current != _before[id] or profile != _before_profiles[id]:
			before[id] = _before[id]
			after[id] = current
			before_profiles[id] = _before_profiles[id]
			after_profiles[id] = profile
	_active = false
	_before = {}
	_before_profiles = {}
	_before_groups = null
	_before_accessories = null
	if not before.is_empty() or before_groups!=null or before_accessories!=null:
		_undo.append({"before":before, "after":after, "before_profiles":before_profiles, "after_profiles":after_profiles,"before_groups":before_groups,"after_groups":after_groups,"before_accessories":before_accessories,"after_accessories":after_accessories})
		if _undo.size() > MAX_HISTORY:
			_undo.pop_front()
		_redo.clear()
	return true

func cancel() -> bool:
	if not _active:
		return false
	if not document.replace_batch(_before, _before_profiles,_before_groups,_before_accessories):
		return false
	_active = false
	_before = {}
	_before_profiles = {}
	_before_groups = null
	_before_accessories = null
	return true

func undo() -> bool:
	if _active or _undo.is_empty():
		return false
	var edit: Dictionary = _undo.back()
	if not document.replace_batch(edit.before, edit.before_profiles,edit.before_groups,edit.before_accessories):
		return false
	_undo.pop_back()
	_redo.append(edit)
	return true

func redo() -> bool:
	if _active or _redo.is_empty():
		return false
	var edit: Dictionary = _redo.back()
	if not document.replace_batch(edit.after, edit.after_profiles,edit.after_groups,edit.after_accessories):
		return false
	_redo.pop_back()
	_undo.append(edit)
	return true

static func comb(source: PackedVector3Array, direction: Vector3, strength: float, start_fraction: float = 0.0) -> PackedVector3Array:
	var guide := Guide.new()
	if not guide.initialize(source) or not guide.comb(direction, strength, start_fraction):
		return PackedVector3Array()
	return guide.points

## Cut follows the existing polyline exactly. Preserve the first segment (root
## direction) and at least 3 segments by splitting existing straight edges.
## Growth extrapolates the tip tangent, not a rescaling of the existing style.
static func resize_length(source: PackedVector3Array, target: float) -> PackedVector3Array:
	var guide := Guide.new()
	if not guide.initialize(source) or not is_finite(target) or target < Set.MIN_LENGTH or target > Set.MAX_LENGTH:
		return PackedVector3Array()
	var old: float = guide.arc_length()
	if absf(target-old) < 0.0000001:
		return source.duplicate()
	var result := PackedVector3Array([source[0]])
	if target < old:
		var remaining: float = target
		for i: int in guide.lengths.size():
			var edge: float = guide.lengths[i]
			if remaining >= edge:
				result.append(source[i+1])
				remaining -= edge
				if remaining < 0.000001:
					break
			else:
				if remaining >= 0.000001:
					result.append(source[i].lerp(source[i+1],remaining/edge))
				break
		while result.size() < 4:
			var longest: int = 0
			for i: int in range(1,result.size()-1):
				if result[i].distance_squared_to(result[i+1]) > result[longest].distance_squared_to(result[longest+1]):
					longest = i
			result.insert(longest+1,result[longest].lerp(result[longest+1],0.5))
	else:
		result = source.duplicate()
		var direction: Vector3 = (source[-1]-source[-2]).normalized()
		var extra: float = target-old
		# Use free samples first, then extend the last straight edge if full.
		var slots: int = Set.MAX_POINTS-result.size()
		if slots == 0:
			result[-1] += direction*extra
		else:
			var count: int = clampi(ceili(extra/maxf(guide.lengths[-1],0.001)),1,slots)
			for i: int in count:
				result.append(result[-1]+direction*(extra/count))
	return result if Set.valid_curve(0,result) else PackedVector3Array()

## Rotate the overall flow while retaining the original local curl directions.
## A gradual rotation envelope prevents a discontinuous splice at the root.
static func sweep(source: PackedVector3Array, direction: Vector3, strength: float, start_fraction: float = 0.0) -> PackedVector3Array:
	var guide := Guide.new()
	if not guide.initialize(source) or not direction.is_finite() or direction.length_squared()<0.000001 or not is_finite(strength) or strength<0.0 or strength>1.0 or not is_finite(start_fraction) or start_fraction<0.0 or start_fraction>1.0:
		return PackedVector3Array()
	if strength==0.0 or start_fraction==1.0:
		return source.duplicate()
	var flow: Vector3 = (source[-1]-source[1]).normalized()
	if flow.length_squared()<0.5:
		flow = (source[2]-source[1]).normalized()
	var goal: Vector3 = direction.normalized()
	var rotation_axis: Vector3 = flow.cross(goal)
	if rotation_axis.length_squared()<0.00000001:
		rotation_axis = flow.cross(Vector3.RIGHT if absf(flow.x)<0.8 else Vector3.UP)
	rotation_axis = rotation_axis.normalized()
	var total_angle: float = flow.angle_to(goal)*strength
	var result := PackedVector3Array([source[0],source[1]])
	var rotation: float = 0.0
	for i: int in range(2,source.size()):
		var fraction: float = float(i)/float(source.size()-1)
		var desired: float = total_angle*smoothstep(start_fraction,minf(start_fraction+0.4,1.0),fraction)
		rotation = move_toward(rotation,desired,deg_to_rad(15.0))
		var tangent: Vector3 = (source[i]-source[i-1]).normalized().rotated(rotation_axis,rotation)
		result.append(result[-1]+tangent*guide.lengths[i-1])
	return result

## Grab a control point with a fixed root and first edge. FABRIK iterations
## approach a reachable target; the tail rotates rigidly with the grabbed
## tangent. Per-joint bend limits are relative to the authored curvature.
static func grab(source: PackedVector3Array, handle: int, target: Vector3, strength: float) -> PackedVector3Array:
	var guide := Guide.new()
	if not guide.initialize(source) or handle<2 or handle>=source.size() or not target.is_finite() or not is_finite(strength) or strength<0.0 or strength>1.0:
		return PackedVector3Array()
	if strength==0.0:
		return source.duplicate()
	var root: Vector3 = source[1]
	var reach: float = 0.0
	for i: int in range(1,handle):
		reach += guide.lengths[i]
	var desired: Vector3 = source[handle].lerp(target,strength)
	if desired.distance_to(root)>reach:
		desired = root+(desired-root).normalized()*reach
	var result: PackedVector3Array = source.duplicate()
	for pass_index: int in 24:
		result[handle] = desired
		for i: int in range(handle-1,0,-1):
			var tangent: Vector3 = (result[i]-result[i+1]).normalized()
			if tangent.length_squared()<0.5:
				tangent = (source[i]-source[i+1]).normalized()
			result[i] = result[i+1]+tangent*guide.lengths[i]
		result[1] = root
		var previous: Vector3 = (source[1]-source[0]).normalized()
		for i: int in range(2,handle+1):
			var tangent: Vector3 = (result[i]-result[i-1]).normalized()
			var original: Vector3 = (source[i]-source[i-1]).normalized()
			if tangent.length_squared()<0.5:
				tangent = original
			var old_angle: float = original.angle_to((source[i-1]-source[i-2]).normalized())
			var limit: float = minf(deg_to_rad(120.0),maxf(deg_to_rad(55.0),old_angle+deg_to_rad(10.0)))
			tangent = Guide.turn_toward(previous,tangent,limit)
			result[i] = result[i-1]+tangent*guide.lengths[i-1]
			previous = tangent
		if result[handle].distance_to(desired)<0.0001:
			break
	var before: Vector3 = (source[handle]-source[handle-1]).normalized()
	var after: Vector3 = (result[handle]-result[handle-1]).normalized()
	var rotation := Quaternion(before,after)
	for i: int in range(handle+1,source.size()):
		result[i] = result[handle]+rotation*(source[i]-source[handle])
	return result
