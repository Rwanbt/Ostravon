extends SceneTree
## Controlled visual comparison, not a frame-time benchmark.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Coverage = preload("res://tools/human/groom/scalp_coverage_probe.gd")
const Example = preload("res://labs/character_lab/groom_studio_preview/studio_tied_example.gd")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
const CARD_MASK = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform sampler2D strand_atlas : filter_linear, repeat_disable;
void fragment() {
	ALBEDO = vec3(0.0,1.0,0.0);
	ALPHA = texture(strand_atlas, UV).a;
	ALPHA_SCISSOR_THRESHOLD = 0.12;
}
"""
var lab: Control
var output: String
var records: Array[Dictionary] = []
var views: Array[String] = ["Front","Top","Left","Back"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if DisplayServer.get_name()=="headless" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		quit(1)
		return
	root.size = Vector2i(1600,1000)
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review or not Example.install(lab):
		quit(1)
		return
	Example.open_panel(lab)
	var tied: Control = lab.group_panel.tied_panel
	tied.preview_button.pressed.emit()
	if lab.tied_tool.draft_records.size()!=1:
		quit(1)
		return
	tied.apply_button.pressed.emit()
	tied.close_button.pressed.emit()
	lab.workspace_panel.show_page(Workspace.Page.START)
	lab.volume_toggle.button_pressed = true
	lab.anatomical_toggle.button_pressed = true
	lab.fiber_count_menu.select(0)
	lab.fiber_width_menu.select(0)
	lab.fiber_filter_menu.select(2)
	lab.fiber_toggle.button_pressed = true
	if not lab.backend.fiber_node.visible or not lab.backend.set_hair_shader(true) or not lab.backend.set_advanced_hair(true) or not lab.backend.set_hair_settings({"color":Color("#654321"),"melanin":0.45,"redness":0.2}) or not lab.hair_lighting.apply(1,false):
		quit(1)
		return
	var before: Dictionary = lab.identity.groom.to_dictionary()
	var points: PackedVector3Array = lab.backend.fitted.positions
	var bounds := AABB(points[0],Vector3.ZERO)
	for point: Vector3 in points:
		bounds = bounds.expand(point)
	lab.preview.frame(lab.backend.body.to_global(bounds.get_center()-Vector3(0,0.06,0)),0.55,false)
	var skin: Material = lab.backend.body.material_override
	var mask_material: ShaderMaterial = Coverage.material()
	var tube_mask: StandardMaterial3D = Coverage.fiber_material()
	var mask_shader := Shader.new()
	mask_shader.code = CARD_MASK
	var masks: Dictionary = {}
	var reference_silhouette: Dictionary = {}
	lab.backend.node.hide()
	for view: String in views:
		lab.preview.view(view)
		lab.backend.body.material_override = mask_material
		lab.backend.fiber_node.hide()
		var bare: Image = await _image()
		masks[view] = Coverage.mask_pixels(bare)
		if masks[view].is_empty() or masks[view].scalp.is_empty():
			quit(1)
			return
		lab.backend.fiber_node.show()
	lab.backend.body.material_override = skin
	for level: int in [0,4]:
		lab.fiber_lod_menu.select(level)
		lab.fiber_lod_menu.item_selected.emit(level)
		if not lab.backend.fiber_node.visible or lab.fiber_lod_menu.get_selected_id()!=level:
			quit(1)
			return
		var node: MeshInstance3D = lab.backend.fiber_node
		var mesh: Mesh = node.mesh
		var stats: Dictionary = lab.backend.fiber_stats.duplicate(true)
		var card_mask: ShaderMaterial
		if level==4:
			card_mask = ShaderMaterial.new()
			card_mask.shader = mask_shader
			var card: ShaderMaterial = mesh.surface_get_material(0) as ShaderMaterial
			card_mask.set_shader_parameter("strand_atlas",card.get_shader_parameter("strand_atlas"))
		for view: String in views:
			lab.preview.view(view)
			var stem: String = "%s-%s"%["reference" if level==0 else "hybrid",view.to_lower()]
			var picture: Image = await _image()
			if picture.save_png(output.path_join(stem+".png"))!=OK:
				quit(1)
				return
			lab.backend.body.material_override = mask_material
			if level==0:
				node.material_override = tube_mask
			else:
				node.material_override = null
				node.set_surface_override_material(0,card_mask)
				if mesh.get_surface_count()==2:
					node.set_surface_override_material(1,tube_mask)
			var covered: Image = await _image()
			if covered.save_png(output.path_join(stem+"-mask.png"))!=OK:
				quit(1)
				return
			var silhouette: PackedByteArray = _silhouette(covered)
			var metrics: Dictionary = Coverage.measure(covered,masks[view])
			if level==0:
				reference_silhouette[view] = silhouette
			else:
				metrics.silhouette_iou = _iou(silhouette,reference_silhouette[view])
			metrics.silhouette_pixels = silhouette.count(1)
			lab.backend.body.material_override = skin
			if level==4:
				node.set_surface_override_material(0,null)
			lab.backend._sync_fiber_material()
			if mesh!=node.mesh or before!=lab.identity.groom.to_dictionary():
				quit(1)
				return
			records.append({"file":stem+".png","level":level,"view":view,"stats":stats,"metrics":metrics,"dimensions":[picture.get_width(),picture.get_height()]})
			print("CAPTURE ",stem," ",metrics)
	var file := FileAccess.open(output.path_join("hybrid-review.json"),FileAccess.WRITE)
	if file==null:
		quit(1)
		return
	file.store_string(JSON.stringify({"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"captures":records},"\t"))
	file.close()
	quit(0)


func _image() -> Image:
	for i: int in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	return lab.preview.viewport.get_texture().get_image()


func _silhouette(image: Image) -> PackedByteArray:
	var copy: Image = image.duplicate()
	copy.convert(Image.FORMAT_RGBA8)
	var pixels: PackedByteArray = copy.get_data()
	var result := PackedByteArray()
	result.resize(pixels.size()/4)
	for index: int in result.size():
		var offset: int = index*4
		result[index] = int(pixels[offset+1]>100 and pixels[offset+1]>pixels[offset]+30 and pixels[offset+1]>pixels[offset+2]+30)
	return result


func _iou(a: PackedByteArray,b: PackedByteArray) -> float:
	if a.size()!=b.size():
		return -1.0
	var union: int = 0
	var intersection: int = 0
	for i: int in a.size():
		union += int(a[i]!=0 or b[i]!=0)
		intersection += int(a[i]!=0 and b[i]!=0)
	return float(intersection)/union if union>0 else 0.0
