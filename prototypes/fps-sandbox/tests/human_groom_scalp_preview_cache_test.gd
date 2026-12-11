extends SceneTree

const MODEL: PackedScene = preload("res://assets/characters/human/human_foundation.glb")
const Roots = preload("res://systems/character/groom/anatomy/scalp_root_set.gd")
const Appearance = preload("res://systems/character/human_appearance.gd")
const DNA = preload("res://systems/character/human_dna.gd")
const TextureGenerator = preload("res://systems/character/groom/curves/natural_texture.gd")
const Preview = preload("res://systems/character/groom/rendering/scalp_strand_preview.gd")
var checks: int = 0
var failures: int = 0
var body: MeshInstance3D
var neutral: Dictionary
var fitted: Dictionary
var prepared: Dictionary
var labels: Dictionary
var head := Transform3D.IDENTITY
var count: int = 384
var radius: float = 0.00004
var scale: float = 1.0
var options: Dictionary = {"max_samples":16,"max_vertices":1200000,"variation":0.0}
var strength: float = 0.5
var density: float = 0.0
var taper: float = 0.0

func _initialize() -> void:
	_run.call_deferred()

func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition

func _prepare() -> void:
	var curves: Dictionary[int,PackedVector3Array] = {}
	for id: int in fitted.positions.size():
		var local: PackedVector3Array = TextureGenerator.generate(0.12,0,fitted.frames[id].inverse()*Vector3.DOWN,id+31891)
		curves[id] = head*(Transform3D(fitted.frames[id],fitted.positions[id])*local)
	prepared = {"curves":curves,"pin_fractions":{}}

func _build(preview: Preview) -> Dictionary:
	return preview.build(body,neutral,fitted,head,prepared,count,radius,scale,options,strength,labels,density,taper)

func _metadata(result: Dictionary) -> Dictionary:
	var meta: Dictionary = result.duplicate(true)
	meta.erase("mesh")
	for key: String in ["surface_build_ms","surface_sample_ms","surface_evaluate_ms","surface_expand_ms","surface_mesh_ms","flow_weights_ms","flow_ms","surface_key_ms","surface_cache_hit","surface_sample_cache_hit","surface_flow_cache_hit","surface_evaluate_cache_hit","surface_expand_cache_hit","surface_clump_cache_hit"]:
		meta.erase(key)
	return meta

func _same(a: Dictionary,b: Dictionary,label: String) -> void:
	if not expect(not a.is_empty() and not b.is_empty(),label+" valid outputs"):
		return
	expect(_metadata(a)==_metadata(b),label+" exact metadata")
	var ma: ArrayMesh = a.mesh
	var mb: ArrayMesh = b.mesh
	if not expect(ma.get_surface_count()==mb.get_surface_count(),label+" surface count"):
		return
	for index: int in ma.get_surface_count():
		expect(var_to_bytes(ma.surface_get_arrays(index))==var_to_bytes(mb.surface_get_arrays(index)),label+" exact vertex/index/attribute arrays")

func _times(label: String,result: Dictionary) -> void:
	var timing: Dictionary = {}
	for key: String in ["surface_build_ms","surface_key_ms","surface_sample_ms","surface_evaluate_ms","surface_expand_ms","surface_mesh_ms","flow_weights_ms","flow_ms","surface_cache_hit","surface_sample_cache_hit","surface_flow_cache_hit","vertices","fibers"]:
		timing[key] = result.get(key)
	print("CACHE ",label," ",JSON.stringify(timing))

