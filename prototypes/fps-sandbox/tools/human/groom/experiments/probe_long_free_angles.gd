extends SceneTree
## Paired rest-pose comparison. Fixed arc sampling makes distance and
## tangent metrics comparable even when the generators use different knots.
const BASELINE_PATH: String = "res://systems/character/groom/curves/reference_long_straight.gd"
const CANDIDATE_PATH: String = "res://systems/character/groom/curves/reference_long_gravity.gd"
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const ARC_STEP: float = 0.008
const DISTANCE_LIMIT: float = 0.150
const LENGTH_TOLERANCE: float = 0.000002
const NEAR_SKIN_M: float = 0.010
const FREE_SPAN_M: float = 0.012
const TANGENT_DOT: float = 0.25
const JAW_DEPTH_M: float = 0.040
var checks: int = 0
var outliers: Array = []
var active_id: int = -1
var active_bounds: AABB
var active_label: String = ""
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var baseline_path: String = BASELINE_PATH
	var candidate_path: String = CANDIDATE_PATH
	for arg: String in args:
		if arg.begins_with("--baseline-script="):
			baseline_path = arg.trim_prefix("--baseline-script=")
		elif arg.begins_with("--candidate-script="):
			candidate_path = arg.trim_prefix("--candidate-script=")
	var baseline: GDScript = _load_generator(baseline_path)
	var candidate: GDScript = null if "--baseline-only" in args else _load_generator(candidate_path)
	if not expect(baseline!=null,"Independent baseline available"):
		quit(1)
		return
	if baseline!=null and not expect(not baseline.source_code.contains("reference_long_gravity.gd"),"Baseline is not a gravity wrapper; provide frozen source"):
		quit(1)
		return
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	dna.set_morph("gender",-0.7)
	dna.set_morph("head_width",-0.6)
	var canonical := Roots.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(dna) and canonical.load_canonical(appearance.body_mesh().mesh),"Actual feminine foundation"):
		model.free()
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var fitted: Dictionary = canonical.evaluate(body)
	var surface := Surface.new()
	if not expect(surface.fit(body) and surface.prepare_contacts(),"Fitted rest contacts"):
		model.free()
		quit(1)
		return
	var ids: Array[int] = Distribution.select(fitted.positions,768 if "--all" in args else 192)
	var bounds := AABB(fitted.positions[0],Vector3.ZERO)
	for point: Vector3 in fitted.positions:
		bounds = bounds.expand(point)
	print("LONG_GRAVITY_FIXTURE roots=",ids.size()," bounds=",bounds," ids_hash=",hash(ids)," baseline=",baseline_path)
	var original: Dictionary = fitted.duplicate(true)
	var baseline_arity: int = _generate_arity(baseline)
	var before: Dictionary = {}
	var prior: Dictionary = {}
	if expect(baseline_arity in [3,4],"Supported independent baseline API"):
		prior = baseline.generate(fitted,ids,1.0,surface) if baseline_arity==4 else baseline.generate(fitted,ids,1.0)
		before = _evaluate("baseline",prior,fitted,ids,surface,bounds)
		expect(fitted==original,"Baseline preserves fitted anatomy")
	if candidate!=null:
		var raw: Dictionary = candidate.generate(fitted,ids,1.0,surface)
		var after: Dictionary = _evaluate("gravity",raw,fitted,ids,surface,bounds)
		expect(fitted==original,"Generators preserve fitted anatomy")
		if not before.is_empty() and not after.is_empty():
			_compare(before,after,baseline_arity==4)
	elif not "--baseline-only" in args:
		printerr("CANDIDATE_UNAVAILABLE: use --baseline-only for characterization")
		failures += 1
	var f: FileAccess = FileAccess.open(OS.get_environment("OUTLIERS_PATH"),FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify(outliers))
		f.close()
	model.free()
	print("LONG_GRAVITY_CPU checks=",checks," failures=",failures," compared=",baseline!=null and candidate!=null)
	quit(0 if failures==0 else 1)


