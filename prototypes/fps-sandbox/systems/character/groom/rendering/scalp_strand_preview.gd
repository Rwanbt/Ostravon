extends RefCounted
## Render-only independent scalp sampling. Never replaces canonical guide IDs.
const PreparedStore = preload("res://systems/character/groom/rendering/scalp_prepared_source_store.gd")
const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const Strands = preload("res://systems/character/groom/rendering/scalp_strand_expansion.gd")
const Volume = preload("res://systems/character/groom/rendering/volumetric_fiber_mesh.gd")
const FlowField = preload("res://systems/character/groom/rendering/scalp_flow_field.gd")
const FlowExpansion = preload("res://systems/character/groom/rendering/scalp_flow_expansion.gd")
const FrontalLength = preload("res://systems/character/groom/rendering/scalp_frontal_length.gd")
const Drape = preload("res://systems/character/groom/rendering/scalp_drape_relaxation.gd")
const MicroClump = preload("res://systems/character/groom/rendering/scalp_micro_clump.gd")
const FiberLod = preload("res://systems/character/groom/rendering/scalp_fiber_lod.gd")
const HairCards = preload("res://systems/character/groom/rendering/scalp_hair_cards.gd")
const Hybrid = preload("res://systems/character/groom/rendering/scalp_hybrid_lod.gd")
const Layered = preload("res://systems/character/groom/rendering/scalp_layered_preview.gd")
const SkinSurface = preload("res://systems/character/groom/anatomy/body_skin_surface.gd")
const PickSurface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const SectionTransport = preload("res://systems/character/groom/curves/reference_section_transport.gd")
const SheetTransport = preload("res://systems/character/groom/curves/reference_sheet_transport.gd")
const DenseContact = preload("res://systems/character/groom/rendering/scalp_dense_contact.gd")
const RestContactStore = preload("res://systems/character/groom/rendering/scalp_rest_contact_store.gd")
const MAX_CONTACT_REVIEW_ROOTS: int = 3072
const MAX_OFFLINE_CONTACT_ROOTS: int = 49152
var _flow_weights: Dictionary = {}
var _flow_labels: Dictionary = {}
var _flow_normals := PackedVector3Array()
var _flow_ready: bool = false
var sampler: Samples = Samples.new()
var _mesh: ArrayMesh
var _count: int = 0
var _density_bias: float = 0.0
var _front_volume: float = 0.0
var _front_band_bias: float = 0.0
var _hairline_irregularity: float = 0.0
var _part_density: float = 0.0
var _neutral_positions := PackedVector3Array()
var _sampler_id: int = 0
var _sampler_state := PackedByteArray()
var _mesh_state: Array = []
var _mesh_dirty: bool = false
## Only the last result is retained: one mesh, also used by the consumer.
## Explicit invalidation or releasing this preview releases its cache.
## Returned metadata is detached; normal ArrayMesh mutations invalidate reuse.
const MAX_KEY_BYTES: int = 4194304
var _last_key := PackedByteArray()
var _last_meta: Dictionary = {}
var _last_mesh: ArrayMesh
var _last_mesh_state: Array = []
# One successful result per dependency stage. No additional mesh retention.
var _evaluate_key := PackedByteArray()
var _evaluated_samples: Dictionary = {}
var _expand_key := PackedByteArray()
var _expanded_strands: Dictionary = {}
var _clump_key := PackedByteArray()
var _clumped_strands: Dictionary = {}

# Compact centerlines for lazy bakes, authorized by the last mesh or source token.
var _optical_mesh: WeakRef
var _optical_mesh_state: Array = []
var _optical_curves: Dictionary = {}
var _optical_widths: Dictionary = {}
var _optical_radius: float = 0.0
var _optical_scale: float = 1.0
var _optical_result: Dictionary = {}
const OpticalDensity = preload("res://systems/character/groom/rendering/scalp_optical_density.gd")
const IndependentCoils = preload("res://systems/character/groom/rendering/scalp_independent_coils.gd")
const CoverageBake = preload("res://systems/character/groom/rendering/scalp_coverage_bake.gd")
var _coverage_result: Dictionary = {}
var _coverage_normals := PackedVector3Array()
var _coverage_head_inverse := Basis.IDENTITY
var prepared_cache_path: String = ""
# Explicit review slot, never read from an avatar profile.
var rest_contact_cache_path: String = ""
# Explicit native review only; never loaded from a character profile.
var reference_sheet_review: bool = false
var reference_section_review: bool = false
# Internal one-shot candidate from the bounded avatar worker. Never loaded
# from a profile or exposed as a general authoring cache.
var async_source_candidate: Dictionary = {}
var _source_revision: int = 0
var _source_token: int = 0
var _source_data: Dictionary = {}


func build(body: MeshInstance3D, neutral: Dictionary, fitted: Dictionary, head: Transform3D, prepared: Dictionary, count: int, radius: float, visual_scale: float, volume_options: Dictionary, flow_strength: float = 0.0, labels: Dictionary = {}, density_bias: float = 0.0, regional_taper: float = 0.0, clump_strength: float = 0.0, clump_radius_m: float = 0.006, flyaway: float = 0.0, lod_level: int = FiberLod.REFERENCE, front_volume: float = 0.0, source_only: bool = false, coil_parents: Dictionary = {}, compact_coils: bool = false, front_band_bias: float = 0.0, hairline_irregularity: float = 0.0, drape_transport: float = 0.0, lock_transport: float = 0.0, dense_contact: bool = false,lock_spread: float = 0.0,part_binding: bool = false,part_density: float = 0.0) -> Dictionary:
	if reference_sheet_review and reference_section_review:
		return {}
	if (reference_sheet_review or reference_section_review) and (not source_only or count>MAX_OFFLINE_CONTACT_ROOTS or lock_transport!=1.0 or lock_spread<=0.0 or clump_strength>0.0 or flyaway>0.0 or lod_level!=FiberLod.REFERENCE or not prepared.get("pin_fractions",{}).is_empty() or prepared.get("curves",{}).size()!=768):
		return {}
	if not is_finite(lock_spread) or lock_spread<0.0 or lock_spread>1.0 or (lock_spread>0.0 and lock_transport<=0.0):
		return {}
	if not is_finite(part_density) or part_density<0.0 or part_density>1.0 or (part_density>0.0 and not part_binding):
		return {}
	if part_binding and (lock_transport!=1.0 or lock_spread<=0.0 or flow_strength>0.0 or clump_strength>0.0 or flyaway>0.0 or not prepared.get("pin_fractions",{}).is_empty() or lod_level!=FiberLod.REFERENCE):
		return {}
	# Full-density correction is an explicit authoring-only GPU source review.
	var offline_contact: bool = dense_contact and source_only and lock_transport==1.0 and lock_spread>0.0
	var contact_cap: int = MAX_OFFLINE_CONTACT_ROOTS if offline_contact else MAX_CONTACT_REVIEW_ROOTS
	if dense_contact and (count>contact_cap or lock_transport<=0.0 or clump_strength>0.0 or flyaway>0.0 or lod_level!=FiberLod.REFERENCE or not prepared.get("pin_fractions",{}).is_empty()):
		return {}
	if not is_finite(lock_transport) or lock_transport<0.0 or lock_transport>1.0 or (lock_transport>0.0 and (drape_transport>0.0 or flow_strength>0.0 or not coil_parents.is_empty() or compact_coils)):
		return {}
	if not is_finite(drape_transport) or drape_transport<0.0 or drape_transport>1.0 or (drape_transport>0.0 and (flow_strength>0.0 or not coil_parents.is_empty() or compact_coils)):
		return {}
	if not FiberLod.valid_level(lod_level) or (not coil_parents.is_empty() and not source_only) or (compact_coils and coil_parents.is_empty()):
		return {}
	if coil_parents.size()>768:
		return {}
	for parent: Variant in coil_parents:
		if not parent is int or parent<0 or parent>=768 or coil_parents[parent]!=true:
			return {}
	if source_only and (not Volume._range(radius,0.00001,0.00015) or not Volume._range(visual_scale,1.0,4.0)):
		return {}
	if not is_finite(front_volume) or front_volume<0.0 or front_volume>1.0 or not is_finite(front_band_bias) or front_band_bias<0.0 or front_band_bias>1.0 or not is_finite(hairline_irregularity) or hairline_irregularity<0.0 or hairline_irregularity>1.0:
		return {}
	if not is_finite(clump_strength) or clump_strength<0.0 or clump_strength>1.0 or not is_finite(clump_radius_m) or clump_radius_m<0.003 or clump_radius_m>0.012 or not is_finite(flyaway) or flyaway<0.0 or flyaway>1.0:
		return {}
	var clumping: bool = clump_strength>0.0 or flyaway>0.0
	if not is_finite(density_bias) or density_bias<0.0 or density_bias>1.0 or not is_finite(regional_taper) or regional_taper<0.0 or regional_taper>1.0:
		return {}
	if count<1 or count>Volume.MAX_INDEPENDENT_ROOTS or prepared.is_empty() or not is_finite(flow_strength) or flow_strength<0.0 or flow_strength>1.0:
		return {}
	var started: int = Time.get_ticks_usec()
	if not is_instance_valid(body) or not body.mesh is ArrayMesh or body.mesh.get_surface_count()!=1:
		return {}
	if not neutral.get("positions") is PackedVector3Array or not neutral.get("normals") is PackedVector3Array or not fitted.get("positions") is PackedVector3Array or not fitted.get("normals") is PackedVector3Array:
		return {}
	if not prepared.get("curves") is Dictionary or not prepared.get("pin_fractions") is Dictionary:
		return {}
	if flow_strength>0.0 or clumping:
		if labels.size()!=neutral.positions.size() or neutral.normals.size()!=neutral.positions.size():
			return {}
		for id: Variant in labels:
			if not id is int or id<0 or id>=neutral.positions.size() or not labels[id] is int:
				return {}
	var mesh: ArrayMesh = body.mesh
	var mesh_state: Array = _surface_state(mesh)
	var morphs: PackedFloat32Array = SkinSurface.morph_weights(body)
	var sample_hit: bool = not _mesh_dirty and mesh==_mesh and mesh_state==_mesh_state and count==_count and density_bias==_density_bias and front_volume==_front_volume and front_band_bias==_front_band_bias and hairline_irregularity==_hairline_irregularity and part_density==_part_density and neutral.positions==_neutral_positions and sampler!=null and sampler.get_instance_id()==_sampler_id and _binding_state(sampler)==_sampler_state
	# Exact typed bytes, not a hash or approximate vector equality. No
	# object references in the key: only inputs consumed by the pipeline.
	var evaluate_key := PackedByteArray()
	var expand_key := PackedByteArray()
	var clump_key := PackedByteArray()
	var key := PackedByteArray()
	if _key_eligible(neutral,fitted,prepared,labels,volume_options):
		key = var_to_bytes([neutral.positions,neutral.normals,fitted.positions,fitted.normals,head,morphs,prepared.curves,prepared.pin_fractions,count,radius,visual_scale,volume_options,flow_strength,labels,density_bias,regional_taper,clump_strength,clump_radius_m,flyaway,lod_level,front_volume,source_only,coil_parents])
		if compact_coils:
			key.append(1)
		if front_band_bias>0.0:
			key.append_array(var_to_bytes(["front_band_bias",front_band_bias]))
		if hairline_irregularity>0.0:
			key.append_array(var_to_bytes(["hairline_irregularity",hairline_irregularity]))
		if drape_transport>0.0:
			key.append_array(var_to_bytes(["drape_transport",drape_transport]))
		if lock_transport>0.0:
			key.append_array(var_to_bytes(["lock_transport",lock_transport]))
		if lock_spread>0.0:
			key.append_array(var_to_bytes(["lock_spread",lock_spread]))
		if part_binding:
			key.append_array(var_to_bytes(["center_part_binding",true]))
		if part_density>0.0:
			key.append_array(var_to_bytes(["part_density",part_density]))
		if reference_sheet_review:
			key.append_array(var_to_bytes(["reference_sheet_review_v30",true]))
		if reference_section_review:
			key.append_array(var_to_bytes(["reference_section_review_v31_1",true]))
		if dense_contact:
			key.append_array(var_to_bytes(["dense_rest_contact",true]))
		if offline_contact and not rest_contact_cache_path.is_empty():
			key.append_array(var_to_bytes(["rest_contact_slot",rest_contact_cache_path]))
		if key.size()>MAX_KEY_BYTES:
			key.clear()
		else:
			evaluate_key = var_to_bytes([head,morphs])
			expand_key = var_to_bytes([fitted.positions,fitted.normals,neutral.normals,prepared.curves,prepared.pin_fractions,flow_strength,labels,regional_taper])
			if drape_transport>0.0:
				expand_key.append_array(var_to_bytes(["drape_transport",drape_transport]))
			if lock_transport>0.0:
				expand_key.append_array(var_to_bytes(["lock_transport",lock_transport]))
			if lock_spread>0.0:
				expand_key.append_array(var_to_bytes(["lock_spread",lock_spread]))
			if part_binding:
				evaluate_key.append_array(var_to_bytes(["center_part_binding",neutral.normals]))
				expand_key.append_array(var_to_bytes(["center_part_binding",true]))
			if part_density>0.0:
				evaluate_key.append_array(var_to_bytes(["part_density",part_density]))
				expand_key.append_array(var_to_bytes(["part_density",part_density]))
			clump_key = var_to_bytes([clump_strength,clump_radius_m,flyaway])
	var key_ms: float = (Time.get_ticks_usec()-started)/1000.0
	if sample_hit and not key.is_empty() and key==_last_key:
		var cached: ArrayMesh = _last_mesh
		if (source_only and _source_token>0) or (not source_only and cached!=null and _surface_state(cached)==_last_mesh_state):
			var reused: Dictionary = _last_meta.duplicate(true)
			reused.mesh = cached
			reused.surface_cache_hit = true
			reused.surface_sample_cache_hit = true
			reused.surface_flow_cache_hit = flow_strength>0.0
			reused.surface_evaluate_cache_hit = true
			reused.surface_expand_cache_hit = true
			reused.surface_clump_cache_hit = clumping
			reused.surface_key_ms = key_ms
			for metric: String in ["surface_sample_ms","surface_evaluate_ms","surface_expand_ms","surface_mesh_ms","flow_weights_ms","flow_ms","clump_ms","drape_ms","frontal_length_ms","lod_selection_ms","card_build_ms","layered_build_ms","coil_ms","surface_contact_ms"]:
				if reused.has(metric):
					reused[metric] = 0.0
			reused.surface_build_ms = (Time.get_ticks_usec()-started)/1000.0
			return reused
	# A worker result is accepted only for the identical typed input key.
	# Consume once; an outdated candidate cannot silently replace geometry.
	if not async_source_candidate.is_empty():
		var candidate: Dictionary = async_source_candidate
		async_source_candidate = {}
		if source_only and not key.is_empty() and candidate.get("input_key")==key and prepared.pin_fractions.is_empty() and candidate.source.curves.size()==count:
			_clear_result()
			var source: Dictionary = candidate.source
			_publish_source(source,{"normals":source.root_normals,"positions":source.root_positions},radius,visual_scale,head)
			var restored: Dictionary = candidate.meta
			restored.merge({"mesh":null,"fibers":count,"source_fibers":count,"vertices":0,"triangles":0,"skipped_roots":0,"surface_source_only":true,"surface_density_bias":0.0,"surface_front_volume":0.0,"surface_regional_taper":0.0,"source_token":_source_token,"surface_cache_hit":false,"surface_async_source":true,"surface_key_ms":key_ms})
			restored.surface_build_ms = (Time.get_ticks_usec()-started)/1000.0
			return restored
		# Never silently fall through to a synchronous cold build on a stale
		# worker result. Caller may explicitly retry through its normal path.
		return {}
	# Avatar-only cache: full, independent, unpinned reference source. No
	# cached authoring diagnostics or mesh are accepted from disk.
	var disk_key := PackedByteArray()
	var disk_at: int = Time.get_ticks_usec()
	if not prepared_cache_path.is_empty() and source_only and count<=PreparedStore.MAX_ROOTS and prepared.pin_fractions.is_empty() and not key.is_empty() and lod_level==FiberLod.REFERENCE and coil_parents.is_empty() and flow_strength==0.0 and not clumping and density_bias==0.0 and regional_taper==0.0 and front_volume==0.0 and front_band_bias==0.0 and hairline_irregularity==0.0 and drape_transport==0.0 and lock_transport==0.0 and not dense_contact:
		disk_key = PreparedStore.key_for(mesh,morphs,key)
		var loaded: Dictionary = PreparedStore.load_slot(prepared_cache_path,disk_key)
		if not loaded.is_empty() and loaded.source.curves.size()==count and loaded.source.radius==radius and loaded.source.visual_scale==visual_scale:
			var source: Dictionary = loaded.source
			_clear_result()
			_publish_source(source,{"normals":source.root_normals,"positions":source.root_positions},radius,visual_scale,head)
			var restored: Dictionary = loaded.meta
			restored.merge({"mesh":null,"fibers":count,"source_fibers":count,"vertices":0,"triangles":0,"skipped_roots":0,"surface_source_only":true,"surface_density_bias":0.0,"surface_front_volume":0.0,"surface_regional_taper":0.0,"source_token":_source_token,"surface_cache_hit":false,"surface_disk_cache_hit":true,"surface_disk_cache_ms":(Time.get_ticks_usec()-disk_at)/1000.0,"surface_sample_ms":0.0,"surface_evaluate_ms":0.0,"surface_expand_ms":0.0,"surface_mesh_ms":0.0,"surface_key_ms":key_ms})
			restored.surface_build_ms = (Time.get_ticks_usec()-started)/1000.0
			return restored
	var sample_at: int = Time.get_ticks_usec()
	var candidate_sampler: Samples = sampler
	if not sample_hit:
		candidate_sampler = Samples.new()
		if not candidate_sampler.configure(mesh,neutral.positions,count,density_bias,front_volume,front_band_bias,hairline_irregularity,part_density):
			return {}
	var sample_ms: float = 0.0 if sample_hit else (Time.get_ticks_usec()-sample_at)/1000.0
	var evaluated_at: int = Time.get_ticks_usec()
	var evaluate_hit: bool = sample_hit and not evaluate_key.is_empty() and evaluate_key==_evaluate_key and not _evaluated_samples.is_empty()
	var samples: Dictionary = _evaluated_samples if evaluate_hit else candidate_sampler.evaluate(body)
	if samples.is_empty():
		return {}
	if not evaluate_hit:
		if part_binding:
			var remap: Dictionary = candidate_sampler.part_parent_ids(neutral)
			if remap.is_empty():
				return {}
			samples.parents = remap.parents
			samples.part_changed = remap.changed
			samples.part_refused = remap.refused
		samples.positions = head*samples.positions
		var normals: PackedVector3Array = samples.normals
		for index: int in normals.size():
			normals[index] = (head.basis*normals[index]).normalized()
		samples.normals = normals
		# Expansion consumes positions and normals, not the per-root basis array.
		samples.erase("frames")
	var evaluation_ms: float = 0.0 if evaluate_hit else (Time.get_ticks_usec()-evaluated_at)/1000.0
	var expanded_at: int = Time.get_ticks_usec()
	var expand_hit: bool = evaluate_hit and not expand_key.is_empty() and expand_key==_expand_key and not _expanded_strands.is_empty()
	var flow_weights_ms: float = 0.0
	var flow_hit: bool = false
	var candidate_weights: Dictionary = {}
	if flow_strength>0.0:
		var flow_at: int = Time.get_ticks_usec()
		flow_hit = sample_hit and _flow_ready and _flow_labels==labels and _flow_normals==neutral.normals
		if flow_hit:
			candidate_weights = _flow_weights
		else:
			var weights_result: Variant = _build_flow_weights(mesh,neutral,labels,count,candidate_sampler)
			if weights_result==null:
				return {}
			candidate_weights = weights_result
		flow_weights_ms = 0.0 if flow_hit else (Time.get_ticks_usec()-flow_at)/1000.0
	var base_strands: Dictionary = _expanded_strands if expand_hit else {}
	if not expand_hit:
		var canonical_normals: PackedVector3Array = fitted.normals.duplicate()
		for index: int in canonical_normals.size():
			canonical_normals[index] = (head.basis*canonical_normals[index]).normalized()
		if flow_strength>0.0:
			base_strands = FlowExpansion.expand(samples,head*fitted.positions,canonical_normals,prepared.curves,prepared.pin_fractions,candidate_weights,{"strength":flow_strength,"labels":labels,"regional_taper":regional_taper})
		else:
			base_strands = Strands.expand(samples,head*fitted.positions,canonical_normals,prepared.curves,prepared.pin_fractions,{"regional_taper":regional_taper,"drape_transport":drape_transport,"lock_transport":lock_transport,"lock_spread":lock_spread})
	if base_strands.is_empty():
		return {}
	var strands: Dictionary = base_strands
	var clump_hit: bool = clumping and expand_hit and not clump_key.is_empty() and clump_key==_clump_key and not _clumped_strands.is_empty()
	if clump_hit:
		strands = _clumped_strands
	elif clumping:
		# Use immutable neutral sample roots for cluster membership.
		var neutral_vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var neutral_samples: Dictionary = SkinSurface.evaluate_roots(neutral_vertices,candidate_sampler.triangles,candidate_sampler.weights)
		if neutral_samples.is_empty():
			return {}
		strands = MicroClump.apply(strands,neutral_samples.positions,labels,clump_strength,clump_radius_m,flyaway)
		if strands.is_empty():
			return {}
	var expansion_ms: float = 0.0 if expand_hit and (not clumping or clump_hit) else (Time.get_ticks_usec()-expanded_at)/1000.0
	var pre_drape_strands: Dictionary = strands
	if lod_level==FiberLod.LAYERED_DRAPE:
		strands = Drape.apply(pre_drape_strands,base_strands,labels,head)
		if strands.is_empty():
			return {}
	if lod_level==FiberLod.LAYERED_FRONTAL_LENGTH:
		strands = FrontalLength.apply(pre_drape_strands,samples,prepared.curves,labels,regional_taper)
		if strands.is_empty():
			return {}
	if not coil_parents.is_empty():
		strands = IndependentCoils.apply(strands,coil_parents,compact_coils)
		if strands.is_empty() or strands.coil_accepted==0:
			return {}
	if reference_sheet_review or reference_section_review:
		strands = _sheet_review(body,head,fitted,prepared,samples,strands)
		if strands.is_empty():
			return {}
	if dense_contact:
		strands = _rest_contact_review(body,head,strands,offline_contact,key)
		if strands.is_empty():
			return {}
	var result: Dictionary
	var mesh_ms: float = 0.0
	if source_only:
		if strands.curves.is_empty():
			return {}
		result = {"mesh":null,"fibers":strands.curves.size(),"source_fibers":strands.curves.size(),
			"vertices":0,"triangles":0,"skipped_roots":0,"surface_source_only":true}
		if lod_level!=FiberLod.REFERENCE:
			result.lod_level = lod_level
	else:
		result = _build_mesh(strands,samples,labels,count,radius,visual_scale,volume_options,lod_level)
		if result.is_empty():
			return {}
		mesh_ms = result.surface_mesh_ms
	for metric: Variant in strands:
		if str(metric).begins_with("coil_") or str(metric).begins_with("surface_contact_") or str(metric).begins_with("sheet_"):
			result[metric] = strands[metric]
	result.surface_samples = count
	result.surface_density_bias = density_bias
	result.surface_front_volume = front_volume
	result.surface_front_band_bias = front_band_bias
	result.surface_hairline_irregularity = hairline_irregularity
	result.surface_front_band_count = samples.get("front_band_count",0)
	result.surface_front_dense_count = samples.front_dense_count
	result.surface_regional_taper = regional_taper
	if drape_transport>0.0:
		result.surface_drape_transport = drape_transport
	if lock_transport>0.0:
		result.surface_lock_transport = lock_transport
	if lock_spread>0.0:
		result.surface_lock_spread = lock_spread
	if part_binding:
		result.surface_part_binding = true
		result.surface_part_changed = samples.part_changed
		result.surface_part_refused = samples.part_refused
	if part_density>0.0:
		result.surface_part_density = part_density
		result.surface_part_moved = candidate_sampler.part_resample_stats.get("moved",PackedInt32Array()).size()
		result.surface_part_budget = candidate_sampler.part_resample_stats.get("budget",0)
	var anterior_count: int = 0
	for weight: float in samples.hairline_weights:
		anterior_count += int(weight>=0.5)
	result.surface_anterior_samples = anterior_count
	result.surface_omitted = strands.omitted
	result.surface_attached = strands.attached
	result.surface_pin_error_m = strands.get("max_pin_error_m",0.0)
	result.surface_sample_ms = sample_ms
	result.surface_cache_hit = false
	result.surface_sample_cache_hit = sample_hit
	result.surface_flow_cache_hit = flow_hit
	result.surface_evaluate_cache_hit = evaluate_hit
	result.surface_expand_cache_hit = expand_hit
	result.surface_clump_cache_hit = clump_hit
	result.surface_key_ms = key_ms
	result.surface_evaluate_ms = evaluation_ms
	result.surface_expand_ms = expansion_ms
	result.surface_mesh_ms = mesh_ms
	result.surface_spacing_m = samples.get("min_spacing_m",0.0)
	result.surface_hairline_shortened = strands.get("hairline_shortened",0)
	result.surface_omitted_reasons = strands.get("omitted_reasons",{}).duplicate(true)
	if flow_strength>0.0:
		result.flow_blended = strands.get("blended",0)
		result.flow_rejected = strands.get("blend_rejected",0)
		result.flow_skipped_pins = strands.get("blend_skipped_pins",0)
		result.flow_reasons = strands.get("blend_reasons",{}).duplicate(true)
		result.flow_weights_ms = flow_weights_ms
		result.flow_ms = 0.0 if expand_hit else strands.get("flow_ms",0.0)
		result.flow_strength = flow_strength
	if clumping:
		for metric: Variant in strands:
			if str(metric).begins_with("clump_"):
				result[metric] = strands[metric]
		if clump_hit:
			result.clump_ms = 0.0
	if lod_level==FiberLod.LAYERED_DRAPE:
		for metric: Variant in strands:
			if str(metric).begins_with("drape_"):
				result[metric] = strands[metric]
	if lod_level==FiberLod.LAYERED_FRONTAL_LENGTH:
		for metric: Variant in strands:
			if str(metric).begins_with("frontal_length_"):
				result[metric] = strands[metric]
	# Publish only after every stage succeeds. A rejected build leaves
	# the previous successful sampling, stencils and result intact.
	if not sample_hit:
		if _mesh!=null and _mesh.changed.is_connected(_on_input_mesh_changed):
			_mesh.changed.disconnect(_on_input_mesh_changed)
		_mesh = mesh
		_mesh.changed.connect(_on_input_mesh_changed)
		_mesh_state = mesh_state
		_mesh_dirty = false
		_count = count
		_density_bias = density_bias
		_front_volume = front_volume
		_front_band_bias = front_band_bias
		_hairline_irregularity = hairline_irregularity
		_part_density = part_density
		_neutral_positions = neutral.positions.duplicate()
		sampler = candidate_sampler
		_sampler_id = sampler.get_instance_id()
		_sampler_state = _binding_state(sampler)
		_flow_weights.clear()
		_flow_ready = false
	if flow_strength>0.0 and not flow_hit:
		_flow_weights = candidate_weights
		_flow_labels = labels.duplicate(true)
		_flow_normals = neutral.normals.duplicate()
		_flow_ready = true
	# Publish stages atomically after the requested representation succeeds. Replace rather than clear
	# dictionaries here: local candidates can alias a cached stage.
	_evaluate_key = evaluate_key
	_evaluated_samples = samples if not evaluate_key.is_empty() else {}
	_expand_key = expand_key
	_expanded_strands = base_strands if not expand_key.is_empty() else {}
	_clump_key = clump_key
	_clumped_strands = pre_drape_strands if clumping and not clump_key.is_empty() else {}
	_clear_result()
	if source_only:
		_publish_source(strands,samples,radius,visual_scale,head)
		result.source_token = _source_token
	elif result.mesh!=null and result.fibers>0 and lod_level!=FiberLod.CARDS and lod_level!=FiberLod.HYBRID:
		_optical_mesh = weakref(result.mesh)
		_optical_mesh_state = _surface_state(result.mesh)
		# LODs retain full-source optical density as a look-development
		# approximation, without artificially increasing visible fibre widths.
		_optical_curves = strands.curves.duplicate()
		_optical_widths = strands.get("width_scales",{}).duplicate()
		_optical_radius = radius
		_optical_scale = visual_scale
		_coverage_normals = samples.normals
		_coverage_head_inverse = head.basis.inverse()
	if not disk_key.is_empty() and source_only:
		var write_at: int = Time.get_ticks_usec()
		result.surface_disk_cache_hit = false
		result.surface_disk_cache_saved = PreparedStore.save_slot(prepared_cache_path,disk_key,_source_data,result)
		result.surface_disk_cache_ms = (Time.get_ticks_usec()-write_at)/1000.0
	result.surface_build_ms = (Time.get_ticks_usec()-started)/1000.0
	if not key.is_empty():
		_last_key = key
		_last_meta = result.duplicate(true)
		_last_meta.erase("mesh")
		_last_mesh = result.mesh
		if _last_mesh!=null:
			_last_mesh_state = _surface_state(_last_mesh)
			_last_mesh.changed.connect(_on_output_mesh_changed)
	return result

static func _build_mesh(strands: Dictionary, samples: Dictionary, labels: Dictionary, count: int, radius: float, visual_scale: float, volume_options: Dictionary, lod_level: int) -> Dictionary:
	var selection_at: int = Time.get_ticks_usec()
	var render_strands: Dictionary = strands
	var options: Dictionary = volume_options.duplicate(true)
	if lod_level == FiberLod.NEAR or lod_level == FiberLod.MID:
		if not options.get("max_samples",32) is int:
			return {}
		render_strands = FiberLod.select(strands,lod_level,options.get("max_samples",32))
		if render_strands.is_empty():
			return {}
		options.max_samples = render_strands.max_samples
	options.independent_roots = true
	options.pin_fractions = render_strands.pin_fractions
	options.width_scales = render_strands.get("width_scales",{})
	# Root transport already produces unique centerlines. No second bundle spread.
	options.spread_m = 0.0
	var selection_ms: float = (Time.get_ticks_usec()-selection_at)/1000.0
	var mesh_at: int = Time.get_ticks_usec()
	var result: Dictionary
	if FiberLod.is_layered(lod_level):
		result = Layered.build(strands,samples.normals,labels,radius,visual_scale,options,lod_level!=FiberLod.LAYERED,lod_level in [FiberLod.LAYERED_COVERAGE,FiberLod.LAYERED_UPPER,FiberLod.LAYERED_DRAPE,FiberLod.LAYERED_FRONTAL_LENGTH],lod_level==FiberLod.LAYERED_UPPER)
	elif lod_level==FiberLod.HYBRID:
		result = Hybrid.build(strands,labels,radius,visual_scale,options)
		result.erase("atlas_image")
	elif lod_level==FiberLod.CARDS:
		if not options.get("max_samples",32) is int or not options.get("max_vertices",1200000) is int:
			return {}
		result = HairCards.build(strands,radius,visual_scale,options.get("max_samples",32),options.get("max_vertices",1200000))
		result.erase("atlas_image")
	else:
		if count>Volume.Limits.HIGH_DENSITY_ROOTS and render_strands.curves.size()<=Volume.Limits.HIGH_DENSITY_ROOTS and options.get("max_vertices",0) is int and options.get("max_vertices",0)==Volume.Limits.MASTER_VERTICES:
			options.max_vertices = Volume.Limits.HIGH_DENSITY_VERTICES
		result = Volume.build(render_strands.curves,1,radius,visual_scale,options)
	if result.is_empty() or (lod_level != FiberLod.REFERENCE and result.skipped_roots != 0):
		return {}
	if lod_level == FiberLod.CARDS or lod_level == FiberLod.HYBRID or FiberLod.is_layered(lod_level):
		result.lod_level = lod_level
	elif lod_level != FiberLod.REFERENCE:
		result.lod_level = lod_level
		result.lod_source_fibers = render_strands.source_fibers
		result.lod_budget = render_strands.budget
		result.lod_mandatory = render_strands.mandatory
		result.lod_selection_ms = selection_ms
		var anterior_fibers: int = 0
		for id: int in render_strands.curves:
			anterior_fibers += int(samples.hairline_weights[id] >= 0.5)
		result.lod_anterior_fibers = anterior_fibers
	result.surface_mesh_ms = (Time.get_ticks_usec()-mesh_at)/1000.0
	return result

