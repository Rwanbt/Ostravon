extends RefCounted
## Render-only independent scalp sampling. Never replaces canonical guide IDs.
const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const Strands = preload("res://systems/character/groom/rendering/scalp_strand_expansion.gd")
const Volume = preload("res://systems/character/groom/rendering/volumetric_fiber_mesh.gd")
const FlowField = preload("res://systems/character/groom/rendering/scalp_flow_field.gd")
const FlowExpansion = preload("res://systems/character/groom/rendering/scalp_flow_expansion.gd")
const SkinSurface = preload("res://systems/character/groom/anatomy/body_skin_surface.gd")
var _flow_field: FlowField = FlowField.new()
var _flow_weights: Dictionary = {}
var _flow_labels: Dictionary = {}
var _flow_count: int = 0
var sampler: Samples = Samples.new()
var _mesh: ArrayMesh
var _count: int = 0


func build(body: MeshInstance3D, neutral: Dictionary, fitted: Dictionary, head: Transform3D, prepared: Dictionary, count: int, radius: float, visual_scale: float, volume_options: Dictionary, flow_strength: float = 0.0, labels: Dictionary = {}) -> Dictionary:
	if count<1 or count>Volume.MAX_INDEPENDENT_ROOTS or prepared.is_empty() or not is_finite(flow_strength) or flow_strength<0.0 or flow_strength>1.0:
		return {}
	var started: int = Time.get_ticks_usec()
	if body.mesh!=_mesh or count!=_count:
		if not sampler.configure(body.mesh,neutral.positions,count):
			return {}
		_mesh = body.mesh
		_count = count
		_flow_count = 0
	var sample_ms: float = (Time.get_ticks_usec()-started)/1000.0
	var evaluated_at: int = Time.get_ticks_usec()
	var samples: Dictionary = sampler.evaluate(body)
	if samples.is_empty():
		return {}
	samples.positions = head*samples.positions
	var normals: PackedVector3Array = samples.normals
	for index: int in normals.size():
		normals[index] = (head.basis*normals[index]).normalized()
	samples.normals = normals
	var canonical_normals: PackedVector3Array = fitted.normals.duplicate()
	for index: int in canonical_normals.size():
		canonical_normals[index] = (head.basis*canonical_normals[index]).normalized()
	var evaluation_ms: float = (Time.get_ticks_usec()-evaluated_at)/1000.0
	var expanded_at: int = Time.get_ticks_usec()
	var strands: Dictionary
	var flow_weights_ms: float = 0.0
	if flow_strength>0.0:
		var flow_at: int = Time.get_ticks_usec()
		if not _prepare_flow_weights(body.mesh,neutral,labels,count):
			return {}
		flow_weights_ms = (Time.get_ticks_usec()-flow_at)/1000.0
		strands = FlowExpansion.expand(samples,head*fitted.positions,canonical_normals,prepared.curves,prepared.pin_fractions,_flow_weights,{"strength":flow_strength,"labels":labels})
	else:
		strands = Strands.expand(samples,head*fitted.positions,canonical_normals,prepared.curves,prepared.pin_fractions)
	if strands.is_empty():
		return {}
	var options: Dictionary = volume_options.duplicate(true)
	options.independent_roots = true
	options.pin_fractions = strands.pin_fractions
	options.width_scales = strands.get("width_scales",{})
	# Root transport already produces unique centerlines. No second bundle spread.
	options.spread_m = 0.0
	var expansion_ms: float = (Time.get_ticks_usec()-expanded_at)/1000.0
	var mesh_at: int = Time.get_ticks_usec()
	var result: Dictionary = Volume.build(strands.curves,1,radius,visual_scale,options)
	if result.is_empty():
		return {}
	result.surface_samples = count
	result.surface_omitted = strands.omitted
	result.surface_attached = strands.attached
	result.surface_pin_error_m = strands.get("max_pin_error_m",0.0)
	result.surface_sample_ms = sample_ms
	result.surface_evaluate_ms = evaluation_ms
	result.surface_expand_ms = expansion_ms
	result.surface_mesh_ms = (Time.get_ticks_usec()-mesh_at)/1000.0
	result.surface_spacing_m = samples.get("min_spacing_m",0.0)
	result.surface_hairline_shortened = strands.get("hairline_shortened",0)
	result.surface_omitted_reasons = strands.get("omitted_reasons",{}).duplicate(true)
	if flow_strength>0.0:
		result.flow_blended = strands.get("blended",0)
		result.flow_rejected = strands.get("blend_rejected",0)
		result.flow_skipped_pins = strands.get("blend_skipped_pins",0)
		result.flow_reasons = strands.get("blend_reasons",{}).duplicate(true)
		result.flow_weights_ms = flow_weights_ms
		result.flow_ms = strands.get("flow_ms",0.0)
		result.flow_strength = flow_strength
	result.surface_build_ms = (Time.get_ticks_usec()-started)/1000.0
	return result

## Stencils are bound to neutral anatomy, never recomputed from moving hair.
func _prepare_flow_weights(mesh: ArrayMesh, neutral: Dictionary, labels: Dictionary, count: int) -> bool:
	if _flow_count==count and _flow_labels==labels:
		return true
	if not _flow_field.configure(neutral.positions,neutral.normals,labels):
		return false
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var sampled: Dictionary = SkinSurface.evaluate_roots(vertices,sampler.triangles,sampler.weights)
	if sampled.is_empty() or sampled.positions.size()!=count:
		return false
	var candidate: Dictionary = {}
	for id: int in count:
		var stencil: Dictionary = _flow_field.weights(sampled.positions[id],sampled.normals[id],sampler.parents[id])
		if stencil.size()>1:
			candidate[id] = stencil
	_flow_weights = candidate
	_flow_labels = labels.duplicate()
	_flow_count = count
	return true
