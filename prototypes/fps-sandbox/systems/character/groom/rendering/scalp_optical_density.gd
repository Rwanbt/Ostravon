extends RefCounted
## Render-only isotropic optical-density proxy from pre-mesh centerlines.
## Each voxel stores tau = projected fibre area / cell area, not exact
## directional extinction. The texture's red channel decodes as
## tau=R*density_scale (4 for legacy, adaptive peak for HDR);
## for a path of length ds, use tau*ds/cell_size_m. BODY-local coordinates:
## uvw=(point-bounds_min)/bounds_size; outside [0,1] contributes zero.
## This is not directional visibility or multiple scattering.
const MAX_STRANDS: int = preload("res://systems/character/groom/data/scalp_preview_limits.gd").MAX_ROOTS
const MAX_POINTS: int = 64
const MAX_SAMPLES: int = 4000000
const MAX_EXTENT_M: float = 2.5
const MAX_COORDINATE_M: float = 10.0
const PADDING_M: float = 0.008
const DENSITY_SCALE: float = 4.0
const MIN_EDGE_M: float = 0.000001
const MAX_LENGTH_M: float = 1.000002
const DEFAULT_RESOLUTION: int = 48
const MAX_RESOLUTION: int = 64
const MIN_RESOLUTION: int = 8
## Integral of Volume's deterministic root/tip radius taper over [0,1].
const TAPER_INTEGRAL: float = 0.86

## Options: resolution (integer 8..64), create_texture (bool, default true).
## adaptive_resolution (bool, default false): largest grid within the sample
## cap, preserving the requested resolution exactly when it already fits.
## hdr_tau (bool, default false): linear half-float encoding with a global
## decode scale >=4, large enough to retain the peak without clipping.
## Missing widths default to 1, provided widths must be in [.25,1].
## Empty curves or invalid/oversize input return {} atomically.
static func bake(curves: Dictionary, width_scales: Dictionary, radius: float, visual_scale: float = 1.0, options: Dictionary = {}) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	if not _range(radius,0.00001,0.00015) or not _range(visual_scale,1.0,4.0):
		return {}
	if curves.is_empty() or curves.size()>MAX_STRANDS or width_scales.size()>curves.size():
		return {}
	for key: Variant in options:
		if key not in ["resolution","create_texture","adaptive_resolution","hdr_tau"]:
			return {}
	var resolution: Variant = options.get("resolution",DEFAULT_RESOLUTION)
	var make_texture: Variant = options.get("create_texture",true)
	var adaptive: Variant = options.get("adaptive_resolution",false)
	var hdr: Variant = options.get("hdr_tau",false)
	if not resolution is int or resolution<MIN_RESOLUTION or resolution>MAX_RESOLUTION or not make_texture is bool or not adaptive is bool or not hdr is bool:
		return {}
	for id: Variant in width_scales:
		if not id is int or not curves.has(id) or not _range(width_scales[id],0.25,1.0):
			return {}
	var ids: Array[int] = []
	for id: Variant in curves:
		if not id is int or id<0 or id>=MAX_STRANDS or not curves[id] is PackedVector3Array:
			return {}
		ids.append(id)
	ids.sort()
	var lengths := PackedFloat64Array()
	lengths.resize(ids.size())
	var minimum := Vector3(INF,INF,INF)
	var maximum := Vector3(-INF,-INF,-INF)
	var optical_mass: float = 0.0
	var line_length: float = 0.0
	var diameter: float = 2.0*radius*visual_scale
	for index: int in ids.size():
		var id: int = ids[index]
		var points: PackedVector3Array = curves[id]
		if points.size()<2 or points.size()>MAX_POINTS:
			return {}
		var length: float = 0.0
		for i: int in points.size():
			var point: Vector3 = points[i]
			if not point.is_finite() or point.abs()[point.abs().max_axis_index()]>MAX_COORDINATE_M:
				return {}
			minimum = minimum.min(point)
			maximum = maximum.max(point)
			if i>0:
				var edge: float = point.distance_to(points[i-1])
				if not is_finite(edge) or edge<MIN_EDGE_M:
					return {}
				length += edge
		if length>MAX_LENGTH_M:
			return {}
		lengths[index] = length
		line_length += length
		optical_mass += length*diameter*float(width_scales.get(id,1.0))*TAPER_INTEGRAL
	var extent: Vector3 = maximum-minimum
	var longest: float = extent[extent.max_axis_index()]
	if longest>MAX_EXTENT_M or optical_mass<=0.0:
		return {}
	var plan: Dictionary = _sample_plan(lengths,longest,resolution,adaptive)
	if plan.is_empty():
		return {}
	var n: int = plan.resolution
	# Isotropic cubic grid, with 8mm PLUS 1.5 cells around every input
	# point. Center-based splats cannot reach the outer voxel layer.
	var cell: float = (longest+2.0*PADDING_M)/float(n-3)
	var bounds_size: Vector3 = Vector3.ONE*(cell*n)
	var bounds_min: Vector3 = (minimum+maximum)*0.5-bounds_size*0.5
	var counts := PackedInt32Array()
	counts.resize(ids.size())
	var sample_count: int = 0
	for index: int in lengths.size():
		counts[index] = maxi(1,ceili(lengths[index]/(0.5*cell)))
		sample_count += counts[index]
		if sample_count>MAX_SAMPLES:
			return {}
	var validated_at: int = Time.get_ticks_usec()
	var voxel_count: int = n*n*n
	var values := PackedFloat32Array()
	if values.resize(voxel_count)!=OK:
		return {}
	var inverse_area: float = 1.0/(cell*cell)
	var taper_cache: Dictionary = {}
	var inv_cell: float = 1.0/cell
	var plane: int = n*n
	# Equal arc intervals (not per original segment) make subdivision of
	# the same polyline irrelevant. Integrate the radius taper exactly per
	# interval, then deposit that mass at its midpoint.
	for index: int in ids.size():
		var id: int = ids[index]
		var points: PackedVector3Array = curves[id]
		var length: float = lengths[index]
		var steps: int = counts[index]
		if not taper_cache.has(steps):
			taper_cache[steps] = _taper_weights(steps)
		var weights: PackedFloat64Array = taper_cache[steps]
		var total_depth: float = length*diameter*float(width_scales.get(id,1.0))*inverse_area
		var step: float = length/steps
		var edge_index: int = 1
		var edge_start: float = 0.0
		var edge_length: float = points[0].distance_to(points[1])
		for sample: int in steps:
			var distance: float = (float(sample)+0.5)*step
			while edge_index<points.size()-1 and edge_start+edge_length<distance:
				edge_start += edge_length
				edge_index += 1
				edge_length = points[edge_index-1].distance_to(points[edge_index])
			var point: Vector3 = points[edge_index-1].lerp(points[edge_index],clampf((distance-edge_start)/edge_length,0.0,1.0))
			var grid: Vector3 = (point-bounds_min)*inv_cell-Vector3.ONE*0.5
			var base := Vector3i(grid.floor())
			if base.x<0 or base.y<0 or base.z<0 or base.x>=n-1 or base.y>=n-1 or base.z>=n-1:
				return {}
			var frac: Vector3 = grid-Vector3(base)
			var tau: float = total_depth*weights[sample]
			var wx: float = frac.x
			var wy: float = frac.y
			var wz: float = frac.z
			var x0: float = 1.0-wx
			var y0: float = 1.0-wy
			var z0: float = 1.0-wz
			var flat: int = base.x+base.y*n+base.z*plane
			values[flat] += tau*x0*y0*z0
			values[flat+1] += tau*wx*y0*z0
			values[flat+n] += tau*x0*wy*z0
			values[flat+n+1] += tau*wx*wy*z0
			values[flat+plane] += tau*x0*y0*wz
			values[flat+plane+1] += tau*wx*y0*wz
			values[flat+plane+n] += tau*x0*wy*wz
			values[flat+plane+n+1] += tau*wx*wy*wz
	var deposited_at: int = Time.get_ticks_usec()
	var slices: Array[Image] = []
	var deposited_sum: float = 0.0
	var encoded_sum: float = 0.0
	var occupied: int = 0
	var clipped: int = 0
	var clipped_sum: float = 0.0
	var maximum_depth: float = 0.0
	var maximum_encoded: float = 0.0
	var decode_scale: float = DENSITY_SCALE
	if hdr:
		# A single linear scale across the whole texture preserves the
		# trilinear interpolation semantics. No log encoding or tau=4 cap.
		for tau: float in values:
			if not is_finite(tau) or tau<0.0:
				return {}
			decode_scale = maxf(decode_scale,tau)
	for z: int in n:
		var bytes := PackedByteArray()
		if bytes.resize(plane*2)!=OK:
			return {}
		for i: int in plane:
			var tau: float = values[z*plane+i]
			if not is_finite(tau) or tau<0.0:
				return {}
			deposited_sum += tau
			maximum_depth = maxf(maximum_depth,tau)
			clipped += int(tau>decode_scale)
			clipped_sum += maxf(tau-decode_scale,0.0)
			var normalized: float = minf(tau/decode_scale,1.0)
			# Godot's encode_half flushes subnormal inputs to zero.
			# Preserve IEEE binary16 subnormals explicitly to retain the
			# tiny optical contributions at sparse strand boundaries.
			if normalized<0.00006103515625:
				bytes.encode_u16(i*2,roundi(normalized*16777216.0))
			else:
				bytes.encode_half(i*2,normalized)
			var encoded: float = bytes.decode_half(i*2)*decode_scale
			if not is_finite(encoded) or encoded<0.0:
				return {}
			encoded_sum += encoded
			maximum_encoded = maxf(maximum_encoded,encoded)
			occupied += int(encoded>0.0)
		var slice: Image = Image.create_from_data(n,n,false,Image.FORMAT_RH,bytes)
		if slice==null or slice.is_empty():
			return {}
		slices.append(slice)
	var encoded_at: int = Time.get_ticks_usec()
	var texture: ImageTexture3D = null
	if make_texture:
		texture = ImageTexture3D.new()
		if texture.create(Image.FORMAT_RH,n,n,n,false,slices)!=OK:
			return {}
	var deposited_mass: float = deposited_sum*cell*cell
	var encoded_mass: float = encoded_sum*cell*cell
	var clipped_mass: float = clipped_sum*cell*cell
	return {"texture":texture,"slices":slices,"bounds_min":bounds_min,"bounds_size":bounds_size,
		"resolution":Vector3i(n,n,n),"cell_size_m":cell,"density_scale":decode_scale,"hdr_tau":hdr,
		"optical_mass_m2":optical_mass,"deposited_mass_m2":deposited_mass,"encoded_mass_m2":encoded_mass,
		"mass_relative_error":absf(deposited_mass/optical_mass-1.0),
		"encoded_mass_relative_error":absf(encoded_mass/optical_mass-1.0),
		"line_length_m":line_length,"clipped_voxels":clipped,"occupied_voxels":occupied,
		"clipped_mass_m2":clipped_mass,"clipped_mass_fraction":clipped_mass/deposited_mass,
		"max_encoded_optical_depth":maximum_encoded,
		"coverage":float(occupied)/voxel_count,"max_optical_depth":maximum_depth,
		"samples":sample_count,"strands":ids.size(),
		"requested_resolution":resolution,"requested_samples":plan.requested_samples,"resolution_reduced":n!=resolution,
		"validate_ms":(validated_at-started)/1000.0,"deposit_ms":(deposited_at-validated_at)/1000.0,
		"encode_ms":(encoded_at-deposited_at)/1000.0,"bake_ms":(Time.get_ticks_usec()-started)/1000.0}

