extends SceneTree

const Bake = preload("res://systems/character/groom/rendering/scalp_coverage_bake.gd")
const Mask = preload("res://systems/character/groom/anatomy/scalp_mask.gd")
const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Strands = preload("res://systems/character/groom/rendering/scalp_strand_expansion.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const CPU: Dictionary = {"create_texture":false}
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

func _mesh(overlap: bool) -> ArrayMesh:
	var vertices := PackedVector3Array([Vector3(-0.04,1.66,0.01),Vector3(0.04,1.66,0.01),Vector3(-0.04,1.66,0.09),Vector3(0.04,1.66,0.09)])
	var uv := PackedVector2Array([Vector2(0.2,0.2),Vector2(0.8,0.2),Vector2(0.2,0.8),Vector2(0.8,0.8)])
	var indices := PackedInt32Array([0,1,2,1,3,2])
	if overlap:
		vertices.append_array(PackedVector3Array([Vector3(-0.01,1.1,0),Vector3(0.01,1.1,0),Vector3(0,1.1,0.01)]))
		uv.append_array(PackedVector2Array([Vector2(0.45,0.45),Vector2(0.55,0.45),Vector2(0.5,0.55)]))
		indices.append_array(PackedInt32Array([4,5,6]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func _verify(result: Dictionary, label: String) -> bool:
	if not expect(not result.is_empty(),label+" valid result"):
		return false
	var image: Image = result.coverage
	var mask: Image = result.mask
	expect(image.get_format()==Image.FORMAT_R8 and not image.has_mipmaps() and image.get_width()==result.metrics.resolution,label+" linear R8")
	var data: PackedByteArray = image.get_data()
	var allowed: PackedByteArray = mask.get_data()
	var outside: int = 0
	var max_value: int = 0
	var covered: int = 0
	for i: int in data.size():
		if allowed[i]==0 and data[i]>0:
			outside += 1
		max_value = maxi(max_value,data[i])
		covered += int(data[i]>0)
	expect(outside==0 and max_value<=roundi(Bake.MAX_COVERAGE*255),label+" no coverage outside mask or opaque texels")
	expect(covered==result.metrics.covered_texels and allowed.count(255)==result.metrics.mask_texels,label+" metrics match actual texels")
	print("COVERAGE ",label," ",result.metrics)
	return true

func _synthetic() -> void:
	var mesh: ArrayMesh = _mesh(true)
	var triangles := PackedInt32Array([0,1,2,0,1,2])
	var weights := PackedVector3Array([Vector3(0.5,0.25,0.25),Vector3(0.5,0.25,0.25)])
	var curve := PackedVector3Array([Vector3(-0.02,1.66,0.03),Vector3(-0.02,1.72,0.03)])
	var one: Dictionary = Bake.bake(mesh,triangles,weights,{0:curve},{},CPU)
	if not _verify(one,"synthetic sparse"):
		return
	expect(one.metrics.covered_texels>0 and one.metrics.covered_texels<one.metrics.mask_texels/10.0,"Local root support, no uniform scalp")
	expect(one.mask.get_pixel(256,251).r==0.0 and one.mask.get_pixel(128,128).r>0.0,"Overlapping non-scalp UV suppressed")
	expect(one.mask.get_pixel(0,0).r==0.0 and one.coverage.get_pixel(256,251).r==0.0,"Outside and overlap remain zero")
	var two: Dictionary = Bake.bake(mesh,triangles,weights,{0:curve,1:curve},{},CPU)
	expect(not two.is_empty() and two.metrics.mean_coverage>one.metrics.mean_coverage,"More roots increase local density")
	var half: Dictionary = Bake.bake(mesh,triangles,weights,{0:curve},{0:0.5},CPU)
	expect(not half.is_empty() and half.metrics.mean_coverage<one.metrics.mean_coverage,"Finer strand reduces density")
	var again: Dictionary = Bake.bake(mesh,triangles,weights,{1:curve,0:curve},{},CPU)
	expect(not again.is_empty() and again.coverage.get_data()==two.coverage.get_data(),"Stable ID ordering")
	var empty: Dictionary = Bake.bake(mesh,triangles,weights,{}, {},CPU)
	expect(not empty.is_empty() and empty.metrics.covered_texels==0 and empty.mask.get_data()==one.mask.get_data(),"Empty groom gives zero support")
	expect(Bake.bake(mesh,triangles,weights,{2:curve},{},CPU).is_empty(),"Reject invalid root ID")
	expect(Bake.bake(mesh,triangles,weights,{0:PackedVector3Array([Vector3.ZERO,Vector3(INF,0,0)])},{},CPU).is_empty(),"Reject nonfinite curve")
	expect(Bake.bake(mesh,triangles,weights,{0:curve},{0:NAN},CPU).is_empty(),"Reject nonfinite width")
	expect(Bake.bake(mesh,triangles,weights,{0:curve},{},{"resolution":2048}).is_empty(),"Reject excessive resolution")
	var invalid: PackedVector3Array = weights.duplicate()
	invalid[0] = Vector3(NAN,0,1)
	expect(Bake.bake(mesh,triangles,invalid,{0:curve},{},CPU).is_empty(),"Reject nonfinite barycentrics")
	var invalid_tri: PackedInt32Array = triangles.duplicate()
	invalid_tri[0] = 100
	expect(Bake.bake(mesh,invalid_tri,weights,{0:curve},{},CPU).is_empty(),"Reject nonexistent face binding")

func _canonical() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(DNA.new()),"Canonical real body"):
		model.free()
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var canonical := Roots.new()
	if not expect(canonical.load_canonical(body.mesh),"Canonical roots"):
		model.free()
		return
	var fitted: Dictionary = canonical.evaluate(body)
	var guides: Dictionary[int,PackedVector3Array] = {}
	for id: int in fitted.positions.size():
		var line := PackedVector3Array()
		for step: int in 8:
			line.append(fitted.positions[id]+fitted.normals[id]*(0.1*step/7.0))
		guides[id] = line
	var sampler := Samples.new()
	var count: int = 98304 if "--max" in OS.get_cmdline_user_args() else 8192
	if not expect(sampler.configure(body.mesh,fitted.positions,count),"Independent neutral roots"):
		model.free()
		return
	var samples: Dictionary = sampler.evaluate(body)
	var expanded: Dictionary = Strands.expand(samples,fitted.positions,fitted.normals,guides,{})
	if not expect(not expanded.is_empty() and expanded.curves.size()==count,"Actual independent expanded curves"):
		model.free()
		return
	var sparse: Dictionary = {}
	var widths: Dictionary = {}
	for id: int in 256:
		sparse[id] = expanded.curves[id]
		widths[id] = expanded.width_scales[id]
	var first: Dictionary = Bake.bake(body.mesh,sampler.triangles,sampler.weights,sparse,widths,CPU)
	var full: Dictionary = Bake.bake(body.mesh,sampler.triangles,sampler.weights,expanded.curves,expanded.width_scales,CPU)
	if _verify(first,"canonical sparse") and _verify(full,"canonical dense"):
		expect(full.metrics.mean_coverage>first.metrics.mean_coverage and full.metrics.covered_texels>first.metrics.covered_texels,"Actual root density increases coverage")
		expect(full.metrics.mask_texels>100 and full.metrics.covered_texels>0,"Usable canonical scalp UV")
		expect(full.mask.get_data()==first.mask.get_data(),"Neutral anatomy mask independent of groom density")
		_verify_outside(body.mesh,full.coverage)
		var high: Dictionary = Bake.bake(body.mesh,sampler.triangles,sampler.weights,sparse,widths,{"resolution":1024})
		if _verify(high,"canonical 1024"):
			expect(high.texture is ImageTexture and high.texture.get_width()==1024,"Texture creation without GPU")
			_verify_outside(body.mesh,high.coverage)
	model.free()

## Independent probe of actual non-scalp triangles, including bilinear
## neighbors. The returned guard band should prevent non-scalp darkening.
func _verify_outside(mesh: ArrayMesh, coverage: Image) -> void:
	var arrays: Array = mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var pixels: PackedByteArray = coverage.get_data()
	var size: int = coverage.get_width()
	var outside: int = 0
	var tested: int = 0
	for offset: int in range(0,indices.size(),3):
		var a: int = indices[offset]
		var b: int = indices[offset+1]
		var c: int = indices[offset+2]
		for bary: Vector3 in [Vector3(1,0,0),Vector3(0,1,0),Vector3(0,0,1),Vector3(0.333333,0.333333,0.333334),Vector3(0.5,0.5,0),Vector3(0,0.5,0.5),Vector3(0.5,0,0.5)]:
			var point: Vector3 = positions[a]*bary.x+positions[b]*bary.y+positions[c]*bary.z
			if Mask.signed_margin(point)>0.0:
				continue
			tested += 1
			var coord: Vector2 = (uv[a]*bary.x+uv[b]*bary.y+uv[c]*bary.z)*size-Vector2(0.5,0.5)
			var base := Vector2i(coord.floor())
			for dy: int in 2:
				for dx: int in 2:
					outside += int(pixels[clampi(base.x+dx,0,size-1)+clampi(base.y+dy,0,size-1)*size]>0)
	expect(tested>10000 and outside==0,"Independent "+str(tested)+" non-scalp UV probes have zero bilinear support; violations="+str(outside))

func _run() -> void:
	_synthetic()
	_canonical()
	print("Human groom scalp coverage bake: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
