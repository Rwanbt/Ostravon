extends SceneTree
const Avatar = preload("res://systems/character/human_preview_avatar.gd")
const Profile = preload("res://systems/character/human_character_profile.gd")
const GuideSet = preload("res://systems/character/groom/data/guide_set.gd")
const Preview = preload("res://labs/character_lab/character_avatar_preview.tscn")
const LAB = preload("res://labs/character_lab/character_playable_lab.tscn")
var checks: int = 0
var failures: int = 0
var path: String = "user://async-source-test-%d-%d.bin"%[Time.get_ticks_usec(),randi()]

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
	p.dna.set_morph("height",0.15)
	p.dna.set_morph("head_width",0.2)
	return p

func _wait(a: Avatar) -> Dictionary:
	var max_poll: float = 0.0
	var frames: int = 0
	var until: int = Time.get_ticks_msec()+15000
	while a.async_profile_status().state=="preparing" and Time.get_ticks_msec()<until:
		var t: int = Time.get_ticks_usec()
		var state: String = a.poll_profile_async()
		var elapsed: float = (Time.get_ticks_usec()-t)/1000.0
		if state=="preparing":
			max_poll = maxf(max_poll,elapsed)
		frames += 1
		await process_frame
	return {"state":a.async_profile_status().state,"frames":frames,"max_pending_poll_ms":max_poll}

