class_name ArenaTrainingStats
extends RefCounted

var elapsed := 0.0
var shots := 0
var hits := 0
var head_hits := 0
var damage_dealt := 0.0
var damage_received := 0.0
var kills := 0
var deaths := 0
var wins := 0
var losses := 0
var streak := 0
var best_streak := 0
var best_survival := 0.0
var distance_traveled := 0.0
var moving_seconds := 0.0
var alive_seconds := 0.0
var melee_hits := 0
var melee_kills := 0
var unresolved_projectiles := 0
var finalized := false
var weapon_stats: Dictionary = {}
var _pending: Dictionary[int, int] = {}
var _life_started := 0.0
var _survival_total := 0.0
var _alive := true


func record_attack(result: Dictionary, player_attack: bool, player_id: int) -> void:
	if finalized:
		return
	if player_attack and not result.get("melee", false):
		shots += 1
		var slot := int(result.get("weapon_slot", -1))
		_weapon_row(slot).shots += 1
		if result.get("kind") == &"launched" and result.has("projectile_id"):
			_pending[int(result.projectile_id)] = slot
			return
	record_impact(result, player_attack, player_id, false)


func record_impact(result: Dictionary, player_attack: bool, player_id: int,
		asynchronous: bool = true) -> void:
	if finalized:
		return
	var damage := float(result.get("damage", 0.0))
	if not player_attack:
		if int(result.get("target", -1)) == player_id:
			damage_received += damage
		return
	var slot := int(result.get("weapon_slot", -1))
	if asynchronous and result.has("projectile_id"):
		var id := int(result.projectile_id)
		# The weapon may change between launch and impact. Never attribute a
		# projectile to the current slot, or count duplicate terminal events.
		if not _pending.has(id):
			return
		slot = _pending[id]
		_pending.erase(id)
	var melee := bool(result.get("melee", false))
	var killed := bool(result.get("killed", false))
	if damage > 0.0:
		if melee:
			melee_hits += 1
			melee_kills += int(killed)
		else:
			hits += 1
			head_hits += int(result.get("zone") == &"head")
			var row := _weapon_row(slot)
			row.hits += 1
			row.head_hits += int(result.get("zone") == &"head")
			row.damage += damage
			row.kills += int(killed)
		damage_dealt += damage
	if killed:
		kills += 1
		streak += 1
		best_streak = maxi(best_streak, streak)


func _weapon_row(slot: int) -> Dictionary:
	slot = slot if slot in [0, 1, 2] else -1
	if not weapon_stats.has(slot):
		weapon_stats[slot] = {"shots": 0, "hits": 0, "head_hits": 0, "damage": 0.0, "kills": 0}
	return weapon_stats[slot]


func discard_pending() -> void:
	unresolved_projectiles += _pending.size()
	_pending.clear()


func record_death() -> void:
	if finalized or not _alive:
		return
	deaths += 1
	var survival := maxf(0.0, elapsed - _life_started)
	_survival_total += survival
	best_survival = maxf(best_survival, survival)
	streak = 0
	_alive = false
	discard_pending()


func record_revive() -> void:
	if finalized:
		return
	_life_started = elapsed
	_alive = true
	discard_pending()


func sample_motion(velocity: Vector3, delta: float) -> void:
	if finalized or not _alive:
		return
	alive_seconds += delta
	var speed := Vector2(velocity.x, velocity.z).length()
	distance_traveled += speed * delta
	if speed > 0.15:
		moving_seconds += delta


func finish() -> void:
	if finalized:
		return
	discard_pending()
	finalized = true


func accuracy() -> float:
	return 100.0 * float(hits) / float(shots) if shots > 0 else 0.0


func headshot_rate() -> float:
	return 100.0 * float(head_hits) / float(hits) if hits > 0 else 0.0


func damage_per_minute() -> float:
	return damage_dealt * 60.0 / elapsed if elapsed > 0.0 else 0.0


func survival_mean() -> float:
	return _survival_total / float(deaths) if deaths > 0 else 0.0


func survival_best() -> float:
	return maxf(best_survival, elapsed - _life_started if _alive else 0.0)


func pending_projectile_count() -> int:
	return _pending.size()


func snapshot() -> Dictionary:
	var weapons := {}
	for slot: int in weapon_stats:
		weapons[str(slot)] = weapon_stats[slot].duplicate()
	return {"elapsed": elapsed, "shots": shots, "hits": hits, "head_hits": head_hits,
		"accuracy": accuracy(), "headshot_rate": headshot_rate(), "damage_dealt": damage_dealt,
		"damage_received": damage_received, "damage_per_minute": damage_per_minute(),
		"kills": kills, "deaths": deaths, "best_streak": best_streak, "best_survival": survival_best(),
		"mean_survival": survival_mean(), "distance": distance_traveled, "moving_seconds": moving_seconds,
		"alive_seconds": alive_seconds, "unresolved": unresolved_projectiles, "melee_hits": melee_hits,
		"melee_kills": melee_kills, "weapons": weapons}


func summary() -> String:
	var time_label := "%02d:%02d" % [int(elapsed) / 60, int(elapsed) % 60]
	var ratio := "%.2f" % (float(kills) / deaths) if deaths > 0 else "—"
	var precision := "%.1f %%" % accuracy() if shots > 0 else "—"
	var heads := "%.1f %%" % headshot_rate() if hits > 0 else "—"
	var survival := "%.1f s" % survival_mean() if deaths > 0 else "—"
	var movement := "%.0f %%" % (moving_seconds * 100.0 / alive_seconds) if alive_seconds > 0.0 else "—"
	return ("%s · %d élim. / %d morts · K/D %s · %d / %d manches\n" +
		"Précision %s (%d/%d) · Tête %s · Série max. %d\n" +
		"Dégâts %.0f infligés / %.0f reçus · %.0f dégâts/min\n" +
		"Survie moyenne %s · meilleure %.1f s · Déplacement %.0f m (%s du temps en vie)") % [
		time_label, kills, deaths, ratio, wins, losses, precision, hits, shots, heads, best_streak,
		damage_dealt, damage_received, damage_per_minute(), survival, survival_best(), distance_traveled, movement]


func weapon_summary() -> String:
	var rows := PackedStringArray()
	for slot in [0, 1, 2, -1]:
		var data: Dictionary = weapon_stats.get(slot, {})
		if int(data.get("shots", 0)) <= 0:
			continue
		var label: String = ["Pistolet", "SMG", "Fusil de précision"][slot] if slot >= 0 else "Arme non attribuée"
		rows.append("%s : %d/%d · %.1f %% · %.0f dégâts" % [
			label, data.hits, data.shots, 100.0 * float(data.hits) / data.shots, data.damage])
	if melee_hits > 0:
		rows.append("Corps à corps : %d touches · %d éliminations" % [melee_hits, melee_kills])
	if not _pending.is_empty():
		rows.append("%d projectile(s) encore en vol." % _pending.size())
	if unresolved_projectiles > 0:
		rows.append("%d projectile(s) interrompu(s), inclus dans les tirs." % unresolved_projectiles)
	return "\n".join(rows)
