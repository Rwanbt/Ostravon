extends SceneTree
## CPU-only neutral fixture sweep. Margin bands use Mask.signed_margin,
## not scalp geodesic distance. Crown is an overlapping diagnostic region.
const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Mask = preload("res://systems/character/groom/anatomy/scalp_mask.gd")
const Region = preload("res://systems/character/groom/anatomy/scalp_hairline_region.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const COUNTS: Array[int] = [18432,49152]
const BIASES: Array[float] = [1.0,0.5,0.0]
const VOLUMES: Array[float] = [0.0,0.5,1.0]
const BAND_NAMES: Array[String] = ["0_3","3_7","7_18","18_plus"]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var canonical := Roots.new()
	if not appearance.bind_model(model) or not appearance.apply(DNA.new()) or not canonical.load_canonical(appearance.body_mesh().mesh):
		printerr("Cannot load neutral canonical fixture")
		model.free()
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var neutral: PackedVector3Array = canonical.evaluate(body).positions
	var failed: int = 0
	var prefixes: Dictionary = {}
	var baselines: Dictionary = {}
	var checked: int = 0
	for count: int in COUNTS:
		for bias: float in ([1.0] if not "--legacy-sweep" in OS.get_cmdline_user_args() else BIASES):
			for volume: float in ([0.0] if not "--legacy-sweep" in OS.get_cmdline_user_args() else VOLUMES):
				for band_bias: float in ([0.0,0.5,1.0] if not "--legacy-sweep" in OS.get_cmdline_user_args() else [0.0]):
					checked += 1
					var started: int = Time.get_ticks_usec()
					var sampler := Samples.new()
					if not sampler.configure(body.mesh,neutral,count,bias,volume,band_bias):
						printerr("Configure rejected ",count," ",bias," ",volume," ",band_bias)
						failed += 1
						continue
					var data: Dictionary = sampler.evaluate(body)
					if data.is_empty() or data.positions.size()!=count:
						printerr("Evaluate rejected ",count," ",bias," ",volume," ",band_bias)
						failed += 1
						continue
					var report: Dictionary = _measure(data)
					report.count = count
					report.bias = bias
					report.volume = volume
					report.band_bias = band_bias
					report.elapsed_ms = (Time.get_ticks_usec()-started)/1000.0
					report.valid = report.valid and data.front_band_count==report.front_bands[2] and data.front_band_bias==band_bias
					var key: Vector3 = Vector3(bias,volume,band_bias)
					var prefix: Array = [sampler.triangles.slice(0,COUNTS[0]*3),sampler.weights.slice(0,COUNTS[0]),sampler.parents.slice(0,COUNTS[0]),sampler.margins.slice(0,COUNTS[0])]
					if count==COUNTS[0]:
						prefixes[key] = prefix
					else:
						report.prefix_exact = prefix==prefixes[key]
						report.valid = report.valid and report.prefix_exact
					for invalid: float in [-0.01,1.01,NAN,INF]:
						report.valid = report.valid and not sampler.configure(body.mesh,neutral,256,bias,volume,invalid) and sampler._front_band_bias==band_bias and sampler.triangles.size()==count*3 and sampler.triangles.slice(0,COUNTS[0]*3)==prefix[0]
					if band_bias==0.0 and bias==1.0 and volume==0.0:
						var old_counts: Array = [128,416,1409,2932] if count==18432 else [329,1158,3820,7808]
						report.legacy_counts_exact = report.front_bands==old_counts
						report.valid = report.valid and report.legacy_counts_exact
					if not "--legacy-sweep" in OS.get_cmdline_user_args():
						if band_bias==0.0:
							baselines[count] = report
						elif baselines.has(count):
							var baseline: Dictionary = baselines[count]
							report.target_gain = float(report.front_bands[2])/maxi(1,baseline.front_bands[2])-1.0
							report.valid = report.valid and report.target_gain>=0.05 and report.front_bands[0]>=baseline.front_bands[0]*0.95 and report.crown>=baseline.crown*0.95 and report.posterior>=baseline.posterior*0.95
					if not report.valid:
						failed += 1
					print("REDISTRIBUTION ",JSON.stringify(report))
	checked += 1
	if not _density_contract():
		failed += 1
	model.free()
	print("Human groom front redistribution: %d passed, %d failed"%[checked-failed,failed])
	quit(0 if failed==0 else 1)

func _density_contract() -> bool:
	var front := Vector3(0,1.640,0.12)
	var back := Vector3(0,1.640,-0.05)
	var valid: bool = true
	for bias: float in BIASES:
		for volume: float in VOLUMES:
			for margin: float in [-0.001,0.0,0.001,0.003,0.005,0.007,0.012,0.018,0.023,0.028,0.040]:
				for point: Vector3 in [front,back]:
					var old: float = Region.density(point,margin,bias,Samples.TRANSITION_M,volume)
					valid = valid and old==Region.density(point,margin,bias,Samples.TRANSITION_M,volume,0.0)
					for band_bias: float in [0.5,1.0]:
						var value: float = Region.density(point,margin,bias,Samples.TRANSITION_M,volume,band_bias)
						valid = valid and value>=0.0 and value<=1.0 and (margin>0.0 or value==0.0)
	valid = valid and Region.front_band_weight(front,0.003)==0.0 and Region.front_band_weight(front,0.028)==0.0 and Region.front_band_weight(front,0.007)==1.0 and Region.front_band_weight(front,0.018)==1.0
	valid = valid and Region.front_band_weight(back,0.012)==0.0
	print("BAND DENSITY CONTRACT ",valid)
	return valid

func _band(margin: float) -> int:
	return 0 if margin<0.003 else (1 if margin<0.007 else (2 if margin<0.018 else 3))

func _measure(data: Dictionary) -> Dictionary:
	var points: PackedVector3Array = data.positions
	var front: Array[int] = [0,0,0,0]
	var front_low: Array[int] = [0,0,0,0]
	var all: Array[int] = [0,0,0,0]
	var temporal: int = 0
	var posterior: int = 0
	var crown: int = 0
	var posterior_crown: int = 0
	var valid: bool = true
	var occupied: Dictionary = {}
	var front_ids := PackedInt32Array()
	var deep_ids := PackedInt32Array()
	for i: int in points.size():
		var point: Vector3 = points[i]
		var margin: float = data.margins[i]
		valid = valid and point.is_finite() and margin>0.0 and absf(Mask.signed_margin(point)-margin)<0.000001
		occupied[point] = true
		var azimuth: float = rad_to_deg(atan2(absf(point.x),point.z-Mask.CENTER_Z))
		var band: int = _band(margin)
		all[band] += 1
		if azimuth<65.0:
			front[band] += 1
			front_ids.append(i)
			if band==2:
				deep_ids.append(i)
			if point.y<1.650:
				front_low[band] += 1
		elif azimuth<115.0:
			temporal += 1
		else:
			posterior += 1
			if point.y>=1.650:
				posterior_crown += 1
		if point.y>=1.650:
			crown += 1
	var spacing: Dictionary = _spacing(points,data.min_spacing_m)
	var nn: PackedFloat64Array = spacing.nearest
	var front_nn := PackedFloat64Array()
	var deep_nn := PackedFloat64Array()
	for i: int in front_ids:
		front_nn.append(nn[i])
	for i: int in deep_ids:
		deep_nn.append(nn[i])
	return {"valid":valid and occupied.size()==points.size() and spacing.valid,
		"front_bands":front,"front_bands_below_crown":front_low,"all_bands":all,
		"temporal":temporal,"posterior":posterior,"crown":crown,"posterior_crown":posterior_crown,
		"front_dense_count":data.front_dense_count,"spacing_floor_mm":data.min_spacing_m*1000.0,
		"nearest_mm":_summary(nn),"front_nearest_mm":_summary(front_nn),"front_7_18_nearest_mm":_summary(deep_nn)}

## Exact Euclidean nearest-neighbor distance using a bounded spatial grid.
## Search additional rings only if the nearest candidate is farther than
## the guaranteed distance to all cells beyond the searched cube.
func _spacing(points: PackedVector3Array, floor_m: float) -> Dictionary:
	var cell_size: float = floor_m*2.0
	var grid: Dictionary = {}
	var cells: Array[Vector3i] = []
	for i: int in points.size():
		var cell := Vector3i((points[i]/cell_size).floor())
		cells.append(cell)
		if not grid.has(cell):
			grid[cell] = []
		grid[cell].append(i)
	var nearest := PackedFloat64Array()
	nearest.resize(points.size())
	var valid: bool = true
	for i: int in points.size():
		var cell: Vector3i = cells[i]
		var best: float = INF
		var proven: bool = false
		for ring: int in range(1,9):
			for x: int in range(-ring,ring+1):
				for y: int in range(-ring,ring+1):
					for z: int in range(-ring,ring+1):
						if ring>1 and maxi(absi(x),maxi(absi(y),absi(z)))!=ring:
							continue
						for j: int in grid.get(cell+Vector3i(x,y,z),[]):
							if i!=j:
								best = minf(best,points[i].distance_squared_to(points[j]))
			if best<=pow(float(ring)*cell_size,2.0):
				proven = true
				break
		var distance: float = sqrt(best)
		valid = valid and proven and distance>=floor_m-0.000001
		nearest[i] = distance*1000.0
	return {"valid":valid,"nearest":nearest}

func _summary(values: PackedFloat64Array) -> Dictionary:
	if values.is_empty():
		return {}
	values.sort()
	var sum: float = 0.0
	for value: float in values:
		sum += value
	return {"min":values[0],"mean":sum/values.size(),"p10":values[floori((values.size()-1)*0.1)],
		"p50":values[floori((values.size()-1)*0.5)],"p90":values[floori((values.size()-1)*0.9)]}
