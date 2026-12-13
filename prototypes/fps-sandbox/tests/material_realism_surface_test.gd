extends SceneTree
const Realism := preload("res://systems/materials/architecture/realism_surface.gd")
const Weathering := preload("res://systems/materials/architecture/context_weathering.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, label: String) -> void:
	checks += 1
	failures += int(not condition)
	print(("PASS " if condition else "FAIL ")+label)

func _texture(size: int, color: Color) -> ImageTexture:
	var image := Image.create_empty(size,size,false,Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)

func _run() -> void:
	var native := ORMMaterial3D.new()
	native.albedo_texture = _texture(32,Color(0.5,0.5,0.5))
	native.normal_texture = _texture(32,Color(0.5,0.5,1.0))
	native.orm_texture = _texture(32,Color(1.0,0.7,0.0))
	native.normal_enabled = true
	native.ao_enabled = true
	native.uv1_scale = Vector3.ONE/1.6
	var depth := _texture(32,Color(0.5,0.5,0.5))
	var variant := Realism.create_material(native,depth,{"relief_m":0.018})
	_expect(variant!=null,"flat cobble POM")
	if variant!=null:
		_expect(is_equal_approx(float(variant.get_shader_parameter("relief_uv")),0.018/1.6),"physical depth / tile")
		_expect(variant.get_shader_parameter("base_color_map")==native.albedo_texture and variant.get_shader_parameter("normal_map")==native.normal_texture and variant.get_shader_parameter("orm_map")==native.orm_texture,"same caller maps")
	var brick := Realism.create_material(native,null,{"relief_m":0.012,"real_geometry":true})
	_expect(brick!=null and brick.get_shader_parameter("relief_uv")==0.0,"geometry disables POM")
	_expect(brick!=null and not brick.get_shader_parameter("vertex_color"),"vertex color disabled by default")
	var colored_brick := Realism.create_material(native,null,{"real_geometry":true,"vertex_color":true})
	_expect(colored_brick!=null and colored_brick.get_shader_parameter("vertex_color"),"explicit vertex color enabled")
	_expect(Realism.create_material(native,null,{"vertex_color":1})==null,"vertex color strict boolean")
	var organic := Realism.create_material(native,null,{"pattern":"organic","stochastic":true,"drip_mask":depth,"drip":0.8,"ground_y":2.0})
	_expect(organic!=null and organic.get_shader_parameter("use_context_mask") and organic.get_shader_parameter("stochastic"),"organic and context mask")
	_expect(Realism.create_material(native,null,{"stochastic":true})==null,"structured stochastic rejected")
	_expect(Realism.create_material(native,depth,{"pattern":"organic","stochastic":true,"relief_m":0.01})==null,"combined POM and stochastic rejected")
	_expect(Realism.create_material(native,null,{"relief_m":0.01})==null,"missing depth rejected")
	_expect(Realism.create_material(native,_texture(16,Color.WHITE),{"relief_m":0.01})==null,"mismatched depth rejected")
	_expect(Realism.create_material(native,null,{"macro_strength":NAN})==null,"nonfinite control rejected")
	_expect(Realism.create_material(native,null,{"pom_steps":17})==null,"step bound")
	_expect(Realism.create_material(native,null,{"typo":1})==null,"unknown option")
	_expect(native.uv1_scale==Vector3.ONE/1.6 and native.normal_enabled,"original unchanged")
	var baseline := Realism.create_material(native)
	_expect(baseline!=null and baseline.get_shader_parameter("mineral_strength")==0.0 \
		and baseline.get_shader_parameter("base_albedo_contrast")==1.0 \
		and baseline.get_shader_parameter("normal_strength")==native.normal_scale,"mineral default neutral")
	var concrete := Realism.create_material(native,null,{"pattern":"organic","mineral_strength":0.65,
		"mineral_grain_m":0.003,"mineral_cluster_m":0.024,"base_normal_factor":0.5,
		"base_albedo_contrast":0.75,"base_albedo_mean":0.3515,"stochastic":true})
	_expect(concrete!=null,"concrete mineral profile")
	if concrete!=null:
		for key: String in ["mineral_strength","mineral_grain_m","mineral_cluster_m","base_albedo_contrast","base_albedo_mean","normal_strength"]:
			var expected: Dictionary = {"mineral_strength":0.65,"mineral_grain_m":0.003,"mineral_cluster_m":0.024,
				"base_albedo_contrast":0.75,"base_albedo_mean":0.3515,"normal_strength":native.normal_scale*0.5}
			_expect(is_equal_approx(float(concrete.get_shader_parameter(key)),expected[key]),"bound uniform "+key)
		_expect(concrete.get_shader_parameter("base_color_map")==native.albedo_texture and native.normal_scale==baseline.get_shader_parameter("normal_strength"),"same maps / master normal unchanged")
	for options: Dictionary in [{"mineral_strength":0.1},{"pattern":"organic","mineral_strength":1.01},
		{"mineral_grain_m":0.001},{"mineral_cluster_m":0.041},{"base_normal_factor":-0.01},
		{"base_albedo_contrast":0.39},{"base_albedo_mean":INF},{"mineral_strength":true}]:
		_expect(Realism.create_material(native,null,options)==null,"invalid mineral control "+str(options))
	_check_weathering(native,baseline)
	_check_dust(native,baseline)
	print("REALISM SURFACE "," ",checks-failures," passed, ",failures," failed")
	quit(0 if failures==0 else 1)

func _check_dust(native: ORMMaterial3D, baseline: ShaderMaterial) -> void:
	_expect(baseline.get_shader_parameter("dust_strength")==0.0,"Dry deposits default neutral")
	var options := {"dust_strength":0.8,"dust_upward":0.75,"dust_splash":0.6,
		"dust_splash_height":0.25,"dust_traffic":Vector4(0,0,0.6,2.0),"dust_traffic_strength":0.9}
	var mat := Realism.create_material(native,null,options)
	_expect(mat!=null,"Explicit dry deposition accepted")
	if mat!=null:
		for key: String in options:
			_expect(mat.get_shader_parameter(key)==options[key],"Dust uniform "+key)
		_expect(mat.get_shader_parameter("base_color_map")==native.albedo_texture
			and mat.get_shader_parameter("normal_map")==native.normal_texture
			and mat.get_shader_parameter("orm_map")==native.orm_texture,"Dust preserves caller maps")
	var p := Vector3(1,0,0)
	var outside := Realism.dust_coverage(p,Vector3.UP,0.8,options)
	var inside := Realism.dust_coverage(Vector3.ZERO,Vector3.UP,0.8,options)
	_expect(outside>0.2 and inside<outside*0.11,"Traffic removes floor dust locally")
	_expect(is_equal_approx(Realism.dust_coverage(Vector3(0,1,0),Vector3.UP,0.8,options),outside),"Traffic does not clear raised surfaces")
	_expect(Realism.dust_coverage(p,Vector3.DOWN,0.8,options)==0.0,"No underside deposition")
	_expect(Realism.dust_coverage(Vector3(0,0.02,0),Vector3.BACK,0.8,options)>0.0
		and Realism.dust_coverage(Vector3(0,0.25,0),Vector3.BACK,0.8,options)==0.0
		and Realism.dust_coverage(Vector3(0,-0.01,0),Vector3.BACK,0.8,options)==0.0,"Dry splash confined above ground")
	_expect(Realism.dust_coverage(p,Vector3.UP,0.8,options,0.9,0.9)>outside
		and Realism.dust_coverage(p,Vector3.UP,0.1,options)<outside,"Coherent patches and texture roughness retention")
	_expect(Realism.dust_coverage(p,Vector3.UP,0.8)==0.0,"Disabled CPU coverage")
	for invalid: Dictionary in [{"dust_strength":NAN},{"dust_upward":1.1},{"dust_splash":true},
		{"dust_splash_height":0.01},{"dust_traffic":Vector4(0,0,0,1)},{"dust_traffic":Vector4(0,0,31,1)},
		{"dust_traffic":Vector4(INF,0,1,1)},{"dust_traffic_strength":-0.1},{"dust_traffic":"bad"}]:
		_expect(Realism.create_material(native,null,invalid)==null,"Reject invalid dust option "+str(invalid))

func _check_weathering(native: ORMMaterial3D, baseline: ShaderMaterial) -> void:
	var anchor := {"position":Vector3(0,1.5,0),"normal":Vector3.BACK,
		"width":0.20,"length":0.8,"strength":0.8}
	var cfg := Weathering.validate([anchor],1.0,0.0,0.32)
	_expect(not cfg.is_empty() and cfg.count==1 and cfg.positions.size()==8 and cfg.directions.size()==8,
		"Bounded anchor arrays")
	_expect(baseline.get_shader_parameter("weathering_strength")==0.0
		and baseline.get_shader_parameter("weathering_anchor_count")==0,"Weathering defaults neutral")
	var options := {"weathering_anchors":[anchor],"weathering_strength":0.8,
		"weathering_splash":0.4,"weathering_splash_height":0.32}
	var mat := Realism.create_material(native,null,options)
	_expect(mat!=null,"Explicit weathering accepted")
	if mat!=null:
		_expect(mat.get_shader_parameter("weathering_anchor_count")==1
			and is_equal_approx(float(mat.get_shader_parameter("weathering_strength")),0.8),
			"Weathering uniforms")
		_expect(mat.get_shader_parameter("base_color_map")==native.albedo_texture
			and mat.get_shader_parameter("orm_map")==native.orm_texture
			and mat.get_shader_parameter("normal_map")==native.normal_texture,"Weathering same maps")
	var peak := 0.0
	for i: int in range(1,20):
		var y := 1.5-0.8*i/20.0
		for j: int in range(-10,11):
			var p := Vector3(j*0.01,y,0.0)
			var value := Weathering.coverage(p,Vector3.BACK,0.0,cfg)
			peak=maxf(peak,value)
	_expect(peak>0.3 and peak<=0.8,"Visible bounded downward streak")
	for point: Vector3 in [Vector3(0,1.6,0),Vector3(0,0.69,0),Vector3(0.5,1.2,0),Vector3(0,1.2,0.11)]:
		_expect(Weathering.coverage(point,Vector3.BACK,0.0,cfg)==0.0,"Streak outside anchor support")
	_expect(Weathering.coverage(Vector3(0,1.2,0),Vector3.FORWARD,0.0,cfg)==0.0
		and Weathering.coverage(Vector3(0,1.2,0),Vector3.UP,0.0,cfg)==0.0,
		"Backface and horizontal surfaces rejected")
	_expect(Weathering.coverage(Vector3(0,1.2,0),Vector3.BACK,0.0,cfg,0.2)==0.0,
		"Unresolved streak fades with footprint")
	var splash := Weathering.validate([],1.0,0.7,0.32)
	_expect(Weathering.coverage(Vector3(0,0.02,0),Vector3.BACK,0.0,splash)>0.0
		and Weathering.coverage(Vector3(0,0.32,0),Vector3.BACK,0.0,splash)==0.0
		and Weathering.coverage(Vector3(0,-0.01,0),Vector3.BACK,0.0,splash)==0.0,
		"Ground splash bounded vertically")
	_expect(Weathering.coverage(Vector3(0,0.02,0),Vector3.UP,0.0,splash)==0.0,
		"Ground splash excludes horizontal surface")
	var many := []
	for i: int in 9:
		many.append(anchor)
	_expect(Weathering.validate(many,1,1,0.32).is_empty(),"Reject >8 anchors")
	many.pop_back()
	_expect(Weathering.validate(many,1,1,0.32).count==8,"Accept exactly eight anchors")
	for field: Dictionary in [{"width":0.0},{"length":INF},{"normal":Vector3.UP},
		{"normal":Vector3(0,0,2)},{"position":Vector3(NAN,0,0)},{"strength":true},{"typo":1}]:
		var invalid := anchor.duplicate()
		invalid.merge(field,true)
		_expect(Realism.create_material(native,null,{"weathering_anchors":[invalid]})==null,
			"Reject invalid anchor "+str(field))
	for invalid: Dictionary in [{"weathering_strength":NAN},{"weathering_splash":1.1},
		{"weathering_splash_height":0.81},{"weathering_anchors":"bad"}]:
		_expect(Realism.create_material(native,null,invalid)==null,"Reject invalid weathering option")
