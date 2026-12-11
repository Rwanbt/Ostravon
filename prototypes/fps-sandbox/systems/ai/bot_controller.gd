class_name BotController
extends Node

enum Tactic { PATROL, SEARCH, ATTACK, FLANK, COVER, RELOAD, RETREAT, PEEK, HIGH_GROUND }
enum Role { PRESSURE, FLANK, SUPPORT }

const PERCEPTION_INTERVAL := 0.10
const DECISION_INTERVAL := 0.16

var body: FpsController
var weapon: GunplayWeapon
var combat: ArenaDuelState
var target: ArenaDuelState
var navigation: BotNavigation
var profile: BotDifficulty
var perception := BotPerception.new()
var opponent := BotOpponentModel.new()
var squad_order := SquadEngagement.Order.FREE
var last_shot_age := INF
var relay_engagements := 0
var predicted_searches := 0
var _search_initialized := false
var _search_prediction_used := false
var _search_anchor := Vector3.ZERO
var random := RandomNumberGenerator.new()
var allies: Array[BotController] = []
var tactic := Tactic.PATROL
var role := Role.PRESSURE
var flank_side := 1
var advanced_mobility := true
var fire_enabled := true
var audio_perception := true
var _perception_timer := 0.0
var _decision_timer := 0.0
var _reaction_remaining := 0.0
var _noise_timer := 0.0
var _noise := Vector2.ZERO
var _noise_target := Vector2.ZERO
var _route := PackedVector3Array()
var _destination := Vector3.ZERO
var _has_destination := false
var _strafe_direction := 1.0
var _strafe_timer := 0.0
var _fire_timer := 0.0
var _last_position := Vector3.ZERO
var _stuck_seconds := 0.0
var _mobility_cooldown := 0.0
var _slide_hold := 0.0
var _sounds: Array[Vector4] = []
var _tactic_age := 0.0
var _tactic_lock := 0.0
var _maneuver_cooldown := 0.0
var _search_wait := 0.0
var _target_life := -1
var _burst_shots := 0
var _last_shots := 0
var _burst_pause := 0.0
var _desired_movement := Vector3.ZERO
var _steering_timer := 0.0
var _safe_movement := Vector3.ZERO
var _scan_direction := 1.0
var _empty_arsenal := false
var _retreated := false
var repaths := 0
var blocked_events := 0
var tactic_changes := 0
var distance_traveled := 0.0
var observed_seconds := 0.0
var state_seconds: Dictionary = {}
var last_reaction_seconds := -1.0
var _first_seen_elapsed := -1.0
var _life_elapsed := 0.0
var traversal := BotTraversal.new()
var evasion := BotEvasion.new()
var mobility_successes := 0
var mobility_failures := 0
var lifts_completed := 0
var vaults_completed := 0
var mantles_completed := 0
var drops_completed := 0
var slides_started := 0
var rolls_started := 0
var _previous_posture := FpsController.Posture.UPRIGHT
var _traversal_cooldown := 0.0
const STYLE_LABELS := ["Polyvalent", "Mobile", "Prudent"]
var _style := 0
var _style_bias := 0.0
var _elevation_cooldown := 0.0




func setup(actor: FpsController, actor_weapon: GunplayWeapon, state: ArenaDuelState,
		player_state: ArenaDuelState, routes: BotNavigation, level: int, seed_value: int) -> void:
	body = actor
	weapon = actor_weapon
	combat = state
	target = player_state
	navigation = routes
	traversal.build(body.get_parent() as Node3D)
	profile = BotDifficulty.from_level(level)
	random.seed = seed_value
	evasion.seed(seed_value ^ 0x4ab9)
	_style = posmod(combat.peer_id - 2, 3)
	_style_bias = [0.0, 0.12, -0.12][_style]
	process_physics_priority = -8
	_perception_timer = random.randf_range(0.0, PERCEPTION_INTERVAL)
	_decision_timer = random.randf_range(0.0, DECISION_INTERVAL)
	combat.revived.connect(func(_state: ArenaDuelState): reset_life())
	reset_life()


func reset_life() -> void:
	perception.reset()
	opponent.reset()
	squad_order = SquadEngagement.Order.FREE
	last_shot_age = INF
	_search_initialized = false
	_search_prediction_used = false
	traversal.clear()
	evasion.reset(combat)
	_traversal_cooldown = 0.0
	_elevation_cooldown = 0.0
	_previous_posture = FpsController.Posture.UPRIGHT
	_has_destination = false
	_route.clear()
	_sounds.clear()
	_reaction_remaining = profile.reaction.y
	_stuck_seconds = 0.0
	_slide_hold = 0.0
	_mobility_cooldown = 0.0
	_last_position = body.global_position
	_target_life = target.life
	_tactic_age = 0.0
	_tactic_lock = 0.0
	_maneuver_cooldown = 0.0
	_search_wait = 0.0
	_retreated = false
	_empty_arsenal = false
	_burst_shots = 0
	_last_shots = weapon.shots
	_burst_pause = 0.0
	_fire_timer = 0.0
	_noise = Vector2.ZERO
	_noise_target = Vector2.ZERO
	_noise_timer = 0.0
	_strafe_timer = 0.0
	_desired_movement = Vector3.ZERO
	_safe_movement = Vector3.ZERO
	_steering_timer = 0.0
	_life_elapsed = 0.0
	_first_seen_elapsed = -1.0
	tactic = Tactic.PATROL
	weapon.cancel_input()


func hear(origin: Vector3, range_m: float) -> void:
	if audio_perception and combat.health > 0.0:
		if _sounds.size() >= 16:
			_sounds.pop_front()
		_sounds.append(Vector4(origin.x, origin.y, origin.z, range_m))


func _physics_process(delta: float) -> void:
	if combat.health <= 0.0:
		return
	# A respawn is not a teleport that the opponents can track.
	if _target_life != target.life:
		_target_life = target.life
		perception.reset()
		opponent.reset()
		squad_order = SquadEngagement.Order.FREE
		last_shot_age = INF
		_search_initialized = false
		_search_prediction_used = false
		if traversal.phase == BotTraversal.Phase.APPROACH:
			traversal.clear()
		elif traversal.active():
			traversal.destination = traversal.landing
		_sounds.clear()
		_has_destination = false
		_reaction_remaining = profile.reaction.y
		_tactic_lock = 0.0
		_first_seen_elapsed = -1.0
		weapon.cancel_input()
		_change_tactic(Tactic.PATROL)
	_life_elapsed += delta
	last_shot_age += delta
	opponent.advance(delta)
	_traversal_cooldown = maxf(0.0, _traversal_cooldown - delta)
	_elevation_cooldown = maxf(0.0, _elevation_cooldown - delta)
	var posture := body.get_posture()
	if posture != _previous_posture:
		if posture == FpsController.Posture.SLIDING:
			slides_started += 1
		elif posture == FpsController.Posture.ROLL:
			rolls_started += 1
	_previous_posture = posture
	_tactic_age += delta
	_tactic_lock = maxf(0.0, _tactic_lock - delta)
	_maneuver_cooldown = maxf(0.0, _maneuver_cooldown - delta)
	state_seconds[tactic] = float(state_seconds.get(tactic, 0.0)) + delta
	distance_traveled += body.global_position.distance_to(_last_position)
	perception.advance(delta, profile.memory)
	_sample_perception(delta)
	if perception.visible:
		observed_seconds += delta
	_reaction_remaining = maxf(0.0, _reaction_remaining - delta)
	_decision_timer -= delta
	if _decision_timer <= 0.0:
		_decision_timer = DECISION_INTERVAL
		if traversal.active() and traversal.phase == BotTraversal.Phase.APPROACH and perception.visible:
			if perception.position.distance_to(body.global_position) < 5.0:
				traversal.clear()
				_has_destination = false
				_traversal_cooldown = 5.0
		if not traversal.active():
			_decide()
	_move_and_aim(delta)
	_last_position = body.global_position
	_fire(delta)


func _sample_perception(delta: float) -> void:
	_perception_timer -= delta
	if _perception_timer > 0.0:
		return
	_perception_timer = PERCEPTION_INTERVAL
	var was_visible := perception.visible
	perception.sample(body, target.get_body(), profile, target.health > 0.0)
	opponent.observe(perception, body.global_position, PERCEPTION_INTERVAL)
	if perception.visible and not was_visible:
		_reaction_remaining = random.randf_range(profile.reaction.x, profile.reaction.y)
		_first_seen_elapsed = _life_elapsed
		_tactic_lock = minf(_tactic_lock, 0.15)
	for sound: Vector4 in _sounds:
		perception.hear(body, Vector3(sound.x, sound.y, sound.z), sound.w, profile, random)
	_sounds.clear()


func _decide() -> void:
	var low_ammo := weapon.ammo.loaded == 0 or (profile.level >= 2
		and weapon.ammo.loaded < weapon.config.capacity() * 0.24 and not perception.visible)
	_empty_arsenal = weapon.ammo.loaded == 0 and weapon.ammo.reserve == 0
	if weapon.reload_remaining > 0.0 or (low_ammo and weapon.ammo.reserve > 0):
		_change_tactic(Tactic.RELOAD)
		weapon.request_reload()
		if perception.known and profile.level >= 1 and _tactic_age < 0.4:
			_seek_tactical(true)
		return
	if tactic == Tactic.RELOAD:
		_tactic_lock = 0.0
	if not perception.known or target.health <= 0.0:
		_change_tactic(Tactic.PATROL)
		if not _has_destination:
			_set_destination(navigation.patrol(random))
		return
	if _empty_arsenal:
		_change_tactic(Tactic.RETREAT)
		if not _has_destination and _tactic_age < 0.4:
			_seek_tactical(true)
		return
	if squad_order == SquadEngagement.Order.RELAY and profile.coordination > 0.0 and perception.visible \
			and tactic != Tactic.RETREAT and combat.health > combat.maximum_health * 0.3:
		if tactic != Tactic.ATTACK:
			relay_engagements += 1
		_change_tactic(Tactic.ATTACK)
		return
	# Commit to a maneuver long enough to finish it, rather than rerolling
	# tactical choices every decision tick.
	if tactic == Tactic.RETREAT and _tactic_age < 3.2 and _has_destination:
		return
	if tactic in [Tactic.FLANK, Tactic.PEEK, Tactic.HIGH_GROUND] and _tactic_age < 6.0 and _has_destination:
		return
	if tactic == Tactic.COVER and _tactic_age < 2.5:
		return
	if tactic in [Tactic.FLANK, Tactic.RETREAT, Tactic.COVER, Tactic.PEEK, Tactic.HIGH_GROUND]:
		_maneuver_cooldown = 3.0
		_tactic_lock = 0.0
		if tactic == Tactic.COVER and not perception.visible:
			_change_tactic(Tactic.PEEK)
			_set_destination(perception.position)
			return
	var low_health := combat.health < combat.maximum_health * 0.30
	if profile.level >= 2 and low_health and not _retreated and _maneuver_cooldown <= 0.0 and profile.aggression < 0.95:
		_retreated = true
		_change_tactic(Tactic.RETREAT)
		_seek_tactical(true)
		return
	if _tactic_lock > 0.0 and tactic in [Tactic.ATTACK, Tactic.SEARCH]:
		if tactic == Tactic.ATTACK and perception.visible:
			return
		if tactic == Tactic.SEARCH and not perception.visible and _has_destination:
			return
	if advanced_mobility and profile.level >= 2 and _elevation_cooldown <= 0.0 and _maneuver_cooldown <= 0.0 and body.global_position.y < 1.0:
		var preference := profile.elevation_preference
		if role == Role.SUPPORT or weapon.current_slot == GunplayWeapon.Slot.SNIPER:
			preference += 0.2
		if _style == 2:
			preference += 0.1
		if opponent.style() == BotOpponentModel.Style.STATIC:
			preference += 0.2 * profile.adaptation
		_elevation_cooldown = 8.0
		if profile.elevation_preference > 0.0 and perception.position.distance_to(body.global_position) > 8.0 and random.randf() < preference:
			var high: Variant = traversal.perch_point(body, perception.position + Vector3.UP * 1.2, navigation)
			if high == null or profile.mobility_preference <= 0.0:
				high = navigation.elevated_point(body, perception.position + Vector3.UP * 1.2, random)
			if high is Vector3:
				_change_tactic(Tactic.HIGH_GROUND)
				_set_destination(high)
				if _has_destination:
					return
	if profile.level >= 2 and role == Role.FLANK and _maneuver_cooldown <= 0.0:
		_change_tactic(Tactic.FLANK)
		_seek_tactical(false)
		if _has_destination:
			return
		_maneuver_cooldown = 3.0
	if perception.visible:
		_change_tactic(Tactic.ATTACK)
		return
	if profile.level >= 1 and role == Role.SUPPORT and _maneuver_cooldown <= 0.0:
		_change_tactic(Tactic.COVER)
		_seek_tactical(true)
		return
	_change_tactic(Tactic.SEARCH)
	_search_observation()


