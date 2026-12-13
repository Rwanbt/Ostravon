extends SceneTree

const Contact = preload("res://systems/character/groom/rendering/scalp_dense_contact.gd")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Samples = preload("res://systems/character/groom/anatomy/scalp_surface_samples.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Surface = preload("res://systems/character/groom/anatomy/body_pick_surface.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const Strands = preload("res://systems/character/groom/rendering/scalp_strand_expansion.gd")
const MODEL = preload("res://assets/characters/human/human_foundation.glb")
const COUNT: int = 3072
const STRIDE: int = 8
var checks: int = 0
var failures: int = 0
var _reference_sampling: bool = false
var _population: int = COUNT
var _stride: int = STRIDE

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_reference_sampling = "--reference-sampling" in OS.get_cmdline_user_args()
	if _reference_sampling:
		_population = 49152
		_stride = 128
		if "--all" in OS.get_cmdline_user_args():
			quit(1)
			return
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	var dna := DNA.new()
	var canonical := Roots.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(dna) and canonical.load_canonical(appearance.body_mesh().mesh),"Actual neutral foundation"):
		model.free()
		quit(1)
		return
	var body: MeshInstance3D = appearance.body_mesh()
	var neutral: Dictionary = canonical.evaluate(body)
	var sampler := Samples.new()
	if not expect(sampler.configure(body.mesh,neutral.positions,_population,1.0 if _reference_sampling else 0.0,0.5 if _reference_sampling else 0.0,0.5 if _reference_sampling else 0.0,0.0,1.0 if _reference_sampling else 0.0),"Real sampled follicles"):
		model.free()
		quit(1)
		return
	dna.set_morph("gender",-0.7)
	dna.set_morph("head_width",-0.6)
	if expect(appearance.apply_anatomy(dna),"Feminine review morphology"):
		var samples: Dictionary = sampler.evaluate(body)
		if _reference_sampling:
			var binding: Dictionary = sampler.part_parent_ids(neutral)
			if not expect(not binding.is_empty() and binding.parents.size()==_population,"Reference same-side binding"):
				quit(1)
				return
			samples.parents = binding.parents
			print("REFERENCE_SAMPLING moved=",sampler.part_resample_stats.moved.size()," reassigned=",binding.changed)
		_actual(body,canonical.evaluate(body),samples)
	model.free()
	print("DENSE_CONTACT_CPU checks=",checks," failures=",failures)
	print("Human groom dense contact: %d passed, %d failed" % [checks - failures, failures])
	quit(0 if failures==0 else 1)

func _actual(body: MeshInstance3D,fitted: Dictionary,samples: Dictionary) -> void:
	var surface := Surface.new()
	if not expect(surface.fit(body) and surface.prepare_contacts(),"Fitted rest surface"):
		return
	var ids: Array[int] = []
	for id: int in fitted.positions.size():
		ids.append(id)
	var generator: GDScript = load("res://systems/character/groom/curves/reference_long_gravity.gd")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--generator-script="):
			generator = GDScript.new()
			generator.source_code = FileAccess.get_file_as_string(arg.trim_prefix("--generator-script="))
			if not expect(generator.reload()==OK,"Independent generator snapshot"):
				return
	var raw: Dictionary = generator.generate(fitted,ids,1.0,surface)
	var guides: Dictionary = Clearance.correct(fitted,raw,surface)
	if not expect(guides.size()==ids.size(),"All canonical parent guides"):
		return
	var world: Dictionary[int,PackedVector3Array] = {}
	for id: int in guides:
		world[id] = Transform3D(fitted.frames[id],fitted.positions[id])*guides[id]
	# Keep the original zero-spread regression and qualify the selected
	# dry straight review mode against the same immutable guide fixture.
	var spreads: Array[float] = [0.0,0.6]
	if _reference_sampling:
		spreads = [0.6]
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--spread="):
			spreads = [float(arg.trim_prefix("--spread="))]
	for spread: float in spreads:
		print("DENSE_CONTACT_CONFIGURATION spread=",spread)
		var expanded: Dictionary = Strands.expand(samples,fitted.positions,fitted.normals,world,{},{"lock_transport":1.0,"lock_spread":spread,"regional_taper":1.0 if _reference_sampling else 0.0})
		if not expect(not expanded.is_empty() and expanded.curves.size()==_population and expanded.omitted==0,"All transported daughters"):
			continue
		_measure(expanded.curves,surface,spread>0.0)

func _metrics() -> Dictionary:
	return {"strands":0,"crossing_strands":0,"crossing_segments":0,"inward_strands":0,"worst_mm":0.0,"reliable":0,"turns":[],"max_turn":0.0}

