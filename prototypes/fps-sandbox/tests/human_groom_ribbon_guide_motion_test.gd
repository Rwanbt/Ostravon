extends SceneTree

const Motion = preload("res://systems/character/groom/rendering/scalp_ribbon_guide_motion.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var motion = Motion.new()
	var guides: Dictionary = {9:_curve(Vector3(0.1,1.6,0)),3:_curve(Vector3(0,1.6,0)),
		7:_curve(Vector3(0.2,1.6,0)),11:_curve(Vector3(0.5,1.6,0))}
	var sources: Dictionary = {98303:_curve(Vector3(0.05,1.6,0)),0:guides[3],
		512:PackedVector3Array([Vector3(0.1,1.6,0),Vector3(0.1,1.7,0)])}
	var saved: Dictionary = sources.duplicate(true)
	var rest_head := Transform3D(Basis(Vector3.UP,0.3),Vector3(0.03,0.1,-0.04))
	if not expect(motion.prepare(sources,guides,rest_head),"Prepare sparse sources, nonidentity head"):
		quit(1)
		return
	_verify_mapping(motion)
	_verify_updates(motion,guides,rest_head)
	expect(sources==saved,"Source curves unchanged")
	expect(not motion.prepare(sources,guides,rest_head,{0:[0.5]}),"Reject attachment metadata")
	expect(not motion.prepare(sources,guides,Transform3D(Basis.from_scale(Vector3(2,1,1)),Vector3.ZERO)),"Reject nonrigid head")
	expect(motion.metrics().source_strands==3,"Failed prepare preserves valid mapping")
	var single = Motion.new()
	expect(single.prepare({0:guides[3]},{3:guides[3]},rest_head),"One guide accepted")
	if single.uniforms().guide_motion_enabled:
		var weights: Color = single._map_image.get_pixel(1,0)
		expect(weights.r==1.0 and weights.g==0.0 and weights.b==0.0,"Single guide weight normalized")
	print("RIBBON_GUIDE_MOTION_CPU checks=",checks," failures=",failures)
	print("%d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _curve(origin: Vector3) -> PackedVector3Array:
	return PackedVector3Array([origin,origin+Vector3.UP*0.02,origin+Vector3.UP*0.05,origin+Vector3.UP*0.10])

func _map_texel(motion,index: int) -> Color:
	return motion._map_image.get_pixel(index%Motion.MAP_WIDTH,index/Motion.MAP_WIDTH)

func _xyz(color: Color) -> Vector3:
	return Vector3(color.r,color.g,color.b)

func _verify_mapping(motion) -> void:
	var metrics: Dictionary = motion.metrics()
	expect(metrics.guide_ids==[3,7,9,11],"Sorted guide rows")
	expect(metrics.map_size==Vector2i(1024,192) and metrics.delta_bytes==32*4*16,"Bounded sparse ID texture layout")
	var rows: Color = _map_texel(motion,0)
	var weights: Color = _map_texel(motion,1)
	expect(rows.r==0.0 and weights.r==1.0 and weights.g==0.0 and weights.b==0.0,"Exact nearest root selects one guide")
	expect(absf(rows.a-0.2)<0.00001 and absf(weights.a-0.32)<0.00001,"Source-specific pinned first edge and ramp")
	rows = _map_texel(motion,98303*2)
	weights = _map_texel(motion,98303*2+1)
	expect((rows.r==0.0 and rows.g==2.0 or rows.r==2.0 and rows.g==0.0) and rows.b==1.0,"Nearest three rows, high sparse source ID")
	expect(absf(weights.r-weights.g)<0.00001 and absf(weights.r+weights.g+weights.b-1.0)<0.00001 and weights.b<weights.r,"Inverse-square weights normalized")
	expect(_map_texel(motion,512*2).a==1.0 and metrics.fully_anchored_sources==1,"Two-point source has no free segment")
	expect(motion.uniforms().guide_motion_enabled and motion.uniforms().guide_motion_map!=null and motion.uniforms().guide_motion_delta!=null,"Texture uniforms available")

func _verify_updates(motion,guides: Dictionary,rest_head: Transform3D) -> void:
	var current_head := Transform3D(Basis(Vector3(1,1,0).normalized(),0.8),Vector3(0.1,-0.02,0.09))
	var rigid: Transform3D = current_head*rest_head.inverse()
	var current: Dictionary = {}
	for id: int in guides:
		current[id] = rigid*guides[id]
	var map_texture: ImageTexture = motion.uniforms().guide_motion_map
	var delta_texture: ImageTexture = motion.uniforms().guide_motion_delta
	expect(motion.update(current,current_head),"Pure rigid update")
	expect(motion.rigid_transform().is_equal_approx(rigid) and motion.metrics().max_residual_m<0.000002,"Rigid movement not double counted")
	var tip: Vector3 = Vector3(0.025,-0.01,0.015)
	var bent: PackedVector3Array = current[3]
	bent[-1] += rigid.basis*tip
	current[3] = bent
	expect(motion.update(current,current_head),"Deformed guide update")
	expect(_xyz(motion._delta_image.get_pixel(0,0))==Vector3.ZERO and _xyz(motion._delta_image.get_pixel(5,0))==Vector3.ZERO,"Guide root and first edge residual exactly zero")
	expect(_xyz(motion._delta_image.get_pixel(31,0)).distance_to(tip)<0.000002,"Tip residual in initial body coordinates")
	expect(_xyz(motion._delta_image.get_pixel(31,1)).length()<0.000002,"Other guide remains rigid")
	expect(motion.uniforms().guide_motion_map==map_texture and motion.uniforms().guide_motion_delta==delta_texture,"No per-frame texture recreation or source mapping rebuild")
	var before: PackedByteArray = motion._delta_image.get_data()
	var count: int = motion.metrics().update_count
	bent[-1] += Vector3.RIGHT*0.5
	current[3] = bent
	expect(not motion.update(current,current_head),"Reject excessive residual")
	expect(motion._delta_image.get_data()==before and motion.metrics().update_count==count,"Rejected update preserves published texture")
	current.erase(7)
	expect(not motion.update(current,current_head),"Reject missing guide")
	expect(not motion.update(guides,Transform3D(Basis.from_scale(Vector3(1,2,1)),Vector3.ZERO)),"Reject nonrigid current head")

func expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition
