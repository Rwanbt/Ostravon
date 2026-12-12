extends Node3D
## P0 shared preview avatar. Owns the foundation model and retarget donor.
## Prepare hair once at rest; rigid head-following is intentionally not
## hair simulation or a collision solution for long/attached hairstyles.
const DEFAULT_PREPARED_CACHE: String = "user://ostravon_avatar_prepared_source_v1.bin"
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const DNA = preload("res://systems/character/human_dna.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const Retarget = preload("res://systems/character/animation/human_retarget.gd")
const GuideBackend = preload("res://systems/character/groom/rendering/guide_preview_backend.gd")
const LegacyBackend = preload("res://systems/character/groom/legacy/human_hair.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const FiberLod = preload("res://systems/character/groom/rendering/scalp_fiber_lod.gd")
const SourceJob = preload("res://systems/character/groom/rendering/avatar_source_job.gd")
const ResidentLod = preload("res://systems/character/groom/rendering/avatar_resident_hair_lod.gd")
const EquipmentSockets = preload("res://systems/character/animation/human_equipment_sockets.gd")
const PoseFrame = preload("res://systems/character/human_pose_frame.gd")

var model: Node3D
var appearance: Appearance
var retarget: Retarget
var groom_backend: RefCounted
var skeleton: Skeleton3D
var body: MeshInstance3D
var identity: RefCounted
var ready_to_sample: bool = false
var hair_mode: String = "none"
var fallback_reason: String = ""
var prepare_ms: float = 0.0
var prepare_stages: Dictionary = {}
## Explicit opt-in; callers with a custom cache slot retain disk semantics.
var share_prepared_hair: bool = false
var pose_updates: int = 0
var equipment_sockets: EquipmentSockets = EquipmentSockets.new()
var _fitted: Dictionary = {}
var _resident: Array[Node3D] = []
var _resident_rest: Array[Transform3D] = []
var _reference_head: Transform3D = Transform3D.IDENTITY
var _frame: PoseFrame
var _hair_lod: ResidentLod
var _source_job: SourceJob
var _async_profile: RefCounted
var _async_fibers: int = 0
var _async_started: int = 0
var _async_state: String = "idle"
var _async_metrics: Dictionary = {}
const AVATAR_VOLUME_OPTIONS: Dictionary = {"spread_m":0.0,"clump":0.0,"variation":0.5,"max_samples":24}

## Entry point for the shared character profile. This preview deliberately
## uses a bounded physical-scale representation, not the Studio master.
func initialize_profile(profile: RefCounted, fibers_per_root: int = 4, use_gpu: bool = true, allow_anatomy_fallback: bool = true, cache_path: String = DEFAULT_PREPARED_CACHE) -> bool:
	if profile==null or not profile.has_method("identity_for_groom"):
		return false
	var snapshot: RefCounted = profile.snapshot()
	if snapshot==null or not initialize(snapshot.identity_for_groom(),fibers_per_root,use_gpu,allow_anatomy_fallback,cache_path):
		return false
	return _apply_profile_material(snapshot)

func _apply_profile_material(snapshot: RefCounted) -> bool:
	if groom_backend is GuideBackend:
		var common: Dictionary = snapshot.material_settings()
		var extra: Dictionary = {}
		for key: String in ["root_darkening","tip_lightening","ambient_fill"]:
			if common.has(key):
				extra[key] = common[key]
				common.erase(key)
		if not groom_backend.set_hair_settings(common) or not groom_backend.set_advanced_hair_settings(extra):
			clear()
			return false
		groom_backend.set_hair_shader(true)
	# Dynamic scalp volume/atlas and exact Studio density are not enabled
	# in this rigid preview; they need a separate prepared-asset contract.
	return true

## Must be in the tree. Reinitialization is explicit and may rebuild the
## model; no automatic per-frame work. Clone DNA to avoid authoring edits.
func initialize(dna: RefCounted, fibers_per_root: int = 4, use_gpu: bool = true, allow_anatomy_fallback: bool = true, cache_path: String = "") -> bool:
	return _initialize(dna,fibers_per_root,use_gpu,allow_anatomy_fallback,cache_path,false)

func _initialize(dna: RefCounted, fibers_per_root: int, use_gpu: bool, allow_anatomy_fallback: bool, cache_path: String, defer_source: bool) -> bool:
	if not is_inside_tree() or dna==null or fibers_per_root<1 or fibers_per_root>8:
		return false
	var snapshot: RefCounted = DNA.from_dictionary(dna.to_dictionary())
	if snapshot==null:
		return false
	clear()
	var started: int = Time.get_ticks_usec()
	var stage_at: int = started
	identity = snapshot
	groom_backend = GuideBackend.new() if identity.groom.uses_curves() else LegacyBackend.new()
	if groom_backend is GuideBackend:
		groom_backend.rigid_avatar_only = true
		groom_backend._ribbon_cache.share_geometry = share_prepared_hair
	if not _bind_model(groom_backend):
		if not allow_anatomy_fallback:
			clear()
			return false
		fallback_reason = "groom_binding_failed"
		_release_model()
		groom_backend = null
		if not _bind_model(null):
			clear()
			return false
	prepare_stages.bind_ms = (Time.get_ticks_usec()-stage_at)/1000.0
	stage_at = Time.get_ticks_usec()
	if not appearance.apply_anatomy(identity) or not appearance.apply_skin(identity) or not appearance.apply_face_style(identity.face):
		clear()
		return false
	skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()
	prepare_stages.anatomy_ms = (Time.get_ticks_usec()-stage_at)/1000.0
	stage_at = Time.get_ticks_usec()
	# Advanced backend already owns the validated canonical table and fits
	# the same roots in apply_hair(). Do not decode/evaluate it a second time.
	if not groom_backend is GuideBackend:
		var roots := Roots.new()
		if roots.load_canonical(body.mesh):
			_fitted = roots.evaluate(body)
	prepare_stages.anchor_ms = (Time.get_ticks_usec()-stage_at)/1000.0
	stage_at = Time.get_ticks_usec()
	_frame = appearance.pose_frame()
	if _frame==null or not _frame.pose.has(&"head"):
		clear()
		return false
	_reference_head = _frame.skin_transform(&"head")
	if groom_backend!=null:
		# Capture the expensive morph arrays once for this staging operation.
		# No global full-body blendshape cache or cross-avatar mutable state.
		var shapes: Array = []
		if defer_source and groom_backend is GuideBackend:
			for i: int in body.mesh.get_blend_shape_count():
				if body.get_blend_shape_value(i)!=0.0:
					shapes = body.mesh.surface_get_blend_shape_arrays(0)
					break
			groom_backend.initial_shape_arrays = shapes
		var applied: bool = appearance.apply_hair(identity)
		if groom_backend is GuideBackend:
			groom_backend.initial_shape_arrays = []
			_fitted = groom_backend.fitted
		prepare_stages.guides_ms = (Time.get_ticks_usec()-stage_at)/1000.0
		stage_at = Time.get_ticks_usec()
		if applied and groom_backend is GuideBackend:
			groom_backend._scalp_preview.prepared_cache_path = cache_path
			if defer_source:
				if not _begin_source_job(fibers_per_root,cache_path,shapes):
					clear()
					return false
				prepare_stages.snapshot_ms = (Time.get_ticks_usec()-stage_at)/1000.0
				_async_started = started
				return true
			applied = _prepare_curves(fibers_per_root,use_gpu)
		elif applied:
			hair_mode = "legacy"
		if not applied:
			if not allow_anatomy_fallback:
				clear()
				return false
			# Rebind a fresh anatomy-only model rather than retaining stale
			# scalp overlays, partially prepared meshes or failed resources.
			fallback_reason = "groom_preparation_failed"
			_release_model()
			groom_backend = null
			_resident.clear()
			_resident_rest.clear()
			if not _bind_model(null) or not appearance.apply(identity):
				clear()
				return false
			skeleton.reset_bone_poses()
			skeleton.force_update_all_bone_transforms()
			_frame = appearance.pose_frame()
			_reference_head = _frame.skin_transform(&"head")
			var roots := Roots.new()
			if roots.load_canonical(body.mesh):
				_fitted = roots.evaluate(body)
			hair_mode = "anatomy"
	else:
		hair_mode = "anatomy"
	prepare_stages.hair_ms = (Time.get_ticks_usec()-stage_at)/1000.0
	return _finish_initialization(started)

func _finish_initialization(started: int) -> bool:
	var stage_at: int = Time.get_ticks_usec()
	retarget = Retarget.new()
	if not retarget.bind(self,skeleton):
		clear()
		return false
	prepare_stages.retarget_ms = (Time.get_ticks_usec()-stage_at)/1000.0
	ready_to_sample = true
	prepare_ms = (Time.get_ticks_usec()-started)/1000.0
	return publish_pose()

func _bind_model(backend: RefCounted) -> bool:
	model = MODEL.instantiate()
	add_child(model)
	appearance = Appearance.new(backend)
	if not appearance.bind_model(model):
		return false
	body = appearance.body_mesh()
	skeleton = appearance.adaptive_rig.skeleton
	return is_instance_valid(body) and is_instance_valid(skeleton)

func _prepare_curves(fibers_per_root: int, use_gpu: bool, strict_gpu: bool = false) -> bool:
	var backend: GuideBackend = groom_backend
	if not backend.error.is_empty() or backend.posed_curves.is_empty():
		return false
	backend.set_dense_preview(true)
	backend.set_advanced_hair(true)
	var options: Dictionary = AVATAR_VOLUME_OPTIONS.duplicate()
	var gpu: bool = use_gpu and RenderingServer.get_current_rendering_method()=="forward_plus" and backend._accessories.is_empty()
	var ok: bool = false
	if gpu:
		ok = backend.set_fiber_preview(true,fibers_per_root,1.0,options,true,0.0,0.0,0.0,0.0,0.006,0.0,FiberLod.GPU_RIBBON)
		ok = ok and is_instance_valid(backend._ribbon_node)
	if ok:
		hair_mode = "gpu_ribbon_rigid"
	else:
		if strict_gpu:
			return false
		if use_gpu:
			fallback_reason = "gpu_unavailable_or_incompatible"
		ok = backend.set_fiber_preview(true,fibers_per_root,1.0,options,true)
		if not ok or backend.fiber_node.mesh==null:
			return false
		hair_mode = "cpu_fibers_rigid"
	backend.node.hide()
	_add_resident(backend.fiber_node)
	for id: int in backend.accessory_preview.nodes:
		var accessory: Node3D = backend.accessory_preview.nodes[id]
		if is_instance_valid(accessory):
			_add_resident(accessory)
	return backend.fiber_node.visible and backend.fiber_stats.get("fibers",0)>0

## Explicit initial async source API. Caller owns a staging avatar and keeps
## its previous avatar visible until poll_profile_async() returns "ready".
## Scene/rig binding and GPU publication still occur on the main thread.
func begin_profile_async(profile: RefCounted, fibers_per_root: int = 4, cache_path: String = DEFAULT_PREPARED_CACHE) -> bool:
	if profile==null or not profile.has_method("snapshot") or RenderingServer.get_current_rendering_method()!="forward_plus":
		return false
	var snapshot: RefCounted = profile.snapshot()
	if snapshot==null:
		return false
	var dna: RefCounted = snapshot.identity_for_groom()
	if dna==null or not dna.groom.uses_curves():
		return false
	if not _initialize(dna,fibers_per_root,true,false,cache_path,true):
		_async_state = "failed"
		return false
	if _source_job==null:
		clear()
		_async_state = "failed"
		return false
	_async_profile = snapshot
	_async_fibers = fibers_per_root
	return true

func _begin_source_job(fibers_per_root: int, cache_path: String, shapes: Array) -> bool:
	var backend: GuideBackend = groom_backend
	if not backend._accessories.is_empty() or not backend.error.is_empty():
		return false
	backend.set_dense_preview(true)
	var prepared: Dictionary = backend._prepare_volume_curves()
	var data: Dictionary = SourceJob.snapshot(body,backend._neutral_roots,backend.fitted,_frame.skin_transform(&"head").orthonormalized(),prepared,fibers_per_root*Roots.CANONICAL_COUNT,backend._parameters.get("fiber_radius_m",0.00004),AVATAR_VOLUME_OPTIONS.duplicate(),cache_path,shapes,share_prepared_hair and (cache_path.is_empty() or cache_path==DEFAULT_PREPARED_CACHE))
	var job := SourceJob.new()
	if not job.begin(data):
		return false
	_source_job = job
	_async_state = "preparing"
	backend.node.hide()
	return true

func poll_profile_async() -> String:
	if _async_state!="preparing" or _source_job==null or _source_job.busy():
		return _async_state
	var result: Dictionary = _source_job.take()
	_source_job = null
	var snapshot: RefCounted = _async_profile
	_async_profile = null
	var started: int = Time.get_ticks_usec()
	if not result.is_empty() and groom_backend is GuideBackend:
		groom_backend._scalp_preview.async_source_candidate = result
		if _prepare_curves(_async_fibers,true,true) and groom_backend.fiber_stats.get("surface_async_source",false) and _finish_initialization(_async_started) and _apply_profile_material(snapshot):
			_async_metrics = {"worker_ms":result.worker_ms,"publish_ms":(Time.get_ticks_usec()-started)/1000.0,"cache_hit":result.meta.get("surface_disk_cache_hit",false),"shared_source_hit":result.meta.get("surface_shared_source_hit",false),"coalesced":result.meta.get("surface_shared_source_coalesced",false),"shared_wait_ms":result.meta.get("surface_shared_source_wait_ms",0.0)}
			_async_state = "ready"
			return _async_state
	clear()
	_async_state = "failed"
	return _async_state

func async_profile_status() -> Dictionary:
	return {"state":_async_state,"metrics":_async_metrics.duplicate()}

func _cancel_source_job() -> void:
	if _source_job!=null:
		_source_job.cancel()
		_source_job = null
	_async_profile = null
	_async_state = "idle"
	_async_metrics = {}

func _add_resident(node: Node3D) -> void:
	_resident.append(node)
	_resident_rest.append(node.transform)

## Call after external skeleton/IK updates as well as retarget samples.
## The backend's expensive guide/expansion/mesh pose path is NOT called here.
func publish_pose(delta_seconds: float = 0.0) -> bool:
	equipment_sockets.clear()
	if not ready_to_sample or not is_instance_valid(skeleton) or not is_instance_valid(body):
		return false
	skeleton.force_update_all_bone_transforms()
	var frame: PoseFrame = appearance.pose_frame(delta_seconds)
	if frame==null or not frame.pose.has(&"head") or not frame.rest.has(&"head"):
		return false
	var head: Transform3D = frame.skin_transform(&"head")
	if not head.is_finite() or absf(head.basis.determinant()-1.0)>0.001:
		return false
	if groom_backend is GuideBackend:
		var delta: Transform3D = head*_reference_head.affine_inverse()
		for i: int in _resident.size():
			if not is_instance_valid(_resident[i]):
				return false
		for i: int in _resident.size():
			_resident[i].transform = delta*_resident_rest[i]
		# Only publish the snapshot for follicle queries. Cached posed curves
		# remain in the preparation pose and must not be used as live guides.
		groom_backend._frame = frame
	elif groom_backend is LegacyBackend:
		groom_backend.set_head_transform(head)
	_frame = frame
	# Independent optional equipment contract; a missing socket is never
	# a reason to interrupt valid hair or character animation.
	equipment_sockets.update(frame)
	pose_updates += 1
	return true

## Explicit opt-in. The full prepared renderer stays active while CPU
## candidates are packed. The caller pumps once per frame after pose updates.
func prepare_hair_lods(package_path: String = "") -> bool:
	if not ready_to_sample or hair_mode!="gpu_ribbon_rigid" or not groom_backend is GuideBackend:
		return false
	if _hair_lod!=null:
		return true
	var backend: GuideBackend = groom_backend
	var source: Dictionary = backend._scalp_preview.source_data(backend._ribbon_source_token)
	var candidate := ResidentLod.new()
	if not candidate.begin(backend._ribbon_node,source,backend._ribbon_metrics.bounds,backend.advanced_hair_material,share_prepared_hair,package_path):
		return false
	_hair_lod = candidate
	return true

func update_hair_lod(camera: Camera3D) -> int:
	if _hair_lod==null:
		return 0
	_hair_lod.poll()
	return _hair_lod.update(camera)

func hair_lod_status() -> Dictionary:
	return _hair_lod.status() if _hair_lod!=null else {"state":"idle","level":0,"visible_fibers":status_source_count()}

func status_source_count() -> int:
	return groom_backend.fiber_stats.get("fibers",0) if groom_backend is GuideBackend else 0

func disable_hair_lods() -> void:
	if _hair_lod!=null:
		_hair_lod.clear()
		_hair_lod = null

func _exit_tree() -> void:
	equipment_sockets.clear()
	_cancel_source_job()
	disable_hair_lods()

func clips() -> PackedStringArray:
	return retarget.clips() if ready_to_sample else PackedStringArray()

func select_clip(clip: StringName) -> bool:
	return ready_to_sample and retarget.select_clip(clip) and publish_pose()

func sample(seconds: float) -> bool:
	return ready_to_sample and retarget.sample(seconds) and publish_pose()

func advance(delta: float) -> bool:
	if not ready_to_sample or not is_finite(delta) or delta<0.0:
		return false
	if not retarget.clip_loops(retarget.selected_clip()):
		return sample(minf(retarget.time_seconds()+delta,retarget.duration_seconds()))
	return retarget.advance(delta) and publish_pose(delta)

func rest() -> bool:
	if not ready_to_sample:
		return false
	retarget.rest()
	return publish_pose()

## Canonical scalp anchor in body-local space. World transform is explicit.
func scalp_anchor(id: int) -> Transform3D:
	if _frame==null or _fitted.is_empty() or id<0 or id>=_fitted.positions.size():
		return Transform3D.IDENTITY
	return (_frame.skin_transform(&"head")*Transform3D(_fitted.frames[id],_fitted.positions[id])).orthonormalized()

func scalp_anchor_world(id: int) -> Transform3D:
	return body.global_transform*scalp_anchor(id) if is_instance_valid(body) else Transform3D.IDENTITY

func status() -> Dictionary:
	var stats: Dictionary = groom_backend.fiber_stats.duplicate() if groom_backend is GuideBackend else {}
	return {"ready":ready_to_sample,"hair_mode":hair_mode,"fallback_reason":fallback_reason,
		"prepare_ms":prepare_ms,"prepare_stages":prepare_stages.duplicate(),"equipment_sockets_valid":equipment_sockets.is_valid(),"pose_updates":pose_updates,"resident_nodes":_resident.size(),
		"source_count":stats.get("fibers",0),"source_token":groom_backend._ribbon_source_token if groom_backend is GuideBackend else 0,
		"hair_stats":stats,"hair_lod":hair_lod_status(),"rigid_hair":hair_mode!="anatomy" and hair_mode!="none"}

func _release_model() -> void:
	groom_backend = null
	appearance = null
	if is_instance_valid(model):
		model.free()
	model = null
	body = null
	skeleton = null

func clear() -> void:
	equipment_sockets.reset_offsets()
	_cancel_source_job()
	disable_hair_lods()
	ready_to_sample = false
	if retarget!=null and is_instance_valid(retarget._donor):
		retarget._donor.free()
	retarget = null
	_release_model()
	identity = null
	_fitted = {}
	_resident.clear()
	_resident_rest.clear()
	_frame = null
	hair_mode = "none"
	fallback_reason = ""
	prepare_ms = 0.0
	prepare_stages = {}
	pose_updates = 0