func _run() -> void:
	# Fixed-FPS CI advances simulated time much faster than wall time.
	# Worker waits below use monotonic deadlines; runner supplies wall timeout.
	var profile: RefCounted = _profile()
	var a := Avatar.new()
	var b := Avatar.new()
	root.add_child(a)
	root.add_child(b)
	var started: int = Time.get_ticks_usec()
	if not expect(a.initialize_profile(profile,4,true,false,""),"Synchronous reference"):
		_finish(a,b)
		return
	var sync_ms: float = (Time.get_ticks_usec()-started)/1000.0
	print("SYNC_STAGES ",JSON.stringify(a.prepare_stages))
	var src: Dictionary = a.groom_backend._scalp_preview.source_data(a.status().source_token).duplicate(true)
	var before: Dictionary = profile.to_dictionary()
	var image_bytes := PackedByteArray()
	if DisplayServer.get_name()!="headless":
		image_bytes = a.groom_backend._ribbon_materials[0].get_shader_parameter("curve_data").get_image().get_data()
	started = Time.get_ticks_usec()
	if not expect(b.begin_profile_async(profile,4,path),"Launch cold source job"):
		_finish(a,b)
		return
	var launch_ms: float = (Time.get_ticks_usec()-started)/1000.0
	print("ASYNC_STAGES ",JSON.stringify(b.prepare_stages))
	expect(not b.ready_to_sample and b.async_profile_status().state=="preparing" and a.ready_to_sample,"Staging does not replace active avatar")
	expect(a.select_clip(&"Walk") and a.advance(0.1),"Existing avatar can animate while worker runs")
	var cold: Dictionary = await _wait(b)
	if not expect(cold.state=="ready" and b.ready_to_sample,"Async cold publication"):
		print(b.async_profile_status())
		_finish(a,b)
		return
	expect(b.status().hair_stats.get("surface_async_source",false) and b.status().hair_stats.get("surface_disk_cache_saved",false),"Worker source and cache published")
	expect(b.groom_backend._scalp_preview.source_data(b.status().source_token)==src,"Exact synchronous source parity under morphs")
	if not image_bytes.is_empty():
		expect(b.groom_backend._ribbon_materials[0].get_shader_parameter("curve_data").get_image().get_data()==image_bytes,"Exact GPU texture parity")
	expect(profile.to_dictionary()==before and is_equal_approx(b.groom_backend.advanced_hair_material.get_shader_parameter("melanin"),0.65),"Authoring and pigment preserved")
	var node: Node3D = b.groom_backend._ribbon_node
	expect(b.select_clip(&"Walk") and b.advance(0.2) and b.groom_backend._ribbon_node==node,"Resident poses after worker")
	var metrics: Dictionary = b.async_profile_status().metrics
	print("ASYNC_SOURCE_COLD ",JSON.stringify({"sync_ms":sync_ms,"launch_ms":launch_ms,"worker":metrics,"poll":cold,"full_elapsed_ms":b.prepare_ms}))
	b.clear()
	expect(b.begin_profile_async(profile,4,path),"Launch warm source job")
	var warm: Dictionary = await _wait(b)
	expect(warm.state=="ready" and b.async_profile_status().metrics.get("cache_hit",false),"Warm disk cache on worker")
	expect(b.groom_backend._scalp_preview.source_data(b.status().source_token)==src,"Warm async exact parity")
	print("ASYNC_SOURCE_WARM ",JSON.stringify({"worker":b.async_profile_status().metrics,"poll":warm,"full_elapsed_ms":b.prepare_ms}))
	b.clear()
	# The existing synchronous cache contract must remain compatible.
	expect(b.initialize_profile(profile,4,true,false,path) and b.status().hair_stats.get("surface_disk_cache_hit",false),"Sync reader accepts worker cache")
	b.clear()
	expect(b.begin_profile_async(profile,4,""),"Launch cancellable worker")
	b.clear()
	expect(not b.ready_to_sample and b.async_profile_status().state=="idle" and b.model==null,"Clear cancels and joins")
	expect(b.begin_profile_async(profile,4,""),"Launch worker before freeing node")
	b.free()
	# Exercise the visible preview controls and actual playable startup.
	var preview = Preview.instantiate()
	preview.profile = profile
	root.add_child(preview)
	var previous: Avatar = preview.avatar
	expect(is_instance_valid(previous) and previous.ready_to_sample,"Preview initial avatar")
	preview.async_toggle.button_pressed = true
	var changed: RefCounted = profile.snapshot()
	changed.dna.set_morph("height",0.22)
	expect(preview.set_profile(changed) and is_instance_valid(preview._pending_avatar) and preview.avatar==previous and previous.visible,"Preview preserves prior avatar on changed profile")
	preview.async_reload.pressed.emit()
	expect(preview.avatar==previous and not is_instance_valid(preview._pending_avatar),"Preview cancellation retains prior")
	expect(preview.set_profile(changed),"Preview queues replacement")
	var deadline: int = Time.get_ticks_msec()+15000
	while is_instance_valid(preview._pending_avatar) and Time.get_ticks_msec()<deadline:
		await process_frame
	expect(is_instance_valid(preview.avatar) and preview.avatar!=previous and preview.avatar.ready_to_sample and is_equal_approx(preview.avatar.identity.morphs.height,0.22),"Preview publishes new identity")
	preview.free()
	var lab = LAB.instantiate()
	lab.profile_path = ""
	lab.profile = profile
	lab.capture_on_enter = false
	root.add_child(lab)
	expect(lab.status().preparing_avatar and not lab.status().shared_avatar and lab.visual._full_mesh.layers!=0,"Playable retains mannequin during worker preparation")
	deadline = Time.get_ticks_msec()+15000
	while lab.status().preparing_avatar and Time.get_ticks_msec()<deadline:
		await process_frame
	expect(lab.status().shared_avatar and lab.avatar.ready_to_sample and lab.visual._full_mesh.layers==0,"Playable swaps to custom avatar only when ready")
	expect(lab.avatar.status().hair_stats.get("surface_async_source",false),"Playable uses async source")
	var poses: int = lab.status().pose_updates
	for i: int in 10:
		await physics_frame
	expect(lab.status().pose_updates>poses,"Playable animation continues")
	lab.free()
	_finish(a,null)

func _finish(a: Node3D,b: Node3D) -> void:
	if is_instance_valid(a):
		a.free()
	if is_instance_valid(b):
		b.free()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Avatar async source: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
