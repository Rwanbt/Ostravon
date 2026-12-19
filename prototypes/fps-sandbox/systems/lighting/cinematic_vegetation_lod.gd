extends RefCounted
## Laboratory-only shared mesh LOD. Transforms, instance colors, materials
## and nodes remain in place. Never promotes beyond the original budget.
const ENTER_FINE:=32.0
const EXIT_FINE:=44.0
const INTERVAL:=0.20
const SWITCH_BUDGET:=16
var _entries:Array[Dictionary]=[]
var _elapsed:=0.0
var _reference_triangles:=0
var _active_triangles:=0
var _switches:=0
var _enabled:=true

static func triangles(mesh:ArrayMesh)->int:
	var total:=0
	for surface in mesh.get_surface_count():
		var indices:=mesh.surface_get_array_index_len(surface)
		total+=(indices if indices>0 else mesh.surface_get_array_len(surface))/3
	return total

static func distance_squared(bounds:AABB,p:Vector3)->float:
	return p.distance_squared_to(p.clamp(bounds.position,bounds.end))

static func wants_reduced(current:bool,distance_sq:float)->bool:
	return distance_sq>ENTER_FINE*ENTER_FINE if current else distance_sq>EXIT_FINE*EXIT_FINE

func attach(details:Node3D)->bool:
	if not is_instance_valid(details) or not _entries.is_empty(): return false
	_reference_triangles=0
	_enabled=true
	_elapsed=0.0
	for node in details.get_children():
		if not node is MultiMeshInstance3D or not String(node.name).begins_with("Grass_") or node.multimesh==null: continue
		var mm:MultiMesh=node.multimesh
		var fine:=mm.mesh as ArrayMesh
		if fine==null: continue
		var cost:=triangles(fine)*mm.instance_count
		_reference_triangles+=cost
		if not node.has_meta("lod_reduced"): continue
		var reduced:=node.get_meta("lod_reduced") as ArrayMesh
		var bounds:AABB=node.get_meta("lod_bounds")
		if reduced==null: continue
		var low_cost:=triangles(reduced)*mm.instance_count
		if low_cost>=cost or not bounds.is_finite(): continue
		_entries.append({"node":node,"fine":fine,"reduced":reduced,"bounds":bounds,"low":false,"saving":cost-low_cost})
	_active_triangles=_reference_triangles
	return not _entries.is_empty()

func update(camera:Vector3,limit:int=SWITCH_BUDGET)->int:
	if not _enabled or not camera.is_finite() or limit<=0: return 0
	var promotions:Array[Dictionary]=[]
	var reductions:Array[Dictionary]=[]
	for entry in _entries:
		var node:MultiMeshInstance3D=entry.node
		if not is_instance_valid(node): continue
		var dist:=distance_squared(node.global_transform*entry.bounds,camera)
		var next:=wants_reduced(entry.low,dist)
		if next==entry.low: continue
		var candidate:Dictionary={"entry":entry,"distance":dist}
		if next: reductions.append(candidate)
		else: promotions.append(candidate)
	# Promote nearby detail first; then discard farthest detail. Stable ties
	# inherit the source batch order. No allocations or uploads of instances.
	promotions.sort_custom(func(a:Dictionary,b:Dictionary)->bool: return a.distance<b.distance)
	reductions.sort_custom(func(a:Dictionary,b:Dictionary)->bool: return a.distance>b.distance)
	var changed:=0
	for candidate in promotions+reductions:
		if changed>=limit: break
		var entry:Dictionary=candidate.entry
		_set_reduced(entry,not entry.low)
		changed+=1
	_switches+=changed
	return changed

func _set_reduced(entry:Dictionary,low:bool)->void:
	var node:MultiMeshInstance3D=entry.node
	if not is_instance_valid(node) or entry.low==low: return
	# Setting the mesh alone preserves the MultiMesh instance buffer.
	node.multimesh.mesh=entry.reduced if low else entry.fine
	entry.low=low
	_active_triangles+=-int(entry.saving) if low else int(entry.saving)

func tick(delta:float,camera:Vector3)->int:
	if not is_finite(delta) or delta<=0.0: return 0
	_elapsed+=delta
	if _elapsed<INTERVAL: return 0
	_elapsed=fposmod(_elapsed,INTERVAL)
	return update(camera)

func set_enabled(value:bool)->void:
	_enabled=value
	_elapsed=0.0
	if not value:
		for entry in _entries: _set_reduced(entry,false)

func state()->Dictionary:
	var low:=0
	for entry in _entries: low+=int(entry.low)
	return {"eligible_batches":_entries.size(),"reduced_batches":low,"reference_triangles":_reference_triangles,"active_triangles":_active_triangles,"switches":_switches,"enabled":_enabled}

func restore()->void:
	set_enabled(false)
	_entries.clear()
	_reference_triangles=0
	_active_triangles=0
	_switches=0
