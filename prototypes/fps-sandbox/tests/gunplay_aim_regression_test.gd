extends SceneTree
## Regression suite for the aim line (task-16, tests only).
##
## Covers the four reported regressions:
##   1. the reticle must mark the shot DIRECTION, so near geometry and camera
##      translation cannot make it wander or jump across a silhouette;
##   2. the shoulder swap must move the aim line with the camera: a target under
##      the screen centre is hit on both shoulders and after R -> L -> R;
##   3. tracer and projectile origins must sit on the drawn weapon's muzzle for
##      every slot, view and shoulder side;
##   4. cover between the eye and the logical muzzle on the weapon's side blocks
##      the shot, whatever the camera can see.
##
## Run: Godot --headless --path prototypes/fps-sandbox --fixed-fps 60 \
##        --script res://tests/gunplay_aim_regression_test.gd

const SETTINGS_PATH: String = "user://__gunplay_aim_regression_test.json"
const PREFERENCES_PATH: String = "user://__gunplay_aim_regression_preferences.json"
const SPAWN_POSITION := Vector3(-6.0, 0.05, 12.7)
const SPAWN_BASIS := Basis(Vector3.UP, -PI * 0.5)
## Contract tolerances (aim-fix task-15). Do not widen without the owner's word.
const RETICLE_DIRECTION_PX: float = 1.0
const RETICLE_SYMMETRY_PX: float = 2.0
const MUZZLE_TOLERANCE_M: float = 0.05
const EDGE_STEP_PX: float = 2.0
const FALLBACK_MAX_M: float = 1.0
## Centred-crosshair contract (task-17). The reticle is screen-fixed: a
## non-zero distance is a regression, not a tolerance.
const RETICLE_CENTRE_PX: float = 0.01
## Local third-person convergence (task-18): the firing axis targets the point
## the active shoulder camera sees at screen centre, so preview and impact land
## on the fixed crosshair. Measured 0.00 px; 1.0 px is the near-exact bound.
const SHOT_ON_CROSSHAIR_PX: float = 1.0


class Target extends Node3D:
	var health := 100.0

	func receive_hit(damage: float) -> Dictionary:
		health -= damage
		return {"damage": damage, "health": health, "killed": health <= 0.0,
			"target": get_instance_id()}


var _player: FpsController
var _weapon: GunplayWeapon
var _presentation: FpsPresentation
var _reticle: GunplaySpreadReticle
var _visual: GunplayWeaponVisual
var _shots: Array[Dictionary] = []
var _reference_muzzle := Vector3.INF
var _reference_visible := false
var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(180.0).timeout.connect(func(): quit(1))
	ProjectSettings.set_setting(MovementSettingsStore.PATH_SETTING, SETTINGS_PATH)
	if change_scene_to_file("res://labs/arena_lab/arena_lab.tscn") != OK:
		quit(1)
		return
	await scene_changed
	_player = current_scene.get_node("Player") as FpsController
	_weapon = _player.get_node("GunplayWeapon") as GunplayWeapon
	_presentation = _player.get_node("Presentation") as FpsPresentation
	_visual = _weapon.get_node("Visual") as GunplayWeaponVisual
	_reticle = current_scene.get_node("FpsDebugHud/SpreadReticle") as GunplaySpreadReticle
	_weapon.fired.connect(_on_shot)
	_weapon.spread_random.seed = 731
	# Deterministic shots: no cone, no aim or camera kick, no residual handling.
	for slot: GunplayWeapon.Slot in [GunplayWeapon.Slot.PISTOL, GunplayWeapon.Slot.SMG,
			GunplayWeapon.Slot.SNIPER]:
		var config := _weapon.config_for(slot)
		config.spread_base = 0.0
		config.spread_per_shot = 0.0
		config.aim_recoil_scale = 0.0
		config.recoil_camera = 0.0
		config.recoil_vertical = 0.0
		config.recoil_horizontal = 0.0
	var local := _player.get_node("LocalInput") as LocalFpsInput
	local.set_suspended(true)
	(_weapon.get_node("Input") as Node).set_physics_process(false)
	await _check_reticle_near_geometry()
	await _check_centered_reticle()
	await _check_shoulder_aim()
	await _check_muzzle_origins()
	await _check_near_cover()
	await _check_block_indicator()
	print("Gunplay aim regression: %d passed, %d failed." % [_checks - _failed, _failed])
	quit(0 if _failed == 0 else 1)


# ------------------------------------------------------------------- helpers

func _on_shot(result: Dictionary) -> void:
	_shots.append(result)
	_reference_muzzle = _rendered_muzzle()
	_reference_visible = _reference_muzzle.is_finite()


## The Muzzle marker of the mount that is actually drawn, or INF when the
## weapon has no visible presentation (scope overlay, holstered, observer).
func _rendered_muzzle() -> Vector3:
	var third := _presentation.get_camera_view() == FpsPresentation.CameraView.THIRD_PERSON
	var mount: Node3D = _visual.get("_third") if third else _visual.get("_first")
	if not is_instance_valid(mount) or not mount.visible:
		return Vector3.INF
	var marker := mount.get_node_or_null("Muzzle") as Marker3D
	return marker.global_position if marker != null else Vector3.INF


func _spawn() -> void:
	# Respawn zeroes residual velocity so both sides are measured from the same
	# point; the caller re-applies its aim request because respawn cancels it.
	_player.set_spawn_transform(Transform3D(SPAWN_BASIS, SPAWN_POSITION))
	await _frames(24)


func _arm(slot: GunplayWeapon.Slot, view: FpsPresentation.CameraView, aiming: bool,
		side: FpsPresentation.Shoulder) -> void:
	_presentation.set_camera_view(view)
	_presentation.set_shoulder(side)
	_weapon.select_weapon(slot)
	_weapon.aim_requested = aiming
	_weapon.restock()
	_weapon.handling.reset()
	_weapon.aim_recoil = Vector2.ZERO
	_weapon.cooldown = 0.0
	await _frames(55)


func _fire() -> Dictionary:
	_shots.clear()
	_reference_muzzle = Vector3.INF
	_weapon.set_trigger(true)
	_weapon.set_trigger(false)
	await _frames(3)
	return _shots.back() if not _shots.is_empty() else {}


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _center() -> Vector2:
	return _player.get_viewport().get_visible_rect().get_center()


## The pixel the shot direction occupies, computed here independently of the
## reticle: a point on the direction ray from the camera projects translation
## free, so camera bob/interpolation cannot move it.
func _direction_screen(camera: Camera3D) -> Vector2:
	var direction: Vector3 = _weapon.aim_ray_direction() if _weapon.has_method("aim_ray_direction") \
		else _weapon.aim_direction()
	return camera.unproject_position(camera.global_position + direction * 10.0)


func _target(at: Vector3, size := Vector3(0.7, 1.2, 0.35)) -> Target:
	var actor := Target.new()
	var area := GunplayHitbox.new()
	area.zone = &"torso"
	area.receiver = actor
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	area.add_child(collision)
	actor.add_child(area)
	current_scene.add_child(actor)
	actor.position = at
	return actor


## A wall whose thin axis follows `forward`; `at` is its centre.
func _wall(at: Vector3, forward: Vector3, size: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	wall.add_child(collision)
	current_scene.add_child(wall)
	wall.global_transform = Transform3D(Basis.looking_at(-forward), at)
	return wall


func _segment_hits(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [_player.get_rid()])
	return not _player.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _max_step(samples: Array[Vector2]) -> float:
	var step := 0.0
	for index in range(1, samples.size()):
		step = maxf(step, samples[index].distance_to(samples[index - 1]))
	return step


func _span_x(samples: Array[Vector2]) -> float:
	var low := INF
	var high := -INF
	for sample in samples:
		low = minf(low, sample.x)
		high = maxf(high, sample.x)
	return high - low


# -------------------------------------------------- 1) reticle near geometry

func _check_reticle_near_geometry() -> void:
	await _arm(GunplayWeapon.Slot.PISTOL, FpsPresentation.CameraView.FIRST_PERSON, false,
		FpsPresentation.Shoulder.RIGHT)
	await _spawn()
	# Settled sanity: the direction projection and the world impact coincide
	# when the camera does not move, so the existing suites stay valid.
	await _frames(2)
	await process_frame
	var camera := _player.first_person_camera
	var impact := _weapon.preview_impact()
	_expect(_reticle.aim_screen.distance_to(camera.unproject_position(impact)) <= RETICLE_DIRECTION_PX,
		"A settled reticle still marks the projected impact point")
	var open_span := 0.0
	var open_step := 0.0
	for distance: float in [0.0, 0.7, 8.0]:
		await _spawn()
		camera = _player.first_person_camera
		var wall: StaticBody3D = null
		if distance > 0.0:
			wall = _wall(camera.global_position + -camera.global_basis.z * distance,
				-camera.global_basis.z, Vector3(20.0, 4.0, 0.12))
		await _frames(12)
		var samples: Array[Vector2] = []
		var max_gap := 0.0
		_player.set_move_intent(Vector2.RIGHT, false, false)
		for index in 72:
			await physics_frame
			if index < 12:
				continue
			samples.append(_reticle.aim_screen)
			max_gap = maxf(max_gap, _reticle.aim_screen.distance_to(_direction_screen(camera)))
		_player.set_move_intent(Vector2.ZERO, false, false)
		var span := _span_x(samples)
		var step := _max_step(samples)
		if distance == 0.0:
			open_span = span
			open_step = step
			_expect(step <= 2.0, "Open-range reticle is steady while strafing (step %.2f px)" % step)
		else:
			# Contract: near geometry may not swing the crosshair more than the
			# open range does. The swing, not the absolute pixel, is the symptom.
			_expect(span <= open_span + 1.0 and step <= open_step + 1.0,
				"Reticle stays steady %.1f m from geometry (span %.2f px, step %.2f px)"
				% [distance, span, step])
		_expect(max_gap <= RETICLE_DIRECTION_PX,
			"Reticle marks the shot direction %.1f m from geometry (%.2f px)" % [
				distance, max_gap])
		if wall != null:
			wall.queue_free()
		await _frames(6)
	# A close target instead of a wall: same near-geometry amplification.
	await _spawn()
	camera = _player.first_person_camera
	var near := _target(camera.project_position(_center(), 1.5))
	await _frames(12)
	var near_samples: Array[Vector2] = []
	var near_gap := 0.0
	_player.set_move_intent(Vector2.RIGHT, false, false)
	for index in 40:
		await physics_frame
		if index < 10:
			continue
		near_samples.append(_reticle.aim_screen)
		near_gap = maxf(near_gap, _reticle.aim_screen.distance_to(_direction_screen(camera)))
	_player.set_move_intent(Vector2.ZERO, false, false)
	_expect(_span_x(near_samples) <= open_span + 1.0 and near_gap <= RETICLE_DIRECTION_PX,
		"Reticle stays steady while strafing past a 1.5 m target (span %.2f px, gap %.2f px)" % [
			_span_x(near_samples), near_gap])
	near.queue_free()
	await _frames(6)
	# Silhouette: the ray switches between a 1.2 m wall and the background while
	# the camera translates. The reticle must not step across the depth jump.
	await _spawn()
	camera = _player.first_person_camera
	var forward := -camera.global_basis.z
	var right := _player.global_basis.x
	var edge := _wall(camera.global_position + forward * 1.2 - right * 4.5, forward,
		Vector3(11.0, 4.0, 0.12))
	await _frames(12)
	var edge_samples: Array[Vector2] = []
	var distance_change := 0.0
	var previous_distance := camera.global_position.distance_to(_weapon.preview_impact())
	_player.set_move_intent(Vector2.RIGHT, false, false)
	for index in 72:
		await physics_frame
		if index < 8:
			continue
		edge_samples.append(_reticle.aim_screen)
		var current_distance := camera.global_position.distance_to(_weapon.preview_impact())
		distance_change = maxf(distance_change, absf(current_distance - previous_distance))
		previous_distance = current_distance
	_player.set_move_intent(Vector2.ZERO, false, false)
	_expect(distance_change > 5.0 and _max_step(edge_samples) <= EDGE_STEP_PX,
		"Crossing a silhouette depth jump of %.1f m does not step the reticle (max %.2f px)"
		% [distance_change, _max_step(edge_samples)])
	edge.queue_free()
	await _frames(6)


# -------------------------------------------------- 2) centred crosshair

func _check_centered_reticle() -> void:
	var centre := _center()
	await _arm(GunplayWeapon.Slot.PISTOL, FpsPresentation.CameraView.FIRST_PERSON, false,
		FpsPresentation.Shoulder.RIGHT)
	await _spawn()
	await _frames(4)
	_expect(_reticle.aim_screen.distance_to(centre) <= RETICLE_CENTRE_PX,
		"First-person hip reticle is exactly at the screen centre (%.2f px)"
		% _reticle.aim_screen.distance_to(centre))
	# An abrupt flick is the reported symptom: the old direction projection was
	# sampled on the physics tick and trailed the camera. A screen-fixed reticle
	# may not move by a single pixel while the view turns.
	var yaw_before := _player.global_rotation.y
	var samples: Array[Vector2] = []
	for index in 12:
		_player.apply_look(deg_to_rad(9.0), deg_to_rad(-4.0 if index % 2 == 0 else 4.0))
		await physics_frame
		await process_frame
		samples.append(_reticle.aim_screen)
	var yaw := absf(wrapf(_player.global_rotation.y - yaw_before, -PI, PI))
	var steady := samples.all(func(sample: Vector2) -> bool:
		return sample.distance_to(centre) <= RETICLE_CENTRE_PX)
	_expect(yaw > deg_to_rad(60.0),
		"The flick really turned the view (%.0f deg yaw)" % rad_to_deg(yaw))
	_expect(steady, "The reticle stays exactly centred through an abrupt flick")
	_weapon.aim_requested = true
	await _frames(30)
	_expect(_reticle.aim_screen.distance_to(centre) <= RETICLE_CENTRE_PX,
		"First-person ADS reticle is exactly at the screen centre")
	_weapon.aim_requested = false
	await _frames(10)
	# Third person: an obstacle under the aim ray used to drag the reticle onto
	# its projected impact. The crosshair must ignore it; only true near cover
	# may raise the separate marker (checked below).
	_presentation.set_camera_view(FpsPresentation.CameraView.THIRD_PERSON)
	await _frames(40)
	_expect(_reticle.aim_screen.distance_to(centre) <= RETICLE_CENTRE_PX,
		"Third-person hip reticle is exactly at the screen centre")
	var camera := root.get_camera_3d()
	var forward := -camera.global_basis.z
	var obstacle := _wall(camera.global_position + forward * 8.0, forward,
		Vector3(6.0, 4.0, 0.12))
	await _frames(6)
	var on_obstacle := not camera.is_position_behind(_weapon.preview_impact())
	_expect(on_obstacle, "The distant obstacle really catches the aim ray")
	_expect(_reticle.aim_screen.distance_to(centre) <= RETICLE_CENTRE_PX,
		"Third-person reticle does not follow the impact on a distant obstacle")
	_expect(not _reticle.blocked,
		"A distant obstacle under the aim ray is not near cover")
	obstacle.queue_free()
	await _frames(10)
	_weapon.aim_requested = true
	await _frames(30)
	_expect(_reticle.aim_screen.distance_to(centre) <= RETICLE_CENTRE_PX,
		"Third-person ADS reticle is exactly at the screen centre")
	_weapon.aim_requested = false
	await _frames(10)
	_presentation.set_camera_view(FpsPresentation.CameraView.FIRST_PERSON)
	await _frames(10)


# ------------------------------------------------------- 3) shoulder aim

func _check_shoulder_aim() -> void:
	var measured := {}
	for view: FpsPresentation.CameraView in [FpsPresentation.CameraView.FIRST_PERSON,
			FpsPresentation.CameraView.THIRD_PERSON]:
		for aiming: bool in [false, true]:
			var third := view == FpsPresentation.CameraView.THIRD_PERSON
			var label := "%s %s" % ["TP" if third else "FP", "ADS" if aiming else "hip"]
			var offsets := {}
			for side: FpsPresentation.Shoulder in [FpsPresentation.Shoulder.RIGHT,
					FpsPresentation.Shoulder.LEFT]:
				offsets[side] = await _shoulder_shot(GunplayWeapon.Slot.PISTOL, view, aiming,
					side, label)
			# Mirror symmetry: the left shoulder must mirror the right one.
			_expect(absf(offsets[FpsPresentation.Shoulder.RIGHT]
				+ offsets[FpsPresentation.Shoulder.LEFT]) <= RETICLE_SYMMETRY_PX,
				"%s impact mirrors across the two shoulders (R %+.1f px, L %+.1f px)"
				% [label, offsets[FpsPresentation.Shoulder.RIGHT],
					offsets[FpsPresentation.Shoulder.LEFT]])
			measured[label] = offsets
	# Both swaps: R -> L -> R must return to the same right-shoulder aim line.
	var tp_ads: Dictionary = measured["TP ADS"]
	await _shoulder_shot(GunplayWeapon.Slot.PISTOL, FpsPresentation.CameraView.THIRD_PERSON,
		true, FpsPresentation.Shoulder.LEFT, "TP ADS")
	var again := await _shoulder_shot(GunplayWeapon.Slot.PISTOL,
		FpsPresentation.CameraView.THIRD_PERSON, true,
		FpsPresentation.Shoulder.RIGHT, "TP ADS")
	var first: float = tp_ads[FpsPresentation.Shoulder.RIGHT]
	_expect(absf(again - first) <= RETICLE_SYMMETRY_PX,
		"Second shoulder swap restores the right-shoulder aim (%+.1f vs %+.1f px)" % [again, first])
	_weapon.aim_requested = false
	await _frames(10)


## Fires at a target on the current screen centre and returns the impact x
## offset; asserts the shot lands on that target and the crosshair stayed put.
func _shoulder_shot(slot: GunplayWeapon.Slot, view: FpsPresentation.CameraView,
		aiming: bool, side: FpsPresentation.Shoulder, label: String) -> float:
	await _arm(slot, view, aiming, side)
	# A fresh spawn zeroes residual velocity: the mirror comparison needs both
	# sides measured from the same point, or the scene geometry makes it drift.
	await _spawn()
	_weapon.aim_requested = aiming
	await _frames(40)
	var camera := root.get_camera_3d()
	# Large enough that the shoulder aim cast and the shot both land on it, so
	# the target itself never decides which side picks a different surface.
	var target := _target(camera.project_position(_center(), 7.0), Vector3(2.4, 3.0, 0.35))
	await _frames(6)
	await process_frame
	var before := target.health
	var preview := _weapon.preview_impact()
	var shot := await _fire()
	var impact: Vector3 = shot.get("position", preview)
	var side_label := "right" if side == FpsPresentation.Shoulder.RIGHT else "left"
	var third := view == FpsPresentation.CameraView.THIRD_PERSON
	var centre := _center()
	var impact_screen := camera.unproject_position(impact)
	_expect(target.health < before and shot.get("zone", &"") == &"torso",
		"%s %s shoulder hits the target under the screen centre (%.1f damage, zone %s)" % [
			label, side_label, float(shot.get("damage", 0.0)), shot.get("zone", "-")])
	_expect(_reticle.aim_screen.distance_to(centre) <= RETICLE_CENTRE_PX,
		"%s %s reticle is exactly centred (%.2f px)" % [
			label, side_label, _reticle.aim_screen.distance_to(centre)])
	# The crosshair is fixed and the local firing axis converges on it: the
	# preview and the real impact must both land under the crosshair.
	var preview_parallax := camera.unproject_position(preview).distance_to(centre)
	var impact_parallax := impact_screen.distance_to(centre)
	_expect(preview_parallax <= SHOT_ON_CROSSHAIR_PX,
		"%s %s preview converges on the fixed crosshair (%.2f px)" % [
			label, side_label, preview_parallax])
	_expect(impact_parallax <= SHOT_ON_CROSSHAIR_PX,
		"%s %s shot lands on the fixed crosshair (%.2f px)" % [
			label, side_label, impact_parallax])
	target.queue_free()
	await _frames(4)
	return impact_screen.x - centre.x


# ------------------------------------------------------ 3) muzzle origins

func _check_muzzle_origins() -> void:
	for slot: GunplayWeapon.Slot in [GunplayWeapon.Slot.PISTOL, GunplayWeapon.Slot.SMG,
			GunplayWeapon.Slot.SNIPER]:
		for view: FpsPresentation.CameraView in [FpsPresentation.CameraView.FIRST_PERSON,
				FpsPresentation.CameraView.THIRD_PERSON]:
			for side: FpsPresentation.Shoulder in [FpsPresentation.Shoulder.RIGHT,
					FpsPresentation.Shoulder.LEFT]:
				for aiming: bool in [false, true]:
					await _arm(slot, view, aiming, side)
					await _frames(20)
					var third := view == FpsPresentation.CameraView.THIRD_PERSON
					var label := "%s %s %s" % [
						_weapon.config.display_name, "TP" if third else "FP",
						"R" if side == FpsPresentation.Shoulder.RIGHT else "L"]
					label += " ADS" if aiming else " hip"
					var shot := await _fire()
					var tracer: Vector3 = shot.get("tracer_origin", Vector3.INF)
					if _reference_visible:
						_expect(tracer.is_finite()
							and tracer.distance_to(_reference_muzzle) <= MUZZLE_TOLERANCE_M,
							"%s tracer starts on the drawn muzzle (%.3f m)" % [
								label, tracer.distance_to(_reference_muzzle)])
					else:
						# No visible mount (scope overlay): the logical muzzle is
						# the documented fallback, never a missing origin.
						_expect(tracer.is_finite() and not tracer.is_zero_approx()
							and tracer.distance_to(_player.first_person_camera.global_position) <= FALLBACK_MAX_M,
							"%s keeps a finite fallback tracer origin without a drawn mount" % label)
	await _check_projectile_origin()
	_weapon.aim_requested = false


func _check_projectile_origin() -> void:
	var manager := LabProjectileManager.new()
	manager.name = "AimRegressionProjectiles"
	current_scene.add_child(manager)
	_weapon.attach_lab_projectiles(manager)
	manager.enabled = true
	for view: FpsPresentation.CameraView in [FpsPresentation.CameraView.FIRST_PERSON,
			FpsPresentation.CameraView.THIRD_PERSON]:
		await _arm(GunplayWeapon.Slot.PISTOL, view, false, FpsPresentation.Shoulder.RIGHT)
		_player.apply_look(0.0, 0.45)
		await _frames(8)
		manager.clear()
		_shots.clear()
		_reference_muzzle = Vector3.INF
		_weapon.set_trigger(true)
		_weapon.set_trigger(false)
		await _frames(2)
		var origin := Vector3.INF
		if not _shots.is_empty():
			# The launch result publishes the projectile spawn point; the state
			# history starts from it too when the round is still in flight.
			origin = _shots.back().get("position", Vector3.INF)
		if not manager.active.is_empty() and manager.active[0].history.size() > 0:
			origin = manager.active[0].history[0]
		var label := "%s projectile" % ("TP" if view == FpsPresentation.CameraView.THIRD_PERSON else "FP")
		_expect(origin.is_finite() and _reference_muzzle.is_finite()
			and origin.distance_to(_reference_muzzle) <= MUZZLE_TOLERANCE_M,
			"%s starts on the drawn muzzle (%.3f m)" % [label, origin.distance_to(_reference_muzzle)])
		_player.apply_look(0.0, -0.45)
		await _frames(6)
	manager.enabled = false
	manager.clear()


# ------------------------------------------------------ 4) near-cover obstruction

func _check_near_cover() -> void:
	# Left shoulder: cover on the player's left sits between the eye and the
	# mirrored logical muzzle, while the camera still sees the target ahead.
	var shot := await _cover_shot(FpsPresentation.Shoulder.LEFT)
	_expect(shot.get("blocked", false) and float(shot.get("damage", 0.0)) == 0.0,
		"Left-shoulder cover between the eye and the muzzle blocks the shot")
	_expect(_reticle.hit_alpha == 0.0, "A blocked shot does not display a hit marker")
	# Right shoulder is the guard: the authored side, unchanged behaviour.
	shot = await _cover_shot(FpsPresentation.Shoulder.RIGHT)
	_expect(shot.get("blocked", false) and float(shot.get("damage", 0.0)) == 0.0,
		"Right-shoulder cover between the eye and the muzzle blocks the shot")


func _cover_shot(side: FpsPresentation.Shoulder) -> Dictionary:
	await _arm(GunplayWeapon.Slot.PISTOL, FpsPresentation.CameraView.FIRST_PERSON, false, side)
	await _spawn()
	var camera := _player.first_person_camera
	var forward := -camera.global_basis.z
	var right := _player.global_basis.x
	var lateral := -1.0 if side == FpsPresentation.Shoulder.LEFT else 1.0
	var target := _target(camera.project_position(_center(), 7.0))
	# 0.40 m ahead, on the weapon's side, clear of the camera centre line.
	var wall := _wall(camera.global_position + forward * 0.40 + right * lateral * 0.315,
		forward, Vector3(0.47, 2.4, 0.12))
	await _frames(8)
	var eye := camera.global_position
	var logical: Vector3 = _weapon._muzzle(_weapon._shot_geometry())
	var blocked_expected := _segment_hits(eye, logical)
	_expect(blocked_expected, "The cover really crosses the eye-to-muzzle segment")
	_expect(not _segment_hits(eye, target.global_position),
		"The cover leaves the camera view of the target clear")
	var shot := await _fire()
	target.queue_free()
	wall.queue_free()
	await _frames(4)
	return shot


# ------------------------------------------------- 5) blocked-shot indication

func _check_block_indicator() -> void:
	var preferences := root.get_node_or_null("Preferences") as PlayerPreferences
	if not _expect(preferences != null, "Preferences autoload is available for the toggle"):
		return
	var previous_path := preferences.path
	preferences.path = PREFERENCES_PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(preferences.path))
	await _arm(GunplayWeapon.Slot.PISTOL, FpsPresentation.CameraView.FIRST_PERSON, false,
		FpsPresentation.Shoulder.RIGHT)
	await _spawn()
	var camera := _player.first_person_camera
	var forward := -camera.global_basis.z
	var right := _player.global_basis.x
	# Near cover on the weapon's side: the eye sees the target, the shot does not.
	var wall := _wall(camera.global_position + forward * 0.40 + right * 0.315,
		forward, Vector3(0.47, 2.4, 0.12))
	await _frames(12)
	var eye := camera.global_position
	var logical: Vector3 = _weapon._muzzle(_weapon._shot_geometry())
	_expect(_segment_hits(eye, logical), "The cover really crosses the eye-to-muzzle segment")
	_expect(_reticle.blocked, "True near cover raises the blocked state")
	_expect(_reticle.blocked_alpha > 0.5, "The blocked marker becomes visible (%.2f)"
		% _reticle.blocked_alpha)
	_expect(_reticle.aim_screen.distance_to(_center()) <= RETICLE_CENTRE_PX,
		"The blocked marker never moves the reticle")
	# The indication is a player preference: off hides it, on restores it, and
	# the value survives a restart through PlayerPreferences.
	preferences.set_value(&"view", &"cover_indicator", false)
	await _frames(20)
	_expect(_reticle.blocked_alpha < 0.01, "Disabling the setting hides the blocked marker")
	_expect(_reticle.aim_screen.distance_to(_center()) <= RETICLE_CENTRE_PX,
		"The centred reticle stays visible with the marker disabled")
	ProjectSettings.set_setting(PlayerPreferences.PATH_SETTING, preferences.path)
	var reloaded := PlayerPreferences.new()
	root.add_child(reloaded)
	_expect(reloaded.get_value(&"view", &"cover_indicator") == false,
		"The blocked-marker setting survives a restart")
	reloaded.queue_free()
	ProjectSettings.set_setting(PlayerPreferences.PATH_SETTING, "")
	preferences.set_value(&"view", &"cover_indicator", true)
	await _frames(12)
	_expect(_reticle.blocked_alpha > 0.5, "Re-enabling the setting restores the marker (%.2f)"
		% _reticle.blocked_alpha)
	# Hysteresis: a single clear frame must not flicker the marker off and on.
	wall.queue_free()
	await _frames(4)
	_expect(_reticle.blocked, "The marker holds through the first frames after the cover clears")
	await _frames(24)
	_expect(not _reticle.blocked, "The blocked state clears after the release hold")
	_expect(_reticle.blocked_alpha < 0.01, "The marker fades out after the release hold (%.3f)"
		% _reticle.blocked_alpha)
	preferences.path = previous_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFERENCES_PATH))


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failed += 1
		printerr("FAIL: ", label)
	return condition