## The token is local to this preview and expires on the next successful build
## or invalidation. Borrowed source dictionaries are read-only; packed arrays
## are copy-on-write. No duplicate population is retained for lazy bakes.
## Review-only: each line is corrected against the actual fitted rest
## triangles, before publication and optical baking. Failed solves retain
## the original line and are explicitly counted; never imply certification.
## Evaluate the offline review in the body's anatomical coordinates; the
## render source is in head skin space. Preserve exact fixed anchor points.
func _sheet_review(body: MeshInstance3D,head: Transform3D,fitted: Dictionary,prepared: Dictionary,samples: Dictionary,strands: Dictionary) -> Dictionary:
	var surface := PickSurface.new()
	if not surface.fit(body) or not surface.is_rest_pose() or not surface.prepare_contacts():
		return {}
	var inverse: Transform3D = head.affine_inverse()
	var local_strands: Dictionary = strands.duplicate()
	var local_curves: Dictionary = {}
	for id: int in strands.curves:
		local_curves[id] = inverse*strands.curves[id]
	local_strands.curves = local_curves
	var local_guides: Dictionary = {}
	for id: int in prepared.curves:
		local_guides[id] = inverse*prepared.curves[id]
	var local_samples: Dictionary = samples.duplicate()
	var normals: PackedVector3Array = samples.normals.duplicate()
	for i: int in normals.size():
		normals[i] = (inverse.basis*normals[i]).normalized()
	local_samples.normals = normals
	var reviewed: Dictionary = SectionTransport.apply(local_strands,local_samples,fitted.positions,fitted.normals,local_guides,surface) if reference_section_review else SheetTransport.apply(local_strands,local_samples,fitted.positions,fitted.normals,local_guides,surface)
	if reviewed.is_empty():
		return {}
	var result: Dictionary = strands.duplicate()
	var curves: Dictionary = strands.curves.duplicate()
	for id: int in reviewed.curves:
		var old: PackedVector3Array = local_curves[id]
		var line: PackedVector3Array = reviewed.curves[id]
		if line==old:
			continue
		var posed: PackedVector3Array = strands.curves[id].duplicate()
		for i: int in range(2,posed.size()):
			posed[i] += head.basis*(line[i]-old[i])
		curves[id] = posed
	result.curves = curves
	for metric: Variant in reviewed:
		if str(metric).begins_with("sheet_"):
			result[metric] = reviewed[metric]
	result.sheet_review = reference_sheet_review
	result.sheet_section_review = reference_section_review
	return result


