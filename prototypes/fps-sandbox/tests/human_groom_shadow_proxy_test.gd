extends SceneTree

const Proxy = preload("res://tools/human/groom/scalp_shadow_proxy.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var curves: Dictionary = {}
	for id: int in range(31,-1,-1):
		var origin := Vector3(id*0.002,1.7,0.0)
		var points := PackedVector3Array()
		for index: int in 8:
			points.append(origin+Vector3.UP*(float(index)*0.01))
		curves[id] = points
	var result: Dictionary = Proxy.build(curves,{},0.00004,8,8)
	if expect(not result.is_empty(),"Build physical-width fixed tube subset"):
		var node: MeshInstance3D = result.node
		expect(result.ids==[2,6,10,14,18,22,26,30],"Sorted stratified subset")
		expect(result.metrics.proxy_strands==8 and result.metrics.source_strands==32 and result.metrics.fraction==0.25,"Density accounting")
		expect(result.metrics.vertices<=8*8*3 and result.metrics.visual_scale==1.0,"Bounded geometry, no width inflation")
		expect(node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,"Shadow-only instance")
		expect(node.mesh.get_aabb().size.z<=0.000081,"Physical maximum transverse width")
		var again: Dictionary = Proxy.build(curves,{},0.00004,8,8)
		if expect(not again.is_empty(),"Repeat deterministic build"):
			expect(result.ids==again.ids and node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==again.node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX],"Deterministic geometry")
			again.node.free()
		node.free()
	expect(Proxy.build(curves,{},0.00004,8193).is_empty(),"Reject excess density budget")
	expect(Proxy.build(curves,{},0.00004,8,17).is_empty(),"Reject excess knot budget")
	expect(Proxy.build(curves,{},NAN,8).is_empty(),"Reject nonfinite radius")
	expect(Proxy.build(curves,{0:2.0},0.00004,8).is_empty(),"Reject inflated width scale")
	expect(Proxy.build({}, {},0.00004).is_empty(),"Reject empty source")
	print("SHADOW_PROXY_CPU checks=",checks," failures=",failures)
	print("%d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition
