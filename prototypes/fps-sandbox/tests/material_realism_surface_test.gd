extends SceneTree
const Realism := preload("res://systems/materials/architecture/realism_surface.gd")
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
	print("REALISM SURFACE ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
