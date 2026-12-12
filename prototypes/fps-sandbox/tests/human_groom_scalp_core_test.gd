extends SceneTree
const Core = preload("res://systems/character/groom/rendering/scalp_core_layer.gd")
const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Strands = preload("res://systems/character/groom/rendering/scalp_strand_expansion.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const RADIUS: float = 0.00004
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok

func _fixture(count: int = 16, groups: int = 3, spread: float = 0.0002) -> Dictionary:
	var curves: Dictionary = {}
	var parents: Dictionary = {}
	var widths: Dictionary = {}
	var normals := PackedVector3Array()
	var labels: Dictionary = {}
	normals.resize(count*groups)
	for parent: int in groups:
		labels[parent] = parent
		for member: int in count:
			var id: int = parent*count+member
			var line := PackedVector3Array()
			for row: int in 16:
				var fraction: float = float(row)/15.0
				line.append(Vector3(parent*0.03+member*spread,1.66+0.02*fraction,0.07+0.08*fraction+0.002*sin(fraction*PI)))
			curves[id] = line
			parents[id] = parent
			widths[id] = 1.0
			normals[id] = Vector3.UP
	return {"strands":{"curves":curves,"parents":parents,"width_scales":widths,"pin_fractions":{}},"normals":normals,"labels":labels}

func _build(fixture: Dictionary, options: Dictionary = {}) -> Dictionary:
	return Core.build(fixture.strands,fixture.normals,fixture.labels,RADIUS,options)

func _verify_partition(result: Dictionary, fixture: Dictionary, label: String) -> bool:
	if not expect(not result.is_empty(),label+" valid result"):
		return false
	var consumed: PackedInt32Array = result.consumed_ids
	var seen: Dictionary = {}
	var totals: Dictionary = {}
	var protected: Dictionary = {}
	var counts: Dictionary = {}
	for id: int in fixture.strands.curves:
		var parent: int = fixture.strands.parents[id]
		totals[parent] = totals.get(parent,0)+1
		if fixture.labels.get(parent,0)>=Core.PROTECTED_LABEL or not fixture.strands.pin_fractions.get(id,[]).is_empty():
			protected[parent] = true
	var valid: bool = true
	var previous: int = -1
	for id: int in consumed:
		if seen.has(id) or not fixture.strands.curves.has(id) or id<=previous:
			valid = false
			continue
		previous = id
		seen[id] = true
		var parent: int = fixture.strands.parents[id]
		valid = valid and not protected.has(parent) and fixture.strands.width_scales.get(id,1.0)>=Core.MIN_WIDTH_SCALE
		counts[parent] = counts.get(parent,0)+1
	for parent: int in counts:
		valid = valid and counts[parent]*2<=totals[parent]
	expect(valid,label+" sorted disjoint IDs, protection and at least half retained per parent")
	expect(result.metrics.consumed==consumed.size() and result.metrics.retained+consumed.size()==fixture.strands.curves.size(),label+" exact accounting")
	if consumed.is_empty():
		expect(result.mesh==null and result.metrics.card_count==0,label+" no artificial fallback")
		return true
	expect(result.mesh is ArrayMesh and result.mesh.get_surface_count()==1,label+" exactly one mesh surface")
	expect(result.metrics.vertices<=36864 and result.metrics.max_width_m<=0.012 and result.metrics.max_depth_m<=0.004,label+" geometry budgets")
	print("CORE ",label," ",result.metrics)
	return true

func _verify_atlas(result: Dictionary) -> void:
	var material: ShaderMaterial = result.mesh.surface_get_material(0)
	var texture: ImageTexture = material.get_shader_parameter("strand_atlas")
	var atlas: Image = texture.get_image()
	if not expect(atlas!=null and atlas.get_format()==Image.FORMAT_RGBA8 and not atlas.has_mipmaps(),"Original RGBA atlas"):
		return
	var bytes: PackedByteArray = atlas.get_data()
	var nonzero: int = 0
	var max_alpha: int = 0
	var unsafe: int = 0
	for y: int in atlas.get_height():
		for x: int in atlas.get_width():
			var alpha: int = bytes[(y*atlas.get_width()+x)*4+3]
			max_alpha = maxi(max_alpha,alpha)
			nonzero += int(alpha>0)
			var column: int = x%Core.CELL_W
			var row: int = y%Core.CELL_H
			if column<=Core.GUTTER or column>=Core.CELL_W-Core.GUTTER-1 or row<=Core.GUTTER or row>=Core.CELL_H-Core.GUTTER-1:
				unsafe += int(alpha>0)
	expect(nonzero>0 and max_alpha<=roundi(Core.MAX_ALPHA*255) and unsafe==0,"Subopaque mass, root/tip/edge fades and transparent gutters")
	expect(material.get_shader_parameter("debug_coverage")==false and material.shader==Core.SHADER,"Correct debug-capable core shader")

func _synthetic() -> void:
	var fixture: Dictionary = _fixture()
	fixture.labels[1] = 768
	fixture.strands.pin_fractions[32] = [0.5]
	fixture.strands.width_scales[7] = 0.5
	var before: PackedByteArray = var_to_bytes(fixture)
	var result: Dictionary = _build(fixture)
	if not _verify_partition(result,fixture,"synthetic"):
		return
	expect(result.metrics.card_count==1 and result.consumed_ids.size()==8 and result.metrics.protected_parents==2,"Only unprotected parent consumes central half")
	expect(not 7 in result.consumed_ids and not 0 in result.consumed_ids and not 15 in result.consumed_ids,"Thin and exterior roots retained")
	if result.mesh!=null:
		_verify_atlas(result)
		var arrays: Array = result.mesh.surface_get_arrays(0)
		var valid: bool = true
		for i: int in arrays[Mesh.ARRAY_VERTEX].size():
			var normal: Vector3 = arrays[Mesh.ARRAY_NORMAL][i]
			var tangent := Vector3(arrays[Mesh.ARRAY_TANGENT][i*4],arrays[Mesh.ARRAY_TANGENT][i*4+1],arrays[Mesh.ARRAY_TANGENT][i*4+2])
			valid = valid and normal.is_finite() and tangent.is_finite() and absf(normal.dot(tangent))<0.001
		expect(valid,"Finite orthogonal frame")
		var repeat: Dictionary = _build(fixture)
		expect(not repeat.is_empty() and repeat.consumed_ids==result.consumed_ids and var_to_bytes(repeat.mesh.surface_get_arrays(0))==var_to_bytes(arrays),"Deterministic geometry and IDs")
		var first: ShaderMaterial = result.mesh.surface_get_material(0)
		var second: ShaderMaterial = repeat.mesh.surface_get_material(0)
		expect(first.get_shader_parameter("strand_atlas").get_image().get_data()==second.get_shader_parameter("strand_atlas").get_image().get_data(),"Deterministic texture bytes")
	expect(before==var_to_bytes(fixture),"Source unchanged")
	var budget: Dictionary = _build(fixture,{"max_vertices":0})
	expect(not budget.is_empty() and budget.mesh==null and budget.consumed_ids.is_empty(),"Zero budget safe fallback")
	var sparse: Dictionary = _fixture(7,1)
	var no_core: Dictionary = _build(sparse)
	expect(not no_core.is_empty() and no_core.mesh==null and no_core.consumed_ids.is_empty(),"Sparse group untouched")
	var wide: Dictionary = _fixture(16,1,0.005)
	var rejected: Dictionary = _build(wide)
	expect(not rejected.is_empty() and rejected.consumed_ids.is_empty() and rejected.metrics.rejected==1,"Wide group rejected without fabricated hull")
	var crossing: Dictionary = _fixture(16,1,0.0005)
	for id: int in crossing.strands.curves:
		var line: PackedVector3Array = crossing.strands.curves[id]
		for row: int in line.size():
			line[row].x = lerpf(id*0.0005,(15-id)*0.0005,float(row)/(line.size()-1))
		crossing.strands.curves[id] = line
	var crossed: Dictionary = _build(crossing)
	expect(not crossed.is_empty() and crossed.consumed_ids.is_empty() and crossed.metrics.rejected==1,"Crossing group safely rejected")
	expect(_build(fixture,{"correction":4.0}).is_empty() and Core.build(fixture.strands,fixture.normals,fixture.labels,NAN).is_empty(),"Reject invalid settings")
	var invalid: Dictionary = fixture.duplicate(true)
	invalid.normals[0] = Vector3(NAN,0,0)
	expect(_build(invalid).is_empty(),"Reject nonfinite normal")
	invalid = fixture.duplicate(true)
	var bad: PackedVector3Array = invalid.strands.curves[0]
	bad[1] = Vector3(INF,0,0)
	invalid.strands.curves[0] = bad
	expect(_build(invalid).is_empty(),"Reject nonfinite curve")

func _atlas_bytes(result: Dictionary) -> PackedByteArray:
	var material: ShaderMaterial = result.mesh.surface_get_material(0)
	return material.get_shader_parameter("strand_atlas").get_image().get_data()

func _adaptive() -> void:
	var fixture: Dictionary = _fixture(32,3)
	# Parent zero has two distinct narrow lobes. Alternate IDs between
	# lobes to ensure a numerical ID partition cannot recover either.
	for id: int in 32:
		var line: PackedVector3Array = fixture.strands.curves[id]
		var x: float = (-0.012 if id%2==0 else 0.012)+(float(id/2)-7.5)*0.00015
		for row: int in line.size():
			line[row].x = x
		fixture.strands.curves[id] = line
	fixture.labels[1] = 768
	fixture.strands.pin_fractions[64] = [0.5]
	fixture.strands.width_scales[14] = 0.5
	var legacy: Dictionary = _build(fixture)
	expect(not legacy.is_empty() and legacy.consumed_ids.is_empty() and legacy.metrics.rejected==1,"Unsplit multi-lobe candidate rejected")
	var adapted: Dictionary = _build(fixture,{"adaptive":true})
	if not _verify_partition(adapted,fixture,"adaptive multi-lobe"):
		return
	expect(adapted.metrics.rescued_parents==1 and adapted.metrics.rescued_cards==2 and adapted.consumed_ids.size()==16,"Two narrow lobes rescued without consuming exterior")
	expect(adapted.metrics.rescued_consumed==adapted.consumed_ids.size() and adapted.metrics.max_split_depth==1 and adapted.metrics.adaptive_fit_attempts==2,"Accurate rescue accounting")
	if adapted.mesh!=null:
		_verify_atlas(adapted)
		var again: Dictionary = _build(fixture,{"adaptive":true})
		expect(not again.is_empty() and again.consumed_ids==adapted.consumed_ids and var_to_bytes(again.mesh.surface_get_arrays(0))==var_to_bytes(adapted.mesh.surface_get_arrays(0)) and _atlas_bytes(again)==_atlas_bytes(adapted),"Adaptive mesh, IDs and texture deterministic")
	var one: Dictionary = _build(fixture,{"adaptive":true,"max_vertices":24})
	expect(not one.is_empty() and one.metrics.card_count==1 and one.metrics.vertices==24 and one.metrics.atlas_card_cap==1 and one.consumed_ids.size()==8,"Card and vertex budget limits rescue")
	var normal: Dictionary = _fixture(16,1)
	var default_result: Dictionary = _build(normal)
	var explicit: Dictionary = _build(normal,{"adaptive":false})
	var accepted: Dictionary = _build(normal,{"adaptive":true})
	expect(not default_result.is_empty() and not explicit.is_empty() and default_result.consumed_ids==explicit.consumed_ids and var_to_bytes(default_result.mesh.surface_get_arrays(0))==var_to_bytes(explicit.mesh.surface_get_arrays(0)) and _atlas_bytes(default_result)==_atlas_bytes(explicit) and not explicit.metrics.has("rescued_parents"),"Explicit false exactly matches default mode")
	expect(not accepted.is_empty() and accepted.metrics.rescued_parents==0 and accepted.consumed_ids==default_result.consumed_ids and _atlas_bytes(accepted)==_atlas_bytes(default_result),"Compatible original card unchanged in adaptive mode")
	# A later compatible parent must keep its original card when only one
	# card fits the total budget, even if an earlier parent can be rescued.
	fixture.labels[1] = 0
	var reserved: Dictionary = _build(fixture,{"adaptive":true,"max_vertices":24})
	expect(not reserved.is_empty() and reserved.metrics.card_count==1 and reserved.metrics.rescued_cards==0 and reserved.consumed_ids.size()==16 and reserved.consumed_ids[0]>=32,"Baseline cards reserved before rescue")
	expect(_build(fixture,{"adaptive":1}).is_empty(),"Reject nonboolean adaptive option")

func _coverage() -> void:
	var fixture: Dictionary = _fixture(32,3)
	for id: int in fixture.strands.curves:
		var line: PackedVector3Array = fixture.strands.curves[id]
		var parent: int = fixture.strands.parents[id]
		for row: int in line.size():
			var f: float = float(row)/(line.size()-1)
			line[row] = Vector3(parent*0.03+(id%32)*0.00015+f*0.06,1.66+f*0.07+(id%32)*0.00006*f,0.07+f*0.06)
		fixture.strands.curves[id] = line
	fixture.labels[1] = 768
	fixture.strands.pin_fractions[64] = [0.5]
	var before: PackedByteArray = var_to_bytes(fixture)
	var result: Dictionary = _build(fixture,{"adaptive":true,"coverage":true})
	if _verify_partition(result,fixture,"coverage tiers"):
		expect(result.metrics.inner_sources>0 and result.metrics.middle_sources>0,"Both depth tiers represented")
		expect(result.metrics.inner_sources+result.metrics.middle_sources==result.metrics.consumed,"Tier accounting exhaustive")
		expect(result.metrics.inner_cards+result.metrics.middle_cards==result.metrics.card_count,"Card tier accounting")
		if result.mesh!=null:
			_verify_atlas(result)
		var repeat: Dictionary = _build(fixture,{"adaptive":true,"coverage":true})
		expect(repeat.consumed_ids==result.consumed_ids and _atlas_bytes(repeat)==_atlas_bytes(result),"Coverage mode deterministic")
	var planar: Dictionary = _fixture(16,1)
	var old: Dictionary = _build(planar,{"adaptive":true})
	var guarded: Dictionary = _build(planar,{"adaptive":true,"coverage":true})
	expect(old.metrics.consumed>0 and guarded.metrics.consumed==0 and guarded.metrics.coverage_rejected_fits>0,"Edge-on planar group remains tubes")
	expect(is_equal_approx(Core._physical_taper(0.0),0.8) and is_equal_approx(Core._physical_taper(0.5),1.0) and is_equal_approx(Core._physical_taper(1.0),0.12),"Tube radius taper matched")
	expect(_build(fixture,{"coverage":true}).is_empty() and _build(fixture,{"adaptive":true,"coverage":1}).is_empty(),"Reject invalid coverage mode")
	expect(before==var_to_bytes(fixture),"Coverage source unchanged")

func _canonical() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(DNA.new()),"Canonical actual body"):
		model.free()
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var canonical := Roots.new()
	if not expect(canonical.load_canonical(body.mesh),"Canonical roots"):
		model.free()
		return
	var fitted: Dictionary = canonical.evaluate(body)
	var guides: Dictionary[int,PackedVector3Array] = {}
	var labels: Dictionary = {}
	for id: int in fitted.positions.size():
		var normal: Vector3 = fitted.normals[id]
		var tangent: Vector3 = Vector3.FORWARD-normal*normal.dot(Vector3.FORWARD)
		var lay: Vector3 = (normal*0.45+tangent).normalized()
		var line := PackedVector3Array()
		for row: int in 12:
			var f: float = float(row)/11.0
			line.append(fitted.positions[id]+lay*0.08*f+normal*0.015*sin(f*PI))
		guides[id] = line
		labels[id] = 768 if id%17==0 else 0
	var sampler := Samples.new()
	var count: int = 98304 if "--max" in OS.get_cmdline_user_args() else 24576
	if not expect(sampler.configure(body.mesh,fitted.positions,count),"Independent anatomical roots"):
		model.free()
		return
	var samples: Dictionary = sampler.evaluate(body)
	var expanded: Dictionary = Strands.expand(samples,fitted.positions,fitted.normals,guides,{})
	if not expect(not expanded.is_empty() and expanded.curves.size()==count,"Actual expanded strands"):
		model.free()
		return
	var fixture: Dictionary = {"strands":expanded,"normals":samples.normals,"labels":labels}
	var result: Dictionary = _build(fixture)
	if _verify_partition(result,fixture,"canonical"):
		expect(result.consumed_ids.size()>count/20 and result.metrics.covered_texels>0,"Real groom has eligible meaningful core")
		if result.mesh!=null:
			_verify_atlas(result)
		var adapted: Dictionary = _build(fixture,{"adaptive":true})
		if _verify_partition(adapted,fixture,"canonical adaptive"):
			var baseline_ids: Dictionary = {}
			for id: int in result.consumed_ids:
				baseline_ids[id] = true
			for id: int in adapted.consumed_ids:
				baseline_ids.erase(id)
			expect(baseline_ids.is_empty(),"Adaptive retains every original consumed source")
			expect(adapted.metrics.rescued_parents>0 and adapted.metrics.rescued_consumed>0 and adapted.metrics.consumed==result.metrics.consumed+adapted.metrics.rescued_consumed,"Master rescue increases represented sources exactly")
			expect(adapted.metrics.card_count==result.metrics.card_count+adapted.metrics.rescued_cards and adapted.metrics.card_count<=adapted.metrics.atlas_card_cap and adapted.metrics.max_split_depth<=Core.ADAPTIVE_MAX_DEPTH and adapted.metrics.adaptive_fit_attempts<=result.metrics.rejected*6,"Bounded depth, fit attempts and atlas")
			if adapted.mesh!=null:
				_verify_atlas(adapted)
	var covered: Dictionary = _build(fixture,{"adaptive":true,"coverage":true})
	if _verify_partition(covered,fixture,"canonical coverage"):
		expect(covered.metrics.inner_sources+covered.metrics.middle_sources==covered.metrics.consumed,"Canonical coverage tier accounting")
		expect(covered.metrics.coverage_rejected_fits>0,"Canonical edge-on fits rejected")
		expect(covered.metrics.card_count<=covered.metrics.atlas_card_cap,"Coverage atlas bounded")
	model.free()

func _run() -> void:
	_synthetic()
	_adaptive()
	_coverage()
	_canonical()
	print("Human groom scalp core: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
