extends SceneTree
## Controlled A/B render: both materials use the very same volumetric mesh.
## Run with a real renderer, never --headless. Captures contain only the viewport.
const LAB: PackedScene = preload("res://labs/character_lab/groom_studio_preview/groom_studio_preview.tscn")
const Workspace = preload("res://labs/character_lab/groom_studio_preview/studio_workspace.gd")
const TiedExample = preload("res://labs/character_lab/groom_studio_preview/studio_tied_example.gd")
const BASE_COLOR: Color = Color("#654321")
const WARM: Color = Color("#ffd5ad")
const COOL: Color = Color("#bbd9ff")
const LIGHT_ENERGY: float = 1.4
const AMBIENT_ENERGY: float = 0.12
const FRAME_SETTLE: int = 8
var lab: Control
var output: String
var key_light: DirectionalLight3D
var environment: Environment
var manifest: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	output = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if DisplayServer.get_name()=="headless" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK:
		_fail("Real renderer and absolute OSTRAVON_HUMAN_CAPTURE_DIR required")
		return
	root.title = "Ostravon · Hair shader A/B review"
	root.size = Vector2i(1600,1000)
	lab = LAB.instantiate()
	root.add_child(lab)
	await process_frame
	await process_frame
	if not lab.ready_for_review or not _configure_lighting():
		_fail("Canonical studio or lighting setup failed")
		return
	for style: String in ["straight","curly","tied"]:
		if not _prepare_style(style):
			_fail("Style setup failed: "+style)
			return
		await process_frame
		await process_frame
		if not await _review_style(style):
			_fail("Pair failed: "+style)
			return
	if not _write_manifest():
		_fail("Manifest write failed")
		return
	print("HAIR SHADER REVIEW READY captures=",manifest.size()," dir=",output)
	quit(0)

func _fail(reason: String) -> void:
	printerr("HAIR SHADER REVIEW FAILED: ",reason)
	quit(1)

func _configure_lighting() -> bool:
	for child: Node in lab.preview.stage.get_children():
		if child is DirectionalLight3D:
			child.hide()
		elif child is WorldEnvironment:
			environment = child.environment
	if environment==null:
		return false
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = AMBIENT_ENERGY
	environment.background_color = Color("#202b35")
	key_light = DirectionalLight3D.new()
	key_light.name = "ReviewDirectionalKey"
	key_light.light_energy = LIGHT_ENERGY
	key_light.shadow_enabled = true
	lab.preview.stage.add_child(key_light)
	return true

func _prepare_style(style: String) -> bool:
	lab.fiber_toggle.button_pressed = false
	lab.profile_menu.select(6 if style=="curly" else 0)
	lab.length_slider.value = 0.08 if style=="curly" else 0.12
	if not lab.generate_groom():
		return false
	if style=="tied":
		if not TiedExample.install(lab):
			return false
		TiedExample.open_panel(lab)
		lab.group_panel.tied_panel.preview_button.pressed.emit()
		if lab.tied_tool.draft_records.size()!=1:
			return false
		lab.group_panel.tied_panel.apply_button.pressed.emit()
		if lab.editor.document.accessories().size()!=1:
			return false
		lab.group_panel.tied_panel.close_button.pressed.emit()
	lab.brush.selected.clear()
	lab.backend.set_selection(lab.brush.selected)
	lab.workspace_panel.show_page(Workspace.Page.RENDER)
	lab.volume_toggle.button_pressed = true
	lab.fiber_count_menu.select(2)
	lab.fiber_width_menu.select(0)
	lab.fiber_toggle.button_pressed = true
	lab.backend.set_fiber_color(BASE_COLOR)
	lab.preview.view("Back" if style=="tied" else "Front")
	lab.frame_head()
	if style=="tied":
		var center: Vector3 = lab.backend.accessory_preview.fit_status[0].center
		lab.preview.frame(lab.backend.body.to_global(center+Vector3(0,0.07,0)),0.85)
	return lab.backend.fiber_node.visible and lab.backend.fiber_node.mesh!=null

