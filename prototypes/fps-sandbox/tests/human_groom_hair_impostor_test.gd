extends SceneTree

const Impostor = preload("res://tools/human/groom/capture_hair_impostor.gd")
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

func _run() -> void:
	var bounds := AABB(Vector3(-0.2,1.4,-0.1),Vector3(0.4,0.3,0.2))
	var plan: Dictionary = Impostor.view_plan(bounds,128)
	if expect(not plan.is_empty() and plan.views.size()==13,"Thirteen bounded views"):
		_check_views(bounds,plan)
		_check_atlas(plan)
	expect(Impostor.view_plan(bounds,1024).is_empty() and Impostor.view_plan(AABB()).is_empty(),"Reject oversize and empty bounds")
	_check_matte()
	print("Hair impostor CPU: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _check_views(bounds: AABB, plan: Dictionary) -> void:
	var valid: bool = true
	for view: Dictionary in plan.views:
		valid = valid and view.basis.is_finite() and is_equal_approx(view.basis.determinant(),1.0)
		valid = valid and view.basis.z.is_equal_approx(view.direction)
		valid = valid and Impostor.nearest_view(view.direction,plan)==view.index
		for i: int in 8:
			var local: Vector3 = view.basis.inverse()*(bounds.get_endpoint(i)-plan.center)
			valid = valid and absf(local.x)<plan.diameter_m*0.5 and absf(local.y)<plan.diameter_m*0.5
	expect(valid,"Camera basis, view lookup and all corners fit")
	expect(Impostor.nearest_view(Vector3.ZERO,plan)==-1 and Impostor.nearest_view(Vector3(NAN,0,0),plan)==-1,"Invalid direction rejected")
	expect(Impostor.nearest_view(Vector3(0.01,0.0,1.0),plan)==0 and Impostor.nearest_view(Vector3.UP,plan)==12,"Stable nearest views")

func _check_atlas(plan: Dictionary) -> void:
	var images: Array[Image] = []
	for i: int in 13:
		var img: Image = Image.create_empty(128,128,false,Image.FORMAT_RGBA8)
		img.fill(Color(0,0,0,0))
		img.set_pixel(64,64,Color(float(i)/13.0,0.2,0.3,0.5))
		img.set_pixel(65,64,Color(0.1,0.2,0.3,1))
		images.append(img)
	var result: Dictionary = Impostor.compose_atlas(images,plan)
	if not expect(not result.is_empty(),"Compose valid RGBA views"):
		return
	var atlas: Image = result.image
	expect(atlas.get_size()==Vector2i(528,528) and result.raw_bytes==528*528*4,"Atlas dimensions and raw budget")
	var exact: bool = true
	for view: Dictionary in plan.views:
		var i: int = view.index
		var rect: Rect2i = view.rect
		exact = exact and atlas.get_region(rect).get_data()==images[i].get_data()
		exact = exact and result.views[i].partial==1 and result.views[i].opaque==1 and result.views[i].border_nonzero==0
		exact = exact and atlas.get_pixelv(rect.position-Vector2i.ONE).a==0.0
	expect(exact,"Exact original RGBA bytes, transparent gutters and alpha statistics")
	images[0].set_pixel(0,0,Color.WHITE)
	expect(Impostor.compose_atlas(images,plan).is_empty(),"Reject cropped hair at border")
	images[0].fill(Color(0,0,0,0))
	expect(Impostor.compose_atlas(images,plan).is_empty(),"Reject empty view")
	images[0].fill(Color.WHITE)
	expect(Impostor.compose_atlas(images,plan).is_empty(),"Reject opaque background")


func _check_matte() -> void:
	var color := Image.create_empty(2,1,false,Image.FORMAT_RGBA8)
	var mask := Image.create_empty(2,1,false,Image.FORMAT_RGBA8)
	color.set_pixel(0,0,Color(0.1,0.2,0.3).linear_to_srgb())
	mask.set_pixel(0,0,Color(0.5,0.5,0.5).linear_to_srgb())
	var resolved: Image = Impostor.resolve_occluded_matte(color,mask)
	var pixel: Color = resolved.get_pixel(0,0).srgb_to_linear()
	expect(absf(pixel.a-0.5)<0.012 and Vector3(pixel.r,pixel.g,pixel.b).distance_to(Vector3(0.2,0.4,0.6))<0.025,"Resolve straight-alpha black matte")
	expect(resolved.get_pixel(1,0).a==0.0,"Empty matte remains transparent")
