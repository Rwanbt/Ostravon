extends SceneTree

const Pool = preload("res://systems/character/groom/rendering/avatar_shared_ribbon_pool.gd")
const Ribbon = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_preview.gd")
const Appearance = preload("res://systems/character/groom/rendering/hair_fiber_advanced_material.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var packed: Dictionary = Ribbon.pack({0:_curve(4),1:_curve(6),2:_curve(4)}, {},0.00004)
	var material: ShaderMaterial = Appearance.create(Color(0.3,0.2,0.1))
	expect(not packed.is_empty() and material!=null,"Actual ribbon pack fixture")
	_verify_sharing(packed,material)
	_verify_lifetime(packed,material)
	_verify_budget(material)
	print("AVATAR_SHARED_RIBBON_POOL_CPU checks=",checks," failures=",failures)
	print("Shared ribbon pool: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _curve(count: int) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i: int in count:
		points.append(Vector3(0.0001*i,1.6+0.001*i,0.0002*i))
	return points

func _verify_sharing(packed: Dictionary, material: ShaderMaterial) -> void:
	var a: Dictionary = Pool.build(packed,material)
	var other_material: ShaderMaterial = Appearance.create(Color(0.1,0.2,0.3))
	var b: Dictionary = Pool.build(packed,other_material)
	if not expect(not a.is_empty() and not b.is_empty(),"Publish two avatars"):
		if not a.is_empty():
			a.node.free()
		if not b.is_empty():
			b.node.free()
		return
	expect(not a.pool_hit and b.pool_hit and a.pool_key==b.pool_key,"Content hit independent of appearance")
	expect(a.node!=b.node and a.group_count==2,"Fresh node with matching groups")
	for i: int in a.group_count:
		var first: MultiMeshInstance3D = a.node.get_child(i)
		var second: MultiMeshInstance3D = b.node.get_child(i)
		expect(first!=second and first.multimesh==second.multimesh,"Shared MultiMesh distinct instances")
		expect(first.multimesh.mesh==second.multimesh.mesh,"Shared strip")
		expect(first.material_override!=second.material_override,"Independent material")
		expect(a.materials[i].get_shader_parameter("curve_data")==b.materials[i].get_shader_parameter("curve_data"),"Shared ImageTexture")
		expect(a.materials[i].get_shader_parameter("curve_data") is ImageTexture,"Actual texture resource")
		expect(a.materials[i].get_shader_parameter("color")!=b.materials[i].get_shader_parameter("color"),"Different avatar colors")
		expect(first.multimesh.custom_aabb==packed.bounds,"Shared source bounds exact")
	a.node.hide()
	a.node.position = Vector3(1,2,3)
	a.node.get_child(0).custom_aabb = packed.bounds.grow(0.2)
	a.materials[0].set_shader_parameter("color",Color.RED)
	expect(b.node.visible and b.node.position==Vector3.ZERO,"Independent visibility and pose")
	expect(b.materials[0].get_shader_parameter("color")!=Color.RED,"Independent shader uniforms")
	expect(b.node.get_child(0).multimesh.custom_aabb==packed.bounds,"Node culling override does not mutate shared geometry")
	expect(Pool.stats().entries==1 and Pool.stats().raw_bytes==a.pool_raw_bytes,"One live geometry charge")
	var changed: Dictionary = packed.duplicate()
	changed.bounds = packed.bounds.grow(0.01)
	var c: Dictionary = Pool.build(changed,material)
	expect(not c.is_empty() and not c.pool_hit and c.pool_key!=a.pool_key,"Bounds are part of content key")
	if not c.is_empty():
		c.node.free()
	c.clear()
	changed = packed.duplicate(true)
	changed.groups[0].buffer[13] *= 0.9
	c = Pool.build(changed,material)
	expect(not c.is_empty() and not c.pool_hit and c.pool_key!=a.pool_key,"Instance bytes are part of content key")
	if not c.is_empty():
		c.node.free()
	c.clear()
	changed = packed.duplicate()
	var data: PackedFloat32Array = packed.data.duplicate()
	data[0] += 0.00001
	changed.data = data
	c = Pool.build(changed,material)
	expect(not c.is_empty() and not c.pool_hit and c.pool_key!=a.pool_key,"Curve bytes are part of content key")
	if not c.is_empty():
		c.node.free()
	c.clear()
	a.node.free()
	a.clear()
	expect(Pool.stats().entries==1,"Remaining avatar keeps geometry live")
	b.node.free()
	b.clear()
	expect(Pool.stats().raw_bytes==0,"All released geometry pruned")
	changed = packed.duplicate()
	changed.source_count = -1
	expect(Pool.build(changed,material).is_empty(),"Reject inconsistent trusted pack metadata")

func _verify_lifetime(packed: Dictionary,material: ShaderMaterial) -> void:
	var a: Dictionary = Pool.build(packed,material)
	if not expect(not a.is_empty(),"Publish lifetime fixture"):
		return
	var retained: ImageTexture = a.materials[0].get_shader_parameter("curve_data")
	a.node.free()
	a.clear()
	expect(Pool.stats().entries==1 and Pool.stats().raw_bytes==packed.texture_bytes,"Externally retained texture remains charged")
	expect(Pool.build(packed,material).is_empty(),"Partially live key cannot silently allocate duplicate")
	retained = null
	expect(Pool.stats().raw_bytes==0,"Last external reference release prunes key")
	var b: Dictionary = Pool.build(packed,material)
	expect(not b.is_empty() and not b.pool_hit,"Rebuild after complete release")
	if not b.is_empty():
		b.node.free()
	b.clear()

func _verify_budget(material: ShaderMaterial) -> void:
	var curves: Dictionary = {}
	var points: PackedVector3Array = _curve(64)
	for id: int in 16384:
		curves[id] = points
	var packed: Dictionary = Ribbon.pack(curves,{},0.00004)
	if not expect(not packed.is_empty(),"Actual >16 MiB geometry fixture"):
		return
	var a: Dictionary = Pool.build(packed,material)
	if not expect(not a.is_empty() and a.pool_raw_bytes>Pool.MAX_RAW_BYTES/2,"One large live allocation fits"):
		return
	var changed: Dictionary = packed.duplicate()
	changed.bounds = packed.bounds.grow(0.01)
	expect(Pool.build(changed,material).is_empty(),"Second distinct allocation rejected at cap")
	var b: Dictionary = Pool.build(packed,material)
	expect(not b.is_empty() and b.pool_hit and Pool.stats().raw_bytes<=Pool.MAX_RAW_BYTES,"Same geometry hit still permitted")
	a.node.free()
	a.clear()
	expect(Pool.build(changed,material).is_empty(),"Live second avatar prevents allocation")
	if not b.is_empty():
		b.node.free()
	b.clear()
	var c: Dictionary = Pool.build(changed,material)
	expect(not c.is_empty() and Pool.stats().raw_bytes<=Pool.MAX_RAW_BYTES,"Capacity recovered after last release")
	if not c.is_empty():
		c.node.free()
	c.clear()
	expect(Pool.stats().raw_bytes==0,"No strong pool retention")

func expect(condition: bool,message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition
