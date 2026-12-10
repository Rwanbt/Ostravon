class_name LabAcousticRayCache
extends RefCounted
## Exact memoization of ray hits and misses within one physics snapshot.
## No cross-tick reuse: even an unregistered moving collider can invalidate
## a previously clear ray. Never quantize positions or omit exclusions.

const MAX_ENTRIES := 118
var enabled := true
var hits := 0
var queries := 0
var ray_usec := 0
var _tick := -1
var _space: PhysicsDirectSpaceState3D
var _entries: Dictionary = {}
var _query := PhysicsRayQueryParameters3D.new()


func cast(space: PhysicsDirectSpaceState3D, start: Vector3, finish: Vector3,
		excluded: Array[RID]) -> Dictionary:
	var tick := Engine.get_physics_frames()
	if tick != _tick or space != _space:
		clear()
		_tick = tick
		_space = space
	# All indirect callers have identical collision flags. Preserve exact
	# RID order too; differing orders may miss a reuse but never alias rays.
	if enabled:
		var key := [start, finish, excluded]
		if _entries.has(key):
			hits += 1
			return _entries[key]
	_query.from = start
	_query.to = finish
	_query.exclude = excluded
	_query.collision_mask = 1
	_query.collide_with_areas = false
	_query.collide_with_bodies = true
	_query.hit_from_inside = true
	var started := Time.get_ticks_usec()
	var result := space.intersect_ray(_query)
	ray_usec += Time.get_ticks_usec() - started
	queries += 1
	if enabled and _entries.size() < MAX_ENTRIES:
		_entries[[start, finish, excluded.duplicate()]] = result
	return result


func clear() -> void:
	_entries.clear()
	_space = null
	_tick = -1


func size() -> int:
	return _entries.size()