## Exact quadrature count, monotonic in grid resolution for fixed bounds.
static func _sample_count(lengths: PackedFloat64Array, longest: float, n: int) -> int:
	var cell: float = (longest+2.0*PADDING_M)/float(n-3)
	var count: int = 0
	for length: float in lengths:
		count += maxi(1,ceili(length/(0.5*cell)))
	return count


## Search only validated geometry. A reduced grid changes the spatial proxy,
## not the source mass or the maximum half-cell quadrature spacing.
static func _sample_plan(lengths: PackedFloat64Array, longest: float, requested: int, adaptive: bool, budget: int = MAX_SAMPLES) -> Dictionary:
	var demand: int = _sample_count(lengths,longest,requested)
	if demand<=budget:
		return {"resolution":requested,"requested_samples":demand}
	if not adaptive or _sample_count(lengths,longest,MIN_RESOLUTION)>budget:
		return {}
	var low: int = MIN_RESOLUTION
	var high: int = requested-1
	while low<high:
		var mid: int = (low+high+1)>>1
		if _sample_count(lengths,longest,mid)<=budget:
			low = mid
		else:
			high = mid-1
	return {"resolution":low,"requested_samples":demand}


static func _range(value: Variant, lower: float, upper: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value>=lower and value<=upper

## Integral of smoothstep(a,b,x) from zero to x, for 0<=x<=1.
static func _smooth_integral(a: float,b: float,x: float) -> float:
	if x<=a:
		return 0.0
	if x>=b:
		return (b-a)*0.5+x-b
	var u: float = (x-a)/(b-a)
	return (b-a)*u*u*u*(1.0-0.5*u)

static func _taper_integral(x: float) -> float:
	# Volume: lerp(.8,1,smoothstep(0,.08,x)) *
	# lerp(1,.12,smoothstep(.7,1,x)). Supports do not overlap.
	return 0.8*x+0.2*_smooth_integral(0.0,0.08,x)-0.88*_smooth_integral(0.7,1.0,x)

static func _taper_weights(count: int) -> PackedFloat64Array:
	var result := PackedFloat64Array()
	result.resize(count)
	var previous: float = 0.0
	for index: int in count:
		var integral: float = _taper_integral(float(index+1)/count)
		result[index] = integral-previous
		previous = integral
	return result
