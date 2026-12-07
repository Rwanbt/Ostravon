class_name InteractionLab
extends Node3D

const State = preload("res://systems/interaction/interaction_state.gd")
const Geometry = preload("res://systems/interaction/interaction_geometry.gd")
const Target = preload("res://systems/interaction/interaction_target.gd")
const LOCAL_ACTOR: int = 1

var state := State.new()
var _targets: Array[Target] = []
var _request_id: int = 0
var _pending_action: int = -1

@onready var _player: FpsController = $Player
@onready var _input: LocalFpsInput = $Player/LocalInput
@onready var _prompt: Label = $Hud/Prompt
@onready var _status: Label = $Hud/Status


func _ready() -> void:
	for child in $Targets.get_children():
		var target := child as Target
		if target == null or not state.register_target(target.target_id):
			push_error("Invalid interaction lab target: %s" % child.name)
			continue
		_targets.append(target)
	_player.set_spawn_transform($Spawn.global_transform)
	_input.activate()


func _unhandled_input(event: InputEvent) -> void:
	if not _input.is_captured() or not event is InputEventKey:
		return
	if not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_E: _pending_action = State.Action.PICK_UP
		KEY_G: _pending_action = State.Action.DROP
		_: return
	get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	var action := _pending_action
	_pending_action = -1
	var camera := _player.first_person_camera
	if not _input.is_captured() or not camera.current:
		_prompt.text = ""
		return
	var origin := camera.global_position
	var direction := -camera.global_basis.z
	if action == State.Action.PICK_UP:
		_status.text = "Objet ramassé" if pick_up(origin, direction) else "Ramassage impossible"
	elif action == State.Action.DROP:
		_status.text = "Objet déposé" if drop(origin, direction) else "Dépôt impossible : viser un sol libre"
	_update_prompt(origin, direction)


func held_target() -> Target:
	for target in _targets:
		if state.holder_of(target.target_id) == LOCAL_ACTOR:
			return target
	return null


func _find_target_hit(origin: Vector3, direction: Vector3) -> Dictionary:
	return Geometry.find_target_hit(_player.get_world_3d().direct_space_state,
		origin, direction, [_player.get_rid()])


func pick_up(origin: Vector3, direction: Vector3) -> bool:
	if held_target() != null:
		return false
	var hit := _find_target_hit(origin, direction)
	if hit.is_empty():
		return false
	var target := hit["collider"] as Target
	# Use the actual hit distance, not the distance to the object's center.
	var point: Vector3 = hit["position"]
	_request_id += 1
	if state.apply_request(LOCAL_ACTOR, _request_id, State.Action.PICK_UP,
			target.target_id, origin.distance_to(point), true) != State.Result.ACCEPTED:
		return false
	target.set_carried(true)
	return true


func drop(origin: Vector3, direction: Vector3) -> bool:
	var target := held_target()
	if target == null:
		return false
	var placement := Geometry.find_placement(_player.get_world_3d().direct_space_state,
		origin, direction, target, _player.get_rid())
	if placement.is_empty():
		return false
	var center: Vector3 = placement["position"]
	_request_id += 1
	if state.apply_request(LOCAL_ACTOR, _request_id, State.Action.DROP,
			target.target_id, origin.distance_to(center), true) != State.Result.ACCEPTED:
		return false
	target.global_transform = Transform3D(Basis.IDENTITY, center)
	target.set_carried(false)
	return true


func _update_prompt(origin: Vector3, direction: Vector3) -> void:
	var held := held_target()
	if held != null:
		_prompt.text = "G — Déposer %s (viser un sol libre)" % held.display_name
		return
	var target := _find_target_hit(origin, direction).get("collider") as Target
	_prompt.text = "E — Ramasser %s" % target.display_name if target != null else ""
