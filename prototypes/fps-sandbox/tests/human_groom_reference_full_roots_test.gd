extends SceneTree
## CPU regression for reference guide coverage before independent expansion.
## Bounds qualify the neutral silhouette, not individual fibre collisions.
const LAB = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Distribution = preload("res://systems/character/groom/anatomy/scalp_guide_distribution.gd")
const Clearance = preload("res://systems/character/groom/curves/anatomical_groom_clearance.gd")
const Preview = preload("res://systems/character/groom/rendering/scalp_strand_preview.gd")
const Bob = preload("res://systems/character/groom/curves/reference_bob.gd")
const LongStraight = preload("res://systems/character/groom/curves/reference_long_straight.gd")
const PART_LIMIT_M: float = 0.010
const PART_FRACTION_LIMIT: float = 0.01
var lab: Control
var bounds: AABB
var head: Transform3D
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

func _run() -> void:
	var started: int = Time.get_ticks_msec()
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if expect(lab.ready_for_review,"Actual studio ready"):
		var backend = lab.backend
		head = backend._frame.skin_transform(&"head").orthonormalized()
		bounds = AABB(backend.fitted.positions[0],Vector3.ZERO)
		for position: Vector3 in backend.fitted.positions:
			bounds = bounds.expand(position)
		lab.dense_toggle.button_pressed = true
		lab.volume_toggle.button_pressed = true
		lab.anatomical_toggle.button_pressed = true
		_qualify(LongStraight,false)
		_qualify(Bob,true)
	lab.queue_free()
	await process_frame
	print("Reference full roots: %d passed, %d failed (%d ms)"%[checks-failures,failures,Time.get_ticks_msec()-started])
	quit(0 if failures==0 else 1)

func _qualify(generator: GDScript, is_bob: bool) -> void:
	var backend = lab.backend
	var style: String = "bob" if is_bob else "long"
	var full_ids: Array[int] = Distribution.select(backend._neutral_roots.positions,Set.ROOT_COUNT)
	var raw: Dictionary = generator.generate(backend.fitted,full_ids,1.0)
	if not expect(full_ids.size()==768 and _canonical(raw),style+" exact generated canonical set"):
		return
	var corrected: Dictionary = Clearance.correct(backend.fitted,raw,lab.pick_surface)
	if not expect(_canonical(corrected),style+" all 768 guides accepted by clearance"):
		return
	var oracle: Dictionary = {}
	var valid: bool = true
	for id: int in full_ids:
		var points: PackedVector3Array = corrected[id]
		valid = valid and Set.valid_curve(id,points) and points[0]==Vector3.ZERO and points[1]==raw[id][1]
		oracle[id] = Transform3D(backend.fitted.frames[id],backend.fitted.positions[id])*points
	expect(valid,style+" exact local anchors and valid curves")
	var authored: Dictionary = _measure(oracle,is_bob,{},oracle)
	_gate(authored,768,style+" authored")
	var sparse_metrics: Dictionary = {}
	for guide_count: int in [384,768]:
		var ids: Array[int] = Distribution.select(backend._neutral_roots.positions,guide_count)
		var batch: Dictionary = {}
		for id: int in ids:
			batch[id] = corrected[id]
		var guides := Set.new()
		var label: String = style+" "+str(guide_count)
		if not expect(batch.size()==guide_count and guides.replace_batch(batch),label+" valid authored set"):
			continue
		lab.identity.groom.curves = guides
		lab.editor.bind(guides)
		if not expect(lab._refresh("Full roots regression"),label+" published document"):
			continue
		var prepared: Dictionary = backend._prepare_volume_curves()
		if not expect(backend.posed_curves.size()==guide_count and backend.expanded_curves.size()==768-guide_count and _canonical(prepared.get("curves",{})),label+" exact intermediate counts"):
			continue
		var intermediate: Dictionary = _measure(_unpose(prepared.curves),is_bob,{},oracle)
		print(label," prepared ",intermediate)
		if guide_count==768:
			_gate(intermediate,768,label+" prepared")
			expect(intermediate.max_tip_delta_m<=0.000002,label+" prepared canonical tips preserved")
		_compare_samples(prepared,guide_count,is_bob,oracle,sparse_metrics,label)

func _compare_samples(prepared: Dictionary, guide_count: int, is_bob: bool, oracle: Dictionary, sparse: Dictionary, label: String) -> void:
	var backend = lab.backend
	var preview := Preview.new()
	var labels: Dictionary = backend._flow_labels(prepared.curves)
	for count: int in [3072,6144]:
		var result: Dictionary = preview.build(backend.body,backend._neutral_roots,backend.fitted,head,prepared,count,0.00004,1.0,lab._volume_options(),0.0,labels,1.0,1.0,0.35,0.006,0.2,0,0.0,true,{},false,0.5,1.0,1.0)
		var context: String = label+" "+str(count)
		if not expect(result.get("fibers",0)==count and result.get("surface_omitted",-1)==0 and result.get("surface_drape_transport",0.0)==1.0,context+" complete transported source"):
			continue
		var source: Dictionary = preview.source_data(result.source_token)
		if not expect(_valid_source(source,count,oracle),context+" exact sample IDs, roots and parent coverage"):
			continue
		var metrics: Dictionary = _measure(_unpose(source.curves),is_bob,source.parents,oracle)
		print(context," sampled ",metrics)
		if guide_count==384:
			sparse[count] = metrics
		else:
			_gate(metrics,count,context)
			if expect(sparse.has(count),context+" sparse comparison available"):
				expect(metrics.wide<=sparse[count].wide and metrics.central<=sparse[count].central,context+" no regression relative to sparse expansion")

func _canonical(curves: Dictionary) -> bool:
	if curves.size()!=Set.ROOT_COUNT:
		return false
	for id: int in Set.ROOT_COUNT:
		if not curves.has(id):
			return false
	return true

func _valid_source(source: Dictionary, count: int, oracle: Dictionary) -> bool:
	if source.is_empty() or source.curves.size()!=count or source.parents.size()!=count or source.root_positions.size()!=count:
		return false
	for id: int in count:
		if not source.curves.has(id) or not source.parents.has(id) or not oracle.has(source.parents[id]):
			return false
		var points: PackedVector3Array = source.curves[id]
		if points.size()<4 or points[0]!=source.root_positions[id]:
			return false
	return true

func _unpose(curves: Dictionary) -> Dictionary:
	var inverse: Transform3D = head.affine_inverse()
	var result: Dictionary = {}
	for id: int in curves:
		result[id] = inverse*curves[id]
	return result

func _measure(curves: Dictionary, is_bob: bool, parents: Dictionary, oracle: Dictionary) -> Dictionary:
	var center: Vector3 = bounds.get_center()
	var half: Vector3 = bounds.size*0.5
	var threshold: float = bounds.position.y-(0.008 if is_bob else 0.15)
	var metrics: Dictionary = {"wide":0,"central":0,"opposite":0,"wrong_parent_side":0,"max_part_distance_m":0.0,"max_tip_x_m":0.0,"max_tip_delta_m":0.0}
	for id: int in curves:
		var points: PackedVector3Array = curves[id]
		var parent: int = parents.get(id,id)
		var q: Vector3 = (points[0]-center)/half
		var part: float = -0.28+0.12*(1.0-smoothstep(-0.5,0.75,q.z)) if is_bob else 0.0
		var side: float = -1.0 if q.x<part else 1.0
		var tip: Vector3 = points[-1]
		var x: float = absf(tip.x-center.x)
		metrics.max_tip_x_m = maxf(metrics.max_tip_x_m,x)
		metrics.max_tip_delta_m = maxf(metrics.max_tip_delta_m,tip.distance_to(oracle[parent][-1]))
		metrics.wide += int(x>half.x+(0.055 if is_bob else 0.13))
		if q.z>0.0 and (tip.x-center.x)*side< -0.02:
			metrics.opposite += 1
			metrics.max_part_distance_m = maxf(metrics.max_part_distance_m,absf(q.x-part)*half.x)
			metrics.wrong_parent_side += int((oracle[parent][-1].x-center.x)*(tip.x-center.x)<=0.0)
		for point: Vector3 in points:
			if point.y<threshold and point.z>center.z+0.035 and absf(point.x-center.x)<half.x*0.65:
				metrics.central += 1
				break
	return metrics

func _gate(metrics: Dictionary, count: int, label: String) -> void:
	expect(metrics.wide==0 and metrics.central==0,label+" no extreme lateral tips or central low front strands")
	expect(metrics.opposite<=floori(count*PART_FRACTION_LIMIT) and metrics.max_part_distance_m<=PART_LIMIT_M and metrics.wrong_parent_side==0,label+" bounded adjacent-part misassignment")
