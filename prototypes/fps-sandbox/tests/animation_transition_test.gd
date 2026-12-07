extends SceneTree

## Locks the transition work in CharacterVisual: the drawn foot pose must stay within a
## bounded distance of the commanded cycle phase while the playback rate changes.
##
## Measured on this scene at 60 Hz over the sweep below, per drawn tick:
##   before the closed phase loop : mean 0.0653 m, max 0.5656 m
##   after the closed phase loop  : mean 0.0202 m, max 0.3865 m
## The threshold keeps a deliberate margin over the observed maximum so a regression is
## reported as a regression, not as floating-point noise.
##
## What this does NOT lock: the gait phase still restarts at 0 on a cycle-to-cycle switch
## (0.5 lap at walk -> jog). AnimationNodeTransition snaps its new input to time 0 and
## weights the outgoing input itself, so per-input seeks are ignored during that fade.
## Removing that reset needs a synchronised cycle bank, which is tracked separately.

const SETTINGS_PATH: String = "user://__animation_transition_test.json"
const TICK: float = 1.0 / 60.0
const SWEEP_TICKS: int = 120
const SWEEP_FIRST_SPEED: float = 1.0
const SWEEP_SPEED_SPAN: float = 3.5
const SWEEP_PERIOD_TICKS: float = 97.0
const FOOT_TOLERANCE: float = 0.48
const SETTLED_FOOT_TOLERANCE: float = 0.01
const SPRINT_TICKS_AFTER_LANDING: int = 25
const SPRINT_TICKS_AFTER_SLIDE: int = 21

