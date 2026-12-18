extends RefCounted
## Review-only candidate: remove distant small-grass casters, never visible meshes.
## Conservative batch bounds and a low-sun guard preserve nearby contact shadows.
const RESTORE_DISTANCE:=55.0
const REDUCE_DISTANCE:=65.0
const MIN_SUN_Y:=0.34
const INTERVAL:=0.20
var _entries:Array[Dictionary]=[]
var _enabled:=false
var _elapsed:=0.0

static func wants_reduced(current:bool,bounds:AABB,camera:Vector3,sun:Vector3)->bool:
	if not camera.is_finite() or not sun.is_finite() or sun.y<MIN_SUN_Y: return false
	var point:=Vector2(camera.x,camera.z)
	var minimum:=Vector2(bounds.position.x,bounds.position.z)
	var maximum:=Vector2(bounds.end.x,bounds.end.z)
	var distance:=point.distance_to(point.clamp(minimum,maximum))
	# Expand by the full height variation of the batch and the wind margin.
	# Terrain beyond the batch may still receive a distant shadow; this is a
	# visual approximation, not an exact receiver visibility calculation.
	var reach:float=(bounds.size.y+0.5)*Vector2(sun.x,sun.z).length()/sun.y
	return distance> (RESTORE_DISTANCE if current else REDUCE_DISTANCE)+reach

func attach(details:Node3D)->bool:
	if not is_instance_valid(details) or not _entries.is_empty(): return false
	for node in details.get_children():
		if not node is MultiMeshInstance3D or not node.has_meta("grass_shadow_bounds") or node.multimesh==null: continue
		if node.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_ON and node.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED: continue
		var bounds:AABB=node.get_meta("grass_shadow_bounds")
		if not bounds.is_finite() or not bounds.has_volume(): continue
		_entries.append({"node":node,"bounds":bounds,"original":node.cast_shadow,"reduced":false})
	return not _entries.is_empty()

func update(camera:Vector3,sun:Vector3)->int:
	if not _enabled or not camera.is_finite() or not sun.is_finite(): return 0
	var changed:=0
	for entry in _entries:
		var node:MultiMeshInstance3D=entry.node
		if not is_instance_valid(node): continue
		var reduced:=wants_reduced(entry.reduced,node.global_transform*entry.bounds,camera,sun)
		if reduced==entry.reduced: continue
		_set_reduced(entry,reduced)
		changed+=1
	return changed

func _set_reduced(entry:Dictionary,reduced:bool)->void:
	var node:MultiMeshInstance3D=entry.node
	if not is_instance_valid(node) or entry.reduced==reduced: return
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if reduced else entry.original
	entry.reduced=reduced

func tick(delta:float,camera:Vector3,sun:Vector3)->int:
	if not _enabled or not is_finite(delta) or delta<=0.0: return 0
	_elapsed+=delta
	# Restore shadows immediately at low sun, rather than wait for cadence.
	if _elapsed<INTERVAL and sun.y>=MIN_SUN_Y: return 0
	_elapsed=fposmod(_elapsed,INTERVAL)
	return update(camera,sun)

func set_enabled(value:bool)->void:
	_enabled=value
	_elapsed=0.0
	if not value:
		for entry in _entries: _set_reduced(entry,false)

func state()->Dictionary:
	var count:=0
	for entry in _entries: count+=int(entry.reduced)
	return {"enabled":_enabled,"eligible_batches":_entries.size(),"reduced_batches":count}

func restore()->void:
	set_enabled(false)
	_entries.clear()
