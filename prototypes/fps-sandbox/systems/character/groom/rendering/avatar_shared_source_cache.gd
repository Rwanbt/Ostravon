extends RefCounted
## Worker-safe bounded retention of exact prepared source values. This is
## cache-owned logical payload, not a bound on live avatar or process RAM.
## Packed arrays use COW; mutable dictionaries are copied at the boundary.
const MAX_ENTRIES: int = 8
const MAX_BYTES: int = 16*1024*1024
const MAX_FIBERS: int = 6144
const MAX_PRODUCERS: int = 2
const MAX_JOBS: int = 18
static var _mutex := Mutex.new()
static var _entries: Dictionary = {}
static var _order: Array[String] = []
static var _bytes: int = 0
static var _hits: int = 0
static var _misses: int = 0
static var _admitted: int = 0
static var _pending: Array[Dictionary] = []
static var _producers: Dictionary = {}
static var _producer_starts: int = 0
static var _coalesced_hits: int = 0
static var _admission_rejects: int = 0
static var _cancelled_waiters: int = 0
static var _peak_producers: int = 0

static func get_source(key: PackedByteArray) -> Dictionary:
	if key.size()!=32:
		return {}
	var id: String = key.hex_encode()
	_mutex.lock()
	var result: Dictionary = {}
	if _entries.has(id):
		_hits += 1
		_order.erase(id)
		_order.append(id)
		result = _entries[id].value
	else:
		_misses += 1
	_mutex.unlock()
	return result.duplicate(true)

static func put_source(key: PackedByteArray, source: Dictionary, meta: Dictionary) -> bool:
	if key.size()!=32 or not source.get("curves") is Dictionary or source.curves.is_empty() or source.curves.size()>MAX_FIBERS or not source.get("pin_fractions") is Dictionary or not source.pin_fractions.is_empty() or meta.get("surface_omitted",-1)!=0 or meta.get("surface_samples")!=source.curves.size():
		return false
	# Logical serialized source bytes, including root metadata. Dictionary
	# overhead, transient serialization and external consumers are excluded.
	var value: Dictionary = {"source":source.duplicate(true),"meta":meta.duplicate(true)}
	for metric: String in ["surface_disk_cache_hit","surface_disk_cache_saved","surface_disk_cache_ms","surface_shared_source_hit","surface_shared_source_coalesced","surface_shared_source_wait_ms"]:
		value.meta.erase(metric)
	var bytes: int = var_to_bytes(value).size()
	if bytes<=0 or bytes>MAX_BYTES:
		return false
	var id: String = key.hex_encode()
	_mutex.lock()
	if _entries.has(id):
		_bytes -= _entries[id].bytes
		_entries.erase(id)
		_order.erase(id)
	while not _order.is_empty() and (_order.size()>=MAX_ENTRIES or _bytes+bytes>MAX_BYTES):
		var oldest: String = _order.pop_front()
		_bytes -= _entries[oldest].bytes
		_entries.erase(oldest)
	_entries[id] = {"value":value,"bytes":bytes}
	_order.append(id)
	_bytes += bytes
	_mutex.unlock()
	return true

## Reserve before starting a thread, so waiting threads and retained snapshots
## are bounded too. All ticket fields except the immutable semaphore are
## accessed under _mutex. A ticket belongs to exactly one SourceJob.
static func reserve() -> Dictionary:
	_mutex.lock()
	var ticket: Dictionary = {}
	if _admitted<MAX_JOBS:
		_admitted += 1
		ticket = {"signal":Semaphore.new(),"state":"reserved","id":"","value":{},"cancelled":false}
	else:
		_admission_rejects += 1
	_mutex.unlock()
	return ticket