func _review_style(style: String) -> bool:
	var mesh: Mesh = lab.backend.fiber_node.mesh
	var stats: Dictionary = lab.backend.fiber_stats.duplicate(true)
	var document: Dictionary = lab.identity.groom.to_dictionary()
	var camera: Transform3D = lab.preview.camera.global_transform
	var viewport_size: Vector2i = lab.preview.viewport.size
	var directions: Array = ["front","side","back"] if style=="straight" else (["side"] if style=="curly" else ["back"])
	var temperatures: Array = ["warm","cool"] if style=="straight" else (["warm"] if style=="curly" else ["cool"])
	for direction: String in directions:
		for temperature: String in temperatures:
			_set_light(direction,temperature)
			var light: Transform3D = key_light.global_transform
			var color: Color = key_light.light_color
			var legacy: Material
			for enabled: bool in [false,true]:
				if not lab.backend.set_hair_shader(enabled):
					return false
				var material: Material = lab.backend.fiber_node.material_override
				if not enabled:
					legacy = material
					if not material is StandardMaterial3D or material.albedo_color!=BASE_COLOR:
						return false
				elif not material is ShaderMaterial or material==legacy:
					return false
				for frame: int in FRAME_SETTLE:
					await process_frame
				await RenderingServer.frame_post_draw
				if lab.backend.fiber_node.mesh!=mesh or lab.backend.fiber_stats!=stats or lab.identity.groom.to_dictionary()!=document:
					printerr("Geometry or authoring document changed during material toggle")
					return false
				if lab.preview.camera.global_transform!=camera or lab.preview.viewport.size!=viewport_size or key_light.global_transform!=light or key_light.light_color!=color:
					printerr("Camera or light changed during pair")
					return false
				if not _capture(style,direction,temperature,enabled,mesh,material,stats):
					return false
	return true

func _set_light(direction: String, temperature: String) -> void:
	var basis: Basis = lab.preview.camera.global_basis
	var facing: Vector3 = basis.z
	if direction=="side":
		facing = basis.x
	elif direction=="back":
		facing = -basis.z
	key_light.global_position = lab.preview.target+(facing+basis.y*0.25).normalized()*3.0
	key_light.look_at(lab.preview.target)
	key_light.light_color = WARM if temperature=="warm" else COOL

func _capture(style: String, direction: String, temperature: String, enabled: bool, mesh: Mesh, material: Material, stats: Dictionary) -> bool:
	var name: String = "%s-%s-%s-%s.png"%[style,direction,temperature,"specialized" if enabled else "legacy"]
	var image: Image = lab.preview.viewport.get_texture().get_image()
	if image==null or image.is_empty() or image.save_png(output.path_join(name))!=OK:
		printerr("Capture failed: ",name)
		return false
	var settings: Dictionary = {}
	if material is ShaderMaterial:
		for uniform: Dictionary in material.shader.get_shader_uniform_list():
			var key: String = uniform.name
			var value: Variant = material.get_shader_parameter(key)
			settings[key] = str(value) if value is Color or value is Vector3 or value is Vector2 else value
	else:
		settings = {"color":str(material.albedo_color),"roughness":material.roughness,
			"metallic_specular":material.metallic_specular,"anisotropy":material.anisotropy}
	var entry: Dictionary = {"file":name,"style":style,"direction":direction,"temperature":temperature,
		"material":material.get_class(),"mesh_id":str(mesh.get_instance_id()),"mesh_rid":str(mesh.get_rid().get_id()),
		"mesh_unchanged":true,"document_unchanged":true,"settings":settings,"reference_color":BASE_COLOR.to_html(),
		"image_size":[image.get_width(),image.get_height()],"geometry":stats,
		"camera_transform":str(lab.preview.camera.global_transform),"camera_fov":lab.preview.camera.fov,
		"light_transform":str(key_light.global_transform),"light_color":key_light.light_color.to_html(),
		"light_energy":key_light.light_energy,"ambient_energy":environment.ambient_light_energy}
	manifest.append(entry)
	print("CAPTURE ",name," mesh=",entry.mesh_id," rid=",entry.mesh_rid," material=",entry.material," settings=",settings)
	return true

func _write_manifest() -> bool:
	var file := FileAccess.open(output.path_join("hair-shader-review.json"),FileAccess.WRITE)
	if file==null:
		return false
	file.store_string(JSON.stringify({"engine":Engine.get_version_info().string,
		"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),
		"captures":manifest}, "\t"))
	return manifest.size()==16