func _search_observation() -> void:
	if not _search_initialized or _search_anchor.distance_to(perception.position) > 2.5:
		_search_initialized = true
		_search_anchor = perception.position
		_search_prediction_used = false
		var point := opponent.predict(perception, profile.anticipation)
		if point.distance_to(perception.position) > 0.75:
			# The hypothesis must not cross a solid wall. Reachability is
			# separately checked by the real navigation graph.
			if BotPerception.clear_line(body, perception.position + Vector3.UP * 0.6, point + Vector3.UP * 0.6):
				_set_destination(point)
				if _has_destination:
					_search_prediction_used = true
					predicted_searches += 1
					return
		_set_destination(perception.position)
		return
	if _has_destination or _search_wait <= 0.9:
		return
	if _search_prediction_used:
		_search_prediction_used = false
		_set_destination(perception.position)
		return
	perception.reset()
	_search_wait = 0.0
	_change_tactic(Tactic.PATROL)
	_set_destination(navigation.patrol(random))


func _change_tactic(next: Tactic) -> void:
	if next != tactic:
		tactic = next
		tactic_changes += 1
		_tactic_age = 0.0
		_tactic_lock = profile.decision_hold
		_has_destination = false
		_search_wait = 0.0
		_search_initialized = false
		_search_prediction_used = false
		_scan_direction = -_scan_direction


func _seek_tactical(cover: bool) -> void:
	if not _has_destination:
		var point := navigation.tactical_point(body, perception.position + Vector3.UP * 1.2,
			flank_side, cover, random)
		if point.distance_to(body.global_position) > 1.0:
			_set_destination(point)


func _set_destination(point: Vector3) -> void:
	_destination = point
	_route = navigation.path(body.global_position, point)
	_has_destination = not _route.is_empty()
	# Descending a perch remains possible even during traversal cooldown or
	# after a live F1 mobility preference change.
	var on_perch := traversal.is_perch(body.global_position)
	var to_perch := traversal.is_perch(point)
	if on_perch or to_perch:
		_has_destination = false
	var allowed := advanced_mobility and profile.level >= 2 and profile.mobility_preference > 0.0 and _traversal_cooldown <= 0.0
	if body.is_on_floor() and (allowed or (on_perch and not to_perch)):
		if traversal.choose(body, navigation, point, _route, clampf(profile.mobility_preference + _style_bias, 0.0, 1.0)):
			_has_destination = true
	repaths += 1
	_search_wait = 0.0


func _route_direction() -> Vector3:
	while not _route.is_empty():
		var diff := _route[0] - body.global_position
		if Vector2(diff.x, diff.z).length() > 0.65 or absf(diff.y) > 1.1:
			return Vector3(diff.x, 0, diff.z).normalized()
		_route.remove_at(0)
	_has_destination = false
	return Vector3.ZERO