func _inspect(points: PackedVector3Array,surface: Surface,metrics: Dictionary) -> void:
	var crossed: bool = false
	var inward: bool = false
	for i: int in range(2,points.size()):
		var a: Vector3 = points[i-1]
		var b: Vector3 = points[i]
		if not surface.segment_contact(a,b).is_empty():
			crossed = true
			metrics.crossing_segments += 1
		for position: Vector3 in [b,a.lerp(b,0.5)]:
			var contact: Dictionary = surface.nearest_contact(position,0.020)
			if contact.get("sign_reliable",false):
				metrics.reliable += 1
				metrics.worst_mm = minf(metrics.worst_mm,contact.signed_distance*1000.0)
				inward = inward or contact.signed_distance< -0.002
		var turn: float = rad_to_deg((a-points[i-2]).angle_to(b-a))
		metrics.turns.append(turn)
		metrics.max_turn = maxf(metrics.max_turn,turn)
	metrics.strands += 1
	metrics.crossing_strands += int(crossed)
	metrics.inward_strands += int(inward)

func _measure(curves: Dictionary,surface: Surface,offline_grid: bool = false) -> void:
	var before: Dictionary = _metrics()
	var after: Dictionary = _metrics()
	var stats: Dictionary = {"fast_edges":0,"tested_edges":0,"corrected_edges":0,"nearest_queries":0,"ray_queries":0,"grid_hits":0,"grid_misses":0,"grid_certified_edges":0}
	var cache: Dictionary = Contact.create_cache(surface) if offline_grid or "--grid" in OS.get_cmdline_user_args() else {}
	var correction_us: int = 0
	var max_length_error: float = 0.0
	var unchanged: int = 0
	var max_shift: float = 0.0
	var changed_shifts: Array[float] = []
	var deterministic_checked: bool = false
	var stride: int = 1 if "--all" in OS.get_cmdline_user_args() else _stride
	for id: int in curves:
		if id%stride!=0:
			continue
		var points: PackedVector3Array = curves[id]
		_inspect(points,surface,before)
		var started: int = Time.get_ticks_usec()
		var result: Dictionary = Contact.correct_with_stats(points,surface,cache)
		correction_us += Time.get_ticks_usec()-started
		if not expect(not result.is_empty(),"No omitted daughter "+str(id)):
			continue
		var output: PackedVector3Array = result.points
		if not expect(output.size()==points.size() and output[0]==points[0] and output[1]==points[1],"Exact root and first edge "+str(id)):
			continue
		var length_error: float = _relative_length_error(points,output)
		max_length_error = maxf(max_length_error,length_error)
		expect(length_error<=0.001,"Arc length preserved "+str(id))
		var strand_shift: float = 0.0
		for i: int in range(2,points.size()):
			strand_shift = maxf(strand_shift,points[i].distance_to(output[i]))
		max_shift = maxf(max_shift,strand_shift)
		if points!=output:
			changed_shifts.append(strand_shift)
			if not deterministic_checked:
				expect(Contact.correct_with_stats(points,surface,cache).get("points",PackedVector3Array())==output,"Deterministic corrected daughter")
				deterministic_checked = true
		unchanged += int(points==output)
		for key: String in stats:
			stats[key] += result[key]
		_inspect(output,surface,after)
	expect(before.strands==_population/stride and after.strands==before.strands,"Complete paired dense sample")
	expect(after.crossing_segments==0 and after.inward_strands==0,"Zero observed crossings or inward >2mm")
	expect(after.reliable>0,"Actual body contact coverage")
	_print_metrics("before",before)
	_print_metrics("after",after)
	expect(after.p95_turn<=before.p95_turn+1.0 and after.max_turn<=before.max_turn+1.0,"No material global tangent discontinuity regression")
	changed_shifts.sort()
	var shift_p95: float = changed_shifts[mini(changed_shifts.size()-1,int(changed_shifts.size()*0.95))] if not changed_shifts.is_empty() else 0.0
	print("DENSE_CONTACT_PERF ",JSON.stringify(stats)," correction_ms=",correction_us/1000.0," estimated_49152_ms=",float(correction_us)/1000.0*49152/maxi(1,after.strands)," unchanged=",unchanged," max_relative_length_error=",max_length_error," changed_p95_shift_mm=",shift_p95*1000.0," max_shift_mm=",max_shift*1000.0)

func _relative_length_error(source: PackedVector3Array,output: PackedVector3Array) -> float:
	var original: float = 0.0
	var actual: float = 0.0
	for i: int in range(1,source.size()):
		var length: float = source[i].distance_to(source[i-1])
		var corrected: float = output[i].distance_to(output[i-1])
		original += length
		actual += corrected
		expect(absf(corrected-length)<=Clearance.LENGTH_TOLERANCE,"Segment length preserved")
	return absf(actual-original)/original

func _print_metrics(label: String,metrics: Dictionary) -> void:
	var turns: Array = metrics.turns
	turns.sort()
	metrics.erase("turns")
	metrics["p95_turn"] = turns[mini(turns.size()-1,int(turns.size()*0.95))] if not turns.is_empty() else 0.0
	print("DENSE_CONTACT ",label," ",JSON.stringify(metrics))

func expect(condition: bool,message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition
