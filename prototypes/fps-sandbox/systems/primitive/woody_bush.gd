class_name WoodyBush
extends StaticBody3D

# Woody bush V0.2: the main source of branches in the primitive loop. The three
# delivered GLBs are filters of one seeded skeleton, so switching state only
# toggles visibility: the node never moves, and the single proxy collision is
# untouched by a harvest.
#
# Harvest_A/B/C are separate meshes in the intact GLB. The intact -> partial
# transition removes B and C, the partial -> exhausted one removes A. That is
# what makes the two-then-one branch yield match the art instead of duplicating
# a group.

enum State { INTACT, PARTIAL, EXHAUSTED }

const MODEL_PATHS: Array[String] = [
	"res://assets/objects/ostravon-bush-woody-v02.glb",
	"res://assets/objects/ostravon-bush-woody-v02-partial.glb",
	"res://assets/objects/ostravon-bush-woody-v02-exhausted.glb",
]

# Groups the art actually removes on each transition.
const YIELD_GROUPS: Array = [
	["Harvest_B", "Harvest_C"],
	["Harvest_A"],
]

# Offsets from the Asset Factory manifest, used only if a marker node is absent.
const MARKER_OFFSETS: Dictionary = {
	"Harvest_A": Vector3(0.193844, 0.283027, -0.082419),
	"Harvest_B": Vector3(-0.071992, 0.316884, 0.193835),
	"Harvest_C": Vector3(-0.00158, 0.409466, -0.198902),
}

const TRUNK_RADIUS := 0.55
const TRUNK_HEIGHT := 0.95
const SHAKE_DEGREES := 1.4
const RUSTLE_VOLUME_DB := -7.0
const SNAP_VOLUME_DB := -4.0

const RUSTLE_STREAM := preload("res://assets/audio/footsteps/leaves/leaves01.ogg")
const SNAP_STREAM := preload("res://assets/audio/impacts/wood_hit_01.ogg")

var _hits_per_transition := 2
var _yields: Array[int] = [2, 1]
var _respawn_seconds := 0.0
var _state: int = State.INTACT
var _hits_left := 2
var _respawn_left := 0.0
var _configured := false
var _models: Array[Node3D] = []
var _markers: Dictionary[String, Node3D] = {}
var _rustle: AudioStreamPlayer3D
var _snap: AudioStreamPlayer3D
var _shake: Tween


func configure(hits_per_transition: int, yields: Array[int], respawn_seconds: float) -> Error:
	if _configured or hits_per_transition <= 0 or not is_finite(respawn_seconds) \
			or respawn_seconds < 0.0 or yields.size() != MODEL_PATHS.size() - 1:
		return ERR_INVALID_PARAMETER
	for count: int in yields:
		if count < 0:
			return ERR_INVALID_PARAMETER
	_hits_per_transition = hits_per_transition
	_hits_left = hits_per_transition
	_yields = yields.duplicate()
	_respawn_seconds = respawn_seconds
	if not _build_models():
		return ERR_FILE_MISSING_DEPENDENCIES
	_build_collision()
	_build_audio()
	_configured = true
	return OK


func state_id() -> int:
	return int(_state)


func is_exhausted() -> bool:
	return _state == State.EXHAUSTED


func hits_left() -> int:
	return _hits_left


func respawn_left() -> float:
	return _respawn_left


func prompt_text() -> String:
	if _state == State.EXHAUSTED:
		return "Buisson ligneux — épuisé"
	return "Buisson ligneux — Clic gauche (%d coup(s)) pour les branches" % _hits_left


func state_model() -> Node3D:
	return _models[int(_state)] if not _models.is_empty() else null


# @pre The caller validated a bare-hand strike on this bush.
# Returns the branches that must become real world objects, already positioned
# on the detachable group. A non-advancing hit still reports the remaining count
# so the HUD can show progress.
func strike() -> Dictionary:
	if not _configured or _state == State.EXHAUSTED:
		return {"advanced": false, "hits_left": 0, "positions": [] as Array[Vector3]}
	_play(_rustle, RUSTLE_VOLUME_DB)
	_shake_foliage()
	_hits_left -= 1
	if _hits_left > 0:
		return {"advanced": false, "hits_left": _hits_left, "positions": [] as Array[Vector3]}
	var transition := _state
	_state = mini(_state + 1, int(State.EXHAUSTED))
	_hits_left = _hits_per_transition
	_show_state()
	_play(_snap, SNAP_VOLUME_DB)
	if _state == State.EXHAUSTED and _respawn_seconds > 0.0:
		_respawn_left = _respawn_seconds
	return {"advanced": true, "hits_left": _hits_left,
		"positions": _yield_positions(transition)}


