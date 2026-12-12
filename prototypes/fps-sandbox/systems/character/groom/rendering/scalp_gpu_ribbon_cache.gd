extends RefCounted
## One published source generation, at most three render nodes. The token is
## scoped to the caller's preview; caller must clear on source invalidation.
## Budget covers raw ribbon texture and instance buffers, not driver VRAM,
## strip meshes, resource overhead or transient CPU packing allocations.
const SharedPool = preload("res://systems/character/groom/rendering/avatar_shared_ribbon_pool.gd")
const Lod = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_lod.gd")
const Ribbon = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_preview.gd")
const DEFAULT_MAX_BYTES: int = 128*1024*1024
const LEVELS: Array[int] = [Lod.NEAR,Lod.MID,Lod.FAR]
const LOD_METRICS: Array[String] = ["select_ms","mandatory","max_error_m","max_relative_length_error","coarsened_fibers","unsafe_fibers"]

## Only the rigid avatar may opt in. Studio simulation can mutate bounds.
var share_geometry: bool = false
var _entries: Dictionary = {}
var _parent_id: int = 0
var _token: int = 0
var _variation: float = -1.0
var _active: int = -1

func activate(fiber_node: Node3D, token: int, source: Dictionary, variation: float, material: ShaderMaterial, level: int, max_bytes: int = DEFAULT_MAX_BYTES) -> Dictionary:
	return _request(fiber_node,token,source,variation,material,level,[level],max_bytes)

## Strictly resident switch. Never builds on a missing or invalidated key.
func activate_cached(parent: Node3D, token: int, source: Dictionary, variation: float, material: ShaderMaterial, level: int) -> Dictionary:
	if not is_instance_valid(parent) or not _matches(parent,token,variation) or not _entries.has(level):
		return {}
	return activate(parent,token,source,variation,material,level)

## Plan every missing level and its exact padded raw buffer sizes before
## constructing any node. Failure preserves the previous publication.
func prewarm(fiber_node: Node3D, token: int, source: Dictionary, variation: float, material: ShaderMaterial, level: int, max_bytes: int = DEFAULT_MAX_BYTES) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	var result: Dictionary = _request(fiber_node,token,source,variation,material,level,LEVELS,max_bytes)
	if not result.is_empty():
		result.prewarm_ms = (Time.get_ticks_usec()-started)/1000.0
	return result

func active_level() -> int:
	return _active

func cached_levels() -> PackedInt32Array:
	var levels := PackedInt32Array()
	for level: int in LEVELS:
		if _entries.has(level) and is_instance_valid(_entries[level].node):
			levels.append(level)
	return levels

func raw_bytes() -> int:
	return _sum_bytes(_entries)

func clear() -> void:
	_free_nodes(_entries)
	_entries = {}
	_parent_id = 0
	_token = 0
	_variation = -1.0
	_active = -1

func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE:
		# RefCounted is already at zero references; avoid calling methods on self.
		for entry: Dictionary in _entries.values():
			if is_instance_valid(entry.node):
				entry.node.free()

func _request(parent: Node3D, token: int, source: Dictionary, variation: float, material: ShaderMaterial, level: int, levels: Array[int], max_bytes: int) -> Dictionary:
	if not is_instance_valid(parent) or parent.is_queued_for_deletion() or token<=0 or source.is_empty() or material==null or level not in LEVELS or not Ribbon._range(variation,0.0,1.0) or max_bytes<=0 or max_bytes>DEFAULT_MAX_BYTES:
		return {}
	var same: bool = _matches(parent,token,variation)
	var existing: Dictionary = _entries if same else {}
	var hit: bool = existing.has(level)
	var plan: Dictionary = _plan(source,levels,existing,max_bytes)
	if plan.is_empty():
		return {}
	var staged: Dictionary = _build_plan(plan,source,material,variation)
	if staged.size()!=plan.selected.size():
		return {}
	# All candidate nodes are detached until every required build succeeds.
	# Caller owns visibility of the shared container; cache owns its children.
	if not same:
		clear()
		_parent_id = parent.get_instance_id()
		_token = token
		_variation = variation
	for candidate_level: int in staged:
		var node: Node3D = staged[candidate_level].node
		node.hide()
		parent.add_child(node)
		_entries[candidate_level] = staged[candidate_level]
	for cached_level: int in _entries:
		_entries[cached_level].node.visible = cached_level==level
	_active = level
	var result: Dictionary = _entries[level].duplicate()
	result.materials = result.materials.duplicate()
	result.cache_hit = hit
	result.cache_bytes = raw_bytes()
	result.cached_levels = cached_levels()
	result.cache_preflight_bytes = plan.bytes
	result.cache_staging_peak_bytes = plan.peak_bytes
	return result

