extends SceneTree
const Avatar = preload("res://systems/character/human_preview_avatar.gd")
const Profile = preload("res://systems/character/human_character_profile.gd")
const GuideSet = preload("res://systems/character/groom/data/guide_set.gd")
const Pool = preload("res://systems/character/groom/rendering/avatar_shared_ribbon_pool.gd")
const Job = preload("res://systems/character/groom/rendering/avatar_source_job.gd")
const SourceCache = preload("res://systems/character/groom/rendering/avatar_shared_source_cache.gd")
var checks: int = 0
var failures: int = 0
var path: String = "user://avatar-lod-test-%d-%d.bin"%[Time.get_ticks_usec(),randi()]

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
	return ok

func _wait(a: Avatar) -> bool:
	var deadline: int = Time.get_ticks_msec()+15000
	while a.async_profile_status().state=="preparing" and Time.get_ticks_msec()<deadline:
		a.poll_profile_async()
		await process_frame
	return a.ready_to_sample

func _wait_lod(a: Avatar) -> bool:
	var deadline: int = Time.get_ticks_msec()+15000
	while a.hair_lod_status().state in ["packing","uploading"] and Time.get_ticks_msec()<deadline:
		a.update_hair_lod(null)
		await process_frame
	return a.hair_lod_status().state=="ready"

func _run() -> void:
	SourceCache.clear()
	var p := Profile.new()
	var guides := GuideSet.new()
	var batch: Dictionary = {}
	for id: int in GuideSet.ROOT_COUNT:
		batch[id] = PackedVector3Array([Vector3.ZERO,Vector3(0,0.01,0),Vector3(0.002,0.02,0),Vector3(0.005,0.04,0)])
	expect(guides.replace_batch(batch) and p.import_groom(guides.to_dictionary()),"Canonical fixture")
	expect(p.set_render_settings({"color":Color("#4b3023"),"melanin":0.65}),"First pigment")
	p.dna.set_morph("height",0.15)
	var a := Avatar.new()
	var b := Avatar.new()
	var c := Avatar.new()
	for avatar: Avatar in [a,b,c]:
		avatar.share_prepared_hair = true
		root.add_child(avatar)
	if not expect(a.begin_profile_async(p,4,"") and await _wait(a),"First avatar ready"):
		_finish(a,b,c)
		return
	var initial: Dictionary = Pool.stats()
	expect(initial.entries==1 and initial.raw_bytes>0 and a.status().hair_stats.ribbon_pool_shared,"First geometry in pool")
	expect(SourceCache.status().entries==1,"Prepared source retained")
	expect(a.prepare_hair_lods(path) and await _wait_lod(a),"Cold LOD package")
	expect(a.hair_lod_status().package_saved and FileAccess.file_exists(path),"Persistent LOD published")
	var all_levels: Dictionary = Pool.stats()
	expect(all_levels.entries==3 and a.hair_lod_status().pool_shared_levels==2,"Three shared geometry levels")
	var changed: RefCounted = p.snapshot()
	expect(changed.set_render_settings({"color":Color("#d49c62"),"melanin":0.2}),"Independent pigment")
	b.position = Vector3(1,0,0)
	if not expect(b.begin_profile_async(changed,4,"") and await _wait(b),"Second avatar ready"):
		_finish(a,b,c)
		return
	expect(b.async_profile_status().metrics.shared_source_hit,"Reuse exact prepared source")
	expect(b.status().hair_stats.ribbon_pool_hit and Pool.stats().raw_bytes==all_levels.raw_bytes,"Near reuses actual geometry with no extra raw bytes")
	expect(b.prepare_hair_lods(path) and await _wait_lod(b),"Warm LOD package")
	expect(b.hair_lod_status().package_hit and b.hair_lod_status().pool_hit_levels==2 and Pool.stats().raw_bytes==all_levels.raw_bytes,"Both reduced levels reuse live GPU resources")
	for level: int in [0,1,2]:
		var an: Node3D = a.groom_backend._ribbon_node if level==0 else a._hair_lod._entries[level].node
		var bn: Node3D = b.groom_backend._ribbon_node if level==0 else b._hair_lod._entries[level].node
		expect(an!=bn,"Independent render nodes")
		for i: int in an.get_child_count():
			var am: MultiMeshInstance3D = an.get_child(i)
			var bm: MultiMeshInstance3D = bn.get_child(i)
			expect(am.multimesh==bm.multimesh and am.material_override!=bm.material_override,"Shared actual MultiMesh, unique material")
			expect(am.material_override.get_shader_parameter("curve_data")==bm.material_override.get_shader_parameter("curve_data"),"Shared actual curve texture")
			expect(is_equal_approx(am.material_override.get_shader_parameter("melanin"),0.65) and is_equal_approx(bm.material_override.get_shader_parameter("melanin"),0.2),"Independent pigments")
	a._hair_lod._activate(2)
	b._hair_lod._activate(1)
	expect(a.hair_lod_status().level==2 and b.hair_lod_status().level==1 and a._hair_lod._entries[2].node.visible and not b._hair_lod._entries[2].node.visible,"Independent level visibility")
	expect(a.select_clip(&"Walk") and b.select_clip(&"Idle") and a.advance(0.2) and b.advance(0.4) and a.groom_backend.fiber_node.global_transform!=b.groom_backend.fiber_node.global_transform,"Independent poses")
	var second: Dictionary = b.async_profile_status().metrics
	print("SHARED_AVATARS ",JSON.stringify({"first":a.async_profile_status().metrics,"second":second,"first_lod":a.hair_lod_status(),"second_lod":b.hair_lod_status(),"pool":Pool.stats(),"source_cache":SourceCache.status(),"package_bytes":FileAccess.get_file_as_bytes(path).size()}))
	# New morphology must not alias geometry or persistent selection.
	changed.dna.set_morph("height",0.35)
	if expect(c.begin_profile_async(changed,4,"") and await _wait(c),"Different anatomy ready"):
		expect(not c.async_profile_status().metrics.shared_source_hit and not c.status().hair_stats.ribbon_pool_hit,"Different morphology misses both pools")
		expect(c.prepare_hair_lods(path) and await _wait_lod(c) and not c.hair_lod_status().package_hit,"Different morphology invalidates persistent LOD")
	c.free()
	c = null
	a.free()
	a = null
	expect(b.ready_to_sample and b.advance(0.1) and Pool.stats().raw_bytes==all_levels.raw_bytes,"Surviving avatar retains shared resources")
	# Cache-owned logical retention is bounded independently of live render
	# resources. Verify copied dictionaries and eviction using real source data.
	var source: Dictionary = b.groom_backend._scalp_preview.source_data(b.status().source_token)
	var meta: Dictionary = {"surface_omitted":0,"surface_samples":source.curves.size()}
	var key: PackedByteArray = "retention-fixture-0".sha256_buffer()
	expect(SourceCache.put_source(key,source,meta),"Store trusted source values")
	var detached: Dictionary = SourceCache.get_source(key)
	detached.source.curves.erase(0)
	detached.meta.surface_samples = -1
	expect(SourceCache.get_source(key).source.curves.has(0) and SourceCache.get_source(key).meta.surface_samples==3072,"Caller cannot mutate retained dictionary")
	for i: int in range(1,10):
		expect(SourceCache.put_source(("retention-fixture-%d"%i).sha256_buffer(),source,meta),"Bounded retention insert")
	var retained: Dictionary = SourceCache.status()
	expect(retained.entries==SourceCache.MAX_ENTRIES and retained.retained_bytes<=SourceCache.MAX_BYTES and SourceCache.get_source(key).is_empty(),"Oldest source evicted under bounded retention")
	SourceCache.clear()
	expect(b.advance(0.1) and Pool.stats().raw_bytes==all_levels.raw_bytes,"CPU cache eviction does not invalidate live renderer")
	# Simultaneous real source computation from one immutable captured input,
	# independent of staging model instantiation time.
	b.rest()
	var backend = b.groom_backend
	var data: Dictionary = Job.snapshot(b.body,backend._neutral_roots,backend.fitted,b._frame.skin_transform(&"head").orthonormalized(),backend._prepare_volume_curves(),3072,backend._parameters.get("fiber_radius_m",0.00004),Avatar.AVATAR_VOLUME_OPTIONS.duplicate(),"",[],true)
	var jobs: Array[Job] = []
	var started: int = Time.get_ticks_usec()
	for i: int in 3:
		var job := Job.new()
		jobs.append(job)
		expect(job.begin(data),"Launch actual concurrent source")
	var results: Array[Dictionary] = []
	var deadline: int = Time.get_ticks_msec()+15000
	for job: Job in jobs:
		while job.busy() and Time.get_ticks_msec()<deadline:
			await process_frame
		if job.busy():
			job.cancel()
			expect(false,"Real concurrent source deadline")
		else:
			results.append(job.take())
	var all_exact: bool = results.size()==3
	var hits: int = 0
	for result: Dictionary in results:
		all_exact = all_exact and not result.is_empty() and result.get("source",{})==source
		hits += int(result.get("meta",{}).get("surface_shared_source_hit",false))
	expect(all_exact,"All real concurrent outputs match prepared source")
	var scheduler: Dictionary = SourceCache.status()
	expect(scheduler.producer_starts==1 and hits==2 and scheduler.admitted_jobs==0,"One actual producer, two reused results, no leaked tickets")
	print("REAL_CONCURRENT_SOURCE ",JSON.stringify({"elapsed_ms":(Time.get_ticks_usec()-started)/1000.0,"scheduler":scheduler}))
	backend = null
	_finish(a,b,c)

func _finish(a: Node3D,b: Node3D,c: Node3D) -> void:
	for node: Node3D in [a,b,c]:
		if is_instance_valid(node):
			node.free()
	Pool.prune()
	expect(Pool.stats().raw_bytes==0,"No live shared geometry after last owner")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	SourceCache.clear()
	print("Avatar shared resources: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)
