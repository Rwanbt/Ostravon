extends RefCounted
## Opt-in CPU rest preview. A root represents a bundle, not distinct scalp
## follicles. Pinned offsets vanish on the sampled arc; tube thickness and
## scalp, inter-fibre and accessory collisions are not qualified.
const Frames = preload("res://systems/character/groom/curves/curve_frames.gd")
const SIDES: int = 3
const UPPER_SIDES: int = 6
const MAX_FIBERS: int = 32
const MAX_ROOTS: int = 768
const Limits = preload("res://systems/character/groom/data/scalp_preview_limits.gd")
const MAX_INDEPENDENT_ROOTS: int = Limits.MAX_ROOTS
const MAX_VERTICES: int = 1500000
const DEFAULT_VERTICES: int = 1200000
const MAX_PINS: int = 8
const PIN_WINDOW: float = 0.08
const GOLDEN_ANGLE: float = 2.399963229728653
const EPS: float = 0.000001


static func build(curves: Dictionary[int,PackedVector3Array], fibers_per_root: int, radius: float, visual_scale: float = 1.0, options: Dictionary = {}, profile: Dictionary = {}) -> Dictionary:
	profile.clear()
	var started: int = Time.get_ticks_usec()
	if fibers_per_root<1 or fibers_per_root>MAX_FIBERS or curves.size()>MAX_INDEPENDENT_ROOTS or not _range(radius,0.00001,0.00015) or not _range(visual_scale,1.0,4.0):
		return {}
	var config: Dictionary = _config(curves,options)
	if config.is_empty() or (config.independent and fibers_per_root!=1):
		return {}
	if config.independent and curves.size()>Limits.HIGH_DENSITY_ROOTS:
		return _build_master_batches(curves,radius,visual_scale,config,profile,started)
	return _build_surface(curves,fibers_per_root,radius,visual_scale,config,profile,ArrayMesh.new(),started)


## Master-only: emit bounded surfaces directly into one unpublished mesh.
## Reserve the same conservative cap for every strand (including pins).
## Existing profiles keep the exact original single-surface path.
static func _build_master_batches(curves: Dictionary[int,PackedVector3Array], radius: float, visual_scale: float, config: Dictionary, profile: Dictionary, started: int) -> Dictionary:
	var cap: int = mini(config.max_samples,config.max_vertices/(curves.size()*SIDES+config.upper.size()*(UPPER_SIDES-SIDES)))
	if cap<4:
		return {}
	var ids: Array[int] = []
	ids.assign(curves.keys())
	ids.sort()
	var mesh := ArrayMesh.new()
	var result: Dictionary = {"mesh":mesh,"fibers":0,"vertices":0,"triangles":0,"skipped_roots":0,
		"effective_fibers_per_root":1,"effective_samples_max":0,"effective_samples_min":64,
		"sample_cap":cap,"requested_samples_max":config.max_samples,"resampled_roots":0,
		"max_offset_m":0.0,"max_pin_offset_m":0.0,"max_pin_radius_m":0.0,
		"max_vertices":config.max_vertices,"pin_samples":0,"master_batches":0,"frame_recovered_roots":0}
	var timings: Dictionary = {}
	for begin: int in range(0,ids.size(),Limits.MASTER_BATCH_ROOTS):
		var end: int = mini(begin+Limits.MASTER_BATCH_ROOTS,ids.size())
		var batch: Dictionary[int,PackedVector3Array] = {}
		var local: Dictionary = config.duplicate()
		local.pins = {}
		local.widths = {}
		local.upper = {}
		local.max_samples = cap
		local.max_vertices = (end-begin)*cap*SIDES
		for i: int in range(begin,end):
			var id: int = ids[i]
			batch[id] = curves[id]
			if config.upper.has(id):
				local.upper[id] = true
				local.max_vertices += cap*(UPPER_SIDES-SIDES)
			if config.pins.has(id):
				local.pins[id] = config.pins[id]
			if config.widths.has(id):
				local.widths[id] = config.widths[id]
		var batch_profile: Dictionary = {}
		var part: Dictionary = _build_surface(batch,1,radius,visual_scale,local,batch_profile,mesh,Time.get_ticks_usec())
		if part.is_empty() or part.skipped_roots!=0 or part.fibers!=batch.size():
			return {}
		for key: String in ["fibers","vertices","triangles","pin_samples","resampled_roots","frame_recovered_roots"]:
			result[key] += part[key]
		for key: String in ["max_offset_m","max_pin_offset_m","max_pin_radius_m"]:
			result[key] = maxf(result[key],part[key])
		result.effective_samples_min = mini(result.effective_samples_min,part.effective_samples_min)
		result.effective_samples_max = maxi(result.effective_samples_max,part.effective_samples_max)
		result.master_batches += 1
		for key: String in batch_profile:
			timings[key] = timings.get(key,0.0)+batch_profile[key]
	if result.vertices>config.max_vertices or result.fibers!=curves.size():
		return {}
	profile.merge(timings,true)
	profile.total_ms = (Time.get_ticks_usec()-started)/1000.0
	return result


