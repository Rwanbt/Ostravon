extends SceneTree
## Exact full-rebuild oracle for intermediate dependency reuse.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Preview = preload("res://systems/character/groom/rendering/scalp_strand_preview.gd")
var checks: int = 0
var failures: int = 0
var lab: Control
var prepared: Dictionary
var head: Transform3D
var labels: Dictionary
var count: int = 3072
var radius: float = 0.00004
var clump: float = 0.5
var options: Dictionary = {"variation":0.5,"max_samples":32}

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok

func _build(preview: Preview) -> Dictionary:
	return preview.build(lab.backend.body,lab.backend._neutral_roots,lab.backend.fitted,head,prepared,count,radius,1.0,options,1.0,labels,1.0,1.0,clump,0.006,0.35)

func _meta(result: Dictionary) -> Dictionary:
	var meta: Dictionary = result.duplicate(true)
	meta.erase("mesh")
	for key: String in meta.keys():
		if key.ends_with("_ms") or key.ends_with("_cache_hit"):
			meta.erase(key)
	return meta

func _same(a: Dictionary,b: Dictionary, label: String) -> void:
	if not expect(not a.is_empty() and not b.is_empty(),label+" valid"):
		return
	expect(_meta(a)==_meta(b),label+" metadata")
	expect(var_to_bytes(a.mesh.surface_get_arrays(0))==var_to_bytes(b.mesh.surface_get_arrays(0)),label+" exact arrays")

func _stage(result: Dictionary, evaluation: bool, expansion: bool, grouping: bool, label: String) -> void:
	if not expect(not result.is_empty(),label+" result"):
		return
	expect(not result.surface_cache_hit,label+" changed mesh")
	expect(result.surface_evaluate_cache_hit==evaluation,label+" evaluation dependency")
	expect(result.surface_expand_cache_hit==expansion,label+" expansion dependency")
	expect(result.surface_clump_cache_hit==grouping,label+" clump dependency")
	if evaluation:
		expect(result.surface_evaluate_ms==0.0,label+" no evaluation")
	if expansion:
		expect(result.flow_ms==0.0,label+" no flow")
	if grouping:
		expect(result.clump_ms==0.0 and result.surface_expand_ms==0.0,label+" no clump/expansion")

func _report(label: String,result: Dictionary) -> void:
	var selected: Dictionary = {}
	for key: String in ["surface_build_ms","surface_evaluate_ms","surface_expand_ms","surface_mesh_ms","flow_ms","clump_ms","surface_evaluate_cache_hit","surface_expand_cache_hit","surface_clump_cache_hit","surface_cache_hit"]:
		selected[key] = result.get(key)
	print("STAGE ",label," ",JSON.stringify(selected))

func _run() -> void:
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not expect(lab.ready_for_review,"Studio ready"):
		quit(1)
		return
	lab.groom_start_menu.select(1)
	lab.groom_guide_density.select(1)
	lab.groom_hairline_flow.value = 50
	if not expect(lab.generate_groom(),"Generate anatomical coiffure"):
		quit(1)
		return
	lab.dense_toggle.button_pressed = true
	lab.volume_toggle.button_pressed = true
	prepared = lab.backend._prepare_volume_curves()
	head = lab.backend._frame.skin_transform(&"head").orthonormalized()
	labels = lab.backend._flow_labels(prepared.curves)
	var preview := Preview.new()
	var a: Dictionary = _build(preview)
	if not expect(not a.is_empty() and a.fibers==count,"Initial geometry"):
		quit(1)
		return
	_stage(a,false,false,false,"cold")
	_report("cold",a)
	radius = 0.00005
	var b: Dictionary = _build(preview)
	_stage(b,true,true,true,"radius")
	_same(b,_build(Preview.new()),"radius oracle")
	_report("radius",b)
	var volume: Dictionary = preview.optical_volume(b.mesh)
	expect(not volume.is_empty() and not volume.optical_cache_hit,"Initial density")
	clump = 0.75
	var c: Dictionary = _build(preview)
	_stage(c,true,true,false,"clump")
	_same(c,_build(Preview.new()),"clump oracle")
	_report("clump",c)
	expect(preview.optical_volume(b.mesh).is_empty(),"Old optical mesh rejected")
	expect(not preview.optical_volume(c.mesh).get("optical_cache_hit",true),"New optical volume")
	options.variation = 0.25
	var d: Dictionary = _build(preview)
	_stage(d,true,true,true,"mesh options")
	_same(d,_build(Preview.new()),"options oracle")
	options.max_samples = 3
	expect(_build(preview).is_empty(),"Invalid late mesh request")
	options.max_samples = 32
	expect(_build(preview).surface_cache_hit,"Previous result survives failure")
	# Dictionary dot assignment in the studio creates StringName keys.
	# High-density max_vertices/max_samples must not disable the exact cache.
	options = {&"variation":0.25,&"max_samples":32,&"max_vertices":1200000}
	var named: Dictionary = _build(preview)
	expect(not named.is_empty() and _build(preview).get("surface_cache_hit",false),"StringName options retain exact cache")
	_same(named,_build(Preview.new()),"StringName options oracle")
	var ids: Array = prepared.curves.keys()
	var guide: int = ids[0]
	var points: PackedVector3Array = prepared.curves[guide]
	points[-1] += Vector3.RIGHT*0.0005
	prepared.curves[guide] = points
	var e: Dictionary = _build(preview)
	_stage(e,true,false,false,"guide")
	_same(e,_build(Preview.new()),"guide oracle")
	_report("guide",e)
	preview.invalidate_cache()
	expect(preview._evaluated_samples.is_empty() and preview._expanded_strands.is_empty() and preview._clumped_strands.is_empty(),"Invalidate all stages")
	# Dense fixture, real changed width and clump. Release earlier mesh refs.
	a.clear()
	b.clear()
	c.clear()
	d.clear()
	e.clear()
	volume.clear()
	count = 24576
	options.variation = 0.5
	radius = 0.00004
	clump = 0.5
	var dense: Dictionary = _build(preview)
	if expect(not dense.is_empty() and dense.fibers==count,"Dense build"):
		_report("dense cold",dense)
		radius = 0.00005
		var changed: Dictionary = _build(preview)
		_stage(changed,true,true,true,"dense radius")
		_report("dense radius",changed)
		dense.clear()
		if not changed.is_empty():
			var fresh: Dictionary = _build(Preview.new())
			_report("dense radius fresh",fresh)
			_same(changed,fresh,"dense radius oracle")
			fresh.clear()
		changed.clear()
		clump = 0.75
		var regrouped: Dictionary = _build(preview)
		_stage(regrouped,true,true,false,"dense clump")
		_report("dense clump",regrouped)
		regrouped.clear()
	lab.queue_free()
	await process_frame
	print("Human groom stage cache: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
