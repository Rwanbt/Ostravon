extends "res://tests/human_groom_scalp_strand_expansion_test.gd"

const Preview = preload("res://systems/character/groom/rendering/scalp_strand_preview.gd")
const COUNT: int = 4096
const RADIUS: float = 0.00004

func _run() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(DNA.new()),"Canonical model anatomy"):
		model.free()
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var canonical := Roots.new()
	if not expect(canonical.load_canonical(body.mesh),"Canonical roots loaded"):
		model.free()
		quit(1)
		return
	var fitted: Dictionary = canonical.evaluate(body)
	var curves: Dictionary[int,PackedVector3Array] = {}
	for id: int in fitted.positions.size():
		curves[id] = _line(fitted.positions[id],fitted.normals[id],0.10,16)
	var prepared: Dictionary = {"curves":curves,"pin_fractions":_tied_fixture(fitted,curves)}
	var preview := Preview.new()
	var cold: Dictionary = _build_source(preview,body,fitted,prepared)
	if expect(not cold.is_empty(),"Cold source build"):
		_check_source(preview,body,fitted,prepared,cold)
	model.free()
	print("Human groom source cache: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _build_source(preview: Preview, body: MeshInstance3D, fitted: Dictionary, prepared: Dictionary, radius: float = RADIUS, source_only: bool = true) -> Dictionary:
	return preview.build(body,fitted,fitted,Transform3D.IDENTITY,prepared,COUNT,radius,1.0,{"max_samples":32},0.0,{},0.0,0.0,0.0,0.006,0.0,0,0.0,source_only)

func _check_source(preview: Preview, body: MeshInstance3D, fitted: Dictionary, prepared: Dictionary, cold: Dictionary) -> void:
	var token: int = cold.source_token
	var source: Dictionary = preview.source_data(token)
	if not expect(token>0 and not source.is_empty(),"Valid source token"):
		return
	expect(cold.mesh==null and cold.vertices==0 and cold.triangles==0 and cold.surface_mesh_ms==0.0 and preview._last_mesh==null,"No mesh on source path")
	expect(cold.fibers==cold.source_fibers and cold.fibers==source.curves.size() and cold.fibers+cold.surface_omitted==COUNT,"Full source accounting")
	var samples: Dictionary = preview.sampler.evaluate(body)
	var normals: PackedVector3Array = samples.normals
	for index: int in normals.size():
		normals[index] = normals[index].normalized()
	samples.normals = normals
	var canonical_normals: PackedVector3Array = fitted.normals.duplicate()
	for index: int in canonical_normals.size():
		canonical_normals[index] = canonical_normals[index].normalized()
	var oracle: Dictionary = Strands.expand(samples,fitted.positions,canonical_normals,prepared.curves,prepared.pin_fractions)
	expect(source.curves==oracle.curves and source.width_scales==oracle.width_scales and source.parents==oracle.parents,"Exact full source and IDs")
	expect(source.pin_fractions==oracle.pin_fractions and source.pin_fractions.size()>0 and source.pin_fractions.size()==cold.surface_attached,"Exact attached pins")
	expect(source.root_normals==samples.normals and source.root_positions==samples.positions,"Root data in body coordinates")
	expect(source.is_read_only() and source.curves.is_read_only() and source.pin_fractions.is_read_only() and source.pin_fractions.values()[0].is_read_only(),"Borrowed source protected")
	var warm: Dictionary = _build_source(preview,body,fitted,prepared)
	expect(warm.surface_cache_hit and warm.source_token==token and warm.mesh==null and warm.surface_mesh_ms==0.0 and warm.surface_expand_ms==0.0,"Warm source reuses exact token and skips mesh")
	expect(preview.source_data(token+1).is_empty() and preview.optical_volume_for_source(token+1).is_empty() and preview.coverage_map_for_source(token+1).is_empty(),"Reject unknown token")
	expect(preview.optical_volume(null).is_empty() and preview.coverage_map(null).is_empty(),"Null mesh never authorizes bakes")
	_check_bakes(preview,token,cold.fibers)
	expect(_build_source(preview,body,fitted,prepared,0.0).is_empty() and not preview.source_data(token).is_empty(),"Failed source request preserves publication")
	var legacy: Dictionary = _build_source(preview,body,fitted,prepared,RADIUS,false)
	expect(not legacy.is_empty() and legacy.mesh!=null and not legacy.has("source_token"),"Legacy mesh path still available")
	expect(preview.source_data(token).is_empty() and preview.optical_volume_for_source(token).is_empty() and preview.coverage_map_for_source(token).is_empty(),"Mesh publication expires token")
	var rebuilt: Dictionary = _build_source(preview,body,fitted,prepared)
	if expect(not rebuilt.is_empty() and rebuilt.source_token>token and rebuilt.surface_expand_cache_hit,"Return to source reuses stages, issues new token"):
		expect(preview.source_data(rebuilt.source_token).curves==source.curves,"Rebuilt source unchanged")
		preview.invalidate_cache()
		expect(preview.source_data(rebuilt.source_token).is_empty() and preview.optical_volume_for_source(rebuilt.source_token).is_empty() and preview.coverage_map_for_source(rebuilt.source_token).is_empty(),"Explicit invalidation expires token")

func _check_bakes(preview: Preview, token: int, fibers: int) -> void:
	var optical: Dictionary = preview.optical_volume_for_source(token)
	if expect(not optical.is_empty() and optical.texture!=null and not optical.optical_cache_hit,"Source optical bake"):
		var warm: Dictionary = preview.optical_volume_for_source(token)
		expect(warm.optical_cache_hit and warm.texture==optical.texture,"Source optical warm")
	var coverage: Dictionary = preview.coverage_map_for_source(token)
	if expect(not coverage.is_empty() and coverage.texture!=null and coverage.detail_texture!=null and coverage.metrics.active_roots==fibers and not coverage.cache_hit,"Source coverage bake"):
		var warm: Dictionary = preview.coverage_map_for_source(token)
		expect(warm.cache_hit and warm.texture==coverage.texture,"Source coverage warm")