static func _build_surface(curves: Dictionary[int,PackedVector3Array], fibers_per_root: int, radius: float, visual_scale: float, config: Dictionary, profile: Dictionary, mesh: ArrayMesh, started: int) -> Dictionary:
	var root_result: Dictionary = _prepare(curves,config.pins,config.root_limit)
	if root_result.is_empty():
		return {}
	var roots: Dictionary = root_result.roots
	var sample_cap: int = config.max_samples
	while sample_cap>=4 and _required(roots,sample_cap,fibers_per_root,config.upper)>config.max_vertices:
		sample_cap -= 1
	if sample_cap<4:
		return {}
	var prepared_at: int = Time.get_ticks_usec()
	var sample_result: Dictionary = _sample_roots(roots,sample_cap,config)
	if sample_result.is_empty():
		return {}
	var prepared: Dictionary = sample_result.roots
	var sampled_at: int = Time.get_ticks_usec()
	var sizes: Dictionary = _sizes(prepared,fibers_per_root,config.upper)
	if sizes.vertices>config.max_vertices:
		return {}
	var buffers: Dictionary = _allocate(sizes)
	if buffers.is_empty():
		return {}
	var offsets: Dictionary = {"vertex":0,"index":0,"maximum":0.0,"pin_max":0.0,"pin_radius":0.0}
	var allocated_at: int = Time.get_ticks_usec()
	var recovered: int = sample_result.frame_recovered_roots
	for id: int in prepared:
		var width: float = radius*visual_scale*config.widths.get(id,1.0)
		if _emit_root(prepared[id],id,fibers_per_root,width,config,buffers,offsets):
			continue
		# Independent single tubes write no buffers until validation passes.
		# Terminal variation can invalidate a previously acceptable frame.
		# Retry at identical topology, only on the unpinned zero-spread path.
		var source: Dictionary = roots[id]
		var item: Dictionary = prepared[id]
		if not config.independent or config.spread!=0.0 or not source.pins.is_empty() or not item.resampled or item.get("frame_recovered",false):
			return {}
		var alternative: Dictionary = _recover_frames(source,item.fractions,id,config.variation)
		if alternative.is_empty():
			return {}
		item.points = alternative.points
		item.frames = alternative.frames
		item.fractions = alternative.fractions
		if not _emit_root(item,id,fibers_per_root,width,config,buffers,offsets):
			return {}
		recovered += 1
	var emitted_at: int = Time.get_ticks_usec()
	if sizes.vertices>0:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = buffers.vertices
		arrays[Mesh.ARRAY_NORMAL] = buffers.normals
		arrays[Mesh.ARRAY_TANGENT] = buffers.tangents
		arrays[Mesh.ARRAY_TEX_UV] = buffers.uvs
		arrays[Mesh.ARRAY_COLOR] = buffers.colors
		arrays[Mesh.ARRAY_INDEX] = buffers.indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	profile.merge({"validate_prepare_ms":(prepared_at-started)/1000.0,
		"sample_frames_ms":(sampled_at-prepared_at)/1000.0,
		"allocate_ms":(allocated_at-sampled_at)/1000.0,
		"emit_ms":(emitted_at-allocated_at)/1000.0,
		"upload_ms":(Time.get_ticks_usec()-emitted_at)/1000.0,
		"total_ms":(Time.get_ticks_usec()-started)/1000.0})
	return {"mesh":mesh,"fibers":prepared.size()*fibers_per_root,"vertices":sizes.vertices,
		"triangles":sizes.indices/3,"skipped_roots":curves.size()-prepared.size(),
		"effective_fibers_per_root":fibers_per_root,"effective_samples_max":sizes.max_samples,
		"effective_samples_min":sizes.min_samples,"sample_cap":sample_cap,
		"requested_samples_max":config.max_samples,"resampled_roots":sizes.resampled,
		"max_offset_m":offsets.maximum,"max_pin_offset_m":offsets.pin_max,"max_pin_radius_m":offsets.pin_radius,
		"max_vertices":config.max_vertices,"pin_samples":sizes.pins,"frame_recovered_roots":recovered}


