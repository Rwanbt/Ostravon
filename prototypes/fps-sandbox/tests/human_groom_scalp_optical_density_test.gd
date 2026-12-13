extends SceneTree

const Density = preload("res://systems/character/groom/rendering/scalp_optical_density.gd")
const Flow = preload("res://systems/character/groom/rendering/scalp_flow_expansion.gd")
const Field = preload("res://systems/character/groom/rendering/scalp_flow_field.gd")
const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Anatomical = preload("res://systems/character/groom/curves/anatomical_groom.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Clump = preload("res://systems/character/groom/rendering/scalp_micro_clump.gd")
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

func _line(a: Vector3,b: Vector3,segments: int = 1) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i: int in range(segments+1):
		points.append(a.lerp(b,float(i)/segments))
	return points

func _decode(volume: Dictionary,coord: Vector3i) -> float:
	var n: Vector3i = volume.resolution
	if coord.x<0 or coord.y<0 or coord.z<0 or coord.x>=n.x or coord.y>=n.y or coord.z>=n.z:
		return 0.0
	return volume.slices[coord.z].get_pixel(coord.x,coord.y).r*volume.density_scale

## Same center convention as a linearly filtered sampler3D; an explicit
## outside guard is necessary before sampling a clamp-to-edge texture.
func _sample(volume: Dictionary,point: Vector3) -> float:
	var uvw: Vector3 = (point-volume.bounds_min)/volume.bounds_size
	if uvw.x<0.0 or uvw.y<0.0 or uvw.z<0.0 or uvw.x>1.0 or uvw.y>1.0 or uvw.z>1.0:
		return 0.0
	var grid: Vector3 = uvw*Vector3(volume.resolution)-Vector3.ONE*0.5
	var base := Vector3i(grid.floor())
	var fraction: Vector3 = grid-Vector3(base)
	var value: float = 0.0
	for z: int in 2:
		for y: int in 2:
			for x: int in 2:
				var weight: float = (fraction.x if x else 1.0-fraction.x)*(fraction.y if y else 1.0-fraction.y)*(fraction.z if z else 1.0-fraction.z)
				value += weight*_decode(volume,base+Vector3i(x,y,z))
	return value

func _verify(volume: Dictionary,expected_count: int,label: String, expect_unclipped: bool = true) -> bool:
	if not expect(not volume.is_empty(),label+" valid volume"):
		return false
	var n: int = volume.resolution.x
	expect(volume.strands==expected_count and volume.resolution==Vector3i(n,n,n) and volume.slices.size()==n,label+" dimensions and strand count")
	expect(volume.bounds_min.is_finite() and volume.bounds_size.is_finite() and volume.bounds_size.is_equal_approx(Vector3.ONE*volume.cell_size_m*n),label+" isotropic bounds")
	expect(volume.mass_relative_error<0.00001,label+" conserved deposited optical mass")
	expect(volume.coverage>0.0 and volume.coverage<1.0,label+" bounded occupied coverage")
	expect(volume.samples<=Density.MAX_SAMPLES,label+" bounded quadrature work")
	if expect_unclipped:
		expect(volume.clipped_voxels==0 and volume.encoded_mass_relative_error<0.003,label+" half encoding retains optical mass")
	var sum: float = 0.0
	var count: int = 0
	var boundary_max: float = 0.0
	for z: int in n:
		var slice: Image = volume.slices[z]
		expect(slice.get_format()==Image.FORMAT_RH and slice.get_width()==n and slice.get_height()==n and not slice.has_mipmaps(),label+" linear half-float slice")
		var bytes: PackedByteArray = slice.get_data()
		for y: int in n:
			for x: int in n:
				var tau: float = bytes.decode_half((x+y*n)*2)*volume.density_scale
				expect(is_finite(tau) and tau>=0.0 and tau<=volume.density_scale,label+" finite encoded voxel")
				sum += tau
				count += int(tau>0.0)
				if x==0 or y==0 or z==0 or x==n-1 or y==n-1 or z==n-1:
					boundary_max = maxf(boundary_max,tau)
	expect(absf(sum*volume.cell_size_m*volume.cell_size_m-volume.encoded_mass_m2)<0.00000001,label+" decoded mass agrees")
	expect(count==volume.occupied_voxels and boundary_max==0.0,label+" occupied count and zero boundary")
	expect(_sample(volume,volume.bounds_min-Vector3.ONE*volume.cell_size_m)==0.0 and _sample(volume,volume.bounds_min+volume.bounds_size+Vector3.ONE*volume.cell_size_m)==0.0,label+" outside zero")
	print("DENSITY ",label," mass=",volume.optical_mass_m2," deposited error=",volume.mass_relative_error," encoded error=",volume.encoded_mass_relative_error," coverage=",volume.coverage," occupied=",volume.occupied_voxels," peak tau=",volume.max_optical_depth," clipped=",volume.clipped_voxels," cell mm=",volume.cell_size_m*1000.0," samples=",volume.samples," validate_ms=",volume.validate_ms," deposit_ms=",volume.deposit_ms," encode_ms=",volume.encode_ms," bake_ms=",volume.bake_ms)
	return true

func _difference(a: Dictionary,b: Dictionary) -> float:
	var numerator: float = 0.0
	var denominator: float = 0.0
	for z: int in a.resolution.z:
		var first: PackedByteArray = a.slices[z].get_data()
		var second: PackedByteArray = b.slices[z].get_data()
		for offset: int in range(0,first.size(),2):
			var va: float = first.decode_half(offset)
			var vb: float = second.decode_half(offset)
			numerator += absf(va-vb)
			denominator += va
	return numerator/maxf(denominator,0.00000001)

func _synthetic() -> void:
	var start := Vector3(0,1.5,0)
	var end := Vector3(0.06,1.62,0.03)
	var source: Dictionary = {0:_line(start,end)}
	var options: Dictionary = {"resolution":32,"create_texture":false}
	var result: Dictionary = Density.bake(source,{},RADIUS,1.0,options)
	if not _verify(result,1,"synthetic"):
		return
	var expected_mass: float = start.distance_to(end)*2.0*RADIUS*0.86
	expect(absf(result.optical_mass_m2-expected_mass)<0.000000000001,"Analytic tapered projected area")
	expect(result.texture==null,"CPU-only optional texture")
	var split: Dictionary = Density.bake({0:_line(start,end,32)},{},RADIUS,1.0,options)
	if expect(not split.is_empty(),"Subdivided line"):
		var difference: float = _difference(result,split)
		print("DENSITY subdivision L1 relative=",difference," mass error=",absf(split.optical_mass_m2/result.optical_mass_m2-1.0))
		expect(result.bounds_min==split.bounds_min and result.bounds_size==split.bounds_size and result.samples==split.samples and difference<0.002,"Collinear subdivision invariant distribution")
	var midpoint: Vector3 = start.lerp(end,0.5)
	expect(_sample(result,midpoint)>0.0 and _sample(result,midpoint+Vector3.RIGHT*0.02)==0.0,"Actual centerline occupied, distant voxel empty")
	var scaled: Dictionary = Density.bake(source,{0:0.5},RADIUS,2.0,options)
	expect(not scaled.is_empty() and _difference(result,scaled)==0.0,"Width and visual scale equivalent")
	var wide: Dictionary = Density.bake(source,{},RADIUS*2.0,1.0,options)
	expect(not wide.is_empty() and absf(wide.optical_mass_m2/result.optical_mass_m2-2.0)<0.000001 and absf(wide.max_optical_depth/result.max_optical_depth-2.0)<0.000001,"Radius scales optical mass and peak linearly")
	var cluster: Dictionary = {}
	for id: int in 32:
		cluster[id] = source[0]
	var dense: Dictionary = Density.bake(cluster,{},RADIUS,1.0,options)
	if expect(not dense.is_empty(),"Dense cluster"):
		expect(dense.bounds_min==result.bounds_min and dense.bounds_size==result.bounds_size and absf(dense.optical_mass_m2/result.optical_mass_m2-32.0)<0.000001,"Dense cluster mass scaling at fixed bounds")
		expect(_sample(dense,midpoint)>_sample(result,midpoint)*10.0,"Dense cluster higher local extinction")
		_verify(dense,32,"cluster",false)
	var clipped: Dictionary = {}
	for id: int in 512:
		clipped[id] = source[0]
	var saturation: Dictionary = Density.bake(clipped,{},0.00015,4.0,options)
	expect(not saturation.is_empty() and saturation.clipped_voxels>0 and saturation.encoded_mass_m2<saturation.deposited_mass_m2 and saturation.mass_relative_error<0.00001,"Saturation explicitly counted; deposited mass conserved")
	var low: Dictionary = Density.bake(source,{},RADIUS,1.0,{"resolution":8})
	var high: Dictionary = Density.bake(source,{},RADIUS,1.0,{"resolution":64,"create_texture":false})
	expect(not low.is_empty() and low.texture is ImageTexture3D and low.texture.get_width()==8 and low.texture.get_height()==8 and low.texture.get_depth()==8,"Texture resource dimensions in dummy renderer")
	expect(not high.is_empty() and high.mass_relative_error<0.00001,"Max resolution conserves mass")
	expect(Density.bake({}, {},RADIUS).is_empty(),"Reject empty curves")
	expect(Density.bake(source,{},NAN).is_empty(),"Reject nonfinite radius")
	expect(Density.bake(source,{},RADIUS,0.5).is_empty(),"Reject invalid scale")
	expect(Density.bake(source,{0:0.1},RADIUS).is_empty() and Density.bake(source,{1:1.0},RADIUS).is_empty(),"Reject invalid widths")
	expect(Density.bake(source,{},RADIUS,1.0,{"resolution":65}).is_empty() and Density.bake(source,{},RADIUS,1.0,{"resolution":48.5}).is_empty(),"Reject invalid resolution")
	expect(Density.bake(source,{},RADIUS,1.0,{"unknown":true}).is_empty(),"Reject unknown options")
	expect(Density.bake({0:PackedVector3Array([start,start])},{},RADIUS).is_empty(),"Reject degenerate edge")
	expect(Density.bake({0:PackedVector3Array([start,Vector3(INF,0,0)])},{},RADIUS).is_empty(),"Reject nonfinite point")
	expect(Density.bake({0:_line(start,start+Vector3.UP*2.0)},{},RADIUS).is_empty(),"Reject excessive length")
	expect(Density.bake({0:source[0],1:_line(start+Vector3.RIGHT*3.0,end+Vector3.RIGHT*3.0)},{},RADIUS).is_empty(),"Reject oversized bounds")
	expect(Density.bake(source,{},RADIUS,1.0,{"adaptive_resolution":1}).is_empty(),"Reject invalid adaptive flag")
	var adaptive: Dictionary = Density.bake(source,{},RADIUS,1.0,options.merged({"adaptive_resolution":true}))
	expect(not adaptive.is_empty() and not adaptive.resolution_reduced and adaptive.requested_resolution==32 and adaptive.requested_samples==result.samples and _difference(result,adaptive)==0.0,"Adaptive option retains valid grid byte-for-byte")
	var lengths := PackedFloat64Array([0.11,0.12,0.09,0.12])
	var extent: float = 0.2
	var budget: int = Density._sample_count(lengths,extent,40)
	var plan: Dictionary = Density._sample_plan(lengths,extent,48,true,budget)
	expect(not plan.is_empty() and plan.resolution==40 and plan.requested_samples>budget and Density._sample_count(lengths,extent,41)>budget,"Choose largest admissible resolution by exact counts")
	expect(Density._sample_plan(lengths,extent,48,false,budget).is_empty(),"Strict grid retains previous rejection")
	expect(Density._sample_plan(lengths,extent,48,true,1).is_empty(),"Reject when even minimum resolution exceeds cap")
	var reordered: Dictionary = {1:_line(start+Vector3.RIGHT*0.003,end+Vector3.RIGHT*0.003),0:source[0]}
	var ordered: Dictionary = {0:source[0],1:reordered[1]}
	var a: Dictionary = Density.bake(ordered,{},RADIUS,1.0,options)
	var b: Dictionary = Density.bake(reordered,{},RADIUS,1.0,options)
	expect(not a.is_empty() and not b.is_empty() and _difference(a,b)==0.0,"Deterministic order")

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
	var ids: Array[int] = []
	var labels: Dictionary = {}
	for id: int in fitted.positions.size():
		ids.append(id)
		labels[id] = 0 if fitted.positions[id].x<0.0 else 1
	var local: Dictionary = Anatomical.generate(fitted,ids,0.12,0,{"hairline_flow":0.5})
	var surface := Surface.new()
	if not expect(local.size()==ids.size() and surface.fit(body) and surface.prepare_contacts(),"Anatomical guide fixture"):
		model.free()
		return
	var corrected: Dictionary = Clearance.correct(fitted,local,surface)
	if not expect(corrected.size()==ids.size(),"Actual corrected guide geometry"):
		model.free()
		return
	var curves: Dictionary[int,PackedVector3Array] = {}
	for id: int in ids:
		curves[id] = Transform3D(fitted.frames[id],fitted.positions[id])*corrected[id]
	var field := Field.new()
	if not expect(field.configure(fitted.positions,fitted.normals,labels),"Real canonical flow partitions"):
		model.free()
		return
	for count: int in [3072,12288]:
		var sampler := Samples.new()
		if not expect(sampler.configure(body.mesh,fitted.positions,count),"Real independent root sampling"):
			continue
		var samples: Dictionary = sampler.evaluate(body)
		var weights: Dictionary = {}
		for id: int in count:
			var stencil: Dictionary = field.weights(samples.positions[id],samples.normals[id],samples.parents[id])
			if stencil.size()>1:
				weights[id] = stencil
		var expanded: Dictionary = Flow.expand(samples,fitted.positions,fitted.normals,curves,{},weights,{"strength":0.5,"labels":labels})
		if not expect(not expanded.is_empty() and expanded.curves.size()==count and expanded.blended>0,"Real flow-expanded strands"):
			continue
		var clumped: Dictionary = Clump.apply(expanded,samples.positions,labels,0.75,0.006,0.2)
		if not expect(not clumped.is_empty() and clumped.clump_changed>0,"Actual micro-clumped strands"):
			continue
		var original: Dictionary = clumped.curves.duplicate(true)
		var widths: Dictionary = clumped.width_scales.duplicate(true)
		var result: Dictionary = Density.bake(clumped.curves,clumped.width_scales,RADIUS)
		if _verify(result,count,str(count)+" real"):
			expect(result.texture is ImageTexture3D and result.texture.get_depth()==48,"Real volume texture descriptor")
			expect(clumped.curves==original and clumped.width_scales==widths,"Source geometry unchanged")
			expect(result.optical_mass_m2>0.0 and result.max_optical_depth>0.0,"Real optical mass")
			# Check actual geometry lies inside the padded box.
			var inside: bool = true
			for id: int in clumped.curves:
				for point: Vector3 in clumped.curves[id]:
					var uvw: Vector3 = (point-result.bounds_min)/result.bounds_size
					if uvw[uvw.min_axis_index()]<=0.0 or uvw[uvw.max_axis_index()]>=1.0:
						inside = false
			expect(inside,"All actual centerlines contained")
	model.free()

func _run() -> void:
	_synthetic()
	_canonical()
	print("Human groom scalp optical density: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