func _check(preview: Preview,label: String,sample_hit: bool,flow_hit: bool) -> Dictionary:
	var miss: Dictionary = _build(preview)
	if not expect(not miss.is_empty(),label+" valid miss"):
		return {}
	expect(not miss.surface_cache_hit,label+" result invalidated")
	expect(miss.surface_sample_cache_hit==sample_hit,label+" sampler reuse")
	expect(miss.surface_flow_cache_hit==flow_hit,label+" stencil reuse")
	var fresh: Dictionary = _build(Preview.new())
	_same(miss,fresh,label+" fresh oracle")
	var hit: Dictionary = _build(preview)
	if expect(not hit.is_empty() and hit.surface_cache_hit,label+" next exact hit"):
		expect(hit.mesh==miss.mesh,label+" no mesh rebuild")
		_same(hit,miss,label+" warm")
	return miss

func _run() -> void:
	var model: Node3D = MODEL.instantiate()
	root.add_child(model)
	var appearance := Appearance.new()
	if not expect(appearance.bind_model(model) and appearance.apply_anatomy(DNA.new()),"Canonical fixture"):
		quit(1)
		return
	body = appearance.body_mesh()
	var roots := Roots.new()
	if not expect(roots.load_canonical(body.mesh),"Canonical roots"):
		quit(1)
		return
	neutral = roots.evaluate(body)
	var original_neutral: Dictionary = neutral.duplicate(true)
	fitted = neutral.duplicate(true)
	labels = {}
	for id: int in neutral.positions.size():
		labels[id] = 0
	_prepare()
	var preview := Preview.new()
	var first: Dictionary = _check(preview,"initial",false,false)
	if first.is_empty():
		quit(1)
		return
	var initial_meta: Dictionary = _metadata(first)
	first.surface_omitted_reasons["fake"] = 99
	first.flow_reasons["fake"] = 88
	first.fibers = -1
	var isolated: Dictionary = _build(preview)
	expect(isolated.surface_cache_hit and _metadata(isolated)==initial_meta,"Returned nested and top-level dictionaries detached")
	var binding: PackedInt32Array = preview.sampler.triangles.duplicate()
	var old_id: int = preview.sampler.get_instance_id()
	var old_count: int = count
	count = 512
	options.max_samples = 3
	expect(_build(preview).is_empty(),"Reject invalid volume after candidate sampling")
	expect(preview.sampler.get_instance_id()==old_id and preview.sampler.triangles==binding,"Failure leaves successful sampler intact")
	options.max_samples = 16
	count = old_count
	expect(_build(preview).surface_cache_hit,"Failure preserves previous result")
	# Mutate caller-owned values after cache publication; each request is
	# compared to an independent fresh builder, not just a cache miss flag.
	var changed: PackedVector3Array = prepared.curves[0]
	changed[-1] += Vector3.RIGHT*0.001
	prepared.curves[0] = changed
	var current: Dictionary = _check(preview,"curve",true,true)
	prepared.pin_fractions[0] = [0.5]
	current = _check(preview,"pin",true,true)
	prepared.pin_fractions[0][0] = 0.6
	current = _check(preview,"pin in-place",true,true)
	labels[0] = 1
	current = _check(preview,"label",true,false)
	labels[0] = 1.0
	expect(_build(preview).is_empty(),"Reject non-integer label even after cached valid partition")
	labels[0] = 1
	expect(_build(preview).surface_cache_hit,"Invalid labels leave previous cache intact")
	radius = 0.00005
	current = _check(preview,"radius",true,true)
	scale = 2.0
	current = _check(preview,"visual scale",true,true)
	options.variation = 0.3
	current = _check(preview,"volume option",true,true)
	taper = 1.0
	current = _check(preview,"regional taper",true,true)
	strength = 0.8
	current = _check(preview,"flow strength",true,true)
	density = 0.5
	current = _check(preview,"density bias",false,false)
	count = 512
	current = _check(preview,"sample count",false,false)
	head.origin = Vector3(0.01,0.02,0.03)
	_prepare()
	current = _check(preview,"head",true,true)
	# Neutral root positions influence assignment even on the same mesh.
	var positions: PackedVector3Array = neutral.positions
	var temp: Vector3 = positions[0]
	positions[0] = positions[1]
	positions[1] = temp
	neutral.positions = positions
	current = _check(preview,"neutral positions",false,false)
	var normals: PackedVector3Array = neutral.normals
	normals[0] = (normals[0]+Vector3.RIGHT*0.01).normalized()
	neutral.normals = normals
	current = _check(preview,"neutral normals",true,false)
	var fitted_normals: PackedVector3Array = fitted.normals
	fitted_normals[0] = (fitted_normals[0]+Vector3.RIGHT*0.01).normalized()
	fitted.normals = fitted_normals
	current = _check(preview,"fitted normals",true,true)
	var fitted_positions: PackedVector3Array = fitted.positions
	fitted_positions[0] += Vector3.RIGHT*0.000001
	fitted.positions = fitted_positions
	current = _check(preview,"fitted positions",true,true)
	var dna := DNA.new()
	expect(dna.set_morph("head_width",0.6) and appearance.apply_anatomy(dna),"Actual body morph")
	current = _check(preview,"morph weights only",true,true)
	fitted = roots.evaluate(body)
	_prepare()
	current = _check(preview,"morph",true,true)
	# Public sampler mutation must not poison a later result.
	preview.sampler.parents[0] = (preview.sampler.parents[0]+1)%768
	current = _check(preview,"mutated sampler",false,false)
	# A change to the same mesh invalidates sampling and the full result.
	var material_before: Material = body.mesh.surface_get_material(0)
	body.mesh.surface_set_material(0,StandardMaterial3D.new())
	current = _check(preview,"input mesh changed signal",false,false)
	body.mesh.surface_set_material(0,material_before)
	current = _check(preview,"input mesh restored",false,false)
	if not current.is_empty():
		current.mesh.surface_set_material(0,StandardMaterial3D.new())
		current = _check(preview,"output mesh changed signal",true,true)
	if not current.is_empty():
		current.mesh.clear_surfaces()
		current = _check(preview,"output mesh cleared",true,true)
	# Replacing the resource, even with identical topology, invalidates.
	body.mesh = body.mesh.duplicate() as ArrayMesh
	current = _check(preview,"new mesh resource",false,false)
	# A large real preview: one mesh only retained during cold/warm
	# measurement. No GPU display or multiple dense meshes.
	if not expect(roots.load_canonical(body.mesh),"Bind canonical roots to replacement mesh"):
		quit(1)
		return
	neutral = original_neutral
	fitted = roots.evaluate(body)
	head = Transform3D.IDENTITY
	_prepare()
	count = 24576
	density = 0.0
	taper = 0.0
	strength = 0.5
	scale = 1.0
	radius = 0.00004
	options.variation = 0.0
	var dense := Preview.new()
	var cold: Dictionary = _build(dense)
	if expect(not cold.is_empty(),"Dense cold preview"):
		_times("24576 cold",cold)
		var warm: Dictionary = _build(dense)
		if expect(not warm.is_empty() and warm.surface_cache_hit,"Dense warm hit"):
			_times("24576 warm",warm)
			expect(warm.mesh==cold.mesh and _metadata(warm)==_metadata(cold),"Dense exact reused resource and metadata")
			expect(warm.surface_sample_ms==0.0 and warm.surface_evaluate_ms==0.0 and warm.surface_expand_ms==0.0 and warm.surface_mesh_ms==0.0,"Warm build skips all stages")
		warm.clear()
		cold.clear()
		expect(dense._last_mesh!=null,"One mesh retained across preview toggle")
		var retained: WeakRef = weakref(dense._last_mesh)
		var toggled: Dictionary = _build(dense)
		expect(toggled.surface_cache_hit and toggled.mesh==retained.get_ref(),"Reuse after consumer releases")
		toggled.clear()
		dense.invalidate_cache()
		expect(dense._last_mesh==null and retained.get_ref()==null,"Explicit invalidation releases retained mesh")
	model.queue_free()
	await process_frame
	print("Human groom scalp preview cache: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
