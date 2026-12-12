extends RefCounted
## Opt-in bounded avatar LOD. CPU selection/packing on one worker, uploads
## on the caller's main thread (at most one level per poll). Near remains
## authoritative and visible until both candidates are ready. No authoring,
## attachment/physics, optical-volume or external asset loading contract.
const SharedPool = preload("res://systems/character/groom/rendering/avatar_shared_ribbon_pool.gd")
const PackageStore = preload("res://systems/character/groom/rendering/avatar_lod_package_store.gd")
const Ribbon = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_preview.gd")
const Lod = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_lod.gd")
const MAX_FIBERS: int = 6144
const MAX_EXTRA_BYTES: int = 16*1024*1024
var _thread: Thread
var _mutex := Mutex.new()
var _cancelled: bool = false
var _pending: Array = []
var _entries: Dictionary = {}
var _near: Node3D
var _parent: Node3D
var _bounds: AABB
var _material: ShaderMaterial
var _active: int = Lod.NEAR
var _state: String = "idle"
var _source_count: int = 0
var _share_geometry: bool = false
var _package_hit: bool = false
var _package_saved: bool = false
var _pool_hits: int = 0
var _pool_shared: int = 0
var _worker_ms: float = 0.0
var _upload_ms: float = 0.0
var _extra_bytes: int = 0
var _switches: int = 0
var _projected_px: float = -1.0

func begin(near: Node3D, source: Dictionary, bounds: AABB, material: ShaderMaterial, share_geometry: bool = false, package_path: String = "") -> bool:
	clear()
	if not is_instance_valid(near) or not near.is_inside_tree() or not near.get_parent() is Node3D or material==null or not bounds.position.is_finite() or not bounds.size.is_finite() or bounds.size.length_squared()<=0.0:
		return false
	if not source.get("curves") is Dictionary or source.curves.is_empty() or source.curves.size()>MAX_FIBERS or not source.get("pin_fractions") is Dictionary or not source.pin_fractions.is_empty():
		return false
	_near = near
	_parent = near.get_parent()
	_bounds = bounds
	_material = material
	_share_geometry = share_geometry
	_source_count = source.curves.size()
	# Only independent value data crosses the worker boundary. Packed arrays
	# use copy-on-write; neither the worker nor the caller mutates this snapshot.
	var snapshot: Dictionary = {}
	for key: String in ["curves","width_scales","parents","pin_fractions","radius","visual_scale"]:
		if not source.has(key):
			clear()
			return false
		snapshot[key] = source[key]
	snapshot = snapshot.duplicate(true)
	_thread = Thread.new()
	_state = "packing"
	if _thread.start(_prepare.bind(snapshot,ProjectSettings.globalize_path(package_path) if not package_path.is_empty() else ""))!=OK:
		_thread = null
		_state = "failed"
		return false
	return true

func _is_cancelled() -> bool:
	_mutex.lock()
	var result: bool = _cancelled
	_mutex.unlock()
	return result

func _prepare(source: Dictionary, package_path: String) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	var rows: Array = []
	var bytes: int = 0
	var cached: Dictionary = PackageStore.load_slot(package_path,source) if not package_path.is_empty() else {}
	var selections: Dictionary = {}
	for level: int in [Lod.MID,Lod.FAR]:
		if _is_cancelled():
			return {}
		var selection: Dictionary = cached[level] if cached.has(level) else Lod.select(source,level)
		if selection.is_empty() or selection.pinned_fibers!=0:
			return {}
		var packed: Dictionary = Ribbon.pack(selection.curves,selection.width_scales,source.radius,source.visual_scale,0.5,selection.pin_fractions)
		if packed.is_empty():
			return {}
		bytes += packed.texture_bytes+packed.instance_bytes
		if bytes>MAX_EXTRA_BYTES:
			return {}
		selections[level] = selection
		rows.append({"level":level,"packed":packed})
	var saved: bool = false
	if cached.is_empty() and not package_path.is_empty() and not _is_cancelled():
		saved = PackageStore.save_slot(package_path,source,selections[Lod.MID],selections[Lod.FAR])
	return {"rows":rows,"bytes":bytes,"package_hit":not cached.is_empty(),"package_saved":saved,"worker_ms":(Time.get_ticks_usec()-started)/1000.0}