func _matches(parent: Node3D, token: int, variation: float) -> bool:
	if _parent_id!=parent.get_instance_id() or _token!=token or _variation!=variation or _entries.is_empty():
		return false
	for entry: Dictionary in _entries.values():
		if not is_instance_valid(entry.node) or entry.node.is_queued_for_deletion() or entry.node.get_parent()!=parent:
			return false
	return true

func _plan(source: Dictionary, levels: Array[int], existing: Dictionary, max_bytes: int) -> Dictionary:
	if not Ribbon._range(source.get("radius"),0.00001,0.00015) or not Ribbon._range(source.get("visual_scale"),1.0,4.0):
		return {}
	var total: int = _sum_bytes(existing)
	# Atomic replacement briefly retains the old raw buffers as well as the
	# new ones. Count this peak even for a different source key.
	var peak: int = raw_bytes()
	if total>max_bytes or peak>max_bytes:
		return {}
	var selected: Dictionary = {}
	for level: int in levels:
		if existing.has(level):
			continue
		var selection: Dictionary = _near_selection(source) if level==Lod.NEAR else Lod.select(source,level)
		# Ribbon renderer does not support attachment constraint semantics.
		if selection.is_empty() or selection.pinned_fibers>0:
			return {}
		var bytes: int = estimate_raw_bytes(selection.points,selection.fibers)
		if bytes<=0 or total+bytes>max_bytes or peak+bytes>max_bytes:
			return {}
		total += bytes
		peak += bytes
		selected[level] = {"selection":selection,"bytes":bytes}
	return {"selected":selected,"bytes":total,"peak_bytes":peak}

## Full density needs no ordering or new curve dictionaries. Validate the
## source before preflight, then borrow its immutable population for packing.
static func _near_selection(source: Dictionary) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	if not Lod._valid_source(source):
		return {}
	for pins: Array in source.pin_fractions.values():
		if not pins.is_empty():
			return {}
	var points: int = 0
	var represented: Dictionary = {}
	for id: int in source.curves:
		points += source.curves[id].size()
		represented[source.parents[id]] = true
	return {"curves":source.curves,"width_scales":source.width_scales,
		"pin_fractions":source.pin_fractions,"source_fibers":source.curves.size(),
		"fibers":source.curves.size(),"source_points":points,"points":points,
		"mandatory":represented.size(),"pinned_fibers":0,"max_error_m":0.0,
		"max_relative_length_error":0.0,"coarsened_fibers":0,"unsafe_fibers":0,
		"select_ms":(Time.get_ticks_usec()-started)/1000.0}

## RGBA32F atlas rounded to a full texture row + 16 float instance records.
static func estimate_raw_bytes(points: int, fibers: int) -> int:
	if points<2 or points>Ribbon.MAX_SOURCE_POINTS or fibers<1 or fibers>Ribbon.Limits.MAX_ROOTS or points<fibers*2 or points>fibers*Ribbon.MAX_POINTS:
		return -1
	return ceili(float(points)/Ribbon.TEX_WIDTH)*Ribbon.TEX_WIDTH*16+fibers*Ribbon.INSTANCE_FLOATS*4

func _build_plan(plan: Dictionary, source: Dictionary, material: ShaderMaterial, variation: float) -> Dictionary:
	var staged: Dictionary = {}
	for level: int in plan.selected:
		var item: Dictionary = plan.selected[level]
		var selection: Dictionary = item.selection
		var built: Dictionary = _build_node(selection,source,material,variation)
		if built.is_empty() or not is_instance_valid(built.get("node")):
			_free_nodes(staged)
			return {}
		if built.texture_bytes+built.instance_bytes!=item.bytes:
			built.node.free()
			_free_nodes(staged)
			return {}
		built.density_level = level
		built.full_source_fibers = selection.source_fibers
		built.full_source_points = selection.source_points
		for metric: String in LOD_METRICS:
			built[metric] = selection[metric]
		staged[level] = built
	return staged

func _build_node(selection: Dictionary, source: Dictionary, material: ShaderMaterial, variation: float) -> Dictionary:
	if share_geometry:
		var packed: Dictionary = Ribbon.pack(selection.curves,selection.width_scales,source.radius,source.visual_scale,variation,selection.pin_fractions)
		if packed.is_empty():
			return {}
		var shared: Dictionary = SharedPool.build(packed,material)
		if not shared.is_empty():
			return shared
		var private_result: Dictionary = Ribbon.build_packed(packed,material)
		if not private_result.is_empty():
			private_result.pool_shared = false
			private_result.pool_fallback = true
		return private_result
	return Ribbon.build(selection.curves,selection.width_scales,source.radius,material,source.visual_scale,variation,selection.pin_fractions)

static func _sum_bytes(entries: Dictionary) -> int:
	var total: int = 0
	for entry: Dictionary in entries.values():
		if is_instance_valid(entry.node):
			total += entry.texture_bytes+entry.instance_bytes
	return total

static func _free_nodes(entries: Dictionary) -> void:
	for entry: Dictionary in entries.values():
		if is_instance_valid(entry.node):
			entry.node.free()
