extends RefCounted
## Editor-only bounded cache. Accounted bytes are a conservative mesh payload
## estimate, not actual GPU/allocator residency. Owners release after detaching.
const MAX_ENTRIES := 2
const MAX_BYTES := 16 * 1024 * 1024
var _entries := {}
var _clock := 0
var builds := 0
var hits := 0
var evictions := 0


static func key_for(review: GeneratedPlasterPreview, count: int) -> String:
	if review == null or not review.is_relief_study or count not in [0,128,256]:
		return ""
	if RegEx.create_from_string("^[0-9a-f]{64}$").search(review.candidate_manifest_sha) == null:
		return ""
	return "%s:%s:%d:mesh-v1" % [review.material_id,review.candidate_manifest_sha,count]


func acquire(review: GeneratedPlasterPreview,count: int) -> ArrayMesh:
	var key := key_for(review,count)
	if key.is_empty():
		return null
	_clock += 1
	if _entries.has(key):
		var e: Dictionary = _entries[key]
		e["users"] += 1
		e["last"] = _clock
		hits += 1
		return e["mesh"]
	# Reserve the conservative worst case before building; no pinned eviction.
	var grid := 128 if count == 128 else 256
	var reserve := (grid+1)*(grid+1)*64+grid*grid*6*4
	while _entries.size() >= MAX_ENTRIES or accounted_bytes()+reserve > MAX_BYTES:
		if not _evict_oldest_idle():
			return null
	var mesh := HybridReliefPatch.build_geometry(review,count)
	if mesh == null:
		return null
	var size := mesh.surface_get_array_len(0)*64+mesh.surface_get_array_index_len(0)*4
	if size > reserve:
		return null
	builds += 1
	_entries[key] = {"mesh":mesh,"bytes":size,"users":1,"last":_clock}
	return mesh


func release(key: String) -> bool:
	if not _entries.has(key) or int(_entries[key]["users"]) <= 0:
		return false
	_clock += 1
	_entries[key]["users"] -= 1
	_entries[key]["last"] = _clock
	return true


func _evict_oldest_idle() -> bool:
	var oldest := ""
	for key: String in _entries:
		if int(_entries[key]["users"]) == 0 and (oldest.is_empty() or int(_entries[key]["last"]) < int(_entries[oldest]["last"])):
			oldest = key
	if oldest.is_empty():
		return false
	_entries.erase(oldest)
	evictions += 1
	return true


func trim_idle() -> void:
	while _evict_oldest_idle():
		pass


func accounted_bytes() -> int:
	var total := 0
	for entry: Dictionary in _entries.values():
		total += int(entry["bytes"])
	return total


func stats() -> Dictionary:
	var users := 0
	for entry: Dictionary in _entries.values():
		users += int(entry["users"])
	return {"entries":_entries.size(),"bytes_estimate":accounted_bytes(),"leases":users,
		"builds":builds,"hits":hits,"evictions":evictions}
