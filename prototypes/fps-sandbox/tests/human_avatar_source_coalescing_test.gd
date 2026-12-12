extends SceneTree

const Cache = preload("res://systems/character/groom/rendering/avatar_shared_source_cache.gd")
const Job = preload("res://systems/character/groom/rendering/avatar_source_job.gd")
const Guides = preload("res://systems/character/groom/data/guide_set.gd")
# Deterministic worker fixture: exercise the real Job.begin/busy/take/cancel
# and digest/admission path, with controlled computation completion.
class FixtureJob extends Job:
	var _gate_mutex := Mutex.new()
	var _go: bool = false
	var fail: bool = false

	func open_gate() -> void:
		_gate_mutex.lock()
		_go = true
		_gate_mutex.unlock()

	func _produce(d: Dictionary,key: PackedByteArray,started: int) -> Dictionary:
		# Test-only bounded wait, so a failed assertion cannot hang cleanup.
		var deadline: int = Time.get_ticks_msec()+5000
		while Time.get_ticks_msec()<deadline:
			if _stopped():
				return {}
			_gate_mutex.lock()
			var go: bool = _go
			_gate_mutex.unlock()
			if go:
				break
			OS.delay_msec(1)
		if _stopped() or fail or Time.get_ticks_msec()>=deadline:
			return {}
		var source: Dictionary = {"curves":{0:PackedVector3Array([Vector3.ZERO,Vector3.UP*0.1])},
			"pin_fractions":{},"radius":d.radius,"visual_scale":1.0}
		var meta: Dictionary = {"surface_omitted":0,"surface_samples":1,"surface_sample_ms":1.0}
		if d.share_source:
			Cache.put_source(key,source,meta)
		return {"source":source,"meta":meta,"input_key":d.input_key,"worker_ms":(Time.get_ticks_usec()-started)/1000.0}

var checks: int = 0
var failures: int = 0
var jobs: Array[FixtureJob] = []

func _initialize() -> void:
	_run.call_deferred()

func _data(name: String,shared: bool = true) -> Dictionary:
	return {"fingerprint":Guides.MESH_SHA256,"mode":0,"morphs":PackedFloat32Array(),
		"active":[],"input_key":name.to_utf8_buffer(),"path":"","share_source":shared,"count":1,"radius":0.00004}

func _start(name: String,shared: bool = true,fail: bool = false) -> FixtureJob:
	var job := FixtureJob.new()
	job.fail = fail
	jobs.append(job)
	expect(job.begin(_data(name,shared)),"Start "+name)
	return job

func _wait_state(producers: int,pending: int) -> bool:
	var deadline: int = Time.get_ticks_msec()+3000
	while Time.get_ticks_msec()<deadline:
		var s: Dictionary = Cache.status()
		if s.active_producers==producers and s.pending_jobs==pending:
			return true
		await process_frame
	return false

func _take(job: FixtureJob) -> Dictionary:
	var deadline: int = Time.get_ticks_msec()+3000
	while job.busy() and Time.get_ticks_msec()<deadline:
		await process_frame
	if job.busy():
		expect(false,"Worker completion deadline")
		job.cancel()
		return {}
	return job.take()

func _run() -> void:
	Cache.clear()
	await _sharing()
	await _recovery()
	await _admission()
	for job: FixtureJob in jobs:
		job.open_gate()
		job.cancel()
	expect(Cache.status().admitted_jobs==0 and Cache.status().pending_jobs==0 and Cache.status().active_producers==0,"All tickets released")
	Cache.clear()
	print("AVATAR_SOURCE_COALESCING_CPU checks=",checks," failures=",failures)
	print("Avatar source coalescing: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _sharing() -> void:
	var a: FixtureJob = _start("A")
	expect(await _wait_state(1,0),"First producer admitted")
	var b: FixtureJob = _start("A")
	expect(await _wait_state(1,1),"Same digest waits")
	var c: FixtureJob = _start("B")
	expect(await _wait_state(2,1),"Second distinct key admitted")
	var d: FixtureJob = _start("C")
	expect(await _wait_state(2,2),"Third distinct key queues")
	var private: FixtureJob = _start("A",false)
	private.open_gate()
	expect(not (await _take(private)).is_empty() and Cache.status().active_producers==2,"Private job bypasses scheduler")
	a.open_gate()
	var first: Dictionary = await _take(a)
	var second: Dictionary = await _take(b)
	expect(not first.is_empty() and not second.is_empty(),"Producer and waiter complete")
	if not first.is_empty() and not second.is_empty():
		expect(second.meta.surface_shared_source_hit and second.meta.surface_shared_source_coalesced and second.meta.surface_sample_ms==0.0 and first.source==second.source,"Exact coalesced result and metrics")
		second.source.curves.clear()
		expect(first.source.curves.size()==1,"Waiter has detached values")
	expect(await _wait_state(2,0),"Queued distinct key promoted")
	var warm: FixtureJob = _start("A")
	var cached: Dictionary = await _take(warm)
	expect(not cached.is_empty() and cached.meta.surface_shared_source_hit and not cached.meta.surface_shared_source_coalesced,"Warm cache hit bypasses busy producers")
	c.open_gate()
	d.open_gate()
	expect(not (await _take(c)).is_empty() and not (await _take(d)).is_empty(),"Distinct jobs complete")
	var stats: Dictionary = Cache.status()
	expect(stats.producer_starts==3 and stats.coalesced_hits==1 and stats.peak_producers==2,"One producer per digest, bounded concurrency")
	expect(stats.admitted_jobs==0,"Admission released after all workers")

func _recovery() -> void:
	Cache.clear()
	var producer: FixtureJob = _start("cancel")
	expect(await _wait_state(1,0),"Cancellation producer active")
	var cancelled: FixtureJob = _start("cancel")
	var survivor: FixtureJob = _start("cancel")
	expect(await _wait_state(1,2),"Two waiters queued")
	cancelled.cancel()
	expect(await _wait_state(1,1) and Cache.status().cancelled_waiters==1,"Waiter cancels without producer completion")
	producer.cancel()
	expect(await _wait_state(1,0),"Cancelled producer promotes survivor")
	survivor.open_gate()
	expect(not (await _take(survivor)).is_empty(),"Survivor produces successfully")
	var bad: FixtureJob = _start("fail",true,true)
	expect(await _wait_state(1,0),"Failing producer active")
	var next: FixtureJob = _start("fail")
	expect(await _wait_state(1,1),"Waiter behind failing producer")
	bad.open_gate()
	expect((await _take(bad)).is_empty(),"Producer failure returned")
	expect(await _wait_state(1,0),"Failure promotes waiter")
	next.open_gate()
	expect(not (await _take(next)).is_empty(),"Replacement producer succeeds")
	expect(Cache.status().admitted_jobs==0,"No leaked admissions after failure/cancellation")

func _admission() -> void:
	Cache.clear()
	var tickets: Array[Dictionary] = []
	for i: int in Cache.MAX_JOBS:
		tickets.append(Cache.reserve())
	expect(Cache.status().admitted_jobs==Cache.MAX_JOBS and Cache.reserve().is_empty(),"Admission cap enforced")
	var rejected := FixtureJob.new()
	expect(not rejected.begin(_data("overflow")),"Job.begin fails promptly at capacity")
	expect(Cache.status().admission_rejects==2,"Rejection metric")
	for ticket: Dictionary in tickets:
		Cache.release(ticket)
	expect(Cache.status().admitted_jobs==0,"Reserved admission capacity recovered")

func expect(condition: bool,message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",message)
	return condition
