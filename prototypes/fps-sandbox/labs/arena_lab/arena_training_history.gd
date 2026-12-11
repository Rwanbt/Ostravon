class_name ArenaTrainingHistory
extends RefCounted
## Local completed drills only. A matching fingerprint is required for a
## comparison; incomplete or modified exercises never become a benchmark.
const PATH := "user://arena_training_history.json"
const VERSION := 1
const RULES_REVISION := 1
const LIMIT := 40
const METRICS := ["elapsed", "shots", "hits", "head_hits", "accuracy", "headshot_rate",
	"damage_dealt", "damage_received", "damage_per_minute", "kills", "deaths", "best_streak",
	"best_survival", "mean_survival", "distance", "moving_seconds", "alive_seconds",
	"unresolved", "melee_hits", "melee_kills"]


static func fingerprint(config: ArenaTrainingConfig, calibration: Dictionary) -> String:
	# JSON sorted keys provide a deterministic signature across process runs.
	return JSON.stringify({"rules": RULES_REVISION, "config": config.to_data(),
		"calibration": calibration}, "", true, true).sha256_text()


static func entries() -> Array[Dictionary]:
	return _parse_entries(JsonFile.read_versioned(PATH, VERSION, "Arena training history"))


static func _parse_entries(document: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var raw: Variant = document.get("sessions", [])
	if not raw is Array:
		return result
	for row: Variant in raw:
		if row is Dictionary and _valid(row):
			result.append(row)
			if result.size() >= LIMIT:
				break
	return result


static func _valid(row: Dictionary) -> bool:
	if not row.get("fingerprint") is String or not row.get("metrics") is Dictionary:
		return false
	if not row.get("date") is String:
		return false
	var metrics: Dictionary = row.metrics
	for key: String in METRICS:
		if not SettingsValues.is_finite_number(metrics.get(key)) or float(metrics[key]) < 0.0:
			return false
	return float(metrics.elapsed) >= 29.99 and float(metrics.accuracy) <= 100.0 \
		and float(metrics.headshot_rate) <= 100.0 and float(metrics.hits) <= float(metrics.shots)


static func previous(signature: String) -> Dictionary:
	for row: Dictionary in entries():
		if row.fingerprint == signature:
			return row
	return {}


static func archive(signature: String, stats: ArenaTrainingStats, config: ArenaTrainingConfig) -> Error:
	if not config.timed() or not stats.finalized or absf(stats.elapsed - config.duration_seconds) > 0.05:
		return ERR_INVALID_PARAMETER
	var row := {"fingerprint": signature, "date": Time.get_datetime_string_from_system(),
		"exercise": int(config.exercise), "difficulty": config.difficulty, "metrics": stats.snapshot()}
	if not _valid(row):
		return ERR_INVALID_DATA
	var document := JsonFile.read_versioned(PATH, VERSION, "Arena training history")
	# Preserve unsupported or corrupt files rather than silently destroying
	# a history that may be recoverable by a later version.
	if document.is_empty() and FileAccess.file_exists(PATH):
		return ERR_FILE_CORRUPT
	var saved := _parse_entries(document)
	saved.push_front(row)
	if saved.size() > LIMIT:
		saved.resize(LIMIT)
	return JsonFile.write_atomic(PATH, {"version": VERSION, "sessions": saved})


static func comparison(stats: ArenaTrainingStats, previous_entry: Dictionary) -> String:
	if previous_entry.is_empty():
		return "Première session comparable."
	var old: Dictionary = previous_entry.metrics
	var precision := "%+.1f points" % (stats.accuracy() - float(old.accuracy)) \
		if stats.shots > 0 and int(old.shots) > 0 else "—"
	var result := ("Session comparable précédente : précision %s · éliminations %+d · morts %+d\n" +
		"Dégâts/min %+.0f · meilleure survie %+.1f s") % [
		precision, stats.kills - int(old.kills), stats.deaths - int(old.deaths),
		stats.damage_per_minute() - float(old.damage_per_minute),
		stats.survival_best() - float(old.best_survival)]
	var prior_weapons: Variant = old.get("weapons", {})
	if prior_weapons is Dictionary:
		for slot in 3:
			var prior: Variant = prior_weapons.get(str(slot), {})
			var current: Dictionary = stats.weapon_stats.get(slot, {})
			if not prior is Dictionary or current.is_empty():
				continue
			if not SettingsValues.is_finite_number(prior.get("shots")) or not SettingsValues.is_finite_number(prior.get("hits")):
				continue
			if float(prior.shots) <= 0.0 or float(prior.hits) < 0.0 or float(prior.hits) > float(prior.shots) or int(current.shots) <= 0:
				continue
			var delta: float = 100.0 * (float(current.hits) / current.shots - float(prior.hits) / float(prior.shots))
			result += "\n%s : précision %+.1f points" % [["Pistolet", "SMG", "Fusil de précision"][slot], delta]
	return result