func _rest_contact_review(body: MeshInstance3D,head: Transform3D,strands: Dictionary,offline: bool = false,request_key: PackedByteArray = PackedByteArray()) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	var surface := PickSurface.new()
	if not surface.fit(body):
		return {}
	var slot_key: String = ""
	var disk_ms: float = 0.0
	if offline and not rest_contact_cache_path.is_empty() and strands.get("omitted",0)==0:
		slot_key = RestContactStore.key_for(surface,head,request_key)
		if not slot_key.is_empty():
			var disk_at: int = Time.get_ticks_usec()
			var restored: Dictionary = RestContactStore.load_slot(rest_contact_cache_path,slot_key,strands.curves)
			disk_ms = (Time.get_ticks_usec()-disk_at)/1000.0
			if not restored.is_empty():
				var hit: Dictionary = strands.duplicate()
				hit.curves = restored.curves
				hit.surface_contact_review = true
				hit.surface_contact_offline = true
				hit.surface_contact_grid_cells = restored.grid_cells
				hit.surface_contact_changed = restored.changed
				hit.surface_contact_failed = 0
				hit.surface_contact_corrected_edges = restored.corrected_edges
				hit.surface_contact_ms = 0.0
				hit.surface_contact_disk_hit = true
				hit.surface_contact_disk_ms = disk_ms
				return hit
	if not surface.prepare_contacts():
		return {}
	var inverse: Transform3D = head.affine_inverse()
	var output: Dictionary = strands.duplicate()
	var curves: Dictionary = strands.curves.duplicate()
	var changed: int = 0
	var failed: int = 0
	var corrected_edges: int = 0
	var cache: Dictionary = DenseContact.create_cache(surface) if offline else {}
	var processed: int = 0
	for id: int in curves:
		processed += 1
		if offline and processed%8192==0:
			print("OFFLINE_CONTACT processed=",processed,"/",curves.size()," changed=",changed," failed=",failed," elapsed_ms=",(Time.get_ticks_usec()-started)/1000.0)
		var original: PackedVector3Array = strands.curves[id]
		var local: PackedVector3Array = inverse*original
		var candidate: Dictionary = DenseContact.correct_with_stats(local,surface,cache)
		if candidate.is_empty():
			failed += 1
			continue
		var line: PackedVector3Array = candidate.points
		corrected_edges += int(candidate.corrected_edges)
		if line!=local:
			var posed: PackedVector3Array = head*line
			posed[0] = original[0]
			posed[1] = original[1]
			curves[id] = posed
			changed += 1
	output.curves = curves
	output.surface_contact_review = true
	if offline:
		output.surface_contact_offline = true
		output.surface_contact_grid_cells = cache.get("cells",{}).size()
	output.surface_contact_changed = changed
	output.surface_contact_failed = failed
	output.surface_contact_corrected_edges = corrected_edges
	output.surface_contact_ms = (Time.get_ticks_usec()-started)/1000.0
	if not slot_key.is_empty():
		output.surface_contact_disk_hit = false
		output.surface_contact_disk_write = false
		if failed==0:
			var write_at: int = Time.get_ticks_usec()
			output.surface_contact_disk_write = RestContactStore.save_slot(rest_contact_cache_path,slot_key,strands.curves,curves,corrected_edges,cache.get("cells",{}).size())
			disk_ms += (Time.get_ticks_usec()-write_at)/1000.0
		output.surface_contact_disk_ms = disk_ms
	return output

