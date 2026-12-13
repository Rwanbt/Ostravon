extends SceneTree
const FIELD := preload("res://labs/material_lab/relief_budget_field.gd")
const OUTPUT := "res://.godot/relief-budget-render-proof"
const RESOLUTION := Vector2i(640,360)
var viewport: SubViewport
var stage: MaterialLabStage
var field: Node3D
var cases: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func _capture(label: String,position: Vector3,cap: int) -> bool:
	field.set_budget(cap)
	stage._camera.global_position=field.to_global(position)
	stage._camera.look_at(field.to_global(Vector3(position.x,0,-0.8)))
	for i in 4:
		field.update_camera(stage._camera.global_position,0.25)
	for i in 4:
		await RenderingServer.frame_post_draw
	var image:=viewport.get_texture().get_image()
	var path:=OUTPUT.path_join(label+".png")
	if image==null or image.get_size()!=RESOLUTION or image.save_png(path)!=OK or field.submitted_triangles>cap:
		return false
	cases.append({"id":label,"camera_local":str(position),"budget":cap,"triangles":field.submitted_triangles,
		"active_tiles":field.active_count,"far_radius":field.far_radius,"cache":field.cache.stats(),"sha256":FileAccess.get_sha256(path)})
	print("CAPTURE ",label," triangles=",field.submitted_triangles)
	return true

func _run() -> void:
	if DisplayServer.get_name()=="headless" or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(OUTPUT)):
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))!=OK:
		quit(1)
		return
	viewport=SubViewport.new()
	viewport.size=RESOLUTION
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	stage=MaterialLabStage.new()
	viewport.add_child(stage)
	stage.set_sample_visible(false)
	stage.set_ground_visible(false)
	stage.set_quality(2)
	viewport.scaling_3d_scale=1.0
	viewport.use_taa=false
	viewport.msaa_3d=Viewport.MSAA_DISABLED
	viewport.screen_space_aa=Viewport.SCREEN_SPACE_AA_DISABLED
	stage._camera.fov=65.0
	field=FIELD.new()
	stage.add_child(field)
	for id: StringName in [&"cobble_stone",&"brick_red"]:
		var folder:=GeneratedPlasterPreview.SOURCE_ROOT.path_join(str(id))
		var revision:=""
		for name: String in GeneratedPlasterPreview.available(folder):
			if name.begins_with("relief_"):
				revision=name
				break
		var review:=GeneratedPlasterPreview.new()
		if revision.is_empty() or review.load_candidate(revision,folder,id)!=OK or not field.configure(review,6,0,300000):
			quit(1)
			return
		field.rotation_degrees.x=0.0 if id==&"cobble_stone" else 90.0
		for c: Dictionary in [{"name":"budget","pos":Vector3(0.35,1.0,0.2),"cap":300000},
				{"name":"flat","pos":Vector3(0.35,1.0,0.2),"cap":72},
				{"name":"far","pos":Vector3(0.35,5.0,0.2),"cap":300000}]:
			if not await _capture(str(id)+"_"+str(c["name"]),c["pos"],c["cap"]):
				quit(1)
				return
	var file:=FileAccess.open(OUTPUT.path_join("cases.json"),FileAccess.WRITE)
	if file==null:
		quit(1)
		return
	file.store_string(JSON.stringify({"resolution":[RESOLUTION.x,RESOLUTION.y],"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"cases":cases},"\t")+"\n")
	file.close()
	print("COMPLETE ",cases.size())
	quit()
