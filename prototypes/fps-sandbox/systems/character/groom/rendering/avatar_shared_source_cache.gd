extends RefCounted
## Worker-safe bounded retention of exact prepared source values. This is
## cache-owned logical payload, not a bound on live avatar or process RAM.
## Packed arrays use COW; mutable dictionaries are copied at the boundary.
const MAX_ENTRIES: int = 8
const MAX_BYTES: int = 16*1024*1024
const MAX_FIBERS: int = 6144
static var _mutex := Mutex.new()
static var _entries: Dictionary = {}
static var _order: Array[String] = []
static var _bytes: int = 0
static var _hits: int = 0
static var _misses: int = 0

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
		result = _entries[id].value.duplicate(true)
	else:
		_misses += 1
	_mutex.unlock()
	return result

static func put_source(key: PackedByteArray, source: Dictionary, meta: Dictionary) -> bool:
	if key.size()!=32 or not source.get("curves") is Dictionary or source.curves.is_empty() or source.curves.size()>MAX_FIBERS or not source.get("pin_fractions") is Dictionary or not source.pin_fractions.is_empty() or meta.get("surface_omitted",-1)!=0 or meta.get("surface_samples")!=source.curves.size():
		return false
	# Logical serialized source bytes, including root metadata. Dictionary
	# overhead, transient serialization and external consumers are excluded.
	var value: Dictionary = {"source":source.duplicate(true),"meta":meta.duplicate(true)}
	for metric: String in ["surface_disk_cache_hit","surface_disk_cache_saved","surface_disk_cache_ms","surface_shared_source_hit"]:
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

static func status() -> Dictionary:
	_mutex.lock()
	var result: Dictionary = {"entries":_entries.size(),"retained_bytes":_bytes,"hits":_hits,"misses":_misses}
	_mutex.unlock()
	return result

static func clear() -> void:
	_mutex.lock()
	_entries.clear()
	_order.clear()
	_bytes = 0
	_hits = 0
	_misses = 0
	_mutex.unlock()
