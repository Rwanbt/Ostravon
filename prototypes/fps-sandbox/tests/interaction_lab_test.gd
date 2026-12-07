extends SceneTree

const LAB := preload("res://labs/interaction_lab/interaction_lab.tscn")
const State = preload("res://systems/interaction/interaction_state.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var lab := LAB.instantiate() as InteractionLab
	root.add_child(lab)
	await _frames(12)
	var item := lab.get_node("Targets/Component") as InteractionTarget
	var hidden := lab.get_node("Targets/HiddenComponent") as InteractionTarget
	var player := lab.get_node("Player") as FpsController
	var origin := Vector3(0, 1.33, 3)
	_expect(lab.state.holder_of(1) == State.WORLD_OWNER, "World object is registered")
	_expect(not lab.pick_up(Vector3(0, 1.33, 5), Vector3.FORWARD), "Real ray cannot reach a distant object")
	var wall_origin := Vector3(3, 0.18, 2.4)
	_expect(not lab.pick_up(wall_origin, Vector3.FORWARD), "Real wall occludes the second object")
	_expect(lab.state.holder_of(2) == State.WORLD_OWNER, "Occluded object remains in world")
	_expect(lab.pick_up(origin, Vector3.FORWARD), "Visible reachable object can be picked up")
	_expect(lab.held_target() == item and not item.visible and item.collision_layer == 0,
		"Held object is hidden and no longer collides")
	_expect(not lab.pick_up(hidden.global_position + Vector3.UP, Vector3.DOWN), "Lab carry limit is one object")
	await _frames(2)
	_expect(not lab.drop(wall_origin, Vector3.FORWARD), "Vertical wall is not a valid placement")
	_expect(not lab.drop(player.first_person_camera.global_position, Vector3.DOWN), "Placement inside player is rejected")
	_expect(lab.held_target() == item, "Rejected placements preserve ownership")
	var drop_origin := Vector3(0, 1.68, 3)
	_expect(lab.drop(drop_origin, Vector3(0, -1, -0.5)), "Free ground accepts placement")
	await _frames(2)
	_expect(item.visible and item.collision_layer == 1 and lab.held_target() == null,
		"Dropped object returns to world with collision")
	_expect(lab.pick_up(item.global_position + Vector3.UP, Vector3.DOWN), "Dropped object can be picked up again")
	print("Interaction lab: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