## Worker only. One blocking semaphore wait, no polling. The queue is FIFO
## among eligible distinct keys; a same-key waiter never becomes a second
## producer while its producer still owns that key.
static func acquire(ticket: Dictionary,key: PackedByteArray) -> Dictionary:
	_mutex.lock()
	if ticket.cancelled or key.size()!=32:
		_mutex.unlock()
		return {}
	var id: String = key.hex_encode()
	ticket.id = id
	if _entries.has(id):
		_hits += 1
		_order.erase(id)
		_order.append(id)
		var value: Dictionary = _entries[id].value
		ticket.state = "hit"
		_mutex.unlock()
		return {"role":"hit","value":value.duplicate(true)}
	_misses += 1
	if not _producers.has(id) and _producers.size()<MAX_PRODUCERS and _pending.is_empty():
		_start_locked(ticket)
		_mutex.unlock()
		return {"role":"producer"}
	ticket.state = "waiting"
	_pending.append(ticket)
	var wake: Semaphore = ticket.signal
	_dispatch_locked()
	_mutex.unlock()
	wake.wait()
	_mutex.lock()
	var role: String = ticket.state
	var value: Dictionary = ticket.value
	ticket.value = {}
	var cancelled: bool = ticket.cancelled
	# A promoted producer owns its slot until release(), even if cancellation
	# races with the semaphore wake.
	_mutex.unlock()
	if cancelled:
		return {}
	return {"role":role,"value":value.duplicate(true)}

static func _start_locked(ticket: Dictionary) -> void:
	ticket.state = "producer"
	_producers[ticket.id] = ticket
	_producer_starts += 1
	_peak_producers = maxi(_peak_producers,_producers.size())

static func _dispatch_locked() -> void:
	var i: int = 0
	while i<_pending.size():
		var ticket: Dictionary = _pending[i]
		if _entries.has(ticket.id):
			_pending.remove_at(i)
			_hits += 1
			_coalesced_hits += 1
			ticket.state = "coalesced"
			ticket.value = _entries[ticket.id].value
			ticket.signal.post()
		elif not _producers.has(ticket.id) and _producers.size()<MAX_PRODUCERS:
			_pending.remove_at(i)
			_start_locked(ticket)
			ticket.signal.post()
		else:
			i += 1

## Cancel does not release a running producer slot early. Wake only pending
## waiters; their worker performs the final release. Main never joins here.
static func cancel_ticket(ticket: Dictionary) -> void:
	if ticket.is_empty():
		return
	_mutex.lock()
	ticket.cancelled = true
	if ticket.state=="waiting":
		_pending.erase(ticket)
		ticket.state = "cancelled"
		_cancelled_waiters += 1
		ticket.signal.post()
	_mutex.unlock()

## Every admitted job releases exactly once, including failed thread starts.
## Failure/cancellation promotes another queued request; successful results
## are handed directly to waiters independently of cache retention/eviction.
static func release(ticket: Dictionary,result: Dictionary = {}) -> void:
	if ticket.is_empty():
		return
	# Copy before taking the scheduler mutex; callers own the returned result.
	var value: Dictionary = result.duplicate(true) if not result.is_empty() else {}
	_mutex.lock()
	if ticket.state=="released":
		_mutex.unlock()
		return
	if ticket.state=="producer":
		_producers.erase(ticket.id)
		if not ticket.cancelled and not value.is_empty():
			var i: int = 0
			while i<_pending.size():
				var waiter: Dictionary = _pending[i]
				if waiter.id==ticket.id:
					_pending.remove_at(i)
					waiter.state = "coalesced"
					waiter.value = value
					_coalesced_hits += 1
					_hits += 1
					waiter.signal.post()
				else:
					i += 1
	elif ticket.state=="waiting":
		_pending.erase(ticket)
	ticket.state = "released"
	ticket.value = {}
	_admitted -= 1
	_dispatch_locked()
	_mutex.unlock()

static func status() -> Dictionary:
	_mutex.lock()
	var result: Dictionary = {"entries":_entries.size(),"retained_bytes":_bytes,"hits":_hits,"misses":_misses,
		"active_producers":_producers.size(),"pending_jobs":_pending.size(),"admitted_jobs":_admitted,
		"max_producers":MAX_PRODUCERS,"max_jobs":MAX_JOBS,"producer_starts":_producer_starts,
		"coalesced_hits":_coalesced_hits,"admission_rejects":_admission_rejects,"cancelled_waiters":_cancelled_waiters,
		"peak_producers":_peak_producers}
	_mutex.unlock()
	return result

static func clear() -> void:
	_mutex.lock()
	_entries.clear()
	_order.clear()
	_bytes = 0
	_hits = 0
	_misses = 0
	# Clear retention, not live tickets. Reset counters only while idle.
	if _admitted==0:
		_producer_starts = 0
		_coalesced_hits = 0
		_admission_rejects = 0
		_cancelled_waiters = 0
		_peak_producers = 0
	_mutex.unlock()
