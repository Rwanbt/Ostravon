extends SceneTree

const Wear := preload("res://systems/materials/architecture/painted_metal_wear.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool,label: String) -> void:
	checks += 1
	failures += int(not condition)
	print(("PASS " if condition else "FAIL ")+label)

func _texture(color: Color) -> ImageTexture:
	var image := Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)

func _run() -> void:
	var master := ORMMaterial3D.new()
	master.albedo_texture = _texture(Color(.35,.41,.43))
	master.normal_texture = _texture(Color(.5,.5,1.0))
	master.orm_texture = _texture(Color(1.0,.7,0.0))
	master.normal_enabled = true
	master.ao_enabled = true
	master.uv1_scale = Vector3.ONE*2.0
	master.roughness = 0.8
	master.metallic = 1.0
	var h := Vector3(.29,.40,.0225)
	var base := Wear.create_material(master,h)
	_expect(base!=null,"Default shader material")
	if base==null:
		quit(1)
		return
	_expect(base.get_shader_parameter("wear_strength")==0.0 and base.get_shader_parameter("zone_count")==0,"Default neutral")
	_expect(base.get_shader_parameter("base_color_map")==master.albedo_texture
		and base.get_shader_parameter("normal_map")==master.normal_texture
		and base.get_shader_parameter("orm_map")==master.orm_texture,"Exact base map references")
	_expect(is_equal_approx(float(base.get_shader_parameter("base_roughness")),master.roughness)
		and is_equal_approx(float(base.get_shader_parameter("base_metallic")),master.metallic)
		and is_equal_approx(float(base.get_shader_parameter("tile_scale")),2.0),"Native scalar and metric settings")
	var anchor := {"position":Vector3(.1,0,h.z),"normal":Vector3.BACK,"radius":.10,"strength":.85}
	var opts := {"strength":0.8,"edge_width_m":.012,"scratch_zones":[anchor]}
	var cfg := Wear.validate(h,opts)
	var variant := Wear.create_material(master,h,opts)
	_expect(variant!=null and not cfg.is_empty(),"Contact wear material")
	_expect(cfg.zone_count==1 and cfg.zone_positions.size()==4 and cfg.zone_directions.size()==4,"Fixed bounded zones")
	if variant!=null:
		_expect(variant.get_shader_parameter("half_extents")==h and variant.get_shader_parameter("zone_count")==1
			and is_equal_approx(float(variant.get_shader_parameter("wear_strength")),.8),"Correct shader parameters")
	_expect(is_equal_approx(master.roughness,0.8) and master.uv1_scale==Vector3.ONE*2.0,"Source material not mutated")
	_expect(Wear.coverage(Vector3(h.x,0,h.z),Vector3.BACK,Wear.validate(h))==Vector2.ZERO,"Disabled reference mask exactly zero")
	var hits := 0
	var samples := 0
	var max_edge := 0.0
	var edge_sum := 0.0
	var center_ok := true
	for i: int in range(801):
		var y := -h.y+i*.001
		var m := Wear.coverage(Vector3(h.x-.002,y,h.z),Vector3.BACK,cfg)
		samples+=1
		hits+=int(m.x>0.1)
		max_edge=maxf(max_edge,m.x)
		edge_sum+=m.x
		center_ok=center_ok and Wear.coverage(Vector3(0,y*.5,h.z),Vector3.BACK,cfg).x==0.0
	_expect(center_ok,"No edge chips across broad face")
	_expect(hits>samples*.01 and hits<samples*.45 and max_edge>.4,"Sparse nonuniform edge chips")
	var chamfer_peak := 0.0
	for i: int in range(801):
		var y := -h.y+i*.001
		chamfer_peak=maxf(chamfer_peak,Wear.coverage(Vector3(h.x-.003,y,h.z-.003),
			Vector3(1,0,1).normalized(),cfg).x)
	_expect(chamfer_peak>.35,"Real chamfer surfaces receive sparse chips")
	_expect(Wear.coverage(Vector3(h.x-.002,0,h.z),Vector3.BACK,cfg,.01).x==0.0,"Edge chips mip fade")
	var scratch_peak := 0.0
	var scratch_hits := 0
	var scratch_total := 0
	for i: int in range(-100,101):
		for j: int in range(-100,101):
			var p: Vector3 = anchor.position+Vector3(i*.001,j*.001,0)
			var masks := Wear.coverage(p,Vector3.BACK,cfg)
			scratch_peak=maxf(scratch_peak,masks.y)
			scratch_hits+=int(masks.y>.1)
			scratch_total+=1
	_expect(scratch_peak>.55 and scratch_hits>10 and scratch_hits<scratch_total*.05,"Thin sparse handle scratches")
	_expect(Wear.coverage(anchor.position,Vector3.FORWARD,cfg).y==0.0
		and Wear.coverage(anchor.position+Vector3(0,.11,0),Vector3.BACK,cfg).y==0.0
		and Wear.coverage(anchor.position,Vector3.BACK,cfg,.002).y==0.0,"Scratch support, facing and mip fade")
	_expect(Wear.coverage(anchor.position,Vector3.BACK,cfg).y>0.0,"Scratch center visible")
	_expect(Wear.coverage(Vector3(h.x+.001,0,h.z),Vector3.BACK,cfg)==Vector2.ZERO,"Outside box rejected")
	_expect(Wear.coverage(anchor.position,Vector3.BACK,cfg)==Wear.coverage(anchor.position,Vector3.BACK,Wear.validate(h,opts)),"Deterministic mask")
	for invalid: Dictionary in [{"strength":NAN},{"strength":true},{"edge_width_m":.051},
		{"substrate_roughness":.05},{"substrate_color":Color.BLACK},{"scratch_zones":"bad"},{"typo":1}]:
		_expect(Wear.create_material(master,h,invalid)==null,"Reject invalid options "+str(invalid))
	var many := [anchor,anchor,anchor,anchor,anchor]
	_expect(Wear.validate(h,{"scratch_zones":many}).is_empty(),"Reject >4 zones")
	for invalid: Dictionary in [{"normal":Vector3.ZERO},{"position":Vector3(0,0,1)},{"radius":.36},{"strength":INF}]:
		var bad := anchor.duplicate()
		bad.merge(invalid,true)
		_expect(Wear.validate(h,{"scratch_zones":[bad]}).is_empty(),"Reject invalid zone")
	_expect(Wear.create_material(master,Vector3.ZERO)==null,"Reject invalid extents")
	_expect(Wear.create_material(master,Vector3(NAN,.1,.1))==null,"Reject nonfinite extents")
	print("Edge fraction %.4f, mean %.4f, peak %.4f; scratch fraction %.4f, peak %.4f" %
		[float(hits)/samples,edge_sum/samples,max_edge,float(scratch_hits)/scratch_total,scratch_peak])
	print("PAINTED METAL WEAR %d passed, %d failed" % [checks-failures,failures])
	quit(0 if failures==0 else 1)