# Regeneration is modelled but off by default (0 s). A positive delay restores
# the intact state and its hit budget without moving or rebuilding anything.
func advance(delta: float) -> bool:
	if _state != State.EXHAUSTED or _respawn_seconds <= 0.0:
		return false
	if not is_finite(delta) or delta <= 0.0:
		return false
	_respawn_left = maxf(0.0, _respawn_left - delta)
	if _respawn_left > 0.0:
		return false
	_state = State.INTACT
	_hits_left = _hits_per_transition
	_show_state()
	return true


func _yield_positions(transition: int) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	if transition < 0 or transition >= YIELD_GROUPS.size():
		return positions
	var groups: Array = YIELD_GROUPS[transition]
	var count := mini(_yields[transition], groups.size())
	for index in range(count):
		var group := str(groups[index])
		var marker := _markers.get(group) as Node3D
		if marker != null:
			positions.append(marker.global_position)
		else:
			var offset: Vector3 = MARKER_OFFSETS[group] if MARKER_OFFSETS.has(group) \
				else Vector3.UP * 0.4
			positions.append(global_position + offset)
	return positions


func _build_models() -> bool:
	for index in range(MODEL_PATHS.size()):
		if not ResourceLoader.exists(MODEL_PATHS[index]):
			_clear_models()
			return false
		var scene := load(MODEL_PATHS[index]) as PackedScene
		var model := scene.instantiate() as Node3D if scene != null else null
		if model == null:
			_clear_models()
			return false
		add_child(model)
		model.visible = index == 0
		_models.append(model)
	for group: String in ["Harvest_A", "Harvest_B", "Harvest_C"]:
		var marker := _find_marker(_models[0], group)
		if marker != null:
			_markers[group] = marker
	return true


func _clear_models() -> void:
	for model: Node3D in _models:
		model.queue_free()
	_models.clear()


func _find_marker(model: Node3D, group: String) -> Node3D:
	var suffix := "__" + group
	for node: Node in model.find_children("*", "Node3D", true, false):
		if node.name.ends_with(suffix):
			return node as Node3D
	return null


# One stable proxy for every state. The intact hull contains the partial and
# exhausted ones, so the shape never grows or shrinks after a harvest.
func _build_collision() -> void:
	collision_layer = 1
	collision_mask = 0
	var shape := CylinderShape3D.new()
	shape.radius = TRUNK_RADIUS
	shape.height = TRUNK_HEIGHT
	var collision := CollisionShape3D.new()
	collision.name = "BushProxy"
	collision.shape = shape
	collision.position = Vector3(0.0, TRUNK_HEIGHT * 0.5, 0.0)
	add_child(collision)


func _build_audio() -> void:
	_rustle = AudioStreamPlayer3D.new()
	_rustle.name = "Rustle"
	_rustle.stream = RUSTLE_STREAM
	_rustle.max_distance = 12.0
	add_child(_rustle)
	_snap = AudioStreamPlayer3D.new()
	_snap.name = "Snap"
	_snap.stream = SNAP_STREAM
	_snap.max_distance = 14.0
	add_child(_snap)


func _play(player: AudioStreamPlayer3D, volume_db: float) -> void:
	if player == null or player.stream == null:
		return
	player.volume_db = volume_db
	player.play()


func _show_state() -> void:
	for index in range(_models.size()):
		_models[index].visible = index == int(_state)


# A short sway of the canopy, not a code animation: the delivered asset has no
# rig, and the signal must stay readable without introducing an animation layer.
func _shake_foliage() -> void:
	var model := state_model()
	if model == null:
		return
	var foliage := model.find_child("Foliage", true, false) as Node3D
	if foliage == null:
		return
	if _shake != null and _shake.is_running():
		_shake.kill()
		foliage.rotation = Vector3.ZERO
	var angle := deg_to_rad(SHAKE_DEGREES)
	_shake = create_tween()
	_shake.tween_property(foliage, "rotation:z", angle, 0.06)
	_shake.tween_property(foliage, "rotation:z", -angle * 0.7, 0.08)
	_shake.tween_property(foliage, "rotation:z", 0.0, 0.10)
