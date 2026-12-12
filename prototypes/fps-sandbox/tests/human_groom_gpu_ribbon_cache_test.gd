extends SceneTree

const Cache = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_cache.gd")
const Lod = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_lod.gd")
const Ribbon = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_preview.gd")

class RecordingCache extends Cache:
	var builds: int = 0
	var fail_on_build: int = -1
	var built_nodes: Array[Node3D] = []

	func _build_node(selection: Dictionary, source: Dictionary, material: ShaderMaterial, variation: float) -> Dictionary:
		builds += 1
		if builds==fail_on_build:
			return {}
		var built: Dictionary = super._build_node(selection,source,material,variation)
		if not built.is_empty():
			built_nodes.append(built.node)
		return built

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

func _source() -> Dictionary:
	var source: Dictionary = {"curves":{},"width_scales":{},"parents":{},"pin_fractions":{},
		"radius":0.00004,"visual_scale":1.0}
	for id: int in 64:
		var line := PackedVector3Array()
		for i: int in 32:
			line.append(Vector3(float(id%8)*0.004,1.6+float(i)*0.004,float(id/8)*0.004))
		source.curves[id] = line
		source.parents[id] = id/16
		source.width_scales[id] = 0.75
	return source

func _material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Ribbon.SHADER
	return material

func _run() -> void:
	var parent := Node3D.new()
	root.add_child(parent)
	var source: Dictionary = _source()
	var material: ShaderMaterial = _material()
	var before: PackedByteArray = var_to_bytes(source)
	var cache := RecordingCache.new()
	var near: Dictionary = cache.activate(parent,1,source,0.5,material,Lod.NEAR)
	if expect(not near.is_empty(),"Lazy near build"):
		_check_warm(cache,parent,source,material,near)
		_check_replacement(cache,parent,source,material)
	expect(var_to_bytes(source)==before,"Immutable source")
	cache.clear()
	expect(parent.get_child_count()==0 and cache.raw_bytes()==0 and cache.cached_levels().is_empty() and cache.active_level()==-1,"Clear releases all owned nodes")
	_check_failure(parent,source,material)
	_check_owner(parent,source,material)
	parent.free()
	print("GPU ribbon cache: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _check_warm(cache: RecordingCache, parent: Node3D, source: Dictionary, material: ShaderMaterial, near: Dictionary) -> void:
	expect(cache.builds==1 and not near.cache_hit and near.cached_levels==PackedInt32Array([Lod.NEAR]),"Lazy builds one level")
	expect(cache.raw_bytes()==near.texture_bytes+near.instance_bytes and near.cache_preflight_bytes==cache.raw_bytes(),"Exact raw byte estimate")
	var near_node: Node3D = near.node
	var warm: Dictionary = cache.activate(parent,1,source,0.5,material,Lod.NEAR)
	expect(warm.cache_hit and warm.node==near_node and cache.builds==1,"Exact warm hit")
	var rejected: Dictionary = cache.prewarm(parent,1,source,0.5,material,Lod.FAR,cache.raw_bytes())
	expect(rejected.is_empty() and cache.builds==1 and near_node.visible and parent.get_child_count()==1,"Budget preflight before any build")
	var full: Dictionary = cache.prewarm(parent,1,source,0.5,material,Lod.FAR)
	if not expect(not full.is_empty() and cache.builds==3 and cache.cached_levels()==PackedInt32Array([0,1,2]),"Prewarm only missing levels"):
		return
	expect(parent.get_child_count()==3 and cache.active_level()==Lod.FAR and _visible_count(parent)==1 and full.node.visible,"Only selected node visible")
	expect(full.cache_bytes==full.cache_preflight_bytes and full.cache_bytes<=Cache.DEFAULT_MAX_BYTES,"Full cache budget exact")
	var far_node: Node3D = full.node
	var mid: Dictionary = cache.activate(parent,1,source,0.5,material,Lod.MID)
	expect(mid.cache_hit and mid.node.visible and not far_node.visible and _visible_count(parent)==1,"Mid switch without rebuild")
	warm = cache.activate(parent,1,source,0.5,material,Lod.NEAR)
	expect(warm.cache_hit and warm.node==near_node and cache.builds==3 and _visible_count(parent)==1,"Near switch reuses exact node")
	var repeated: Dictionary = cache.prewarm(parent,1,source,0.5,material,Lod.FAR)
	expect(repeated.cache_hit and repeated.node==far_node and cache.builds==3,"Repeated prewarm no builds")
	repeated.materials.clear()
	expect(not cache.activate(parent,1,source,0.5,material,Lod.FAR).materials.is_empty(),"Returned material array detached")

func _check_replacement(cache: RecordingCache, parent: Node3D, source: Dictionary, material: ShaderMaterial) -> void:
	var old_nodes: Array[Node] = parent.get_children()
	var old_bytes: int = cache.raw_bytes()
	var builds: int = cache.builds
	var rejected: Dictionary = cache.activate(parent,2,source,0.5,material,Lod.NEAR,old_bytes)
	expect(rejected.is_empty() and cache.builds==builds and parent.get_child_count()==old_nodes.size(),"Atomic staging peak budget")
	var changed: Dictionary = cache.activate(parent,2,source,0.5,material,Lod.NEAR)
	if not expect(not changed.is_empty() and not changed.cache_hit and cache.builds==builds+1 and parent.get_child_count()==1,"Source token replaces generation"):
		return
	for node: Node in old_nodes:
		expect(not is_instance_valid(node),"Old generation released")
	var old: Node3D = changed.node
	changed = cache.activate(parent,2,source,0.8,material,Lod.NEAR)
	expect(not changed.is_empty() and not changed.cache_hit and not is_instance_valid(old) and parent.get_child_count()==1,"Variation replaces generation")

func _check_failure(parent: Node3D, source: Dictionary, material: ShaderMaterial) -> void:
	var cache := RecordingCache.new()
	var near: Dictionary = cache.activate(parent,1,source,0.5,material,Lod.NEAR)
	if not expect(not near.is_empty(),"Failure fixture initial node"):
		return
	cache.fail_on_build = 3
	var rejected: Dictionary = cache.prewarm(parent,1,source,0.5,material,Lod.FAR)
	expect(rejected.is_empty() and cache.builds==3 and cache.cached_levels()==PackedInt32Array([Lod.NEAR]),"Failed later build rolls back all staged levels")
	expect(parent.get_child_count()==1 and near.node.visible and cache.active_level()==Lod.NEAR and not is_instance_valid(cache.built_nodes[1]),"Staged node freed, original visible")
	var invalid: Dictionary = source.duplicate(true)
	invalid.pin_fractions[0] = [0.5]
	expect(cache.prewarm(parent,2,invalid,0.5,material,Lod.NEAR).is_empty() and cache.builds==3,"Unsupported pin rejected before builds")
	cache.clear()

func _check_owner(parent: Node3D, source: Dictionary, material: ShaderMaterial) -> void:
	var cache := RecordingCache.new()
	var first: Dictionary = cache.activate(parent,1,source,0.5,material,Lod.NEAR)
	var other := Node3D.new()
	root.add_child(other)
	var moved: Dictionary = cache.activate(other,1,source,0.5,material,Lod.NEAR)
	expect(not first.is_empty() and not moved.is_empty() and not moved.cache_hit and parent.get_child_count()==0 and other.get_child_count()==1,"Parent change replaces owned nodes")
	other.free()
	expect(cache.raw_bytes()==0 and cache.cached_levels().is_empty(),"Freed parent invalidates resource accounting")
	cache.clear()
	var disposable := Cache.new()
	disposable.activate(parent,1,source,0.5,material,Lod.NEAR)
	disposable = null
	expect(parent.get_child_count()==0,"Dropping cache frees its owned nodes")

func _visible_count(parent: Node3D) -> int:
	var count: int = 0
	for child: Node3D in parent.get_children():
		count += int(child.visible)
	return count
