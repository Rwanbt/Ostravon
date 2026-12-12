extends SceneTree
const Avatar = preload("res://systems/character/human_preview_avatar.gd")
const Profile = preload("res://systems/character/human_character_profile.gd")
const GuideSet = preload("res://systems/character/groom/data/guide_set.gd")
const Lod = preload("res://systems/character/groom/rendering/scalp_gpu_ribbon_lod.gd")
const LAB = preload("res://labs/character_lab/character_playable_lab.tscn")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok

func _profile() -> RefCounted:
	var p := Profile.new()
	var guides := GuideSet.new()
	var batch: Dictionary = {}
	for id: int in GuideSet.ROOT_COUNT:
		batch[id] = PackedVector3Array([Vector3.ZERO,Vector3(0,0.01,0),Vector3(0.002,0.02,0),Vector3(0.005,0.04,0)])
	expect(guides.replace_batch(batch) and p.import_groom(guides.to_dictionary()),"Canonical groom")
	expect(p.set_render_settings({"color":Color("#4b3023"),"melanin":0.65}),"Profile pigment")
	return p

func _run() -> void:
	root.size = Vector2i(1280,720)
	root.content_scale_size = Vector2i(1280,720)
	create_timer(90.0).timeout.connect(func(): printerr("FAIL: test timeout"); quit(1))
	var profile: RefCounted = _profile()
	var a := Avatar.new()
	root.add_child(a)
	var camera := Camera3D.new()
	root.add_child(camera)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#202b35")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.4
	root.add_child(env)
	var light := DirectionalLight3D.new()
	root.add_child(light)
	light.rotation_degrees = Vector3(-30,20,0)
	light.light_energy = 0.9
	camera.current = true
	camera.fov = 43.0
	camera.position = Vector3(0,1.6,0.43)
	camera.look_at(Vector3(0,1.6,0))
	if not expect(a.initialize_profile(profile,4,true,false,""),"GPU avatar prepared"):
		_finish(a,camera)
		return
	var backend = a.groom_backend
	var near: Node3D = backend._ribbon_node
	var token: int = backend._ribbon_source_token
	var source: Dictionary = backend._scalp_preview.source_data(token)
	var before: Dictionary = a.identity.to_dictionary()
	var full_stats: Dictionary = backend.fiber_stats.duplicate(true)
	var start: int = Time.get_ticks_usec()
	if not expect(a.prepare_hair_lods(),"Begin async LOD"):
		_finish(a,camera)
		return
	var launch_ms: float = (Time.get_ticks_usec()-start)/1000.0
	expect(a.hair_lod_status().state=="packing" and near.visible,"Near remains visible while packing")
	expect(a.select_clip(&"Walk"),"Walk clip")
	var deadline: int = Time.get_ticks_msec()+10000
	var max_poll_ms: float = 0.0
	while a.hair_lod_status().state in ["packing","uploading"] and Time.get_ticks_msec()<deadline:
		start = Time.get_ticks_usec()
		a.update_hair_lod(camera)
		max_poll_ms = maxf(max_poll_ms,(Time.get_ticks_usec()-start)/1000.0)
		a.advance(1.0/60.0)
		await process_frame
	if not expect(a.hair_lod_status().state=="ready" and a.hair_lod_status().prepared_levels==2,"Both LODs published"):
		_finish(a,camera)
		return
	var controller = a._hair_lod
	var mid: Node3D = controller._entries[Lod.MID].node
	var far: Node3D = controller._entries[Lod.FAR].node
	var nodes: Array[Node3D] = [near,mid,far]
	var reference: Dictionary = a.hair_lod_status()
	expect(reference.extra_raw_bytes<=controller.MAX_EXTRA_BYTES,"Bounded extra raw buffers")
	expect(mid.get_parent()==near.get_parent() and far.get_parent()==near.get_parent(),"All levels under posed head container")
	for node: Node3D in nodes:
		for child: MultiMeshInstance3D in node.get_children():
			expect(is_equal_approx(child.material_override.get_shader_parameter("melanin"),0.65),"Material preserved")
	var distances: Array[float] = [0.35,1.5,5.5,1.5,0.35]
	var levels: Array[int] = [Lod.NEAR,Lod.MID,Lod.FAR,Lod.MID,Lod.NEAR]
	var reports: Array[Dictionary] = []
	for i: int in distances.size():
		a.rest()
		camera.position = Vector3(0,1.6,distances[i])
		camera.look_at(Vector3(0,1.6,0))
		camera.force_update_transform()
		await process_frame
		var level: int = a.update_hair_lod(camera)
		var report: Dictionary = a.hair_lod_status()
		reports.append(report)
		expect(level==levels[i],"Camera distance %.2f selects %d (px %.2f)"%[distances[i],levels[i],report.projected_px])
		var exactly_one: bool = true
		for j: int in nodes.size():
			exactly_one = exactly_one and nodes[j].visible==(j==level)
		expect(exactly_one,"Exactly one level visible")
		expect(a.select_clip(&"Walk"),"Select walking pose")
		var pose_ok: bool = true
		for tick: int in 10:
			pose_ok = pose_ok and a.advance(1.0/60.0)
			pose_ok = pose_ok and nodes[level].global_transform.is_equal_approx(near.global_transform)
			a.update_hair_lod(camera)
		expect(pose_ok,"Resident level follows animated head")
		expect(backend._ribbon_source_token==token and backend._ribbon_node==near and backend.fiber_stats==full_stats,"Backend source and renderer unchanged")
		expect(a.identity.to_dictionary()==before and backend._scalp_preview.source_data(token).curves==source.curves,"Authoring unchanged")
		var out: String = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
		if not out.is_empty() and DisplayServer.get_name()!="headless":
			await process_frame
			await RenderingServer.frame_post_draw
			expect(root.get_texture().get_image().save_png(out.path_join("lod-%d.png"%i))==OK,"Actual capture")
	expect(reports[0].visible_fibers==3072 and reports[1].visible_fibers==1536 and reports[2].visible_fibers<=1536 and reports[2].visible_fibers>=768,"Expected density budgets")
	# Paired captures at identical projection and fixed rest pose. These
	# diagnostic forced levels are not a production quality verdict.
	var out_dir: String = OS.get_environment("OSTRAVON_HUMAN_CAPTURE_DIR")
	if not out_dir.is_empty() and DisplayServer.get_name()!="headless":
		a.rest()
		camera.position = Vector3(0,1.6,0.72)
		camera.look_at(Vector3(0,1.6,0))
		camera.force_update_transform()
		for level: int in [Lod.NEAR,Lod.MID,Lod.FAR]:
			controller._activate(level)
			await process_frame
			await RenderingServer.frame_post_draw
			expect(root.get_texture().get_image().save_png(out_dir.path_join("paired-%d.png"%level))==OK,"Matched projection capture")
	a.update_hair_lod(null)
	expect(near.visible and not mid.visible and not far.visible,"Invalid camera falls back to near")
	print("AVATAR_LOD ",JSON.stringify({"launch_ms":launch_ms,"worker_ms":reference.worker_ms,"upload_ms":reference.upload_ms,"max_poll_ms":max_poll_ms,"extra_raw_bytes":reference.extra_raw_bytes,"transitions":reports}))
	a.disable_hair_lods()
	expect(near.visible and not is_instance_valid(mid) and not is_instance_valid(far) and a.hair_lod_status().state=="idle","Disable releases candidates, restores near")
	expect(a.prepare_hair_lods(),"Restart preparation")
	a.disable_hair_lods()
	expect(near.visible and a.hair_lod_status().state=="idle","Cancel safely")
	expect(a.prepare_hair_lods(),"Pending work during avatar removal")
	a.free()
	camera.free()
	env.free()
	light.free()
	await process_frame
	# Verify actual playable UI can enable, pump and disable the same API.
	var lab = LAB.instantiate()
	lab.profile_path = ""
	lab.profile = profile
	lab.capture_on_enter = false
	root.add_child(lab)
	deadline = Time.get_ticks_msec()+15000
	while lab.status().preparing_avatar and Time.get_ticks_msec()<deadline:
		await process_frame
	if expect(lab.status().shared_avatar and not lab._lod_toggle.disabled,"Playable lab offers experimental LOD"):
		lab._lod_toggle.button_pressed = true
		deadline = Time.get_ticks_msec()+10000
		while lab.avatar.hair_lod_status().state in ["packing","uploading"] and Time.get_ticks_msec()<deadline:
			await process_frame
		expect(lab.avatar.hair_lod_status().state=="ready","Playable UI pumps worker and uploads")
		lab._lod_toggle.button_pressed = false
		expect(lab.avatar.hair_lod_status().state=="idle" and lab.avatar.groom_backend._ribbon_node.visible,"Playable UI disable restores full")
	lab.free()
	_finish(null,null)

func _finish(a: Node3D,camera: Camera3D) -> void:
	if is_instance_valid(a):
		a.free()
	if is_instance_valid(camera):
		camera.free()
	print("Avatar resident hair LOD: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
