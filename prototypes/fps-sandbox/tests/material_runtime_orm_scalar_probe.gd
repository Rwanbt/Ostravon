extends SceneTree
## The ORM scalar properties are non-storage on Godot ORMMaterial3D.
## Verify that changing them does not alter rendered pixels in a real reviewed material.
const SIZE := Vector2i(640,480)
func _initialize() -> void:
	_run.call_deferred()

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)

func _run() -> void:
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		_fail("Real Forward+ required")
		return
	var material := load("res://assets/materials/runtime_candidates/steel_plate/material.tres") as ORMMaterial3D
	if material==null:
		_fail("Expected imported runtime steel")
		return
	var storage := {}
	for p: Dictionary in material.get_property_list():
		if p["name"] in ["roughness","metallic"]:
			storage[p["name"]] = bool(int(p["usage"]) & PROPERTY_USAGE_STORAGE)
	if storage.size()!=2 or storage["roughness"] or storage["metallic"]:
		_fail("Unexpected ORM scalar storage contract")
		return
	Engine.max_fps=60
	root.size=SIZE
	root.disable_3d=true
	var viewport := SubViewport.new()
	viewport.size=SIZE
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var display := TextureRect.new()
	display.texture=viewport.get_texture()
	display.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	root.add_child(display)
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var env := WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color(0.12,0.12,0.12)
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color.WHITE
	env.environment.ambient_light_energy=0.7
	viewport.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-30,-25,0)
	sun.light_energy=2.0
	viewport.add_child(sun)
	var mesh := MeshInstance3D.new()
	mesh.mesh=SphereMesh.new()
	mesh.material_override=material
	viewport.add_child(mesh)
	var camera := Camera3D.new()
	camera.position=Vector3(0,0,2.4)
	viewport.add_child(camera)
	camera.current=true
	for i in 45:
		await RenderingServer.frame_post_draw
	var hashes: Array[String]=[]
	for i in 4:
		material.metallic=1.0 if i==1 else 0.0
		material.roughness=0.0 if i==1 else 1.0
		material.albedo_color=Color(0.5,0.5,0.5) if i==3 else Color.WHITE
		for j in 12:
			await RenderingServer.frame_post_draw
		var img := viewport.get_texture().get_image()
		if img==null or img.get_size()!=SIZE:
			_fail("Image capture failed")
			return
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_SHA256)
		ctx.update(img.get_data())
		hashes.append(ctx.finish().hex_encode())
	var same := hashes[0]==hashes[1] and hashes[0]==hashes[2]
	var positive := hashes[0]!=hashes[3]
	print("MATERIAL_ORM_SCALAR_RESULT ",JSON.stringify({"scalar_storage":storage,"image_hashes":hashes,"scalar_toggle_identical":same,"positive_tint_control_changed":positive,"adapter":RenderingServer.get_video_adapter_name(),"resolution":[SIZE.x,SIZE.y]}))
	quit(0 if same and positive else 1)