func _movement(delta: float) -> Vector3:
	if traversal.active():
		var move := traversal.movement(body, delta)
		if traversal.result != 0:
			var goal := traversal.destination
			if traversal.result > 0:
				mobility_successes += 1
				match traversal.kind:
					BotTraversal.Kind.LIFT: lifts_completed += 1
					BotTraversal.Kind.MANTLE: mantles_completed += 1
					BotTraversal.Kind.DROP: drops_completed += 1
					_: vaults_completed += 1
			else:
				mobility_failures += 1
			traversal.clear()
			_traversal_cooldown = 5.0
			_set_destination(goal)
		return move
	var direction := _route_direction() if _has_destination else Vector3.ZERO
	if tactic == Tactic.ATTACK and not traversal.is_perch(body.global_position):
		var toward := perception.position - body.global_position
		toward.y = 0
		var preferred := float([9.0, 6.0, 17.0][int(weapon.current_slot)]) * lerpf(1.2, 0.85, clampf(profile.aggression + _style_bias, 0.0, 1.0))
		preferred *= opponent.distance_multiplier(profile.adaptation)
		if toward.length() > preferred + 2.0 and absf(perception.position.y - body.global_position.y) < 1.4:
			direction = toward.normalized()
		elif toward.length() < preferred - 3.0:
			direction = -toward.normalized()
		_strafe_timer -= delta
		if _strafe_timer <= 0.0:
			_strafe_direction = 1.0 if random.randf() > 0.5 else -1.0
			_strafe_timer = random.randf_range(0.35, 1.15)
		if profile.strafe_speed > 0.0:
			direction += toward.normalized().cross(Vector3.UP) * _strafe_direction * minf(1.0, profile.strafe_speed * opponent.lateral_multiplier(profile.adaptation))
	for ally: BotController in allies:
		if not is_instance_valid(ally) or ally == self or ally.combat.health <= 0.0:
			continue
		var apart := body.global_position - ally.body.global_position
		if apart.length() < 1.6:
			direction += Vector3(apart.x, 0, apart.z).normalized() * 1.1
	if tactic == Tactic.SEARCH and not _has_destination:
		_search_wait += delta
	return direction.limit_length()


func _move_and_aim(delta: float) -> void:
	var desired := _movement(delta)
	var reaction := evasion.tick(body, combat, perception, profile, navigation,
		advanced_mobility and profile.level >= 2,
		not traversal.active() or traversal.phase == BotTraversal.Phase.APPROACH, delta)
	if reaction != BotEvasion.Action.NONE:
		if traversal.active():
			traversal.clear()
			_has_destination = false
			_traversal_cooldown = 5.0
		desired = evasion.direction
		_mobility_cooldown = maxf(_mobility_cooldown, profile.evasion_cooldown)
	_steering_timer -= delta
	if _steering_timer <= 0.0 or desired.dot(_desired_movement) < 0.0 or (_desired_movement.is_zero_approx() and not desired.is_zero_approx()):
		_steering_timer = 0.10
		_safe_movement = navigation.safe_direction(body, desired)
	_desired_movement = desired
	var direction := _safe_movement if desired.length() > 0.01 else Vector3.ZERO
	var aim := direction
	if reaction != BotEvasion.Action.NONE:
		direction = desired
	if traversal.active():
		if traversal.phase != BotTraversal.Phase.APPROACH:
			direction = desired
			aim = traversal.heading
		else:
			aim = direction
	elif perception.visible:
		var point := _aim_point()
		aim = point - body.first_person_camera.global_position
	elif perception.known and direction.is_zero_approx():
		aim = (perception.position - body.global_position).rotated(Vector3.UP, sin(_search_wait * 4.0) * 0.65)
	elif direction.is_zero_approx():
		aim = (-body.global_basis.z).rotated(Vector3.UP, _scan_direction * 0.6)
	var yaw := body.global_rotation.y
	var pivot := body.first_person_camera.get_parent() as Node3D
	var pitch := pivot.rotation.x
	var turn := deg_to_rad(profile.turn_rate) * delta
	if not aim.is_zero_approx():
		_update_noise(delta)
		var aim_yaw := atan2(-aim.x, -aim.z)
		var aim_pitch := atan2(aim.y, Vector2(aim.x, aim.z).length())
		var noise := _noise if perception.visible and not traversal.active() else Vector2.ZERO
		if perception.visible and not traversal.active():
			noise -= Vector2(deg_to_rad(weapon.aim_recoil.y), deg_to_rad(weapon.aim_recoil.x)) * profile.recoil_control
		yaw = rotate_toward(yaw, aim_yaw + noise.x, turn)
		pitch = move_toward(pitch, clampf(aim_pitch + noise.y, -1.4, 1.4), turn)
	var local := Basis(Vector3.UP, yaw).inverse() * direction
	var travel := tactic in [Tactic.PATROL, Tactic.SEARCH, Tactic.FLANK, Tactic.RETREAT, Tactic.PEEK, Tactic.HIGH_GROUND]
	var sprint := travel and direction.length() > 0.5 and not perception.visible and profile.level >= 1
	var crouch := profile.level >= 1 and tactic in [Tactic.COVER, Tactic.RELOAD] and not sprint
	var dodge := _movement_actions(delta, desired, sprint) if not traversal.active() and reaction == BotEvasion.Action.NONE else Vector3i.ZERO
	if reaction != BotEvasion.Action.NONE:
		sprint = false
		crouch = false
		_slide_hold = 0.0
		dodge = Vector3i(int(reaction == BotEvasion.Action.SLIDE_JUMP), int(reaction == BotEvasion.Action.ROLL), 0)
	if traversal.active():
		sprint = false
		crouch = false
		_slide_hold = 0.0
		dodge.x = int(traversal.jump)
	_slide_hold = maxf(0.0, _slide_hold - delta)
	if dodge.z > 0:
		_slide_hold = 0.45
	body.set_network_intent(Vector2(local.x, local.z), yaw, pitch, sprint, crouch or _slide_hold > 0.0,
		dodge.z > 0, dodge.x > 0, false, dodge.y > 0)
	if advanced_mobility and profile.level >= 2 and perception.visible and not sprint and not traversal.active():
		body.lean.set_intent(body.lean.auto_candidate(body, 0.65, 1, true, body.lean.requested))
	else:
		body.lean.set_intent(0)


func _movement_actions(delta: float, direction: Vector3, sprint: bool) -> Vector3i:
	_mobility_cooldown = maxf(0.0, _mobility_cooldown - delta)
	if body.global_position.distance_to(_last_position) < 0.018 and direction.length() > 0.3:
		_stuck_seconds += delta
	else:
		_stuck_seconds = 0.0
	_last_position = body.global_position
	if _stuck_seconds > 0.8:
		blocked_events += 1
		_has_destination = false
		_stuck_seconds = 0.0
		if advanced_mobility and profile.level >= 2 and body.is_on_floor() and _safe_movement.length() > 0.1 and _mobility_cooldown <= 0.0:
			_mobility_cooldown = 2.0
			return Vector3i(1, 0, 0)
	if advanced_mobility and profile.level >= 2 and perception.visible and _mobility_cooldown <= 0.0:
		if tactic == Tactic.RETREAT and body.can_dodge_roll() and not sprint and body.is_on_floor() \
				and _safe_movement.length() > 0.3 and navigation.safe_corridor(body, _safe_movement, body.roll_speed * body.roll_duration + 0.4):
			_mobility_cooldown = 2.5
			return Vector3i(0, 1, 0)
	if advanced_mobility and profile.level >= 2 and _mobility_cooldown <= 0.0 and sprint and body.is_on_floor():
		if perception.known and tactic in [Tactic.FLANK, Tactic.RETREAT] and body.horizontal_speed >= body.slide_min_speed:
			_mobility_cooldown = 3.0
			return Vector3i(0, 0, 1)
	return Vector3i.ZERO


func _update_noise(delta: float) -> void:
	_noise_timer -= delta
	if _noise_timer <= 0.0:
		_noise_timer = random.randf_range(0.18, 0.4)
		var angle := deg_to_rad(random.randf_range(profile.aim_error.x, profile.aim_error.y))
		_noise_target = Vector2.from_angle(random.randf_range(-PI, PI)) * angle
	_noise = _noise.lerp(_noise_target, 1.0 - exp(-10.0 * delta))


func _aim_point() -> Vector3:
	# Hitscan predicts only the age of the sampled position, not a fictional
	# travel time. A simulated projectile adds a bounded flight estimate.
	var horizon := minf(perception.age, profile.tracking)
	var point := perception.seen_point + perception.velocity * horizon
	if is_instance_valid(weapon.projectile_manager) and weapon.projectile_manager.enabled:
		var projectile := weapon.config.projectile_profile
		var distance := body.first_person_camera.global_position.distance_to(point)
		var flight := minf(distance / maxf(projectile.initial_speed, 5.0), 0.65)
		var skill := profile.recoil_control
		point += perception.velocity * flight * skill
		point.y += 0.5 * projectile.gravity * flight * flight * skill
	return point


