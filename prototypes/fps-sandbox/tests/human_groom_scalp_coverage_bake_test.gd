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
	expect(Bake.bake(mesh,triangles,weights,{0:curve},{},{"pad_uv":1}).is_empty(),"Reject invalid UV padding option")
	var invalid: PackedVector3Array = weights.duplicate()
	invalid[0] = Vector3(NAN,0,1)
	expect(Bake.bake(mesh,triangles,invalid,{0:curve},{},CPU).is_empty(),"Reject nonfinite barycentrics")
	var invalid_tri: PackedInt32Array = triangles.duplicate()
	invalid_tri[0] = 100
	expect(Bake.bake(mesh,invalid_tri,weights,{0:curve},{},CPU).is_empty(),"Reject nonexistent face binding")

func _direction_fixture(direction: Vector3) -> Dictionary:
	var triangles := PackedInt32Array()
	var weights := PackedVector3Array()
	var curves: Dictionary = {}
	var normals := PackedVector3Array()
	for z: int in 21:
		for x: int in 21:
			var u: float = 0.25+float(x)*0.025
			var v: float = 0.25+float(z)*0.025
			var point := Vector3(-0.04+0.08*u,1.66,0.01+0.08*v)
			var id: int = weights.size()
			if u+v<=1.0:
				triangles.append_array(PackedInt32Array([0,1,2]))
				weights.append(Vector3(maxf(0.0,1.0-u-v),u,v))
			else:
				triangles.append_array(PackedInt32Array([1,3,2]))
				weights.append(Vector3(1.0-v,maxf(0.0,u+v-1.0),1.0-u))
			curves[id] = PackedVector3Array([point,point+direction*0.004,point+direction*0.03])
			normals.append(Vector3.UP)
	return {"triangles":triangles,"weights":weights,"curves":curves,"normals":normals}

func _direction_bake(mesh: ArrayMesh, data: Dictionary, options: Dictionary = {}) -> Dictionary:
	var settings: Dictionary = {"directional":true,"create_texture":false}
	settings.merge(options,true)
	return Bake.bake(mesh,data.triangles,data.weights,data.curves,{},settings)

func _gradients(image: Image) -> Vector2:
	var bytes: PackedByteArray = image.get_data()
	var size: int = image.get_width()
	var energy := Vector2.ZERO
	for y: int in range(220,292):
		for x: int in range(220,292):
			var index: int = y*size+x
			var dx: float = float(bytes[index+1])-bytes[index]
			var dy: float = float(bytes[index+size])-bytes[index]
			energy += Vector2(dx*dx,dy*dy)
	return energy

func _difference(a: Image,b: Image) -> float:
	var first: PackedByteArray = a.get_data()
	var second: PackedByteArray = b.get_data()
	var sum: float = 0.0
	for i: int in first.size():
		sum += absf(float(first[i])-second[i])
	return sum/maxi(1,first.size()-first.count(0))

## Identical physical patch on two distinct, mirrored UV islands. This
## deliberately isolates atlas orientation from the metric tangent pattern.
func _verify_uv_islands(fixture: Dictionary) -> void:
	var arrays: Array = _mesh(false).surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	vertices.append_array(vertices.duplicate())
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([
		Vector2(0.0625,0.3125),Vector2(0.4375,0.3125),Vector2(0.0625,0.6875),Vector2(0.4375,0.6875),
		Vector2(0.9375,0.3125),Vector2(0.5625,0.3125),Vector2(0.9375,0.6875),Vector2(0.5625,0.6875)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2,1,3,2,4,5,6,5,7,6])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var result: Dictionary = _direction_bake(mesh,fixture)
	if not expect(not result.is_empty(),"Mirrored UV islands fixture"):
		return
	var pixels: PackedByteArray = result.detail.get_data()
	var error: float = 0.0
	var active: int = 0
	for y: int in range(220,292):
		for x: int in range(92,164):
			var a: int = pixels[y*512+x]
			var b: int = pixels[y*512+511-x]
			error += absf(float(a)-b)
			active += int(a>0)
	error /= maxi(active,1)
	print("DIRECTION mirrored UV islands mean byte error=",error," active=",active)
	expect(active>1000 and error<0.25,"Same physical patch gives same detail across mirrored UV islands")

func _directional() -> void:
	var mesh: ArrayMesh = _mesh(false)
	var x_fixture: Dictionary = _direction_fixture(Vector3(1,0.3,0).normalized())
	var z_fixture: Dictionary = _direction_fixture(Vector3(0,0.3,1).normalized())
	var x_bake: Dictionary = _direction_bake(mesh,x_fixture)
	var z_bake: Dictionary = _direction_bake(mesh,z_fixture)
	if not expect(not x_bake.is_empty() and not z_bake.is_empty(),"Both directional bakes valid"):
		return
	var legacy: Dictionary = Bake.bake(mesh,x_fixture.triangles,x_fixture.weights,x_fixture.curves,{},CPU)
	expect(not legacy.has("detail") and not legacy.has("detail_texture"),"Default API unchanged")
	expect(legacy.coverage.get_data()==x_bake.coverage.get_data() and legacy.mask.get_data()==x_bake.mask.get_data() and legacy.coverage.get_data()==z_bake.coverage.get_data(),"Coverage exactly invariant to direction and option")
	expect(x_bake.detail.get_format()==Image.FORMAT_R8 and not x_bake.detail.has_mipmaps() and x_bake.detail_texture==null,"Linear optional detail image")
	var x_energy: Vector2 = _gradients(x_bake.detail)
	var z_energy: Vector2 = _gradients(z_bake.detail)
	print("DIRECTION gradient energies X ",x_energy," Z ",z_energy," ratios ",x_energy.y/maxf(1.0,x_energy.x)," ",z_energy.x/maxf(1.0,z_energy.y))
	expect(x_energy.y>x_energy.x*2.0 and z_energy.x>z_energy.y*2.0,"Metric grooves align with both rotated tangents")
	var transformed: Dictionary = x_fixture.duplicate(true)
	var morph := Basis(Vector3.FORWARD,0.37)
	var head := Basis(Vector3(1,2,3).normalized(),0.74)
	for id: int in transformed.curves:
		var line: PackedVector3Array = transformed.curves[id]
		for point: int in line.size():
			line[point] = head*(morph*line[point])+Vector3(0.1,0.2,0.3)
		transformed.curves[id] = line
		transformed.normals[id] = head*(morph*Vector3.UP)
	var posed: Dictionary = _direction_bake(mesh,transformed,{"root_normals":transformed.normals,"head_inverse":head.inverse(),"create_texture":true})
	if expect(not posed.is_empty(),"Head and morph transport bake"):
		var error: float = _difference(x_bake.detail,posed.detail)
		print("DIRECTION pose transport mean byte error=",error)
		expect(error<0.25 and posed.coverage.get_data()==legacy.coverage.get_data(),"Head and normal transport restore neutral pattern")
		expect(posed.detail_texture is ImageTexture and posed.detail_texture.get_width()==512,"Optional detail texture")
	var repeated: Dictionary = _direction_bake(mesh,x_fixture,{"root_normals":x_fixture.normals})
	expect(not repeated.is_empty() and repeated.detail.get_data()==x_bake.detail.get_data(),"Determinism and explicit neutral normal agree with fallback")
	_verify_uv_islands(x_fixture)
	var upright: Dictionary = _direction_bake(mesh,_direction_fixture(Vector3.UP))
	expect(not upright.is_empty() and upright.metrics.detail_texels==0 and upright.metrics.directional_roots==0,"Upright normal-only fallback emits no arbitrary direction")
	var mixed: Dictionary = x_fixture.duplicate(true)
	for id: int in x_fixture.curves:
		var original: PackedVector3Array = x_fixture.curves[id]
		mixed.triangles.append_array(x_fixture.triangles.slice(id*3,id*3+3))
		mixed.weights.append(x_fixture.weights[id])
		var root_point: Vector3 = original[0]
		mixed.curves[id+x_fixture.curves.size()] = PackedVector3Array([root_point,root_point+Vector3(-1,0.3,0).normalized()*0.03])
	var conflicting: Dictionary = _direction_bake(mesh,mixed)
	expect(not conflicting.is_empty() and conflicting.metrics.directional_roots==mixed.curves.size() and conflicting.metrics.detail_texels==0,"Opposing tangents cancel rather than picking a direction")
	var overlap: Dictionary = _direction_bake(_mesh(true),x_fixture)
	if expect(not overlap.is_empty(),"Overlap detail fixture"):
		_verify_detail_mask(overlap,"synthetic overlap")
		expect(overlap.detail.get_pixel(256,251).r==0.0,"Non-scalp UV overlap has no detail")
	expect(_direction_bake(mesh,x_fixture,{"directional":1}).is_empty(),"Reject nonboolean directional option")
	expect(_direction_bake(mesh,x_fixture,{"root_normals":PackedVector3Array([Vector3.UP])}).is_empty(),"Reject wrong normal count")
	var bad_normals: PackedVector3Array = x_fixture.normals.duplicate()
	bad_normals[0] = Vector3(NAN,1,0)
	expect(_direction_bake(mesh,x_fixture,{"root_normals":bad_normals}).is_empty(),"Reject nonfinite posed normal")
	expect(_direction_bake(mesh,x_fixture,{"head_inverse":Basis.from_scale(Vector3(2,1,1))}).is_empty(),"Reject nonrotation head inverse")

func _verify_detail_mask(result: Dictionary,label: String) -> void:
	var detail: PackedByteArray = result.detail.get_data()
	var coverage: PackedByteArray = result.coverage.get_data()
	var count: int = 0
	var outside: int = 0
	for i: int in detail.size():
		count += int(detail[i]>0)
		outside += int(detail[i]>0 and coverage[i]==0)
	expect(outside==0 and count==result.metrics.detail_texels and count>0,label+" bounded detail support matches coverage")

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
		var normal: Vector3 = fitted.normals[id]
		var tangent: Vector3 = Vector3.FORWARD-normal*normal.dot(Vector3.FORWARD)
		var lay: Vector3 = (normal*0.45+tangent).normalized()
		for step: int in 8:
			line.append(fitted.positions[id]+lay*(0.1*step/7.0))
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
		var directional: Dictionary = Bake.bake(body.mesh,sampler.triangles,sampler.weights,expanded.curves,expanded.width_scales,{"directional":true,"root_normals":samples.normals,"create_texture":false})
		if expect(not directional.is_empty(),"Canonical actual expanded directional bake"):
			print("DIRECTION canonical ",directional.metrics)
			expect(directional.coverage.get_data()==full.coverage.get_data() and directional.mask.get_data()==full.mask.get_data(),"Canonical coverage invariant")
			expect(directional.metrics.directional_roots>count/2 and directional.metrics.detail_texels>100,"Actual root lay produces detail")
			_verify_detail_mask(directional,"canonical")
			_verify_outside(body.mesh,directional.detail)
			var padded: Dictionary = Bake.bake(body.mesh,sampler.triangles,sampler.weights,expanded.curves,expanded.width_scales,{"directional":true,"root_normals":samples.normals,"create_texture":false,"pad_uv":true})
			if expect(not padded.is_empty(),"Canonical UV padding"):
				expect(padded.metrics.padded_raster_texels>0 and padded.metrics.mask_texels>directional.metrics.mask_texels,"Padding expands usable seam support")
				var old_pixels: PackedByteArray = directional.coverage.get_data()
				var padded_pixels: PackedByteArray = padded.coverage.get_data()
				var old_mask: PackedByteArray = directional.mask.get_data()
				var changed: int = 0
				for index: int in old_mask.size():
					if old_mask[index]>0 and old_pixels[index]!=padded_pixels[index]:
						changed += 1
				expect(changed==0,"Padding preserves coverage on all previously safe texels")
				_verify_detail_mask(padded,"canonical padded")
				_verify_outside(body.mesh,padded.coverage)
				_verify_outside(body.mesh,padded.detail)
				print("PADDED canonical ",padded.metrics)
		var high: Dictionary = Bake.bake(body.mesh,sampler.triangles,sampler.weights,sparse,widths,{"resolution":1024})
		if _verify(high,"canonical 1024"):
			expect(high.texture is ImageTexture and high.texture.get_width()==1024,"Texture creation without GPU")
			_verify_outside(body.mesh,high.coverage)
			var high_detail: Dictionary = Bake.bake(body.mesh,sampler.triangles,sampler.weights,sparse,widths,{"directional":true,"resolution":1024,"root_normals":samples.normals,"create_texture":false})
			if expect(not high_detail.is_empty(),"Canonical 1024 directional bake"):
				print("DIRECTION canonical 1024 ",high_detail.metrics)
				expect(high_detail.coverage.get_data()==high.coverage.get_data(),"1024 coverage invariant")
				_verify_detail_mask(high_detail,"canonical 1024")
				_verify_outside(body.mesh,high_detail.detail)
				var high_padded: Dictionary = Bake.bake(body.mesh,sampler.triangles,sampler.weights,expanded.curves,expanded.width_scales,{"resolution":1024,"directional":true,"root_normals":samples.normals,"create_texture":false,"pad_uv":true})
				if expect(not high_padded.is_empty(),"1024 padded actual source"):
					expect(high_padded.metrics.mask_texels>high.metrics.mask_texels and high_padded.metrics.padded_raster_texels>0,"1024 seam expansion")
					_verify_detail_mask(high_padded,"canonical 1024 padded")
					_verify_outside(body.mesh,high_padded.coverage)
					_verify_outside(body.mesh,high_padded.detail)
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
	_directional()
	_canonical()
	print("Human groom scalp coverage bake: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
