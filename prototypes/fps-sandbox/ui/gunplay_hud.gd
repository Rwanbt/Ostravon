extends CanvasLayer

@export var weapon: GunplayWeapon
var _status: Label
var _details: Label
var _curve: GunplayFalloffPlot
var _expanded := false


func _ready() -> void:
	_status = _label(Vector2(17, 119))
	_details = _label(Vector2(17, 169))
	_curve = GunplayFalloffPlot.new()
	_curve.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curve.position = Vector2(17, 253)
	_curve.config = weapon.config
	_curve.hide()
	add_child(_curve)


func _process(_delta: float) -> void:
	if not is_instance_valid(weapon):
		return
	_curve.config = weapon.config
	# Weapon and ammunition belong to the player HUD; this layer is diagnostic.
	_status.visible = false
	_details.visible = _expanded
	_curve.visible = _expanded
	var last := weapon.last_impact
	if weapon.equipped:
		var extra := "  ·  Rechargement" if weapon.reload_remaining > 0.0 else ""
		_status.text = "%s  %s%s" % [weapon.config.display_name, weapon.ammo_status(), extra]
	if weapon.config.trigger_debug >= 0.5:
		_status.visible = true
		if not weapon.equipped:
			_status.text = "%s rangé" % weapon.config.display_name
		var reason := _trigger_status()
		if not reason.is_empty():
			_status.text += "\n" + reason
	if weapon.config.motion_gunplay_debug >= 0.5 and weapon.equipped:
		var handling := weapon.handling
		var modifiers := handling.modifiers
		_status.text += "\n%s  ·  dispersion %.2f°\nD %.2f×  ·  R %.2f×  ·  B %.2f×  ·  S %.2f×" % [
			GunplayHandling.LABELS[handling.stance], handling.spread(weapon.config),
			modifiers.x, modifiers.y, modifiers.z, modifiers.w]
	if _expanded:
		_details.position.y = maxf(169.0, _status.position.y + _status.get_minimum_size().y + 13.0) if _status.visible else 169.0
		_update_details(last)
		_curve.position.y = maxf(253.0, _details.position.y + _details.get_minimum_size().y + 16.0)
		_curve.queue_redraw()


func _trigger_status() -> String:
	match weapon.fire_status:
		GunplayWeapon.FireStatus.BUFFERED: return "Tir en attente"
		GunplayWeapon.FireStatus.COOLDOWN: return "Tir expiré pendant la cadence"
		GunplayWeapon.FireStatus.EMPTY: return "Tir refusé · chargeur vide"
		GunplayWeapon.FireStatus.STOWED: return "Tir refusé · arme rangée"
		GunplayWeapon.FireStatus.RELOADING: return "Tir refusé · rechargement"
		GunplayWeapon.FireStatus.INCOMPATIBLE: return "Tir refusé · posture ou action"
		GunplayWeapon.FireStatus.CAPTURE_LOST: return "Appui annulé · contrôle interrompu"
		GunplayWeapon.FireStatus.PROJECTILE_LIMIT: return "Tir refusé · limite du laboratoire"
	return ""


func _update_details(last: Dictionary) -> void:
	var accuracy := 100.0 * weapon.hits / maxi(1, weapon.shots)
	var duration := maxf(1.0 / 60.0, weapon.elapsed - weapon.first_shot_time)
	var dps := weapon.total_damage / duration if weapon.first_shot_time >= 0.0 else 0.0
	var kill := "%.2f s" % weapon.kill_time if weapon.kill_time >= 0.0 else "—"
	_details.text = "Tirs %d  ·  Impacts %d  ·  %.0f %%
Dégâts %.1f  ·  DPS %.1f  ·  Élimination %s" % [
		weapon.shots, weapon.hits, accuracy, weapon.total_damage, dps, kill]
	if is_instance_valid(weapon.projectile_manager):
		var manager := weapon.projectile_manager
		_details.text += "\nSol : %s · Gravité : %.2f m/s²%s" % [CombatSurface.profile(weapon.player.ground_surface)["label"], absf(weapon.player.get_gravity().y), " · Flottaison" if weapon.player.floating_prone else (" · Nage (%.2f m)" % weapon.player.swim_depth if weapon.player.swimming else "")]
		_details.text += "\nMode : %s · En vol : %d" % ["Projectiles" if manager.enabled else "Hitscan", manager.active.size()]
		_details.text += "\nRequêtes/tick : %d · Pic : %d · P95/P99 : %.2f/%.2f ms" % [manager.last_tick_queries, manager.peak_active, manager.simulation_p95_usec / 1000.0, manager.simulation_p99_usec / 1000.0]
		if manager.is_replaying():
			_details.text += "\nRelecture visuelle (sans dégâts ni munition)"
		var event := manager.last_event
		if event.has("flight_time"):
			_details.text += "\nDernier vol : %.3f s · %.1f m · %s" % [event["flight_time"], event["distance"], event.get("surface", event.get("kind", &""))]
	if not last.is_empty():
		var hp := "  ·  %.0f PV" % last.health if last.health >= 0.0 else ""
		var zone: String = {"head": "tête", "torso": "torse", "abdomen": "abdomen",
			"arm": "bras", "leg": "jambes", "plate": "cible"}.get(String(last.zone), "cible")
		_details.text += "
%s  ·  %.1f dégâts  ·  %.1f m%s" % [zone, last.damage, last.distance, hp]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"gunplay_statistics"):
		_expanded = not _expanded
	elif event.is_action_pressed(&"gunplay_reset_statistics") and _expanded:
		weapon.reset_statistics()
	else:
		return
	get_viewport().set_input_as_handled()


func _label(at: Vector2) -> Label:
	var label := Label.new()
	label.position = at
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_constant_override("outline_size", 7)
	label.add_theme_color_override("font_outline_color", Color(0.03, 0.07, 0.09))
	add_child(label)
	return label
