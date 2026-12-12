extends SceneTree

const Coils = preload("res://systems/character/groom/rendering/scalp_independent_coils.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition

func _run() -> void:
	var source: Dictionary = _fixture()
	var before: PackedByteArray = var_to_bytes(source)
	var old: Dictionary = Coils.apply(source,{0:true})
	var compact: Dictionary = Coils.apply(source,{0:true},true)
	expect(not compact.is_empty() and compact.coil_accepted>0,"Compact generation")
	expect(Coils.apply(source,{0:true},false).curves==old.curves,"Default unchanged")
	expect(var_to_bytes(source)==before,"Input immutable")
	expect(compact.parents==source.parents and compact.width_scales==source.width_scales and compact.pin_fractions==source.pin_fractions,"Physical width and metadata unchanged")
	expect(compact.curves[0]==source.curves[0] and compact.curves[1]==source.curves[1],"Protected parent and pin unchanged")
	expect(compact.curves[2]!=compact.curves[3],"Per-source phase independent")
	expect(Coils.apply(source,{0:true},true).curves==compact.curves,"Deterministic")
	_check_geometry(source,compact)
	var directory: String = ProjectSettings.globalize_path("res://../../build/human/groom-backend-audit/studio-master-4c/oracle")
	var real: Dictionary = _read_fixture(directory.path_join("curves.bin"))
	if not real.is_empty():
		_compare(real)
	elif "--require-actual" in OS.get_cmdline_user_args():
		expect(false,"Required actual 4C fixture missing")
	else:
		print("SKIP actual oracle absent")
	print("Independent compact coils: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _fixture() -> Dictionary:
	var source: Dictionary = {"curves":{},"parents":{},"width_scales":{},"pin_fractions":{},"radius":0.00004,"visual_scale":1.0}
	for id: int in 256:
		var line := PackedVector3Array([Vector3.ZERO,Vector3.UP*0.0025])
		for i: int in range(2,42):
			var angle: float = float(i-1)*TAU/6.0
			line.append(Vector3(0.0025*(cos(angle)-1.0),0.0025+0.006*float(i-1)/40.0,0.0025*sin(angle)))
		source.curves[id] = line
		source.parents[id] = 1 if id==0 else 0
		source.width_scales[id] = 0.9
	source.pin_fractions[1] = [0.5]
	return source

func _check_geometry(source: Dictionary, output: Dictionary) -> void:
	var valid: bool = true
	var changed: int = 0
	var max_edge: float = 0.0
	var max_length: float = 0.0
	for id: int in source.curves:
		var a: PackedVector3Array = source.curves[id]
		var b: PackedVector3Array = output.curves[id]
		valid = valid and a.size()==b.size() and a[0]==b[0] and a[1]==b[1]
		if a==b:
			continue
		changed += 1
		var normal: Vector3 = (a[1]-a[0]).normalized()
		var al: float = 0.0
		var bl: float = 0.0
		for i: int in range(1,a.size()):
			var ea: float = a[i].distance_to(a[i-1])
			var eb: float = b[i].distance_to(b[i-1])
			max_edge = maxf(max_edge,absf(ea-eb))
			al += ea
			bl += eb
			valid = valid and b[i].is_finite() and (b[i]-b[0]).dot(normal)>=-0.000001
		max_length = maxf(max_length,absf(al-bl))
	expect(valid and changed==output.coil_accepted and output.curves.size()==source.curves.size(),"Exact roots and local guard")
	expect(max_edge<=0.0000005 and max_length<=0.000002,"Exact segment and total lengths")
	print("Geometry max edge um=",max_edge*1e6," total um=",max_length*1e6," changed=",changed)

func _read_fixture(path: String) -> Dictionary:
	var file := FileAccess.open(path,FileAccess.READ)
	if file==null:
		return {}
	if file.get_buffer(4).get_string_from_ascii()!="OGR1":
		return {}
	var count: int = file.get_32()
	if count<1 or count>98304 or file.get_length()!=8+count*(20+42*16):
		return {}
	var source: Dictionary = {"curves":{},"parents":{},"width_scales":{},"pin_fractions":{},"radius":0.00004,"visual_scale":1.0}
	var stride: int = 1 if "--master" in OS.get_cmdline_user_args() else maxi(1,count/6144)
	for i: int in range(0,count,stride):
		file.seek(8+i*(20+42*16))
		var id: int = file.get_32()
		var points: int = file.get_32()
		var width: float = file.get_float()
		file.get_float()
		var pins: int = file.get_32()
		if points!=42 or pins!=0 or id>=98304:
			return {}
		var line := PackedVector3Array()
		for k: int in points:
			line.append(Vector3(file.get_float(),file.get_float(),file.get_float()))
		source.curves[id] = line
		# OGR1 has no canonical parent IDs; all fixture fibers are unpinned
		# profile 9. Assign a synthetic eligible parent solely for this test.
		source.parents[id] = 0
		source.width_scales[id] = width
	return source

func _distribution(source: Dictionary) -> Dictionary:
	var heights := PackedFloat64Array()
	var world := PackedFloat64Array()
	var regional: Array = [[],[],[]]
	for line: PackedVector3Array in source.curves.values():
		var h: Vector2 = Coils._height_metrics(line)*1000.0
		var normal: Vector3 = (line[1]-line[0]).normalized()
		var region: int = 0 if normal.y<0.15 else (1 if normal.y<0.65 else 2)
		heights.append(h.x)
		world.append(h.y)
		regional[region].append(h.x)
	var means: Array = []
	for values: Array in regional:
		means.append(_summary(PackedFloat64Array(values)))
	return {"normal_mm":_summary(heights),"world_y_mm":_summary(world),"regional_normal_mm":means}

func _summary(values: PackedFloat64Array) -> Dictionary:
	if values.is_empty():
		return {}
	values.sort()
	var total: float = 0.0
	for value: float in values:
		total += value
	return {"n":values.size(),"mean":total/values.size(),"p10":values[floori((values.size()-1)*0.1)],"p50":values[floori((values.size()-1)*0.5)],"p90":values[floori((values.size()-1)*0.9)],"max":values[-1]}

func _compare(source: Dictionary) -> void:
	var baseline: Dictionary = Coils.apply(source,{0:true})
	var compact: Dictionary = Coils.apply(source,{0:true},true)
	if not expect(not baseline.is_empty() and not compact.is_empty(),"Actual 4C variants"):
		return
	var original: Dictionary = _distribution(source)
	var tall: Dictionary = _distribution(baseline)
	var reduced: Dictionary = _distribution(compact)
	print("Actual source ",JSON.stringify(original))
	print("Actual independent ",JSON.stringify(tall)," accepted=",baseline.coil_accepted," rejected=",baseline.coil_rejected," ms=",baseline.coil_ms)
	print("Actual compact ",JSON.stringify(reduced)," accepted=",compact.coil_accepted," rejected=",compact.coil_rejected," ms=",compact.coil_ms)
	expect(compact.coil_accepted>=source.curves.size()*0.95,"Actual compact acceptance >=95%")
	expect(absf(reduced.normal_mm.mean-original.normal_mm.mean)<absf(tall.normal_mm.mean-original.normal_mm.mean),"Closer source normal height mean")
	expect(absf(reduced.world_y_mm.mean-original.world_y_mm.mean)<absf(tall.world_y_mm.mean-original.world_y_mm.mean),"Closer source world height mean")
	_check_geometry(source,compact)
