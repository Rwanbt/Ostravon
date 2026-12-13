extends SceneTree
## Engineering regression on the fitted feminine review anatomy, not photo
## calibration. Each guide contributes at most one sample per plane.
const Generator = "res://systems/character/groom/curves/reference_long_gravity.gd"
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const LEVELS: Dictionary = {"jaw":0.040,"clavicle":0.100,"upper_chest":0.180,"mid_chest":0.270,"hem":0.365}
const STEP: float = 0.008
const BIN: float = 0.005
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var generator: GDScript = load(Generator)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--candidate-script="):
			var path: String = arg.trim_prefix("--candidate-script=")
			generator = GDScript.new()
			generator.source_code = FileAccess.get_file_as_string(path)
			if not expect(generator.reload()==OK,"Load independent candidate snapshot"):
				quit(1)
				return
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	dna.set_morph("gender",-0.7)
	dna.set_morph("head_width",-0.6)
	var canonical := Roots.new()
	if expect(appearance.bind_model(model) and appearance.apply_anatomy(dna) and canonical.load_canonical(appearance.body_mesh().mesh),"Actual feminine review foundation"):
		var body: MeshInstance3D = appearance.body_mesh()
		var surface := Surface.new()
		if expect(surface.fit(body) and surface.prepare_contacts(),"Fitted rest surface"):
			_measure(generator,canonical.evaluate(body),surface)
	model.free()
	print("LONG_FRONT_BANK_CPU checks=",checks," failures=",failures)
	print("Human groom long front bank: %d passed, %d failed" % [checks - failures, failures])
	quit(0 if failures==0 else 1)

func _measure(generator: GDScript,fitted: Dictionary,surface: Surface) -> void:
	if not expect(fitted.positions.size()==Set.ROOT_COUNT and Set.ROOT_COUNT==768,"All canonical roots"):
		return
	var ids: Array[int] = []
	var bounds := AABB(fitted.positions[0],Vector3.ZERO)
	for id: int in fitted.positions.size():
		ids.append(id)
		bounds = bounds.expand(fitted.positions[id])
	var original: Dictionary = fitted.duplicate(true)
	var raw: Dictionary = generator.generate(fitted,ids,1.0,surface)
	var corrected: Dictionary = Clearance.correct(fitted,raw,surface)
	if not expect(raw.size()==768 and corrected.size()==768 and fitted==original,"Complete guides and unchanged anatomy"):
		return
	var banks: Dictionary = {}
	for level: String in LEVELS:
		banks[level] = [_bank(),_bank()]
	banks["tips"] = [_bank(),_bank()]
	var metrics: Dictionary = {"valid":0,"crossings":0,"inward":0,"reliable":0,"edge_error":0.0,"arc_error":0.0,"max_x":0.0,"lower":0,"free":0,"near_tangent":0,"free_angle":0.0,"free_horizontal":0.0,"lower_angle":0.0,"turn":[],"descent":[],"peak":[],"tip_depth":[]}
	for id: int in ids:
		if not expect(raw.has(id) and corrected.has(id),"Retained root "+str(id)):
			continue
		var source: PackedVector3Array = raw[id]
		var local: PackedVector3Array = corrected[id]
		if not expect(Set.valid_curve(id,source) and Set.valid_curve(id,local) and local.size()==source.size() and local[0]==Vector3.ZERO and local[1]==source[1] and local[1].x==0.0 and local[1].z==0.0 and local[1].y>0.0,"Valid pinned guide "+str(id)):
			continue
		var world: PackedVector3Array = Transform3D(fitted.frames[id],fitted.positions[id])*local
		_check_geometry(source,local,world,bounds,surface,metrics)
		_measure_banks(world,bounds,surface,banks)
		metrics.valid += 1
	_check_dry(metrics)
	for level: String in banks:
		var left: Dictionary = _summary(banks[level][0])
		var right: Dictionary = _summary(banks[level][1])
		print("LONG_FRONT_BANK ",level," ",JSON.stringify([left,right]))
		if level in ["mid_chest","hem","tips"]:
			_check_bank(level,left,right)

func _bank() -> Dictionary:
	return {"all":0,"visible":0,"x":[],"gap":[],"depth":[],"bins":{}}

func _measure_banks(points: PackedVector3Array,bounds: AABB,surface: Surface,banks: Dictionary) -> void:
	for level: String in LEVELS:
		var y: float = bounds.position.y-float(LEVELS[level])
		for i: int in range(1,points.size()):
			var a: Vector3 = points[i-1]
			var b: Vector3 = points[i]
			if a.y>=y and b.y<y:
				_add_bank(a.lerp(b,(a.y-y)/(a.y-b.y)),bounds,surface,banks[level])
				break
	_add_bank(points[-1],bounds,surface,banks["tips"])

func _add_bank(point: Vector3,bounds: AABB,surface: Surface,sides: Array) -> void:
	var center: Vector3 = bounds.get_center()
	var bank: Dictionary = sides[int(point.x>=center.x)]
	bank.all += 1
	# Front is +Z. Require a real body-ray hit behind the guide for the
	# chest coverage metric; side/rear silhouettes alone cannot pass.
	var hit: Dictionary = surface.segment_contact(Vector3(point.x,point.y,center.z+0.60),Vector3(point.x,point.y,center.z-0.60))
	if hit.is_empty():
		bank.visible += int(point.z>=center.z)
		return
	var gap: float = point.z-hit.point.z
	if gap< -0.0001:
		return
	bank.visible += 1
	var x: float = absf(point.x-center.x)
	bank.x.append(x*1000.0)
	bank.gap.append(gap*1000.0)
	bank.depth.append((bounds.position.y-point.y)*1000.0)
	var bin: int = floori(x/BIN)
	bank.bins[bin] = int(bank.bins.get(bin,0))+1

func _quantile(values: Array,q: float) -> float:
	return float(values[int((values.size()-1)*q)]) if not values.is_empty() else 0.0

func _summary(bank: Dictionary) -> Dictionary:
	bank.x.sort()
	bank.gap.sort()
	bank.depth.sort()
	var occupied: int = 0
	for count: int in bank.bins.values():
		occupied += int(count>=2)
	var inner: float = _quantile(bank.x,0.10)
	var outer: float = _quantile(bank.x,0.90)
	return {"all":bank.all,"visible":bank.visible,"overlap":bank.x.size(),"inner_p10_mm":inner,"outer_p90_mm":outer,"width80_mm":outer-inner,"occupied_mm":occupied*BIN*1000.0,"gap_p50_mm":_quantile(bank.gap,0.50),"gap_p90_mm":_quantile(bank.gap,0.90),"depth_p10_mm":_quantile(bank.depth,0.10),"depth_p50_mm":_quantile(bank.depth,0.50),"depth_p90_mm":_quantile(bank.depth,0.90)}

func _check_bank(level: String,left: Dictionary,right: Dictionary) -> void:
	for bank: Dictionary in [left,right]:
		expect(bank.overlap>=160,"Substantial body-overlapping front bank "+level)
		expect(bank.width80_mm>=25.0,"Central 80% front bank width "+level)
		expect(bank.occupied_mm>=40.0,"Multiple guides across occupied front bins "+level)
		expect(bank.inner_p10_mm<=65.0 and bank.outer_p90_mm<=100.0,"Inward fill without outer fan "+level)
	expect(minf(left.width80_mm,right.width80_mm)>0.0 and maxf(left.width80_mm,right.width80_mm)<=1.30*minf(left.width80_mm,right.width80_mm),"Symmetric robust bank widths "+level)
	expect(maxi(left.overlap,right.overlap)<=1.25*mini(left.overlap,right.overlap),"Balanced visible guide counts "+level)
	if level=="tips":
		for bank: Dictionary in [left,right]:
			expect(bank.depth_p10_mm>=380.0 and bank.depth_p90_mm<=465.0 and bank.depth_p90_mm-bank.depth_p10_mm<=55.0,"Bounded long hem distribution")
		expect(absf(left.depth_p50_mm-right.depth_p50_mm)<=20.0,"Balanced hem height")

func _check_geometry(source: PackedVector3Array,local: PackedVector3Array,world: PackedVector3Array,bounds: AABB,surface: Surface,m: Dictionary) -> void:
	var source_arc: float = 0.0
	var arc: float = 0.0
	var peak: float = 0.0
	for i: int in range(1,local.size()):
		var length: float = local[i].distance_to(local[i-1])
		var expected: float = source[i].distance_to(source[i-1])
		arc += length
		source_arc += expected
		m.edge_error = maxf(m.edge_error,absf(length-expected))
		peak = maxf(peak,world[i].y-world[0].y)
		m.max_x = maxf(m.max_x,absf(world[i].x-bounds.get_center().x))
		if i<2:
			continue
		var a: Vector3 = world[i-1]
		var b: Vector3 = world[i]
		m.crossings += int(not surface.segment_contact(a,b).is_empty())
		for position: Vector3 in [b,a.lerp(b,0.5)]:
			var hit: Dictionary = surface.nearest_contact(position,0.020)
			if hit.get("sign_reliable",false):
				m.reliable += 1
				m.inward += int(hit.signed_distance< -0.002)
	m.arc_error = maxf(m.arc_error,absf(arc-source_arc)/source_arc)
	m.peak.append(peak*1000.0)
	m.tip_depth.append((bounds.position.y-world[-1].y)*1000.0)
	_measure_dry(world,bounds,surface,m)