func _publish_source(strands: Dictionary, samples: Dictionary, radius: float, visual_scale: float, head: Transform3D) -> void:
	_source_revision += 1
	_source_token = _source_revision
	_source_data = {"curves":strands.curves,"width_scales":strands.width_scales,
		"pin_fractions":strands.pin_fractions,"parents":strands.parents,
		"root_normals":samples.normals,"root_positions":samples.positions,
		"radius":radius,"visual_scale":visual_scale}
	for pins: Array in strands.pin_fractions.values():
		pins.make_read_only()
	for field: String in ["curves","width_scales","pin_fractions","parents"]:
		_source_data[field].make_read_only()
	_source_data.make_read_only()
	_optical_curves = strands.curves
	_optical_widths = strands.width_scales
	_optical_radius = radius
	_optical_scale = visual_scale
	_coverage_normals = samples.normals
	_coverage_head_inverse = head.basis.inverse()

func source_data(token: int) -> Dictionary:
	return _source_data if _valid_source_token(token) else {}

func _valid_source_token(token: int) -> bool:
	return token>0 and token==_source_token and not _source_data.is_empty()

## Guard the public sampler's exposed binding arrays against external edits.
static func _binding_state(value: Samples) -> PackedByteArray:
	return var_to_bytes([value.triangles,value.weights,value.parents,value.margins,value._hairline_weights,value._density_bias,value._front_volume,value._front_band_bias,value._hairline_irregularity,value._front_band_count,value._front_dense_count,value._spacing_m])

static func _surface_state(mesh: ArrayMesh) -> Array:
	var state: Array = [mesh.get_surface_count(),mesh.get_blend_shape_count(),mesh.get_blend_shape_mode()]
	for index: int in mesh.get_surface_count():
		state.append([mesh.surface_get_array_len(index),mesh.surface_get_array_index_len(index),mesh.surface_get_format(index),mesh.surface_get_primitive_type(index)])
	return state

## Only bounded, value-only inputs participate in reuse. Invalid/unknown
## options still go through the ordinary build and validation, never a hit.
static func _key_eligible(neutral: Dictionary, fitted: Dictionary, prepared: Dictionary, labels: Dictionary, options: Dictionary) -> bool:
	if neutral.positions.size()>768 or neutral.normals.size()>768 or fitted.positions.size()>768 or fitted.normals.size()>768 or prepared.curves.size()>768 or prepared.pin_fractions.size()>768 or labels.size()>768 or options.size()>8:
		return false
	for id: Variant in prepared.curves:
		if not id is int or not prepared.curves[id] is PackedVector3Array or prepared.curves[id].size()>64:
			return false
	for id: Variant in prepared.pin_fractions:
		if not id is int or not prepared.pin_fractions[id] is Array or prepared.pin_fractions[id].size()>8:
			return false
		for value: Variant in prepared.pin_fractions[id]:
			if not (value is int or value is float):
				return false
	for id: Variant in labels:
		if not id is int or not labels[id] is int:
			return false
	for option: Variant in options:
		if not (option is String or option is StringName) or not (options[option] is int or options[option] is float or options[option] is bool):
			return false
	return true

