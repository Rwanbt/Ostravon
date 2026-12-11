extends SceneTree
## Actual engine images; matched topology switch at identical camera and shader.
const OUTPUT := "res://.godot/progressive-relief-render-proof"
const RESOLUTION := Vector2i(480,270)
var viewport: SubViewport
var stage: MaterialLabStage
var cases: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func _capture(label: String,a: HybridReliefPatch,b: HybridReliefPatch,forced: bool=false) -> bool:
	for i in 4:
		await RenderingServer.frame_post_draw
	var image:=viewport.get_texture().get_image()
	var path:=OUTPUT.path_join(label+".png")
	if image==null or image.get_size()!=RESOLUTION or image.save_png(path)!=OK:
		return false
	cases.append({"id":label,"camera":str(stage._camera.global_position),"forced_flat_geometry":forced,
		"visible_geometry_a":a.geometry_node.visible,"visible_geometry_b":b.geometry_node.visible,
		"triangles_a":a.geometry_node.mesh.surface_get_array_index_len(0)/3 if a.geometry_node.visible else 2,
		"triangles_b":b.geometry_node.mesh.surface_get_array_index_len(0)/3 if b.geometry_node.visible else 2,
		"sha256":FileAccess.get_sha256(path)})
	print("CAPTURE ",label)
	return true

func _position(a: HybridReliefPatch,b: HybridReliefPatch,cam: Vector3,target: Vector3) -> void:
	stage._camera.global_position=cam
	stage._camera.look_at(target,Vector3.FORWARD if absf((cam-target).normalized().dot(Vector3.UP))>0.999 else Vector3.UP)
	a.update_progressive(cam)
	b.update_progressive(cam)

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
	stage._camera.fov=48.0
	for id: StringName in [&"brick_red",&"cobble_stone"]:
		var folder:=GeneratedPlasterPreview.SOURCE_ROOT.path_join(str(id))
		var revision:=""
		for name: String in GeneratedPlasterPreview.available(folder):
			if name.begins_with("relief_"):
				revision=name
				break
		var review:=GeneratedPlasterPreview.new()
		if revision.is_empty() or review.load_candidate(revision,folder,id)!=OK:
			quit(1)
			return
		var a:=HybridReliefPatch.build(review,256)
		var b:=HybridReliefPatch.build(review,0)
		if a==null or b==null:
			quit(1)
			return
		stage.add_child(a)
		stage.add_child(b)
		b.position.x=1.6
		var wall:=id==&"brick_red"
		if wall:
			a.rotation_degrees.x=90.0
			b.rotation_degrees.x=90.0
			a.position.y=0.8
			b.position.y=0.8
		var target:=Vector3(0.8,0.8,0) if wall else Vector3(0.8,0,0)
		# Distances normal to the surface, and a slight tangential displacement
		# so that the POM ray is not zero at every pixel.
		for d: float in [1.2,1.8,2.2]:
			var cam:=target+(Vector3(0.25,0,d) if wall else Vector3(0.25,d,0))
			_position(a,b,cam,target)
			var label:="%s_%s" % [id, str(d).replace(".","p")]
			if not await _capture(label,a,b):
				quit(1)
				return
		# At this same camera both tile top planes are outside the morph band.
		# Render the now-flat dense geometry and compare with the 2-triangle planes.
		if a.geometry_node.visible or b.geometry_node.visible:
			quit(1)
			return
		for patch: HybridReliefPatch in [a,b]:
			patch.geometry_node.visible=true
			patch.flat_node.visible=false
		if not await _capture(str(id)+"_2p2_forced_flat_mesh",a,b,true):
			quit(1)
			return
		var mixed_cam:=Vector3(3.0,0.8,1.3) if wall else Vector3(3.0,1.3,0)
		_position(a,b,mixed_cam,target)
		if a.geometry_node.visible or not b.geometry_node.visible:
			quit(1)
			return
		if not await _capture(str(id)+"_mixed",a,b):
			quit(1)
			return
		stage.remove_child(a)
		stage.remove_child(b)
		a.free()
		b.free()
	var file:=FileAccess.open(OUTPUT.path_join("cases.json"),FileAccess.WRITE)
	if file==null:
		quit(1)
		return
	file.store_string(JSON.stringify({"resolution":[RESOLUTION.x,RESOLUTION.y],"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"cases":cases},"\t")+"\n")
	file.close()
	print("COMPLETE ",cases.size())
	quit()