func _load_generator(path: String) -> GDScript:
	if path.begins_with("res://"):
		return load(path) as GDScript if ResourceLoader.exists(path) else null
	if not FileAccess.file_exists(path):
		return null
	# Snapshot is a test input outside res://, not an imported project script.
	var script := GDScript.new()
	script.source_code = FileAccess.get_file_as_string(path)
	return script if script.reload()==OK else null


func _generate_arity(script: GDScript) -> int:
	for method: Dictionary in script.get_script_method_list():
		if method.name=="generate":
			return method.args.size()
	return 0


func _evaluate(label: String,raw: Dictionary,fitted: Dictionary,ids: Array[int],surface: Surface,bounds: AABB) -> Dictionary:
	if not expect(raw.size()==ids.size(),"Complete source "+label):
		return {}
	var corrected: Dictionary = Clearance.correct(fitted,raw,surface)
	if not expect(corrected.size()==ids.size(),"Complete body correction "+label):
		return {}
	var metrics: Dictionary = _new_metrics()
	active_label=label
	active_bounds=bounds
	for id: int in ids:
		if not expect(corrected.has(id) and raw.has(id),"Requested root retained "+label):
			continue
		var points: PackedVector3Array = corrected[id]
		var source: PackedVector3Array = raw[id]
		if not expect(Set.valid_curve(id,source) and Set.valid_curve(id,points) and points.size()==source.size() and points[0]==Vector3.ZERO and points[1]==source[1] and points[1].x==0.0 and points[1].z==0.0 and points[1].y>0.0,"Valid exact root and knots "+label):
			continue
		var frame := Transform3D(fitted.frames[id],fitted.positions[id])
		var world: PackedVector3Array = frame*points
		_measure_edges(source,points,world,surface,metrics)
		active_id=id
		_measure_shape(world,bounds,surface,metrics)
	expect(metrics.crossings==0 and metrics.inward==0,"No observed free segment intersections "+label)
	expect(metrics.edge_error<=LENGTH_TOLERANCE,"Clearance preserves source segment lengths "+label)
	expect(metrics.reliable>0 and metrics.lengths.size()==ids.size(),"Complete finite contact and length metrics "+label)
	expect(not metrics.tip_depth.is_empty() and metrics.tip_depth.min()>0.24 and metrics.tip_depth.max()>0.37,"Existing long-hair hem range retained "+label)
	var summary: Dictionary = _summarize(metrics)
	_profile(label,corrected,fitted,ids,surface,bounds)
	_bank_profile(label,corrected,fitted,ids,surface,bounds)
	print("LONG_GRAVITY_METRICS ",label," ",JSON.stringify(summary))
	return summary


func _new_metrics() -> Dictionary:
	return {"crossings":0,"inward":0,"reliable":0,"edge_error":0.0,"lengths":[],"peak":[],"descent_arc":[],"drop_30":[],"drop_60":[],"turn":[],"shoulder_turn":[],"neck":[],"shoulder":[],"chest":[],"neck_width":[],"shoulder_width":[],"chest_width":[],"tip_depth":[],"max_width":0.0,"lower_angle":[],"free_angle":[],"lower_horizontal":[],"free_horizontal":[],"lower_net_horizontal":[],"near_skin":0,"near_tangent":0,"near_normal_known":0,"lower_count":0,"free_count":0}


func _measure_edges(source: PackedVector3Array,local: PackedVector3Array,world: PackedVector3Array,surface: Surface,metrics: Dictionary) -> void:
	var total: float = 0.0
	for i: int in range(1,local.size()):
		var edge: float = local[i].distance_to(local[i-1])
		total += edge
		metrics.edge_error = maxf(metrics.edge_error,absf(edge-source[i].distance_to(source[i-1])))
		if i<2:
			continue
		var a: Vector3 = world[i-1]
		var b: Vector3 = world[i]
		metrics.crossings += int(not surface.segment_contact(a,b).is_empty())
		for position: Vector3 in [b,a.lerp(b,0.5)]:
			var contact: Dictionary = surface.nearest_contact(position,0.020)
			if contact.get("sign_reliable",false):
				metrics.reliable += 1
				metrics.inward += int(contact.signed_distance< -0.002)
	metrics.lengths.append(total)