func _fire(delta: float) -> void:
	_fire_timer = maxf(0.0, _fire_timer - delta)
	_burst_pause = maxf(0.0, _burst_pause - delta)
	if weapon.shots > _last_shots:
		last_shot_age = 0.0
		_burst_shots += weapon.shots - _last_shots
		if _first_seen_elapsed >= 0.0:
			last_reaction_seconds = _life_elapsed - _first_seen_elapsed
			_first_seen_elapsed = -1.0
		if _burst_shots >= roundi(profile.burst_size):
			_burst_pause = profile.burst_pause
			_burst_shots = 0
	_last_shots = weapon.shots
	var engage := fire_enabled and not traversal.active() and perception.visible and target.health > 0.0 and tactic in [
		Tactic.ATTACK, Tactic.FLANK, Tactic.COVER, Tactic.PEEK, Tactic.HIGH_GROUND]
	if not engage or weapon.ammo.loaded <= 0 or weapon.reload_remaining > 0.0:
		weapon.cancel_input()
		return
	# Aim stays raised between bursts. Do not retain a buffered trigger on
	# losing a line of fire, and do not auto-fire through occluding walls.
	weapon.cancel_input()
	weapon.aim_requested = true
	if squad_order == SquadEngagement.Order.HOLD and profile.coordination > 0.0 and perception.position.distance_to(body.global_position) > SquadEngagement.CLOSE_RANGE:
		return
	if _reaction_remaining > 0.0 or _burst_pause > 0.0 or _fire_timer > 0.0:
		return
	if not BotPerception.clear_line(body, body.first_person_camera.global_position, perception.seen_point, target.get_body()):
		return
	if not _friendly_fire_clear() or not weapon.can_act() or weapon.is_drawing():
		return
	var toward := body.first_person_camera.global_position.direction_to(_aim_point())
	if weapon.aim_direction().dot(toward) < cos(deg_to_rad(maxf(3.0, profile.aim_error.y + 2.0))):
		return
	if weapon.cooldown <= 0.001:
		# A pulse uses the same trigger buffer as a human press, including the
		# automatic weapon. The cadence and spread remain owned by the weapon.
		weapon.set_trigger(true)
		weapon.set_trigger(false)
		_fire_timer = random.randf_range(0.02, 0.07) + (4 - profile.level) * 0.025


func debug_snapshot() -> Dictionary:
	var route := PackedVector3Array()
	var link := PackedVector3Array()
	var action: String = FpsController.Posture.keys()[body.get_posture()]
	if traversal.active():
		route = traversal.approach.duplicate()
		link = PackedVector3Array([traversal.entry, traversal.landing])
		action = "%s / %s" % [BotTraversal.Kind.keys()[traversal.kind], BotTraversal.Phase.keys()[traversal.phase]]
	elif _has_destination:
		route = _route.duplicate()
	return {"route": route, "link": link, "tactic": Tactic.keys()[tactic],
		"role": Role.keys()[role], "action": action, "known": perception.known,
		"order": SquadEngagement.Order.keys()[squad_order], "style": BotOpponentModel.Style.keys()[opponent.style()],
		"visible": perception.visible, "observed": perception.position if perception.known else Vector3.ZERO}


func diagnostics() -> String:
	return "%s · %s · %s · %s · %.0f m · %d trajets · %d blocages · %d tirs · lifts %d / vaults %d / glissades %d / roulades %d · échecs mobilité %d · esquives %d / combos %d · escalades %d / descentes %d · ordre %s · style observé %s · recherches anticipées %d / relais %d" % [
		Tactic.keys()[tactic], Role.keys()[role], STYLE_LABELS[_style], String(perception.source),
		distance_traveled, repaths, blocked_events, weapon.shots, lifts_completed, vaults_completed, slides_started, rolls_started, mobility_failures, evasion.confirmed_rolls, evasion.confirmed_chains, mantles_completed, drops_completed, SquadEngagement.Order.keys()[squad_order], BotOpponentModel.Style.keys()[opponent.style()], predicted_searches, relay_engagements]


func _friendly_fire_clear() -> bool:
	var origin := body.first_person_camera.global_position
	var end := origin + weapon.aim_direction() * 45.0
	var exclude := combat.get_hitbox_rids()
	exclude.append(body.get_rid())
	var query := PhysicsRayQueryParameters3D.create(origin, end, GunplayHitbox.HIT_LAYER | 1, exclude)
	query.collide_with_areas = true
	var hit := body.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	var box := hit.collider as GunplayHitbox
	return box == null or box.receiver == target