## Lazy, single-volume cache. Only the exact mesh from the last successful
## build is accepted; a rejected build never publishes unrelated density.
func optical_volume(mesh: Mesh, hdr_tau: bool = false) -> Dictionary:
	if not _valid_optical_mesh(mesh):
		return {}
	return _bake_optical_volume(hdr_tau)

func optical_volume_for_source(token: int, hdr_tau: bool = false) -> Dictionary:
	if not _valid_source_token(token):
		return {}
	return _bake_optical_volume(hdr_tau)

func _valid_optical_mesh(mesh: Mesh) -> bool:
	return mesh!=null and _optical_mesh!=null and _optical_mesh.get_ref()==mesh and mesh is ArrayMesh and _surface_state(mesh)==_optical_mesh_state and not _optical_curves.is_empty()

func _bake_optical_volume(hdr_tau: bool = false) -> Dictionary:
	if not _optical_result.is_empty() and _optical_result.get("hdr_tau",false)==hdr_tau:
		var reused: Dictionary = _optical_result.duplicate()
		reused.optical_cache_hit = true
		return reused
	var baked: Dictionary = OpticalDensity.bake(_optical_curves,_optical_widths,_optical_radius,_optical_scale,{"adaptive_resolution":true,"hdr_tau":hdr_tau})
	if baked.is_empty():
		return {}
	# Keep texture and diagnostics, not the CPU image slices.
	baked.erase("slices")
	baked.optical_cache_hit = false
	_optical_result = baked
	return baked.duplicate()


## Root coverage uses neutral UV bindings, not the current screen projection.
## Restrict this first prototype to the fibre representations with a valid source.
func coverage_map(mesh: Mesh) -> Dictionary:
	if not _valid_optical_mesh(mesh):
		return {}
	return _bake_coverage_map()

func coverage_map_for_source(token: int) -> Dictionary:
	if not _valid_source_token(token):
		return {}
	return _bake_coverage_map()

func _bake_coverage_map() -> Dictionary:
	if sampler==null or _mesh==null:
		return {}
	if _binding_state(sampler)!=_sampler_state:
		return {}
	if not _coverage_result.is_empty():
		var reused: Dictionary = _coverage_result.duplicate()
		reused.cache_hit = true
		return reused
	var baked: Dictionary = CoverageBake.bake(_mesh,sampler.triangles,sampler.weights,_optical_curves,_optical_widths,{"resolution":1024,"directional":true,"root_normals":_coverage_normals,"head_inverse":_coverage_head_inverse,"pad_uv":true})
	if baked.is_empty() or baked.get("texture")==null or baked.get("detail_texture")==null:
		return {}
	baked.erase("coverage")
	baked.erase("mask")
	baked.erase("detail")
	baked.cache_hit = false
	_coverage_result = baked
	return baked.duplicate()


func _clear_result() -> void:
	if _last_mesh!=null:
		var mesh: ArrayMesh = _last_mesh
		if mesh!=null and mesh.changed.is_connected(_on_output_mesh_changed):
			mesh.changed.disconnect(_on_output_mesh_changed)
	_last_mesh = null
	_last_key.clear()
	_last_meta.clear()
	_last_mesh_state.clear()
	_optical_mesh = null
	_optical_mesh_state.clear()
	_optical_curves = {}
	_optical_widths = {}
	_source_token = 0
	_source_data = {}
	_optical_result.clear()
	_coverage_result.clear()
	_coverage_normals = PackedVector3Array()
	_coverage_head_inverse = Basis.IDENTITY

func _on_output_mesh_changed() -> void:
	_clear_result()

func _on_input_mesh_changed() -> void:
	_mesh_dirty = true
	_clear_result()
	_evaluate_key = PackedByteArray()
	_evaluated_samples = {}
	_expand_key = PackedByteArray()
	_expanded_strands = {}
	_clump_key = PackedByteArray()
	_clumped_strands = {}

## Release the retained mesh on mode changes, or explicitly invalidate
## before requesting another build after mutating raw RenderingServer RIDs
## (outside ArrayMesh's changed signal).
func invalidate_cache() -> void:
	_on_input_mesh_changed()

## Stencils are bound to neutral anatomy, never recomputed from moving hair.
static func _build_flow_weights(mesh: ArrayMesh, neutral: Dictionary, labels: Dictionary, count: int, active_sampler: Samples) -> Variant:
	var field := FlowField.new()
	if not field.configure(neutral.positions,neutral.normals,labels):
		return null
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var sampled: Dictionary = SkinSurface.evaluate_roots(vertices,active_sampler.triangles,active_sampler.weights)
	if sampled.is_empty() or sampled.positions.size()!=count:
		return null
	var candidate: Dictionary = {}
	for id: int in count:
		var stencil: Dictionary = field.weights(sampled.positions[id],sampled.normals[id],active_sampler.parents[id])
		if stencil.size()>1:
			candidate[id] = stencil
	return candidate