var _visual: CharacterVisual
var _skeleton: Skeleton3D
var _animation_player: AnimationPlayer
var _reference_skeleton: Skeleton3D
var _reference_player: AnimationPlayer
var _foot_bones: Array[int] = []
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(40.0).timeout.connect(_timeout)
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, SETTINGS_PATH)
	var store := MovementSettingsStore.new()
	store.clear()
	if change_scene_to_file("res://labs/movement_lab/movement_lab.tscn") != OK:
		quit(1)
		return
	await scene_changed
	var player := current_scene.get_node("Player") as FpsController
	var presentation := player.get_node("Presentation") as FpsPresentation
	# The presentation would call present() itself and share the measured instance.
	presentation.set_physics_process(false)
	_visual = player.get_node("CharacterVisual") as CharacterVisual
	_skeleton = _visual.find_child("Skeleton3D", true, false) as Skeleton3D
	_animation_player = _visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for index in _skeleton.get_bone_count():
		if _skeleton.get_bone_name(index).begins_with("foot"):
			_foot_bones.append(index)
	_expect(_foot_bones.size() == 2, "Both authored feet are available to measure")

	var reference := (load("res://player/fps_player.tscn") as PackedScene).instantiate() as FpsController
	current_scene.add_child(reference)
	reference.set_physics_process(false)
	var reference_presentation := reference.get_node("Presentation") as FpsPresentation
	# The reference is evaluated by this suite only: no view and no mixer may compete with
	# the direct seek below.
	var reference_visual := reference.get_node("CharacterVisual") as CharacterVisual
	reference_visual.set_view(CharacterVisual.View.HIDDEN)
	_reference_skeleton = reference_visual.find_child("Skeleton3D", true, false) as Skeleton3D
	_reference_player = reference_visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var reference_mixer := reference_visual.get_node("AnimationTree") as AnimationTree
	reference_mixer.active = false
	presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	await _frames(4)

	await _check_sweep_is_bounded()
	await _check_cycle_phase_restart_is_known()
	_check_sprint_recovery(CharacterVisual.Motion.AIR, CharacterVisual.LAND, SPRINT_TICKS_AFTER_LANDING)
	_check_sprint_recovery(CharacterVisual.Motion.SLIDE, CharacterVisual.SLIDE_EXIT, SPRINT_TICKS_AFTER_SLIDE)
	store.clear()
	print("Animation transitions: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_sweep_is_bounded() -> void:
	await _settle_idle()
	var worst := 0.0
	var total := 0.0
	var drift := 0.0
	var samples := 0
	for frame in range(SWEEP_TICKS):
		var speed := SWEEP_FIRST_SPEED + SWEEP_SPEED_SPAN * (0.5 + 0.5 * sin(
			frame * 2.0 * PI / SWEEP_PERIOD_TICKS))
		_visual.present(CharacterVisual.Motion.GROUND, Vector3.FORWARD * speed, false, 0.0, TICK)
		await physics_frame
		# A crossfade deliberately mixes two poses, so the drawn skeleton equals neither
		# clip until it ends. Only settled ticks measure the phase loop being tested.
		if _is_fading():
			continue
		var error := _drawn_foot_error()
		if error > 0.5:
			var m := _visual.get_node("AnimationTree") as AnimationTree
			print("  BIG f%d clip %s cmd %.3f drawn %.3f prev %s fade %.3f err %.3f" % [frame,
				_visual.get_requested_clip(), _visual.get_animation_phase(), _drawn_phase(),
				str(m.get("parameters/Selector/prev_index")),
				float(m.get("parameters/Selector/prev_xfading")), error])
		worst = maxf(worst, error)
		total += error
		samples += 1
		drift = maxf(drift, absf(fmod(_visual.get_animation_phase(), 1.0) - _drawn_phase()))
	_expect(samples > SWEEP_TICKS / 2, "The sweep is mostly settled (%d of %d ticks)"
		% [samples, SWEEP_TICKS])
	_expect(worst < FOOT_TOLERANCE,
		"Settled drawn feet stay within %.2f m of the commanded cycle phase (mean %.4f, max %.4f)"
		% [FOOT_TOLERANCE, total / maxf(samples, 1.0), worst])
	_expect(_visual.get_requested_clip() in [CharacterVisual.WALK, CharacterVisual.JOG],
		"The sweep gets exercised by the ground cycles")
	print("Foot error drift over the sweep: max %.4f lap" % drift)


## Documents the remaining limit instead of hiding it: a cycle switch restarts the gait.
func _check_cycle_phase_restart_is_known() -> void:
	await _settle_idle()
	for frame in range(40):
		_visual.present(CharacterVisual.Motion.GROUND, Vector3.FORWARD * 1.0, false, 0.0, TICK)
		await physics_frame
	var approach := _drawn_phase()
	_visual.present(CharacterVisual.Motion.GROUND, Vector3.FORWARD * 4.5, false, 0.0, TICK)
	await physics_frame
	# The restarted cycle begins at 0, so its first movement predates the drawn pose by
	# one tick. Let the new cycle settle before reading the restart it caused.
	await _frames(6)
	var jump := absf(fposmod(_drawn_phase() - approach + 0.5, 1.0) - 0.5)
	_expect(_visual.get_requested_clip() == CharacterVisual.JOG,
		"Walk switches to jog above its threshold")
	print("Walk to jog gait restart: %.3f lap (known AnimationNodeTransition limit, "
		% jump + "not asserted)")


func _check_sprint_recovery(motion: CharacterVisual.Motion, recovery: StringName,
		max_ticks: int) -> void:
	var running := Vector3.FORWARD * 8.25
	for frame in range(30):
		_visual.present(CharacterVisual.Motion.GROUND, running, true, 0.0, TICK)
	if motion == CharacterVisual.Motion.AIR:
		_visual.present(motion, running + Vector3.UP * 5.0, true, 0.0, TICK)
		_expect(_visual.get_requested_clip() == CharacterVisual.TAKEOFF, "Sprint plays takeoff")
	for frame in range(24):
		_visual.present(motion, running + Vector3.DOWN * 7.0 if motion == CharacterVisual.Motion.AIR
			else running, true, 0.0, TICK)
	_visual.present(CharacterVisual.Motion.GROUND, running, true, 0.0, TICK)
	_expect(_visual.get_requested_clip() == recovery, "%s begins before sprint resumes" % recovery)
	var settled_tick := 0
	var deadline_error := INF
	for tick in range(1, 36):
		if _visual.get_requested_clip() == CharacterVisual.SPRINT:
			var error := _drawn_foot_error(_drawn_phase())
			if tick == max_ticks:
				deadline_error = error
			if settled_tick == 0 and not _is_fading() and error < SETTLED_FOOT_TOLERANCE:
				settled_tick = tick
		_visual.present(CharacterVisual.Motion.GROUND, running, true, 0.0, TICK)
	_expect(settled_tick > 0 and settled_tick <= max_ticks and deadline_error < SETTLED_FOOT_TOLERANCE,
		"%s to sprint: settled pose at tick %d (deadline %d), deadline foot error %.4f m"
		% [recovery, settled_tick, max_ticks, deadline_error])


## Distance between the drawn skeleton and a direct evaluation of the same clip.
func _drawn_foot_error(reference_phase: float = -1.0) -> float:
	_skeleton.force_update_all_bone_transforms()
	var clip := _visual.get_requested_clip()
	_reference_player.play(clip)
	var phase := _visual.get_animation_phase() if reference_phase < 0.0 else reference_phase
	_reference_player.seek(phase * _animation_player.get_animation(clip).length, true)
	_reference_skeleton.force_update_all_bone_transforms()
	var error := 0.0
	for bone in _foot_bones:
		error = maxf(error, _skeleton.get_bone_global_pose(bone).origin.distance_to(
			_reference_skeleton.get_bone_global_pose(bone).origin))
	return error


func _is_fading() -> bool:
	var mixer := _visual.get_node("AnimationTree") as AnimationTree
	return float(mixer.get("parameters/Selector/prev_xfading")) > 0.0


## Phase read from the drawn selector, so it reflects the pose rather than the command.
func _drawn_phase() -> float:
	var mixer := _visual.get_node("AnimationTree") as AnimationTree
	var clip := _visual.get_requested_clip()
	var length := _animation_player.get_animation(clip).length
	var position: float = float(mixer.get("parameters/Selector/current_position"))
	return fposmod(position, length) / length


func _settle_idle() -> void:
	while _visual.get_requested_clip() != CharacterVisual.IDLE:
		_visual.present(CharacterVisual.Motion.GROUND, Vector3.ZERO, false, 0.0, TICK)
		await physics_frame
	await _frames(30)


func _frames(count: int) -> void:
	for frame in range(count):
		await physics_frame


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		printerr("FAIL: ", label)


func _timeout() -> void:
	printerr("FAIL: Animation transition suite timed out")
	quit(1)