## Nonblocking while the worker is alive. GPU upload is still synchronous,
## bounded to one candidate per call. Call only once per rendered frame.
func poll() -> void:
	if _state not in ["packing","uploading"]:
		return
	if not _valid_nodes():
		clear()
		_state = "failed"
		return
	if _thread!=null:
		if _thread.is_alive():
			return
		var result: Variant = _thread.wait_to_finish()
		_thread = null
		if not result is Dictionary or result.is_empty():
			_state = "failed"
			return
		_pending = result.rows
		_worker_ms = result.worker_ms
		_extra_bytes = result.bytes
		_package_hit = result.package_hit
		_package_saved = result.package_saved
		_state = "uploading"
	if _pending.is_empty():
		_state = "ready"
		return
	var candidate: Dictionary = _pending.pop_front()
	var started: int = Time.get_ticks_usec()
	var built: Dictionary = SharedPool.build(candidate.packed,_material) if _share_geometry else {}
	if not built.is_empty():
		_pool_shared += 1
		_pool_hits += int(built.get("pool_hit",false))
	else:
		built = Ribbon.build_packed(candidate.packed,_material)
	_upload_ms += (Time.get_ticks_usec()-started)/1000.0
	if built.is_empty():
		clear()
		_state = "failed"
		return
	var node: Node3D = built.node
	node.name = "AvatarHairLOD%d"%candidate.level
	node.hide()
	_parent.add_child(node)
	_entries[candidate.level] = built
	if _pending.is_empty():
		_state = "ready"

func _valid_nodes() -> bool:
	return is_instance_valid(_near) and not _near.is_queued_for_deletion() and is_instance_valid(_parent) and _near.get_parent()==_parent and _parent.is_inside_tree()

func update(camera: Camera3D) -> int:
	if _state!="ready":
		return Lod.NEAR
	if not _valid_nodes():
		clear()
		_state = "failed"
		return Lod.NEAR
	if not is_instance_valid(camera) or not camera.is_inside_tree() or camera.get_world_3d()!=_parent.get_world_3d():
		return _activate(Lod.NEAR)
	_projected_px = Lod.projected_diameter_px(_bounds,_near.global_transform,camera)
	return _activate(Lod.choose_level(_projected_px,_active))

func _activate(level: int) -> int:
	if level!=Lod.NEAR and (not _entries.has(level) or not is_instance_valid(_entries[level].node)):
		level = Lod.NEAR
	if level==_active:
		return level
	_near.visible = level==Lod.NEAR
	for key: int in _entries:
		if is_instance_valid(_entries[key].node):
			_entries[key].node.visible = key==level
	_active = level
	_switches += 1
	return level

func status() -> Dictionary:
	return {"state":_state,"level":_active,"projected_px":_projected_px,"switches":_switches,
		"full_fibers":_source_count,"visible_fibers":_source_count if _active==Lod.NEAR else _entries.get(_active,{}).get("source_count",0),
		"worker_ms":_worker_ms,"upload_ms":_upload_ms,"extra_raw_bytes":_extra_bytes,"prepared_levels":_entries.size(),"package_hit":_package_hit,"package_saved":_package_saved,"pool_shared_levels":_pool_shared,"pool_hit_levels":_pool_hits}

## Cooperative cancellation between packing stages. Join is necessary before
## dropping the last reference; closing while a stage runs may block briefly.
func clear() -> void:
	_mutex.lock()
	_cancelled = true
	_mutex.unlock()
	if _thread!=null:
		_thread.wait_to_finish()
		_thread = null
	_pending.clear()
	for entry: Dictionary in _entries.values():
		if is_instance_valid(entry.node):
			entry.node.free()
	_entries.clear()
	if is_instance_valid(_near):
		_near.show()
	_near = null
	_parent = null
	_material = null
	_active = Lod.NEAR
	_state = "idle"
	_source_count = 0
	_share_geometry = false
	_package_hit = false
	_package_saved = false
	_pool_hits = 0
	_pool_shared = 0
	_worker_ms = 0.0
	_upload_ms = 0.0
	_extra_bytes = 0
	_switches = 0
	_projected_px = -1.0
	_mutex.lock()
	_cancelled = false
	_mutex.unlock()