func _measure_dry(world: PackedVector3Array,bounds: AABB,surface: Surface,m: Dictionary) -> void:
	var samples := PackedVector3Array([world[0]])
	var arc: float = 0.0
	var next: float = STEP
	for i: int in range(1,world.size()):
		var length: float = world[i].distance_to(world[i-1])
		while next<=arc+length:
			samples.append(world[i-1].lerp(world[i],(next-arc)/length))
			next += STEP
		arc += length
	var descent: float = float(samples.size()-1)*STEP
	for i: int in range(1,samples.size()):
		if samples[i].y<=world[0].y-0.010:
			descent = float(i)*STEP
			break
	m.descent.append(descent*1000.0)
	for i: int in range(1,samples.size()):
		var a: Vector3 = samples[i-1]
		var b: Vector3 = samples[i]
		var tangent: Vector3 = (b-a).normalized()
		if i>1:
			m.turn.append(rad_to_deg((a-samples[i-2]).angle_to(b-a)))
		if bounds.position.y-maxf(a.y,b.y)<0.040:
			continue
		var angle: float = rad_to_deg(tangent.angle_to(Vector3.DOWN))
		m.lower += 1
		m.lower_angle += angle
		var hit: Dictionary = surface.nearest_contact(a.lerp(b,0.5),0.012)
		if hit.is_empty() or hit.distance>=0.012:
			m.free += 1
			m.free_angle += angle
			m.free_horizontal += Vector2(tangent.x,tangent.z).length()
		elif hit.distance<=0.010 and hit.normal.length_squared()>0.5:
			m.near_tangent += int(absf(tangent.dot(hit.normal.normalized()))<=0.25)

func _check_dry(m: Dictionary) -> void:
	expect(m.valid==768 and m.reliable>0,"Complete measured anatomy")
	expect(m.crossings==0 and m.inward==0,"No observed free-edge body crossings or deep inward points")
	expect(m.edge_error<=0.000002 and m.arc_error<=0.001,"Individual and total arc length preserved")
	expect(m.max_x<=0.1225,"No isolated lateral outliers beyond safety envelope")
	expect(m.lower>0 and m.free>0,"Measured dry free spans")
	var free_fraction: float = float(m.free)/maxi(1,m.lower)
	var tangent_fraction: float = float(m.near_tangent)/maxi(1,m.lower)
	var free_angle: float = m.free_angle/maxi(1,m.free)
	var free_horizontal: float = m.free_horizontal/maxi(1,m.free)
	var lower_angle: float = m.lower_angle/maxi(1,m.lower)
	m.turn.sort()
	m.peak.sort()
	m.descent.sort()
	m.tip_depth.sort()
	var turn_p95: float = _quantile(m.turn,0.95)
	var peak_p95: float = _quantile(m.peak,0.95)
	var descent_p95: float = _quantile(m.descent,0.95)
	expect(free_fraction>=0.45 and tangent_fraction<=0.40,"Dry occupancy preserved")
	expect(free_angle<=3.0 and free_horizontal<=0.05 and lower_angle<=14.0,"Predominantly vertical free fall")
	expect(turn_p95<=17.0 and peak_p95<=8.0 and descent_p95<=56.0,"Bounded root rise and angular discontinuity")
	expect(not m.tip_depth.is_empty() and _quantile(m.tip_depth,0.10)>=360.0 and _quantile(m.tip_depth,0.90)<=465.0,"Long overall hem retained")
	print("LONG_FRONT_BANK_DRY ",JSON.stringify({"valid":m.valid,"crossings":m.crossings,"inward":m.inward,"edge_error_um":m.edge_error*1e6,"arc_error":m.arc_error,"width_mm":m.max_x*2000.0,"free_fraction":free_fraction,"near_tangent_fraction":tangent_fraction,"free_angle_deg":free_angle,"free_horizontal":free_horizontal,"lower_angle_deg":lower_angle,"turn_p95_deg":turn_p95,"peak_p95_mm":peak_p95,"descent_p95_mm":descent_p95}))

func expect(ok: bool,message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok
