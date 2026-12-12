extends SceneTree

const Playback = preload("res://tools/human/groom/hair_impostor_playback.gd")
const Capture = preload("res://tools/human/groom/capture_hair_impostor.gd")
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
	var dir: String = ProjectSettings.globalize_path("res://").path_join("../../build/human/groom-backend-audit/hair-impostor-4c").simplify_path()
	if FileAccess.file_exists(dir.path_join("hair-impostor-manifest.json")) and FileAccess.file_exists(dir.path_join("hair-impostor-atlas.png")):
		var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("hair-impostor-manifest.json")))
		var img: Image = Image.load_from_file(dir.path_join("hair-impostor-atlas.png"))
		if expect(manifest is Dictionary and img!=null and not img.is_empty(),"Actual captured assets exist"):
			_actual(dir,manifest,img)
	else:
		print("Actual atlas unavailable; synthetic playback fixture only")
		if "--require-actual" in OS.get_cmdline_user_args():
			expect(false,"Required actual atlas missing")
	_synthetic()
	_depth()
	print("Hair impostor playback CPU: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _actual(dir: String, manifest: Dictionary, img: Image) -> void:
	print("Actual atlas format=",img.get_format()," dimensions=",img.get_size()," manifest dimensions=",manifest.atlas_size," validated=",not Playback.validate_manifest(manifest,img).is_empty())
	var node = Playback.build(dir)
	if not expect(is_instance_valid(node),"Build from actual PNG/JSON"):
		return
	root.add_child(node)
	expect(node.source_ids.size()==int(manifest.source_count) and node.source_ids==PackedInt32Array(manifest.source_ids) and is_equal_approx(node.source_radius_m,float(manifest.radius_m)),"Exact source metadata retained")
	expect(node.get_child_count()==1 and node.get_child(0) is MeshInstance3D and node.proxy_is_estimated,"Single renderable quad and explicit estimated proxy")
	var quad: MeshInstance3D = node.get_child(0)
	var material: ShaderMaterial = quad.material_override
	var atlas: ImageTexture = material.get_shader_parameter("hair_atlas")
	expect(quad.mesh is QuadMesh and quad.mesh.size.is_equal_approx(Vector2.ONE*node.diameter_m) and atlas.get_size()==Vector2(img.get_size()),"Correct physical quad and texture")
	var plan: Dictionary = Capture.view_plan(AABB(Vector3(-0.2,1.4,-0.1),Vector3(0.4,0.3,0.2)),int(manifest.tile_size))
	var valid: bool = true
	for row: Dictionary in manifest.views:
		var direction := Vector3(row.direction[0],row.direction[1],row.direction[2])
		var right := Vector3(row.right[0],row.right[1],row.right[2])
		var up := Vector3(row.up[0],row.up[1],row.up[2])
		var chosen: int = node.update_view(direction)
		var basis: Basis = quad.transform.basis
		var rect: Vector4 = material.get_shader_parameter("atlas_rect")
		var expected := Vector4((row.rect[0]+0.5)/img.get_width(),(row.rect[1]+0.5)/img.get_height(),(row.rect[2]-1.0)/img.get_width(),(row.rect[3]-1.0)/img.get_height())
		valid = valid and chosen==int(row.index) and basis.x.is_equal_approx(right) and basis.y.is_equal_approx(up) and basis.z.is_equal_approx(direction)
		valid = valid and rect.is_equal_approx(expected) and quad.position.is_equal_approx(node.hair_center)
	expect(valid,"All thirteen captured directions, orientation and UVs exact")
	var off_axis := Vector3(0.1,0.04,1.0).normalized()
	expect(node.update_view(off_axis)==0 and quad.transform.basis.z.is_equal_approx(off_axis),"Continuous camera-facing orientation")
	expect(node.update_view(Vector3.ZERO)==-1 and node.active_view==0,"Invalid update keeps prior view")
	node.set_depth_proxy_enabled(false)
	expect(material.get_shader_parameter("depth_proxy_enabled")==false,"Flat diagnostic switch")
	node.set_depth_proxy_enabled(true)
	var explicit_proxy := AABB(node.hair_center-Vector3(0.08,0.11,0.09),Vector3(0.16,0.22,0.18))
	var explicit = Playback.build_from_data(manifest,img,explicit_proxy,Playback.PREMULTIPLIED_LINEAR_ALPHA)
	if expect(is_instance_valid(explicit),"Explicit proxy and alpha association"):
		expect(not explicit.proxy_is_estimated and explicit.proxy_bounds==explicit_proxy and explicit.get_child(0).material_override.get_shader_parameter("alpha_mode")==1,"Explicit settings retained")
		explicit.free()
	var invalid: Dictionary = manifest.duplicate(true)
	invalid.source_ids[1] = invalid.source_ids[0]
	expect(Playback.build_from_data(invalid,img)==null,"Reject duplicate source IDs")
	invalid = manifest.duplicate(true)
	invalid.views[0].rect[0] += 1
	expect(Playback.build_from_data(invalid,img)==null,"Reject mismatched atlas coordinates")
	expect(Playback.build_from_data(manifest,img,AABB(Vector3.ZERO,Vector3.ONE*100.0))==null,"Reject invalid proxy")
	expect(Playback.build_from_data(manifest,img,AABB(),7)==null,"Reject unknown alpha association")
	var shared = node.instantiate_shared()
	if expect(is_instance_valid(shared),"Shared atlas instance"):
		expect(shared._material!=material and shared._material.get_shader_parameter("hair_atlas")==atlas,"Separate view state, same atlas resource")
		shared.update_view(Vector3.LEFT)
		expect(shared.active_view!=node.active_view,"Independent angle selection")
		expect(shared.supports_view(Vector3.BACK) and not shared.supports_view(Vector3.DOWN),"Unsupported lower hemisphere rejected")
		shared.free()
	node.free()
	expect(not plan.is_empty(),"Capture and playback share tile layout")

func _depth() -> void:
	var shell := AABB(Vector3(-0.1,-0.2,-0.3),Vector3(0.2,0.4,0.6))
	expect(is_equal_approx(Playback.depth_offset(Vector3.ZERO,Vector3.BACK,shell),0.3),"Front ellipsoid intersection")
	expect(is_equal_approx(Playback.depth_offset(Vector3.ZERO,Vector3.UP,shell),0.2),"Vertical intersection")
	expect(is_equal_approx(Playback.depth_offset(Vector3(0.05,0,0),Vector3.BACK,shell),0.3*sqrt(0.75)),"Off-centre shell depth")
	expect(Playback.depth_offset(Vector3(0.2,0,0),Vector3.BACK,shell)==0.0,"Outside shell uses plane")
	expect(is_equal_approx(Playback.depth_offset(Vector3(0,0,0.4),Vector3.BACK,shell),-0.1),"Signed rear shift for plane in front of shell")

func _synthetic() -> void:
	var plan: Dictionary = Capture.view_plan(AABB(Vector3(-0.15,1.4,-0.15),Vector3(0.3,0.3,0.3)),128)
	var rows: Array[Dictionary] = []
	for view: Dictionary in plan.views:
		var basis: Basis = view.basis
		var rect: Rect2i = view.rect
		rows.append({"index":view.index,"direction":[basis.z.x,basis.z.y,basis.z.z],
			"right":[basis.x.x,basis.x.y,basis.x.z],"up":[basis.y.x,basis.y.y,basis.y.z],
			"rect":[rect.position.x,rect.position.y,rect.size.x,rect.size.y]})
	var center: Vector3 = plan.center
	var size: Vector2i = plan.atlas_size
	var manifest: Dictionary = {"tile_size":plan.tile_size,"atlas_size":[size.x,size.y],
		"center":[center.x,center.y,center.z],"diameter_m":plan.diameter_m,
		"radius_m":0.00004,"visual_scale":1.0,"source_ids":[0,1],"source_count":2,"views":rows}
	var img: Image = Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8)
	var node = Playback.build_from_data(manifest,img)
	if expect(is_instance_valid(node),"Self-contained synthetic manifest builds"):
		expect(node.update_view(Vector3.UP)==12 and node.get_child_count()==1,"Synthetic top view")
		node.free()
