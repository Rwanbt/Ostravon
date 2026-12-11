extends SceneTree

## Run with a render rate above the 60 Hz physics tick, for example:
## godot --headless --path . --fixed-fps 144 --script res://tests/frame_pacing_test.gd

const LAB_SCENE: String = "res://labs/movement_lab/movement_lab.tscn"
const STAIR_TOP := Transform3D(Basis.IDENTITY, Vector3(-4.0, 1.0, -23.45))
const OPEN_GROUND := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 20.0))
const SAMPLE_FRAMES: int = 144
# A 144 Hz frame at walk speed covers 3.1 cm; uninterpolated frames alternate
# between 0 and 7.5 cm. The spread must stay a small fraction of the mean.
const MAX_STEP_SPREAD: float = 0.25

var _failures: int = 0
var _checks: int = 0
var _player: FpsController
var _camera: FpsCameraEffects
var _probe: CameraProbe


## Samples the camera after every other node has processed the frame, which is
## what the renderer draws. SceneTree.process_frame fires before _process.
class CameraProbe extends Node:
	var camera: Camera3D
	var position := Vector3.ZERO
	var local_position := Vector3.ZERO
	var forward := Vector3.FORWARD
	var frame_done := false

	func _process(_delta: float) -> void:
		position = camera.global_position
		local_position = camera.position
		forward = -camera.global_basis.z
		frame_done = true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(func():
		push_error("Frame pacing test timed out.")
		quit(1))
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, "user://__frame_pacing_settings.json")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://__frame_pacing_settings.json"))
	change_scene_to_file(LAB_SCENE)
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	_camera = _player.first_person_camera as FpsCameraEffects
	_camera.head_bob_intensity = 0.0
	_camera.movement_tilt_degrees = 0.0
	_player.set_spawn_transform(OPEN_GROUND)
	_probe = CameraProbe.new()
	_probe.camera = _camera
	_probe.process_priority = 1000
	root.add_child(_probe)
	await _frames(30)

	_expect(physics_interpolation, "Physics interpolation is enabled for the project")
	await _check_walk_is_evenly_paced()
	await _check_stair_descent_never_bounces()
	await _check_look_has_no_render_latency()
	await _check_respawn_does_not_streak()
	await _check_shoulder_camera()

	print("Frame pacing: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_walk_is_evenly_paced() -> void:
	Input.action_press(&"move_forward")
	await _frames(90)
	var steps: Array[float] = []
	await _rendered_frame()
	var previous := _probe.position
	for frame in SAMPLE_FRAMES:
		await _rendered_frame()
		var current := _probe.position
		steps.append(Vector2(current.x - previous.x, current.z - previous.z).length())
		previous = current
	Input.action_release(&"move_forward")
	var mean := 0.0
	for step in steps:
		mean += step
	mean /= steps.size()
	var spread := 0.0
	for step in steps:
		spread = maxf(spread, absf(step - mean))
	var relative := spread / maxf(mean, 0.0001)
	_expect(mean > 0.02 and relative < MAX_STEP_SPREAD,
		"Camera advances evenly on every rendered frame (mean %.4f m, spread %.0f %%)" % [mean, relative * 100.0])
	await _frames(60)


func _check_stair_descent_never_bounces() -> void:
	# A step snap is absorbed by the stair smoothing; interpolating it as well
	# used to lift the camera back up for one tick on every tread.
	_camera.stair_camera_smoothing = 1.0
	_player.set_spawn_transform(STAIR_TOP)
	await _frames(40)
	Input.action_press(&"move_forward")
	await _rendered_frame()
	var start_y := _probe.position.y
	var previous := start_y
	var rises := 0
	var worst := 0.0
	for frame in SAMPLE_FRAMES:
		await _rendered_frame()
		var rise := _probe.position.y - previous
		if rise > 0.001:
			rises += 1
			worst = maxf(worst, rise)
		previous = _probe.position.y
	Input.action_release(&"move_forward")
	_expect(start_y - previous > 0.5, "The stair sample actually descends (%.2f m)" % (start_y - previous))
	_expect(rises == 0, "Descending stairs never lifts the camera (%d frames, worst %.3f m)" % [rises, worst])
	_player.set_spawn_transform(OPEN_GROUND)
	await _frames(30)


func _check_look_has_no_render_latency() -> void:
	await _rendered_frame()
	var before := _probe.forward
	_player.apply_look(deg_to_rad(30.0), 0.0)
	await _rendered_frame()
	var after := _probe.forward
	var turned := rad_to_deg(Vector2(before.x, before.z).angle_to(Vector2(after.x, after.z)))
	_expect(absf(absf(turned) - 30.0) < 0.5,
		"Mouse look reaches the camera on the next rendered frame (%.2f° of 30°)" % absf(turned))


func _check_respawn_does_not_streak() -> void:
	var far := Transform3D(Basis.IDENTITY, _player.global_position + Vector3(6.0, 0.0, 0.0))
	_player.set_spawn_transform(far)
	await _rendered_frame()
	var distance := _probe.position.distance_to(_player.first_person_camera.get_parent().global_position)
	_expect(distance < 0.3, "A teleport is not interpolated across the map (%.2f m)" % distance)


func _check_shoulder_camera() -> void:
	_player.set_spawn_transform(OPEN_GROUND)
	var presentation := _player.get_node("Presentation") as FpsPresentation
	var boom := _player.get_node("ViewPivot/ThirdPersonRig") as SpringArm3D
	var camera := boom.get_node("Camera") as Camera3D
	presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	_probe.camera = camera
	await _frames(60)
	_expect(_player.is_physics_interpolated_and_enabled()
		and not camera.is_physics_interpolated(), "Only the render-driven shoulder camera uses manual interpolation")
	await _check_walk_is_evenly_paced()
	_player.set_spawn_transform(OPEN_GROUND)
	var weapon := _player.get_node("GunplayWeapon") as GunplayWeapon
	weapon.select_weapon(GunplayWeapon.Slot.PISTOL)
	weapon.set_equipped(true)
	await _frames(90)
	weapon.aim_requested = true
	var zoom_steps := 0
	var stalled_steps := 0
	var previous_length := _probe.local_position.z
	for frame in 60:
		await _rendered_frame()
		var length := _probe.local_position.z
		if weapon.handling.aim_fraction > 0.2 and weapon.handling.aim_fraction < 0.8:
			zoom_steps += 1
			stalled_steps += int(previous_length - length < 0.0005)
		previous_length = length
	_expect(zoom_steps >= 5 and stalled_steps <= 1,
		"Shoulder ADS travel interpolates across rendered frames (%d steps, %d stalls)" % [zoom_steps, stalled_steps])
	weapon.aim_requested = false
	await _frames(60)
	await _check_look_has_no_render_latency()
	_player.set_spawn_transform(Transform3D(Basis.IDENTITY, _player.global_position + Vector3(6, 0, 0)))
	await _rendered_frame()
	var raw := boom.to_global(Vector3(0, 0, boom.get_hit_length()))
	_expect(_probe.position.distance_to(raw) < 0.03, "Shoulder teleport discards stale interpolation samples")
	presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	_probe.camera = _camera


func _rendered_frame() -> void:
	_probe.frame_done = false
	while not _probe.frame_done:
		await process_frame


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: %s" % label)
	else:
		_failures += 1
		print("FAIL: %s" % label)
	return condition
