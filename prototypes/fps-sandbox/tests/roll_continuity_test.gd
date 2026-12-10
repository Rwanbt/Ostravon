extends SceneTree

## Frame-continuity regression for the dodge roll.
##
## The roll has no authored clip: character_visual.gd layers a procedural tuck
## (and, for a dive, a reach) on the animated pose every tick. A pose layer that
## blends through the far side of a bone's rotation can snap the rig between two
## consecutive frames even while every scalar weight looks smooth, and the
## grounded pivot then jumps with it. This suite measures the ACTUAL rig pose —
## the local rotation of the posed bones and the rendered foot, ball, pelvis and
## head heights relative to the actor origin — once per physics tick, for a
## standing dive roll and a crouched low roll, and fails when any consecutive
## frame in the entry or exit window exceeds its continuity budget.
##
## Presentation only: no gameplay value is written by this suite.

const LAB_SCENE: String = "res://labs/movement_lab/movement_lab.tscn"
const SETTINGS_PATH: String = "user://__roll_continuity_test.json"
const FLAT_SPAWN := Vector3(-30.0, 0.05, -25.0)
const TICK: float = 1.0 / 60.0
## Sampled ticks after the controller reports the roll finished: the finish
## turn plus the straightening back to the ground animation.
const POST_TICKS: int = 24
## Entry window, in ticks from the first rolling frame. The dive reaches first
## and only starts tucking at roll progress 0.28 (tick 9); the low roll is
## already tucking on its first frame. 18 ticks cover both arrivals.
const ENTRY_TICKS: int = 18
## The roll-entry base clip crossfade (Jog/Crouch -> Idle) is a transition of the
## animated pose, not the procedural roll layer: the entry budgets start after
## its first frames. The pivot is not animated, so it is measured from the start.
const ENTRY_BONE_SKIP: int = 1
const ENTRY_LIMB_SKIP: int = 3
## Exit window, in ticks counted back from the last rolling frame.
const EXIT_TICKS: int = 16
const ROLL_TICK_LIMIT: int = 60
## Continuity budget for the pose layer, in radians of local bone rotation per
## physics tick. The tuck and the reach legitimately turn a limb while their
## weight ramps (measured max 0.45 rad/tick); a layer that flipped through the
## far side turned a calf more than 2.5 rad in one tick, which is the defect this
## suite guards.
const MAX_BONE_STEP: float = 0.50
## Continuity budget for a rendered limb height relative to the actor origin, in
## metres per tick. The dive reach and the low-roll ball curl are the fastest
## legitimate motions (measured 0.196 and 0.162 m/tick at their tuck arrivals);
## a pose discontinuity moved a foot 0.38-0.55 m in one tick.
const MAX_LIMB_ENTRY_DIVE: float = 0.22
const MAX_LIMB_ENTRY_LOW_ROLL: float = 0.18
const MAX_LIMB_EXIT: float = 0.28
## Continuity budget for the grounded pivot height, in metres per tick. During
## entry the pivot only blends onto the measured envelope, so it must not
## oscillate; during the release it must rise smoothly out of the tuck.
const MAX_PIVOT_ENTRY_STEP: float = 0.08
const MAX_PIVOT_EXIT_STEP: float = 0.22
## A monotonic release may still wobble by less than this per tick.
const REVERSAL_TOLERANCE: float = 0.02
const INPUT_ACTIONS: Array[StringName] = [&"dodge_roll", &"crouch", &"sprint", &"jump",
	&"move_forward", &"move_backward", &"move_left", &"move_right"]
const LIMB_BONES: Array[StringName] = [&"foot_l", &"foot_r", &"ball_l", &"ball_r"]
const POSE_BONES: Array[StringName] = [&"pelvis", &"spine_01", &"spine_02", &"spine_03",
	&"neck_01", &"Head", &"thigh_l", &"calf_l", &"foot_l", &"ball_l",
	&"thigh_r", &"calf_r", &"foot_r", &"ball_r",
	&"upperarm_l", &"lowerarm_l", &"hand_l", &"upperarm_r", &"lowerarm_r", &"hand_r"]
const SCENARIOS: Array[Dictionary] = [
	{&"label": "dive", &"crouched": false},
	{&"label": "low roll", &"crouched": true},
]

var _player: FpsController
var _visual: CharacterVisual
var _presentation: FpsPresentation
var _skeleton: Skeleton3D
var _pose_indices: Array[int] = []
var _previous_rotations: Array[Quaternion] = []
var _has_previous := false
var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(150.0).timeout.connect(_on_timeout)
	# Keep the real F1 settings file untouched and immune to a rebound dodge key.
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, SETTINGS_PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	InputBindings.restore_defaults()
	if change_scene_to_file(LAB_SCENE) != OK:
		printerr("FAIL: Movement Lab loads")
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	if _player == null:
		printerr("FAIL: Movement Lab instantiates the FPS player")
		quit(1)
		return
	_visual = _player.get_node("CharacterVisual") as CharacterVisual
	_presentation = _player.get_node("Presentation") as FpsPresentation
	# The lab starts in first person, where the body is hidden and the rig is not
	# advanced: the whole roll pose is presentation-only and must be drawn.
	_presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	await _frames(4)
	_skeleton = _visual.get_skeleton() if _visual != null else null
	if _skeleton == null:
		printerr("FAIL: the character visual exposes the posed skeleton")
		quit(1)
		return
	for bone: StringName in POSE_BONES:
		_pose_indices.append(_skeleton.find_bone(bone))
	await _frames(18)

	for entry: Dictionary in SCENARIOS:
		await _check_roll(entry[&"label"], entry[&"crouched"])

	print("Roll continuity: %d passed, %d failed." % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


## Drives one real roll on the lab player, samples every consecutive physics
## tick, and checks the entry and exit windows of the actual rig pose.
func _check_roll(label: String, crouched: bool) -> void:
	_release_all()
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, FLAT_SPAWN))
	await _frames(24)
	var waited := 0
	while not _player.can_dodge_roll() and waited < 240:
		await physics_frame
		waited += 1
	if crouched:
		Input.action_press(&"crouch")
		await _frames(18)
	Input.action_press(&"move_forward")
	await _frames(3)
	_previous_rotations.clear()
	_has_previous = false
	var rows: Array[Dictionary] = []
	for start in 6:
		_capture(rows, start - 6)
		await physics_frame
	_player.request_dodge_roll()
	var ended_at := -1
	for tick in ROLL_TICK_LIMIT + POST_TICKS:
		await physics_frame
		_capture(rows, tick)
		if ended_at < 0 and not _player.is_dodge_rolling():
			ended_at = tick
		if ended_at >= 0 and tick >= ended_at + POST_TICKS - 1:
			break
	var rolling_ticks: Array[int] = []
	for row in rows:
		if row["rolling"]:
			rolling_ticks.append(row["tick"])
	_expect(rolling_ticks.size() >= 28,
		"%s: the roll is sampled for at least 28 ticks (%d)" % [label, rolling_ticks.size()])
	if rolling_ticks.is_empty():
		Input.action_release(&"move_forward")
		Input.action_release(&"crouch")
		return
	var first := rolling_ticks[0]
	var last := rolling_ticks[rolling_ticks.size() - 1]
	var first_row := _row_at(rows, first)
	_expect(first_row["dive"] == not crouched,
		"%s: the sampled entry is the expected %s" %
		[label, "dive" if not crouched else "low roll"])
	var max_tuck := 0.0
	var max_extension := 0.0
	for row in rows:
		max_tuck = maxf(max_tuck, float(row["tuck"]))
		max_extension = maxf(max_extension, float(row["ext"]))
	_expect(max_tuck > 0.99, "%s: the body curls into the tuck (%.2f)" % [label, max_tuck])
	if crouched:
		_expect(max_extension == 0.0,
			"%s: the low roll applies no dive reach (%.2f)" % [label, max_extension])

	var entry := _window(rows, first, first + ENTRY_TICKS - 1)
	var exit := _window(rows, last - EXIT_TICKS + 1, last + POST_TICKS)
	var entry_bone := _window(rows, first + ENTRY_BONE_SKIP, first + ENTRY_TICKS - 1)
	var entry_limb := _window(rows, first + ENTRY_LIMB_SKIP, first + ENTRY_TICKS - 1)
	_check_bone_step(label, "entry", entry_bone)
	_check_bone_step(label, "exit", exit)
	_check_limb_step(label, "entry", entry_limb,
		MAX_LIMB_ENTRY_LOW_ROLL if crouched else MAX_LIMB_ENTRY_DIVE)
	_check_limb_step(label, "exit", exit, MAX_LIMB_EXIT)
	_check_pivot_step(label, "entry", entry, MAX_PIVOT_ENTRY_STEP)
	_check_pivot_step(label, "exit", exit, MAX_PIVOT_EXIT_STEP)
	# The straightening out of the tuck must rise in one direction: the ball rolls
	# its pivot down to the floor contact, then from that minimum the pivot lands
	# back on the pelvis and the pelvis lifts under it, without a frame that falls
	# back down first. The roll-down itself is legitimate motion, not a seam.
	var release_start := _release_start_tick(rows, last)
	_check_release_rise(label, rows, release_start, last)
	Input.action_release(&"move_forward")
	Input.action_release(&"crouch")
	await _frames(4)


func _check_bone_step(label: String, window: String, metrics: Dictionary) -> void:
	_expect(float(metrics["bone"]) <= MAX_BONE_STEP,
		"%s %s: no bone snaps between consecutive ticks (%s %.3f rad at tick %d, budget %.2f)" %
		[label, window, metrics["bone_name"], metrics["bone"], metrics["bone_tick"],
		MAX_BONE_STEP])


func _check_limb_step(label: String, window: String, metrics: Dictionary,
		budget: float) -> void:
	_expect(float(metrics["limb"]) <= budget,
		"%s %s: no rendered foot leaps between consecutive ticks (%s %.3f m at tick %d, budget %.2f)" %
		[label, window, metrics["limb_name"], metrics["limb"], metrics["limb_tick"],
		budget])


func _check_pivot_step(label: String, window: String, metrics: Dictionary,
		budget: float) -> void:
	_expect(float(metrics["pivot"]) <= budget,
		"%s %s: the grounded pivot never jumps between consecutive ticks (%.3f m at tick %d, budget %.2f)" %
		[label, window, metrics["pivot"], metrics["pivot_tick"], budget])


## @return the tick of the measured pivot's minimum inside the last stretch of
## the roll, i.e. where the ball has finished rolling down and the stand-up
## begins. The pivot legitimately descends before it, so the monotonic rise is
## checked from this minimum only.
func _release_start_tick(rows: Array[Dictionary], last_tick: int) -> int:
	var lowest := INF
	var lowest_tick := last_tick
	for row in rows:
		var tick: int = row["tick"]
		if not row["rolling"] or tick < last_tick - 11 or tick > last_tick:
			continue
		if float(row["pivot"]) < lowest:
			lowest = float(row["pivot"])
			lowest_tick = tick
	return lowest_tick


## The pivot and the pelvis rise monotonically out of the tuck. A small wobble
## below REVERSAL_TOLERANCE is tolerated; stepping back down is the defect.
func _check_release_rise(label: String, rows: Array[Dictionary],
		from_tick: int, to_tick: int) -> void:
	var worst_pivot := 0.0
	var worst_pivot_tick := -1
	var worst_pelvis := 0.0
	var worst_pelvis_tick := -1
	for index in range(1, rows.size()):
		var row := rows[index]
		var tick: int = row["tick"]
		if tick < from_tick or tick > to_tick:
			continue
		var previous := rows[index - 1]
		var pivot_delta := float(row["pivot"]) - float(previous["pivot"])
		if pivot_delta < worst_pivot:
			worst_pivot = pivot_delta
			worst_pivot_tick = tick
		var pelvis_delta := float(row["pelvis_y"]) - float(previous["pelvis_y"])
		if pelvis_delta < worst_pelvis:
			worst_pelvis = pelvis_delta
			worst_pelvis_tick = tick
	_expect(worst_pivot >= -REVERSAL_TOLERANCE,
		"%s release: the pivot only rises (worst step %.3f m at tick %d, tolerance %.2f)" %
		[label, worst_pivot, worst_pivot_tick, REVERSAL_TOLERANCE])
	_expect(worst_pelvis >= -REVERSAL_TOLERANCE,
		"%s release: the pelvis only rises (worst step %.3f m at tick %d, tolerance %.2f)" %
		[label, worst_pelvis, worst_pelvis_tick, REVERSAL_TOLERANCE])


## @return the largest consecutive-tick change inside [from_tick, to_tick]. A pair
## belongs to the window when its later row is inside it, so the transition into
## the first rolling frame and out of the last one are both measured.
func _window(rows: Array[Dictionary], from_tick: int, to_tick: int) -> Dictionary:
	var metrics := {
		"bone": 0.0, "bone_tick": -1, "bone_name": &"",
		"limb": 0.0, "limb_tick": -1, "limb_name": &"",
		"pivot": 0.0, "pivot_tick": -1,
	}
	for index in range(1, rows.size()):
		var row := rows[index]
		var tick: int = row["tick"]
		if tick < from_tick or tick > to_tick:
			continue
		var previous := rows[index - 1]
		if float(row["pose_delta"]) > float(metrics["bone"]):
			metrics["bone"] = row["pose_delta"]
			metrics["bone_tick"] = tick
			metrics["bone_name"] = row["pose_bone"]
		for bone: StringName in LIMB_BONES:
			var delta := absf(float(row[bone]) - float(previous[bone]))
			if delta > float(metrics["limb"]):
				metrics["limb"] = delta
				metrics["limb_tick"] = tick
				metrics["limb_name"] = bone
		var pivot_delta := absf(float(row["pivot"]) - float(previous["pivot"]))
		if pivot_delta > float(metrics["pivot"]):
			metrics["pivot"] = pivot_delta
			metrics["pivot_tick"] = tick
	return metrics


func _capture(rows: Array[Dictionary], tick: int) -> void:
	var actor_y := _player.global_position.y
	var row := {
		"tick": tick,
		"rolling": _player.is_dodge_rolling(),
		"dive": _player.is_dive_rolling(),
		"progress": _player.get_roll_progress(),
		"tuck": _visual.get_roll_tuck_weight(),
		"ext": _visual.get_roll_extension_weight(),
		"pivot": _visual.get_roll_pivot_height(),
		"pose_delta": 0.0,
		"pose_bone": &"",
	}
	for bone: StringName in LIMB_BONES:
		row[bone] = _bone_height(bone, actor_y)
	row["pelvis_y"] = _bone_height(&"pelvis", actor_y)
	var pose_delta := 0.0
	var pose_bone := &""
	for index in _pose_indices.size():
		var bone_index := _pose_indices[index]
		if bone_index < 0:
			continue
		var rotation := _skeleton.get_bone_pose_rotation(bone_index)
		if _has_previous and index < _previous_rotations.size():
			var delta := _previous_rotations[index].angle_to(rotation)
			if delta > pose_delta:
				pose_delta = delta
				pose_bone = _skeleton.get_bone_name(bone_index)
		if index >= _previous_rotations.size():
			_previous_rotations.resize(_pose_indices.size())
		_previous_rotations[index] = rotation
	_has_previous = true
	row["pose_delta"] = pose_delta
	row["pose_bone"] = pose_bone
	rows.append(row)


func _bone_height(bone: StringName, actor_y: float) -> float:
	var index := _skeleton.find_bone(bone)
	if index < 0:
		return INF
	return _skeleton.to_global(_skeleton.get_bone_global_pose(index).origin).y - actor_y


func _row_at(rows: Array[Dictionary], tick: int) -> Dictionary:
	for row in rows:
		if row["tick"] == tick:
			return row
	return {}


func _release_all() -> void:
	for action: StringName in INPUT_ACTIONS:
		if InputMap.has_action(action):
			Input.action_release(action)


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: ", label)
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _on_timeout() -> void:
	printerr("FAIL: Roll continuity suite exceeded its time limit.")
	quit(1)
