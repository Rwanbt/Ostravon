extends "res://tests/human_groom_front_redistribution_probe.gd"
## Neutral surface distribution only, not a render or silhouette test.
var checks: int = 0
var failures: int = 0

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _run() -> void:
	_field_contract()
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var canonical := Roots.new()
	if not appearance.bind_model(model) or not appearance.apply(DNA.new()) or not canonical.load_canonical(appearance.body_mesh().mesh):
		printerr("Neutral fixture unavailable")
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var neutral: PackedVector3Array = canonical.evaluate(body).positions
	var prefixes: Dictionary = {}
	var old := Samples.new()
	var explicit := Samples.new()
	expect(old.configure(body.mesh,neutral,3072,1.0,0.0,0.5) and explicit.configure(body.mesh,neutral,3072,1.0,0.0,0.5,0.0) and _prefix(old,3072)==_prefix(explicit,3072),"Omitted and explicit zero exact")
	for count: int in COUNTS:
		var baseline: Dictionary = {}
		for strength: float in [0.0,0.5,1.0]:
			var sampler := Samples.new()
			var started: int = Time.get_ticks_usec()
			if not sampler.configure(body.mesh,neutral,count,1.0,0.0,0.5,strength):
				expect(false,"Configure "+str(count)+"/"+str(strength))
				continue
			var data: Dictionary = sampler.evaluate(body)
			if data.is_empty():
				expect(false,"Evaluate")
				continue
			var report: Dictionary = _measure(data)
			report.merge(_edge_metrics(data))
			report.count = count
			report.strength = strength
			report.elapsed_ms = (Time.get_ticks_usec()-started)/1000.0
			expect(report.valid and data.positions.size()==count and data.hairline_irregularity==strength,"Exact count/mask/spacing")
			var parent_valid: bool = true
			for parent: int in sampler.parents:
				parent_valid = parent_valid and parent>=0 and parent<neutral.size()
			expect(parent_valid,"Existing canonical parents only")
			var prefix: Array = _prefix(sampler,18432)
			if count==18432:
				prefixes[strength] = prefix
			else:
				expect(prefix==prefixes[strength],"Stable 18432 prefix")
			var previous: Array = _prefix(sampler,count)
			for invalid: float in [-0.01,1.01,NAN,INF]:
				expect(not sampler.configure(body.mesh,neutral,256,1.0,0.0,0.5,invalid) and sampler._hairline_irregularity==strength and _prefix(sampler,count)==previous,"Invalid atomic reject")
			if strength==0.0:
				baseline = report
			else:
				expect(report.spacing_floor_mm>=baseline.spacing_floor_mm-0.000001,"No spacing floor shrink")
				expect(absf(float(report.crown)/baseline.crown-1.0)<0.10 and absf(float(report.posterior)/baseline.posterior-1.0)<0.05,"No broad crown/posterior change")
				expect(absf(float(report.edge_count)/baseline.edge_count-1.0)<0.15,"Bounded edge population")
				report.field_mean_delta = report.field_mean-baseline.field_mean
				report.positive_negative_ratio_delta = report.positive_negative_ratio-baseline.positive_negative_ratio
				if strength==1.0:
					expect(report.field_mean_delta>0.0 and report.positive_negative_ratio_delta>0.05,"Actual edge occupancy responds to signed field")
			print("IRREGULARITY ",JSON.stringify(report))
	model.free()
	print("Hairline irregularity: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _prefix(sampler: Samples, count: int) -> Array:
	return [sampler.triangles.slice(0,count*3),sampler.weights.slice(0,count),sampler.parents.slice(0,count),sampler.margins.slice(0,count)]

func _field_contract() -> void:
	var valid: bool = true
	var min_field: float = 1.0
	var max_field: float = -1.0
	for i: int in 361:
		var angle: float = deg_to_rad(float(i)-180.0)
		var point := Vector3(0.075*sin(angle),1.63,Mask.CENTER_Z+0.075*cos(angle))
		for margin: float in [-0.001,0.0,0.001,0.003,0.006,0.009,0.010,0.02]:
			var field: float = Region.irregularity_field(point,margin)
			min_field = minf(min_field,field)
			max_field = maxf(max_field,field)
			var actual_angle: float = rad_to_deg(atan2(point.x,point.z-Mask.CENTER_Z))
			valid = valid and absf(field)<=1.0 and (field==0.0 or (margin>0.0 and margin<0.010 and absf(actual_angle)<95.0))
			for bias: float in [0.0,1.0]:
				var old: float = Region.density(point,margin,bias,Samples.TRANSITION_M,0.0,0.5)
				valid = valid and old==Region.density(point,margin,bias,Samples.TRANSITION_M,0.0,0.5,0.0)
				var density: float = Region.density(point,margin,bias,Samples.TRANSITION_M,0.0,0.5,1.0)
				valid = valid and density>=0.0 and density<=1.0 and (margin>0.0 or density==0.0)
	print("FIELD range=",min_field,"..",max_field," valid=",valid)
	expect(valid and min_field< -0.5 and max_field>0.5,"Bounded signed field, support, zero legacy and probabilities")

func _edge_metrics(data: Dictionary) -> Dictionary:
	var edge: int = 0
	var positive: int = 0
	var negative: int = 0
	var sum: float = 0.0
	var sectors: Array[int] = []
	sectors.resize(26)
	sectors.fill(0)
	for i: int in data.positions.size():
		var point: Vector3 = data.positions[i]
		var margin: float = data.margins[i]
		var angle: float = rad_to_deg(atan2(point.x,point.z-Mask.CENTER_Z))
		if absf(angle)>=65.0 or margin>=0.010:
			continue
		edge += 1
		var field: float = Region.irregularity_field(point,margin)
		sum += field
		positive += int(field>=0.2)
		negative += int(field<=-0.2)
		sectors[clampi(floori((angle+65.0)/5.0),0,25)] += 1
	return {"edge_count":edge,"field_mean":sum/maxi(1,edge),"positive":positive,"negative":negative,
		"positive_negative_ratio":float(positive)/maxi(1,negative),"edge_5deg_sectors":sectors}
