extends SceneTree

const Density = preload("res://systems/character/groom/rendering/scalp_optical_density.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var curves: Dictionary = {}
	var points := PackedVector3Array([Vector3(0,1.5,0),Vector3(0.06,1.62,0.03)])
	for id: int in 512:
		curves[id] = points
	var options: Dictionary = {"resolution":32,"create_texture":false}
	var legacy: Dictionary = Density.bake(curves,{},0.00015,4.0,options)
	if not expect(not legacy.is_empty(),"Dense legacy fixture"):
		quit(1)
		return
	var explicit_legacy: Dictionary = Density.bake(curves,{},0.00015,4.0,options.merged({"hdr_tau":false}))
	expect(_hash(legacy)=="9ebb626d305744b603e0038a040349cc873a9158add60fcab90e420b65a46139","Baseline legacy bytes unchanged (Godot 4.7.2)")
	expect(not explicit_legacy.is_empty() and _hash(legacy)==_hash(explicit_legacy),"Default and explicit legacy identical")
	expect(legacy.density_scale==4.0 and legacy.clipped_voxels>0 and legacy.clipped_mass_fraction>0.8,"Legacy dense saturation preserved")
	var hdr: Dictionary = Density.bake(curves,{},0.00015,4.0,options.merged({"hdr_tau":true}))
	if not expect(not hdr.is_empty(),"HDR dense fixture"):
		quit(1)
		return
	expect(hdr.hdr_tau and hdr.density_scale==hdr.max_optical_depth and hdr.density_scale>4.0,"Global adaptive linear scale")
	expect(hdr.clipped_voxels==0 and hdr.clipped_mass_m2==0.0 and hdr.clipped_mass_fraction==0.0,"No physical clipping")
	expect(hdr.optical_mass_m2==legacy.optical_mass_m2 and hdr.deposited_mass_m2==legacy.deposited_mass_m2 and hdr.bounds_min==legacy.bounds_min and hdr.bounds_size==legacy.bounds_size and hdr.samples==legacy.samples,"Identical deposition and bounds")
	expect(hdr.encoded_mass_relative_error<0.002 and legacy.encoded_mass_relative_error>0.8,"HDR retains optical mass")
	expect(is_equal_approx(hdr.max_encoded_optical_depth,hdr.max_optical_depth),"HDR peak retained")
	var sparse: Dictionary = Density.bake({0:points},{},0.00015,4.0,options.merged({"hdr_tau":true}))
	var sparse_legacy: Dictionary = Density.bake({0:points},{},0.00015,4.0,options)
	expect(not sparse.is_empty() and sparse.density_scale==4.0 and _hash(sparse)==_hash(sparse_legacy),"Unclipped sparse encoding unchanged")
	_verify_voxels(hdr,sparse,512.0)
	expect(Density.bake(curves,{},0.00015,4.0,options.merged({"hdr_tau":1})).is_empty(),"Reject nonbool flag")
	print("HDR_TAU legacy_clipped=",legacy.clipped_voxels," legacy_error=",legacy.encoded_mass_relative_error," hdr_error=",hdr.encoded_mass_relative_error," peak=",hdr.max_optical_depth," legacy_clipped_mass_fraction=",legacy.clipped_mass_fraction)
	print("OPTICAL_HDR_CPU checks=",checks," failures=",failures)
	print("Optical HDR: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _verify_voxels(hdr: Dictionary,sparse: Dictionary,factor: float) -> void:
	var n: int = hdr.resolution.x
	var sum: float = 0.0
	var peak: float = 0.0
	var error: float = 0.0
	var reference_sum: float = 0.0
	var finite: bool = true
	var boundary: float = 0.0
	for z: int in n:
		var slice: Image = hdr.slices[z]
		var bytes: PackedByteArray = slice.get_data()
		var reference: PackedByteArray = sparse.slices[z].get_data()
		expect(slice.get_format()==Image.FORMAT_RH and not slice.has_mipmaps(),"Linear RH slice")
		for i: int in n*n:
			var red: float = bytes.decode_half(i*2)
			var tau: float = red*hdr.density_scale
			var expected: float = reference.decode_half(i*2)*sparse.density_scale*factor
			finite = finite and is_finite(tau) and red>=0.0 and red<=1.0 and tau<=hdr.density_scale
			sum += tau
			peak = maxf(peak,tau)
			error += absf(tau-expected)
			reference_sum += expected
			if z==0 or z==n-1 or i%n==0 or i%n==n-1 or i/n==0 or i/n==n-1:
				boundary = maxf(boundary,tau)
	expect(finite and boundary==0.0,"Finite bounded encoded values and zero outer layer")
	expect(is_equal_approx(sum*hdr.cell_size_m*hdr.cell_size_m,hdr.encoded_mass_m2) and is_equal_approx(peak,hdr.max_encoded_optical_depth),"Decode agrees with metrics")
	expect(error/reference_sum<0.002,"Dense distribution scales linearly relative to sparse")
	# Trilinear sample at asymmetric fractional coordinates: interpolating
	# stored normalized red then decoding equals interpolating physical tau.
	var max_coord := Vector3i.ZERO
	for z: int in n:
		for y: int in n:
			for x: int in n:
				if hdr.slices[z].get_pixel(x,y).r==1.0:
					max_coord = Vector3i(x,y,z)
	var base: Vector3i = max_coord-Vector3i.ONE
	var frac := Vector3(0.37,0.61,0.83)
	var red_sum: float = 0.0
	var tau_sum: float = 0.0
	var sparse_sum: float = 0.0
	for z: int in 2:
		for y: int in 2:
			for x: int in 2:
				var c: Vector3i = base+Vector3i(x,y,z)
				var w: float = (frac.x if x else 1.0-frac.x)*(frac.y if y else 1.0-frac.y)*(frac.z if z else 1.0-frac.z)
				var red: float = hdr.slices[c.z].get_pixel(c.x,c.y).r
				red_sum += red*w
				tau_sum += red*hdr.density_scale*w
				sparse_sum += sparse.slices[c.z].get_pixel(c.x,c.y).r*sparse.density_scale*factor*w
	expect(tau_sum>4.0 and is_equal_approx(red_sum*hdr.density_scale,tau_sum),"Linear filtering commutes with adaptive decode above legacy cap")
	expect(absf(tau_sum/sparse_sum-1.0)<0.002,"Interpolated dense extinction scales linearly")

func _hash(volume: Dictionary) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	for slice: Image in volume.slices:
		context.update(slice.get_data())
	return context.finish().hex_encode()

func expect(ok: bool,message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok
