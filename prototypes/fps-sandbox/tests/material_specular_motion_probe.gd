extends SceneTree
## Matched planar pan: two raster sizes, two filter modes, repeated A control.
## No POM displacement, no temporal AA, no motion blur, no timing claim.
const SOURCE_SHA := {
	"brick_red":"fca9b733a7c18de20187e753cd9c494b5e5a5e85efcfb2e30214c263066bee1b",
	"cobble_stone":"231d7017a72aec32e6f9c9c6d41ca7a93b311243faf4136c58001c83dfac3446"}
const LOW := Vector2i(640,360)
const FRAMES := 24
const VIEW_HEIGHT := 1.8
var root_path := GeneratedPlasterPreview.SOURCE_ROOT
var output := ""
var id := &""
var fixture := false
var stress := false
var viewport: SubViewport
var stage: MaterialLabStage
var report: Dictionary

func _initialize() -> void:
	_run.call_deferred()

func _parse() -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--root="):
			root_path = arg.trim_prefix("--root=")
		elif arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
		elif arg.begins_with("--material="):
			id = StringName(arg.trim_prefix("--material="))
		elif arg == "--fixture":
			fixture = true
		elif arg == "--stress":
			stress = true
		else:
			return false
	return SOURCE_SHA.has(str(id)) and (not stress or fixture) and output.begins_with("res://.godot/") \
		and not output.contains("..") and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(output))

func _select() -> GeneratedPlasterPreview:
	var selected: GeneratedPlasterPreview
	var folder := root_path.path_join(str(id))
	for name in GeneratedPlasterPreview.available(folder):
		if not name.begins_with("reliefmicro_"):
			continue
		var candidate := GeneratedPlasterPreview.new()
		if candidate.load_candidate(name,folder,id)!=OK or candidate.runtime_size!=2048:
			continue
		if not fixture and candidate.source_sha!=SOURCE_SHA[str(id)]:
			continue
		if selected!=null:
			return null
		selected=candidate
	return selected

func _position(i: int) -> void:
	# Quarter-pixel steps in low-resolution orthographic projection.
	# Camera orientation, surface normal and view direction remain fixed.
	var x := i*0.25*VIEW_HEIGHT/LOW.y
	stage._camera.global_position = Vector3(x,10.0,2.0)

func _write() -> bool:
	var p:=output.path_join("results.json")
	var f:=FileAccess.open(p+".tmp",FileAccess.WRITE)
	if f==null:
		return false
	f.store_string(JSON.stringify(report,"\t")+"\n")
	var error:=f.get_error()
	f.close()
	return error==OK and DirAccess.rename_absolute(ProjectSettings.globalize_path(p+".tmp"),ProjectSettings.globalize_path(p))==OK

func _capture(material: Material,pass_name: String,scale_factor: int) -> bool:
	viewport.size=LOW*scale_factor
	stage.set_material(material)
	_position(0)
	for i in 48:
		await RenderingServer.frame_post_draw
	for i in FRAMES:
		_position(i)
		for frame in 3:
			await RenderingServer.frame_post_draw
		var im:=viewport.get_texture().get_image()
		var name:="%s_%dx_%03d.png" % [pass_name,scale_factor,i]
		var path:=output.path_join(name)
		if im==null or im.get_size()!=LOW*scale_factor or im.save_png(path)!=OK:
			return false
		report["captures"].append({"pass":pass_name,"scale":scale_factor,"index":i,"file":name,
			"camera":str(stage._camera.global_transform),"sha256":FileAccess.get_sha256(path)})
	print("COMPLETE ",pass_name," ",scale_factor)
	return _write()

func _run() -> void:
	var adapter:=RenderingServer.get_video_adapter_name()
	if not _parse() or DisplayServer.get_name()=="headless" or not adapter.to_lower().contains("rtx") or RenderingServer.get_current_rendering_method()!="forward_plus":
		quit(1)
		return
	var candidate:=_select()
	if candidate==null or candidate.source_sha.is_empty():
		push_error("Missing or ambiguous source candidate")
		quit(1)
		return
	var source:=candidate.material.orm_texture.get_image()
	var normal:=candidate.material.normal_texture.get_image()
	var baseline:=source.duplicate() as Image
	if stress:
		# Explicit synthetic low-roughness stress, never a production material.
		baseline.clear_mipmaps()
		var data:=baseline.get_data()
		for i in range(1,data.size(),3):
			data[i]=64
		baseline=Image.create_from_data(2048,2048,false,Image.FORMAT_RGB8,data)
		baseline.generate_mipmaps()
	var filter_script:=preload("res://labs/material_lab/specular_mip_filter.gd")
	var filtered:=filter_script.build(baseline,normal)
	if filtered==null:
		quit(1)
		return
	var a:=MaterialVisuals.variant(candidate.material,20.0,1.0) as ORMMaterial3D
	var b:=a.duplicate() as ORMMaterial3D
	a.orm_texture=ImageTexture.create_from_image(baseline)
	b.orm_texture=ImageTexture.create_from_image(filtered)
	a.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	b.texture_filter=a.texture_filter
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))!=OK:
		quit(1)
		return
	root.disable_3d=true
	viewport=SubViewport.new()
	viewport.size=LOW
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	stage=MaterialLabStage.new()
	stage.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	viewport.add_child(stage)
	stage._camera.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	stage.set_shape(4)
	stage.set_ground_visible(false)
	stage.set_quality(2)
	viewport.scaling_3d_scale=1.0
	viewport.msaa_3d=Viewport.MSAA_DISABLED
	viewport.use_taa=false
	viewport.screen_space_aa=Viewport.SCREEN_SPACE_AA_DISABLED
	stage._camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	stage._camera.keep_aspect=Camera3D.KEEP_HEIGHT
	stage._camera.size=VIEW_HEIGHT
	stage._camera.rotation=Vector3.ZERO
	stage.set_light(0)
	# Constant direct light, suppress spatially varying sky radiance updates.
	stage._sun.rotation_degrees=Vector3(0,20,0)
	stage._sun.shadow_enabled=false
	stage._environment.ambient_light_energy=0.25
	report={"complete":false,"fixture":fixture,"stress":stress,"material":id,"source_sha256":candidate.source_sha,
		"revision":candidate.revision,"manifest_sha256":candidate.candidate_manifest_sha,"adapter":adapter,"renderer":"forward_plus",
		"low_resolution":[LOW.x,LOW.y],"frames":FRAMES,"pixel_step":0.25,"view_height_m":VIEW_HEIGHT,
		"mode":"native ORM, orthographic pan, AA disabled, direct light; reference 2x raster, not ground truth","captures":[]}
	if not _write():
		quit(1)
		return
	for p: Array in [[a,"baseline",1],[b,"filtered",1],[a,"control",1],[a,"baseline",2]]:
		if not await _capture(p[0],p[1],p[2]):
			quit(1)
			return
	report["complete"]=true
	quit(0 if _write() else 1)
