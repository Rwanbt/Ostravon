extends SceneTree
# Short visual A/B/A proof on real local candidates, not a performance benchmark.
const SIZE := Vector2i(1280,720)
var viewport: SubViewport
var stage: MaterialLabStage
var output := ""
var report: Dictionary = {}
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1 or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_video_adapter_type()==RenderingDevice.DEVICE_TYPE_CPU:
		quit(1)
		return
	output=args[0]
	if not output.begins_with("res://.godot/") or output.contains("..") or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(output)):
		quit(1)
		return
	var catalog := MaterialCatalog.new()
	if catalog.load_catalog()!=OK or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))!=OK:
		quit(1)
		return
	root.disable_3d=true
	viewport=SubViewport.new()
	viewport.size=SIZE
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	stage=MaterialLabStage.new()
	viewport.add_child(stage)
	stage.set_ground_visible(false)
	stage.set_quality(2)
	viewport.scaling_3d_scale=1.0
	viewport.use_taa=false
	viewport.msaa_3d=Viewport.MSAA_DISABLED
	viewport.screen_space_aa=Viewport.SCREEN_SPACE_AA_DISABLED
	report={"complete":false,"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"resolution":[SIZE.x,SIZE.y],"cases":[]}
	for mid: StringName in [&"concrete_smooth",&"brick_red"]:
		var folder:=GeneratedPlasterPreview.SOURCE_ROOT.path_join(str(mid))
		var revision:=""
		for name: String in GeneratedPlasterPreview.available(folder):
			if name=="organicrgb_44952cbeccf5" or name=="reliefmicro_d856c3bc6caa":
				revision=name
		var review:=GeneratedPlasterPreview.new()
		if revision.is_empty() or review.load_candidate(revision,folder,mid)!=OK:
			push_error(review.last_error)
			quit(1)
			return
		for wide in [false,true]:
			var extent:=20.0 if wide else 2.0
			stage.set_shape(4 if wide else 1)
			var target:=Vector3(0,10.0 if wide else 1.05,0)
			stage._camera.global_position=target+Vector3(0.7,0,1.0).normalized()*(12.0 if wide else 0.9)
			stage._camera.look_at(target)
			stage.set_light(0)
			var a: Material
			var b: Material
			var native:=MaterialVisuals.variant(review.material,extent,1.0) as ORMMaterial3D
			native.uv1_triplanar=false
			native.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			if mid==&"brick_red":
				a=review.parallax(native,1.0,1.0,24,0.0,0.14,0.0)
				b=review.parallax(native,1.0,1.0,24,0.0,0.14,0.20)
				if b==null or b.get_shader_parameter("stone_grid")!=Vector2(8,20) or b.get_shader_parameter("stone_phase_cells")!=Vector2.ZERO:
					quit(1)
					return
			else:
				var master:=MaterialVisuals.load_master(catalog,mid)
				a=MaterialVisuals.variant(master,extent,1.0)
				(a as ORMMaterial3D).uv1_triplanar=false
				(a as ORMMaterial3D).texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				b=native
			if a==null or b==null:
				quit(1)
				return
			stage.set_material(a)
			for i in 48:
				await RenderingServer.frame_post_draw
			for i in 3:
				stage.set_material(b if i==1 else a)
				for j in 12:
					await RenderingServer.frame_post_draw
				var filename:="%s_%s_%s.png" % [mid,"wide" if wide else "near",["a","b","control"][i]]
				var path:=output.path_join(filename)
				var im:=viewport.get_texture().get_image()
				if im==null or im.get_size()!=SIZE or im.save_png(path)!=OK:
					quit(1)
					return
				report["cases"].append({"material":mid,"revision":revision,"source_sha256":review.source_sha,"file":filename,"sha256":FileAccess.get_sha256(path)})
				print("CAPTURE ",filename)
	report["complete"]=true
	var f:=FileAccess.open(output.path_join("results.json"),FileAccess.WRITE)
	if f==null:
		quit(1)
		return
	f.store_string(JSON.stringify(report,"\t")+"\n")
	f.close()
	quit(0)
