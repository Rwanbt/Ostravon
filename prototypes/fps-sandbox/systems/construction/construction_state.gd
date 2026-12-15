class_name ConstructionState
extends RefCounted

## Authoritative in-memory registry of placed pieces.
##
## It owns identity and durable fields (uid, profile_id, transform, health,
## state, revision) and nothing about rendering or physics. Resource
## consumption, progressive construction, structural checks and network
## replication stay outside this P0.1 prototype; the fields they will need are
## already present so a later layer never has to rewrite stored records.

const INITIAL_UID: int = 1

var revision: int = 0

var _catalog: ConstructionCatalog
var _pieces: Dictionary[int, Dictionary] = {}
var _next_uid: int = INITIAL_UID


func _init(catalog: ConstructionCatalog) -> void:
	_catalog = catalog


func place(profile_id: String, transform: Transform3D) -> Dictionary:
	if _catalog == null or not _catalog.contains(profile_id):
		return {"ok": false, "reason": "INVALID_PROFILE"}
	var profile := _catalog.profile(profile_id)
	var uid := _next_uid
	_next_uid += 1
	var piece := {
		"uid": uid,
		"profile_id": profile_id,
		"transform": transform,
		"length_scale": 1.0,
		"health": int(profile.get("health_max", 1)),
		"state": "placed",
		"revision": 1,
	}
	_pieces[uid] = piece
	revision += 1
	return {"ok": true, "uid": uid, "piece": piece.duplicate(true), "revision": revision}


func dismantle(uid: int) -> Dictionary:
	if not _pieces.has(uid):
		return {"ok": false, "reason": "UNKNOWN_PIECE", "uid": uid}
	var piece: Dictionary = _pieces[uid]
	_pieces.erase(uid)
	revision += 1
	return {
		"ok": true,
		"uid": uid,
		"profile_id": str(piece["profile_id"]),
		"piece": piece.duplicate(true),
		"revision": revision,
	}


func contains(uid: int) -> bool:
	return _pieces.has(uid)


func piece(uid: int) -> Dictionary:
	return _pieces.get(uid, {}).duplicate(true)


func pieces() -> Array[Dictionary]:
	var sorted_uids: Array[int] = []
	for uid: int in _pieces:
		sorted_uids.append(uid)
	sorted_uids.sort()
	var result: Array[Dictionary] = []
	for uid: int in sorted_uids:
		result.append(_pieces[uid].duplicate(true))
	return result


func piece_count() -> int:
	return _pieces.size()


func next_uid() -> int:
	return _next_uid
