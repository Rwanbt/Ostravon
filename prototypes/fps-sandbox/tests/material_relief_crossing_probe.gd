extends SceneTree
## Dense diagnostic of a four-tile junction at fixed height. No timing claims.
const FIELD := preload("res://labs/material_lab/relief_budget_field.gd")
const SIZE := Vector2i(640,360)
const FRAMES := 61
const OUT := "res://.godot/relief-crossing-rtx"
var viewport: SubViewport
var stage: MaterialLabStage
var field: Node3D
var report: Dictionary

func _initialize() -> void:
	_run.call_deferred()

func _position(i: int) -> void:
	var p := Vector3((i-30)/60.0,0.65,0.0)
	var camera := field.to_global(p)
	stage._camera.global_position = camera
	stage._camera.look_at(field.to_global(p+Vector3(0.1,-0.65,-1.2)))
	field.update_camera(camera,1.0/60.0)

func _run() -> void:
	var adapter := RenderingServer.get_video_adapter_name()
	if DisplayServer.get_name()=="headless" or not adapter.to_lower().contains("rtx") \
			or RenderingServer.get_current_rendering_method()!="forward_plus" or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(OUT)):
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))!=OK:
		quit(1)
		return
	root.disable_3d=true
	viewport=SubViewport.new()
	viewport.size=SIZE
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	stage=MaterialLabStage.new()
	stage.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	viewport.add_child(stage)
	stage._camera.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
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
	report={"adapter":adapter,"renderer":"forward_plus","resolution":[SIZE.x,SIZE.y],"frames_per_case":FRAMES,
		"policy_step_s":1.0/60.0,"capture_type":"fixed poses, not realtime video","cases":[]}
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
		for cap: int in [72,300000]:
			field.set_budget(cap)
			field.far_radius=0.0
			for i in 120:
				_position(0)
				await RenderingServer.frame_post_draw
			var frames: Array[Dictionary]=[]
			for i in FRAMES:
				_position(i)
				for j in 3:
					await RenderingServer.frame_post_draw
				var im:=viewport.get_texture().get_image()
				var name:="%s_%d_%03d.png" % [id,cap,i]
				var path:=OUT.path_join(name)
				if im==null or im.get_size()!=SIZE or im.save_png(path)!=OK or field.submitted_triangles>cap:
					quit(1)
					return
				frames.append({"index":i,"file":name,"sha256":FileAccess.get_sha256(path),"triangles":field.submitted_triangles,
					"active_tiles":field.active_count,"far_radius":field.far_radius})
			report["cases"].append({"id":id,"cap":cap,"revision":revision,"frames":frames})
			print("CROSSING ",id," ",cap," frames=",frames.size())
	var file:=FileAccess.open(OUT.path_join("results.json"),FileAccess.WRITE)
	if file==null:
		quit(1)
		return
	file.store_string(JSON.stringify(report,"\t")+"\n")
	file.close()
	quit()