static func _range(value: Variant, lower: float, upper: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value>=lower and value<=upper


static func _config(curves: Dictionary, options: Dictionary) -> Dictionary:
	for key: Variant in options:
		if key not in ["spread_m","clump","variation","pin_fractions","max_vertices","max_samples","independent_roots","width_scales","upper_ids"]:
			return {}
	var config: Dictionary = {"spread":options.get("spread_m",0.0025),"clump":options.get("clump",0.55),
		"variation":options.get("variation",0.5),"pins":options.get("pin_fractions",{}),
		"max_vertices":options.get("max_vertices",DEFAULT_VERTICES),"max_samples":options.get("max_samples",32),
		"independent":options.get("independent_roots",false),"widths":options.get("width_scales",{}),"upper":options.get("upper_ids",{})}
	if not _range(config.spread,0.0,0.01) or not _range(config.clump,0.0,1.0) or not _range(config.variation,0.0,1.0):
		return {}
	if not config.independent is bool or not config.widths is Dictionary:
		return {}
	var limit: int = Limits.MASTER_VERTICES if config.independent and curves.size()>Limits.HIGH_DENSITY_ROOTS else (Limits.HIGH_DENSITY_VERTICES if config.independent else MAX_VERTICES)
	if not config.max_vertices is int or config.max_vertices<12 or config.max_vertices>limit or not config.max_samples is int or config.max_samples<4 or config.max_samples>64:
		return {}
	config.root_limit = MAX_INDEPENDENT_ROOTS if config.independent else MAX_ROOTS
	if curves.size()>config.root_limit or config.widths.size()>config.root_limit or (not config.independent and not config.widths.is_empty()):
		return {}
	for id: Variant in config.widths:
		if not id is int or not curves.has(id) or not _range(config.widths[id],0.25,1.0):
			return {}
	if not config.pins is Dictionary or config.pins.size()>config.root_limit:
		return {}
	var pins: Dictionary = {}
	for id: Variant in config.pins:
		var values: Variant = config.pins[id]
		if not id is int or not curves.has(id) or not values is Array or values.size()>MAX_PINS:
			return {}
		var sorted: Array[float] = []
		for value: Variant in values:
			if not _range(value,0.0,1.0):
				return {}
			sorted.append(float(value))
		sorted.sort()
		var unique: Array[float] = []
		for value: float in sorted:
			if unique.is_empty() or value!=unique[-1]:
				unique.append(value)
		pins[id] = unique
	if not config.upper is Dictionary or (not config.independent and not config.upper.is_empty()) or config.upper.size()>curves.size():
		return {}
	for id: Variant in config.upper:
		if not id is int or not curves.has(id) or not config.upper[id] is bool or not config.upper[id] or not pins.get(id,[]).is_empty():
			return {}
	config.pins = pins
	return config


static func _prepare(curves: Dictionary, pins: Dictionary, root_limit: int) -> Dictionary:
	var ids: Array[int] = []
	ids.assign(curves.keys())
	ids.sort()
	var result: Dictionary = {}
	for id: int in ids:
		var points: PackedVector3Array = curves[id]
		if id<0 or id>=root_limit or points.size()<4 or points.size()>64:
			return {}
		var arc := PackedFloat64Array([0.0])
		var valid: bool = points[0].is_finite()
		for index: int in range(1,points.size()):
			var distance: float = points[index].distance_to(points[index-1])
			if not points[index].is_finite() or not is_finite(distance) or distance<EPS:
				valid = false
				break
			arc.append(arc[-1]+distance)
		if not valid or not is_finite(arc[-1]) or arc[-1]<=EPS:
			# An explicitly pinned invalid root cannot be silently omitted.
			if not pins.get(id,[]).is_empty():
				return {}
			continue
		var required: Array[float] = [0.0,1.0]
		for fraction: float in pins.get(id,[]):
			if fraction>0.0 and fraction<1.0:
				required.append(fraction)
		required.sort()
		var fractions: Array[float] = _all_fractions(arc,required)
		result[id] = {"points":points,"arc":arc,"length":arc[-1],"required":required,"all_fractions":fractions,"pins":pins.get(id,[])}
	return {"roots":result}


static func _required(roots: Dictionary, cap: int, fibers: int, upper: Dictionary = {}) -> int:
	var samples: int = 0
	for id: int in roots:
		var entry: Dictionary = roots[id]
		if entry.required.size()>cap:
			return Limits.MASTER_VERTICES+1
		samples += mini(cap,entry.all_fractions.size())*(UPPER_SIDES if upper.has(id) else SIDES)
	return samples*fibers


static func _sample_roots(roots: Dictionary, cap: int, config: Dictionary) -> Dictionary:
	var prepared: Dictionary = {}
	var recovered: int = 0
	for id: int in roots:
		var entry: Dictionary = roots[id]
		var fractions: Array[float] = _fractions(entry,cap)
		var frame_recovered: bool = false
		var points: PackedVector3Array = _interpolate(entry,fractions)
		var frames: Array[Basis] = Frames.transport(points,Vector3.RIGHT) if _distinct(points) else []
		# A valid source can acquire a near reversal when knots are removed.
		# Retry only rejected independent, unpinned, already simplified tubes.
		# Never relax the frame validator or change the authored path.
		if frames.size()!=points.size() and config.independent and config.spread==0.0 and entry.pins.is_empty() and fractions.size()<entry.all_fractions.size():
			var alternative: Dictionary = _recover_frames(entry,fractions,id,config.variation)
			if not alternative.is_empty():
				fractions = alternative.fractions
				points = alternative.points
				frames = alternative.frames
				recovered += 1
				frame_recovered = true
		if frames.size()!=points.size():
			if not entry.pins.is_empty():
				return {}
			continue
		var envelope := PackedFloat32Array()
		var pinned := PackedByteArray()
		for fraction: float in fractions:
			var pin_factor: float = 1.0
			var is_pin: bool = false
			for pin: float in entry.pins:
				var difference: float = absf(pin-fraction)
				pin_factor = minf(pin_factor,smoothstep(0.0,PIN_WINDOW,difference))
				if difference==0.0:
					is_pin = true
			pinned.append(1 if is_pin else 0)
			var spread: float = smoothstep(0.0,0.14,fraction)*(1.0-config.clump*0.65*smoothstep(0.35,1.0,fraction))
			envelope.append(0.0 if is_pin else spread*pin_factor)
		prepared[id] = {"points":points,"frames":frames,"fractions":fractions,"envelope":envelope,
			"pinned":pinned,"resampled":_resampled(entry,fractions),"frame_recovered":frame_recovered}
	return {"roots":prepared,"frame_recovered_roots":recovered}


## Bounded same-count retry over original knots. Prefer local one-knot
## exchanges; fall back to uniformly spaced source indices only if needed.
## Rank by maximum source-arc chord error, not by frame angle or density.
static func _recover_frames(entry: Dictionary, original: Array[float], id: int, variation: float) -> Dictionary:
	var full: Array[float] = entry.all_fractions
	var selected: Array[int] = []
	for fraction: float in original:
		var index: int = full.find(fraction)
		if index<0:
			return {}
		selected.append(index)
	# Replicate the independent emitter's deterministic shortening draw.
	var rng := RandomNumberGenerator.new()
	rng.seed = id+918273
	rng.randf() # rotation
	rng.randf() # phase
	rng.randf() # flyaway
	rng.randf_range(-0.2,0.2) # width
	rng.randf() # tone
	var shortening: float = rng.randf()*0.35*variation
	var best: Dictionary = {}
	var best_error: float = INF
	for i: int in range(1,selected.size()-1):
		for delta: int in [-2,-1,1,2]:
			var replacement: int = selected[i]+delta
			if replacement<=selected[i-1] or replacement>=selected[i+1]:
				continue
			var trial: Array[int] = selected.duplicate()
			trial[i] = replacement
			var candidate: Dictionary = _frame_candidate(entry,trial,shortening)
			if not candidate.is_empty() and candidate.error<best_error:
				best = candidate
				best_error = candidate.error
	if not best.is_empty():
		return best
	var uniform: Array[int] = []
	for i: int in selected.size():
		uniform.append(roundi(float(i)*(full.size()-1)/(selected.size()-1)))
	return _frame_candidate(entry,uniform,shortening)


static func _frame_candidate(entry: Dictionary, indices: Array[int], shortening: float) -> Dictionary:
	var full: Array[float] = entry.all_fractions
	var fractions: Array[float] = []
	for i: int in indices:
		fractions.append(full[i])
	var points: PackedVector3Array = _interpolate(entry,fractions)
	if not _distinct(points):
		return {}
	var frames: Array[Basis] = Frames.transport(points,Vector3.RIGHT)
	if frames.size()!=points.size():
		return {}
	var shortened: PackedVector3Array = points.duplicate()
	shortened[-1] = shortened[-1].lerp(shortened[-2],shortening)
	if not _distinct(shortened) or Frames.transport(shortened,frames[0].x).size()!=points.size():
		return {}
	var source: PackedVector3Array = entry.points
	var arc: PackedFloat64Array = entry.arc
	var maximum: float = 0.0
	var segment: int = 1
	for i: int in source.size():
		var f: float = arc[i]/entry.length
		while segment<fractions.size()-1 and fractions[segment]<f:
			segment += 1
		var t: float = clampf((f-fractions[segment-1])/(fractions[segment]-fractions[segment-1]),0.0,1.0)
		maximum = maxf(maximum,source[i].distance_to(points[segment-1].lerp(points[segment],t)))
	return {"fractions":fractions,"points":points,"frames":frames,"error":maximum}


static func _all_fractions(arc: PackedFloat64Array, required: Array[float]) -> Array[float]:
	var result: Array[float] = []
	result.assign(required)
	for index: int in range(1,arc.size()-1):
		var fraction: float = arc[index]/arc[-1]
		var close: bool = false
		for existing: float in required:
			if absf(fraction-existing)<=EPS:
				close = true
				break
		if not close:
			result.append(fraction)
	result.sort()
	return result


static func _interpolate(entry: Dictionary, fractions: Array[float]) -> PackedVector3Array:
	var points := PackedVector3Array()
	var source: PackedVector3Array = entry.points
	var arc: PackedFloat64Array = entry.arc
	var length: float = entry.length
	var last: int = arc.size()-1
	points.resize(fractions.size())
	var cursor: int = 1
	for index: int in fractions.size():
		var distance: float = fractions[index]*length
		while cursor<last and arc[cursor]<distance:
			cursor += 1
		var weight: float = clampf((distance-arc[cursor-1])/(arc[cursor]-arc[cursor-1]),0.0,1.0)
		points[index] = source[cursor-1].lerp(source[cursor],weight)
	return points

static func _fractions(entry: Dictionary, cap: int) -> Array[float]:
	var full: Array[float] = entry.all_fractions
	if full.size()<=cap:
		return full
	var points: PackedVector3Array = _interpolate(entry,full)
	var chosen: Array[int] = []
	for fraction: float in entry.required:
		chosen.append(full.find(fraction))
	# Retain the largest deviations from the current chord approximation.
	# A small arc-spacing term resolves straight intervals without clustering.
	while chosen.size()<cap:
		var best: Vector2i = _best_split(full,points,chosen,entry.length)
		chosen.insert(best.x+1,best.y)
	var result: Array[float] = []
	for index: int in chosen:
		result.append(full[index])
	return result


static func _best_split(fractions: Array[float], points: PackedVector3Array, chosen: Array[int], length: float) -> Vector2i:
	var best := Vector2i(-1,-1)
	var score: float = -INF
	for interval: int in range(chosen.size()-1):
		var left: int = chosen[interval]
		var right: int = chosen[interval+1]
		var span: float = fractions[right]-fractions[left]
		for index: int in range(left+1,right):
			var t: float = (fractions[index]-fractions[left])/span
			var deviation: float = points[index].distance_to(points[left].lerp(points[right],t))
			var priority: float = deviation+length*span*0.025*(1.0-absf(2.0*t-1.0))
			if priority>score:
				score = priority
				best = Vector2i(interval,index)
	return best


static func _distinct(points: PackedVector3Array) -> bool:
	for index: int in range(1,points.size()):
		if points[index].distance_to(points[index-1])<EPS:
			return false
	return true


static func _resampled(entry: Dictionary, fractions: Array[float]) -> bool:
	if fractions.size()!=entry.points.size():
		return true
	for index: int in fractions.size():
		if absf(fractions[index]-entry.arc[index]/entry.length)>EPS:
			return true
	return false


static func _sizes(prepared: Dictionary, fibers: int, upper: Dictionary = {}) -> Dictionary:
	var result: Dictionary = {"vertices":0,"indices":0,"max_samples":0,"min_samples":0,"resampled":0,"pins":0}
	for id: int in prepared:
		var entry: Dictionary = prepared[id]
		var count: int = entry.points.size()
		var sides: int = UPPER_SIDES if upper.has(id) else SIDES
		result.vertices += count*sides*fibers
		result.indices += (count-1)*sides*6*fibers
		result.max_samples = maxi(result.max_samples,count)
		result.min_samples = count if result.min_samples==0 else mini(result.min_samples,count)
		result.resampled += int(entry.resampled)
		for pinned: int in entry.pinned:
			result.pins += pinned
	return result


static func _allocate(sizes: Dictionary) -> Dictionary:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	if vertices.resize(sizes.vertices)!=OK or normals.resize(sizes.vertices)!=OK or tangents.resize(sizes.vertices*4)!=OK or uvs.resize(sizes.vertices)!=OK or colors.resize(sizes.vertices)!=OK or indices.resize(sizes.indices)!=OK:
		return {}
	return {"vertices":vertices,"normals":normals,"tangents":tangents,"uvs":uvs,"colors":colors,"indices":indices}


static func _emit_root(entry: Dictionary, id: int, fibers: int, width: float, config: Dictionary, buffers: Dictionary, offsets: Dictionary) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = id+918273
	var rotation: float = rng.randf()*TAU
	var centers := PackedVector3Array()
	centers.resize(entry.points.size())
	for fiber: int in fibers:
		# Equal-area annuli and golden-angle azimuths avoid random clumps or
		# empty sectors. Rotation differs per follicle.
		var angle: float = rotation+fiber*GOLDEN_ANGLE
		var radial: float = sqrt((fiber+0.5)/fibers)
		var disk := Vector2(cos(angle),sin(angle))*radial
		var phase: float = rng.randf()*TAU
		var flyaway: float = rng.randf()*config.variation*0.12
		var width_scale: float = 1.0+rng.randf_range(-0.2,0.2)*config.variation
		var tone: float = 1.0-rng.randf()*0.22*config.variation
		var shortening: float = rng.randf()*0.35*config.variation
		if config.spread==0.0:
			# Preserve the RNG sequence and terminal shortening, but do not
			# evaluate bundle offsets that are identically zero.
			centers = entry.points.duplicate()
			if entry.pinned[-1]==0:
				centers[-1] = centers[-1].lerp(centers[-2],shortening)
		else:
			_centers(entry,disk,phase,flyaway,shortening,config.spread,centers,offsets)
		if not _distinct(centers):
			return false
		var frames: Array[Basis] = Frames.transport(centers,entry.frames[0].x)
		if frames.size()!=centers.size():
			return false
		if config.upper.has(id):
			_emit_upper(entry,centers,frames,width*width_scale,tone,buffers,offsets)
		else:
			_emit_fiber(entry,centers,frames,width*width_scale,tone,buffers,offsets)
	return true


static func _centers(entry: Dictionary, disk: Vector2, phase: float, flyaway: float, shortening: float, spread: float, centers: PackedVector3Array, offsets: Dictionary) -> void:
	var fractions: Array[float] = entry.fractions
	var frames: Array[Basis] = entry.frames
	var points: PackedVector3Array = entry.points
	var envelope: PackedFloat32Array = entry.envelope
	var pinned: PackedByteArray = entry.pinned
	for index: int in centers.size():
		var fraction: float = fractions[index]
		var frame: Basis = frames[index]
		var wave: float = sin(phase+fraction*TAU*1.5)*flyaway
		var local: Vector2 = (disk.rotated(wave)*(1.0+wave*0.5)).limit_length(1.0)
		var offset: Vector3 = (frame.x*local.x+frame.z*local.y)*(spread*envelope[index])
		centers[index] = points[index]+offset
		offsets.maximum = maxf(offsets.maximum,offset.length())
		if pinned[index]!=0:
			offsets.pin_max = maxf(offsets.pin_max,centers[index].distance_to(points[index]))
	# Shorten only the terminal edge, never a pinned sample or the root.
	if pinned[-1]==0:
		centers[-1] = centers[-1].lerp(centers[-2],shortening)


static func _emit_fiber(entry: Dictionary, centers: PackedVector3Array, frames: Array[Basis], width: float, tone: float, buffers: Dictionary, offsets: Dictionary) -> void:
	# Local references keep packed-array indexing out of dictionary lookup
	# in the vertex loop. No per-vertex allocation or append growth.
	var vertices: PackedVector3Array = buffers.vertices
	var normals: PackedVector3Array = buffers.normals
	var tangents: PackedFloat32Array = buffers.tangents
	var uvs: PackedVector2Array = buffers.uvs
	var colors: PackedColorArray = buffers.colors
	var indices: PackedInt32Array = buffers.indices
	var start: int = offsets.vertex
	var index_cursor: int = offsets.index
	var color := Color(tone,tone,tone,1.0)
	var fractions: Array[float] = entry.fractions
	var pinned: PackedByteArray = entry.pinned
	for index: int in centers.size():
		var fraction: float = fractions[index]
		var frame: Basis = frames[index]
		var thickness: float = width*lerpf(0.8,1.0,smoothstep(0.0,0.08,fraction))*lerpf(1.0,0.12,smoothstep(0.7,1.0,fraction))
		if pinned[index]!=0:
			offsets.pin_radius = maxf(offsets.pin_radius,thickness)
		var tangent: Vector3 = frame.y
		var ring: int = start+index*SIDES
		# Three-sided tubes are an invariant of this mesh format. Emit a
		# whole ring at once, keeping the exact original winding and order.
		var normal_0: Vector3 = frame.x
		var normal_1: Vector3 = frame.x*(-0.5)+frame.z*0.866025403784439
		var normal_2: Vector3 = frame.x*(-0.5)+frame.z*(-0.866025403784439)
		var center: Vector3 = centers[index]
		vertices[ring] = center+normal_0*thickness
		vertices[ring+1] = center+normal_1*thickness
		vertices[ring+2] = center+normal_2*thickness
		normals[ring] = normal_0
		normals[ring+1] = normal_1
		normals[ring+2] = normal_2
		var t: int = ring*4
		tangents[t] = tangent.x
		tangents[t+1] = tangent.y
		tangents[t+2] = tangent.z
		tangents[t+3] = 1.0
		tangents[t+4] = tangent.x
		tangents[t+5] = tangent.y
		tangents[t+6] = tangent.z
		tangents[t+7] = 1.0
		tangents[t+8] = tangent.x
		tangents[t+9] = tangent.y
		tangents[t+10] = tangent.z
		tangents[t+11] = 1.0
		uvs[ring] = Vector2(fraction,0.0)
		uvs[ring+1] = Vector2(fraction,1.0/3.0)
		uvs[ring+2] = Vector2(fraction,2.0/3.0)
		colors[ring] = color
		colors[ring+1] = color
		colors[ring+2] = color
		if index>0:
			var prev: int = ring-3
			indices[index_cursor] = prev
			indices[index_cursor+1] = ring+1
			indices[index_cursor+2] = ring
			indices[index_cursor+3] = prev
			indices[index_cursor+4] = prev+1
			indices[index_cursor+5] = ring+1
			indices[index_cursor+6] = prev+1
			indices[index_cursor+7] = ring+2
			indices[index_cursor+8] = ring+1
			indices[index_cursor+9] = prev+1
			indices[index_cursor+10] = prev+2
			indices[index_cursor+11] = ring+2
			indices[index_cursor+12] = prev+2
			indices[index_cursor+13] = ring
			indices[index_cursor+14] = ring+2
			indices[index_cursor+15] = prev+2
			indices[index_cursor+16] = prev
			indices[index_cursor+17] = ring
			index_cursor += 18
	offsets.vertex = start+centers.size()*SIDES
	offsets.index = index_cursor

## Six-sided inscribed tube: same centreline, random width, taper and radius.
## Keep the original three-sided emitter untouched for finishing/pinned fibres.
static func _emit_upper(entry: Dictionary, centers: PackedVector3Array, frames: Array[Basis], width: float, tone: float, buffers: Dictionary, offsets: Dictionary) -> void:
	var vertices: PackedVector3Array = buffers.vertices
	var normals: PackedVector3Array = buffers.normals
	var tangents: PackedFloat32Array = buffers.tangents
	var uvs: PackedVector2Array = buffers.uvs
	var colors: PackedColorArray = buffers.colors
	var indices: PackedInt32Array = buffers.indices
	var start: int = offsets.vertex
	var cursor: int = offsets.index
	var color := Color(tone,tone,tone,1.0)
	var fractions: Array[float] = entry.fractions
	for index: int in centers.size():
		var fraction: float = fractions[index]
		var frame: Basis = frames[index]
		var thickness: float = width*lerpf(0.8,1.0,smoothstep(0.0,0.08,fraction))*lerpf(1.0,0.12,smoothstep(0.7,1.0,fraction))
		var ring: int = start+index*UPPER_SIDES
		for side: int in UPPER_SIDES:
			var angle: float = TAU*float(side)/UPPER_SIDES
			var normal: Vector3 = frame.x*cos(angle)+frame.z*sin(angle)
			var vertex: int = ring+side
			vertices[vertex] = centers[index]+normal*thickness
			normals[vertex] = normal
			tangents[vertex*4] = frame.y.x
			tangents[vertex*4+1] = frame.y.y
			tangents[vertex*4+2] = frame.y.z
			tangents[vertex*4+3] = 1.0
			uvs[vertex] = Vector2(fraction,float(side)/UPPER_SIDES)
			colors[vertex] = color
			if index>0:
				var next: int = (side+1)%UPPER_SIDES
				var previous: int = ring-UPPER_SIDES
				indices[cursor] = previous+side
				indices[cursor+1] = ring+next
				indices[cursor+2] = vertex
				indices[cursor+3] = previous+side
				indices[cursor+4] = previous+next
				indices[cursor+5] = ring+next
				cursor += 6
	offsets.vertex = start+centers.size()*UPPER_SIDES
	offsets.index = cursor
