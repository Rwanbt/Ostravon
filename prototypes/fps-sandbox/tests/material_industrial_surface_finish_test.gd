extends SceneTree

const Finish := preload("res://systems/materials/architecture/industrial_surface_finish.gd")
const Wear := preload("res://systems/materials/architecture/painted_metal_wear.gd")
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool,label: String) -> void:
	checks+=1
	failed+=int(not condition)
	print(("PASS " if condition else "FAIL ")+label)

func _texture(color: Color) -> ImageTexture:
	var im:=Image.create_empty(16,16,false,Image.FORMAT_RGBA8)
	im.fill(color)
	return ImageTexture.create_from_image(im)

func _run() -> void:
	var master:=ORMMaterial3D.new()
	master.albedo_texture=_texture(Color(.5,.5,.5))
	master.normal_texture=_texture(Color(.5,.5,1))
	master.orm_texture=_texture(Color(1,.65,0))
	master.normal_enabled=true
	master.ao_enabled=true
	master.albedo_color=Color(.31,.40,.43)
	master.uv1_scale=Vector3.ONE*2.0
	var h:=Vector3(1.195,1.435,.07)
	var neutral:=Wear.create_material(master,h)
	_expect(neutral!=null and neutral.get_shader_parameter("finish_strength")==0.0,"Disabled default")
	_expect(neutral.get_shader_parameter("tint")==master.albedo_color,"Default tint unchanged")
	var palette:=Color(.50,.45,.36)
	var cfg:=Wear.validate(h,{"finish_strength":.85,"finish_palette":palette,"finish_scuff":.65})
	var material:=Wear.create_material(master,h,{"finish_strength":.85,"finish_palette":palette,"finish_scuff":.65})
	_expect(material!=null and not cfg.is_empty(),"Opt-in finish accepted")
	_expect(material.get_shader_parameter("tint")==palette and master.albedo_color==Color(.31,.40,.43),"Explicit replacement palette; master untouched")
	_expect(material.get_shader_parameter("base_color_map")==master.albedo_texture
		and material.get_shader_parameter("normal_map")==master.normal_texture
		and material.get_shader_parameter("orm_map")==master.orm_texture,"Exact original maps")
	_expect(Wear.create_material(master,h,{"finish_palette":palette}).get_shader_parameter("tint")==master.albedo_color,"Disabled finish ignores palette")
	var min_color:=INF
	var max_color:=-INF
	var min_rough:=INF
	var max_rough:=-INF
	var max_scuff:=0.0
	var bound_ok:=true
	var high_clear:=true
	for x: int in range(121):
		for y: int in range(145):
			var p:=Vector3(-1.19+x*2.38/120.0,-1.435+y*2.87/144.0,h.z)
			var v:=Finish.sample(p,Vector3.BACK,h,cfg)
			min_color=minf(min_color,v.x)
			max_color=maxf(max_color,v.x)
			min_rough=minf(min_rough,v.y)
			max_rough=maxf(max_rough,v.y)
			max_scuff=maxf(max_scuff,v.z)
			bound_ok=bound_ok and v.x>=.67 and v.x<=1.49 and absf(v.y)<=.29
			high_clear=high_clear and (p.y+h.y<.25 or v.z==0.0)
	_expect(bound_ok and max_color-min_color>.18 and max_color-min_color<.70,"Visible restrained broad color variation")
	_expect(max_rough-min_rough>.06 and max_rough-min_rough<.40,"Coherent roughness variation")
	_expect(high_clear and max_scuff>.20 and max_scuff<=.65*.85+.00001,"Contact scuff bounded to lower surface")
	_expect(Finish.sample(Vector3(0,-h.y,h.z),Vector3.UP,h,cfg).z==0.0,"No scuff on horizontal faces")
	_expect(Finish.sample(Vector3(0,-h.y-.01,h.z),Vector3.BACK,h,cfg).z==0.0,"No scuff below part")
	var point:=Vector3(.34,.32,h.z)
	_expect(Finish.sample(point,Vector3.BACK,h,Wear.validate(h))==Vector4(1,0,0,0),"Neutral CPU reference exact")
	_expect(Finish.sample(point,Vector3.BACK,h,cfg,2.0)==Vector4(1,0,0,0),"Distance fade to native maps")
	_expect(Finish.sample(point,Vector3.BACK,h,cfg,.01).w==0.0,"Fine grain fades before broad variation")
	_expect(Finish.sample(point,Vector3.BACK,h,cfg)==Finish.sample(point,Vector3.BACK,h,cfg),"Deterministic finish")
	var q:=Vector3(13.23,71.34,29.67)
	var f:=Finish.field(q)
	var delta:=.001
	var grad:=Vector3(
		(Finish.field(q+Vector3.RIGHT*delta).x-Finish.field(q-Vector3.RIGHT*delta).x)/(2*delta),
		(Finish.field(q+Vector3.UP*delta).x-Finish.field(q-Vector3.UP*delta).x)/(2*delta),
		(Finish.field(q+Vector3.BACK*delta).x-Finish.field(q-Vector3.BACK*delta).x)/(2*delta))
	_expect(grad.distance_to(Vector3(f.y,f.z,f.w))<.005,"Analytic powder coat gradient")
	for invalid: Dictionary in [{"finish_strength":NAN},{"finish_strength":true},{"finish_macro_m":.01},
		{"finish_grain_m":.001},{"finish_scuff":1.1},{"finish_scuff_height":INF},{"finish_palette":Color.BLACK}]:
		_expect(Wear.create_material(master,h,invalid)==null,"Reject invalid finish control")
	print("Color %.4f–%.4f; roughness delta %.4f–%.4f; scuff peak %.4f" %
		[min_color,max_color,min_rough,max_rough,max_scuff])
	print("INDUSTRIAL SURFACE FINISH %d passed, %d failed" % [checks-failed,failed])
	quit(0 if failed==0 else 1)
