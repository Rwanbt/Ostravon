class_name SquadCoordinator
extends Node

const OBSERVATION_INTERVAL := 0.4
const ROLE_INTERVAL := 3.0
const ROLE_HYSTERESIS := 0.15

var members: Array[BotController] = []
var enabled := true
var _elapsed := 0.0
var _role_elapsed := ROLE_INTERVAL
var _alive_ids: Array[int] = []
var _engagement := SquadEngagement.new()
var _target_life := -1


func _physics_process(delta: float) -> void:
	_elapsed += delta
	_role_elapsed += delta
	if _elapsed < OBSERVATION_INTERVAL:
		return
	var interval := _elapsed
	_elapsed = 0.0
	var alive: Array[BotController] = []
	var ids: Array[int] = []
	for bot: BotController in members:
		if is_instance_valid(bot) and bot.combat.health > 0.0:
			alive.append(bot)
			ids.append(bot.combat.peer_id)
		if is_instance_valid(bot):
			bot.squad_order = SquadEngagement.Order.FREE
	if not enabled or alive.size() < 2:
		for bot: BotController in alive:
			bot.role = BotController.Role.PRESSURE
		_alive_ids.clear()
		_engagement.reset()
		_target_life = -1
		_role_elapsed = ROLE_INTERVAL
		return
	if ids != _alive_ids or _role_elapsed >= ROLE_INTERVAL:
		_alive_ids = ids
		_role_elapsed = 0.0
		_assign_roles(alive)
	for bot: BotController in alive:
		if bot.profile.level < 1:
			continue
		for teammate: BotController in alive:
			if teammate != bot and teammate.perception.known:
				bot.perception.share_observation(teammate.perception)
	_coordinate_engagement(alive, interval)


func _coordinate_engagement(alive: Array[BotController], interval: float) -> void:
	if alive[0].target.life != _target_life:
		_target_life = alive[0].target.life
		_engagement.reset()
	var pressure: Dictionary = {}
	var flank: Dictionary = {}
	var support: Dictionary = {}
	for bot: BotController in alive:
		var snapshot := _member_snapshot(bot)
		match bot.role:
			BotController.Role.PRESSURE: pressure = snapshot
			BotController.Role.FLANK: flank = snapshot
			BotController.Role.SUPPORT: support = snapshot
	var orders := _engagement.plan(pressure, flank, support, interval, alive[0].profile.coordination)
	for bot: BotController in alive:
		bot.squad_order = int(orders.get(bot.combat.peer_id, SquadEngagement.Order.FREE)) as SquadEngagement.Order


func _member_snapshot(bot: BotController) -> Dictionary:
	return {"id": bot.combat.peer_id, "position": bot.body.global_position,
		"observed": bot.perception.position, "visible": bot.perception.visible,
		"distance": bot.body.global_position.distance_to(bot.perception.position),
		"recent_fire": bot.last_shot_age < 0.6,
		"ready": bot.weapon.ammo.loaded > 0 and bot.weapon.reload_remaining <= 0.0 and not bot.traversal.active() and bot.weapon.equipped and not bot.weapon.is_drawing(),
		"reloading": bot.weapon.reload_remaining > 0.0}


func reset_engagement() -> void:
	_engagement.reset()
	_alive_ids.clear()
	_target_life = -1
	_role_elapsed = ROLE_INTERVAL


func _assign_roles(alive: Array[BotController]) -> void:
	var ordered := alive.duplicate()
	ordered.sort_custom(func(a: BotController, b: BotController):
		var left := _pressure_score(a)
		var right := _pressure_score(b)
		return a.combat.peer_id < b.combat.peer_id if is_equal_approx(left, right) else left > right)
	ordered[0].role = BotController.Role.PRESSURE
	ordered[1].role = BotController.Role.FLANK
	ordered[1].flank_side = -1 if ordered[1].combat.peer_id % 2 == 0 else 1
	if ordered.size() > 2:
		ordered[2].role = BotController.Role.SUPPORT


func _pressure_score(bot: BotController) -> float:
	var health := bot.combat.health / maxf(1.0, bot.combat.maximum_health)
	var ammo := float(bot.weapon.ammo.loaded) / maxf(1.0, bot.weapon.config.capacity())
	var score := health * 0.55 + ammo * 0.25
	# No access to the actual hidden player position: only observed contact.
	if bot.perception.visible:
		score += 0.2
	if bot.role == BotController.Role.PRESSURE:
		score += ROLE_HYSTERESIS
	return score