func _resample(points: PackedVector3Array) -> PackedVector3Array:
	var samples := PackedVector3Array([points[0]])
	var distance: float = 0.0
	var next_sample: float = ARC_STEP
	for i: int in range(1,points.size()):
		var edge: float = points[i].distance_to(points[i-1])
		while next_sample<=distance+edge:
			samples.append(points[i-1].lerp(points[i],(next_sample-distance)/edge))
			next_sample += ARC_STEP
		distance += edge
	return samples


func _measure_shape(world: PackedVector3Array,bounds: AABB,surface: Surface,metrics: Dictionary) -> void:
	var origin: Vector3 = world[0]
	var peak: float = 0.0
	for point: Vector3 in world:
		peak = maxf(peak,point.y-origin.y)
	metrics.peak.append(peak)
	var samples: PackedVector3Array = _resample(world)
	var first_descent: float = float(samples.size()-1)*ARC_STEP
	var lower_start: Vector3 = Vector3.INF
	var lower_arc: float = 0.0
	for i: int in range(1,samples.size()):
		if samples[i].y<=origin.y-0.010:
			first_descent = float(i)*ARC_STEP
			break
	metrics.descent_arc.append(first_descent)
	metrics.drop_30.append(origin.y-_height_at_arc(samples,0.030))
	metrics.drop_60.append(origin.y-_height_at_arc(samples,0.060))
	metrics.tip_depth.append(bounds.position.y-world[-1].y)
	for i: int in range(1,samples.size()):
		var point: Vector3 = samples[i]
		var depth: float = bounds.position.y-point.y
		var width: float = absf(point.x-bounds.get_center().x)
		metrics.max_width = maxf(metrics.max_width,width)
		if i>1:
			var turn: float = rad_to_deg((samples[i-1]-samples[i-2]).angle_to(point-samples[i-1]))
			metrics.turn.append(turn)
			if depth>=0.05 and depth<0.18:
				metrics.shoulder_turn.append(turn)
		_measure_region(point,depth,width,surface,metrics)
		var a: Vector3 = samples[i-1]
		if bounds.position.y-maxf(a.y,point.y)>=JAW_DEPTH_M:
			if not lower_start.is_finite():
				lower_start = a
			lower_arc += a.distance_to(point)
			_measure_free_span(a,point,surface,metrics)
	if lower_start.is_finite() and lower_arc>0.0:
		var displacement: Vector3 = world[-1]-lower_start
		metrics.lower_net_horizontal.append(Vector2(displacement.x,displacement.z).length()/lower_arc)


func _measure_free_span(a: Vector3,b: Vector3,surface: Surface,metrics: Dictionary) -> void:
	var edge: Vector3 = b-a
	if edge.length_squared()<0.000000001:
		return
	var tangent: Vector3 = edge.normalized()
	var angle: float = rad_to_deg(tangent.angle_to(Vector3.DOWN))
	var horizontal: float = Vector2(tangent.x,tangent.z).length()
	metrics.lower_count += 1
	metrics.lower_angle.append(angle)
	metrics.lower_horizontal.append(horizontal)
	var contact: Dictionary = surface.nearest_contact(a.lerp(b,0.5),FREE_SPAN_M)
	var distance: float = contact.get("distance",FREE_SPAN_M)
	if contact.is_empty() or distance>=FREE_SPAN_M:
		metrics.free_count += 1
		metrics.free_angle.append(angle)
		if angle>6.0 and active_label=="gravity":
			outliers.append({"id":active_id,"depth_mm":(active_bounds.position.y-(a.y+b.y)*0.5)*1000.0,"angle":angle,"distance_mm":distance*1000.0})
		metrics.free_horizontal.append(horizontal)
	elif distance<=NEAR_SKIN_M:
		metrics.near_skin += 1
		var normal: Vector3 = contact.normal
		if normal.is_finite() and normal.length_squared()>0.5:
			metrics.near_normal_known += 1
			metrics.near_tangent += int(absf(tangent.dot(normal.normalized()))<=TANGENT_DOT)


func _height_at_arc(samples: PackedVector3Array,distance: float) -> float:
	var index: int = mini(floori(distance/ARC_STEP),samples.size()-1)
	var next: int = mini(index+1,samples.size()-1)
	return lerpf(samples[index].y,samples[next].y,clampf(distance/ARC_STEP-index,0.0,1.0))


func _measure_region(point: Vector3,depth: float,width: float,surface: Surface,metrics: Dictionary) -> void:
	var region: String = ""
	if depth>=-0.025 and depth<0.05:
		region = "neck"
	elif depth>=0.05 and depth<0.18:
		region = "shoulder"
	elif depth>=0.18 and depth<0.38:
		region = "chest"
	if region.is_empty():
		return
	var contact: Dictionary = surface.nearest_contact(point,DISTANCE_LIMIT)
	# Distances beyond the query radius are right-censored and reported.
	metrics[region].append(float(contact.get("distance",DISTANCE_LIMIT)))
	metrics[region+"_width"].append(width)


func _distribution(values: Array,scale: float = 1.0) -> Dictionary:
	if values.is_empty():
		return {"n":0}
	values.sort()
	var total: float = 0.0
	for value: float in values:
		total += value
	return {"n":values.size(),"min":float(values[0])*scale,"mean":total/values.size()*scale,"p50":float(values[values.size()/2])*scale,"p95":float(values[mini(values.size()-1,int(values.size()*0.95))])*scale,"max":float(values[-1])*scale}


func _summarize(metrics: Dictionary) -> Dictionary:
	var summary: Dictionary = {"crossings":metrics.crossings,"inward":metrics.inward,"reliable":metrics.reliable,"max_edge_error_um":metrics.edge_error*1e6,"full_width_mm":metrics.max_width*2000.0}
	for key: String in ["lengths","peak","descent_arc","drop_30","drop_60","tip_depth","neck","shoulder","chest","neck_width","shoulder_width","chest_width"]:
		summary[key] = _distribution(metrics[key],1000.0)
	for key: String in ["turn","shoulder_turn"]:
		summary[key] = _distribution(metrics[key])
	for key: String in ["lower_angle","free_angle","lower_horizontal","free_horizontal","lower_net_horizontal"]:
		summary[key] = _distribution(metrics[key])
	var lower_count: int = metrics.lower_count
	summary["dry_occupancy"] = {"lower_samples":lower_count,"free_fraction":float(metrics.free_count)/maxi(1,lower_count),"near_skin_fraction":float(metrics.near_skin)/maxi(1,lower_count),"near_tangent_fraction":float(metrics.near_tangent)/maxi(1,lower_count),"conditional_tangent_fraction":float(metrics.near_tangent)/maxi(1,metrics.near_normal_known),"near_normal_known":metrics.near_normal_known}
	expect(lower_count>0 and metrics.lower_net_horizontal.size()==metrics.lengths.size(),"Measured below-jaw spans on every guide")
	for key: String in ["neck","shoulder","chest"]:
		var censored: int = 0
		for value: float in metrics[key]:
			censored += int(value>=DISTANCE_LIMIT)
		summary[key]["censored"] = censored
		expect(not metrics[key].is_empty(),"Measured "+key+" region")
	return summary


func _compare(before: Dictionary,after: Dictionary,gravity_baseline: bool) -> void:
	var delta: Dictionary = {}
	for key: String in ["peak","descent_arc","drop_30","drop_60","turn","shoulder_turn","neck","shoulder","chest","neck_width","shoulder_width","chest_width","lengths","tip_depth","lower_angle","free_angle","lower_horizontal","free_horizontal","lower_net_horizontal"]:
		if before[key].n>0 and after[key].n>0:
			delta[key] = {"mean":after[key].mean-before[key].mean,"p95":after[key].p95-before[key].p95}
	delta["full_width_mm"] = after.full_width_mm-before.full_width_mm
	for key: String in ["free_fraction","near_skin_fraction","near_tangent_fraction","conditional_tangent_fraction"]:
		delta[key] = after.dry_occupancy[key]-before.dry_occupancy[key]
	# Skin distance remains diagnostic: minimization creates the rejected
	# wet-hair appearance. Relative dry geometry gates are evaluated below.
	_dry_gates(before,after,gravity_baseline)
	print("LONG_GRAVITY_DELTA candidate_minus_baseline ",JSON.stringify(delta))


func _dry_gates(before: Dictionary,after: Dictionary,gravity_baseline: bool) -> void:
	expect(after.dry_occupancy.free_fraction>=0.25,"Substantial free spans below jaw")
	expect(after.dry_occupancy.near_tangent_fraction<=0.60,"Bounded near-skin tangent occupancy")
	expect(after.free_angle.n>0 and after.free_horizontal.n>0,"Measurable free-span gravity direction")
	if after.free_angle.n>0 and after.free_horizontal.n>0:
		expect(after.free_angle.mean<=15.0 and after.free_horizontal.mean<=0.25,"Free spans predominantly follow gravity")
	if gravity_baseline:
		# Compare against already dry V13.2, not the wet V9 negative control.
		expect(after.dry_occupancy.free_fraction>=before.dry_occupancy.free_fraction-0.03,"Retain free occupancy")
		expect(after.dry_occupancy.near_tangent_fraction<=before.dry_occupancy.near_tangent_fraction+0.03,"Retain dry drape")
		expect(after.lower_angle.mean<=before.lower_angle.mean+0.25 and after.lower_horizontal.mean<=before.lower_horizontal.mean+0.005,"Retain lower verticality")
		expect(after.free_angle.mean<=before.free_angle.mean+0.25 and after.free_horizontal.mean<=before.free_horizontal.mean+0.005,"Retain free verticality")
	expect(after.free_angle.p95<=6.0,"Free angle p95 <=6 degrees")
	expect(after.full_width_mm<=before.full_width_mm+2.0,"No lateral widening")
	expect(after.descent_arc.mean<=before.descent_arc.mean+ARC_STEP*1000.0,"Early root fall retained within one sample")
	expect(after.peak.p95<=before.peak.p95+2.0,"Bounded upper root lift")
	expect(after.shoulder_turn.p95<=before.shoulder_turn.p95+3.0 and after.turn.p95<=before.turn.p95+3.0,"Bounded angular discontinuity p95")
	expect(after.full_width_mm<=before.full_width_mm+40.0,"Bounded dry lateral spread")
	expect(absf(after.tip_depth.mean-before.tip_depth.mean)<20.0,"Comparable long-hair hem")
	expect(absf(after.lengths.mean/before.lengths.mean-1.0)<=0.10,"Comparable mean guide arc length")


func expect(ok: bool,message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok

func _profile(label:String,curves:Dictionary,fitted:Dictionary,ids:Array[int],surface:Surface,bounds:AABB)->void:
	var c:Vector3=bounds.get_center()
	var half:Vector3=bounds.size*0.5
	var lines:Dictionary={}
	for id:int in ids:
		lines[id]=Transform3D(fitted.frames[id],fitted.positions[id])*curves[id]
	for depth:float in [-0.06,-0.03,-0.015,0.0,0.03,0.06,0.10,0.15,0.20]:
		var y:float=bounds.position.y-depth
		for side:float in [-1.0,1.0]:
			var zs:Array[float]=[]
			var gaps:Array[float]=[]
			var front_x:Array[float]=[]
			var zones:Array[int]=[0,0,0,0]
			var lane_bins:Array[int]=[]
			lane_bins.resize(30)
			lane_bins.fill(0)
			var bins:Array[int]=[]
			bins.resize(25)
			bins.fill(0)
			for id:int in ids:
				var line:PackedVector3Array=lines[id]
				for i:int in range(1,line.size()):
					if line[i-1].y>=y and line[i].y<y:
						var p:Vector3=line[i-1].lerp(line[i],(line[i-1].y-y)/(line[i-1].y-line[i].y))
						if (p.x-c.x)*side<=0.0:
							break
						var hit:Dictionary=surface.segment_contact(Vector3(c.x+side*0.25,y,p.z),Vector3(c.x,y,p.z))
						if not hit.is_empty() and (p.x-hit.point.x)*side>=0.001:
							zs.append((p.z-c.z)*1000.0)
							var lane:int=clampi(floori((p.z-c.z)/0.005)+10,0,29)
							lane_bins[lane]+=1
							if p.z-c.z>0.065:
								var q:Vector3=(line[0]-c)/half
								zones[clampi(int((q.z+1.0)*2.0),0,3)]+=1
							gaps.append((p.x-hit.point.x)*side*1000.0)
							var bin:int=floori((p.z-c.z)/0.010)+12
							if bin>=0 and bin<25:
								bins[bin]+=1
						var f:Dictionary=surface.segment_contact(Vector3(p.x,y,c.z+0.4),Vector3(p.x,y,c.z-0.4))
						if not f.is_empty() and p.z>=f.point.z+0.001:
							front_x.append(absf(p.x-c.x)*1000.0)
						break
			print("PROFILE ",label," ",JSON.stringify({"depth_mm":depth*1000.0,"side":side,"z":_distribution(zs),"gap":_distribution(gaps),"front_x":_distribution(front_x),"bins":bins,"lane_bins":lane_bins,"leading_root_z_zones":zones}))

func _bank_profile(label: String,curves: Dictionary,fitted: Dictionary,ids: Array[int],surface: Surface,bounds: AABB) -> void:
	var c: Vector3 = bounds.get_center()
	for depth: float in [0.100,0.120,0.140,0.160,0.180,0.200,0.270]:
		var y: float = bounds.position.y-depth
		for side: float in [-1.0,1.0]:
			var xs: Array[float] = []
			var roots: Array[int] = []
			var groups: Array[int] = [0,0,0,0,0,0,0,0]
			for id: int in ids:
				var line: PackedVector3Array = Transform3D(fitted.frames[id],fitted.positions[id])*curves[id]
				for i: int in range(1,line.size()):
					if line[i-1].y>=y and line[i].y<y:
						var p: Vector3 = line[i-1].lerp(line[i],(line[i-1].y-y)/(line[i-1].y-line[i].y))
						if (p.x-c.x)*side<=0.0:
							break
						var hit: Dictionary = surface.segment_contact(Vector3(p.x,y,c.z+0.6),Vector3(p.x,y,c.z-0.6))
						if not hit.is_empty() and p.z>=hit.point.z-0.0001:
							xs.append(absf(p.x-c.x)*1000.0)
							roots.append(id)
							var qz: float = (fitted.positions[id].z-c.z)/(bounds.size.z*0.5)
							groups[clampi(floori((qz+1.0)*4.0),0,7)]+=1
						break
			xs.sort()
			var low: float = xs[int((xs.size()-1)*0.1)] if not xs.is_empty() else 0.0
			var high: float = xs[int((xs.size()-1)*0.9)] if not xs.is_empty() else 0.0
			print("BANK_PROFILE ",label," ",JSON.stringify({"depth_mm":depth*1000,"side":side,"count":xs.size(),"p10":low,"p90":high,"width80":high-low,"groups":groups,"ids":roots}))
