class_name BotEvasion
extends RefCounted
## Reacts only to applied health loss. The direction comes from observation
## memory or the actor's own heading, never from an unseen player's transform.
enum Action { NONE, ROLL, SLIDE_JUMP }
var direction := Vector3.ZERO
var confirmed_rolls := 0
var confirmed_chains := 0
var confirmed_jumps := 0
var last_reaction := -1.0
var _random := RandomNumberGenerator.new()
var _life := -1
var _health := 0.0
var _wait := -1.0
var _age := 0.0
var _cooldown := 0.0
var _chain_age := -1.0
var _chain_direction := Vector3.ZERO
var _jump_confirmed := false
var _roll_pending := 0


func seed(value: int) -> void:
	_random.seed = value


func reset(state: ArenaDuelState) -> void:
	_life = state.life
	_health = state.health
	_wait = -1.0
	_age = 0.0
	_cooldown = 0.0
	_chain_age = -1.0
	_jump_confirmed = false
	_roll_pending = 0
	direction = Vector3.ZERO


func tick(body: FpsController, state: ArenaDuelState, sense: BotPerception,
		profile: BotDifficulty, nav: BotNavigation, enabled: bool, available: bool, delta: float) -> Action:
	direction = Vector3.ZERO
	if _life != state.life:
		reset(state)
		return Action.NONE
	if _roll_pending > 0:
		if body.is_dodge_rolling():
			confirmed_rolls += 1
			if _roll_pending == 2:
				confirmed_chains += 1
		_roll_pending = 0
	var damaged := state.health < _health - 0.001
	_health = state.health
	_cooldown = maxf(0.0, _cooldown - delta)
	if not enabled or state.health <= 0.0:
		_wait = -1.0
		_chain_age = -1.0
		return Action.NONE
	if _chain_age >= 0.0:
		_chain_age += delta
		if not body.is_on_floor() and body.velocity.y > 0.1 and not _jump_confirmed:
			confirmed_jumps += 1
			_jump_confirmed = true
		if _chain_age > 0.32 or (_jump_confirmed and body.is_on_floor()):
			_chain_age = -1.0
		elif _jump_confirmed and _chain_age >= 0.10 and available and body.can_dodge_roll():
			if nav.safe_corridor(body, _chain_direction, body.roll_speed * body.roll_duration + 0.4):
				direction = _chain_direction
				_roll_pending = 2
				_chain_age = -1.0
				return Action.ROLL
		return Action.NONE
	if damaged and _wait < 0.0 and _cooldown <= 0.0 and profile.evasion_chance > 0.0:
		if _random.randf() < profile.evasion_chance:
			_wait = _random.randf_range(profile.reaction.x, profile.reaction.y)
			_age = 0.0
			return Action.NONE
		_cooldown = 0.35
	if _wait < 0.0:
		return Action.NONE
	_age += delta
	_wait = maxf(0.0, _wait - delta)
	if _wait > 0.0:
		return Action.NONE
	# Don't cancel a committed parkour action or retain an old reaction forever.
	if not available or not body.can_dodge_roll() or not body.is_on_floor():
		if _age > profile.reaction.y + 0.6:
			_wait = -1.0
		return Action.NONE
	_wait = -1.0
	_cooldown = profile.evasion_cooldown
	var planar := Vector3(body.velocity.x, 0, body.velocity.z)
	if body.get_posture() == FpsController.Posture.SLIDING and body.slide_jump_enabled \
			and profile.chain_chance > 0.0 and _random.randf() < profile.chain_chance:
		var heading := planar.normalized()
		if nav.safe_corridor(body, heading, body.roll_speed * body.roll_duration + 2.5):
			direction = heading
			_chain_direction = heading
			_chain_age = 0.0
			_jump_confirmed = false
			last_reaction = _age
			return Action.SLIDE_JUMP
	var away := body.global_position - sense.position if sense.known else -body.global_basis.z
	away.y = 0.0
	away = away.normalized()
	if away.is_zero_approx():
		away = -body.global_basis.z
	var side := away.cross(Vector3.UP).normalized()
	if _random.randf() < 0.5:
		side = -side
	for candidate: Vector3 in [(side + away * 0.35).normalized(), (-side + away * 0.35).normalized(), away]:
		if nav.safe_corridor(body, candidate, body.roll_speed * body.roll_duration + 0.4):
			direction = candidate
			_roll_pending = 1
			last_reaction = _age
			return Action.ROLL
	return Action.NONE
