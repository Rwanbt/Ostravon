extends RefCounted
## Worker owns only value data. Mesh and Node reads are confined to snapshot().
## Uses the same neutral sampler and expansion as the bounded avatar renderer.
const SharedSource = preload("res://systems/character/groom/rendering/avatar_shared_source_cache.gd")
const Preview = preload("res://systems/character/groom/rendering/scalp_strand_preview.gd")
const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const SkinSurface = preload("res://systems/character/groom/anatomy/body_skin_surface.gd")
const Strands = preload("res://systems/character/groom/rendering/scalp_strand_expansion.gd")
const Store = preload("res://systems/character/groom/rendering/scalp_prepared_source_store.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Guides = preload("res://systems/character/groom/data/guide_set.gd")
const FiberLod = preload("res://systems/character/groom/rendering/scalp_fiber_lod.gd")
var _thread: Thread
var _mutex := Mutex.new()
var _cancelled: bool = false
var _ticket: Dictionary = {}

static func snapshot(body: MeshInstance3D, neutral: Dictionary, fitted: Dictionary, head: Transform3D, prepared: Dictionary, count: int, radius: float, options: Dictionary, path: String, captured_shapes: Array = [], share_source: bool = false) -> Dictionary:
	if not is_instance_valid(body) or not body.mesh is ArrayMesh or count<1 or count>Store.MAX_ROOTS or not head.is_finite() or prepared.is_empty() or not prepared.get("pin_fractions") is Dictionary or not prepared.pin_fractions.is_empty():
		return {}
	var mesh: ArrayMesh = body.mesh
	if mesh.get_surface_count()!=1 or not Preview._key_eligible(neutral,fitted,prepared,{},options):
		return {}
	var fingerprint: String = Roots.fingerprint(mesh)
	if fingerprint!=Guides.MESH_SHA256:
		return {}
	var morphs: PackedFloat32Array = SkinSurface.morph_weights(body)
	# Exact typed bytes of the fixed avatar invocation of Preview.build().
	var key: PackedByteArray = var_to_bytes([neutral.positions,neutral.normals,fitted.positions,fitted.normals,head,morphs,prepared.curves,prepared.pin_fractions,count,radius,1.0,options,0.0,{},0.0,0.0,0.0,0.006,0.0,FiberLod.REFERENCE,0.0,true,{}])
	if key.size()>Preview.MAX_KEY_BYTES:
		return {}
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var active: Array = []
	if morphs.count(0.0)!=morphs.size():
		var shapes: Array = captured_shapes if not captured_shapes.is_empty() else mesh.surface_get_blend_shape_arrays(0)
		if shapes.size()!=morphs.size():
			return {}
		for i: int in morphs.size():
			if not is_finite(morphs[i]):
				return {}
			if morphs[i]!=0.0:
				var target: PackedVector3Array = shapes[i][Mesh.ARRAY_VERTEX]
				if target.size()!=vertices.size():
					return {}
				active.append({"index":i,"target":target,"weight":morphs[i]})
	return {"vertices":vertices,"indices":indices,"active":active,"normalized":mesh.get_blend_shape_mode()==Mesh.BLEND_SHAPE_MODE_NORMALIZED,"neutral":neutral.positions,"fitted":fitted.positions,"normals":fitted.normals,"head":head,"curves":prepared.curves.duplicate(true),"count":count,"radius":radius,"input_key":key,"fingerprint":fingerprint,"mode":mesh.get_blend_shape_mode(),"morphs":morphs,"path":ProjectSettings.globalize_path(path) if not path.is_empty() else "","share_source":share_source}

func begin(data: Dictionary) -> bool:
	if data.is_empty() or _thread!=null:
		return false
	_cancelled = false
	if data.get("share_source",false):
		_ticket = SharedSource.reserve()
		if _ticket.is_empty():
			return false
	_thread = Thread.new()
	if _thread.start(_run.bind(data,_ticket))!=OK:
		SharedSource.release(_ticket)
		_ticket = {}
		_thread = null
		return false
	return true

func busy() -> bool:
	return _thread!=null and _thread.is_alive()

func take() -> Dictionary:
	if _thread==null or _thread.is_alive():
		return {}
	var result: Variant = _thread.wait_to_finish()
	_thread = null
	_ticket = {}
	return result if result is Dictionary else {}

func cancel() -> void:
	_mutex.lock()
	_cancelled = true
	_mutex.unlock()
	SharedSource.cancel_ticket(_ticket)
	if _thread!=null:
		_thread.wait_to_finish()
		_thread = null
	_ticket = {}

func _stopped() -> bool:
	_mutex.lock()
	var stopped: bool = _cancelled
	_mutex.unlock()
	return stopped

func _run(d: Dictionary,ticket: Dictionary) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	var disk_key: PackedByteArray = Store.key_from_snapshot(d.fingerprint,d.mode,d.morphs,d.input_key,d.active) if not d.path.is_empty() or d.share_source else PackedByteArray()
	if ticket.is_empty():
		return _produce(d,disk_key,started)
	var wait_at: int = Time.get_ticks_usec()
	var acquired: Dictionary = SharedSource.acquire(ticket,disk_key)
	var wait_ms: float = (Time.get_ticks_usec()-wait_at)/1000.0
	var result: Dictionary = {}
	var producer: bool = acquired.get("role")=="producer"
	if not _stopped():
		if producer:
			result = _produce(d,disk_key,started)
			if not result.is_empty():
				result.meta.surface_shared_source_coalesced = false
				result.meta.surface_shared_source_wait_ms = wait_ms
		elif acquired.get("role") in ["hit","coalesced"]:
			var shared: Dictionary = acquired.value
			if not shared.is_empty() and shared.source.curves.size()==d.count and shared.source.radius==d.radius and shared.source.visual_scale==1.0:
				shared.meta.merge({"surface_shared_source_hit":true,"surface_shared_source_coalesced":acquired.role=="coalesced","surface_shared_source_wait_ms":wait_ms,"surface_disk_cache_hit":false,"surface_sample_ms":0.0,"surface_evaluate_ms":0.0,"surface_expand_ms":0.0,"surface_mesh_ms":0.0},true)
				shared.meta.erase("surface_disk_cache_saved")
				shared.meta.erase("surface_disk_cache_ms")
				shared.input_key = d.input_key
				shared.worker_ms = (Time.get_ticks_usec()-started)/1000.0
				result = shared
	if _stopped():
		result = {}
	SharedSource.release(ticket,result if producer else {})
	return result

func _produce(d: Dictionary,disk_key: PackedByteArray,started: int) -> Dictionary:
	if _stopped():
		return {}
	var loaded: Dictionary = Store.load_slot(d.path,disk_key)
	if not loaded.is_empty() and loaded.source.curves.size()==d.count and loaded.source.radius==d.radius and loaded.source.visual_scale==1.0:
		loaded.meta.merge({"surface_disk_cache_hit":true,"surface_sample_ms":0.0,"surface_evaluate_ms":0.0,"surface_expand_ms":0.0,"surface_mesh_ms":0.0,"surface_disk_cache_ms":(Time.get_ticks_usec()-started)/1000.0})
		if d.share_source:
			SharedSource.put_source(disk_key,loaded.source,loaded.meta)
		loaded.input_key = d.input_key
		loaded.worker_ms = (Time.get_ticks_usec()-started)/1000.0
		return loaded
	if _stopped():
		return {}
	var sample_at: int = Time.get_ticks_usec()
	var candidates: Dictionary = Samples._candidates(d.vertices,d.indices)
	if candidates.is_empty():
		return {}
	var samples: Dictionary = Samples._generate(d.vertices,d.indices,candidates,d.count)
	if samples.is_empty() or _stopped():
		return {}
	var tree: Dictionary = Samples._parent_tree(d.neutral)
	var parents := PackedInt32Array()
	parents.resize(d.count)
	for i: int in d.count:
		parents[i] = Samples._nearest(samples.positions[i],d.neutral,tree,tree.root,-1)
	var sample_ms: float = (Time.get_ticks_usec()-sample_at)/1000.0
	var evaluate_at: int = Time.get_ticks_usec()
	# Same compact vertex semantics as Samples.evaluate(), including float32
	# rounding on each active shape and the same face orientation.
	var binding: Dictionary = Samples._compact_binding(d.vertices,samples.triangles)
	var vertices: PackedVector3Array = binding.vertices.duplicate()
	for shape: Dictionary in d.active:
		for i: int in vertices.size():
			var target: Vector3 = shape.target[binding.ids[i]]
			var delta: Vector3 = target-binding.vertices[i] if d.normalized else target
			vertices[i] += delta*shape.weight
	var normals := PackedVector3Array()
	var positions := PackedVector3Array()
	for i: int in d.count:
		var face: Vector3i = binding.faces[binding.sample_faces[i]]
		var a: Vector3 = vertices[face.x]
		var b: Vector3 = vertices[face.y]
		var c: Vector3 = vertices[face.z]
		var normal: Vector3 = (c-a).cross(b-a).normalized()
		var bary: Vector3 = samples.weights[i]
		var p: Vector3 = a*bary.x+b*bary.y+c*bary.z
		if not p.is_finite() or normal.length_squared()<0.5:
			return {}
		positions.append(p)
		normals.append(normal)
	positions = d.head*positions
	for i: int in normals.size():
		normals[i] = (d.head.basis*normals[i]).normalized()
	var canonical_normals: PackedVector3Array = d.normals.duplicate()
	for i: int in canonical_normals.size():
		canonical_normals[i] = (d.head.basis*canonical_normals[i]).normalized()
	var evaluate_ms: float = (Time.get_ticks_usec()-evaluate_at)/1000.0
	if _stopped():
		return {}
	var expand_at: int = Time.get_ticks_usec()
	var strands: Dictionary = Strands.expand({"positions":positions,"normals":normals,"parents":parents,"margins":samples.margins,"hairline_weights":samples.hairline_weights},d.head*d.fitted,canonical_normals,d.curves,{},{"regional_taper":0.0})
	if strands.is_empty() or strands.omitted!=0 or strands.curves.size()!=d.count or not strands.pin_fractions.is_empty() or _stopped():
		return {}
	var source: Dictionary = {"curves":strands.curves,"width_scales":strands.width_scales,"parents":strands.parents,"pin_fractions":{},"root_positions":positions,"root_normals":normals,"radius":d.radius,"visual_scale":1.0}
	var anterior: int = 0
	for weight: float in samples.hairline_weights:
		anterior += int(weight>=0.5)
	var meta: Dictionary = {"surface_samples":d.count,"surface_omitted":0,"surface_attached":0,"surface_omitted_reasons":{},"surface_pin_error_m":0.0,"surface_anterior_samples":anterior,"surface_front_dense_count":samples.front_dense_count,"surface_hairline_shortened":strands.hairline_shortened,"surface_spacing_m":samples.spacing,"surface_sample_ms":sample_ms,"surface_evaluate_ms":evaluate_ms,"surface_expand_ms":(Time.get_ticks_usec()-expand_at)/1000.0,"surface_mesh_ms":0.0,"surface_disk_cache_hit":false}
	if not d.path.is_empty() and not disk_key.is_empty() and not _stopped():
		var disk_at: int = Time.get_ticks_usec()
		meta.surface_disk_cache_saved = Store.save_slot(d.path,disk_key,source,meta)
		meta.surface_disk_cache_ms = (Time.get_ticks_usec()-disk_at)/1000.0
	if d.share_source and not _stopped():
		SharedSource.put_source(disk_key,source,meta)
	return {"source":source,"meta":meta,"input_key":d.input_key,"worker_ms":(Time.get_ticks_usec()-started)/1000.0}
